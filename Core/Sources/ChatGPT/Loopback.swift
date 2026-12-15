import Foundation
import Network

/// O endereço, dentro do próprio iPhone, para onde a página de login devolve a pessoa. Só existe durante o login.
@MainActor
final class Loopback {
    private var listener: NWListener?
    private var connections: [UUID: NWConnection] = [:]
    private var ready: CheckedContinuation<URL, any Error>?
    private var address: URL?
    private let state: () -> String?
    private let onCallback: (URL) -> Void
    private var isDelivered = false
    private var isStopped = false

    /// - Parameter state: o segredo da tentativa atual; um retorno sem ele é ignorado.
    init(state: @escaping () -> String?, onCallback: @escaping (URL) -> Void) {
        self.state = state
        self.onCallback = onCallback
    }

    func start() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            ready = continuation
            listen(on: .any)
        }
    }

    /// Abre de novo na mesma porta: a página de login já tem o endereço.
    func reopen() {
        guard !isStopped, !isDelivered, let port = address?.port.flatMap({ NWEndpoint.Port(rawValue: UInt16($0)) }) else { return }
        listener?.cancel()
        listen(on: port)
    }

    func stop() {
        isStopped = true
        listener?.cancel()
        listener = nil
        finishStart(.failure(CancellationError()))
        connections.values.forEach { $0.cancel() }
        connections.removeAll()
    }

    private func listen(on port: NWEndpoint.Port) {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: port)
        parameters.allowLocalEndpointReuse = true
        let listener: NWListener
        do { listener = try NWListener(using: parameters) } catch { return failed(error) }
        self.listener = listener
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            MainActor.assumeIsolated {
                guard let self, let listener, self.listener === listener else { return }
                switch state {
                case .ready:
                    if self.address == nil {
                        self.address = URL(string: "http://127.0.0.1:\(listener.port?.rawValue ?? 0)/auth/callback")!
                    }
                    if let address = self.address { self.finishStart(.success(address)) }
                case .failed(let error): self.failed(error)
                default: break
                }
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.accept(connection) }
        }
        listener.start(queue: .main)
    }

    private func failed(_ error: any Error) {
        listener?.cancel()
        listener = nil
        guard address != nil else { return finishStart(.failure(error)) }
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if self?.listener == nil { self?.reopen() }
        }
    }

    private func finishStart(_ result: Result<URL, any Error>) {
        ready?.resume(with: result)
        ready = nil
    }

    private func accept(_ connection: NWConnection) {
        guard connections.count < 8 else { return connection.cancel() }
        let id = UUID()
        connections[id] = connection
        connection.start(queue: .main)
        receive(connection, id: id, data: Data())
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            self?.close(id)
        }
    }

    private func receive(_ connection: NWConnection, id: UUID, data: Data) {
        let limit = 16 * 1024
        connection.receive(minimumIncompleteLength: 1, maximumLength: limit) { [weak self] chunk, _, ended, error in
            MainActor.assumeIsolated {
                guard let self, self.connections[id] != nil else { return }
                let data = data + (chunk ?? Data())
                guard data.count <= limit, error == nil else { return self.close(id) }
                guard let end = data.range(of: Data("\r\n\r\n".utf8)) else {
                    return ended ? self.close(id) : self.receive(connection, id: id, data: data)
                }
                let callback = self.callback(in: String(decoding: data[..<end.lowerBound], as: UTF8.self))
                self.answer(connection, id: id, isValid: callback != nil)
                if let callback {
                    self.isDelivered = true
                    self.onCallback(callback)
                }
            }
        }
    }

    private func callback(in request: String) -> URL? {
        let line = request.prefix { !$0.isNewline }.split(separator: " ")
        guard !isDelivered, let address, let state = state(), line.count == 3, line[0] == "GET", line[1].hasPrefix("/auth/callback?"),
            let url = URL(string: String(line[1]), relativeTo: address)?.absoluteURL,
            url.host == address.host, url.port == address.port, url.path == address.path,
            URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.filter({ $0.name == "state" }).map(\.value) == [state]
        else { return nil }
        return url
    }

    private func answer(_ connection: NWConnection, id: UUID, isValid: Bool) {
        let body = isValid ? "Pronto. Volte ao Dieta Simples." : "Retorno inválido."
        let head = """
            HTTP/1.1 \(isValid ? "200 OK" : "400 Bad Request")\r
            Content-Type: text/plain; charset=utf-8\r
            Cache-Control: no-store\r
            Connection: close\r
            Content-Length: \(body.utf8.count)\r
            \r\n
            """
        connection.send(
            content: Data((head + body).utf8),
            completion: .contentProcessed { [weak self] _ in MainActor.assumeIsolated { self?.close(id) } })
    }

    private func close(_ id: UUID) { connections.removeValue(forKey: id)?.cancel() }
}
