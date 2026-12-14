import DietGlance
import SwiftUI
import WidgetKit

/// Os pratos do dia em fila, com o da vez maior. Na tela bloqueada, um anel com uma parte para cada refeição.
struct TableWidget: Widget {
    var body: some WidgetConfiguration {
        DietWidget(
            kind: "mesa", name: "Refeições do dia", about: "Todos os pratos de hoje, com o da vez em destaque.",
            families: [.systemMedium, .accessoryCircular]
        ) { TableView(moment: $0) }
    }
}

private struct TableView: View {
    @Environment(\.widgetFamily) private var family
    let moment: Moment

    var body: some View {
        if family == .accessoryCircular {
            MealRing(moment: moment)
        } else {
            Canvas(light: moment.light) { size in
                VStack(spacing: 0) {
                    if moment.day.meals.isEmpty { Spacer() } else { Plates(moment: moment, unit: size.height / 158) }
                    HStack(spacing: 10) {
                        MealText(moment: moment).frame(maxWidth: .infinity, alignment: .leading)
                        EatButton(moment: moment)
                    }
                    .frame(height: 44)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 11)
                .padding(.top, 8)
            }
        }
    }
}

private struct Plates: View {
    @Environment(\.look) private var look
    let moment: Moment
    let unit: CGFloat

    var body: some View {
        let table = Table(moment)
        let small = (moment.day.meals.count > 5 ? 42 : 48) * unit
        HStack(spacing: 0) {
            if table.stacked > 0 {
                stack(table.stacked, small)
                Spacer(minLength: 2)
            }
            ForEach(table.meals, id: \.self) { index in
                Dish(meal: moment.day.meals[index], size: index == moment.focus ? 84 * unit : small)
                if index != table.meals.last { Spacer(minLength: 2) }
            }
            if table.more > 0 {
                Spacer(minLength: 2)
                Text("+\(table.more)").rounded(15).accessibilityLabel("Mais \(table.more)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func stack(_ count: Int, _ size: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            China(size: size) {}
            China(size: size) {}.offset(x: size * 0.17)
            China(size: size) {
                HStack(spacing: 1) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                    Text("\(count)").rounded(16).contentTransition(.numericText())
                }
                .foregroundStyle(look.accent)
            }
            .offset(x: size * 0.34)
        }
        .padding(.trailing, size * 0.34)
        .accessibilityElement()
        .accessibilityLabel("\(count) refeições resolvidas")
    }
}
