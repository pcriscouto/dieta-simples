import DietApplication
import DietDomain
import SwiftUI

/// O dia numa fila de pratos, cada um na sua hora: as refeições, o que foi comido fora do plano e o "+". Tocar num deles abre o
/// cartão. O tamanho é sempre o mesmo, com poucas ou muitas refeições: o que não cabe fica a um arrasto, e o aberto vai para o
/// centro. Assim, conforme o dia passa, o que já foi comido se esconde à esquerda.
struct DayStrip: View {
    let stops: [DayStop]
    let selection: DayStop.ID?
    /// As refeições que ficaram para trás sem marca.
    let forgotten: Set<DayOverview.MealEntry.ID>
    /// O tamanho com poucos pratos. Com muitos, eles encolhem um pouco para caber todos: nada fica cortado na borda.
    let maxSize: CGFloat
    let places: PlatePlaces
    /// O prato que ainda está a caminho: o lugar dele espera vazio.
    let landing: DayOverview.MealEntry.ID?
    let onOpen: (DayStop) -> Void
    /// O toque longo num prato: um atalho para marcar sem tirar o cartão aberto da tela.
    var actions: StripActions?
    @State private var width = 361.0
    /// Há pratos escondidos à esquerda e à direita.
    @State private var hidden = Hidden()

    private struct Hidden: Equatable {
        var before = false
        var after = false
    }

    private var size: CGFloat {
        let fit = width / max(Double(stops.count), 1) - Self.gap
        return min(maxSize, max(fit, 40))
    }

    private static let margin = 16.0
    /// O menor espaço entre dois lugares.
    private static let gap = 6.0

    var body: some View {
        let count = Double(stops.count)
        let fits = count * (size + Self.gap) <= width
        Group {
            if fits { row(width / max(count, 1)) } else { roll }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
    }

    /// Com a fila no começo, o último prato à vista aparece pela metade: dá para ver que ela continua.
    private var pitch: Double {
        let room = width + Self.margin
        let shown = (room / (size + Self.gap) - 0.5).rounded(.down) + 0.5
        return room / max(shown, 1.5)
    }

    private func row(_ pitch: Double) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(stops) { stop in cell(stop, width: pitch).id(stop.id) }
        }
    }

    private var roll: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) { row(pitch) }
                // O primeiro prato começa alinhado com o cartão.
                .contentMargins(.horizontal, Self.margin - (pitch - size) / 2, for: .scrollContent)
                .scrollIndicators(.hidden)
                .onScrollGeometryChange(for: Hidden.self) {
                    let start = $0.contentOffset.x + $0.contentInsets.leading
                    let end = $0.contentSize.width + $0.contentInsets.leading + $0.contentInsets.trailing - $0.containerSize.width
                    return Hidden(before: start > 4, after: start < end - 4)
                } action: { _, new in
                    withAnimation(.easeOut(duration: 0.2)) { hidden = new }
                }
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.black.opacity(hidden.before ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing).frame(width: 48)
                        Color.black
                        LinearGradient(colors: [.black, .black.opacity(hidden.after ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: 48)
                    }
                }
                .onAppear { proxy.scrollTo(selection, anchor: .center) }
                .onChange(of: [selection] + stops.map(\.id)) { withAnimation(.spring(duration: 0.4)) { proxy.scrollTo(selection, anchor: .center) } }
        }
        // Até a borda da tela, por cima da margem das outras partes.
        .padding(.horizontal, -Self.margin)
    }

    private func cell(_ stop: DayStop, width: Double) -> some View {
        let isOn = stop.id == selection
        return Button { onOpen(stop) } label: {
            VStack(spacing: 4) {
                self.circle(stop, isOn: isOn)
                Text(time(stop))
                    .font(.footnote.weight(isOn ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(isOn ? Color.ink : .muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: width)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .transition(.scale(scale: 0.3).combined(with: .opacity))
        .accessibilityLabel(label(stop))
        .accessibilityValue(status(stop))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .modifier(StripMenu(stop: stop, actions: actions))
    }

    private func time(_ stop: DayStop) -> String {
        if case .adding(let adding) = stop {
            if !adding.showsTime { return " " }
            // Na hora de agora, o "+" diz só isso.
            if adding.minutes == adding.latest { return "agora" }
        }
        return Format.time(stop.minutes)
    }

    @ViewBuilder private func circle(_ stop: DayStop, isOn: Bool) -> some View {
        let ring = Circle().strokeBorder(isOn ? Color.leaf : .clear, lineWidth: 3)
        switch stop {
        case .meal(let entry):
            Plate(dish: entry.dish, symbol: entry.meal.symbol)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PlatePlaces.space)) } action: { places.inStrip[entry.id] = $0 }
                .opacity(entry.id == landing ? 0 : entry.isSettled && !isOn ? 0.55 : 1)
                .padding(size * 0.1)
                .overlay { ring }
                .overlay(alignment: .topTrailing) { joined(entry.extras) }
                .overlay(alignment: .bottomTrailing) { badge(entry) }
                .frame(width: size, height: size)
        case .snack(let snack):
            Plate(dish: snack.foods[0].dish, symbol: MealSymbol.at(snack.minutes))
                .opacity(isOn ? 1 : 0.55)
                .padding(size * 0.1)
                .overlay { ring }
                .overlay(alignment: .topTrailing) { joined(Array(snack.foods.dropFirst())) }
                .overlay(alignment: .bottomTrailing) { seal("checkmark", .white, on: .leaf) }
                .frame(width: size, height: size)
        case .adding:
            Circle().fill(Color.soft)
                .overlay { Image(systemName: "plus").font(.system(size: 18, weight: .bold)).foregroundStyle(.leaf) }
                .padding(size * 0.1)
                .overlay { ring }
                .frame(width: size, height: size)
        }
    }

    /// O último que entrou na mesma refeição.
    @ViewBuilder private func joined(_ extras: [Extra]) -> some View {
        if let last = extras.last {
            Plate(dish: last.dish, symbol: MealSymbol.at(last.minutes))
                .frame(width: size * 0.4)
                .padding(2)
                .background(.white, in: .circle)
                .offset(x: 4, y: -2)
                .transition(.scale.combined(with: .opacity))
        }
    }

    /// Sem marca, comida, pulada ou, nos dois últimos casos, com vitamina para trás.
    @ViewBuilder private func badge(_ entry: DayOverview.MealEntry) -> some View {
        if entry.isSettled, entry.id != landing {
            let isMissing = !entry.pendingVitamins.isEmpty
            seal(isMissing ? "pills.fill" : entry.isSkipped ? "minus" : "checkmark", isMissing ? .leaf : .white,
                on: isMissing ? .white : entry.isSkipped ? .muted : .leaf, isOutlined: isMissing)
        } else if forgotten.contains(entry.id) {
            // Ficou para trás: um ponto de atenção, sem alarme.
            seal("exclamationmark", .white, on: .saffron)
        }
    }

    private func seal(_ symbol: String, _ color: Color, on background: Color, isOutlined: Bool = false) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(color)
            .frame(width: 18, height: 18)
            .background(background, in: .circle)
            .overlay { if isOutlined { Circle().strokeBorder(.leaf, lineWidth: 1.5) } }
            .padding(2)
            .background(.white, in: .circle)
            .shadow(color: .ink.opacity(0.12), radius: 2, y: 1)
            .transition(.scale.combined(with: .opacity))
    }

    private func label(_ stop: DayStop) -> String {
        let time = Format.time(stop.minutes)
        switch stop {
        case .meal(let entry):
            return (["\(entry.meal.name), \(time), \(entry.optionName)"] + entry.extras.map(\.dish.name)).joined(separator: ", ")
        case .snack(let snack): return ([time] + snack.foods.map(\.dish.name)).joined(separator: ", ")
        case .adding: return "Comi algo a mais, \(time)"
        }
    }

    private func status(_ stop: DayStop) -> String {
        switch stop {
        case .adding: return ""
        case .snack: return "Comida"
        case .meal(let entry):
            guard entry.isSettled else { return forgotten.contains(entry.id) ? "Sem marca" : "" }
            let missing = entry.pendingVitamins.map(\.vitamin.name)
            return (entry.isSkipped ? "Pulada" : "Comida") + (missing.isEmpty ? "" : ", falta \(missing.joinedInPortuguese)")
        }
    }
}

