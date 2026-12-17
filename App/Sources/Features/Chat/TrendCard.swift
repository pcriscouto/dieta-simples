import DietDomain
import SwiftUI

/// Uma medida ao longo dos dias. Cada coluna clara vai até a meta do dia, e a cheia, até onde ele chegou.
struct TrendCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Do mais antigo ao mais novo.
    let records: [DayRecord]
    let today: CalendarDay
    @State var measure: Measure
    /// O dia tocado. Sem ele, o número é a média.
    @State private var picked: CalendarDay?
    @State private var isFilled = false

    private let height = 120.0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            chart
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
        .onAppear { isFilled = true }
        .sensoryFeedback(.selection, trigger: picked)
        .sensoryFeedback(.selection, trigger: measure)
    }

    // MARK: O número

    private var header: some View {
        let record = records.first { $0.day == picked }
        // Hoje ainda não acabou: só entra na média se for o único dia.
        let past = records.filter { $0.day != today }
        let pastMean = measure.average(past)
        let average = pastMean ?? measure.average(records)
        let value = record.map { $0.value(measure) } ?? average
        let hasData = record.map { !$0.isEmpty } ?? (average != nil)
        let minimum = record?.isMinimum(measure) ?? records.contains { ($0.day != today || pastMean == nil) && $0.isMinimum(measure) }
        // A meta muda com o cardápio: ao lado da média, vai a média delas.
        let goals = records.compactMap { $0.goal(measure) }
        let usual = goals.isEmpty ? nil : goals.reduce(0, +) / Double(goals.count)
        let goal = record.map { $0.goal(measure) } ?? usual.map { measure == .calories ? ($0 / 10).rounded() * 10 : $0 }
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Menu {
                    Picker("Medida", selection: $measure.animation(.snappy)) {
                        ForEach(Measure.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(measure.name).font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(measure.tint)
                    .frame(minHeight: 32)
                    .contentShape(.rect)
                }
                .accessibilityLabel("Medida: \(measure.name)")
                Spacer(minLength: 8)
                if let goal { Text("meta \(measure.text(goal))").font(.footnote).foregroundStyle(.muted) }
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if hasData, let value {
                    Text(measure.number(value) + (minimum ? "+" : ""))
                        .display(.largeTitle).contentTransition(.numericText(value: value))
                    Text([measure.unit, caption(record)].filter { !$0.isEmpty }.joined(separator: record == nil ? " " : ", ")).font(.subheadline).foregroundStyle(.muted)
                } else {
                    Text(record == nil ? "Sem marcas no período" : "Sem marca").display(.headline)
                    if record != nil { Text(caption(record)).font(.subheadline).foregroundStyle(.muted) }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityElement(children: .combine)
        }
    }

    private func caption(_ record: DayRecord?) -> String {
        guard let record else { return "por dia, em média" }
        return record.day == today ? "hoje" : "\(record.day.weekday.name.lowercased()) \(record.day.number)"
    }

    // MARK: As colunas

    private var chart: some View {
        // A maior meta ou o maior dia, o que for mais alto, encosta no topo.
        let top = max(records.map { max($0.value(measure), $0.goal(measure) ?? 0) }.max() ?? 0, 1)
        let isWeek = records.count <= 10
        return HStack(alignment: .bottom, spacing: isWeek ? 8 : 2) {
            ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                let isOn = picked == nil || picked == record.day
                Button { withAnimation(.snappy(duration: 0.25)) { picked = picked == record.day ? nil : record.day } } label: {
                    VStack(spacing: 6) {
                        ZStack(alignment: .bottom) {
                            shape.fill(Color.soft).frame(height: height * (record.goal(measure) ?? 0) / top)
                            shape.fill(measure.tint.opacity(isOn ? 1 : 0.35))
                                .frame(height: isFilled ? height * record.value(measure) / top : 0)
                                .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.12).delay(Double(index) * 0.4 / Double(records.count)), value: isFilled)
                        }
                        .frame(maxWidth: isWeek ? 26 : .infinity)
                        .frame(height: height, alignment: .bottom)
                        if isWeek {
                            Text(record.day.weekday.shortName)
                                .font(.footnote.weight(record.day == picked ? .bold : .regular))
                                .foregroundStyle(record.day == picked ? Color.ink : .muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(record.day.weekday.name), dia \(record.day.number)")
                .accessibilityValue(record.isEmpty ? "sem marca" : record.spoken(measure))
                .accessibilityAddTraits(record.day == picked ? .isSelected : [])
            }
        }
        // Num mês, só as pontas têm lugar para o nome.
        .safeAreaInset(edge: .bottom, spacing: 6) {
            if !isWeek, let first = records.first?.day, let last = records.last?.day {
                HStack {
                    Text("\(first.number)/\(first.month)")
                    Spacer()
                    Text(last == today ? "hoje" : "\(last.number)/\(last.month)")
                }
                .font(.footnote).foregroundStyle(.muted).accessibilityHidden(true)
            }
        }
    }

    private var shape: some Shape { UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 5) }
}
