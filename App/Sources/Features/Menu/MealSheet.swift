import DietDomain
import SwiftUI

/// Os pratos de uma refeição: qual é o preferido, os alimentos e a foto de cada um.
struct MealSheet: View {
    let meal: Meal
    let vitamins: [String]
    let onPrefer: (Int) -> Void
    /// Sem posição, a refeição; com ela, um dos pratos.
    let onEdit: (Int?) -> Void

    private var canChoose: Bool { meal.options.count > 1 }

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(meal.name), \(Format.time(meal.minutes))").display(.title2).accessibilityAddTraits(.isHeader)
                if canChoose { Text("Escolha o prato de sempre. No dia, dá para trocar.").foregroundStyle(.muted) }
                VStack(spacing: 8) {
                    ForEach(Array(meal.options.enumerated()), id: \.offset) { index, option in
                        DishChoice(dish: option, symbol: meal.symbol, isOn: canChoose ? index == meal.preferredIndex : nil) {
                            if index != meal.preferredIndex { withAnimation(.snappy) { onPrefer(index) } }
                        } onEdit: {
                            onEdit(index)
                        }
                    }
                }
                .padding(.vertical, 12)
                if !vitamins.isEmpty {
                    Label("Com \(vitamins.joinedInPortuguese)", systemImage: "pills.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.leaf)
                        .padding(.bottom, 12)
                }
                Button("Editar refeição") { onEdit(nil) }
                    .font(.body.weight(.semibold))
                    .buttonStyle(.pill(.soft))
            }
        }
    }
}
