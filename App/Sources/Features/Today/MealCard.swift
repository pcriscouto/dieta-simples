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
    let onToggle: () -> Void
    let onChange: () -> Void
    let onVitamins: () -> Void

    /// Com letra muito grande, o prato taparia os ingredientes.
    private var showsPhoto: Bool { photos.image(of: entry.dish) != nil && !typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ingredients
            if !entry.vitamins.isEmpty { vitamins.padding(.top, 8) }
            actions.padding(.top, 8)
        }
        .padding(.horizontal, 20)
        .padding(.top, isCompact ? 14 : 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.white)
        .clipShape(.rect(cornerRadius: 32))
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
        Text("\(Format.number(entry.kcal)) kcal").font(.subheadline).foregroundStyle(.muted)
    }

    /// Ocupa o que sobra do cartão. Uma lista longa rola aqui dentro, e os botões não saem do lugar.
    private var ingredients: some View {
        GeometryReader { proxy in
            // Cresce com o espaço e sai um pouco pela borda do cartão.
            let plate = min(max(proxy.size.height + 34, 120), 260)
            ScrollView {
                Group {
                    if showsPhoto {
                        beside.frame(width: max(proxy.size.width - plate + 62, proxy.size.width * 0.46), alignment: .leading)
                    } else {
                        table
                    }
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicatorsFlash(onAppear: true)
            // A última linha some aos poucos: dá para ver que a lista continua.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14)
                }
            }
            .background(alignment: .topTrailing) {
                if showsPhoto {
                    Plate(dish: entry.dish)
                        .frame(width: plate, height: plate)
                        .shadow(color: .ink.opacity(0.18), radius: 13, y: 8)
                        .opacity(isLanding ? 0 : entry.isSkipped ? 0.45 : 1)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PlatePlaces.space)) } action: { places.inCard[entry.id] = $0 }
                        .onDisappear { places.inCard[entry.id] = nil }
                        .offset(x: 82)
                        .id(entry.dish.slug)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
        }
        .frame(minHeight: isCompact ? 96 : 110)
    }

    /// Ao lado da foto: "150 g arroz".
    private var beside: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(entry.dish.items.enumerated()), id: \.offset) { _, item in
                let amount = Text(item.line.amount).font(.system(.body, design: .rounded, weight: .bold))
                let food = Text(item.line.food).foregroundStyle(.muted)
                Text("\(amount) \(food)")
                    .accessibilityLabel(item.text)
            }
            kcal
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
                Button("Comi", action: onToggle)
                    .display(.title3)
                    .buttonStyle(.pill(.filled, height: isCompact ? 50 : 56))
                    .accessibilityLabel("Comi, \(Format.number(entry.option.kcal)) kcal")
                Button(action: onChange) {
                    Text("Trocar ou pular")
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
