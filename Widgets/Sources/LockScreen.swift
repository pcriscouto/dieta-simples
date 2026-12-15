import DietDomain
import DietGlance
import SwiftUI
import WidgetKit

/// Acima da hora: "Almoço às 12:30".
struct InlineMeal: View {
    let moment: Moment

    var body: some View {
        if let meal = moment.meal {
            Label(moment.isAnswered ? moment.title : "\(meal.name) às \(Format.time(meal.minutes))", image: .prato)
        } else {
            Label(moment.title, systemImage: "checkmark")
        }
    }
}

struct RectangularMeal: View {
    let moment: Moment

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                Text(moment.title).fixedSize()
                Text(moment.shortTitle)
            }
            .font(.headline)
            .widgetAccentable()
            Text(moment.detail).lineLimit(doses.isEmpty ? 2 : 1)
            if !doses.isEmpty { Text(doses).foregroundStyle(.secondary).lineLimit(1) }
        }
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.clear, for: .widget)
    }

    /// As vitaminas para tomar junto.
    private var doses: String {
        guard let meal = moment.meal, let group = moment.day.vitamins.first(where: { $0.meal == meal.name && $0.minutes == meal.minutes })
        else { return "" }
        return group.doses.filter { !$0.isTaken }.map(\.name).joinedInPortuguese
    }
}

/// Uma parte para cada refeição; cheia quando ela está resolvida.
struct MealRing: View {
    let moment: Moment

    var body: some View {
        let count = moment.day.meals.count
        // Resolvidas primeiro: o anel enche na ordem do relógio.
        let settled = moment.day.meals.count { $0.state != .open }
        ZStack {
            ForEach(0..<max(count, 1), id: \.self) { index in
                let gap = count > 1 ? min(0.05, 0.4 / Double(count)) : 0
                Circle()
                    .trim(from: Double(index) / Double(max(count, 1)) + gap / 2, to: Double(index + 1) / Double(max(count, 1)) - gap / 2)
                    .stroke(style: StrokeStyle(lineWidth: 5.5, lineCap: count > 8 ? .butt : .round))
                    .opacity(index < settled ? 1 : 0.3)
            }
            .rotationEffect(.degrees(-90))
            .padding(4)
            (moment.meal == nil && count > 0 ? Image(systemName: "checkmark") : Image(.prato))
                .font(.system(size: 20, weight: .semibold))
        }
        .widgetAccentable()
        .containerBackground(.clear, for: .widget)
        .accessibilityElement()
        .accessibilityLabel("\(settled) de \(count.counted("refeição", "refeições"))")
    }
}

struct WaterDrop: View {
    let moment: Moment

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            GeometryReader { proxy in
                Wave()
                    .fill(.primary.opacity(0.45))
                    .frame(width: proxy.size.width + 40, height: proxy.size.height + 12)
                    .offset(y: proxy.size.height * (1 - moment.waterLevel) - Wave.height * (moment.waterLevel >= 1 ? 2 : 1))
            }
            VStack(spacing: -2) {
                Text(Format.number(Double(moment.day.waterMl) / 1000)).rounded(19).widgetAccentable()
                Text("L").font(.system(size: 11, weight: .semibold))
            }
        }
        .clipShape(.circle)
        .containerBackground(.clear, for: .widget)
        .accessibilityElement()
        .accessibilityLabel("Água, \(Format.liters(moment.day.waterMl)) de \(Format.liters(moment.day.waterGoalMl))")
    }
}
