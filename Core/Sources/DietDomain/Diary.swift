import Foundation

/// A dieta e o registro de cada dia. Toda mudança de estado do app passa por aqui.
public struct Diary: Codable, Equatable, Sendable {
    public static let maxWaterMl = 10_000

    public private(set) var diet: Diet?
    /// `CalendarDay.key` → registro.
    public private(set) var logs: [String: DayLog] = [:]
    /// `nil` enquanto a pessoa não decidiu.
    public private(set) var wantsReminders: Bool?

    public init() {}

    // MARK: Consultas

    public func plan(on day: CalendarDay) -> DayPlan? {
        diet?.plan(logs[day.key]?.planID) ?? diet?.plan(diet?.week[day.weekday])
    }

    public func overview(of day: CalendarDay) -> DayOverview? {
        plan(on: day).map { DayOverview(plan: $0, weekday: day.weekday, log: logs[day.key] ?? DayLog()) }
    }

    public func waterMl(on day: CalendarDay) -> Int { logs[day.key]?.waterMl ?? 0 }

    public func isTaken(_ vitamin: DayOverview.VitaminEntry.ID, on day: CalendarDay) -> Bool {
        logs[day.key]?.taken.contains(vitamin) == true
    }

    // MARK: Um dia

    public mutating func addWater(_ ml: Int, on day: CalendarDay) {
        log(day) { $0.waterMl = min(max($0.waterMl + ml, 0), Self.maxWaterMl) }
    }

    public mutating func toggleMeal(_ entry: DayOverview.MealEntry, on day: CalendarDay) {
        log(day) { $0.eaten[entry.id] = entry.isEaten ? nil : .init(entry.option) }
    }

    public mutating func toggleVitamin(_ id: DayOverview.VitaminEntry.ID, on day: CalendarDay) {
        log(day) { $0.taken.formSymmetricDifference([id]) }
    }

    /// Marca o que ainda falta, sem desmarcar nada. Sem `meal`, só as vitaminas.
    public mutating func complete(meal: String?, vitamins: [String], on day: CalendarDay) {
        guard let overview = overview(of: day) else { return }
        if let entry = overview.meals.first(where: { $0.id == meal }), !entry.isEaten { toggleMeal(entry, on: day) }
        let known = Set(overview.vitamins.map(\.id)).intersection(vitamins)
        if !known.isEmpty { log(day) { $0.taken.formUnion(known) } }
    }

    /// Passa para a próxima opção, só neste dia.
    public mutating func swapOption(_ entry: DayOverview.MealEntry, on day: CalendarDay) {
        let next = (entry.optionIndex + 1) % entry.meal.options.count
        log(day) {
            $0.choices[entry.meal.id] = next
            if entry.isEaten { $0.eaten[entry.id] = .init(entry.meal.options[next]) }
        }
    }

    public mutating func usePlan(_ id: DayPlan.ID, onlyOn day: CalendarDay) {
        let isUsual = diet?.week[day.weekday] == id
        log(day) { $0.planID = isUsual ? nil : id }
    }

    // MARK: Toda semana

    /// Muda o cardápio de um dia da semana, para todas as semanas.
    public mutating func assignPlan(_ id: DayPlan.ID, to weekday: Weekday, today: CalendarDay) {
        diet?.week[weekday] = id
        if weekday == today.weekday { log(today) { $0.planID = nil } }
    }

    public mutating func prefer(option: Int, meal: Meal.ID, plan: DayPlan.ID, today: CalendarDay) {
        guard let p = diet?.plans.firstIndex(where: { $0.id == plan }),
            let m = diet?.plans[p].meals.firstIndex(where: { $0.id == meal })
        else { return }
        diet?.plans[p].meals[m].prefer(option)
        log(today) { $0.choices[meal] = nil }
    }

    /// Guarda uma refeição nova ou mudada, só neste cardápio. O que já foi comido não muda.
    public mutating func save(_ meal: Meal, in plan: DayPlan.ID, today: CalendarDay) {
        guard let index = diet?.plans.firstIndex(where: { $0.id == plan }) else { return }
        diet?.plans[index].save(meal)
        log(today) { $0.choices[meal.id] = nil }
    }

    /// As vitaminas da refeição continuam no cardápio.
    public mutating func remove(_ meal: Meal.ID, from plan: DayPlan.ID) {
        guard let index = diet?.plans.firstIndex(where: { $0.id == plan }) else { return }
        diet?.plans[index].meals.removeAll { $0.id == meal }
    }

    // MARK: Vitaminas

    /// Entra em todos os cardápios.
    public mutating func addVitamin(name: String, dose: String, with type: MealType) {
        let vitamin = Vitamin(
            id: "manual-\(UUID().uuidString)", name: name, dose: dose, moment: .meal(type), isManual: true)
        updatePlans { $0.vitamins.append(vitamin) }
    }

    /// Sai de todos os cardápios e horários. O que já foi tomado continua no registro.
    public mutating func removeVitamin(_ vitamin: Vitamin) {
        updatePlans { $0.vitamins.removeAll { $0.slug == vitamin.slug } }
    }

    // MARK: Lembretes

    public mutating func setReminders(_ isOn: Bool) { wantsReminders = isOn }

    // MARK: Dieta nova

    /// Troca a dieta. O histórico e as vitaminas adicionadas à mão continuam.
    public mutating func use(_ new: Diet, today: CalendarDay) {
        let manual = diet?.plans.first?.vitamins.filter(\.isManual) ?? []
        diet = new
        updatePlans { plan in
            let names = Set(plan.vitamins.map(\.slug))
            plan.vitamins += manual.filter { !names.contains($0.slug) }
        }
        // As escolhas do dia apontam para o cardápio antigo.
        log(today) {
            $0.planID = nil
            $0.choices = [:]
        }
    }

    // MARK: Apoio

    private mutating func log(_ day: CalendarDay, _ change: (inout DayLog) -> Void) {
        var log = logs[day.key] ?? DayLog()
        change(&log)
        logs[day.key] = log == DayLog() ? nil : log
    }

    private mutating func updatePlans(_ change: (inout DayPlan) -> Void) {
        guard var diet else { return }
        for index in diet.plans.indices { change(&diet.plans[index]) }
        self.diet = diet
    }
}
