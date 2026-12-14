import DietApplication
import DietDomain
import SwiftUI

/// Muda o cardápio de um dia só ou abre outro dia para corrigir.
struct DaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: CalendarDay
    let onPick: (CalendarDay) -> Void
    @State private var pending: PendingSwitch?

    private var isToday: Bool { day == model.today }
    private var plans: [DayPlan] { model.diary.diet(on: day)?.plans ?? [] }
    /// Com um cardápio só, já seguido, não há o que escolher.
    private var canSwitch: Bool { plans.count > 1 || model.diary.plan(on: day) == nil }

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 8) {
                if canSwitch {
                    Text(isToday ? "Como é seu dia hoje?" : "Como foi \(day.weekday.name.lowercased())?").display(.title2)
                    Text("Muda só \(isToday ? "hoje" : "este dia"). O que você já marcou continua.")
                        .foregroundStyle(.muted)
                        .padding(.bottom, 8)
                    ForEach(plans, content: choice)
                }
                Text(canSwitch ? "Corrigir outro dia" : "Qual dia você quer ver?")
                    .display(canSwitch ? .headline : .title2)
                    .padding(.top, canSwitch ? 14 : 0)
                RecentDays(selection: day) {
                    onPick($0)
                    dismiss()
                }
            }
            .confirmSwitch($pending, onConfirm: use)
        }
    }

    private func choice(_ plan: DayPlan) -> some View {
        let meals = plan.meals(on: day.weekday).count.counted("refeição", "refeições")
        return ChoiceRow(
            title: plan.name, detail: "\(meals), \(Format.liters(plan.waterMl)) de água",
            symbol: plan.symbol, isOn: model.diary.plan(on: day)?.id == plan.id, background: .ground
        ) {
            let lost = model.preview(on: day) { diary, _ in diary.usePlan(plan.id, onlyOn: day) }
            if lost.isEmpty { use(plan) } else { pending = PendingSwitch(plan: plan, lost: lost) }
        }
    }

    private func use(_ plan: DayPlan) {
        withAnimation(.spring(duration: 0.45)) {
            model.edit("trocou o cardápio do dia") { diary, _ in diary.usePlan(plan.id, onlyOn: day) }
        }
        dismiss()
    }
}
