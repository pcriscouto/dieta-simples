import DietDomain
import SwiftUI

/// Uma refeição do cardápio com o prato preferido. Um toque abre os pratos dela.
struct MenuMealCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let meal: Meal
    /// "menos ter", quando ela não vale em todos os dias do cardápio.
    var days: String?
    /// As que vão junto com ela.
    var vitamins: [String] = []
    let onOpen: () -> Void

    private var dish: MealOption { meal.options[meal.preferredIndex] }
    private var others: [String] {
        meal.options.indices.filter { $0 != meal.preferredIndex }.map { meal.options[$0].name }
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(meal.name), \(Format.time(meal.minutes))" + (days.map { " · \($0)" } ?? "")).font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
                Text(dish.name).display(.title3)
                Group {
                    Text("\(Format.number(dish.kcal)) kcal")
                    if !others.isEmpty { Text("ou \(others.joinedInPortuguese)").lineLimit(2) }
                }
                .font(.subheadline)
                .foregroundStyle(.muted)
                if !vitamins.isEmpty {
                    Label(vitamins.joinedInPortuguese, systemImage: "pills.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.leaf)
                        .lineLimit(2)
                        .padding(.top, 4)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 16)
            .padding(.leading, 20)
            // Com letra grande, o texto precisa da largura toda.
            .padding(.trailing, typeSize.isAccessibilitySize ? 20 : 138)
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
            .background(alignment: .trailing) {
                if !typeSize.isAccessibilitySize {
                    Plate(dish: dish, symbol: meal.symbol).frame(width: 152).offset(x: 26)
                }
            }
            .background(.white)
            .clipShape(.rect(cornerRadius: 28))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Abre os pratos desta refeição")
    }
}
