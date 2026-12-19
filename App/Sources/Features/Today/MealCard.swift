import DietApplication
import DietDomain
import SwiftUI

/// A refeição em destaque: o prato no centro, com o nome e os macros embaixo; os outros pratos da dieta num toque;
/// as vitaminas junto; e dois botões, "Comi este" e "Outra coisa".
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
    /// Ficou para trás sem marca: pular deixa de estar atrás de "Outra coisa".
    var isForgotten = false
    let onToggle: () -> Void
    let onChange: () -> Void
    var onSkip: () -> Void = {}
    /// Outro prato da dieta para esta refeição, só hoje.
    var onChoose: (Int) -> Void = { _ in }
    /// Pede ao ChatGPT outras ideias para esta refeição. `nil` sem ele, ou fora de hoje.
    var onIdeas: (() -> Void)?
    let onVitamins: () -> Void
    @State private var openRow: Extra.ID?
    @State private var showsItems = false

    /// Com letra muito grande, o prato taparia os ingredientes.
    private var showsPhoto: Bool { photos.image(of: entry.dish) != nil && !typeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        dish(plateSize: plateSize(in: proxy.size))
                        if !entry.isSettled, entry.meal.options.count > 1 { options.padding(.top, 14) }
                        if !entry.vitamins.isEmpty { vitamins.padding(.top, 12) }
                        if !entry.extras.isEmpty {
                            VStack(spacing: 8) {
                                ForEach(entry.extras) { extra in
                                    ExtraRow(extra: extra, isOpen: openRow == extra.id, actions: extras) {
                                        withAnimation(.snappy) { openRow = openRow == extra.id ? nil : extra.id }
                                    }
                                }
                            }
                            .padding(.top, 14)
                        }
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
            actions.padding(.top, 6)
        }
        .modifier(TodayCard(isCompact: isCompact))
    }

    /// O prato cede lugar ao que vem embaixo dele: nome, macros, os outros pratos e as vitaminas cabem sem rolar.
    private func plateSize(in space: CGSize) -> CGFloat {
        var below: CGFloat = 104
        if !entry.isSettled, entry.meal.options.count > 1 { below += 70 }
        if !entry.vitamins.isEmpty { below += 56 }
        if !entry.extras.isEmpty { below += 64 }
        return min(space.width * 0.64, max(space.height - below, 110), 240)
    }

    // MARK: Partes

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(entry.meal.name) · \(Format.time(entry.meal.minutes))").font(.callout.weight(.semibold)).foregroundStyle(.leaf)
            Spacer(minLength: 8)
            if let status { Text(status).font(.subheadline.weight(.semibold)).foregroundStyle(.muted) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(moment)
        .padding(.trailing, onIdeas == nil ? 0 : 40)
        .overlay(alignment: .topTrailing) {
            if let onIdeas {
                Button(action: onIdeas) {
                    Image(systemName: "sparkles").font(.body.weight(.semibold)).foregroundStyle(.leaf)
                        .frame(width: 36, height: 36).background(.leaf.opacity(0.1), in: .circle)
                        .frame(width: 44, height: 44).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .offset(x: 8, y: -12)
                .accessibilityLabel("Pedir ideias ao ChatGPT")
                .accessibilityHint("Abre a Conversa com três ideias para \(entry.meal.name.lowercasedFirst)")
            }
        }
    }

    private var status: String? {
        if entry.isEaten { return "Você comeu" }
        if entry.isSkipped { return "Você pulou" }
        if isForgotten { return "Ficou para trás" }
        return nil
    }

    private var moment: String {
        if entry.isEaten { return "\(entry.meal.name), você comeu" }
        if entry.isSkipped { return "\(entry.meal.name), você pulou" }
        return "\(entry.meal.name), \(Format.time(entry.meal.minutes))"
    }

    @ViewBuilder private func dish(plateSize: CGFloat) -> some View {
        VStack(spacing: 10) {
            if showsPhoto {
                plate
                    .frame(width: plateSize, height: plateSize)
                    .overlay(alignment: .bottomLeading) { itemsButton }
            }
            Text(entry.dish.name)
                .dish(isCompact ? .title2 : .title)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            macros
            if showsItems || !showsPhoto {
                VStack(alignment: showsPhoto ? .center : .leading, spacing: 6) { DishLines(dish: entry.dish) }
                    .frame(maxWidth: .infinity, alignment: showsPhoto ? .center : .leading)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var plate: some View {
        Plate(dish: entry.dish, symbol: entry.meal.symbol)
            .shadow(color: .ink.opacity(0.18), radius: 13, y: 8)
            .opacity(isLanding ? 0 : entry.isSkipped ? 0.45 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PlatePlaces.space)) } action: { places.inCard[entry.id] = $0 }
            .onDisappear { places.inCard[entry.id] = nil }
            .id(entry.dish.slug)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
    }

    /// No canto do prato: o que vai nele, com as quantidades.
    private var itemsButton: some View {
        Button { withAnimation(.snappy) { showsItems.toggle() } } label: {
            Image(systemName: showsItems ? "xmark" : "list.bullet")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.leaf)
                .frame(width: 36, height: 36)
                .background(.white, in: .circle)
                .shadow(color: .ink.opacity(0.15), radius: 4, y: 2)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showsItems ? "Esconder ingredientes" : "Ver ingredientes")
    }

    /// Calorias e os três macros, cada um na sua cor.
    private var macros: some View {
        let macros = entry.dish.macros
        var line = Text("\(Format.number(entry.totalKcal)) kcal").foregroundStyle(.ink)
        if macros.proteinG > 0 || macros.isComplete {
            line = Text("\(line)   \(Text("\(Format.grams(macros.proteinG)) P").foregroundStyle(.protein))")
        }
        if macros.isComplete {
            line = Text("\(line)   \(Text("\(Format.grams(macros.carbsG)) C").foregroundStyle(.carbs))   \(Text("\(Format.grams(macros.fatG)) G").foregroundStyle(.fat))")
        }
        return line.font(.subheadline.weight(.semibold)).accessibilityLabel("\(Format.number(entry.totalKcal)) kcal. \(macros.text)")
    }

    /// Os pratos da dieta para esta refeição. O de hoje tem o anel.
    private var options: some View {
        HStack(spacing: 12) {
            ForEach(Array(entry.meal.options.enumerated()), id: \.offset) { index, option in
                let isOn = index == entry.optionIndex
                Button { if !isOn { withAnimation(.spring(duration: 0.4)) { onChoose(index) } } } label: {
                    Plate(dish: option, symbol: entry.meal.symbol)
                        .frame(width: 48, height: 48)
                        .padding(3)
                        .overlay { Circle().strokeBorder(isOn ? Color.leaf : .clear, lineWidth: 2.5) }
                        .frame(width: 56, height: 56)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.name)
                .accessibilityValue("\(Format.number(option.kcal)) kcal")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    /// Todas as da refeição num toque. Uma por uma, no Plano.
    private var vitamins: some View {
        let pending = entry.pendingVitamins
        let isTaken = pending.isEmpty
        let names = (isTaken ? entry.vitamins : pending).map(\.vitamin.name).joinedInPortuguese
        return Button { withAnimation(.snappy, onVitamins) } label: {
            HStack(spacing: 7) {
                Image(systemName: isTaken ? "checkmark" : "pills.fill").font(.footnote.weight(.bold))
                Text(names).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
            }
            .foregroundStyle(isTaken ? .white : Color.beet)
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            .background { Capsule().fill(isTaken ? Color.beet : .white) }
            .overlay { Capsule().strokeBorder(Color.beet, lineWidth: 1.5) }
            .frame(minHeight: 44)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(names)
        .accessibilityValue(isTaken ? "Tomada" : "Não tomada")
    }

    @ViewBuilder private var actions: some View {
        let height: CGFloat = isCompact ? 50 : 56
        if entry.isSettled {
            Button(entry.isSkipped ? "Não pulei" : "Desmarcar", action: onToggle)
                .display(.headline)
                .buttonStyle(.pill(.soft, height: height))
                .padding(.bottom, 16)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button(action: onToggle) { Label("Comi este", systemImage: "checkmark") }
                        .display(.headline)
                        .buttonStyle(.pill(.filled, height: height))
                        .accessibilityLabel("Comi, \(Format.number(entry.option.kcal)) kcal")
                    if isForgotten {
                        Button("Pulei", action: onSkip)
                            .display(.headline)
                            .buttonStyle(.pill(.soft, height: height))
                            .accessibilityLabel("Pulei \(entry.meal.name.lowercasedFirst)")
                    } else {
                        Button(action: onChange) {
                            Label { Text("Outra coisa") } icon: { Image(systemName: "mic.fill").foregroundStyle(.tomato) }
                        }
                        .display(.headline)
                        .buttonStyle(.pill(.soft, height: height))
                    }
                }
                if isForgotten {
                    Button(action: onChange) {
                        Text("Comi outra coisa")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.muted)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                } else {
                    Spacer().frame(height: 16)
                }
            }
        }
    }
}
