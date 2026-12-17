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

    private nonisolated enum Page: Hashable, Sendable { case stop(DayStop.ID), ending }

    /// A página aberta e a ordem de todas: o "+" anda quando a hora dele muda.
    private nonisolated struct Place: Equatable {
        let page: Page
        let order: [DayStop.ID]
    }

    private var current: Page { selection.map(Page.stop) ?? .ending }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(stops) { stop in page(.stop(stop.id)) { card(stop) } }
                if hasEnding { page(.ending) { ending } }
            }
            .frame(maxHeight: .infinity)
            .scrollTargetLayout()
        }
        // As bordas das vizinhas aparecem: dá para ver que há mais para os lados.
        .contentMargins(.horizontal, 16, for: .scrollContent)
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
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: current)
    }

    /// Só a página aberta existe para o VoiceOver; as outras abrem pela faixa de pratos.
    private func page(_ page: Page, @ViewBuilder content: () -> some View) -> some View {
        content()
            .containerRelativeFrame(.horizontal)
            .accessibilityHidden(page != current)
            .id(page)
    }
}
