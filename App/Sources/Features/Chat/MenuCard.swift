import DietDomain
import SwiftUI

/// Os pratos de um cardápio: o de sempre de cada refeição ou todas as opções de uma.
struct MenuCard: View {
    let plan: DayPlan
    /// `nil` mostra o dia inteiro.
    let meal: Meal?
    @State private var showList = false

    private struct Row: Identifiable {
        let id: String
        let meal: Meal
        let dish: MealOption
        let note: String
    }

    private var rows: [Row] {
        if let meal {
            return meal.options.enumerated().map { index, dish in
                Row(id: "\(index)", meal: meal, dish: dish, note: "\(Format.grams(dish.macros.proteinG)) de proteína")
            }
        }
        return plan.meals.sorted { $0.minutes < $1.minutes }.map { meal in
            Row(id: meal.id, meal: meal, dish: meal.options[meal.preferredIndex], note: "\(meal.name), \(Format.time(meal.minutes))")
        }
    }

    /// Com refeições que só existem em alguns dias, a soma não seria a de nenhum deles.
    private var total: String {
        Set(plan.meals.map(\.days)).count == 1 ? "\(Format.number(rows.reduce(0) { $0 + $1.dish.kcal })) kcal" : ""
    }

    var body: some View {
        if let meal {
            VStack {
                if showList {
                    list
                } else {
                    DishGallery(plan: plan, meal: meal)
                }
                Button(showList ? "Explorar pratos" : "Ver em lista") { showList.toggle() }
                    .font(.subheadline.bold()).frame(minHeight: 44)
            }
        } else {
            list
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(meal?.name ?? plan.name).display(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(meal.map { Format.time($0.minutes) } ?? total)
                    .font(.subheadline).foregroundStyle(.muted)
            }
            ForEach(rows) { row in
                HStack(spacing: 12) {
                    Plate(dish: row.dish, symbol: row.meal.symbol).frame(width: 52)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.dish.name).font(.body.weight(.semibold))
                        Text(row.note).font(.footnote).foregroundStyle(.muted)
                    }
                    Spacer(minLength: 0)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(Format.number(row.dish.kcal)).display(.body).monospacedDigit()
                        Text("kcal").font(.footnote).foregroundStyle(.muted)
                    }
                    .fixedSize()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }
}
