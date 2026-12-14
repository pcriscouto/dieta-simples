import DietApplication
import DietDomain
import SwiftUI

/// Troca o cardápio de um dia só.
struct PlanSwitcher: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: CalendarDay
    @State private var pending: PendingSwitch?

    private var isToday: Bool { day == model.today }

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 8) {
                Text(isToday ? "Como é seu dia hoje?" : "Como foi \(day.weekday.name.lowercased())?").display(.title2)
                Text("Muda só \(isToday ? "hoje" : "este dia"). O que você já marcou continua.")
                    .foregroundStyle(.muted)
                    .padding(.bottom, 8)
                ForEach(model.diary.diet(on: day)?.plans ?? []) { plan in
                    let meals = plan.meals(on: day.weekday).count.counted("refeição", "refeições")
                    ChoiceRow(
                        title: plan.name, detail: "\(meals), \(Format.liters(plan.waterMl)) de água",
                        symbol: plan.symbol, isOn: model.diary.plan(on: day)?.id == plan.id, background: .ground
                    ) {
                        let lost = model.preview(on: day) { diary, _ in diary.usePlan(plan.id, onlyOn: day) }
                        if lost.isEmpty { use(plan) } else { pending = PendingSwitch(plan: plan, lost: lost) }
                    }
                }
            }
            .confirmSwitch($pending, onConfirm: use)
        }
    }

    private func use(_ plan: DayPlan) {
        withAnimation(.spring(duration: 0.45)) {
            model.edit("trocou o cardápio do dia") { diary, _ in diary.usePlan(plan.id, onlyOn: day) }
        }
        dismiss()
    }
}
