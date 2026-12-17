import DietApplication
import DietDomain
import SwiftUI

struct BalanceButton: View {
    let balance: DayBalance
    @State private var isShowing = false

    var body: some View {
        Button { isShowing = true } label: {
            Label("Ver resumo do dia", systemImage: "chart.bar.fill")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 46)
                .foregroundStyle(.leaf)
                .background(Color.soft, in: .capsule)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isShowing) { BalanceSheet(balance: balance) }
    }
}

private struct BalanceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let balance: DayBalance
    private var record: DayRecord { balance.record }

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Resumo do dia").display(.title2).accessibilityAddTraits(.isHeader)
                        Text("\(record.day.number) de \(record.day.monthName.lowercased())").font(.subheadline).foregroundStyle(.muted)
                    }
                    Spacer()
                    Button("Fechar", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly).buttonStyle(.bordered).buttonBorderShape(.circle)
                }
                Text(balance.insight).font(.headline).foregroundStyle(.leaf)
                ForEach(Measure.allCases.filter { $0 != .vitamins }, id: \.self) { item in
                    line(item)
                }
                Hairline()
                if let main = record.mainEntry {
                    HStack(spacing: 12) {
                        Plate(dish: main.dish, symbol: MealSymbol.at(main.minutes)).frame(width: 54)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Prato com mais calorias").font(.footnote).foregroundStyle(.muted)
                            Text("\(main.dish.name) · \(Format.number(main.kcal)) kcal").font(.subheadline.weight(.semibold))
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                if balance.skipped > 0 {
                    Text("Você pulou " + record.missed.filter(\.isSkipped).map { $0.mealName.lowercasedFirst }.joinedInPortuguese + ".")
                        .font(.subheadline)
                }
                if !record.doses.isEmpty {
                    Text("Vitaminas · \(record.spoken(.vitamins)) doses marcadas").font(.subheadline)
                }
            }
        }
    }

    private func line(_ item: Measure) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack { Text(item.name).fixedSize(); Spacer(); status(item).fixedSize() }
                VStack(alignment: .leading) { Text(item.name); status(item) }
            }
            .font(.subheadline.weight(.semibold))
            if let goal = record.goal(item), goal > 0 {
                ProgressView(value: record.share(item)).tint(item.tint).accessibilityHidden(true)
            }
            Text(record.spoken(item)).font(.footnote).monospacedDigit().foregroundStyle(.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private func status(_ item: Measure) -> some View {
        let symbol = switch balance.result(item) {
        case .above: "arrow.up.right"
        case .below: "arrow.down.right"
        case .met: "checkmark.circle.fill"
        case .partial, .noGoal: "info.circle"
        }
        return Label(balance.difference(item), systemImage: symbol).foregroundStyle(item.tint)
    }
}
