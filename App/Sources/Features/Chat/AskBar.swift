import SwiftUI

extension EnvironmentValues {
    /// Leva um pedido pronto para a Conversa e abre a aba. `nil` sem o ChatGPT conectado.
    @Entry var askChatGPT: ((String) -> Void)?
}

/// O pé do app, em vidro: Hoje e Plano numa pílula e, ao lado, "Peça ou conte".
/// Tocar no pedido faz ele mesmo crescer até virar a Conversa, enquanto as abas se recolhem; fechar faz a Conversa
/// encolher de volta para dentro dele. A aba aberta traz o nome; a outra, só o ícone. Sem o ChatGPT, ficam só as abas.
struct Dock<Chat: View>: View {
    let tabs: [AppTab]
    @Binding var selection: AppTab
    let isOpen: Bool
    /// A Conversa na altura toda, e não a meio caminho.
    @Binding var isFull: Bool
    /// O teclado está aberto.
    let isWriting: Bool
    /// `nil` sem o ChatGPT.
    let onOpen: ((Conversation.Opening) -> Void)?
    let onClose: () -> Void
    @ViewBuilder let chat: () -> Chat

    @Namespace private var space
    @State private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var motion: Animation { reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.22) }

    /// Onde o pedido está no dock, para a Conversa crescer dali e voltar para lá.
    @State private var pill = CGRect.zero
    /// A Conversa entra logo que a forma começa a abrir, e sai antes de ela fechar.
    @State private var showsChat = false
    /// A forma fica à vista do toque até pousar de volta no dock.
    @State private var showsShape = false

    var body: some View {
        GeometryReader { proxy in
            let panel = panel(proxy)
            let rect = isOpen || pill == .zero ? panel : pill
            ZStack(alignment: .topLeading) {
                // A tela de baixo escurece um pouco; um toque nela fecha.
                Color.ink.opacity(isOpen ? 0.24 : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(isOpen)
                    .onTapGesture(perform: onClose)
                    .accessibilityHidden(true)
                // O dock fica no chão quando o teclado sobe.
                bar.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .ignoresSafeArea(.keyboard)
                    .allowsHitTesting(!isOpen)
                    .accessibilityHidden(isOpen)
                // O próprio pedido, que estica até o cartão e encolhe de volta: nasce sólido no lugar dele,
                // com o "Peça ou conte" e o microfone colados embaixo, que viram o campo da Conversa.
                ZStack(alignment: .bottom) {
                    Color.clear
                    seed.opacity(showsChat ? 0 : 1)
                }
                .frame(width: rect.width, height: rect.height)
                // Sólida, da cor do pedido: é ele que estica, e não um vidro que deixa ver o fundo.
                .background(Color.white, in: RoundedRectangle(cornerRadius: isOpen ? 38 : 31, style: .continuous))
                .shadow(color: .ink.opacity(isOpen ? 0.18 : 0.08), radius: isOpen ? 30 : 16, y: isOpen ? 10 : 6)
                .offset(x: rect.minX, y: rect.minY)
                .opacity(showsShape ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                if isOpen || showsChat {
                    chat()
                        .safeAreaPadding(.bottom, isWriting ? 0 : max(proxy.safeAreaInsets.bottom - 8, 0))
                        .frame(width: panel.width, height: panel.height)
                        .clipShape(RoundedRectangle(cornerRadius: 38, style: .continuous))
                        .overlay(alignment: .top) { handle }
                        .offset(x: panel.minX, y: panel.minY)
                        .opacity(showsChat ? 1 : 0)
                        .blur(radius: showsChat || reduceMotion ? 0 : 6)
                        .offset(y: showsChat || reduceMotion ? 0 : 18)
                        .allowsHitTesting(showsChat)
                        .transition(.identity)
                }
            }
            .coordinateSpace(.named("dock"))
        }
        .onChange(of: isOpen) { _, open in
            if open {
                showsShape = true
                withAnimation(.easeOut(duration: 0.2).delay(reduceMotion ? 0 : 0.1)) { showsChat = true }
            } else {
                withAnimation(.easeIn(duration: 0.1)) { showsChat = false }
                // O pedido de verdade volta quando a forma pousa.
                Task {
                    try? await Task.sleep(for: .milliseconds(reduceMotion ? 200 : 430))
                    if !isOpen { showsShape = false }
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isOpen)
    }

    /// O cartão aberto: a meio caminho, ou na altura toda ao escrever.
    private func panel(_ proxy: GeometryProxy) -> CGRect {
        let bottomInset = proxy.safeAreaInsets.bottom
        let bottom = isWriting ? proxy.size.height - 8 : proxy.size.height + bottomInset - 8
        let top = isFull || isWriting ? 6 : (proxy.size.height + bottomInset) * 0.2
        return CGRect(x: 8, y: top + max(drag, 0), width: proxy.size.width - 16, height: max(bottom - top, 200))
    }

    // MARK: O dock

    private var bar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 2) {
                    ForEach(tabs, id: \.self) { tab in button(tab) }
                }
                // Um verde só, que desliza até a aba escolhida.
                .background {
                    Capsule().fill(Color.leaf.gradient)
                        .shadow(color: .leaf.opacity(0.35), radius: 8, y: 3)
                        .matchedGeometryEffect(id: selection, in: space, isSource: false)
                }
                .padding(5)
                .glassEffect(.regular.interactive(), in: .capsule)
                // As abas se recolhem enquanto o pedido cresce.
                .scaleEffect(isOpen ? 0.82 : 1, anchor: .leading)
                .blur(radius: isOpen && !reduceMotion ? 6 : 0)
                .opacity(isOpen ? 0 : 1)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Abas")
                if let onOpen {
                    ask(onOpen)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("dock")) } action: { pill = $0 }
                        .opacity(showsShape ? 0 : 1)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
        .animation(motion, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func button(_ tab: AppTab) -> some View {
        let isOn = selection == tab
        return Button {
            selection = tab
        } label: {
            HStack(spacing: 7) {
                tab.icon
                    .font(.system(size: 19, weight: isOn ? .semibold : .medium))
                    .frame(width: 24, height: 24)
                if isOn {
                    Text(tab.rawValue)
                        .font(.subheadline.weight(.bold))
                        .fixedSize()
                        .transition(.blurReplace.combined(with: .opacity))
                }
            }
            .foregroundStyle(isOn ? Color.white : .ink.opacity(0.8))
            .padding(.horizontal, isOn ? 16 : 14)
            .frame(height: 52)
            .matchedGeometryEffect(id: tab, in: space)
            .contentShape(.capsule)
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// O que se lê no pedido, sem os botões: vai dentro da forma enquanto ela estica.
    private var seed: some View {
        HStack(spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(.leaf)
                Text("Peça ou conte").foregroundStyle(.ink.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.callout.weight(.medium))
            .padding(.leading, 18)
            Spacer(minLength: 0)
            Image(systemName: "mic.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(Color.leaf.gradient, in: .circle)
                .padding(.trailing, 7)
        }
        .frame(height: 62)
    }

    private func ask(_ onOpen: @escaping (Conversation.Opening) -> Void) -> some View {
        HStack(spacing: 4) {
            Button { onOpen(.write) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(.leaf).symbolEffect(.breathe.pulse, options: .repeat(2))
                    Text("Peça ou conte").foregroundStyle(.ink.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(.callout.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .padding(.leading, 18)
                .contentShape(.rect)
            }
            .accessibilityLabel("Peça ou conte")
            .accessibilityHint("Abre a Conversa")
            Button { onOpen(.talk) } label: {
                Image(systemName: "mic.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Color.leaf.gradient, in: .circle)
                    .shadow(color: .leaf.opacity(0.35), radius: 8, y: 3)
                    .contentShape(.circle)
            }
            .accessibilityLabel("Falar com o ChatGPT")
            .padding(.trailing, 7)
        }
        .buttonStyle(Pressed())
        .frame(height: 62)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    // MARK: A Conversa

    /// Arrastar para cima abre a altura toda; para baixo, volta a meio caminho ou fecha.
    private var handle: some View {
        Capsule().fill(Color.line)
            .frame(width: 38, height: 5)
            .padding(.top, 7)
            .frame(maxWidth: .infinity)
            .frame(height: 22, alignment: .top)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in drag = value.translation.height }
                    .onEnded { value in
                        let pull = value.predictedEndTranslation.height
                        withAnimation(Docking.opening(reduceMotion)) {
                            drag = 0
                            if pull < -80 { isFull = true } else if pull > 140, isFull, !isWriting { isFull = false }
                        }
                        if pull > 140, !isFull || isWriting { onClose() }
                    })
            .accessibilityHidden(true)
    }

}

/// As medidas e os tempos do dock, fora dele por ser genérico.
enum Docking {
    /// O espaço que as telas reservam embaixo.
    static let height: CGFloat = 70

    /// Abrir com um pouco de mola; fechar sem ela.
    static func opening(_ reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.48, bounce: 0.26)
    }

    static func closing(_ reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0.12)
    }
}

/// Afunda um pouco sob o dedo e volta com mola.
private struct Pressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: configuration.isPressed)
    }
}
