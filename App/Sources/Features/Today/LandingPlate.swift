import DietDomain
import SwiftUI

/// Onde estão os pratos na tela Hoje. Não é estado: a tela não precisa se redesenhar quando um deles se move.
final class PlatePlaces {
    nonisolated static let space = "hoje"
    var inCard: [DayOverview.MealEntry.ID: CGRect] = [:]
    var inStrip: [DayOverview.MealEntry.ID: CGRect] = [:]
    /// Os pratos do fim do dia.
    var inEnding: [DayOverview.MealEntry.ID: CGRect] = [:]
    /// O anel das calorias, no cabeçalho.
    var ring: CGRect?
}

/// Um prato a caminho de outro lugar da tela: da refeição para a faixa do dia, ou da faixa para o fim do dia.
struct Landing: Equatable, Identifiable {
    enum Destination { case strip, ending }

    let id = UUID()
    let meal: DayOverview.MealEntry.ID
    let dish: MealOption
    let from: CGRect
    /// Onde ele estava quando saiu. O destino de verdade é lido a cada quadro: a faixa pode mudar de ordem e rolar no caminho.
    let to: CGRect
    var destination = Destination.strip
    /// Quanto ele espera antes de sair, para vários saírem um depois do outro.
    var delay = 0.0

    @MainActor func target(in places: PlatePlaces) -> CGRect {
        switch destination {
        case .strip: places.inStrip[meal] ?? to
        case .ending: places.inEnding[meal] ?? to
        }
    }
}

struct LandingPlate: View {
    let landing: Landing
    let places: PlatePlaces
    let onLand: () -> Void
    @State private var start: Date?

    private static let flight = Spring(duration: 0.55, bounce: 0.12)

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { context in
            let progress = start.map { Self.flight.value(target: 1.0, time: context.date.timeIntervalSince($0)) } ?? 0
            let to = landing.target(in: places)
            let place = CGRect(
                x: landing.from.minX + (to.minX - landing.from.minX) * progress,
                y: landing.from.minY + (to.minY - landing.from.minY) * progress,
                width: landing.from.width + (to.width - landing.from.width) * progress,
                height: landing.from.height + (to.height - landing.from.height) * progress)
            // Desenhado no tamanho maior, para não crescer borrado.
            let base = max(landing.from.width, to.width, 1)
            Plate(dish: landing.dish)
                .frame(width: base, height: base)
                .shadow(color: .ink.opacity(0.22), radius: 16, y: 10)
                .scaleEffect(max(place.width, 0) / base)
                .position(x: place.midX, y: place.midY)
                .opacity(start == nil && landing.delay > 0 ? 0 : 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            guard (try? await Task.sleep(for: .seconds(landing.delay))) != nil else { return }
            start = .now
            guard (try? await Task.sleep(for: .seconds(Self.flight.duration))) != nil else { return }
            onLand()
        }
    }
}
