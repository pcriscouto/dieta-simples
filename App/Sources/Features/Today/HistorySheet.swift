import DietApplication
import DietDomain
import SwiftUI

/// O mês num calendário e, embaixo, o dia escolhido. A medida tocada (calorias, água…) é a que os anéis do mês mostram.
struct HistorySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var day: CalendarDay
    /// Abre um dia na tela Hoje, para corrigir.
    let onFix: (CalendarDay) -> Void
    @State private var measure = Measure.calories

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        let month = HistoryMonth(model.diary, of: day, today: model.today)
        VStack(spacing: 0) {
            header(month)
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        calendar(month)
                        if let record = month.record(of: day) {
                            DayPanel(record: record, isToday: day == model.today, measure: $measure) {
                                onFix(day)
                                dismiss()
                            }
                        }
                    }
                    .frame(minHeight: proxy.size.height, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .presentationDetents([.large])
        .presentationBackground(Color.ground)
        .foregroundStyle(.ink)
        .sensoryFeedback(.selection, trigger: day)
    }

    // MARK: Partes

    private func header(_ month: HistoryMonth) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(month.title).display(.largeTitle).accessibilityAddTraits(.isHeader)
                Text([measure.name, month.average(measure)].compactMap { $0 }.joined(separator: ", "))
                    .font(.subheadline)
                    .foregroundStyle(.muted)
                    .contentTransition(.opacity)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
            arrow("Mês anterior", "chevron.left", to: month.opening(-1, in: model.diary))
            arrow("Próximo mês", "chevron.right", to: month.opening(1, in: model.diary))
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .frame(width: 32, height: 32)
                    .background(Color.soft, in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Fechar")
        }
        .buttonStyle(.plain)
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .padding(.top, 22)
        .padding(.bottom, 12)
    }

    private func arrow(_ name: String, _ symbol: String, to target: CalendarDay?) -> some View {
        Button { if let target { withAnimation(.snappy) { day = target } } } label: {
            Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44).contentShape(.rect)
        }
        .disabled(target == nil)
        .opacity(target == nil ? 0.25 : 1)
        .accessibilityLabel(name)
    }

    private func calendar(_ month: HistoryMonth) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Weekday.allCases, id: \.self) { weekday in
                    Text(weekday.shortName).frame(maxWidth: .infinity)
                }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.muted)
            .accessibilityHidden(true)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(0..<month.blanks, id: \.self) { _ in Color.clear.frame(height: 1) }
                ForEach(month.cells) { cell in
                    DayCell(cell: cell, measure: measure, isOn: cell.day == day, isToday: cell.day == model.today) {
                        withAnimation(.snappy(duration: 0.25)) { day = cell.day }
                    }
                }
            }
            .id(month.title)
            .transition(.opacity)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 12)
    }
}

extension Measure {
    /// O azul é só da água.
    fileprivate var tint: Color { self == .water ? .deepWater : .leaf }
}

