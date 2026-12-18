import DietApplication
import DietDomain
import SwiftUI

/// A semana em barras: quanto de cada dia já foi, perto da meta ou não. O toque mostra o cardápio daquele dia.
struct WeekStrip: View {
    @Environment(AppModel.self) private var model
    let selection: Weekday
    let onPick: (Weekday) -> Void

    var body: some View {
        let records = Dictionary(uniqueKeysWithValues: model.week.filter { $0.key <= model.today.key }.map { ($0, model.diary.record(of: $0)) })
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(model.week, id: \.self) { cell($0, records[$0]) }
            }
            if let summary = summary(records) {
                Text(summary).font(.subheadline).foregroundStyle(.muted).padding(.leading, 4)
            }
        }
    }

    private func cell(_ day: CalendarDay, _ record: DayRecord?) -> some View {
        let isOn = day.weekday == selection
        let plan = model.diary.weeklyPlan(on: day.weekday, today: model.today)
        let share = record?.share(.calories) ?? 0
        let isToday = day == model.today
        return Button { withAnimation(.snappy) { onPick(day.weekday) } } label: {
            VStack(spacing: 8) {
                GeometryReader { proxy in
                    ZStack(alignment: .bottom) {
                        Capsule().fill(Color.soft)
                        Capsule()
                            .fill(color(share, isToday: isToday))
                            .frame(height: share > 0 ? max(proxy.size.height * share, 10) : 0)
                    }
                    .frame(width: 12)
                    .frame(maxWidth: .infinity)
                }
                .frame(height: 52)
                Text(String(day.weekday.shortName.prefix(1)))
                    .font(.subheadline.weight(isToday ? .bold : .semibold))
                    .foregroundStyle(isToday ? .leaf : .ink)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(isOn ? Color.white : .white.opacity(0.45), in: .rect(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(isOn ? Color.leaf : .clear, lineWidth: 2) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(day.weekday.name), \(plan?.name ?? "sem cardápio")")
        .accessibilityValue(record.map { "\(Int((($0.share(.calories)) * 100).rounded()))% da meta" } ?? "")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Verde perto da meta; amarelo quando ficou longe dela. Hoje ainda está acontecendo.
    private func color(_ share: Double, isToday: Bool) -> Color {
        isToday || share >= 0.85 ? .leaf : .saffron
    }

    private func summary(_ records: [CalendarDay: DayRecord]) -> String? {
        let past = records.filter { $0.key != model.today && $0.value.value(.calories) > 0 }
        guard !past.isEmpty else { return nil }
        let near = past.values.filter { $0.share(.calories) >= 0.85 }.count
        return "\(near) de \(past.count.counted("dia", "dias")) perto da meta"
    }
}
