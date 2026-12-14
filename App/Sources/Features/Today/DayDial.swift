import DietDomain
import SwiftUI

/// O prato da vez dentro do aro do dia. Sem prato, todas as refeições foram feitas.
struct DayDial: View {
    let day: DayOverview
    let dish: MealOption?
    let size: CGFloat

    var body: some View {
        ZStack {
            DayRing(day: day)
            Group {
                if let dish {
                    Plate(dish: dish)
                        .shadow(color: .ink.opacity(0.18), radius: 13, y: 8)
                        .id(dish.name)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                } else {
                    goalReached.transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .frame(width: size * 0.74)
        }
        .frame(width: size)
    }

    /// Com uma refeição pulada o dia fecha, mas a meta não foi batida.
    private var closed: String { day.skippedCount > 0 ? "Dia fechado" : "Meta batida" }

    private var goalReached: some View {
        Circle().fill(day.isComplete ? Color.leaf : .white).overlay {
            VStack(spacing: size * 0.03) {
                Image(systemName: day.isComplete ? "checkmark" : "fork.knife").font(.system(size: size * 0.17, weight: .bold))
                Text(day.isComplete ? closed : "Refeições em dia").display(.title3).lineLimit(1).minimumScaleFactor(0.5)
            }
            .padding(.horizontal, size * 0.09)
            .foregroundStyle(day.isComplete ? .white : .leaf)
        }
        .animation(.spring(duration: 0.5), value: day.isComplete)
    }
}

/// O aro do dia: um arco por refeição, do tamanho das calorias, e um ponto por vitamina.
private struct DayRing: View {
    let day: DayOverview

    // Medidas num desenho de 320 pontos, que acompanha o tamanho da tela.
    private let drawing = 320.0
    private let ringRadius = 133.0
    private let ringWidth = 12.0
    private let dotOrbit = 152.0
    private let dotRadius = 4.6
    private let gapDegrees = 4.6
    private let dotSpacingDegrees = 6.0

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / drawing, y: size.width / drawing)
            for arc in day.arcs {
                let start = arc.start * 360 - 90
                let end = arc.end * 360 - 90
                context.stroke(
                    ring(from: start + gapDegrees, to: end - gapDegrees),
                    with: .color(arc.entry.isEaten ? .leaf : .line),
                    style: StrokeStyle(lineWidth: arc.entry.isSkipped ? ringWidth / 3 : ringWidth, lineCap: .round))

                let vitamins = arc.entry.vitamins
                for (index, vitamin) in vitamins.enumerated() {
                    let offset = (Double(index) - Double(vitamins.count - 1) / 2) * dotSpacingDegrees
                    let dot = dot(at: (start + end) / 2 + offset)
                    if vitamin.isTaken { context.fill(dot, with: .color(.leaf)) }
                    context.stroke(dot, with: .color(.leaf), lineWidth: 2)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(
            "\(day.eatenCount) de \(day.meals.count) refeições, \(day.takenCount) de \(day.vitamins.count) vitaminas")
    }

    private var center: CGPoint { CGPoint(x: drawing / 2, y: drawing / 2) }

    private func ring(from start: Double, to end: Double) -> Path {
        Path {
            $0.addArc(
                center: center, radius: ringRadius, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
        }
    }

    private func dot(at degrees: Double) -> Path {
        let angle = Angle.degrees(degrees).radians
        return Path(
            ellipseIn: CGRect(
                x: center.x + dotOrbit * cos(angle) - dotRadius, y: center.y + dotOrbit * sin(angle) - dotRadius,
                width: dotRadius * 2, height: dotRadius * 2))
    }
}
