import DietDomain
import SwiftUI

/// A água do dia, sempre à vista. Enche conforme a meta; tocar fora do botão abre outras medidas.
struct WaterCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Alterna a cada gole: a onda corre para um lado e depois para o outro.
    @State private var isShifted = false
    /// O que foi bebido há pouco, pelo botão ou pelas outras medidas, enquanto dá para desfazer. Goles seguidos se somam.
    @State private var last: Sip?
    let amount: Int
    let goal: Int
    let isCompact: Bool
    let onAdd: (Int) -> Void
    let onOpen: () -> Void

    private let step = 250

    private struct Bottle {
        let name: String
        let ml: Int
        let symbol: String
    }

    private static let bottles = [
        Bottle(name: "Copo", ml: 250, symbol: "cup.and.saucer"),
        Bottle(name: "Garrafa pequena", ml: 500, symbol: "waterbottle"),
        Bottle(name: "Garrafa grande", ml: 1000, symbol: "waterbottle.fill"),
    ]

    private struct Sip: Equatable {
        let id = UUID()
        let ml: Int
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Format.liters(amount))
                        .display(.title)
                        .contentTransition(.numericText(value: Double(amount)))
                        .lineLimit(1)
                    Text(detail).font(.subheadline).lineLimit(2)
                }
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Água, \(Format.liters(amount)) de \(Format.liters(goal))")
            .accessibilityHint("Abre outras medidas")
            if let last {
                Button("Desfazer") {
                    onAdd(-last.ml)
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .padding(.horizontal, 8)
                .contentShape(.rect)
                .accessibilityLabel("Desfazer \(last.ml) ml de água")
                .transition(.opacity)
            }
            Button {
                onAdd(step)
            } label: {
                Label("+ \(step) ml", systemImage: "waterbottle.fill").labelStyle(.titleAndIcon)
            }
            .display(.headline)
            .buttonStyle(.pill(.water, height: 60, fullWidth: false))
            .fixedSize()
            .accessibilityLabel("Somar \(step) ml de água")
            // O toque longo é o atalho para uma garrafa; o toque continua sendo um copo.
            .contextMenu {
                ForEach(Self.bottles, id: \.ml) { bottle in
                    Button("\(bottle.name), \(Format.liters(bottle.ml))", systemImage: bottle.symbol) { onAdd(bottle.ml) }
                }
            }
            .accessibilityActions {
                ForEach(Self.bottles.dropFirst(), id: \.ml) { bottle in
                    Button("Somar \(bottle.name.lowercased()), \(Format.liters(bottle.ml))") { onAdd(bottle.ml) }
                }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.vertical, 8)
        .frame(minHeight: isCompact ? 80 : 96)
        .fixedSize(horizontal: false, vertical: true)
        .background { water }
        .clipShape(.rect(cornerRadius: 32))
        .animation(.default, value: amount)
        .animation(.snappy, value: last)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: amount)
        .onChange(of: amount) { old, new in last = new > old ? Sip(ml: (last?.ml ?? 0) + new - old) : nil }
        .task(id: last) {
            guard last != nil, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
            last = nil
        }
    }

    private var detail: String {
        if amount >= goal { return "Meta de água batida" }
        // Com o "Desfazer" ao lado, sobra menos espaço.
        return last == nil ? "faltam \(Format.liters(goal - amount)) de água" : "de \(Format.liters(goal))"
    }

    private var water: some View {
        GeometryReader { proxy in
            let level = min(Double(amount) / Double(max(goal, 1)), 1)
            // Cheia ou vazia, a crista fica fora do cartão.
            let top = level >= 1 ? -Wave.height * 2 : level <= 0 ? proxy.size.height : proxy.size.height * (1 - level)
            Wave()
                .fill(Color.water)
                .frame(width: proxy.size.width + Wave.length, height: proxy.size.height + Wave.height * 4)
                .offset(y: top)
                .animation(.spring(duration: 0.9, bounce: 0.35), value: amount)
                .offset(x: isShifted ? -Wave.length : 0)
                .animation(.easeOut(duration: 2), value: isShifted)
        }
        .background(Color.card)
        .onChange(of: amount) { if !reduceMotion { isShifted.toggle() } }
    }
}

/// O desenho é feito uma vez; o movimento só o desloca. Parada, a água não gasta nada.
private nonisolated struct Wave: Shape {
    static let length = 240.0
    static let height = 2.5

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: rect.height))
            for x in stride(from: 0, through: rect.width + 6, by: 6) {
                path.addLine(to: CGPoint(x: x, y: Self.height * (1 + sin(x / Self.length * 2 * .pi))))
            }
            path.addLine(to: CGPoint(x: rect.width + 6, y: rect.height))
            path.closeSubpath()
        }
    }
}

