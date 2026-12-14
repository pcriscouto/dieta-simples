import DietApplication
import DietDomain
import SwiftUI

/// Os sete dias da semana, com o tipo de cada um.
struct WeekStrip: View {
    @Environment(AppModel.self) private var model
    let selection: Weekday
    let onPick: (Weekday) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(model.week, id: \.self, content: cell)
        }
    }

    private func cell(_ day: CalendarDay) -> some View {
        let isOn = day.weekday == selection
        let plan = model.diary.weeklyPlan(on: day.weekday, today: model.today)
        return Button { withAnimation(.snappy) { onPick(day.weekday) } } label: {
            VStack(spacing: 4) {
                Text(day.weekday.shortName).font(.caption.weight(.semibold))
                Text("\(day.number)").display(.title3)
                Image(systemName: plan?.symbol ?? "minus").font(.callout).frame(height: 20)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 88)
            .foregroundStyle(isOn ? .white : .ink)
            .background(isOn ? Color.leaf : .white, in: .rect(cornerRadius: 22))
            .overlay {
                if day == model.today { RoundedRectangle(cornerRadius: 22).strokeBorder(.leaf, lineWidth: 2) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(day.weekday.name), \(plan?.name ?? "sem cardápio")")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
