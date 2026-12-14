import DietDomain
import SwiftUI

/// Um prato para escolher numa lista.
struct DishRow: View {
    let dish: MealOption
    var showsAmount = false

    var body: some View {
        HStack(spacing: 14) {
            Plate(dish: dish).frame(width: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(dish.name).font(.body.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(.muted).lineLimit(2)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
    }

    private var detail: String {
        let kcal = "\(Format.number(dish.kcal)) kcal"
        // De um alimento só, a quantidade basta: o nome já está em cima.
        return showsAmount && dish.items.count == 1 ? "\(dish.items[0].amount.text), \(kcal)" : kcal
    }
}
