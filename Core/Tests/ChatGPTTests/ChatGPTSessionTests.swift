import Foundation
import Security
import Testing

@testable import ChatGPT

@MainActor
struct ChatGPTSessionTests {
    let store = MemoryStore()
    let service = FakeService()

    private func session(_ browser: FakeBrowser = FakeBrowser(), now: @escaping () -> Date = { .now }) -> ChatGPTSession {
        ChatGPTSession(store: store, service: service, browser: browser, now: now)
    }

    @Test func signsInThroughTheLocalAddressAndKeepsTheAccount() async throws {
        let session = session(FakeBrowser(service))
        #expect(!session.isConnected)
        try await session.signIn()
        #expect(session.isConnected)
        #expect(session.email == "voce@email.com")
        #expect(session.needsNotice)
        session.noticeSeen()

        // Ao abrir o app de novo.
        let reopened = self.session()
        #expect(reopened.isConnected)
        #expect(!reopened.needsNotice)
    }

    @Test func closingThePageCancels() async {
        let session = session(FakeBrowser(closes: true))
        await #expect(throws: ChatGPTFailure.cancelled) { try await session.signIn() }
        #expect(!session.isConnected)
        #expect(!session.isSigningIn)
    }

    @Test func refusesAnIdentityFromAnotherAttempt() async {
        service.nonce = "outro"
        let session = session(FakeBrowser(service, keepsNonce: false))
        await #expect { try await session.signIn() } throws: {
            if case .signIn = $0 as? ChatGPTFailure { true } else { false }
        }
        #expect(!session.isConnected)
    }

    @Test func withoutPlanAccessThereIsNoLogin() async {
        service.scope = "openid email"
        let session = session(FakeBrowser(service))
        await #expect(throws: ChatGPTFailure.notEligible) { try await session.signIn() }
        #expect(!session.isConnected)
    }

    @Test func renewsAnOldSessionOnlyOnce() async throws {
        var clock = Date.now
        let session = session(FakeBrowser(service), now: { clock })
        try await session.signIn()
        clock += 3600
        async let first = session.respond(instructions: "", input: []) { _ in }
        async let second = session.respond(instructions: "", input: []) { _ in }
        _ = try await (first, second)
        #expect(service.refreshes == ["renova-0"])
        // O próximo pedido usa o token novo, e a próxima renovação, o que veio com ele.
        clock += 3600
        _ = try await session.respond(instructions: "", input: []) { _ in }
        #expect(service.refreshes == ["renova-0", "renova-1"])
        #expect(try store.load()?.account?.tokens?.refresh == "renova-2")
    }

    @Test func anEndedSessionAsksForTheSameAccount() async throws {
        let browser = FakeBrowser(service)
        let session = session(browser)
        try await session.signIn()
        service.answer = .failure(.expired)
        service.canRefresh = false
        await #expect(throws: ChatGPTFailure.expired) { try await session.respond(instructions: "", input: []) { _ in } }
        #expect(!session.isConnected)
        try await session.signIn()
        #expect(browser.address?.contains("client_id=cliente-1") == true)
        #expect(session.isConnected)
    }

    /// A lista de modelos é o primeiro pedido depois de abrir o app: o token recusado aparece ali.
    @Test func aTokenRefusedEarlyIsRenewed() async throws {
        let session = session(FakeBrowser(service))
        try await session.signIn()
        service.refused = ["acesso-0"]
        #expect(try await session.respond(instructions: "", input: []) { _ in } == "ok")
        #expect(service.refreshes == ["renova-0"])
    }

    @Test func aSessionRefusedAfterRenewingEnds() async throws {
        let session = session(FakeBrowser(service))
        try await session.signIn()
        service.answer = .failure(.expired)
        await #expect(throws: ChatGPTFailure.expired) { try await session.respond(instructions: "", input: []) { _ in } }
        #expect(!session.isConnected)
        #expect(session.email != nil)
    }

    /// A conta conhecida pode ter sido apagada na OpenAI: a segunda tentativa não insiste nela.
    @Test func aFailedReturnStartsOver() async throws {
        let browser = FakeBrowser(service)
        let session = session(browser)
        try await session.signIn()
        service.answer = .failure(.expired)
        await #expect(throws: ChatGPTFailure.expired) { try await session.respond(instructions: "", input: []) { _ in } }
        browser.closes = true
        await #expect(throws: ChatGPTFailure.cancelled) { try await session.signIn() }
        #expect(browser.address?.contains("client_id=cliente-1") == true)
        browser.closes = false
        try await session.signIn()
        #expect(browser.address?.contains("client_id=dynamic_agent_client") == true)
    }

    /// Com o iPhone bloqueado, o Keychain recusa: o token novo continua valendo e é guardado depois.
    @Test func aRenewalSurvivesALockedPhone() async throws {
        var clock = Date.now
        let session = session(FakeBrowser(service), now: { clock })
        try await session.signIn()
        clock += 3600
        store.isLocked = true
        _ = try await session.respond(instructions: "", input: []) { _ in }
        store.isLocked = false
        #expect(try store.load()?.account?.tokens?.refresh == "renova-0")
        session.load()
        #expect(try store.load()?.account?.tokens?.refresh == "renova-1")
    }

    @Test func theLocalAddressReopensOnTheSamePort() async throws {
        var received: URL?
        let loopback = Loopback { "segredo" } onCallback: { received = $0 }
        defer { loopback.stop() }
        let address = try await loopback.start()
        for _ in 0..<3 {
            loopback.reopen()
            try await Task.sleep(for: .milliseconds(500))
        }
        _ = try await URLSession.shared.data(from: URL(string: "\(address)?state=segredo&code=abc")!)
        #expect(received?.port == address.port)
    }

    @Test func theLimitKeepsTheLogin() async throws {
        let session = session(FakeBrowser(service))
        try await session.signIn()
        service.answer = .failure(.limitReached)
        await #expect(throws: ChatGPTFailure.limitReached) { try await session.respond(instructions: "", input: []) { _ in } }
        #expect(session.isConnected)
    }

    @Test func usesTheFirstModelOrTheChosenOne() async throws {
        let session = session(FakeBrowser(service))
        try await session.signIn()
        _ = try await session.respond(instructions: "", input: []) { _ in }
        session.choose(model: "pequeno")
        _ = try await session.respond(instructions: "", input: []) { _ in }
        // Um modelo que saiu da lista volta para o automático.
        session.choose(model: "antigo")
        _ = try await session.respond(instructions: "", input: []) { _ in }
        #expect(service.usedModels == ["grande", "pequeno", "grande"])
    }

    @Test func signingOutForgetsTheAccountEvenOffline() async throws {
        let session = session(FakeBrowser(service))
        try await session.signIn()
        service.canRevoke = false
        #expect(try await session.signOut() == false)
        #expect(!session.isConnected)
        #expect(try store.load()?.account == nil)
    }
}

