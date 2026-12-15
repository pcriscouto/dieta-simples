import CryptoKit
import Foundation
import Security

/// Uma tentativa de login: o endereço que abre no navegador e o que precisa voltar dele.
struct ChatGPTSignIn: Sendable {
    let state = Self.random()
    let nonce = Self.random()
    let verifier = Self.random()
    let redirect: URL
    /// A conta que já entrou neste app, quando a sessão só venceu.
    let known: ChatGPTAccount?

    static func random() -> String { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).base64URL } }

    func address(hostID: String) -> URL {
        var values = [
            "client_id": known?.clientID ?? "dynamic_agent_client",
            "ext_agent_host_id": hostID,
            "response_type": "code",
            "redirect_uri": redirect.absoluteString,
            "scope": "openid profile email offline_access resource.invoke \(ChatGPTTokens.planScope)",
            "resource": ChatGPTClient.resource,
            "state": state,
            "nonce": nonce,
            "code_challenge_method": "S256",
            "code_challenge": Data(SHA256.hash(data: Data(verifier.utf8))).base64URL,
        ]
        if let known {
            values["login_hint"] = known.email
        } else {
            values["agent_name_hint"] = "Dieta Simples"
        }
        var address = URLComponents(string: "\(ChatGPTClient.issuer)/api/accounts/authorize")!
        address.queryItems = values.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return address.url!
    }

    func read(_ callback: URL) throws -> (code: String, clientID: String) {
        let invalid = ChatGPTFailure.signIn("O retorno do login não é válido. Tente entrar de novo.")
        guard callback.scheme == redirect.scheme, callback.host == redirect.host, callback.port == redirect.port,
            callback.path == redirect.path, callback.user == nil, callback.fragment == nil,
            let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems,
            Set(items.map(\.name)).count == items.count
        else { throw invalid }
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { throw invalid }
        if let error = value("error") {
            throw error == "access_denied" ? ChatGPTFailure.cancelled : ChatGPTFailure(code: error)
        }
        guard let code = value("code"), !code.isEmpty, let clientID = value("client_id") ?? known?.clientID,
            !clientID.isEmpty, clientID != "dynamic_agent_client", known == nil || known?.clientID == clientID
        else { throw invalid }
        return (code, clientID)
    }
}

/// Confere a assinatura do token que diz quem entrou.
enum ChatGPTIdentity {
    struct Claims: Equatable, Sendable {
        let subject: String
        let email: String?
    }

    private struct Header: Decodable {
        let alg: String
        let kid: String
        let crit: [String]?
    }

    static func verify(_ token: String, clientID: String, nonce: String, keys: [ChatGPTSigningKey], now: Date) throws -> Claims {
        let invalid = ChatGPTFailure.signIn("Não consegui confirmar a conta do ChatGPT. Tente entrar de novo.")
        let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, let headerData = Data(base64URL: parts[0]), let payload = Data(base64URL: parts[1]),
            let signature = Data(base64URL: parts[2]),
            let header = try? JSONDecoder().decode(Header.self, from: headerData), header.alg == "RS256", header.crit == nil
        else { throw invalid }
        let matching = keys.filter {
            $0.kid == header.kid && $0.kty == "RSA" && ($0.alg ?? "RS256") == "RS256" && ($0.use ?? "sig") == "sig"
        }
        guard matching.count == 1, let modulus = matching[0].n.flatMap(Data.init(base64URL:)), modulus.count >= 256,
            let exponent = matching[0].e.flatMap(Data.init(base64URL:)),
            let key = SecKeyCreateWithData(
                der(0x30, integer(modulus) + integer(exponent)) as CFData,
                [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary, nil),
            SecKeyVerifySignature(
                key, .rsaSignatureMessagePKCS1v15SHA256, Data("\(parts[0]).\(parts[1])".utf8) as CFData,
                signature as CFData, nil),
            let claims = try? JSONSerialization.jsonObject(with: payload) as? [String: Any],
            claims["iss"] as? String == ChatGPTClient.issuer,
            let subject = claims["sub"] as? String, !subject.isEmpty,
            let expiration = claims["exp"] as? Double, expiration > now.timeIntervalSince1970,
            claims["nonce"] as? String == nonce
        else { throw invalid }
        // Meio minuto de folga para um relógio adiantado.
        let soon = now.timeIntervalSince1970 + 30
        let audiences = claims["aud"] as? [String] ?? (claims["aud"] as? String).map { [$0] } ?? []
        let party = claims["azp"] as? String
        guard audiences.contains(clientID), audiences.count == 1 || party == clientID, party == nil || party == clientID,
            claims["nbf"] as? Double ?? 0 <= soon, claims["iat"] as? Double ?? 0 <= soon
        else { throw invalid }
        return Claims(subject: subject, email: claims["email"] as? String)
    }

    private static func integer(_ input: Data) -> Data {
        var bytes = Data(input.drop { $0 == 0 })
        if bytes.first.map({ $0 >= 0x80 }) ?? true { bytes.insert(0, at: 0) }
        return der(0x02, bytes)
    }

    private static func der(_ tag: UInt8, _ bytes: Data) -> Data {
        guard bytes.count >= 128 else { return Data([tag, UInt8(bytes.count)]) + bytes }
        var length = bytes.count
        var size: [UInt8] = []
        while length > 0 {
            size.insert(UInt8(length & 0xFF), at: 0)
            length >>= 8
        }
        return Data([tag, 0x80 | UInt8(size.count)] + size) + bytes
    }
}
