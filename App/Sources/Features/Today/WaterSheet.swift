import DietDomain
import SwiftUI

/// Medidas além dos 250 ml do botão, e a meta.
struct WaterSheet: View {
    @Environment(\.dismiss) private var dismiss
    let amount: Int
    /// `nil` num dia que passou ou sem cardápio: a meta só muda daqui para a frente.
    let goal: Int?
    /// De qual cardápio é a meta, quando há mais de um.
    let plan: String?
    let onAdd: (Int) -> Void
    let onGoal: (Int) -> Void

    /// Mililitros e a altura do copo no desenho.
    private let glasses: [(ml: Int, size: CGSize)] = [
        (150, CGSize(width: 26, height: 34)), (250, CGSize(width: 32, height: 44)),
        (500, CGSize(width: 36, height: 62)), (750, CGSize(width: 40, height: 78)),
    ]

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.map { "Água · \(Format.liters(amount)) de \(Format.liters($0))" } ?? "Água · \(Format.liters(amount))")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.deepWater)
                        .contentTransition(.numericText(value: Double(amount)))
                    Text("Quanto você bebeu?").font(.system(.title, design: .serif).italic()).foregroundStyle(.deepWater)
                }
                .padding(.bottom, 4)
                HStack(spacing: 8) {
                    ForEach(glasses, id: \.ml) { glass in
                        Button { add(glass.ml) } label: {
                            VStack(spacing: 10) {
                                Glass().frame(width: glass.size.width, height: glass.size.height)
                                Text("\(glass.ml) ml").display(.callout).lineLimit(1).minimumScaleFactor(0.6)
                            }
                            .padding(.horizontal, 4)
                            .padding(.bottom, 14)
                            .frame(maxWidth: .infinity, minHeight: 132, alignment: .bottom)
                            .background(Color.water.opacity(0.4), in: .rect(cornerRadius: 24))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Somar \(glass.ml) ml de água")
                    }
                }
                Button("Tirar 250 ml") { add(-250) }
                    .font(.callout.weight(.semibold))
                    .buttonStyle(.pill(.plain, height: 46))
                    .disabled(amount == 0)
                    .opacity(amount == 0 ? 0.4 : 1)
                if let goal {
                    Hairline()
                    goalRow(goal)
                }
            }
        }
    }

    private func goalRow(_ goal: Int) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Meta").font(.body.weight(.semibold))
                if let plan { Text(plan).font(.footnote).foregroundStyle(.muted).lineLimit(1) }
            }
            Spacer(minLength: 4)
            step("minus", "Diminuir a meta", to: goal - 250)
            Text(Format.liters(goal))
                .display(.title3)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(goal)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 76)
                .accessibilityLabel("Meta de água, \(Format.liters(goal))")
            step("plus", "Aumentar a meta", to: goal + 250)
        }
        .padding(.top, 4)
        .sensoryFeedback(.selection, trigger: goal)
    }

    private func step(_ symbol: String, _ label: String, to goal: Int) -> some View {
        let isAllowed = DayPlan.waterLimits.contains(goal)
        return Button { withAnimation(.snappy) { onGoal(goal) } } label: {
            Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44).background(.soft, in: .circle)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!isAllowed)
        .opacity(isAllowed ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private func add(_ ml: Int) {
        onAdd(ml)
        dismiss()
    }
}

/// Um copo com água; cheio, ela fica perto da borda.
struct Glass: View {
    /// De 0 a 1.
    var level = 1.0

    var body: some View {
        ZStack {
            if level > 0 { Cup(from: 1 - 0.72 * level).fill(Color.water) }
            Cup(from: 0).stroke(level > 0 ? Color.deepWater : .line, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// A silhueta do copo, mais estreita embaixo, de uma altura (0 é a borda) até o fundo.
private nonisolated struct Cup: Shape {
    let from: Double

    func path(in rect: CGRect) -> Path {
        let taper = rect.width * 0.14
        return Path {
            $0.move(to: CGPoint(x: taper * from, y: rect.height * from))
            $0.addLine(to: CGPoint(x: rect.width - taper * from, y: rect.height * from))
            $0.addLine(to: CGPoint(x: rect.width - taper, y: rect.height))
            $0.addLine(to: CGPoint(x: taper, y: rect.height))
            $0.closeSubpath()
        }
    }
}
