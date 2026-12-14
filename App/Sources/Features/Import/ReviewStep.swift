import DietApplication
import DietDomain
import SwiftUI

/// Segunda etapa: conferir a dieta lida antes de usar.
struct ReviewStep: View {
    @Environment(PhotoLibrary.self) private var photos
    let diet: Diet
    let onUse: () -> Void
    let onBack: () -> Void

    var body: some View {
        ImportStep(title: "Confira e\ncomece.") {
            if !diet.dishes.isEmpty { dishes }
            VStack(spacing: 0) {
                ForEach(diet.plans) { plan in
                    PlanSummary(plan: plan, days: diet.days(of: plan.id))
                }
            }
            if !diet.daysWithoutPlan.isEmpty {
                Text("Sem cardápio: \(Format.days(diet.daysWithoutPlan)). Dá para escolher depois.")
                    .font(.subheadline.weight(.semibold))
            }
            HStack(spacing: 8) {
                fact(Format.liters(diet.plans.map(\.waterMl)), "de água por dia", background: .water)
                fact("\(diet.vitaminCount)", diet.vitaminCount == 1 ? "vitamina" : "vitaminas", background: .white)
            }
            Text("As calorias são estimativas. Confira a dieta com quem acompanha você.")
                .font(.footnote)
                .foregroundStyle(.muted)
        } actions: {
            Button("Usar esta dieta", action: onUse).buttonStyle(.pill(.filled))
            Button("Colar outra", action: onBack)
                .font(.callout.weight(.semibold))
                .buttonStyle(.pill(.plain, height: 44))
        }
    }

    private var dishes: some View {
        let all = diet.dishes
        // As fotos por link só baixam quando a dieta passa a ser usada.
        let pictured = all.filter { photos.image(of: $0) != nil || $0.imageURL != nil }
        return HStack(spacing: 14) {
            HStack(spacing: -18) {
                ForEach(Array((pictured.isEmpty ? all : pictured).prefix(3).enumerated()), id: \.offset) { _, dish in
                    Plate(dish: dish).frame(width: 74).overlay { Circle().stroke(Color.ground, lineWidth: 3) }
                }
            }
            Text("\(all.count.counted("prato", "pratos")), \(pictured.count)\u{00A0}com\u{00A0}foto")
                .font(.body.weight(.semibold))
        }
    }

    private func fact(_ value: String, _ label: String, background: Color) -> some View {
        VStack(alignment: .leading) {
            Text(value).display(.title2)
            Text(label).font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(background, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

private struct PlanSummary: View {
    let plan: DayPlan
    let days: [Weekday]

    var body: some View {
        // Um cardápio sem dia fixo é resumido pela segunda-feira.
        let sample = days.first ?? .monday
        HStack(spacing: 14) {
            Image(systemName: plan.symbol).font(.title3).foregroundStyle(.leaf).frame(width: 30)
            VStack(alignment: .leading) {
                Text(plan.name).display(.headline)
                Text(Format.days(days)).font(.subheadline).foregroundStyle(.muted)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing) {
                Text(plan.meals(on: sample).count.counted("refeição", "refeições"))
                Text("\(Format.number(plan.kcalGoal(on: sample))) kcal")
            }
            .font(.subheadline)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}
