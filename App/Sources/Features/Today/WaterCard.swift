import DietDomain
import SwiftUI

/// A faixa de água, que enche conforme a meta.
struct WaterCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        ZStack {
            Color.white
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)
                Wave(level: min(Double(amount) / Double(max(goal, 1)), 1), phase: reduceMotion ? 0 : time)
                    .fill(Color.water)
                    .animation(.spring(duration: 0.9, bounce: 0.35), value: amount)
            }
        }
    }
}

private nonisolated struct Wave: Shape {
    var level: Double
    let phase: Double
    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard level > 0.001 else { return Path() }
        let top = rect.height * (1 - level)
        // Cheia, a água fica lisa.
        let height = level > 0.995 ? 0 : 2.5
        return Path { path in
            path.move(to: CGPoint(x: 0, y: rect.height))
            for x in stride(from: 0, through: rect.width + 6, by: 6) {
                path.addLine(to: CGPoint(x: x, y: top + sin(x / 38 + phase * 1.8) * height))
            }
            path.addLine(to: CGPoint(x: rect.width + 6, y: rect.height))
            path.closeSubpath()
        }
    }
}
