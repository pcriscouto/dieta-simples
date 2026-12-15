import ChatGPT
import SwiftUI

/// Entra com a conta do ChatGPT. Antes, diz o que vai para a OpenAI e espera a pessoa concordar.
struct ChatGPTButton: View {
    @Environment(ChatGPTSession.self) private var chatGPT
    @State private var isAsking = false
    @State private var hasAgreed = false
    /// `nil` ao começar de novo. Desistir não é uma falha.
    let onFailure: (ChatGPTFailure?) -> Void

    var body: some View {
        Button(chatGPT.isSigningIn ? "Entrando" : "Continuar com ChatGPT") { isAsking = true }
            .buttonStyle(.pill(.black))
            .disabled(chatGPT.isSigningIn)
            // A página de login só abre depois que esta folha se fecha.
            .sheet(isPresented: $isAsking, onDismiss: { if hasAgreed { signIn() } }) {
                ChatGPTConsent {
                    hasAgreed = true
                    isAsking = false
                }
            }
    }

    private func signIn() {
        hasAgreed = false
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

private struct ChatGPTConsent: View {
    @Environment(\.dismiss) private var dismiss
    let onAgree: () -> Void

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 16) {
                Text("O que vai para a OpenAI").display(.title).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    item("text.bubble", "O que você escrever ou falar", "A voz vira texto no iPhone")
                    Hairline()
                    item("photo", "Fotos e PDFs", "Só os que você escolher")
                    Hairline()
                    item("fork.knife", "Dieta, vitaminas e marcas", "Na Conversa. Você pode desligar")
                }
                .background(Color.ground, in: .rect(cornerRadius: 22))
                Text("A OpenAI, dona do ChatGPT, recebe esses dados para responder. [Política da OpenAI](\(URL.openAIPrivacy.absoluteString)) e [do app](\(URL.privacy.absoluteString)).")
                    .font(.footnote).foregroundStyle(.muted).padding(.horizontal, 4)
                VStack(spacing: 6) {
                    Button("Concordar e entrar", action: onAgree).display(.title3).buttonStyle(.pill(.filled))
                    Button("Agora não") { dismiss() }.font(.body.weight(.semibold)).buttonStyle(.pill(.plain, height: 44))
                }
            }
            .tint(.leaf)
        }
    }

    private func item(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.leaf).frame(width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.subheadline).foregroundStyle(.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
