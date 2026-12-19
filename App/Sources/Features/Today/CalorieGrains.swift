import SwiftUI

/// As calorias de um prato que acabou de pousar, a caminho do anel do cabeçalho.
struct Grains: Equatable, Identifiable {
    let id = UUID()
    let from: CGRect
    let to: CGRect
}

/// Alguns grãos da cor do anel saem do prato na faixa, fazem um arco e entram no anel, um logo depois do outro.
/// O anel só anda quando o último chega.
struct CalorieGrains: View {
    let grains: Grains
    let onArrive: () -> Void
    @State private var arrived = 0

    private static let count = 5

    var body: some View {
        ZStack {
            ForEach(0..<Self.count, id: \.self) { index in
                Grain(index: index, from: start(index), control: control(index), to: end) {
                    arrived += 1
                    if arrived == Self.count { onArrive() }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: arrived)
    }

    private var end: CGPoint { CGPoint(x: grains.to.midX, y: grains.to.midY) }

    /// Espalhados pela borda de cima do prato.
    private func start(_ index: Int) -> CGPoint {
        let spread = grains.from.width * 0.32
        let share = Double(index) / Double(Self.count - 1) - 0.5
        return CGPoint(x: grains.from.midX + spread * 2 * share, y: grains.from.midY - grains.from.height * 0.15)
    }

    /// O arco sobe primeiro e cai no anel, cada grão um pouco mais aberto que o outro.
    private func control(_ index: Int) -> CGPoint {
        let from = start(index)
        let lift = 24 + Double(index % 3) * 10
        return CGPoint(x: (from.x + end.x) / 2 + Double(index - 2) * 8, y: min(from.y, end.y) - lift)
    }
}

private struct Grain: View {
    let index: Int
    let from: CGPoint
    let control: CGPoint
    let to: CGPoint
    let onArrive: () -> Void
    @State private var progress = 0.0

    var body: some View {
        Circle()
            .fill(Color.clay)
            .frame(width: 9, height: 9)
            .shadow(color: .clay.opacity(0.4), radius: 3)
            .modifier(FlightArc(progress: progress, from: from, control: control, to: to))
            .onAppear {
                withAnimation(.easeIn(duration: 0.5).delay(0.07 * Double(index))) { progress = 1 } completion: { onArrive() }
            }
    }
}

/// Um ponto numa curva de um lugar a outro: cresce ao sair e some ao chegar.
struct FlightArc: ViewModifier, Animatable {
    var progress: Double
    let from: CGPoint
    let control: CGPoint
    let to: CGPoint

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let t = progress
        let x = (1 - t) * (1 - t) * from.x + 2 * (1 - t) * t * control.x + t * t * to.x
        let y = (1 - t) * (1 - t) * from.y + 2 * (1 - t) * t * control.y + t * t * to.y
        content
            .scaleEffect(t < 0.15 ? 0.4 + t * 4 : 1 - max(t - 0.7, 0) * 1.6)
            .opacity(t == 0 || t >= 1 ? 0 : 1)
            .position(x: x, y: y)
    }
}
