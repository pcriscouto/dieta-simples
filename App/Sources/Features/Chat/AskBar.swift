import SwiftUI

/// "Peça ou conte", sobre o menu de abas: a Conversa a um toque de qualquer aba, já pronta para escrever ou para ouvir.
struct AskBar: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let onOpen: (Conversation.Opening) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button { onOpen(.write) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles").foregroundStyle(.leaf)
                    // Recolhido ao lado das abas, o espaço é curto: fica só o símbolo e o microfone.
                    if placement != .inline { Text("Peça ou conte").foregroundStyle(.muted) }
                }
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.leading, 16)
                .contentShape(.rect)
            }
            .accessibilityLabel("Peça ou conte")
            .accessibilityHint("Abre a Conversa para escrever")
            Button { onOpen(.talk) } label: {
                Image(systemName: "mic.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.leaf)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Falar com o ChatGPT")
            .padding(.trailing, 6)
        }
        .buttonStyle(.plain)
    }
}

extension View {
    /// Só a partir do iOS 26.1 o acessório some sem deixar uma cápsula vazia.
    @ViewBuilder func askBar(isEnabled: Bool, onOpen: @escaping (Conversation.Opening) -> Void) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: isEnabled) { AskBar(onOpen: onOpen) }
        } else {
            self
        }
    }
}
