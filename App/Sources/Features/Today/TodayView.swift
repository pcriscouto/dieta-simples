import DietApplication
import DietDomain
import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    /// Refeição aberta pelo toque; sem ela, a próxima do dia.
    @State private var opened: DayOverview.MealEntry.ID?
    @State private var isSwitching = false
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let day = model.todayOverview {
                    content(day)
                } else {
                    noPlan
                    water(goal: DayPlan.defaultWaterMl)
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .sheet(isPresented: $isSwitching) { PlanSwitcher() }
        .onChange(of: model.today) { opened = nil }
        .sensoryFeedback(.success, trigger: model.todayOverview?.eatenCount)
    }

    private var dateLabel: String { "\(model.today.weekday.name), \(model.today.number)" }

    @ViewBuilder private func content(_ day: DayOverview) -> some View {
        let focus = day.meals.first { $0.id == opened } ?? day.nextMeal
        TodayHeader(
            date: dateLabel, day: day, onSwitch: model.diet?.plans.count ?? 0 > 1 ? { isSwitching = true } : nil)
        DayDial(day: day, dish: focus?.option)
        if let focus {
            FocusedMeal(
                entry: focus,
                onToggle: {
                    model.toggle(focus)
                    opened = nil
                },
                onSwap: {
                    opened = focus.id
                    model.swapOption(of: focus)
                },
                onVitamin: model.toggle)
        } else {
            finished
        }
        water(goal: day.plan.waterMl)
        VStack(spacing: 0) {
            ForEach(day.others(than: focus?.id)) { entry in
                MealRow(
                    entry: entry,
                    onOpen: {
                        opened = entry.id
                        position.scrollTo(edge: .top)
                    },
                    onToggle: { model.toggle(entry) })
            }
        }
    }

    private func water(goal: Int) -> some View {
        WaterCard(amount: model.waterMl, goal: goal, onAdd: model.addWater)
    }

    private var finished: some View {
        VStack(spacing: 4) {
            Text("Dia completo").display(.title)
            if let tomorrow = model.tomorrowOverview, let first = tomorrow.meals.first {
                Text("Amanhã é \(tomorrow.plan.name.lowercasedFirst). Começa às \(Format.time(first.meal.minutes)).")
                    .foregroundStyle(.muted)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var noPlan: some View {
        VStack(spacing: 12) {
            Text(dateLabel).font(.subheadline).foregroundStyle(.muted)
            Text("Sem cardápio hoje").display(.title)
            Text("Escolha um para seguir só hoje.").foregroundStyle(.muted)
            Button("Escolher cardápio") { isSwitching = true }
                .font(.headline)
                .buttonStyle(.pill(.filled))
        }
        .padding(.vertical, 40)
    }
}

private struct TodayHeader: View {
    let date: String
    let day: DayOverview
    /// `nil` quando só há um cardápio.
    let onSwitch: (() -> Void)?

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                Text(date).font(.subheadline).foregroundStyle(.muted)
                Text("\(eaten) \(goal)")
                    .contentTransition(.numericText(value: Double(day.kcalEaten)))
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            if let onSwitch {
                Button(action: onSwitch) {
                    HStack(spacing: 6) {
                        Text(day.plan.name).lineLimit(1)
                        Image(systemName: "chevron.down").imageScale(.small)
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.pill(.white, height: 44, fullWidth: false))
                .accessibilityHint("Troca o cardápio só de hoje")
            }
        }
    }

    private var eaten: Text {
        Text(Format.number(day.kcalEaten)).font(.system(.title, design: .rounded, weight: .semibold))
    }
    private var goal: Text {
        Text("de \(Format.number(day.kcalGoal)) kcal").font(.subheadline.weight(.medium)).foregroundStyle(.muted)
    }
}
