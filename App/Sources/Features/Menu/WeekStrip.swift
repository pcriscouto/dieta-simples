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
            VStack(spacing: 3) {
                Text(day.weekday.shortName).font(.caption.weight(.semibold))
                Text("\(day.number)").display(.title3).foregroundStyle(isOn ? .white : day == model.today ? .leaf : .ink)
                Image(systemName: plan?.symbol ?? "minus").font(.callout).frame(height: 20)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            // Sete dias na largura da tela: a letra só cresce até onde cabe.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 80)
            .foregroundStyle(isOn ? .white : .ink)
            .background(isOn ? Color.leaf : .clear, in: .rect(cornerRadius: 22))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(day.weekday.name), \(plan?.name ?? "sem cardápio")")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
