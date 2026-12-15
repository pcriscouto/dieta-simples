import Foundation
import Observation

/// Abre a página de login. Cada plataforma tem a sua.
@MainActor
public protocol ChatGPTBrowser: AnyObject {
    /// - Parameter onClose: a pessoa fechou a página.
    func open(_ address: URL, onClose: @escaping @MainActor () -> Void)
    func close()
}

/// A conta do ChatGPT da pessoa. Todo pedido conta no plano dela.
@MainActor @Observable
public final class ChatGPTSession {
    public private(set) var isSigningIn = false
    public private(set) var models: [ChatGPTModel] = []
    private var vault = ChatGPTVault()

    @ObservationIgnored private let store: any ChatGPTStore
    @ObservationIgnored private let service: any ChatGPTService
    @ObservationIgnored private let browser: any ChatGPTBrowser
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var isLoaded = false
    /// O Keychain recusou a última gravação, como com o iPhone bloqueado.
    @ObservationIgnored private var isUnsaved = false
    @ObservationIgnored private var loopback: Loopback?
    /// O último login com a conta conhecida não deu certo: o próximo começa do zero, para ninguém ficar preso fora.
    @ObservationIgnored private var startsOver = false
    @ObservationIgnored private var callback: CheckedContinuation<URL, any Error>?
    #if DEBUG
        /// A conta que entra sem navegador nos testes de interface.
        @ObservationIgnored var rehearsal: ChatGPTAccount?
    #endif
    @ObservationIgnored private var refreshing: Task<ChatGPTTokens, any Error>?

    public convenience init(browser: any ChatGPTBrowser) {
        self.init(store: ChatGPTKeychain(), service: ChatGPTClient(), browser: browser)
    }

    init(
        store: any ChatGPTStore, service: any ChatGPTService, browser: any ChatGPTBrowser,
        now: @escaping () -> Date = { .now }
    ) {
        (self.store, self.service, self.browser, self.now) = (store, service, browser, now)
        load()
    }

    public var isConnected: Bool { vault.account?.tokens != nil }
    public var email: String? { vault.account?.email }
    /// O aviso de que os pedidos contam no plano aparece uma vez só.
    public var needsNotice: Bool { isConnected && !vault.hasSeenNotice }
    /// O modelo escolhido pela pessoa. `nil` usa o primeiro da lista da OpenAI.
    public var model: String? { vault.account?.model }

    /// O iPhone bloqueado não deixa ler o Keychain, e um widget pode abrir o app assim: tenta de novo depois.
    public func load() {
        if isUnsaved { persist() }
        guard !isLoaded, let saved = try? store.load() ?? ChatGPTVault() else { return }
        vault = saved
        isLoaded = true
    }

    public func noticeSeen() { try? change { $0.hasSeenNotice = true } }

    public func choose(model: String?) { try? change { $0.account?.model = model } }

    public func loadModels() async throws {
        models = try await withAccess { try await service.models(access: $0) }
    }

    // MARK: Entrar e sair

    public func signIn() async throws {
        guard !isSigningIn else { return }
        isSigningIn = true
        defer { isSigningIn = false }
        load()
        let known = startsOver ? nil : vault.account
        do {
            try await signIn(known: known)
            startsOver = false
        } catch {
            if known != nil, error as? ChatGPTFailure != .offline { startsOver = true }
            throw error
        }
    }

    private func signIn(known: ChatGPTAccount?) async throws {
        #if DEBUG
            if let rehearsal { return try change { $0.account = rehearsal } }
        #endif
        // Grava antes de sair do app: o endereço do aparelho precisa ser o mesmo da próxima vez.
        try change { _ in }
        var state: String?
        let loopback = Loopback { state } onCallback: { [weak self] in self?.finish(.success($0)) }
        self.loopback = loopback
        defer {
            self.loopback = nil
            loopback.stop()
            browser.close()
        }
        let redirect: URL
        do { redirect = try await loopback.start() } catch {
            throw ChatGPTFailure.signIn("Não consegui abrir o login. Tente de novo.")
        }
        let attempt = ChatGPTSignIn(redirect: redirect, known: known)
        state = attempt.state
        let returned = try attempt.read(try await open(attempt.address(hostID: vault.hostID)))
        browser.close()

        let reply = try await service.exchange(
            code: returned.code, clientID: returned.clientID, verifier: attempt.verifier, redirect: redirect)
        let identity = try ChatGPTIdentity.verify(
            reply.id_token ?? "", clientID: returned.clientID, nonce: attempt.nonce, keys: try await service.signingKeys(),
            now: now())
        let tokens = try reply.tokens(now: now())
        guard tokens.canUsePlan else { throw ChatGPTFailure.notEligible }
        let isSame = vault.account?.subject == identity.subject
        try change {
            $0.account = ChatGPTAccount(
                clientID: returned.clientID, subject: identity.subject, email: identity.email, tokens: tokens,
                model: isSame ? $0.account?.model : nil)
        }
        models = []
    }

