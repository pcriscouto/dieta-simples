import DietApplication
import DietDomain
import SwiftUI

/// Troca o cardápio de um dia só.
struct PlanSwitcher: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: CalendarDay

    private var isToday: Bool { day == model.today }

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 8) {
                Text(isToday ? "Como é seu dia hoje?" : "Como foi \(day.weekday.name.lowercased())?").display(.title2)
                Text("Muda só \(isToday ? "hoje" : "este dia"). O que você já marcou continua.")
                    .foregroundStyle(.muted)
                    .padding(.bottom, 8)
                ForEach(model.diet?.plans ?? []) { plan in
                    let meals = plan.meals(on: day.weekday).count
                    ChoiceRow(
                        title: plan.name, detail: "\(meals) refeições, \(Format.liters(plan.waterMl)) de água",
                        symbol: plan.symbol, isOn: model.diary.plan(on: day)?.id == plan.id, background: .ground
                    ) {
                        withAnimation(.spring(duration: 0.45)) { model.usePlan(plan, onlyOn: day) }
                        dismiss()
                    }
                }
            }
        }
    }
}
