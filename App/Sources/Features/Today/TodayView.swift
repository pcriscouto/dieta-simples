import DietApplication
import DietDomain
import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    /// Dia aberto para corrigir; sem ele, hoje.
    @State private var picked: CalendarDay?
    /// Refeição aberta pelo toque; sem ela, a da vez.
    @State private var opened: DayOverview.MealEntry.ID?
    @State private var isSwitching = false
    /// Refeição em que se comeu outra coisa.
    @State private var replacing: DayOverview.MealEntry?
    @State private var unmarking: Unmark?
    @State private var position = ScrollPosition(edge: .top)
    /// Altura visível. O prato acompanha, para os botões dele e a água caberem sem rolar.
    @State private var height = 720.0

    var body: some View {
        let state = model.todayState(on: picked, opened: opened)
        let day = state.day
        ScrollView {
            VStack(spacing: 12) {
                RecentDays(selection: day) {
                    picked = $0 == model.today ? nil : $0
                    opened = nil
                }
                if let overview = state.overview {
                    content(state, overview)
                } else {
                    noPlan(isToday: state.isToday)
                    water(state)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
        }
        .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .confirmUnmark($unmarking)
        .sheet(isPresented: $isSwitching) { PlanSwitcher(day: day) }
        .sheet(item: $replacing) { entry in
            OtherMealView(entry: entry) { dish in
                withAnimation(.spring(duration: 0.45)) { edit("comeu outra coisa") { $0.eat(dish, insteadOf: entry, on: day) } }
                opened = nil
            }
        }
        .onChange(of: model.today) { (picked, opened, replacing) = (nil, nil, nil) }
        // Só ao marcar: trocar de dia também muda a conta, mas não é uma conquista.
        .sensoryFeedback(trigger: Mark(day: day, count: state.overview?.eatenCount ?? 0)) { old, new in
            old.day == new.day && new.count > old.count ? .success : nil
        }
    }

    private struct Mark: Equatable {
        let day: CalendarDay
        let count: Int
    }

    @ViewBuilder private func content(_ state: TodayState, _ overview: DayOverview) -> some View {
        let day = state.day
        TodayHeader(title: state.title, day: overview, onSwitch: state.canSwitch ? { isSwitching = true } : nil)
        DayDial(day: overview, dish: state.focus?.dish, size: min(max(height * 0.31, 180), 280))
        if let focus = state.focus {
            FocusedMeal(
                entry: focus,
                onToggle: {
                    toggle(focus, on: day)
                    if !focus.isEaten { opened = nil }
                },
                onSwap: {
                    opened = focus.id
                    edit("trocou o prato") { $0.swapOption(focus, on: day) }
                },
                onOther: { replacing = focus },
                onSkip: {
                    edit("pulou") { $0.skipMeal(focus.id, on: day) }
                    opened = nil
                },
                onVitamin: { toggle($0, on: day) })
        } else if let ending = state.ending {
            finished(state, ending, pending: overview.pendingVitamins)
        }
        water(state)
        if state.wantsReminders == nil { RemindersCard() }
        VStack(spacing: 0) {
            ForEach(state.others) { entry in
                MealRow(
                    entry: entry,
                    onOpen: {
                        opened = entry.id
                        position.scrollTo(edge: .top)
                    },
                    onToggle: { toggle(entry, on: day) })
            }
        }
        if state.wantsReminders != nil { RemindersCard() }
    }

    private func edit(_ action: String, _ body: (inout Diary) -> Void) { model.edit(action) { diary, _ in body(&diary) } }

    private func toggle(_ vitamin: DayOverview.VitaminEntry, on day: CalendarDay) {
        let change = { edit("vitamina") { $0.toggleVitamin(vitamin, on: day) } }
        if vitamin.isTaken { unmarking = Unmark(name: vitamin.vitamin.name, action: change) } else { change() }
    }

    private func toggle(_ meal: DayOverview.MealEntry, on day: CalendarDay) {
        let change = { edit("refeição") { $0.toggleMeal(meal, on: day) } }
        if meal.isEaten { unmarking = Unmark(name: meal.meal.name, action: change) } else { change() }
    }

    private func water(_ state: TodayState) -> some View {
        WaterCard(amount: state.waterMl, goal: state.waterGoalMl) { ml in edit("água") { $0.addWater(ml, on: state.day) } }
    }

    private func finished(
        _ state: TodayState, _ ending: TodayState.Ending, pending: [DayOverview.VitaminEntry]
    ) -> some View {
        VStack(spacing: 4) {
            Text(ending.title).display(.title)
            if let message = ending.message { Text(message).foregroundStyle(.muted) }
            if !pending.isEmpty {
                VitaminChips(entries: pending, repeated: state.repeatedDoses) { toggle($0, on: state.day) }.padding(.top, 8)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func noPlan(isToday: Bool) -> some View {
        VStack(spacing: 12) {
            Text(isToday ? "Sem cardápio hoje" : "Sem cardápio neste dia").display(.title)
            Text("Escolha um para seguir só \(isToday ? "hoje" : "nele").").foregroundStyle(.muted)
            Button("Escolher cardápio") { isSwitching = true }
                .font(.headline)
                .buttonStyle(.pill(.filled))
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 40)
    }
}

private struct TodayHeader: View {
    let title: String
    let day: DayOverview
    /// `nil` quando só há um cardápio.
    let onSwitch: (() -> Void)?

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.subheadline).foregroundStyle(.muted)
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
                .accessibilityHint("Troca o cardápio só deste dia")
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
