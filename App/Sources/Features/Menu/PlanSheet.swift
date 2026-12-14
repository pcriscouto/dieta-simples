import DietApplication
import DietDomain
import SwiftUI

/// O cardápio de um dia da semana, toda semana.
struct PlanSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let weekday: Weekday
    @State private var pending: PendingSwitch?

    var body: some View {
        let selected = model.diary.weeklyPlan(on: weekday, today: model.today)
        FittedSheet {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(weekday.name) é dia de").display(.title2).accessibilityAddTraits(.isHeader)
                Text("Vale para toda semana.").foregroundStyle(.muted).padding(.bottom, 8)
                ForEach(model.diet?.plans ?? []) { plan in
                    let meals = plan.meals(on: weekday).count.counted("refeição", "refeições")
                    ChoiceRow(
                        title: plan.name, detail: "\(meals), \(Format.liters(plan.waterMl)) de água",
                        symbol: plan.symbol, isOn: plan.id == selected?.id, background: .ground
                    ) { pick(plan) }
                }
            }
            .confirmSwitch($pending, onConfirm: assign)
        }
    }

    private func pick(_ plan: DayPlan) {
        let lost = model.preview { $0.assignPlan(plan.id, to: weekday, today: $1) }
        if lost.isEmpty { assign(plan) } else { pending = PendingSwitch(plan: plan, lost: lost) }
    }

    private func assign(_ plan: DayPlan) {
        withAnimation(.snappy) { model.edit("mudou a semana") { $0.assignPlan(plan.id, to: weekday, today: $1) } }
        dismiss()
    }
}
