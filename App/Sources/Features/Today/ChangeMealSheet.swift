import DietDomain
import SwiftUI

/// O que fazer quando a refeição não foi como o plano: outro prato da dieta, outra coisa ou pular.
struct ChangeMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    let entry: DayOverview.MealEntry
    let onChoose: (Int) -> Void
    let onOther: () -> Void
    let onSkip: () -> Void

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(entry.meal.name) foi diferente?").display(.title2).padding(.bottom, 8)
                ForEach(Array(entry.meal.options.enumerated()), id: \.offset) { index, option in
                    if index != entry.optionIndex {
                        row(option.name, "\(Format.number(option.kcal)) kcal, também está na dieta") {
                            Plate(dish: option, symbol: entry.meal.symbol)
                        } action: {
                            onChoose(index)
                            dismiss()
                        }
                    }
                }
                row("Comi outra coisa", "Escreva o que foi") { icon("pencil") } action: { onOther() }
                row("Pular \(entry.meal.name.lowercasedFirst)", "Fica registrado que você não comeu") {
                    icon("forward.end")
                } action: {
                    onSkip()
                    dismiss()
                }
            }
        }
    }

    private func icon(_ symbol: String) -> some View {
        Circle().fill(Color.soft).overlay { Image(systemName: symbol).font(.title3.weight(.medium)) }
    }

    private func row(
        _ title: String, _ detail: String, @ViewBuilder picture: () -> some View, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                picture().frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.semibold))
                    Text(detail).font(.subheadline).foregroundStyle(.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
