import DietDomain
import DietExchange
import SwiftUI

/// Uma dieta em pratos: os de agora, apagados, ganham cor à medida que os novos chegam. Sem uma dieta de antes, cada prato
/// aparece quando fica pronto.
struct DietPlates: View {
    let before: Diet?
    let progress: DietProgress
    /// A dieta nova, inteira.
    var result: Diet?
    let isRunning: Bool
    /// Antes de começar, a dieta de agora aparece com as cores dela.
    var isWaiting = false

    private struct Row: Identifiable {
        let id: Int
        let name: String
        var spots: [Spot]
    }

    struct Spot: Equatable {
        enum State { case idle, waiting, arriving, kept, new }
        let dish: MealOption?
        let symbol: String
        var state: State
    }

    private var rows: [Row] {
        if let result { return settled(result) }
        guard let before else {
            var rows = progress.plans.enumerated().map { index, plan in
                Row(id: index, name: plan.name ?? "", spots: plan.meals.map { meal in
                    let hour = Int(meal.time.prefix(2)) ?? 12
                    return Spot(dish: meal.dish.map { MealOption(name: $0, items: []) }, symbol: MealSymbol.at(hour * 60), state: meal.dish == nil ? .arriving : .kept)
                })
            }
            // Entre um prato e outro, o lugar do próximo já gira.
            if isRunning, let last = rows.indices.last, rows[last].spots.last?.state != .arriving {
                rows[last].spots.append(Spot(dish: nil, symbol: "", state: .arriving))
            }
            return rows
        }
        var isNext = isRunning
        return before.plans.enumerated().map { index, plan in
            let new = progress.plans.first { $0.name?.slug == plan.name.slug } ?? (progress.plans.indices.contains(index) ? progress.plans[index] : nil)
            return Row(id: index, name: plan.name, spots: plan.meals.enumerated().map { place, meal in
                let old = meal.options[meal.preferredIndex]
                if isWaiting { return Spot(dish: old, symbol: meal.symbol, state: .idle) }
                if let new, new.meals.indices.contains(place), let name = new.meals[place].dish {
                    let known = meal.options.first { $0.slug == name.slug }
                    return Spot(dish: known ?? MealOption(name: name, items: []), symbol: meal.symbol, state: known == nil ? .new : .kept)
                }
                defer { isNext = false }
                return Spot(dish: old, symbol: meal.symbol, state: isNext ? .arriving : .waiting)
            })
        }
    }

    private func settled(_ diet: Diet) -> [Row] {
        let known = before.map { Set($0.dishes.map(\.slug)) }
        return diet.plans.enumerated().map { index, plan in
            Row(id: index, name: plan.name, spots: plan.meals.map { meal in
                let dish = meal.options[meal.preferredIndex]
                return Spot(dish: dish, symbol: meal.symbol, state: known?.contains(dish.slug) == false ? .new : .kept)
            })
        }
    }

    var body: some View {
        let rows = rows
        let columns = rows.map(\.spots.count).max() ?? 0
        // Até cinco pratos cabem ao lado do nome. O tamanho é um só e as colunas são fixas: cada prato pousa e fica.
        let isStacked = columns > 5 || before == nil
        VStack(alignment: .leading, spacing: 14) {
            ForEach(rows) { row in
                let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 4))
                layout {
                    Text(row.name)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(row.spots.contains { $0.state != .waiting } ? Color.ink : .muted)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) {
                        ForEach(0..<max(columns, isStacked ? 7 : 0), id: \.self) { index in
                            if row.spots.indices.contains(index) {
                                DietSpot(spot: row.spots[index]).frame(width: isStacked ? nil : 41)
                            } else {
                                Color.clear.frame(width: isStacked ? nil : 41, height: 1)
                            }
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.spring(duration: 0.5, bounce: 0.3), value: rows.map(\.spots))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rows.map(\.name).filter { !$0.isEmpty }.joinedInPortuguese)
    }
}

private struct DietSpot: View {
    let spot: DietPlates.Spot

    var body: some View {
        Color.clear.aspectRatio(1, contentMode: .fit).overlay {
            if let dish = spot.dish {
                Plate(dish: dish, symbol: spot.symbol)
                    .grayscale(isFaded ? 1 : 0)
                    .opacity(isFaded ? 0.35 : 1)
                    // Um prato novo entra no lugar do antigo; o mesmo prato só ganha cor.
                    .id(dish.slug)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            } else {
                LivingDot(size: 40)
            }
        }
        .overlay { if spot.state == .arriving, spot.dish != nil { SpinningRing().padding(-4) } }
        .overlay(alignment: .bottomTrailing) {
            if spot.state == .new {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(.leaf, in: .circle)
                    .overlay { Circle().stroke(.white, lineWidth: 2) }
                    .offset(x: 4, y: 4)
                    .transition(.scale)
            }
        }
    }

    private var isFaded: Bool { spot.state == .waiting || spot.state == .arriving }
}

/// As cores da comida girando em volta do prato da vez.
private struct SpinningRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Circle()
                .strokeBorder(AngularGradient(colors: Swirl.colors + [Swirl.colors[0]], center: .center), lineWidth: 3)
                .rotationEffect(.radians(time * 4))
        }
        .accessibilityHidden(true)
    }
}

/// Quantas já foram e quanto falta.
struct DietCount: View {
    let work: DietWork

    var body: some View {
        HStack {
            Text(work.count).display(.headline).contentTransition(.numericText())
            Spacer(minLength: 8)
            Text(detail).font(.subheadline).foregroundStyle(.muted).contentTransition(.opacity)
        }
        .monospacedDigit()
        .animation(.snappy, value: work.count)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var detail: String {
        if let reading = work.reading {
            guard let before = work.before else { return "Pronta" }
            let new = DietNews(reading.diet, since: before).dishes.count
            return new == 0 ? "pratos iguais" : new.counted("prato novo", "pratos novos")
        }
        if let problem = work.problem { return problem.title }
        return work.left ?? ""
    }
}
