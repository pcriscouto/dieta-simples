import SwiftUI

/// Um gole a caminho da água: sai do "+" num arco curto ou, pelas outras medidas, cai do alto. Maior quanto maior o gole.
struct Sip: Equatable, Identifiable {
    let id = UUID()
    let from: CGPoint
    let to: CGPoint
    let size: CGFloat
    /// Este gole bate a meta.
    let reachesGoal: Bool
}

struct SipDrop: View {
    let sip: Sip
    let onLand: () -> Void
    @State private var progress = 0.0

    var body: some View {
        // Do "+" sai num arco; de cima, cai reto.
        let falls = sip.from.x == sip.to.x
        let control = falls
            ? CGPoint(x: sip.from.x, y: (sip.from.y + sip.to.y) / 2)
            : CGPoint(x: (sip.from.x + sip.to.x) / 2, y: min(sip.from.y, sip.to.y) - 26)
        Image(systemName: "drop.fill")
            .font(.system(size: sip.size, weight: .bold))
            .foregroundStyle(Color.deepWater.opacity(0.8))
            .modifier(FlightArc(progress: progress, from: sip.from, control: control, to: sip.to))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeIn(duration: sip.from.x == sip.to.x ? 0.42 : 0.36)) { progress = 1 } completion: { onLand() }
            }
    }
}

/// A água dentro da pílula, da esquerda até o nível. A borda balança quando um gole cai nela.
nonisolated struct WaterFill: Shape {
    var level: Double
    /// Quanto a borda se curva: para fora, para dentro, e assenta.
    var bulge: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(level, bulge) }
        set { (level, bulge) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let edge = rect.width * level
        guard edge > 0 else { return Path() }
        return Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: edge, y: 0))
            path.addQuadCurve(to: CGPoint(x: edge, y: rect.height), control: CGPoint(x: edge + bulge * 2, y: rect.height / 2))
            path.addLine(to: CGPoint(x: 0, y: rect.height))
            path.closeSubpath()
        }
    }
}

/// Ao bater a meta: algumas bolhas sobem pela água e estouram na borda de cima.
struct GoalBubbles: View {
    private static let bubbles: [(x: Double, size: CGFloat, delay: Double)] = [
        (0.18, 5, 0), (0.36, 7, 0.08), (0.52, 4, 0.16), (0.68, 6, 0.04), (0.84, 5, 0.12),
    ]

    var body: some View {
        GeometryReader { proxy in
            ForEach(Array(Self.bubbles.enumerated()), id: \.offset) { _, bubble in
                RisingBubble(size: bubble.size, delay: bubble.delay, height: proxy.size.height)
                    .position(x: proxy.size.width * bubble.x, y: proxy.size.height / 2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct RisingBubble: View {
    let size: CGFloat
    let delay: Double
    let height: CGFloat
    @State private var isUp = false
    @State private var isPopped = false

    var body: some View {
        Circle()
            .strokeBorder(.white.opacity(0.9), lineWidth: 1.2)
            .background(Circle().fill(.white.opacity(0.35)))
            .frame(width: size, height: size)
            .scaleEffect(isPopped ? 1.9 : 1)
            .opacity(isPopped ? 0 : 1)
            .offset(y: isUp ? -height / 2 + 4 : height / 2 - 4)
            .task {
                guard (try? await Task.sleep(for: .seconds(delay))) != nil else { return }
                withAnimation(.easeOut(duration: 0.5)) { isUp = true } completion: {
                    withAnimation(.easeIn(duration: 0.15)) { isPopped = true }
                }
            }
    }
}
