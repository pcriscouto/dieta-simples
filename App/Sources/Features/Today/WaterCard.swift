import DietDomain
import SwiftUI

/// A faixa de água, que enche conforme a meta.
struct WaterCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Alterna a cada gole: a onda corre para um lado e depois para o outro.
    @State private var isShifted = false
    let amount: Int
    let goal: Int
    let onAdd: (Int) -> Void

    private let step = 250

    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Format.liters(amount))
                    .display(.title2)
                    .contentTransition(.numericText(value: Double(amount)))
                Text(amount >= goal ? "Meta de água batida" : "de \(Format.liters(goal)) de água")
                    .font(.subheadline)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            Button { onAdd(-step) } label: {
                Image(systemName: "minus").font(.title3.weight(.semibold)).frame(width: 44, height: 48)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(amount == 0)
            .accessibilityLabel("Tirar \(step) ml de água")
            Button("+ \(step) ml") { onAdd(step) }
                .display(.headline)
                .buttonStyle(.pill(.soft, height: 48, fullWidth: false))
                .accessibilityLabel("Somar \(step) ml de água")
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.vertical, 14)
        .background { water }
        .clipShape(.rect(cornerRadius: 24))
        .animation(.default, value: amount)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: amount)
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
        .background(.white)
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
