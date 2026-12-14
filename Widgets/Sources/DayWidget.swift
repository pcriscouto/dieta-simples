import DietDomain
import DietGlance
import SwiftUI
import WidgetKit

/// O dia como uma paisagem: o sol percorre as refeições, e a água do dia fica embaixo.
struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        DietWidget(
            kind: "dia", name: "Meu dia", about: "O sol passa pelas refeições, e a água sobe até a meta.",
            families: [.systemLarge], followsSun: true
        ) { moment in
            Canvas(light: moment.light, background: { $0.kind == .night ? $0.background : moment.light.sky }) {
                DayView(moment: moment, size: $0)
            }
        }
    }
}

extension Moment.Light {
    fileprivate var sky: Color {
        switch self {
        case .dawn: Color(red: 0.99, green: 0.94, blue: 0.84)
        case .day: Color(red: 0.93, green: 0.96, blue: 0.95)
        case .dusk: Color(red: 0.97, green: 0.89, blue: 0.8)
        case .night: .ink
        }
    }
    fileprivate var star: Color {
        switch self {
        case .dawn, .day: Color(red: 0.96, green: 0.75, blue: 0.24)
        case .dusk: Color(red: 0.93, green: 0.55, blue: 0.23)
        case .night: Color(red: 0.95, green: 0.94, blue: 0.89)
        }
    }
}

private struct DayView: View {
    @Environment(\.look) private var look
    let moment: Moment
    let size: CGSize

    /// O arco no desenho original, de 338 × 354.
    private var unit: CGFloat { size.width / 338 }
    private var center: CGPoint { CGPoint(x: size.width / 2, y: size.height * 0.627) }
    private var radius: CGSize { CGSize(width: 132 * unit, height: size.height * 0.48) }

    private func point(_ position: Double) -> CGPoint {
        let angle = Double.pi * (1 - position)
        return CGPoint(x: center.x + radius.width * cos(angle), y: center.y - radius.height * sin(angle))
    }

    var body: some View {
        let path = SunPath(moment)
        ZStack {
            Water(moment: moment, size: size, range: 0.06...0.29)
            ZStack {
                arc
                sun(path)
            }
            // No visual em vidro os pratos são transparentes: nada pode passar por trás deles.
            .mask { sky(around: path) }
            ForEach(path.places, id: \.stop.id) { place in plate(place, path).position(point(place.position)) }
            VStack(spacing: 8) {
                MealText(moment: moment, size: 19, lines: 2, alignment: .center)
                EatButton(moment: moment)
            }
            .frame(width: 156 * unit)
            .position(x: center.x, y: size.height * 0.51)
            water
        }
    }

    private var arc: some View {
        Path { path in
            path.move(to: point(0))
            for step in 1...60 { path.addLine(to: point(Double(step) / 60)) }
        }
        .stroke(look.text.opacity(0.35), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [0.1, 9]))
        .accessibilityHidden(true)
    }

    private func sky(around path: SunPath) -> Path {
        path.places.reduce(Path(CGRect(origin: .zero, size: size))) { sky, place in
            let side = side(of: place.stop, path) + (isLit(place.stop) ? 10 * unit : 0)
            let center = point(place.position)
            return sky.subtracting(Path(ellipseIn: CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)))
        }
    }

    private func sun(_ path: SunPath) -> some View {
        Circle()
            .fill(look.kind == .tinted ? .white : moment.light.star)
            .frame(width: 28 * unit)
            .background { if moment.light != .night { Circle().fill(moment.light.star.opacity(0.25)).padding(-7 * unit) } }
            .position(point(path.position(at: moment.minutes)))
            .accessibilityHidden(true)
    }

    @ViewBuilder private func plate(_ place: SunPath.Place, _ path: SunPath) -> some View {
        switch place.stop {
        case .done(let count):
            China(size: side(of: place.stop, path)) { Text("\(count)").rounded(15).foregroundStyle(look.accent) }
                .accessibilityElement()
                .accessibilityLabel("\(count) refeições resolvidas")
        case .meal(let index):
            let meal = moment.day.meals[index]
            Dish(meal: meal, size: side(of: place.stop, path))
                .background { if isLit(place.stop) { Circle().strokeBorder(glow, lineWidth: 5.5 * unit).padding(-5 * unit) } }
        }
    }

    private func side(of stop: SunPath.Stop, _ path: SunPath) -> CGFloat {
        let side: CGFloat = switch stop {
        case .done: 38
        case .meal(let index) where index == moment.focus: path.isCrowded ? 62 : 68
        case .meal(let index): !path.isCrowded ? 47 : moment.day.meals[index].state == .open ? 41 : 27
        }
        return side * unit
    }

    /// Perto da hora, o sol acende o prato da vez.
    private func isLit(_ stop: SunPath.Stop) -> Bool {
        guard case .meal(let index) = stop, index == moment.focus else { return false }
        return abs(moment.day.meals[index].minutes - moment.minutes) <= 45
    }

    private var glow: Color { look.kind == .tinted ? .white.opacity(0.7) : moment.light.star }

    private var water: some View {
        HStack(alignment: .center) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Format.liters(moment.day.waterMl))
                    .rounded(24)
                    .contentTransition(.numericText(value: Double(moment.day.waterMl)))
                Text("de \(Format.liters(moment.day.waterGoalMl))").font(.system(size: 14, weight: .medium)).opacity(0.8)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer()
            Button("+ \(WidgetAction.drinkMl) ml", intent: WidgetAction.drink.intent)
                .buttonStyle(RoundButton(color: look.waterButton, onColor: look.onWaterButton))
                .accessibilityLabel("Somar \(WidgetAction.drinkMl) ml de água")
        }
        .padding(.leading, 16)
        .padding([.trailing, .bottom], 12)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

extension SunPath.Stop {
    /// A mesma refeição desliza no arco quando as outras mudam.
    fileprivate var id: Int {
        switch self {
        case .meal(let index): index
        case .done: -1
        }
    }
}
