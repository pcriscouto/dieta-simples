import DietApplication
import SwiftUI

/// Os lugares da faixa do dia lado a lado: arrastar para os lados passa de um para o outro. Com tudo resolvido, o fim do dia é a última página.
struct MealPager<Card: View, Ending: View>: View {
    let stops: [DayStop]
    /// `nil` é o fim do dia.
    @Binding var selection: DayStop.ID?
    let hasEnding: Bool
    @ViewBuilder let card: (DayStop) -> Card
    @ViewBuilder let ending: Ending

    @State private var position = ScrollPosition(idType: Page.self)
    /// A página que ocupa a tela.
    @State private var visible: Page?
    @State private var isSwiping = false
    /// Quanto o arrasto passou da primeira ou da última página: negativo antes da primeira, positivo depois da última.
    @State private var overscroll: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private nonisolated enum Page: Hashable, Sendable { case stop(DayStop.ID), ending }

    /// A página aberta e a ordem de todas: o "+" anda quando a hora dele muda.
    private nonisolated struct Place: Equatable {
        let page: Page
        let order: [DayStop.ID]
    }

    private var current: Page { selection.map(Page.stop) ?? .ending }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(stops) { stop in page(.stop(stop.id)) { card(stop) } }
                if hasEnding { page(.ending) { ending } }
            }
            .frame(maxHeight: .infinity)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition($position)
        .onAppear { position.scrollTo(id: current) }
        .onScrollPhaseChange { _, phase in isSwiping = [.tracking, .interacting, .decelerating].contains(phase) }
        // Só o gesto escolhe: quando um cartão muda de lugar, a rolagem passa por outros sozinha.
        .onScrollTargetVisibilityChange(idType: Page.self, threshold: 0.6) { pages in
            visible = pages.first
            guard isSwiping, let page = visible, page != current else { return }
            if case .stop(let id) = page { selection = id } else { selection = nil }
        }
        .onChange(of: Place(page: current, order: stops.map(\.id))) { old, new in
            // O gesto já trouxe a página até aqui.
            if old.order == new.order, visible == new.page { return }
            withAnimation(.spring(duration: 0.45)) { position.scrollTo(id: new.page) }
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            let first = -geometry.contentInsets.leading
            let last = geometry.contentSize.width - geometry.containerSize.width + geometry.contentInsets.trailing
            let x = geometry.contentOffset.x
            return x < first ? x - first : x > last ? x - last : 0
        } action: { _, beyond in
            overscroll = reduceMotion ? 0 : beyond
        }
        // Na ponta da fila, o cartão estica para o lado do dedo e achata um pouco, e volta com a mola da rolagem.
        .scaleEffect(
            x: 1 + min(abs(overscroll), 160) / 900, y: 1 - min(abs(overscroll), 160) / 1800,
            anchor: overscroll < 0 ? .leading : .trailing)
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: current)
    }

    /// Só a página aberta existe para o VoiceOver; as outras abrem pela faixa de pratos.
    private func page(_ page: Page, @ViewBuilder content: () -> some View) -> some View {
        // Cada página com a margem dela: as vizinhas só aparecem no arrasto, inteiras.
        content()
            .padding(.horizontal, 16)
            .containerRelativeFrame(.horizontal)
            .modifier(SpringyPage(isMoving: !reduceMotion))
            .accessibilityHidden(page != current)
            .id(page)
    }
}

/// O cartão que sai encolhe, inclina para o lado aonde vai e apaga um pouco; o que entra faz o inverso.
private struct SpringyPage: ViewModifier {
    let isMoving: Bool

    func body(content: Content) -> some View {
        let tilt = isMoving ? 1.0 : 0
        content.scrollTransition(.interactive, axis: .horizontal) { content, phase in
            let away = tilt * min(abs(phase.value), 1)
            return content
                .scaleEffect(1 - away * 0.08)
                // Gira pela borda que dá para o vizinho: só a outra ponta se mexe, e os dois cartões nunca se encostam.
                .rotation3DEffect(
                    .degrees(tilt * phase.value * -9), axis: (x: 0, y: 1, z: 0),
                    anchor: phase.value < 0 ? .trailing : .leading, perspective: 0.6)
                .opacity(1 - away * 0.3)
        }
    }
}
