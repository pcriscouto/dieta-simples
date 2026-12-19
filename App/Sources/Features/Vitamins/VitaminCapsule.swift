import SwiftUI

/// O check da vitamina. Ao marcar, o círculo vira cápsula, o verde sobe por dentro, o ✓ gira para o lugar e a cápsula
/// volta a ser círculo. Ao desmarcar, esvazia sem cerimônia.
struct VitaminCapsule: View {
    let isOn: Bool
    /// O verde chegou ao topo: a dose pode seguir para a semana.
    var onFull: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var height: CGFloat = Self.side
    @State private var fill: CGFloat
    @State private var isChecked: Bool
    @State private var filling: Task<Void, Never>?

    private static let side: CGFloat = 27

    init(isOn: Bool, onFull: @escaping () -> Void = {}) {
        self.isOn = isOn
        self.onFull = onFull
        _fill = State(initialValue: isOn ? 1 : 0)
        _isChecked = State(initialValue: isOn)
    }

    var body: some View {
        Color.clear
            .frame(width: Self.side, height: Self.side)
            .overlay {
                ZStack(alignment: .bottom) {
                    Capsule().strokeBorder(Color.muted, lineWidth: 1.2)
                    Rectangle().fill(Color.leaf).frame(height: height * fill)
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(.white)
                        .scaleEffect(isChecked ? 1 : 0.3)
                        .rotationEffect(.degrees(isChecked ? 0 : -140))
                        .opacity(isChecked ? 1 : 0)
                        .frame(maxHeight: .infinity)
                }
                .clipShape(.capsule)
                .frame(width: Self.side - 2, height: height - 2)
            }
            .onChange(of: isOn) { _, isOn in isOn ? take() : empty() }
            .onDisappear { filling?.cancel() }
            .accessibilityHidden(true)
    }

    private func take() {
        filling?.cancel()
        guard !reduceMotion else {
            (fill, isChecked) = (1, true)
            onFull()
            return
        }
        (fill, isChecked) = (0, false)
        filling = Task {
            withAnimation(.snappy(duration: 0.2)) { height = 44 }
            withAnimation(.easeInOut(duration: 0.4).delay(0.08)) { fill = 1 }
            guard (try? await Task.sleep(for: .milliseconds(260))) != nil else { return }
            withAnimation(.spring(duration: 0.4, bounce: 0.45)) { isChecked = true }
            guard (try? await Task.sleep(for: .milliseconds(220))) != nil else { return }
            withAnimation(.spring(duration: 0.45, bounce: 0.35)) { height = Self.side }
            onFull()
        }
    }

    private func empty() {
        filling?.cancel()
        withAnimation(.easeOut(duration: 0.22)) {
            (fill, isChecked, height) = (0, false, Self.side)
        }
    }
}