/// Um dia no calendário: o anel diz quanto da meta foi cumprido; dentro dele, o prato principal, a água ou as vitaminas.
private struct DayCell: View {
    let cell: HistoryMonth.Cell
    let measure: Measure
    let isOn: Bool
    let isToday: Bool
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            VStack(spacing: 2) {
                ZStack {
                    if let record = cell.record {
                        let share = record.share(measure)
                        Circle().inset(by: 1.5).stroke(Color.line, lineWidth: 3)
                        Circle().inset(by: 1.5)
                            .trim(from: 0, to: share)
                            .stroke(measure.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .opacity(share > 0 ? 1 : 0)
                        inside(record, share)
                    }
                }
                .frame(width: 46, height: 46)
                Text("\(cell.day.number)")
                    .font(.system(size: 14, weight: cell.record == nil ? .medium : .bold, design: .rounded))
                    .foregroundStyle(isOn ? .white : isToday ? .leaf : cell.record == nil ? .muted : .ink)
                    .frame(minWidth: 28, minHeight: 20)
                    .background(isOn ? measure.tint : .clear, in: .capsule)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(cell.record == nil)
        .accessibilityLabel("\(isToday ? "Hoje, " : "")\(cell.day.weekday.name), dia \(cell.day.number)")
        .accessibilityValue(cell.record?.spoken(measure) ?? "")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder private func inside(_ record: DayRecord, _ share: Double) -> some View {
        switch measure {
        case .water:
            Circle().fill(.white)
                .overlay(alignment: .bottom) { Color.water.frame(height: 36 * share) }
                .clipShape(.circle)
                .frame(width: 36, height: 36)
        case .vitamins:
            if record.value(.vitamins) > 0 {
                Text(measure.number(record.value(.vitamins))).font(.system(size: 17, weight: .bold, design: .rounded))
            }
        default:
            if let entry = record.mainEntry { Plate(dish: entry.dish).frame(width: 36) }
        }
    }
}

/// O dia escolhido: as seis medidas e, embaixo, de onde sai a que está escolhida.
private struct DayPanel: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let record: DayRecord
    let isToday: Bool
    @Binding var measure: Measure
    let onFix: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title.padding(.horizontal, 20)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: typeSize.isAccessibilitySize ? 2 : 3), spacing: 2) {
                ForEach(Measure.allCases, id: \.self, content: tile)
            }
            .padding(10)
            detail.padding(.horizontal, 20)
        }
        .padding(.top, 18)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.white, in: .rect(topLeadingRadius: 32, topTrailingRadius: 32))
    }

    private var title: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(record.day.weekday.name), \(record.day.number)").display(.title2).accessibilityAddTraits(.isHeader)
                // As vitaminas já dizem "de 5".
                if measure != .vitamins, let goal = record.goal(measure) {
                    Text("meta \(measure.text(goal))").font(.subheadline).foregroundStyle(.muted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            // Hoje já está na tela de trás.
            if !isToday {
                Button(record.isEmpty ? "Marcar" : "Corrigir", action: onFix)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.pill(.soft, height: 44, fullWidth: false))
                    .accessibilityHint("Abre o dia na tela Hoje")
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func tile(_ item: Measure) -> some View {
        let isOn = item == measure
        let goal = record.goal(item)
        return Button { withAnimation(.snappy(duration: 0.25)) { measure = item } } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name)
                    .font(.footnote.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? item.tint : .muted)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(item.number(record.value(item)) + (record.isMinimum(item) ? "+" : "")).display(.title3)
                    Text(item == .vitamins ? goal.map { "de \(item.number($0))" } ?? "" : item.unit)
                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                }
                .foregroundStyle(isOn ? item.tint : .ink)
                GeometryReader { proxy in
                    Capsule().fill(Color.line)
                        .overlay(alignment: .leading) { item.tint.frame(width: proxy.size.width * record.share(item)) }
                        .clipShape(.capsule)
                }
                .frame(height: 3)
                .padding(.top, 6)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(EdgeInsets(top: 8, leading: 10, bottom: 11, trailing: 10))
            .background(isOn ? (item == .water ? Color.water.opacity(0.35) : Color.leaf.opacity(0.1)) : .clear, in: .rect(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
        .accessibilityValue(record.spoken(item))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private var detail: some View {
        switch measure {
        case .water: glasses
        case .vitamins: VStack(spacing: 0) { ForEach(record.doses, content: dose) }
        default:
            if record.entries.isEmpty {
                Text("Nenhuma refeição marcada").foregroundStyle(.muted).padding(.top, 12)
            } else {
                VStack(spacing: 0) { ForEach(record.entries, content: row) }
            }
        }
    }

    private func row(_ entry: DayRecord.Entry) -> some View {
        let amount = measure.amount(in: entry)
        return HStack(spacing: 14) {
            Plate(dish: entry.dish).frame(width: 44)
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.dish.name).font(.body.weight(.semibold))
                Text(entry.mealName).font(.footnote).foregroundStyle(.muted)
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(amount.map(measure.number) ?? "?").display(.body).monospacedDigit()
                if amount != nil {
                    Text(measure.unit).font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(.muted)
                }
            }
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(amount.map(measure.text) ?? "não se sabe")
        }
        .frame(minHeight: 54)
        .accessibilityElement(children: .combine)
    }

    /// Um copo a cada 250 ml da meta e, se a pessoa bebeu mais, os que passaram.
    private var glasses: some View {
        let count = Int((max(record.goal(.water) ?? 0, record.value(.water)) / 250).rounded(.up))
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 18) {
            ForEach(0..<count, id: \.self) { index in
                Glass(level: min(max(Double(record.waterMl) / 250 - Double(index), 0), 1)).frame(width: 32, height: 44)
            }
        }
        .padding(.top, 12)
    }

    private func dose(_ dose: DayRecord.Dose) -> some View {
        HStack(spacing: 14) {
            CheckMark(isOn: dose.isTaken)
            Text(dose.name)
                .fontWeight(dose.isTaken ? .semibold : .regular)
                .foregroundStyle(dose.isTaken ? .ink : .muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(dose.moment).font(.footnote).foregroundStyle(.muted)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(dose.name), \(dose.moment)")
        .accessibilityValue(dose.isTaken ? "Tomada" : "Não marcada")
    }
}

extension DayRecord {
    /// "Calorias: pelo menos 1.200 kcal de 1.810 kcal"
    fileprivate func spoken(_ measure: Measure) -> String {
        "\(isMinimum(measure) ? "pelo menos " : "")\(measure.text(value(measure)))" + (goal(measure).map { " de \(measure.text($0))" } ?? "")
    }
}
