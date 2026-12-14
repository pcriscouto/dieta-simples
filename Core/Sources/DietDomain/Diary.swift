import Foundation

/// A dieta e o registro de cada dia. Toda mudança de estado do app passa por aqui.
public struct Diary: Codable, Equatable, Sendable {
    public static let maxWaterMl = 10_000

    /// Da mais antiga à atual, no máximo uma por dia. Um dia passado é lido com a dieta que valia nele.
    private var versions: [DietVersion] = []
    /// A dieta que a última importação substituiu, para dar para voltar.
    public private(set) var previousDiet: Diet?
    /// `CalendarDay.key` → registro.
    public private(set) var logs: [String: DayLog] = [:]
    /// `nil` enquanto a pessoa não decidiu.
    public private(set) var wantsReminders: Bool?
    /// `nil` nos arquivos de antes dos ajustes, e enquanto nada foi mudado.
    private var reminderChoices: ReminderSettings?

    public init() {}

    /// Um diário que já existia, convertido de outro formato.
    public init(versions: [DietVersion], previousDiet: Diet?, logs: [String: DayLog], wantsReminders: Bool?) {
        self.versions = versions
        self.previousDiet = previousDiet
        self.logs = logs
        self.wantsReminders = wantsReminders
    }

    // MARK: Consultas

    /// A dieta de agora em diante.
    public var diet: Diet? { versions.last?.diet }

    /// A dieta que valia no dia.
    public func diet(on day: CalendarDay) -> Diet? { versions.last { $0.since <= day.key }?.diet }

    public func plan(on day: CalendarDay) -> DayPlan? {
        let diet = diet(on: day)
        return diet?.plan(logs[day.key]?.planID) ?? diet?.plan(diet?.week[day.weekday])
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
        guard logs[day.key]?.doses.isEmpty == false, let overview = overview(of: day) else { return false }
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
            .flatMap { $0.value.meals.sorted { $0.planned.slot.text < $1.planned.slot.text }.compactMap(\.eaten).filter(\.isOther).map(\.dish) }
            .filter { seen.insert($0.slug).inserted }
        return Array(all.prefix(limit))
    }

    // MARK: Um dia

    public mutating func addWater(_ ml: Int, on day: CalendarDay) {
        log(day) { $0.waterMl = min(max($0.waterMl + ml, 0), Self.maxWaterMl) }
    }

    /// Marca como comida ou, se ela já foi comida ou pulada, volta a deixar em aberto.
    public mutating func toggleMeal(_ entry: DayOverview.MealEntry, on day: CalendarDay) {
        if entry.isSettled { log(day) { $0.unmark(entry.planned) } } else { record(.init(entry.option), for: entry, on: day) }
    }

    /// Registra outra coisa no lugar do prato da dieta, que continua igual nos outros dias.
    public mutating func eat(_ other: MealOption, insteadOf entry: DayOverview.MealEntry, on day: CalendarDay) {
        record(.init(other, isOther: true), for: entry, on: day)
    }

    /// As vitaminas da refeição continuam pendentes.
    public mutating func skipMeal(_ id: DayOverview.MealEntry.ID, on day: CalendarDay) {
        guard let entry = overview(of: day)?.meals.first(where: { $0.id == id }) else { return }
        record(nil, for: entry, on: day)
    }

    /// - Parameter eaten: `nil` quando foi pulada.
    private mutating func record(_ eaten: DayLog.Eaten?, for entry: DayOverview.MealEntry, on day: CalendarDay) {
        let planned = Planned(entry.planned.slot, at: entry.meal.minutes)
        log(day) { $0.mark(entry.planned, as: .init(planned, eaten: eaten)) }
    }

    public mutating func toggleVitamin(_ entry: DayOverview.VitaminEntry, on day: CalendarDay) {
        setTaken(!entry.isTaken, [entry], on: day)
    }

    /// As vitaminas de uma refeição, num toque só: marca as que faltam ou, se não falta nenhuma, desmarca todas.
    public mutating func toggleVitamins(of entry: DayOverview.MealEntry, on day: CalendarDay) {
        let pending = entry.pendingVitamins
        setTaken(!pending.isEmpty, pending.isEmpty ? entry.vitamins : pending, on: day)
    }