    /// O iOS fecha o endereço local de um app parado, e é comum sair para buscar um código de confirmação.
    public func resumeSignIn() { loopback?.reopen() }

    public func cancelSignIn() { finish(.failure(ChatGPTFailure.cancelled)) }

    private func open(_ address: URL) async throws -> URL {
        let timeout = Task { [weak self] in
            try await Task.sleep(for: .seconds(300))
            self?.finish(.failure(ChatGPTFailure.signIn("O login demorou demais. Tente de novo.")))
        }
        defer { timeout.cancel() }
        return try await withCheckedThrowingContinuation { continuation in
            callback = continuation
            browser.open(address) { [weak self] in self?.cancelSignIn() }
        }
    }

    private func finish(_ result: Result<URL, any Error>) {
        callback?.resume(with: result)
        callback = nil
    }

    /// Sai deste iPhone mesmo sem internet.
    /// - Returns: se a OpenAI confirmou a saída.
    @discardableResult public func signOut() async throws -> Bool {
        refreshing?.cancel()
        refreshing = nil
        let account = vault.account
        try change { $0.account = nil }
        models = []
        guard let account, let token = account.tokens?.refresh else { return true }
        return (try? await service.revoke(token, clientID: account.clientID)) != nil
    }

    // MARK: Pedir

    /// Um pedido sem conversa.
    public func respond(
        instructions: String, input: [ChatGPTInput], onText: @escaping @MainActor @Sendable (String) -> Void
    ) async throws -> String {
        try await respond(instructions: instructions, messages: [ChatGPTMessage(.user, input)], onText: onText)
    }

    /// - Parameter onText: o texto até agora, a cada pedaço que chega.
    public func respond(
        instructions: String, messages: [ChatGPTMessage], onText: @escaping @MainActor @Sendable (String) -> Void
    ) async throws -> String {
        try await withAccess { token in
            if models.isEmpty { models = try await service.models(access: token) }
            return try await service.respond(
                access: token, model: try usableModel(), instructions: instructions, messages: messages, onText: onText)
        }
    }

    private func usableModel() throws -> String {
        let names = models.map(\.id)
        guard let model = model.flatMap({ names.contains($0) ? $0 : nil }) ?? names.first else {
            throw ChatGPTFailure.notEligible
        }
        return model
    }

    /// O token pode ter sido recusado antes da hora. Renova uma vez; se não der, a sessão terminou mesmo.
    private func withAccess<Answer: Sendable>(_ work: (String) async throws -> Answer) async throws -> Answer {
        let token = try await access()
        do { return try await work(token) } catch ChatGPTFailure.expired {
            let renewed = try await access(refusing: token)
            do { return try await work(renewed) } catch ChatGPTFailure.expired {
                // Sem isto, o app diria "entre de novo" sem mostrar por onde.
                if vault.account?.tokens?.access == renewed { endSession() }
                throw ChatGPTFailure.expired
            }
        }
    }

    private func endSession() {
        vault.account?.tokens = nil
        persist()
    }

    private func access(refusing refused: String? = nil) async throws -> String {
        guard let account = vault.account, let tokens = account.tokens else { throw ChatGPTFailure.expired }
        if tokens.access != refused, tokens.expiresAt.timeIntervalSince(now()) > 60 { return tokens.access }
        // Cada renovação inutiliza a anterior, então duas ao mesmo tempo derrubariam a sessão.
        if let refreshing { return try await refreshing.value.access }
        let task = Task { [service, now] in
            guard let refresh = tokens.refresh else { throw ChatGPTFailure.expired }
            return try await service.refresh(refresh, clientID: account.clientID).tokens(after: tokens, now: now())
        }
        refreshing = task
        defer { refreshing = nil }
        do {
            let renewed = try await task.value
            // A pessoa pode ter saído enquanto isso.
            guard vault.account?.tokens == tokens else { throw ChatGPTFailure.cancelled }
            vault.account?.tokens = renewed
            persist()
            return renewed.access
        } catch ChatGPTFailure.expired {
            if vault.account?.tokens == tokens { endSession() }
            throw ChatGPTFailure.expired
        }
    }

    private func change(_ edit: (inout ChatGPTVault) -> Void) throws {
        var next = vault
        edit(&next)
        try store.save(next)
        (vault, isUnsaved) = (next, false)
    }

    /// Guarda o que já vale. O token renovado é o único que resta: se não der agora, continua na memória e `load` tenta de novo.
    private func persist() { isUnsaved = (try? store.save(vault)) == nil }
}
