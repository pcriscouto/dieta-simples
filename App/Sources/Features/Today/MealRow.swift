import DietDomain
import SwiftUI

/// Uma das outras refeições do dia.
struct MealRow: View {
    let entry: DayOverview.MealEntry
    let onOpen: () -> Void
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button { withAnimation(.spring(duration: 0.45), onOpen) } label: {
                HStack(spacing: 14) {
                    Plate(dish: entry.dish).frame(width: 64).opacity(entry.isSettled ? 0.5 : 1)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(entry.meal.name), \(Format.time(entry.meal.minutes))")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.muted)
                        Text(entry.optionName).font(.body.weight(.semibold))
                        status
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button { withAnimation(.spring(duration: 0.45), onToggle) } label: {
                mark.frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.isSkipped ? "Não pulei \(entry.meal.name)" : "\(entry.isEaten ? "Desmarcar" : "Marcar") \(entry.meal.name)")
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Hairline() }
    }

    @ViewBuilder private var mark: some View {
        if entry.isSkipped {
            Image(systemName: "minus.circle").font(.system(size: 27, weight: .light)).foregroundStyle(.muted)
        } else {
            CheckMark(isOn: entry.isEaten)
        }
    }

    private var missing: String {
        "\(entry.isSkipped ? "Pulada. " : "")Falta \(entry.pendingVitamins.map(\.vitamin.name).joinedInPortuguese)"
    }

    @ViewBuilder private var status: some View {
        if entry.isSettled, !entry.pendingVitamins.isEmpty {
            Text(missing)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.leaf)
        } else {
            Text(entry.isSkipped ? "Pulada" : "\(Format.number(entry.kcal)) kcal").font(.footnote).foregroundStyle(.muted)
        }
    }
}
