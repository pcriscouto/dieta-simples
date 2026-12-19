import SwiftUI

extension EnvironmentValues {
    /// Leva um pedido pronto para a Conversa e abre a aba. `nil` sem o ChatGPT conectado.
    @Entry var askChatGPT: ((String) -> Void)?
}

/// O pé do app: as abas numa pílula e, ao lado, "Peça ou conte", que abre a Conversa pronta para escrever ou já ouvindo.
/// Na Conversa e sem o ChatGPT, ficam só as abas.
struct Dock: View {
    let tabs: [AppTab]
    @Binding var selection: AppTab
    /// `nil` quando o pedido não cabe aqui.
    let onOpen: ((Conversation.Opening) -> Void)?
    @Namespace private var glass

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    ForEach(tabs, id: \.self) { tab in button(tab) }
                }
                .padding(5)
                .glassEffect(.regular.tint(.white.opacity(0.82)), in: .capsule)
                .shadow(color: .ink.opacity(0.08), radius: 16, y: 6)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Abas")
                if let onOpen { ask(onOpen) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
    }

    private func button(_ tab: AppTab) -> some View {
        let isOn = selection == tab
        return Button { selection = tab } label: {
            VStack(spacing: 2) {
                tab.icon.font(.system(size: 19, weight: .medium)).frame(height: 24)
                Text(tab.rawValue).font(.caption2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(isOn ? Color.white : .ink)
            .frame(width: tabs.count > 2 && onOpen != nil ? 56 : 64, height: 52)
            .background {
                if isOn { Capsule().fill(Color.leaf).matchedGeometryEffect(id: "aba", in: glass) }
            }
            .contentShape(.capsule)
        }
        .animation(.spring(duration: 0.4, bounce: 0.2), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .buttonStyle(.plain)
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func ask(_ onOpen: @escaping (Conversation.Opening) -> Void) -> some View {
        HStack(spacing: 4) {
            Button { onOpen(.write) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").foregroundStyle(.leaf)
                    Text("Peça ou conte").foregroundStyle(.muted).lineLimit(1).minimumScaleFactor(0.7)
                }
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .padding(.leading, 14)
                .contentShape(.rect)
            }
            .accessibilityLabel("Peça ou conte")
            .accessibilityHint("Abre a Conversa para escrever")
            Button { onOpen(.talk) } label: {
                Image(systemName: "mic.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Color.leaf, in: .circle)
                    .contentShape(.circle)
            }
            .accessibilityLabel("Falar com o ChatGPT")
            .padding(.trailing, 6)
        }
        .buttonStyle(.plain)
        .frame(height: 62)
        .glassEffect(.regular.tint(.white.opacity(0.9)), in: .capsule)
        .shadow(color: .ink.opacity(0.08), radius: 16, y: 6)
    }
}
