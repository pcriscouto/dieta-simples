import DietDomain
import SwiftUI

/// O plano do dia numa fila de pratos. Tocar num deles abre a refeição.
struct DayStrip: View {
    let meals: [DayOverview.MealEntry]
    let selection: DayOverview.MealEntry.ID?
    /// As que ficaram para trás sem marca.
    let forgotten: Set<DayOverview.MealEntry.ID>
    let size: CGFloat
    let places: PlatePlaces
    /// O prato que ainda está a caminho: o lugar dele espera vazio.
    let landing: DayOverview.MealEntry.ID?
    let onOpen: (DayOverview.MealEntry) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(meals) { entry in cell(entry, isOn: entry.id == selection) }
        }
    }

    private func cell(_ entry: DayOverview.MealEntry, isOn: Bool) -> some View {
        Button { onOpen(entry) } label: {
            VStack(spacing: 4) {
                Plate(dish: entry.dish, symbol: entry.meal.symbol)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PlatePlaces.space)) } action: { places.inStrip[entry.id] = $0 }
                    .opacity(entry.id == landing ? 0 : entry.isSettled && !isOn ? 0.55 : 1)
                    .padding(size * 0.1)
                    .overlay { Circle().strokeBorder(isOn ? Color.leaf : .clear, lineWidth: 3) }
                    .overlay(alignment: .bottomTrailing) { badge(entry) }
                    .frame(maxWidth: size)
                Text(Format.time(entry.meal.minutes))
                    .font(.footnote.weight(isOn ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(isOn ? Color.ink : .muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entry.meal.name), \(Format.time(entry.meal.minutes)), \(entry.optionName)")
        .accessibilityValue(status(entry))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Sem marca, comida, pulada ou, nos dois últimos casos, com vitamina para trás.
    @ViewBuilder private func badge(_ entry: DayOverview.MealEntry) -> some View {
        if entry.isSettled, entry.id != landing {
            let isMissing = !entry.pendingVitamins.isEmpty
            Image(systemName: isMissing ? "pills.fill" : entry.isSkipped ? "minus" : "checkmark")
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(isMissing ? Color.leaf : .white)
                .frame(width: 20, height: 20)
                .background(isMissing ? Color.white : entry.isSkipped ? .muted : .leaf, in: .circle)
                .overlay { if isMissing { Circle().strokeBorder(.leaf, lineWidth: 1.5) } }
                .padding(2.5)
                .background(Color.ground, in: .circle)
                .transition(.scale.combined(with: .opacity))
        } else if forgotten.contains(entry.id) {
            // O mesmo selo, vazio: falta marcar.
            Circle().strokeBorder(.muted, lineWidth: 1.5)
                .background(.white, in: .circle)
                .frame(width: 20, height: 20)
                .padding(2.5)
                .background(Color.ground, in: .circle)
                .transition(.scale.combined(with: .opacity))
        }
    }

    private func status(_ entry: DayOverview.MealEntry) -> String {
        guard entry.isSettled else { return forgotten.contains(entry.id) ? "Sem marca" : "" }
        let missing = entry.pendingVitamins.map(\.vitamin.name)
        return (entry.isSkipped ? "Pulada" : "Comida") + (missing.isEmpty ? "" : ", falta \(missing.joinedInPortuguese)")
    }
}
