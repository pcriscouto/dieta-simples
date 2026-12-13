import DietDomain
import SwiftUI

/// O prato da vez dentro do aro do dia. Sem prato, a meta foi batida.
struct DayDial: View {
    let day: DayOverview
    let dish: MealOption?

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
            .containerRelativeFrame(.horizontal) { width, _ in size(in: width) * 0.74 }
        }
        .containerRelativeFrame(.horizontal) { width, _ in size(in: width) }
    }

    private func size(in width: CGFloat) -> CGFloat { min(width - 90, 300) }

    private var goalReached: some View {
        Circle().fill(Color.leaf).overlay {
            VStack(spacing: 8) {
                Image(systemName: "checkmark").font(.system(size: 52, weight: .bold))
                Text("Meta batida").display(.title2)
            }
            .foregroundStyle(.white)
        }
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
                    style: StrokeStyle(lineWidth: ringWidth, lineCap: .round))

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
