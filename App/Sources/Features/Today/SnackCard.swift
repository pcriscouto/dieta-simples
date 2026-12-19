import DietDomain
import SwiftUI

/// O que foi comido fora do plano, longe de qualquer refeição: a fruta das 17:05. É o cartão de uma refeição, com a hora e a
/// quantidade no lugar do plano.
struct SnackCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let snack: Snack
    let isCompact: Bool
    let actions: ExtraActions
    /// O que veio junto, aberto para ajustar.
    @State private var openRow: Extra.ID?

    private var main: Extra { snack.foods[0] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(Format.time(snack.minutes)), você comeu").font(.callout.weight(.semibold)).foregroundStyle(.leaf)
            Text(main.dish.name).display(isCompact ? .title2 : .title).lineLimit(2).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
            PlateSpace(isCompact: isCompact, showsPlate: !typeSize.isAccessibilitySize, extras: Array(snack.foods.dropFirst()), openRow: $openRow) {
                VStack(alignment: .leading, spacing: 9) {
                    DishLines(dish: main.dish)
                    Text("\(Format.number(snack.kcal)) kcal").font(.subheadline).foregroundStyle(.muted)
                }
            } rows: {
                ForEach(snack.foods.dropFirst()) { extra in
                    ExtraRow(extra: extra, isOpen: openRow == extra.id, actions: actions) {
                        withAnimation(.snappy) { openRow = openRow == extra.id ? nil : extra.id }
                    }
                }
            } plate: {
                Plate(dish: main.dish, symbol: MealSymbol.at(main.minutes)).shadow(color: .ink.opacity(0.18), radius: 13, y: 8)
            }
            ExtraControls(extra: main, background: .ground, actions: actions).padding(.top, 8)
            Button("Tirar do dia") { actions.onRemove(main) }
                .display(.headline)
                .buttonStyle(.pill(.soft, height: 56))
                .padding(.top, 8)
                .padding(.bottom, 16)
        }
        .modifier(TodayCard(isCompact: isCompact))
    }
}

/// O fundo e as margens dos cartões de Hoje.
struct TodayCard: ViewModifier {
    let isCompact: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 20)
            .padding(.top, isCompact ? 14 : 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.white)
            .clipShape(.rect(cornerRadius: 32))
            .shadow(color: .ink.opacity(0.07), radius: 24, y: 10)
    }
}

/// O miolo de um cartão de Hoje: ocupa o que sobra dele, com o prato saindo um pouco pela borda. Uma lista longa rola aqui
/// dentro, e os botões não saem do lugar.
struct PlateSpace<Content: View, Rows: View, Dish: View>: View {
    let isCompact: Bool
    /// Sem o prato, o conteúdo usa a largura toda.
    var showsPlate = true
    /// O que foi comido junto. Uma linha que chega aparece sem precisar rolar.
    var extras: [Extra] = []
    /// A linha aberta, que precisa aparecer inteira.
    var openRow: Binding<Extra.ID?> = .constant(nil)
    @ViewBuilder let content: Content
    /// O que foi comido junto, embaixo e por cima do prato.
    @ViewBuilder let rows: Rows
    @ViewBuilder let plate: Dish

    var body: some View {
        GeometryReader { proxy in
            let size = min(max(proxy.size.height + 34, 120), 260)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        content.frame(
                            width: showsPlate ? max(proxy.size.width - size + 62, proxy.size.width * 0.46) : nil, alignment: .leading)
                        Spacer(minLength: 12)
                        VStack(spacing: 8) { rows }
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
                .onChange(of: openRow.wrappedValue) { _, row in if let row { reveal(row, with: reader) } }
                .onChange(of: extras.map(\.id)) { old, new in
                    guard let added = new.first(where: { !old.contains($0) }) else { return }
                    openRow.wrappedValue = nil
                    reveal(added, with: reader)
                }
            }
            // A última linha some aos poucos: dá para ver que a lista continua.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14)
                }
            }
            .background(alignment: .topTrailing) {
                if showsPlate { plate.frame(width: size, height: size).offset(x: 82) }
            }
        }
        .frame(minHeight: isCompact ? 96 : 110)
    }

    private func reveal(_ row: Extra.ID, with reader: ScrollViewProxy) {
        // Depois que a linha cresceu, e um pouco acima da borda, onde a lista some.
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(.snappy) { reader.scrollTo(row, anchor: UnitPoint(x: 0.5, y: 0.9)) }
        }
    }
}

/// Ao lado da foto: "150 g arroz".
struct DishLines: View {
    let dish: MealOption

    var body: some View {
        ForEach(Array(dish.items.enumerated()), id: \.offset) { _, item in
            let amount = Text(item.line.amount).font(.system(.body, design: .rounded, weight: .bold))
            let food = Text(item.line.food).foregroundStyle(.muted)
            Text("\(amount) \(food)")
                .accessibilityLabel(item.text)
        }
    }
}
