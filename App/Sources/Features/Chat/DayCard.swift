import DietDomain
import SwiftUI

/// Um dia do registro: o anel das calorias, os macros, a água e os pratos. Tocar numa medida mostra quanto veio de cada refeição.
struct DayCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let record: DayRecord
    let today: CalendarDay
    let yesterday: CalendarDay?
    /// A medida aberta por refeição. `nil` mostra só os pratos.
    @State var measure: Measure?
    /// Os traços se enchem depois que o cartão aparece.
    @State private var isFilled = false

    /// O que foi comido e o que faltou, na ordem do dia.
    private enum Stop: Identifiable {
        case eaten(DayRecord.Entry), missed(DayRecord.Missed)

        var id: String {
            switch self {
            case .eaten(let entry): entry.id
            case .missed(let meal): meal.id
            }
        }
        var minutes: Int {
            switch self {
            case .eaten(let entry): entry.minutes
            case .missed(let meal): meal.minutes
            }
        }
    }

    private var stops: [Stop] {
        (record.entries.map(Stop.eaten) + record.missed.map(Stop.missed)).sorted { $0.minutes < $1.minutes }
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 20)) : AnyLayout(HStackLayout(spacing: 18))
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).display(.title2).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Text("\(record.day.number) de \(record.day.monthName.lowercased())")
                    .font(.subheadline).foregroundStyle(.muted)
            }
            if record.isEmpty && !record.missed.contains(where: \.isSkipped) {
                Label("Nenhum registro neste dia.", systemImage: "calendar").foregroundStyle(.muted)
            } else if let measure, !stops.isEmpty {
                detailHeader(measure)
                rows(measure)
                toggle("Voltar ao resumo", symbol: "chart.pie") { open(measure) }
            } else {
                layout {
                    ring
                    VStack(spacing: 2) {
                        bar(.protein, order: 1)
                        bar(.carbs, order: 2)
                        bar(.fat, order: 3)
                        bar(.water, order: 4)
                    }
                }
                if !stops.isEmpty {
                    Hairline()
                    plates
                    toggle("Ver por refeição", symbol: "chart.bar.xaxis") { open(.calories) }
                }
            }
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
        .onAppear { isFilled = true }
        .sensoryFeedback(.selection, trigger: measure)
    }

    private var title: String {
        if record.day == today { return "Hoje" }
        return record.day == yesterday ? "Ontem" : record.day.weekday.name
    }

    private func toggle(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.leaf.opacity(0.08), in: .capsule)
        }
        .buttonStyle(.plain).foregroundStyle(.leaf)
    }

    private func detailHeader(_ selected: Measure) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(record.spoken(selected)).display(.headline).monospacedDigit()
                Spacer(minLength: 0)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Measure.allCases.filter(\.isFood), id: \.self) { item in
                        Button { if item != selected { open(item) } } label: {
                            Text(item.name).font(.footnote.weight(.semibold))
                                .padding(.horizontal, 11).frame(minHeight: 38)
                                .foregroundStyle(item == selected ? Color.white : .ink)
                                .background(item == selected ? Color.leaf : .soft, in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(record.spoken(item))
                        .accessibilityAddTraits(item == selected ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func open(_ item: Measure) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { measure = measure == item ? nil : item }
    }

    // MARK: As medidas

    private var ring: some View {
        Button { open(.calories) } label: {
            ZStack {
                Circle().inset(by: 4).stroke(Color.soft, lineWidth: 8)
                Circle().inset(by: 4)
                    .trim(from: 0, to: isFilled ? record.share(.calories) : 0)
                    .stroke(Color.leaf, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(record.kcal > 0 ? 1 : 0)
                    .animation(fill(order: 0), value: isFilled)
                VStack(spacing: 0) {
                    Text(Format.number(record.kcal)).display(.title)
                    Text(record.goal(.calories).map { "de \(Measure.calories.text($0))" } ?? "kcal").font(.footnote).foregroundStyle(.muted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(20)
            }
            .frame(width: 128, height: 128)
            .background(measure == .calories ? Color.leaf.opacity(0.1) : .clear, in: .circle)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .modifier(Spoken(record: record, measure: .calories, isOn: measure == .calories))
    }

    @ViewBuilder private func bar(_ item: Measure, order: Int) -> some View {
        // A água não vem das refeições: não há o que abrir.
        if item.isFood {
            Button { open(item) } label: { line(item, order: order) }
                .buttonStyle(.plain)
                .modifier(Spoken(record: record, measure: item, isOn: measure == item))
        } else {
            line(item, order: order).modifier(Spoken(record: record, measure: item, isOn: false))
        }
    }

    private func line(_ item: Measure, order: Int) -> some View {
        let amount = item.number(record.value(item)) + (record.isMinimum(item) ? "+" : "")
        let total = record.goal(item).map { "de \(item.text($0))" } ?? item.unit
        return VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(item.name)
                Spacer(minLength: 0)
                Text("\(Text(amount).fontWeight(.semibold)) \(Text(total).foregroundStyle(.muted))")
                    .font(.system(.footnote, design: .rounded))
                    .monospacedDigit()
            }
            .font(.footnote)
            GeometryReader { proxy in
                Capsule().fill(Color.soft)
                    .overlay(alignment: .leading) {
                        Capsule().fill(item.tint).frame(width: proxy.size.width * (isFilled ? record.share(item) : 0))
                    }
                    .clipShape(.capsule)
            }
            .frame(height: 5)
            .animation(fill(order: order), value: isFilled)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(measure == item ? item.tint.opacity(0.1) : .clear, in: .rect(cornerRadius: 12))
        .contentShape(.rect)
    }

    private struct Spoken: ViewModifier {
        let record: DayRecord
        let measure: Measure
        let isOn: Bool

        func body(content: Content) -> some View {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(measure.name)
                .accessibilityValue(record.spoken(measure))
                .accessibilityAddTraits(measure.isFood ? (isOn ? [.isButton, .isSelected] : .isButton) : [])
                .accessibilityHint(measure.isFood ? "Mostra quanto veio de cada refeição" : "")
        }
    }

    /// Um traço depois do outro.
    private func fill(order: Int) -> Animation? {
        reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.1).delay(0.12 + Double(order) * 0.07)
    }

    // MARK: Os pratos

    private var plates: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: min(max(stops.count, 4), 6)), spacing: 12) {
            ForEach(stops) { stop in
                Button { open(.calories) } label: {
                    VStack(spacing: 5) {
                        picture(stop).frame(width: 46, height: 46)
                        Text(Format.time(stop.minutes)).font(.caption).foregroundStyle(.muted).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(stop))
            }
        }
    }

    private func rows(_ measure: Measure) -> some View {
        // A barra compara as refeições entre si; a maior ocupa a linha toda.
        let most = record.entries.compactMap(measure.amount).max() ?? 0
        return VStack(spacing: 14) {
            ForEach(stops) { stop in
                HStack(spacing: 12) {
                    picture(stop).frame(width: 46, height: 46)
                    switch stop {
                    case .eaten(let entry):
                        let amount = measure.amount(in: entry)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.mealName + (entry.mealName.hasSuffix(Format.time(entry.minutes)) ? "" : " · " + Format.time(entry.minutes))).font(.footnote).foregroundStyle(.muted)
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(entry.dish.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                                Spacer(minLength: 0)
                                Text(amount.map(measure.text) ?? "?").display(.subheadline).monospacedDigit().fixedSize()
                                    .contentTransition(.numericText(value: amount ?? 0))
                                    .accessibilityLabel(amount.map(measure.text) ?? "não se sabe")
                            }
                            GeometryReader { proxy in
                                Capsule().fill(measure.tint)
                                    .frame(width: most > 0 ? proxy.size.width * max((amount ?? 0) / most, 0) : 0)
                            }
                            .frame(height: 4)
                            .padding(.top, 2)
                            .accessibilityHidden(true)
                        }
                    case .missed(let meal):
                        Text(meal.mealName).font(.subheadline).foregroundStyle(.muted)
                        Spacer(minLength: 0)
                        Text(meal.isSkipped ? "Pulou" : "Sem marca").font(.footnote).foregroundStyle(.muted)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func picture(_ stop: Stop) -> some View {
        switch stop {
        case .eaten(let entry): Plate(dish: entry.dish, symbol: MealSymbol.at(entry.minutes))
        case .missed(let meal): MissingPlate(symbol: meal.isSkipped ? "forward.end" : nil)
        }
    }

    private func label(_ stop: Stop) -> String {
        switch stop {
        case .eaten(let entry): "\(entry.mealName), \(entry.dish.name), \(Format.number(entry.kcal)) kcal"
        case .missed(let meal): "\(meal.mealName), \(meal.isSkipped ? "pulou" : "sem marca")"
        }
    }
}

/// O lugar de um prato que não foi comido.
struct MissingPlate: View {
    let symbol: String?

    var body: some View {
        Circle().strokeBorder(Color.muted.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [4, 3])).overlay {
            if let symbol { Image(systemName: symbol).font(.footnote.weight(.semibold)).foregroundStyle(.muted) }
        }
    }
}
