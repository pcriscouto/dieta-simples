import AuthenticationServices
import ChatGPT
import UIKit

/// A página de login da OpenAI, no navegador do sistema: o app não vê a senha.
final class ChatGPTPage: NSObject, ChatGPTBrowser, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    /// Conta as páginas abertas: o aviso de uma antiga não cancela o login novo.
    private var opening = 0

    func open(_ address: URL, onClose: @escaping @MainActor () -> Void) {
        opening += 1
        let current = opening
        // O login volta pelo endereço local, não por este bloco: ele só avisa que a página fechou.
        let session = ASWebAuthenticationSession(url: address, callback: .customScheme("dietasimples-login")) { @Sendable [weak self] _, _ in
            Task { @MainActor in if let self, self.session != nil, self.opening == current { onClose() } }
        }
        session.presentationContextProvider = self
        self.session = session
        if !session.start() { onClose() }
    }

    func close() {
        session?.cancel()
        session = nil
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.lazy.compactMap(\.keyWindow).first ?? ASPresentationAnchor(windowScene: scenes[0])
    }
}
