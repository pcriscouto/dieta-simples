import DietDomain
import SwiftUI

/// Onde estão os pratos na tela Hoje. Não é estado: a tela não precisa se redesenhar quando um deles se move.
final class PlatePlaces {
    nonisolated static let space = "hoje"
    var inCard: [DayOverview.MealEntry.ID: CGRect] = [:]
    var inStrip: [DayOverview.MealEntry.ID: CGRect] = [:]
    /// O anel das calorias, no cabeçalho.
    var ring: CGRect?
}

/// Um prato recém-marcado, a caminho do lugar dele na faixa do dia.
struct Landing: Equatable, Identifiable {
    let id = UUID()
    let meal: DayOverview.MealEntry.ID
    let dish: MealOption
    let from: CGRect
    let to: CGRect
}

struct LandingPlate: View {
    let landing: Landing
    let onLand: () -> Void
    @State private var hasLeft = false

    var body: some View {
        let place = hasLeft ? landing.to : landing.from
        Plate(dish: landing.dish)
            .frame(width: landing.from.width, height: landing.from.height)
            .shadow(color: .ink.opacity(0.22), radius: 16, y: 10)
            .scaleEffect(place.width / landing.from.width)
            .position(x: place.midX, y: place.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.spring(duration: 0.55, bounce: 0.12)) { hasLeft = true } completion: { onLand() }
            }
    }
}
