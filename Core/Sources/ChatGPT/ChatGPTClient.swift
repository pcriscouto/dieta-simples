import Foundation

/// O que o app pede à OpenAI. Os testes trocam por respostas prontas.
protocol ChatGPTService: Sendable {
    func exchange(code: String, clientID: String, verifier: String, redirect: URL) async throws -> ChatGPTTokenReply
    func refresh(_ token: String, clientID: String) async throws -> ChatGPTTokenReply
    func revoke(_ token: String, clientID: String) async throws
    func signingKeys() async throws -> [ChatGPTSigningKey]
    func models(access: String) async throws -> [ChatGPTModel]
    /// - Parameter onText: o texto até agora, a cada pedaço que chega.
    func respond(
        access: String, model: String, instructions: String, messages: [ChatGPTMessage],
        onText: @MainActor @Sendable (String) -> Void
    ) async throws -> String
}

struct ChatGPTClient: ChatGPTService {
    static let issuer = "https://auth.openai.com"
    static let resource = "https://api.openai.com/v1"
    private let session: URLSession

    init(session: URLSession? = nil) {
        let configuration = URLSessionConfiguration.ephemeral
        // O modelo pode pensar um bom tempo antes da primeira palavra.
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 900
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        self.session = session ?? URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
    }

    func exchange(code: String, clientID: String, verifier: String, redirect: URL) async throws -> ChatGPTTokenReply {
        try await token([
            "grant_type": "authorization_code", "client_id": clientID, "code": code, "code_verifier": verifier,
            "redirect_uri": redirect.absoluteString, "resource": Self.resource,
        ])
    }

    func refresh(_ token: String, clientID: String) async throws -> ChatGPTTokenReply {
        try await self.token([
            "grant_type": "refresh_token", "client_id": clientID, "refresh_token": token, "resource": Self.resource,
        ])
    }

    func revoke(_ token: String, clientID: String) async throws {
        struct Configuration: Decodable { let revocation_endpoint: URL }
        let configuration = try await get(Configuration.self, "\(Self.issuer)/.well-known/openid-configuration")
        let endpoint = configuration.revocation_endpoint
        guard endpoint.scheme == "https", endpoint.host == "auth.openai.com" else {
            throw ChatGPTFailure.refused("endereço de saída")
        }
        _ = try await data(for: form(endpoint, ["token": token, "token_type_hint": "refresh_token", "client_id": clientID]))
    }

    func signingKeys() async throws -> [ChatGPTSigningKey] {
        struct KeySet: Decodable { let keys: [ChatGPTSigningKey] }
        return try await get(KeySet.self, "\(Self.issuer)/.well-known/jwks.json").keys
    }

    func models(access: String) async throws -> [ChatGPTModel] {
        struct Catalog: Decodable { let models: [ChatGPTModel] }
        return try await get(Catalog.self, "\(Self.resource)/models", access: access).models.filter { $0.visibility == "list" }
    }

    static func body(model: String, instructions: String, messages: [ChatGPTMessage]) throws -> Data {
        try JSONSerialization.data(
            withJSONObject: [
                "model": model, "instructions": instructions, "store": false, "stream": true,
                "input": messages.map(\.json),
            ], options: [.sortedKeys, .withoutEscapingSlashes])
    }

    func respond(
        access: String, model: String, instructions: String, messages: [ChatGPTMessage],
        onText: @MainActor @Sendable (String) -> Void
    ) async throws -> String {
        var request = URLRequest(url: URL(string: "\(Self.resource)/responses")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.httpBody = try Self.body(model: model, instructions: instructions, messages: messages)
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                var body = Data()
                for try await byte in bytes.prefix(16 * 1024) { body.append(byte) }
                throw Self.failure(response, body)
            }
            var stream = EventStream()
            var line: [UInt8] = []
            var count = 0
            // `bytes.lines` pula as linhas vazias, que são as que separam um evento do outro.
            for try await byte in bytes {
                count += 1
                guard count <= EventStream.maxBytes else { throw ChatGPTFailure.refused("resposta longa demais") }
                guard byte == 10 else {
                    line.append(byte)
                    continue
                }
                if line.last == 13 { line.removeLast() }
                if try stream.feed(String(decoding: line, as: UTF8.self)) { await onText(stream.text) }
                line.removeAll(keepingCapacity: true)
                if stream.isComplete { return stream.text }
            }
            // A conexão fechou sem o aviso de que terminou: o texto pode estar pela metade.
            throw ChatGPTFailure.offline
        } catch {
            throw Self.readable(error)
        }
    }

    // MARK: Transporte

    private func token(_ values: [String: String]) async throws -> ChatGPTTokenReply {
        let data = try await data(for: form(URL(string: "\(Self.issuer)/api/accounts/oauth/token")!, values))
        return try decode(ChatGPTTokenReply.self, data)
    }

    private func get<Answer: Decodable>(_ type: Answer.Type, _ address: String, access: String? = nil) async throws -> Answer {
        var request = URLRequest(url: URL(string: address)!, timeoutInterval: 30)
        if let access { request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization") }
        return try decode(type, try await data(for: request))
    }

    private func decode<Answer: Decodable>(_ type: Answer.Type, _ data: Data) throws -> Answer {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw ChatGPTFailure.refused("resposta inesperada") }
    }

    private func data(for request: URLRequest) async throws -> Data {
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Self.failure(response, data) }
            return data
        } catch {
            throw Self.readable(error)
        }
    }

    private func form(_ url: URL, _ values: [String: String]) -> URLRequest {
        var allowed = CharacterSet.alphanumerics.intersection(CharacterSet(charactersIn: Unicode.Scalar(0)..<Unicode.Scalar(128)))
        allowed.insert(charactersIn: "-._~")
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(
            values.sorted { $0.key < $1.key }
                .map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: allowed)!)" }.joined(separator: "&").utf8)
        return request
    }

    private static func failure(_ response: URLResponse, _ body: Data) -> ChatGPTFailure {
        let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        let code = (object?["error"] as? [String: Any])?["code"] as? String ?? object?["error"] as? String
        return ChatGPTFailure(code: code, status: (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private static func readable(_ error: any Error) -> ChatGPTFailure {
        switch error {
        case let failure as ChatGPTFailure: failure
        case is CancellationError: .cancelled
        case let error as URLError where error.code == .cancelled: .cancelled
        default: .offline
        }
    }
}

/// O token nunca segue para outro endereço.
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? { nil }
}
