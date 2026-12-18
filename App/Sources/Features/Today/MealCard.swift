import DietApplication
import DietDomain
import SwiftUI

/// A refeição em destaque: o que pôr no prato e um botão para marcar. O que sai do plano fica atrás de "Trocar ou pular".
struct MealCard: View {
    @Environment(PhotoLibrary.self) private var photos
    @Environment(\.dynamicTypeSize) private var typeSize
    let entry: DayOverview.MealEntry
    let isCompact: Bool
    let places: PlatePlaces
    /// O prato saiu daqui e está indo para a faixa do dia.
    let isLanding: Bool
    /// Do que foi comido junto, fora do plano.
    let extras: ExtraActions
    /// Ficou para trás sem marca: pular deixa de estar atrás de "Trocar".
    var isForgotten = false
    let onToggle: () -> Void
    let onChange: () -> Void
    var onSkip: () -> Void = {}
    let onVitamins: () -> Void
    @State private var openRow: Extra.ID?

    /// Com letra muito grande, o prato taparia os ingredientes.
    private var showsPhoto: Bool { photos.image(of: entry.dish) != nil && !typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ingredients
            if !entry.vitamins.isEmpty { vitamins.padding(.top, 8) }
            actions.padding(.top, 8)
        }
        .modifier(TodayCard(isCompact: isCompact))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(moment).font(.callout.weight(.semibold)).foregroundStyle(.leaf)
                Spacer(minLength: 8)
                if !showsPhoto { kcal }
            }
            Text(entry.dish.name).display(isCompact ? .title2 : .title).lineLimit(2).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
        }
    }

    private var moment: String {
        if entry.isEaten { return "\(entry.meal.name), você comeu" }
        if entry.isSkipped { return "\(entry.meal.name), você pulou" }
        return "\(entry.meal.name), \(Format.time(entry.meal.minutes))"
    }

    private var kcal: some View {
        Text("\(Format.number(entry.totalKcal)) kcal").font(.subheadline).foregroundStyle(.muted)
    }

    private var ingredients: some View {
        PlateSpace(isCompact: isCompact, showsPlate: showsPhoto, extras: entry.extras, openRow: $openRow) {
            if showsPhoto {
                VStack(alignment: .leading, spacing: 9) {
                    DishLines(dish: entry.dish)
                    kcal
                }
            } else {
                table
            }
        } rows: {
            ForEach(entry.extras) { extra in
                ExtraRow(extra: extra, isOpen: openRow == extra.id, actions: extras) {
                    withAnimation(.snappy) { openRow = openRow == extra.id ? nil : extra.id }
                }
            }
        } plate: {
            Plate(dish: entry.dish)
                .shadow(color: .ink.opacity(0.18), radius: 13, y: 8)
                .opacity(isLanding ? 0 : entry.isSkipped ? 0.45 : 1)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PlatePlaces.space)) } action: { places.inCard[entry.id] = $0 }
                .onDisappear { places.inCard[entry.id] = nil }
                .id(entry.dish.slug)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
        }
    }

    /// Sem foto, os ingredientes são o destaque: uma linha para cada, com a quantidade à direita.
    private var table: some View {
        VStack(spacing: 0) {
            ForEach(Array(entry.dish.items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(item.line.food.uppercasedFirst)
                    Spacer(minLength: 0)
                    Text(item.line.amount).display(.title3).multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 5)
                .overlay(alignment: .bottom) { Hairline() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.text)
            }
        }
    }

    /// Todas as da refeição num toque. Uma por uma, na aba Vitaminas.
    private var vitamins: some View {
        let pending = entry.pendingVitamins
        let isTaken = pending.isEmpty
        let names = (isTaken ? entry.vitamins : pending).map(\.vitamin.name).joinedInPortuguese
        return Button { withAnimation(.snappy, onVitamins) } label: {
            HStack(spacing: 9) {
                Image(systemName: isTaken ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(.leaf)
                Text(names).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).lineLimit(2)
            }
            .padding(.leading, 10)
            .padding(.trailing, 16)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(isTaken ? Color.soft : .ground, in: .rect(cornerRadius: 22))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(names)
        .accessibilityValue(isTaken ? "Tomada" : "Não tomada")
    }

    @ViewBuilder private var actions: some View {
        if entry.isSettled {
            Button(entry.isSkipped ? "Não pulei" : "Desmarcar", action: onToggle)
                .display(.headline)
                .buttonStyle(.pill(.soft, height: 56))
                .padding(.bottom, 16)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button("Comi", action: onToggle)
                        .display(.title3)
                        .buttonStyle(.pill(.filled, height: isCompact ? 50 : 56))
                        .accessibilityLabel("Comi, \(Format.number(entry.option.kcal)) kcal")
                    if isForgotten {
                        Button("Pulei", action: onSkip)
                            .display(.headline)
                            .buttonStyle(.pill(.soft, height: isCompact ? 50 : 56, fullWidth: false))
                            .fixedSize()
                            .accessibilityLabel("Pulei \(entry.meal.name.lowercasedFirst)")
                    }
                }
                Button(action: onChange) {
                    Text(isForgotten ? "Comi outra coisa" : "Trocar ou pular")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.muted)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
