import DietDomain
import DietGlance
import SwiftUI
import WidgetKit

/// O widget inteiro é o copo: cada toque soma um gole, e a água sobe.
struct CupWidget: Widget {
    var body: some WidgetConfiguration {
        DietWidget(
            kind: "copo", name: "Água", about: "A água sobe a cada gole, até a meta do dia.",
            families: [.systemSmall, .accessoryCircular]
        ) { CupView(moment: $0) }
    }
}

private struct CupView: View {
    @Environment(\.widgetFamily) private var family
    let moment: Moment

    var body: some View {
        if family == .accessoryCircular {
            WaterDrop(moment: moment)
        } else {
            Canvas(light: moment.light) { size in
                Button(intent: WidgetAction.drink.intent) { Cup(moment: moment, size: size) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Somar \(WidgetAction.drinkMl) ml de água")
                    .accessibilityValue("\(Format.liters(moment.day.waterMl)) de \(Format.liters(moment.day.waterGoalMl))")
            }
        }
    }
}

private struct Cup: View {
    @Environment(\.look) private var look
    let moment: Moment
    let size: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            Water(moment: moment, size: size)
            VStack(alignment: .leading, spacing: 0) {
                Text(Format.liters(moment.day.waterMl))
                    .rounded(34)
                    .contentTransition(.numericText(value: Double(moment.day.waterMl)))
                Text(moment.missingWaterMl > 0 ? "faltam \(Format.liters(moment.missingWaterMl))" : "Meta batida")
                    .font(.system(size: 13, weight: .medium))
                    .opacity(0.8)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 15)
            .padding(.top, 9)
            Text("+ \(WidgetAction.drinkMl) ml")
                .rounded(15)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .foregroundStyle(look.onWaterButton)
                .background(look.waterButton, in: .capsule)
                .padding(11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .contentShape(.rect)
    }
}

/// A água até a altura do que foi bebido. A cada gole, a onda corre para um lado e depois para o outro.
struct Water: View {
    @Environment(\.look) private var look
    let moment: Moment
    let size: CGSize
    /// A parte da altura que a água ocupa com a meta batida.
    var range: ClosedRange<CGFloat> = 0...1

    var body: some View {
        let level = moment.waterLevel
        let share = range.lowerBound + (range.upperBound - range.lowerBound) * level
        // Cheia, a crista fica fora do widget; vazia, some.
        let top = share >= 1 ? -Wave.height * 3 : size.height * (1 - share) - (level > 0 ? Wave.height : 0)
        Wave()
            .fill(look.water)
            .frame(width: size.width + Wave.length, height: size.height + Wave.height * 4)
            .offset(x: moment.day.waterMl / WidgetAction.drinkMl % 2 == 0 ? 0 : -Wave.length * 0.75, y: top)
            .animation(.spring(duration: 0.9, bounce: 0.3), value: moment.day.waterMl)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .accessibilityHidden(true)
    }
}

nonisolated struct Wave: Shape {
    static let length = 160.0
    static let height = 4.0

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: rect.height))
            for x in stride(from: 0, through: rect.width + 4, by: 4) {
                path.addLine(to: CGPoint(x: x, y: Self.height * (1 + sin(x / Self.length * 2 * .pi))))
            }
            path.addLine(to: CGPoint(x: rect.width + 4, y: rect.height))
            path.closeSubpath()
        }
    }
}
