import DietApplication
import DietDomain
import SwiftUI

/// Troca o cardápio de um dia só. Cada um mostra os pratos que o dia teria.
struct DaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: CalendarDay
    @State private var pending: PendingSwitch?

    private var isToday: Bool { day == model.today }

    var body: some View {
        let diet = model.diary.diet(on: day)
        FittedSheet(background: .ground) {
            VStack(alignment: .leading, spacing: 8) {
                Text(isToday ? "Como é seu dia hoje?" : "Como foi \(day.weekday.name.lowercased())?")
                    .display(.title2)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.leading, 4)
                    .padding(.bottom, 8)
                ForEach(diet?.plans ?? []) { plan in
                    PlanCard(
                        plan: plan, weekday: day.weekday, isUsual: diet?.week[day.weekday] == plan.id,
                        isOn: model.diary.plan(on: day)?.id == plan.id
                    ) { choose(plan) }
                }
            }
            .confirmSwitch($pending, onConfirm: use)
        }
    }

    private func choose(_ plan: DayPlan) {
        let lost = model.preview(on: day) { diary, _ in diary.usePlan(plan.id, onlyOn: day) }
        if lost.isEmpty { use(plan) } else { pending = PendingSwitch(plan: plan, lost: lost) }
    }

    private func use(_ plan: DayPlan) {
        withAnimation(.spring(duration: 0.45)) {
            model.edit("trocou o cardápio do dia") { diary, _ in diary.usePlan(plan.id, onlyOn: day) }
        }
        dismiss()
    }
}

private struct PlanCard: View {
    let plan: DayPlan
    let weekday: Weekday
    /// O deste dia da semana, quando nada é trocado.
    let isUsual: Bool
    let isOn: Bool
    let pick: () -> Void

    private var usual: String { [.saturday, .sunday].contains(weekday) ? "todo \(weekday.name.lowercased())" : "toda \(weekday.name.lowercased())" }

    var body: some View {
        let meals = plan.meals(on: weekday)
        let kcal = "\(Format.number(plan.kcalGoal(on: weekday))) kcal"
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: plan.symbol).font(.title3.weight(.medium)).foregroundStyle(.leaf).frame(width: 28)
                    Text(plan.name).display(.headline)
                    if isUsual { Text(usual).font(.footnote).foregroundStyle(.muted) }
                    Spacer(minLength: 0)
                    CheckMark(isOn: isOn)
                }
                HStack(spacing: 6) {
                    // Muitos pratos encolhem juntos, em vez de empurrar as calorias.
                    ForEach(meals) { meal in
                        Plate(dish: meal.options[meal.preferredIndex], symbol: meal.symbol).frame(maxWidth: 42)
                    }
                    Spacer(minLength: 8)
                    Text(kcal).font(.subheadline).foregroundStyle(.muted).fixedSize()
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(EdgeInsets(top: 12, leading: 16, bottom: 16, trailing: 16))
            .background(Color.card, in: .rect(cornerRadius: 26))
            .overlay { if isOn { RoundedRectangle(cornerRadius: 26).strokeBorder(Color.leaf, lineWidth: 2.5) } }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(plan.name)\(isUsual ? ", \(usual)" : ""), \(kcal)")
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}
