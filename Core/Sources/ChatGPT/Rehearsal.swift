#if DEBUG
    import Foundation

    extension ChatGPTSession {
        /// Uma conta de mentira para os testes de interface: não abre o navegador nem usa a internet.
        /// - Parameter answer: o que o ChatGPT responde. "limite" faz o uso do plano acabar. Uma linha "---" separa as
        /// respostas de vários pedidos; a última se repete. Uma que termina em "queda" perde a internet ali. `DIETA_RITMO`
        /// são os milissegundos de cada 400 letras.
        public convenience init(rehearsing answer: String) {
            self.init(store: Memory(), service: Actor(script: Script(answer)), browser: NoBrowser())
            rehearsal = ChatGPTAccount(
                clientID: "teste", subject: "teste", email: "voce@email.com",
                tokens: ChatGPTTokens(access: "teste", scopes: [ChatGPTTokens.planScope], expiresAt: .distantFuture))
        }
    }

    private final class Memory: ChatGPTStore, @unchecked Sendable {
        private var vault: ChatGPTVault?
        func load() throws -> ChatGPTVault? { vault }
        func save(_ vault: ChatGPTVault) throws { self.vault = vault }
    }

    private final class NoBrowser: ChatGPTBrowser {
        func open(_ address: URL, onClose: @escaping @MainActor () -> Void) { onClose() }
        func close() {}
    }

    private final class Script: @unchecked Sendable {
        private let lock = NSLock()
        private var answers: [String]

        init(_ text: String) { answers = text.components(separatedBy: "\n---\n") }

        func next() -> String { lock.withLock { answers.count > 1 ? answers.removeFirst() : answers[0] } }
    }

    private struct Actor: ChatGPTService {
        let script: Script

        func exchange(code: String, clientID: String, verifier: String, redirect: URL) async throws -> ChatGPTTokenReply {
            throw ChatGPTFailure.cancelled
        }
        func refresh(_ token: String, clientID: String) async throws -> ChatGPTTokenReply { throw ChatGPTFailure.expired }
        func revoke(_ token: String, clientID: String) async throws {}
        func signingKeys() async throws -> [ChatGPTSigningKey] { [] }
        func models(access: String) async throws -> [ChatGPTModel] { [ChatGPTModel(id: "teste", name: "Teste")] }

        func respond(
            access: String, model: String, instructions: String, messages: [ChatGPTMessage],
            onText: @MainActor @Sendable (String) -> Void
        ) async throws -> String {
            let answer = script.next()
            if answer == "limite" { throw ChatGPTFailure.limitReached }
            let pace = ProcessInfo.processInfo.environment["DIETA_RITMO"].flatMap { Int($0) } ?? 80
            // Devagar, chega de pouco em pouco, como o de verdade.
            let step = max(400 * 80 / max(pace, 80), 8)
            for count in stride(from: 0, to: answer.count, by: step) {
                try? await Task.sleep(for: .milliseconds(80))
                if Task.isCancelled { throw ChatGPTFailure.cancelled }
                await onText(String(answer.prefix(count)))
            }
            if answer.hasSuffix("queda") { throw ChatGPTFailure.offline }
            return answer
        }
    }
#endif