/// O que o toque longo num prato da fila faz. Tudo isso também está no cartão: aqui é só o caminho curto.
struct StripActions {
    let onEat: (DayOverview.MealEntry) -> Void
    let onSkip: (DayOverview.MealEntry) -> Void
    let onChange: (DayOverview.MealEntry) -> Void
    let onUnmark: (DayOverview.MealEntry) -> Void
}

/// Só as refeições têm atalhos. O prato cresce na prévia, com o nome e a hora, como no cartão.
private struct StripMenu: ViewModifier {
    /// A prévia fica fora da tela e não herda o ambiente: a foto do prato tem de ir junto.
    @Environment(PhotoLibrary.self) private var photos
    let stop: DayStop
    let actions: StripActions?

    func body(content: Content) -> some View {
        if case .meal(let entry) = stop, let actions {
            content
                .contextMenu {
                    if entry.isSettled {
                        Button(entry.isSkipped ? "Não pulei" : "Desmarcar", systemImage: "arrow.uturn.backward") { actions.onUnmark(entry) }
                    } else {
                        Button("Comi", systemImage: "checkmark") { actions.onEat(entry) }
                        Button("Pulei", systemImage: "forward.end") { actions.onSkip(entry) }
                        Button("Trocar o prato", systemImage: "arrow.triangle.2.circlepath") { actions.onChange(entry) }
                    }
                } preview: {
                    VStack(spacing: 12) {
                        Plate(dish: entry.dish, symbol: entry.meal.symbol).frame(width: 200, height: 200)
                        VStack(spacing: 2) {
                            Text("\(entry.meal.name), \(Format.time(entry.meal.minutes))").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
                            Text(entry.dish.name).display(.title3).multilineTextAlignment(.center)
                        }
                    }
                    .padding(24)
                    .frame(width: 280)
                    .background(Color.ground)
                    .environment(photos)
                }
                .accessibilityActions {
                    if entry.isSettled {
                        Button(entry.isSkipped ? "Não pulei" : "Desmarcar") { actions.onUnmark(entry) }
                    } else {
                        Button("Comi") { actions.onEat(entry) }
                        Button("Pulei") { actions.onSkip(entry) }
                    }
                }
        } else {
            content
        }
    }
}
