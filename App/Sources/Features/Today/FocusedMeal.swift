import DietDomain
import SwiftUI

/// A refeição em destaque, com o que dá para fazer com ela.
struct FocusedMeal: View {
    let entry: DayOverview.MealEntry
    let onToggle: () -> Void
    let onSwap: () -> Void
    let onOther: () -> Void
    let onSkip: () -> Void
    let onVitamin: (DayOverview.VitaminEntry) -> Void

    var body: some View {
        VStack(spacing: 4) {
            Text("\(entry.meal.name), \(Format.time(entry.meal.minutes))")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.leaf)
            Text(entry.dish.name).display(.title).accessibilityAddTraits(.isHeader)
            Text(detail).font(.subheadline).foregroundStyle(.muted)
            actions.padding(.top, 8)
            if !entry.isSettled { exceptions }
            VitaminChips(entries: entry.vitamins, onToggle: onVitamin).padding(.top, 4)
        }
        .multilineTextAlignment(.center)
    }

    private var detail: String {
        if entry.isSkipped { return "Você pulou esta refeição." }
        // De um prato que saiu do cardápio, só o nome e as calorias ficaram guardados.
        return entry.dish.items.isEmpty ? "\(Format.number(entry.kcal)) kcal" : entry.dish.summary
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button(entry.isSkipped ? "Não pulei" : entry.isEaten ? "Desmarcar" : "Comi, \(Format.number(entry.option.kcal)) kcal") {
                withAnimation(.spring(duration: 0.45), onToggle)
            }
            .display(.title3)
            .buttonStyle(.pill(entry.isSettled ? .soft : .filled))
            if entry.meal.options.count > 1, !entry.isSkipped, entry.eaten?.isOther != true {
                Button { withAnimation(.spring(duration: 0.4), onSwap) } label: {
                    Label("Trocar", systemImage: "arrow.left.arrow.right").font(.callout.weight(.semibold))
                }
                .buttonStyle(.pill(.white, fullWidth: false))
                .accessibilityHint("Mostra outra opção para hoje")
            }
        }
    }

    /// O que sai do plano fica à vista, mas sem disputar com o "Comi".
    private var exceptions: some View {
        HStack(spacing: 28) {
            Button("Comi outra coisa", action: onOther).frame(minHeight: 44).contentShape(.rect)
            Button("Pular") { withAnimation(.spring(duration: 0.45), onSkip) }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
                .accessibilityLabel("Pular \(entry.meal.name)")
        }
        .font(.callout.weight(.semibold))
        .foregroundStyle(.leaf)
        .buttonStyle(.plain)
    }
}

/// Vitaminas para marcar com um toque. Todas do mesmo tamanho, numa linha só: um nome longo é cortado com reticências.
struct VitaminChips: View {
    let entries: [DayOverview.VitaminEntry]
    /// Quando ela é tomada mais de uma vez, de qual refeição é esta dose.
    var repeated: [DayOverview.VitaminEntry.ID: String] = [:]
    let onToggle: (DayOverview.VitaminEntry) -> Void

    var body: some View {
        if !entries.isEmpty {
            FlowLayout(alignment: .center, columns: 2) {
                ForEach(entries) { entry in
                    Button { withAnimation(.snappy) { onToggle(entry) } } label: { label(entry) }
                        .buttonStyle(.pill(entry.isTaken ? .filled : .white, height: repeated.isEmpty ? 44 : 52))
                        .accessibilityLabel([entry.vitamin.name, repeated[entry.id]].compactMap(\.self).joined(separator: ", "))
                        .accessibilityAddTraits(entry.isTaken ? .isSelected : [])
                }
            }
        }
    }

    private func label(_ entry: DayOverview.VitaminEntry) -> some View {
        HStack(spacing: 8) {
            Image(systemName: entry.isTaken ? "checkmark.circle.fill" : "circle")
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.vitamin.name).font(.subheadline.weight(.semibold))
                if let meal = repeated[entry.id] { Text(meal).font(.caption) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 8)
    }
}
