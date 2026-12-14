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
            VitaminChips(entries: entry.vitamins, onToggle: onVitamin).padding(.top, 4)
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
}

/// Vitaminas para marcar com um toque.
struct VitaminChips: View {
    let entries: [DayOverview.VitaminEntry]
    /// Complemento do nome, por dose: "Ômega 3, jantar".
    var repeated: [DayOverview.VitaminEntry.ID: String] = [:]
    let onToggle: (DayOverview.VitaminEntry) -> Void

    var body: some View {
        if !entries.isEmpty {
            FlowLayout(alignment: .center) {
                ForEach(entries) { entry in
                    Button { withAnimation(.snappy) { onToggle(entry) } } label: {
                        Label(title(entry), systemImage: entry.isTaken ? "checkmark.circle.fill" : "circle")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.pill(entry.isTaken ? .filled : .white, height: 44, fullWidth: false))
                    .accessibilityAddTraits(entry.isTaken ? .isSelected : [])
                }
            }
        }
    }

    private func title(_ entry: DayOverview.VitaminEntry) -> String {
        repeated[entry.id].map { "\(entry.vitamin.name), \($0)" } ?? entry.vitamin.name
    }
}
