import DietDomain
import SwiftUI

/// A refeição em destaque, com o que dá para fazer com ela.
struct FocusedMeal: View {
    let entry: DayOverview.MealEntry
    let onToggle: () -> Void
    let onSwap: () -> Void
    let onVitamin: (DayOverview.VitaminEntry) -> Void

    var body: some View {
        VStack(spacing: 4) {
            Text("\(entry.meal.name), \(Format.time(entry.meal.minutes))")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.leaf)
            Text(entry.option.name).display(.title).accessibilityAddTraits(.isHeader)
            Text(entry.option.summary).font(.subheadline).foregroundStyle(.muted)
            actions.padding(.top, 8)
            if !entry.vitamins.isEmpty { vitamins.padding(.top, 4) }
        }
        .multilineTextAlignment(.center)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button(entry.isEaten ? "Desmarcar" : "Comi, \(Format.number(entry.option.kcal)) kcal") {
                withAnimation(.spring(duration: 0.45), onToggle)
            }
            .display(.title3)
            .buttonStyle(.pill(entry.isEaten ? .soft : .filled))
            if entry.meal.options.count > 1 {
                Button { withAnimation(.spring(duration: 0.4), onSwap) } label: {
                    Label("Trocar", systemImage: "arrow.left.arrow.right").font(.callout.weight(.semibold))
                }
                .buttonStyle(.pill(.white, fullWidth: false))
                .accessibilityHint("Mostra outra opção para hoje")
            }
        }
    }

    private var vitamins: some View {
        FlowLayout(alignment: .center) {
            ForEach(entry.vitamins) { vitamin in
                Button { withAnimation(.snappy) { onVitamin(vitamin) } } label: {
                    Label(vitamin.vitamin.name, systemImage: vitamin.isTaken ? "checkmark.circle.fill" : "circle")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.pill(vitamin.isTaken ? .filled : .white, height: 44, fullWidth: false))
                .accessibilityAddTraits(vitamin.isTaken ? .isSelected : [])
            }
        }
    }
}