/// A água no alto de Hoje: o quanto foi, com a cor subindo por dentro, e um copo num toque.
/// O toque longo no "+" é o atalho para uma garrafa; logo depois de beber, o "+" vira "Desfazer".
struct WaterPill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let amount: Int
    let goal: Int
    let onAdd: (Int) -> Void
    let onOpen: () -> Void
    @State private var last: Int?
    /// O gole que está caindo. A água só sobe quando ele chega.
    @State private var sip: Sip?
    /// O que a água mostra: fica no nível de antes enquanto o gole cai.
    @State private var shown: Int?
    /// Muda a cada gole que chega: a borda balança.
    @State private var splashes = 0
    /// Muda quando um gole bate a meta: as bolhas sobem e a pílula dá um pulo.
    @State private var goals = 0
    /// O gole veio do "+", e não das outras medidas.
    @State private var isFromPlus = false
    @State private var size = CGSize.zero
    @State private var plus = CGPoint.zero

    private nonisolated static let space = "pilula"

    private let step = 250
    private static let bottles: [(name: String, ml: Int, symbol: String)] = [
        ("Copo", 250, "cup.and.saucer.fill"), ("Garrafa pequena", 500, "waterbottle"), ("Garrafa grande", 1000, "waterbottle.fill"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onOpen) {
                HStack(spacing: 5) {
                    Image(systemName: "drop.fill").foregroundStyle(.deepWater)
                    Text(Format.liters(amount))
                        .contentTransition(.numericText(value: Double(amount)))
                        .foregroundStyle(.deepWater)
                }
                .font(.subheadline.weight(.bold))
                .padding(.leading, 12)
                .frame(minHeight: 40)
                .contentShape(.rect)
            }
            .accessibilityLabel("Água, \(Format.liters(amount)) de \(Format.liters(goal))")
            .accessibilityHint("Abre outras medidas")
            Group {
                if let last {
                    Button { onAdd(-last) } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.deepWater)
                            .frame(width: 36, height: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("Desfazer \(Format.number(last)) ml de água")
                }
                    Button { drink(step) } label: { symbol("plus") }
                        .accessibilityLabel("Somar \(step) ml de água")
                        .onGeometryChange(for: CGPoint.self) { proxy in
                            let frame = proxy.frame(in: .named(Self.space))
                            return CGPoint(x: frame.midX, y: frame.midY)
                        } action: { plus = $0 }
                        .contextMenu {
                            ForEach(Self.bottles, id: \.ml) { bottle in
                                Button("\(bottle.name), \(Format.liters(bottle.ml))", systemImage: bottle.symbol) { drink(bottle.ml) }
                            }
                        }
                        .accessibilityActions {
                            ForEach(Self.bottles.dropFirst(), id: \.ml) { bottle in
                                Button("Somar \(bottle.name.lowercased()), \(Format.liters(bottle.ml))") { onAdd(bottle.ml) }
                            }
                        }
            }
            .transition(.opacity)
        }
        .buttonStyle(.plain)
        .background {
            let filled = level(shown ?? amount)
            let water = Color.water
            ZStack {
                Color.card
                Color.clear.keyframeAnimator(initialValue: 0.0, trigger: splashes) { _, bulge in
                    WaterFill(level: filled, bulge: bulge)
                        .fill(water)
                        .animation(.spring(duration: 0.8, bounce: 0.3), value: filled)
                } keyframes: { _ in
                    SpringKeyframe(7, duration: 0.12)
                    SpringKeyframe(-4, duration: 0.2)
                    SpringKeyframe(0, duration: 0.45, spring: .bouncy)
                }
                GoalBubbles().id(goals).opacity(goals == 0 ? 0 : 1)
            }
        }
        .clipShape(.capsule)
        .overlay { Capsule().strokeBorder(Color.line.opacity(0.8), lineWidth: 0.75) }
        .coordinateSpace(.named(Self.space))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .overlay(alignment: .topLeading) { if let sip { SipDrop(sip: sip) { land(sip) }.id(sip.id) } }
        .keyframeAnimator(initialValue: 1.0, trigger: goals) { pill, scale in
            pill.scaleEffect(scale)
        } keyframes: { _ in
            SpringKeyframe(1.1, duration: 0.12)
            SpringKeyframe(1, duration: 0.45, spring: .bouncy)
        }
        .shadow(color: .shade.opacity(0.06), radius: 6, y: 2)
        .padding(.trailing, -2)
        .fixedSize()
        .animation(.snappy, value: last)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: splashes)
        .sensoryFeedback(.success, trigger: goals)
        .onChange(of: amount) { old, new in
            last = new > old ? (last ?? 0) + new - old : nil
            pour(from: old, to: new)
        }
        .task(id: last) {
            guard last != nil, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
            last = nil
        }
    }

    private func level(_ ml: Int) -> Double { min(Double(ml) / Double(max(goal, 1)), 1) }

    private func drink(_ ml: Int) {
        isFromPlus = true
        onAdd(ml)
    }

    /// Um gole a mais cai como gota; a água espera por ela. Desfazer, ou com menos movimento, a água muda na hora.
    private func pour(from old: Int, to new: Int) {
        let fromPlus = isFromPlus
        isFromPlus = false
        guard new > old, !reduceMotion, size.width > 0 else {
            (sip, shown) = (nil, nil)
            return
        }
        let before = shown ?? old
        shown = before
        Task {
            // O "Desfazer" aparece e a pílula se alarga: a borda é medida depois disso. Pelas outras medidas, o gole
            // espera a folha sair da frente.
            if fromPlus { await Task.yield() } else { try? await Task.sleep(for: .milliseconds(650)) }
            let edge = CGPoint(x: min(max(size.width * level(before), 14), size.width - 18), y: size.height / 2)
            let from = fromPlus ? plus : CGPoint(x: edge.x, y: -16)
            let drop = CGFloat(min(11 + Double(new - old) / 50, 22))
            sip = Sip(from: from, to: edge, size: drop, reachesGoal: old < goal && new >= goal)
        }
    }

    private func land(_ arrived: Sip) {
        guard sip == arrived else { return }
        sip = nil
        shown = nil
        splashes += 1
        if arrived.reachesGoal { goals += 1 }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.caption.weight(.heavy))
            .foregroundStyle(.deepWater)
            .frame(width: 26, height: 26)
            .background(Color.water.opacity(0.55), in: .circle)
            .frame(width: 40, height: 44)
            .contentShape(.rect)
    }
}
