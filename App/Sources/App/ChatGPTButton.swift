import ChatGPT
import SwiftUI

/// Entra com a conta do ChatGPT.
struct ChatGPTButton: View {
    @Environment(ChatGPTSession.self) private var chatGPT
    /// `nil` ao começar de novo. Desistir não é uma falha.
    let onFailure: (ChatGPTFailure?) -> Void

    var body: some View {
        Button(chatGPT.isSigningIn ? "Entrando" : "Continuar com ChatGPT", action: signIn)
            .buttonStyle(.pill(.black))
            .disabled(chatGPT.isSigningIn)
    }

    private func signIn() {
        onFailure(nil)
        Task {
            do {
                try await chatGPT.signIn()
            } catch ChatGPTFailure.cancelled {
                // A pessoa desistiu: não há o que explicar.
            } catch {
                onFailure(error as? ChatGPTFailure ?? .unavailable)
            }
        }
    }
}