// MARK: Peças de teste

final class MemoryStore: ChatGPTStore, @unchecked Sendable {
    private var vault: ChatGPTVault?
    func load() throws -> ChatGPTVault? { vault }
    var isLocked = false
    func save(_ vault: ChatGPTVault) throws {
        if isLocked { throw ChatGPTFailure.keychain }
        self.vault = vault
    }
}

/// Faz o papel da página da OpenAI: devolve a pessoa para o endereço local.
@MainActor
final class FakeBrowser: ChatGPTBrowser {
    private let service: FakeService?
    var closes: Bool
    private let keepsNonce: Bool
    private(set) var address: String?

    init(_ service: FakeService? = nil, closes: Bool = false, keepsNonce: Bool = true) {
        (self.service, self.closes, self.keepsNonce) = (service, closes, keepsNonce)
    }

    func open(_ address: URL, onClose: @escaping @MainActor () -> Void) {
        self.address = address.absoluteString
        if closes { return onClose() }
        let items = URLComponents(url: address, resolvingAgainstBaseURL: false)!.queryItems!
        func value(_ name: String) -> String { items.first { $0.name == name }!.value! }
        if keepsNonce { service?.nonce = value("nonce") }
        let back = URL(string: "\(value("redirect_uri"))?code=abc&client_id=cliente-1&state=")!
        Task {
            // Um retorno com outro segredo é recusado, e o certo continua valendo.
            let (_, wrong) = try await URLSession.shared.data(from: URL(string: back.absoluteString + "errado")!)
            #expect((wrong as? HTTPURLResponse)?.statusCode == 400)
            _ = try await URLSession.shared.data(from: URL(string: back.absoluteString + value("state"))!)
        }
    }

