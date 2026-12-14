import Foundation

/// A dieta e o registro de cada dia. Toda mudança de estado do app passa por aqui.
public struct Diary: Codable, Equatable, Sendable {
    public static let maxWaterMl = 10_000

    public private(set) var diet: Diet?
    /// A dieta que a última importação substituiu, para dar para voltar.
    public private(set) var previousDiet: Diet?
    /// `CalendarDay.key` → o cardápio que valia naquele dia. Só os dias passados que o app mostra, e só depois de a
    /// dieta mudar.
    private var past: [String: DayPlan]?
    /// `CalendarDay.key` → registro.
    public private(set) var logs: [String: DayLog] = [:]
    /// `nil` enquanto a pessoa não decidiu.
    public private(set) var wantsReminders: Bool?

    public init() {}

    // MARK: Consultas

    public func plan(on day: CalendarDay) -> DayPlan? {
        past?[day.key] ?? diet?.plan(logs[day.key]?.planID) ?? diet?.plan(diet?.week[day.weekday])
    }

    /// O cardápio de um dia da semana daqui para a frente. Hoje conta a troca feita só para hoje.
    public func weeklyPlan(on weekday: Weekday, today: CalendarDay) -> DayPlan? {
        weekday == today.weekday ? plan(on: today) : diet?.plan(diet?.week[weekday])
    }

    public func overview(of day: CalendarDay) -> DayOverview? {
        plan(on: day).map { DayOverview(plan: $0, weekday: day.weekday, log: logs[day.key] ?? DayLog()) }
    }

    public func waterMl(on day: CalendarDay) -> Int { logs[day.key]?.waterMl ?? 0 }

    /// Se esta dose foi tomada em outro dia, que pode ter outro cardápio: vale a do horário mais próximo.
    public func isTaken(_ dose: DayOverview.VitaminEntry, on day: CalendarDay) -> Bool {
        guard logs[day.key]?.taken.isEmpty == false, let overview = overview(of: day) else { return false }
        let distance = { (other: DayOverview.VitaminEntry) in abs(other.minutes - dose.minutes) }
        let same = overview.vitamins.filter { $0.vitamin.slug == dose.vitamin.slug && distance($0) <= DayOverview.doseWindow }
        return same.min { distance($0) < distance($1) }?.isTaken == true
    }

    /// O que está marcado no dia e deixaria de aparecer com esta mudança: "Almoço", "Creatina (café da manhã)".
    public func marksLost(on day: CalendarDay, by change: (inout Diary) -> Void) -> [String] {
        var changed = self
        change(&changed)
        let kept = changed.overview(of: day)?.marks ?? [:]
        return (overview(of: day)?.marks ?? [:]).filter { kept[$0.key] == nil }.values.sorted()
    }

    /// O que já foi comido fora da dieta, do mais recente ao mais antigo, sem repetir.
    public func otherDishes(limit: Int = 6) -> [MealOption] {
        var seen = Set<String>()
        let all = logs.sorted { $0.key > $1.key }
            .flatMap { $0.value.eaten.sorted { $0.key < $1.key }.compactMap(\.value.other) }
            .filter { seen.insert($0.slug).inserted }
        return Array(all.prefix(limit))
    }

    // MARK: Um dia

    public mutating func addWater(_ ml: Int, on day: CalendarDay) {
        log(day) { $0.waterMl = min(max($0.waterMl + ml, 0), Self.maxWaterMl) }
    }

    /// Marca como comida ou, se ela já foi comida ou pulada, volta a deixar em aberto.
    public mutating func toggleMeal(_ entry: DayOverview.MealEntry, on day: CalendarDay) {
        record(entry.isSettled ? nil : .init(entry.option), for: entry, on: day)
    }

    /// Registra outra coisa no lugar do prato da dieta, que continua igual nos outros dias.
    public mutating func eat(_ other: MealOption, insteadOf entry: DayOverview.MealEntry, on day: CalendarDay) {
        record(.init(other, insteadOfPlanned: true), for: entry, on: day)
    }

    /// As vitaminas da refeição continuam pendentes.
    public mutating func skipMeal(_ id: DayOverview.MealEntry.ID, on day: CalendarDay) {
        guard let entry = overview(of: day)?.meals.first(where: { $0.id == id }) else { return }
        log(day) {
            $0.eaten[entry.recordID] = nil
            $0.skipped.insert(entry.recordID)
            $0.plannedMinutes[entry.recordID] = entry.meal.minutes
        }
    }

    private mutating func record(_ eaten: DayLog.Eaten?, for entry: DayOverview.MealEntry, on day: CalendarDay) {
        log(day) {
            $0.eaten[entry.recordID] = eaten
            $0.skipped.remove(entry.recordID)
            $0.plannedMinutes[entry.recordID] = eaten == nil ? nil : entry.meal.minutes
        }
    }

    public mutating func toggleVitamin(_ entry: DayOverview.VitaminEntry, on day: CalendarDay) {
        setTaken(!entry.isTaken, [entry], on: day)
    }

    private mutating func setTaken(_ isTaken: Bool, _ entries: [DayOverview.VitaminEntry], on day: CalendarDay) {
        log(day) {
            for entry in entries {
                if isTaken { $0.taken.insert(entry.recordID) } else { $0.taken.remove(entry.recordID) }
                $0.plannedMinutes[entry.recordID] = isTaken ? entry.minutes : nil
            }
        }
    }

    /// Marca o que ainda falta, sem desmarcar nada. Sem `meal`, só as vitaminas.
    public mutating func complete(meal: String?, vitamins: [String], on day: CalendarDay) {
        guard let overview = overview(of: day) else { return }
        if let entry = overview.meals.first(where: { $0.id == meal }), !entry.isEaten {
            record(.init(entry.option), for: entry, on: day)
        }
        setTaken(true, overview.vitamins.filter { !$0.isTaken && vitamins.contains($0.id) }, on: day)
    }

    /// Passa para a próxima opção, só neste dia.
    public mutating func swapOption(_ entry: DayOverview.MealEntry, on day: CalendarDay) {
        let next = (entry.optionIndex + 1) % entry.meal.options.count
        log(day) {
            $0.choices[entry.meal.id] = next
            if entry.isEaten { $0.eaten[entry.recordID] = .init(entry.meal.options[next]) }
        }
    }

    public mutating func usePlan(_ id: DayPlan.ID, onlyOn day: CalendarDay) {
        let isUsual = diet?.week[day.weekday] == id
        log(day) { $0.planID = isUsual ? nil : id }
        if past?[day.key] != nil { past?[day.key] = diet?.plan(id) }
    }

    // MARK: Toda semana

    /// Fixa os dias passados como estão. Chame antes de mudar a dieta: a mudança vale só de hoje em diante.
    ///
    /// - Parameter days: os dias passados que o app ainda mostra; os mais antigos são esquecidos.
    public mutating func keepPast(_ days: [CalendarDay]) {
        past = days.reduce(into: [:]) { $0[$1.key] = plan(on: $1) }
    }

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
        let manual = diet?.manualVitamins ?? []
        if diet != new { previousDiet = diet }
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
