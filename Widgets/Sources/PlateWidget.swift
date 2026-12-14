import DietGlance
import SwiftUI
import WidgetKit

/// A próxima refeição, com o prato saindo pelo canto. Na tela bloqueada, em texto.
struct PlateWidget: Widget {
    var body: some WidgetConfiguration {
        DietWidget(
            kind: "prato", name: "Próxima refeição", about: "O prato da vez e a hora dele.",
            families: [.systemSmall, .accessoryRectangular, .accessoryInline]
        ) { PlateView(moment: $0) }
    }
}

private struct PlateView: View {
    @Environment(\.widgetFamily) private var family
    let moment: Moment

    var body: some View {
        switch family {
        case .accessoryInline: InlineMeal(moment: moment)
        case .accessoryRectangular: RectangularMeal(moment: moment)
        default: Canvas(light: moment.light) { small($0.width / 158) }
        }
    }

    private func small(_ unit: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            plate(146 * unit).offset(x: 58 * unit, y: 68 * unit)
            MealText(moment: moment, lines: 2, inset: 16 * unit)
                .padding(.trailing, 8)
                .padding(.leading, 15)
                .padding(.top, 13)
            if let meal = moment.meal, !moment.isAnswered { EatCheck(meal: meal, day: moment.day.key).offset(x: 11, y: 158 * unit - 55) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func plate(_ size: CGFloat) -> some View {
        if let meal = moment.meal {
            // Uma identidade só para cada refeição: a seguinte entra deslizando, e a comida some do mesmo prato.
            Dish(meal: meal, size: size, isCut: true).id(meal.id).transition(.move(edge: .trailing).combined(with: .opacity))
        } else {
            DonePlate(size: size)
        }
    }
}

private struct DonePlate: View {
    @Environment(\.look) private var look
    let size: CGFloat

    var body: some View {
        China(size: size) {
            Image(systemName: "checkmark").font(.system(size: size * 0.24, weight: .semibold)).foregroundStyle(look.accent)
                .offset(x: -size * 0.08, y: -size * 0.1)
        }
        .accessibilityHidden(true)
    }
}

private struct EatCheck: View {
    @Environment(\.look) private var look
    let meal: Glance.Meal
    let day: String

    var body: some View {
        Button(intent: WidgetAction.eat(meal: meal.id, day: day).intent) {
            Image(systemName: "checkmark")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(look.onButton)
                .frame(width: 44, height: 44)
                .background(look.button, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Comi, \(meal.dish)")
    }
}
