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
    /// O meio do campo da Conversa, medido dentro dela.
    @State private var composerMid: CGFloat = 0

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
                // O próprio pedido estica até virar a Conversa, e ela já vem dentro dele desde o primeiro quadro:
                // em escala, presa embaixo, com o campo dela no lugar do "Peça ou conte". Nada de cartão vazio.
                let scale = panel.width > 0 ? min(max(rect.width / panel.width, 0.3), 1.2) : 1
                // 0 aberta, 1 no tamanho do pedido: quanto o campo da Conversa desce para cair no meio do pedido.
                let landing = pill.width < panel.width ? min(max((panel.width - rect.width) / (panel.width - pill.width), 0), 1) : 0
                // Sem nunca descer tanto que apareça um vão em cima.
                let drop = composerMid > 0
                    ? min(max((panel.height - composerMid) * scale - rect.height / 2, 0) * landing, max(panel.height * scale - rect.height, 0))
                    : 0
                let radius: CGFloat = isOpen ? 38 : rect.height / 2
                ZStack(alignment: .bottom) {
                    Color.white
                    ZStack {
                        if isOpen || showsShape {
                            chat()
                                .safeAreaPadding(.bottom, isWriting ? 0 : max(proxy.safeAreaInsets.bottom - 8, 0))
                                .transition(.identity)
                        }
                    }
                    .frame(width: panel.width, height: panel.height)
                    .coordinateSpace(.named(ComposerMid.space))
                    .onPreferenceChange(ComposerMid.self) { composerMid = $0 }
                    .scaleEffect(scale, anchor: .bottom)
                    .offset(y: drop)
                    .opacity(showsChat ? 1 : 0)
                    .allowsHitTesting(isOpen && showsChat)
                    .accessibilityHidden(!isOpen)
                    seed.frame(width: rect.width)
                        .opacity(showsChat ? 0 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .frame(width: rect.width, height: rect.height, alignment: .bottom)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(alignment: .top) { handle.opacity(isOpen ? 1 : 0).allowsHitTesting(isOpen) }
                .shadow(color: .ink.opacity(isOpen ? 0.18 : 0.08), radius: isOpen ? 30 : 16, y: isOpen ? 10 : 6)
                .offset(x: rect.minX, y: rect.minY)
                .opacity(showsShape ? 1 : 0)
                .allowsHitTesting(showsShape)
            }
            .coordinateSpace(.named("dock"))
        }
        .onChange(of: isOpen) { _, open in
            if open {
                showsShape = true
                // O campo da Conversa toma o lugar do pedido logo no começo, enquanto ainda são do mesmo tamanho.
                withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.12)) { showsChat = true }
            } else {
                // A Conversa encolhe inteira e só no fim vira de novo o pedido.
                withAnimation(.easeIn(duration: 0.14).delay(reduceMotion ? 0 : 0.16)) { showsChat = false }
                Task {
                    try? await Task.sleep(for: .milliseconds(reduceMotion ? 200 : 400))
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

    /// Arrastar para cima abre a altura toda; para baixo, fecha.
    private var handle: some View {
        Capsule().fill(Color.line)
            .frame(width: 38, height: 5)
            .padding(.top, 7)
            // Pega o dedo numa faixa larga no alto, sem chegar aos botões do título: eles começam uns 23 pontos abaixo da
            // borda, e uma faixa mais alta ficava por cima de "Nova conversa", que deixava de responder.
            .frame(width: 180, height: 20, alignment: .top)
            .contentShape(.rect)
            .frame(maxWidth: .infinity)
            .gesture(
                // Medido na tela: o cartão desce junto com o dedo, e medir nele mesmo faria o puxão parecer curto.
                DragGesture(minimumDistance: 4, coordinateSpace: .global)
                    .onChanged { value in drag = value.translation.height }
                    .onEnded { value in
                        let pull = max(value.predictedEndTranslation.height, value.translation.height)
                        if pull > 120 {
                            // Sai de onde o dedo largou, direto para o pedido.
                            withAnimation(Docking.closing(reduceMotion)) { drag = 0 }
                            onClose()
                        } else {
                            withAnimation(Docking.opening(reduceMotion)) {
                                drag = 0
                                if value.predictedEndTranslation.height < -80 { isFull = true }
                            }
                        }
                    })
            .accessibilityHidden(true)
    }

}

/// O meio do campo da Conversa, para ela encolher até o pedido com o campo no lugar dele.
struct ComposerMid: PreferenceKey {
    static let space = "conversa-aberta"
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// As medidas e os tempos do dock, fora dele por ser genérico.
enum Docking {
    /// O espaço que as telas reservam embaixo.
    static let height: CGFloat = 70

    /// Abrir com um pouco de mola; fechar sem ela.
    static func opening(_ reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.16)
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
