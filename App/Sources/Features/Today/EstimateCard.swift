import DietApplication
import DietDomain
import SwiftUI

/// O prato que o ChatGPT calculou. Um toque em qualquer alimento abre os ajustes.
struct EstimateCard: View {
    let dish: DishDraft
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(dish.title).display(.title2).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
            ForEach(dish.foods) { food in
                Button(action: onEdit) { row(food.portion) }.buttonStyle(.plain).accessibilityHint("Ajustar")
                Hairline()
            }
            Text("\(Format.number(dish.option?.kcal ?? 0)) kcal").display(.title).padding(.top, 14)
            Text(dish.option?.macros.text ?? "").font(.subheadline).foregroundStyle(.muted)
        }
        .padding(18)
        .background(.ground, in: .rect(cornerRadius: 22))
    }

    private func row(_ food: FoodPortion) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(food.name)
                Text("\(Format.number(food.kcal.rounded())) kcal").font(.subheadline).foregroundStyle(.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Text(food.amount.text).display(.title3)
            PencilMark()
        }
        .padding(.vertical, 11)
        .contentShape(.rect)
    }
}
