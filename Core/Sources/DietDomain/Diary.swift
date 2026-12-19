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
    /// `nil` nos arquivos de antes dos alimentos criados, e enquanto não há nenhum.
    private var ownFoods: [CreatedFood]?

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

    /// Da primeira à atual. Cada uma vale de `since` até a seguinte.
    public var dietVersions: [DietVersion] { versions }

    /// O número que uma mudança feita hoje vai ter: se hoje já tem a sua, ela é refeita.
    public func versionNumber(changingOn today: CalendarDay) -> Int {
        guard let last = versions.last else { return 1 }
        return last.since >= today.key ? versions.count : versions.count + 1
    }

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
            .flatMap { day in
                day.value.meals.sorted { $0.planned.slot.text < $1.planned.slot.text }.compactMap(\.eaten).filter(\.isOther).map(\.dish)
                    + day.value.extras.sorted { $0.minutes > $1.minutes }.map(\.dish)
            }
            .filter { seen.insert($0.slug).inserted }
        return Array(all.prefix(limit))
    }

    /// O que a pessoa mais come fora do plano e, enquanto há pouco registro, os lanches do cardápio dela.
    public func usualExtras(on day: CalendarDay, limit: Int = 3) -> [MealOption] {
        let eaten = logs.sorted { $0.key > $1.key }.flatMap { $0.value.extras.sorted { $0.minutes > $1.minutes }.map(\.dish) }
        let counts = Dictionary(eaten.map { ($0.slug, 1) }, uniquingKeysWith: +)
        // Em caso de empate, vale o mais recente.
        let often = eaten.enumerated().sorted { (-counts[$0.element.slug, default: 0], $0.offset) < (-counts[$1.element.slug, default: 0], $1.offset) }
        let snacks = (plan(on: day)?.meals ?? []).filter { [.morningSnack, .afternoonSnack, .eveningSnack].contains($0.type) }.flatMap(\.options)
        // O que ainda vem no plano se marca no lugar dele.
        let ahead = Set((overview(of: day)?.meals ?? []).filter { !$0.isSettled }.map(\.option.slug))
        var seen = Set<String>()
        return Array((often.map(\.element) + snacks.filter { !ahead.contains($0.slug) }).filter { seen.insert($0.slug).inserted }.prefix(limit))
    }

    // MARK: Um dia

    public mutating func addWater(_ ml: Int, on day: CalendarDay) {
        log(day) { $0.waterMl = min(max($0.waterMl + ml, 0), Self.maxWaterMl) }
    }

    /// Marca como comida ou, se ela já foi comida ou pulada, volta a deixar em aberto.
    ///
    /// - Parameter minutes: a hora de agora; `nil` num dia que já passou.
    public mutating func toggleMeal(_ entry: DayOverview.MealEntry, on day: CalendarDay, at minutes: Int? = nil) {
        if entry.isSettled { log(day) { $0.unmark(entry.planned) } } else { record(.init(entry.served), for: entry, on: day, at: minutes) }
    }

    /// Registra outra coisa no lugar do prato da dieta, que continua igual nos outros dias.
    public mutating func eat(_ other: MealOption, insteadOf entry: DayOverview.MealEntry, on day: CalendarDay, at minutes: Int? = nil) {
        record(.init(other, isOther: true), for: entry, on: day, at: minutes)
    }

    /// Guarda uma comida fora do plano, nova ou mudada.
    public mutating func save(_ extra: Extra, on day: CalendarDay) {
        log(day) { log in
            if let index = log.extras.firstIndex(where: { $0.id == extra.id }) { log.extras[index] = extra } else { log.extras.append(extra) }
        }
    }

    public mutating func remove(_ extra: Extra, on day: CalendarDay) { log(day) { $0.extras.removeAll { $0.id == extra.id } } }

    /// As vitaminas da refeição continuam pendentes.
    public mutating func skipMeal(_ id: DayOverview.MealEntry.ID, on day: CalendarDay) {
        guard let entry = overview(of: day)?.meals.first(where: { $0.id == id }) else { return }
        record(nil, for: entry, on: day)
    }

    /// - Parameters:
    ///   - eaten: `nil` quando foi pulada.
    ///   - isExact: a pessoa disse a hora; não é só a de quando ela marcou.
    mutating func record(
        _ eaten: DayLog.Eaten?, for entry: DayOverview.MealEntry, on day: CalendarDay, at minutes: Int? = nil, isExact: Bool = false
    ) {
        let planned = Planned(entry.planned.slot, at: entry.meal.minutes)
        // Muito longe do horário, o que está atrasado é a marca, e não a refeição.
        let time = minutes.flatMap { isExact || abs($0 - entry.meal.minutes) <= DayOverview.lateness ? $0 : nil }
        log(day) { $0.mark(entry.planned, as: .init(planned, eaten: eaten, at: eaten == nil ? nil : time)) }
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
    public mutating func complete(meal: String?, vitamins: [String], on day: CalendarDay, at minutes: Int? = nil) {
        guard let overview = overview(of: day) else { return }
        if let entry = overview.meals.first(where: { $0.id == meal }), !entry.isEaten {
            record(.init(entry.served), for: entry, on: day, at: minutes)
        }
        setTaken(true, overview.vitamins.filter { !$0.isTaken && vitamins.contains($0.id) }, on: day)
    }

    /// O que "Segui o plano" marcou, para voltar atrás.
    public struct Followed: Equatable, Sendable {
        public let meals: [DayOverview.MealEntry.ID]
        public let vitamins: [DayOverview.VitaminEntry.ID]
        public var isEmpty: Bool { meals.isEmpty && vitamins.isEmpty }
    }

    /// Num dia que passou sem marca: cada refeição em aberto com o prato do dia, e as vitaminas tomadas. O que já foi marcado
    /// fica como está.
    @discardableResult
    public mutating func followPlan(on day: CalendarDay) -> Followed {
        guard let overview = overview(of: day) else { return Followed(meals: [], vitamins: []) }
        let meals = overview.meals.filter { !$0.isSettled }
        for entry in meals { record(.init(entry.served), for: entry, on: day) }
        let vitamins = overview.vitamins.filter { !$0.isTaken }
        setTaken(true, vitamins, on: day)
        return Followed(meals: meals.map(\.id), vitamins: vitamins.map(\.id))
    }

    /// Desfaz o "Segui o plano", sem mexer no que foi marcado depois dele em outras refeições.
    public mutating func unfollow(_ followed: Followed, on day: CalendarDay) {
        guard let overview = overview(of: day) else { return }
        for entry in overview.meals where followed.meals.contains(entry.id) && entry.isEaten { log(day) { $0.unmark(entry.planned) } }
        setTaken(false, overview.vitamins.filter { followed.vitamins.contains($0.id) && $0.isTaken }, on: day)
    }

    /// Escolhe outro prato da refeição, só neste dia.
    public mutating func choose(option: Int, for entry: DayOverview.MealEntry, on day: CalendarDay) {
        guard entry.meal.options.indices.contains(option) else { return }
        log(day) {
            if let special = $0.specials?[entry.meal.id], special.dish != entry.meal.options[option] {
                $0.setSpecial(nil, for: entry.meal.id)
            }
            $0.choices[entry.meal.id] = option
        }
        if entry.isEaten { record(.init(entry.meal.options[option].portioned(entry.portion)), for: entry, on: day, at: entry.minutes) }
    }

    /// Outra porção do prato da dieta, só neste dia. Já comido, a marca acompanha; outra coisa no lugar fica como está.
    public mutating func setPortion(_ portion: Double, for entry: DayOverview.MealEntry, on day: CalendarDay) {
        guard portion > 0 else { return }
        log(day) { $0.portions[entry.meal.id] = portion == 1 ? nil : portion }
        if let eaten = entry.eaten, !eaten.isOther {
            record(.init(entry.option.portioned(portion)), for: entry, on: day, at: entry.minutes)
        }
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
        log(today) {
            $0.choices[meal] = nil
            $0.setSpecial(nil, for: meal)
        }
    }

    /// A meta de água de um cardápio, dentro dos limites.
    public mutating func setWaterGoal(_ ml: Int, plan: DayPlan.ID, today: CalendarDay) {
        let limits = DayPlan.waterLimits
        changePlan(plan, from: today) { $0.waterMl = min(max(ml, limits.lowerBound), limits.upperBound) }
    }

    /// Guarda uma refeição nova ou mudada, só neste cardápio. O que já foi comido não muda.
    /// - Parameter vitamins: os `slug` das que vão com ela; `nil` deixa como estão.
    public mutating func save(_ meal: Meal, in plan: DayPlan.ID, vitamins: Set<String>? = nil, today: CalendarDay) {
        let known = diet?.plans.flatMap(\.vitamins) ?? []
        changePlan(plan, from: today) { plan in
            plan.save(meal)
            if let vitamins { plan.choose(vitamins: vitamins, for: meal, known: known) }
        }
        log(today) {
            $0.choices[meal.id] = nil
            $0.setSpecial(nil, for: meal.id)
        }
    }

    /// Volta um cardápio inteiro a como era. As escolhas de hoje nas refeições que mudam deixam de valer.
    mutating func replace(_ plan: DayPlan, today: CalendarDay) {
        let current = diet?.plan(plan.id)?.meals ?? []
        changePlan(plan.id, from: today) { $0 = plan }
        log(today) { for meal in current where !plan.meals.contains(meal) { $0.choices[meal.id] = nil } }
    }

    /// Acrescenta o prato no fim das opções das refeições que ainda não têm um com o mesmo nome.
    public mutating func add(_ idea: OptionIdea, today: CalendarDay) {
        changeMeals(of: idea, today: today) { meal in
            guard !meal.options.contains(where: { $0.slug == idea.dish.slug }) else { return nil }
            return meal.with(options: meal.options + [idea.dish], preferredIndex: meal.preferredIndex)
        }
    }

    /// Tira das opções um prato acrescentado. Se ele já foi mudado ou é o único, fica.
    public mutating func remove(_ idea: OptionIdea, today: CalendarDay) {
        var removed: [Meal.ID: Int] = [:]
        changeMeals(of: idea, today: today) { meal in
            guard meal.options.count > 1, let index = meal.options.lastIndex(of: idea.dish) else { return nil }
            removed[meal.id] = index
            var options = meal.options
            options.remove(at: index)
            let preferred = meal.preferredIndex
            return meal.with(options: options, preferredIndex: preferred == index ? 0 : preferred > index ? preferred - 1 : preferred)
        }
        // A escolha de hoje é uma posição: acompanha as que andaram.
        log(today) { log in
            for (meal, index) in removed {
                guard let choice = log.choices[meal], choice >= index else { continue }
                log.choices[meal] = choice == index ? nil : choice - 1
            }
        }
    }

    private mutating func changeMeals(of idea: OptionIdea, today: CalendarDay, _ change: (Meal) -> Meal?) {
        for place in idea.places {
            changePlan(place.plan, from: today) { plan in
                guard let index = plan.meals.firstIndex(where: { $0.id == place.meal }), let new = change(plan.meals[index]) else { return }
                plan.meals[index] = new
            }
        }
    }

    /// As vitaminas da refeição continuam no cardápio.
    public mutating func remove(_ meal: Meal.ID, from plan: DayPlan.ID, today: CalendarDay) {
        changePlan(plan, from: today) { $0.meals.removeAll { $0.id == meal } }
    }

    // MARK: Vitaminas

    /// Entra em todos os cardápios.
    public mutating func addVitamin(name: String, dose: String, with type: MealType, today: CalendarDay) {
        addVitamin(name: name, dose: dose, at: .meal(type), today: today)
    }

    public mutating func addVitamin(name: String, dose: String, at moment: Vitamin.Moment, today: CalendarDay) {
        let vitamin = Vitamin(id: "manual-\(UUID().uuidString)", name: name, dose: dose, moment: moment, isManual: true)
        changePlans(from: today) { $0.vitamins.append(vitamin) }
    }

    /// Sai de todos os cardápios e horários. O que já foi tomado continua no registro.
    public mutating func removeVitamin(_ vitamin: Vitamin, today: CalendarDay) {
        changePlans(from: today) { $0.vitamins.removeAll { $0.slug == vitamin.slug } }
    }

    // MARK: Alimentos criados

    /// Do mais recente ao mais antigo. Continuam quando a dieta é trocada.
    public var createdFoods: [CreatedFood] { ownFoods ?? [] }

    public func createdFood(_ code: Barcode) -> FoodPortion? { createdFoods.first { $0.code == code.digits }?.food }

    /// Guarda para as próximas buscas, no lugar do que tinha o mesmo código ou, sem código, o mesmo nome.
    public mutating func remember(_ food: FoodPortion, code: Barcode? = nil) {
        let others = createdFoods.filter {
            $0.code == nil ? $0.food.name.slug != food.name.slug : $0.code != code?.digits
        }
        ownFoods = [CreatedFood(food: food, code: code?.digits)] + others
    }

    /// Os pratos que já usam o alimento não mudam.
    public mutating func forgetFood(named name: String) {
        let others = createdFoods.filter { $0.food.name.slug != name.slug }
        ownFoods = others.isEmpty ? nil : others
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
            $0.specials = nil
        }
    }

    // MARK: Apoio

    /// Passa por todos os alimentos guardados, também os dos dias passados.
    mutating func rewriteFoods(_ change: (FoodPortion) -> FoodPortion) {
        func dish(_ dish: MealOption) -> MealOption {
            MealOption(name: dish.name, items: dish.items.map(change), imageURL: dish.imageURL)
        }
        func diet(_ diet: Diet) -> Diet {
            var diet = diet
            for p in diet.plans.indices {
                for m in diet.plans[p].meals.indices {
                    let meal = diet.plans[p].meals[m]
                    diet.plans[p].meals[m] = meal.with(options: meal.options.map(dish), preferredIndex: meal.preferredIndex)
                }
            }
            return diet
        }
        for index in versions.indices { versions[index].diet = diet(versions[index].diet) }
        previousDiet = previousDiet.map(diet)
        ownFoods = ownFoods?.map { CreatedFood(food: change($0.food), code: $0.code) }
        logs = logs.mapValues { log in
            var log = log
            for index in log.meals.indices {
                if let eaten = log.meals[index].eaten { log.meals[index].eaten?.dish = dish(eaten.dish) }
            }
            log.specials = log.specials?.mapValues { .init(plan: $0.plan, dish: dish($0.dish)) }
            log.extras = log.extras.map { Extra(dish($0.dish), at: $0.minutes, id: $0.id) }
            return log
        }
    }

    /// Só os da dieta atual, sem começar uma versão nova.
    mutating func rewritePlans(_ change: (inout DayPlan) -> Void) {
        guard let last = versions.indices.last else { return }
        for index in versions[last].diet.plans.indices { change(&versions[last].diet.plans[index]) }
    }

    mutating func log(_ day: CalendarDay, _ change: (inout DayLog) -> Void) {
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