    private mutating func setTaken(_ isTaken: Bool, _ entries: [DayOverview.VitaminEntry], on day: CalendarDay) {
        log(day) {
            for entry in entries {
                $0.doses.removeAll { $0 == entry.planned }
                if isTaken { $0.doses.append(Planned(entry.planned.slot, at: entry.minutes)) }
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

    /// Escolhe outro prato da refeição, só neste dia.
    public mutating func choose(option: Int, for entry: DayOverview.MealEntry, on day: CalendarDay) {
        guard entry.meal.options.indices.contains(option) else { return }
        log(day) { $0.choices[entry.meal.id] = option }
        if entry.isEaten { record(.init(entry.meal.options[option]), for: entry, on: day) }
    }

    public mutating func usePlan(_ id: DayPlan.ID, onlyOn day: CalendarDay) {
        let isUsual = diet(on: day)?.week[day.weekday] == id
        log(day) { $0.planID = isUsual ? nil : id }
    }

    // MARK: Toda semana

    // Daqui até "Lembretes", tudo muda a dieta de hoje em diante. Os dias passados ficam com a versão deles.

    /// Muda o cardápio de um dia da semana, para todas as semanas.
    public mutating func assignPlan(_ id: DayPlan.ID, to weekday: Weekday, today: CalendarDay) {
        changeDiet(from: today) { $0.week[weekday] = id }
        if weekday == today.weekday { log(today) { $0.planID = nil } }
    }

    public mutating func prefer(option: Int, meal: Meal.ID, plan: DayPlan.ID, today: CalendarDay) {
        changePlan(plan, from: today) { plan in
            guard let index = plan.meals.firstIndex(where: { $0.id == meal }) else { return }
            plan.meals[index].prefer(option)
        }
        log(today) { $0.choices[meal] = nil }
    }

    /// Guarda uma refeição nova ou mudada, só neste cardápio. O que já foi comido não muda.
    public mutating func save(_ meal: Meal, in plan: DayPlan.ID, today: CalendarDay) {
        changePlan(plan, from: today) { $0.save(meal) }
        log(today) { $0.choices[meal.id] = nil }
    }

    /// As vitaminas da refeição continuam no cardápio.
    public mutating func remove(_ meal: Meal.ID, from plan: DayPlan.ID, today: CalendarDay) {
        changePlan(plan, from: today) { $0.meals.removeAll { $0.id == meal } }
    }

    // MARK: Vitaminas

    /// Entra em todos os cardápios.
    public mutating func addVitamin(name: String, dose: String, with type: MealType, today: CalendarDay) {
        let vitamin = Vitamin(
            id: "manual-\(UUID().uuidString)", name: name, dose: dose, moment: .meal(type), isManual: true)
        changePlans(from: today) { $0.vitamins.append(vitamin) }
    }

    /// Sai de todos os cardápios e horários. O que já foi tomado continua no registro.
    public mutating func removeVitamin(_ vitamin: Vitamin, today: CalendarDay) {
        changePlans(from: today) { $0.vitamins.removeAll { $0.slug == vitamin.slug } }
    }

    // MARK: Lembretes

    public var reminderSettings: ReminderSettings { reminderChoices ?? ReminderSettings() }

    public mutating func setReminders(_ isOn: Bool) { wantsReminders = isOn }

    public mutating func adjustReminders(_ change: (inout ReminderSettings) -> Void) {
        var settings = reminderSettings
        change(&settings)
        reminderChoices = settings
    }

    // MARK: Dieta nova

    /// Troca a dieta. O histórico e as vitaminas adicionadas à mão continuam.
    public mutating func use(_ new: Diet, today: CalendarDay) {
        let manual = diet?.manualVitamins ?? []
        if diet != new { previousDiet = diet }
        var new = new
        for index in new.plans.indices {
            let names = Set(new.plans[index].vitamins.map(\.slug))
            new.plans[index].vitamins += manual.filter { !names.contains($0.slug) }
        }
        start(new, from: today)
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

    private mutating func changeDiet(from today: CalendarDay, _ change: (inout Diet) -> Void) {
        guard var new = diet else { return }
        change(&new)
        if new != diet { start(new, from: today) }
    }

    private mutating func changePlans(from today: CalendarDay, _ change: (inout DayPlan) -> Void) {
        changeDiet(from: today) { for index in $0.plans.indices { change(&$0.plans[index]) } }
    }

    private mutating func changePlan(_ id: DayPlan.ID, from today: CalendarDay, _ change: (inout DayPlan) -> Void) {
        changePlans(from: today) { if $0.id == id { change(&$0) } }
    }

    /// Começa a valer hoje, no lugar de outra versão de hoje. Numa viagem para o oeste, hoje pode vir antes da última.
    private mutating func start(_ new: Diet, from today: CalendarDay) {
        // Antes também da penúltima, é o relógio do aparelho que está errado: o histórico não pode se perder por isso.
        if let last = versions.indices.last, last > 0, versions[last - 1].since > today.key {
            versions[last].diet = new
            return
        }
        versions.removeAll { $0.since >= today.key }
        // Só a dieta atual volta para a IA, então só ela precisa do documento original, que é a maior parte do tamanho.
        for index in versions.indices { versions[index].diet.source = "" }
        // A primeira vale desde sempre: dá para preencher dias anteriores ao app.
        versions.append(DietVersion(since: versions.isEmpty ? DietVersion.beginning : today.key, diet: new))
    }
}
