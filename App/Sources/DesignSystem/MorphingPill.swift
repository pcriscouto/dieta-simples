import SwiftUI

/// Um botão em cápsula que, ao toque, encolhe até virar um círculo e gira. Quando o que ele faz já está feito, o anel se
/// fecha num ✓ antes de a ação seguir; quando a espera continua na tela seguinte, ela segue girando.
struct MorphingPill<Label: View>: View {
    enum Ending {
        /// O anel fecha e o ✓ se desenha.
        case check
        /// A pílula só vira o círculo que gira: a espera continua em outra tela.
        case spinner
    }

    let kind: PillStyle.Kind
    var height: CGFloat = 54
    var ending = Ending.check
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = Phase.idle
    @State private var isSpinning = false

    private enum Phase { case idle, busy, done }

    var body: some View {
        Button(action: start) {
            label().opacity(phase == .idle ? 1 : 0)
        }
        .buttonStyle(.pill(kind, height: height))
        .overlay { if phase != .idle { mark.transition(.opacity) } }
        // Encolhe pelo meio: o lugar do botão continua o mesmo, e o vizinho não cresce.
        .frame(width: phase == .idle ? nil : height)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(phase == .idle)
        .sensoryFeedback(trigger: phase) { _, new in new == .done ? .success : nil }
        .onDisappear {
            phase = .idle
            isSpinning = false
        }
    }

    private var mark: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: phase == .done ? 1 : 0.72)
                .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
                .animation(isSpinning ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default, value: isSpinning)
            Check()
                .trim(from: 0, to: phase == .done ? 1 : 0)
                .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .padding(height * 0.22)
        }
        .padding(7)
        .accessibilityHidden(true)
    }

    private func start() {
        if reduceMotion { return action() }
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) { phase = .busy }
        isSpinning = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(ending == .check ? 380 : 450))
            if ending == .check {
                isSpinning = false
                withAnimation(.easeOut(duration: 0.3)) { phase = .done }
                try? await Task.sleep(for: .milliseconds(450))
            }
            action()
        }
    }
}

/// O ✓, desenhado da ponta curta para a longa.
nonisolated private struct Check: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.02))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY - rect.height * 0.14))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.14))
        }
    }
}
