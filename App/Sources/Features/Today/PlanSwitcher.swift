import DietApplication
import DietDomain
import SwiftUI

/// "Como é seu dia hoje?"
struct PlanSwitcher: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 8) {
                Text("Como é seu dia hoje?").display(.title2)
                Text("Muda só hoje. O que você já marcou continua.")
                    .foregroundStyle(.muted)
                    .padding(.bottom, 8)
                ForEach(model.diet?.plans ?? []) { plan in
                    let meals = plan.meals(on: model.today.weekday).count
                    ChoiceRow(
                        title: plan.name, detail: "\(meals) refeições, \(Format.liters(plan.waterMl)) de água",
                        symbol: plan.symbol, isOn: model.todayOverview?.plan.id == plan.id, background: .ground
                    ) {
                        withAnimation(.spring(duration: 0.45)) { model.usePlanToday(plan) }
                        dismiss()
                    }
                }
            }
        }
    }
}