    func close() {}
}

final class FakeService: ChatGPTService, @unchecked Sendable {
    var nonce = ""
    var scope: String? = "openid email offline_access \(ChatGPTTokens.planScope)"
    var answer: Result<String, ChatGPTFailure> = .success("ok")
    var canRefresh = true
    var refused: Set<String> = []
    var canRevoke = true
    private(set) var refreshes: [String] = []
    private(set) var usedModels: [String] = []
    private let key: SecKey

    init() {
        key = SecKeyCreateRandomKey([kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048] as CFDictionary, nil)!
    }

    private func reply(_ number: Int, identity: String? = nil) -> ChatGPTTokenReply {
        ChatGPTTokenReply(
            access_token: "acesso-\(number)", refresh_token: "renova-\(number)", id_token: identity, token_type: "Bearer",
            expires_in: 3600, scope: scope)
    }

    func exchange(code: String, clientID: String, verifier: String, redirect: URL) async throws -> ChatGPTTokenReply {
        let claims: [String: Any] = [
            "iss": ChatGPTClient.issuer, "sub": "pessoa-1", "aud": clientID, "nonce": nonce, "email": "voce@email.com",
            "exp": Date.now.timeIntervalSince1970 + 600,
        ]
        let parts = [
            Data(#"{"alg":"RS256","kid":"k1"}"#.utf8).base64URL,
            try JSONSerialization.data(withJSONObject: claims).base64URL,
        ].joined(separator: ".")
        let signature = SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data(parts.utf8) as CFData, nil)! as Data
        return reply(0, identity: "\(parts).\(signature.base64URL)")
    }

    func refresh(_ token: String, clientID: String) async throws -> ChatGPTTokenReply {
        guard canRefresh else { throw ChatGPTFailure.expired }
        refreshes.append(token)
        try await Task.sleep(for: .milliseconds(30))
        return reply(refreshes.count)
    }

    func revoke(_ token: String, clientID: String) async throws { if !canRevoke { throw ChatGPTFailure.offline } }

    func signingKeys() async throws -> [ChatGPTSigningKey] {
        // PKCS#1 de 2048 bits: cabeçalho, módulo de 257 bytes (com o zero à esquerda) e expoente.
        let der = SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(key)!, nil)! as Data
        return [
            ChatGPTSigningKey(
                kty: "RSA", kid: "k1", alg: "RS256", use: "sig", n: Data(der[9..<265]).base64URL, e: Data(der.suffix(3)).base64URL)
        ]
    }

    func models(access: String) async throws -> [ChatGPTModel] {
        if refused.contains(access) { throw ChatGPTFailure.expired }
        return [ChatGPTModel(id: "grande", name: "Grande"), ChatGPTModel(id: "pequeno", name: "Pequeno")]
    }

    func respond(
        access: String, model: String, instructions: String, messages: [ChatGPTMessage],
        onText: @MainActor @Sendable (String) -> Void
    ) async throws -> String {
        usedModels.append(model)
        return try answer.get()
    }
}
