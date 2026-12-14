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
    @State private var position = ScrollPosition(edge: .top)
    /// Altura visível. O prato acompanha, para os botões dele e a água caberem sem rolar.
    @State private var height = 720.0

    private var day: CalendarDay { picked ?? model.today }

    var body: some View {
        let overview = model.diary.overview(of: day)
        ScrollView {
            VStack(spacing: 12) {
                RecentDays(selection: day) {
                    picked = $0 == model.today ? nil : $0
                    opened = nil
                }
                if let overview {
                    content(overview)
                } else {
                    noPlan
                    water(goal: DayPlan.defaultWaterMl)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
        }
        .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .sheet(isPresented: $isSwitching) { PlanSwitcher(day: day) }
        .onChange(of: model.today) { (picked, opened) = (nil, nil) }
        // Só ao marcar: trocar de dia também muda a conta, mas não é uma conquista.
        .sensoryFeedback(trigger: Mark(day: day, count: overview?.eatenCount ?? 0)) { old, new in
            old.day == new.day && new.count > old.count ? .success : nil
        }
    }

    private struct Mark: Equatable {
        let day: CalendarDay
        let count: Int
    }

    @ViewBuilder private func content(_ overview: DayOverview) -> some View {
        let focus = overview.meals.first { $0.id == opened } ?? model.nextMeal(on: day)
        TodayHeader(
            title: "\(day.weekday.name), \(day.number)", day: overview,
            onSwitch: model.diet?.plans.count ?? 0 > 1 ? { isSwitching = true } : nil)
        DayDial(day: overview, dish: focus?.option, size: min(max(height * 0.31, 180), 280))
        if let focus {
            FocusedMeal(
                entry: focus,
                onToggle: {
                    model.toggle(focus, on: day)
                    opened = nil
                },
                onSwap: {
                    opened = focus.id
                    model.swapOption(of: focus, on: day)
                },
                onVitamin: { model.toggle($0, on: day) })
        } else {
            finished(overview)
        }
        water(goal: overview.plan.waterMl)
        if model.diary.wantsReminders == nil { RemindersCard() }
        VStack(spacing: 0) {
            ForEach(overview.others(than: focus?.id)) { entry in
                MealRow(
                    entry: entry,
                    onOpen: {
                        opened = entry.id
                        position.scrollTo(edge: .top)
                    },
                    onToggle: { model.toggle(entry, on: day) })
            }
        }
        if model.diary.wantsReminders != nil { RemindersCard() }
    }

    private func water(goal: Int) -> some View {
        WaterCard(amount: model.diary.waterMl(on: day), goal: goal) { model.addWater($0, on: day) }
    }

    @ViewBuilder private func finished(_ overview: DayOverview) -> some View {
        VStack(spacing: 4) {
            Text(overview.isComplete ? "Dia completo" : "Falta pouco").display(.title)
            if !overview.isComplete {
                Text(missing(in: overview)).foregroundStyle(.muted)
                VitaminChips(entries: overview.pendingVitamins, repeated: repeated(in: overview)) { model.toggle($0, on: day) }.padding(.top, 8)
            } else if day == model.today, let tomorrow = model.tomorrowOverview, let first = tomorrow.meals.first {
                Text("Amanhã é \(tomorrow.plan.name.lowercasedFirst). Começa às \(Format.time(first.meal.minutes)).")
                    .foregroundStyle(.muted)
            }
        }
        .multilineTextAlignment(.center)
    }

    /// As que são tomadas mais de uma vez no dia precisam dizer de qual refeição são.
    private func repeated(in overview: DayOverview) -> [String: String] {
        let doses = Dictionary(grouping: overview.vitamins, by: \.vitamin.slug).filter { $1.count > 1 }
        return Dictionary(
            uniqueKeysWithValues: doses.values.joined().map { dose in
                let meal = overview.meals.first { $0.vitamins.contains(dose) }?.meal.name.lowercasedFirst
                return (dose.id, meal ?? Format.time(dose.minutes))
            })
    }

    /// "Para fechar o dia: 2 vitaminas e 1 L de água."
    private func missing(in overview: DayOverview) -> String {
        let vitamins = overview.pendingVitamins.count
        var parts: [String] = []
        if vitamins > 0 { parts.append(vitamins == 1 ? "1 vitamina" : "\(vitamins) vitaminas") }
        if overview.missingWaterMl > 0 { parts.append("\(Format.liters(overview.missingWaterMl)) de água") }
        return "Para fechar o dia: \(parts.joinedInPortuguese)."
    }

    private var noPlan: some View {
        VStack(spacing: 12) {
            Text(day == model.today ? "Sem cardápio hoje" : "Sem cardápio neste dia").display(.title)
            Text("Escolha um para seguir só \(day == model.today ? "hoje" : "nele").").foregroundStyle(.muted)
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
