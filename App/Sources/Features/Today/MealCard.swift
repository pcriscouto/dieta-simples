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
    /// "Agora" ou "A seguir" na refeição da vez.
    var timing: String?
    /// Pede ao ChatGPT outras ideias para esta refeição. `nil` sem ele, ou fora de hoje.
    var onIdeas: (() -> Void)?
    /// As metas do dia, para a folha do prato dizer quanto do dia ele ocupa.
    var goals: DayGoals?
    /// Outra porção do prato, só neste dia.
    var onPortion: (Double) -> Void = { _ in }
    let onVitamins: () -> Void
    @State private var openRow: Extra.ID?
    @State private var showsDish = false
    @Namespace private var ring
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Os outros pratos da dieta e o ✦, que pede ideias novas.
    private var showsOptions: Bool { !entry.isSettled && (entry.meal.options.count > 1 || onIdeas != nil) }

    /// Com letra muito grande, o prato taparia os ingredientes.
    private var showsPhoto: Bool { photos.image(of: entry.dish) != nil && !typeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        dish(plateSize: plateSize(in: proxy.size))
                        if showsOptions { options.padding(.top, 14) }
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
                    // A largura é a do cartão: nada aqui dentro empurra o título para fora.
                    .frame(width: proxy.size.width)
                    .frame(minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
            actions.padding(.top, 6)
        }
        .modifier(TodayCard(isCompact: isCompact))
        .sheet(isPresented: $showsDish) {
            // Outra coisa no lugar do prato da dieta fica como foi registrada.
            let isOther = entry.eaten?.isOther ?? false
            DishSheet(
                mealName: entry.meal.name, minutes: entry.meal.minutes, dish: isOther ? entry.dish : entry.option, symbol: entry.meal.symbol,
                goals: goals, portion: isOther ? 1 : entry.portion, onPortion: isOther ? nil : onPortion)
        }
    }

    /// O prato cede lugar ao que vem embaixo dele: nome, macros, os outros pratos e as vitaminas cabem sem rolar.
    private func plateSize(in space: CGSize) -> CGFloat {
        var below: CGFloat = 104
        if showsOptions { below += 70 }
        if !entry.vitamins.isEmpty { below += 56 }
        if !entry.extras.isEmpty { below += 64 }
        return min(space.width * 0.64, max(space.height - below, 110), 240)
    }

    // MARK: Partes

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(entry.meal.name) · \(Format.time(entry.meal.minutes))").font(.callout.weight(.semibold)).foregroundStyle(.leaf)
            Spacer(minLength: 8)
            if let status {
                Text(status)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(status == "Agora" ? Color.white : .muted)
                    .padding(.horizontal, status == "Agora" ? 10 : 0)
                    .padding(.vertical, 4)
                    .background { if status == "Agora" { Capsule().fill(Color.terracotta) } }
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(moment)
    }

    private var status: String? {
        if entry.isEaten { return "Você comeu" }
        if entry.isSkipped { return "Você pulou" }
        if isForgotten { return "Ficou para trás" }
        return timing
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
                    .contentShape(.circle)
                    .onTapGesture { showsDish = true }
                    .overlay(alignment: .bottomLeading) { itemsButton }
            }
            Text(entry.dish.name)
                .dish(isCompact ? .title2 : .title)
                .id(entry.dish.slug)
                .transition(.blurReplace)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            macros
            if !showsPhoto {
                VStack(alignment: .leading, spacing: 6) { DishLines(dish: entry.dish) }
                    .frame(maxWidth: .infinity, alignment: .leading)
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
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .modifier(active: Served(phase: -1), identity: Served(phase: 0)), removal: .modifier(active: Served(phase: 1), identity: Served(phase: 0))))
    }

    /// No canto do prato: tudo sobre ele, numa folha.
    private var itemsButton: some View {
        Button { showsDish = true } label: {
            Image(systemName: "list.bullet")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.leaf)
                .frame(width: 36, height: 36)
                .background(Color.card, in: .circle)
                .shadow(color: .ink.opacity(0.15), radius: 4, y: 2)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ver ingredientes e nutrientes de \(entry.dish.name)")
    }

    /// Calorias e os três macros, cada um na sua cor.
    private var macros: some View {
        let macros = entry.dish.macros
        var line = Text("\(Format.number(entry.totalKcal)) kcal").foregroundStyle(.ink)
        if entry.portion != 1, !(entry.eaten?.isOther ?? false) {
            line = Text("\(Text("\(DishSheet.label(entry.portion)) porção").foregroundStyle(.leaf))   \(line)")
        }
        if macros.proteinG > 0 || macros.isComplete {
            line = Text("\(line)   \(Text("\(Format.grams(macros.proteinG)) P").foregroundStyle(.protein))")
        }
        if macros.isComplete {
            line = Text("\(line)   \(Text("\(Format.grams(macros.carbsG)) C").foregroundStyle(.carbs))   \(Text("\(Format.grams(macros.fatG)) G").foregroundStyle(.fat))")
        }
        return line.font(.subheadline.weight(.semibold)).contentTransition(.numericText()).accessibilityLabel("\(Format.number(entry.totalKcal)) kcal. \(macros.text)")
    }

    /// Os pratos da dieta para esta refeição. O de hoje tem o anel.
    /// Muitos pratos não cabem lado a lado: a fila rola, e abre no de hoje.
    private var options: some View {
        ViewThatFits(in: .horizontal) {
            optionRow
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    optionRow.padding(.horizontal, 4)
                }
                .scrollIndicators(.hidden)
                .onAppear { reader.scrollTo(entry.optionIndex, anchor: .center) }
                .onChange(of: entry.optionIndex) { _, index in
                    withAnimation(.spring(duration: 0.4)) { reader.scrollTo(index, anchor: .center) }
                }
            }
        }
    }

    private var optionRow: some View {
        HStack(spacing: 12) {
            ForEach(Array(entry.meal.options.enumerated()), id: \.offset) { index, option in
                let isOn = index == entry.optionIndex
                Button { if !isOn { withAnimation(.spring(duration: 0.4)) { onChoose(index) } } } label: {
                    Plate(dish: option, symbol: entry.meal.symbol)
                        .frame(width: 48, height: 48)
                        .padding(3)
                        .overlay { if isOn { Circle().strokeBorder(Color.leaf, lineWidth: 2.5).matchedGeometryEffect(id: "anel", in: ring) } }
                        .scaleEffect(isOn ? 1 : 0.9)
                        .frame(width: 56, height: 56)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.name)
                .accessibilityValue("\(Format.number(option.kcal)) kcal")
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .id(index)
            }
            if let onIdeas {
                // O último da fila: um prato que ainda não existe.
                Button(action: onIdeas) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                        .symbolEffect(.breathe.pulse, options: .repeat(2))
                        .frame(width: 48, height: 48)
                        .background(Color.ink, in: .circle)
                        .frame(width: 56, height: 56)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pedir ideias ao ChatGPT")
                .accessibilityHint("Abre a Conversa com três ideias para \(entry.meal.name.lowercasedFirst)")
            }
        }
    }

    /// Todas as da refeição num toque. Uma por uma, no Plano.
    private var vitamins: some View {
        let pending = entry.pendingVitamins
        let isTaken = pending.isEmpty
        let names = (isTaken ? entry.vitamins : pending).map(\.vitamin.name).joinedInPortuguese
        return Button { withAnimation(.snappy, onVitamins) } label: {
            HStack(spacing: 6) {
                Image(systemName: isTaken ? "checkmark" : "pills.fill").font(.caption.weight(.bold))
                    .contentTransition(.symbolEffect(.replace))
                Text(names).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
            }
            .foregroundStyle(isTaken ? .white : Color.beet)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background { Capsule().fill(isTaken ? Color.beet : Color.beet.opacity(0.08)) }
            .overlay { Capsule().strokeBorder(Color.beet.opacity(isTaken ? 1 : 0.45), lineWidth: 1) }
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
                        .accessibilityLabel("Comi, \(Format.number(entry.served.kcal)) kcal")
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

/// O prato chega girando um pouco, como quem serve à mesa, e sai girando para o outro lado.
private struct Served: ViewModifier {
    /// -1 chegando, 0 na mesa, 1 saindo.
    let phase: Double

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(phase * 50))
            .scaleEffect(1 - abs(phase) * 0.35)
            .opacity(1 - abs(phase))
            .blur(radius: abs(phase) * 6)
    }
}
