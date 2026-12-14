import DietDomain
import SwiftUI

/// Medidas além dos 250 ml do botão.
struct WaterSheet: View {
    @Environment(\.dismiss) private var dismiss
    let amount: Int
    let onAdd: (Int) -> Void

    /// Mililitros e a altura do copo no desenho.
    private let glasses: [(ml: Int, size: CGSize)] = [
        (150, CGSize(width: 26, height: 34)), (250, CGSize(width: 32, height: 44)),
        (500, CGSize(width: 36, height: 62)), (750, CGSize(width: 40, height: 78)),
    ]

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 10) {
                Text("Quanto você bebeu?").display(.title2)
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
            }
        }
    }

    private func add(_ ml: Int) {
        onAdd(ml)
        dismiss()
    }
}

/// Um copo com água até perto da borda.
private struct Glass: View {
    var body: some View {
        ZStack {
            Cup(from: 0.28).fill(Color.water)
            Cup(from: 0).stroke(Color.deepWater, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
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
