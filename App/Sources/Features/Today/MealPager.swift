import DietDomain
import SwiftUI

/// As refeições lado a lado: arrastar para os lados passa de uma para a outra. Com tudo resolvido, o fim do dia é a última página.
struct MealPager<Card: View, Ending: View>: View {
    let meals: [DayOverview.MealEntry]
    /// `nil` é o fim do dia.
    @Binding var selection: DayOverview.MealEntry.ID?
    let hasEnding: Bool
    @ViewBuilder let card: (DayOverview.MealEntry) -> Card
    @ViewBuilder let ending: Ending

    /// A página na tela. Começa vazia: a rolagem só aceita uma posição depois de montada.
    @State private var position: Page?

    private enum Page: Hashable { case meal(DayOverview.MealEntry.ID), ending }

    private var current: Page { selection.map(Page.meal) ?? .ending }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(meals) { entry in page(.meal(entry.id)) { card(entry) } }
                if hasEnding { page(.ending) { ending } }
            }
            .frame(maxHeight: .infinity)
            .scrollTargetLayout()
        }
        // As bordas das vizinhas aparecem: dá para ver que há mais para os lados.
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition(id: $position)
        .onAppear { position = current }
        .onChange(of: position) { _, page in
            guard let page, page != current else { return }
            if case .meal(let id) = page { selection = id } else { selection = nil }
        }
        .onChange(of: current) { _, page in
            if position != page { withAnimation(.spring(duration: 0.45)) { position = page } }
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
