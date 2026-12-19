/// Um cardápio aplicado a um dia e combinado com o registro dele. Só leitura: quem muda o dia é o `Diary`.
public struct DayOverview: Equatable, Sendable {
    public struct MealEntry: Equatable, Identifiable, Sendable {
        /// "lunch", "lunch-2"
        public var id: String { slot.text }
        public let slot: MealSlot
        /// Em `DayLog`: o da marca que já existe ou o de uma nova.
        let planned: Planned<MealSlot>
        public let meal: Meal
        public let optionIndex: Int
        public let eaten: DayLog.Eaten?
        public let isSkipped: Bool
        /// A hora em que foi comida ou, sem ela, a do cardápio.
        public let minutes: Int
        public let vitamins: [VitaminEntry]
        /// O que foi comido junto, fora do plano. Só de uma refeição feita.
        public internal(set) var extras: [Extra] = []

        public var option: MealOption { meal.options[optionIndex] }
        /// Quanto do prato: ½, 1, 1½, 2.
        public internal(set) var portion = 1.0
        /// O prato da dieta na porção escolhida: é o que vai para a marca e para as contas.
        public var served: MealOption { option.portioned(portion) }
        /// O que mostrar: o que foi comido ou, em aberto, o prato da dieta. Uma marca antiga só tem o nome: os alimentos vêm
        /// do cardápio, se o prato ainda estiver nele.
        public var dish: MealOption {
            guard let eaten else { return served }
            return eaten.dish.items.isEmpty && !eaten.isOther && eaten.dish.name == option.name ? option : eaten.dish
        }
        public var optionName: String { eaten?.dish.name ?? option.name }
        public var kcal: Int { eaten?.kcal ?? served.kcal }
        /// Com o que foi comido junto.
        public var totalKcal: Int { extras.reduce(kcal) { $0 + $1.kcal } }
        public var isEaten: Bool { eaten != nil }
        /// Comida ou pulada: não há mais o que decidir.
        public var isSettled: Bool { isEaten || isSkipped }
        public var pendingVitamins: [VitaminEntry] { vitamins.filter { !$0.isTaken } }
    }

    public struct VitaminEntry: Equatable, Identifiable, Sendable {
        /// A vitamina e a refeição. Excluir uma dose não mexe na outra.
        public let slot: DoseSlot
        /// Em `DayLog`: o da marca que já existe ou o de uma nova.
        let planned: Planned<DoseSlot>
        public let vitamin: Vitamin
        public let minutes: Int
        public let isTaken: Bool

        /// "omega-3/lunch"
        public var id: String { slot.text }
    }

    public struct VitaminGroup: Equatable, Identifiable, Sendable {
        public let title: String
        public let minutes: Int
        public let entries: [VitaminEntry]
        public let isOutsideMeals: Bool

        public var id: String { "\(minutes)-\(title)" }
        public var isTaken: Bool { entries.allSatisfy(\.isTaken) }
    }

    /// Antecedência, em minutos, com que a próxima refeição já entra em destaque.
    public static let lead = 30
    /// Até que distância, em minutos, uma marca vale para outro horário. A de refeição é curta para o pré-treino de um
    /// cardápio não passar pelo café da manhã do outro; a mesma refeição vale em qualquer horário.
    private static let mealWindow = 30
    static let doseWindow = 150
    /// Até quantos minutos do horário do cardápio a hora do toque vale como a hora da refeição.
    public static let lateness = 90

    public let plan: DayPlan
    public let meals: [MealEntry]
    /// As comidas fora do plano que não entraram em nenhuma refeição, em ordem.
    public let snacks: [Snack]
    /// Agrupadas pela refeição; as que ficam longe de qualquer refeição têm grupo próprio.
    public let vitaminGroups: [VitaminGroup]
    public let kcalGoal: Int
    /// Inclui refeições marcadas que o cardápio atual não tem, para a conta do dia não encolher numa troca.
    public let kcalEaten: Int
    public let macroGoals: MacroGoals
    /// Das mesmas refeições que `kcalEaten`.
    public let macrosEaten: Macros
    public let waterMl: Int

    public init(plan: DayPlan, weekday: Weekday, log: DayLog) {
        var slots = UniqueSlots()
        let planned = plan.meals(on: weekday).map { (slot: slots.next(MealSlot($0)), meal: $0) }

        var byMeal: [MealSlot: [VitaminEntry]] = [:]
        var loose: [Int: [VitaminEntry]] = [:]
        let doses = Self.doses(plan.vitamins, on: weekday, meals: planned.map(\.meal)).map { vitamin, minutes in
            let closest = planned.min { abs($0.meal.minutes - minutes) < abs($1.meal.minutes - minutes) }
            let meal = closest.flatMap { abs($0.meal.minutes - minutes) <= DayPlan.nearby ? $0.slot : nil }
            return (slot: slots.next(DoseSlot(vitamin: vitamin.slug, meal: meal)), vitamin: vitamin, minutes: minutes)
        }
        // Uma marca só vale para a mesma vitamina.
        var taken: [DoseSlot: Planned<DoseSlot>] = [:]
        for (vitamin, doses) in Dictionary(grouping: doses, by: \.slot.vitamin) {
            let marks = log.doses.filter { $0.slot.vitamin == vitamin }
            let found = RecordMatcher.match(marks, to: doses.map { ($0.slot, $0.minutes) }, window: Self.doseWindow)
            for (index, mark) in found { taken[doses[index].slot] = marks[mark] }
        }
        for (slot, vitamin, minutes) in doses {
            let entry = VitaminEntry(
                slot: slot, planned: taken[slot] ?? Planned(slot, at: minutes), vitamin: vitamin, minutes: minutes,
                isTaken: taken[slot] != nil)
            if let meal = slot.meal { byMeal[meal, default: []].append(entry) } else { loose[minutes, default: []].append(entry) }
        }

        let settled = RecordMatcher.match(
            log.meals.map(\.planned), to: planned.map { ($0.slot, $0.meal.minutes) }, window: Self.mealWindow)

        self.plan = plan
        var meals = planned.enumerated().map { index, item in
            let slot = item.slot
            var meal = item.meal
            var temporary: Int?
            if let special = log.specials?[meal.id], special.plan == plan.id {
                if let existing = meal.options.firstIndex(of: special.dish) {
                    temporary = existing
                } else {
                    temporary = meal.options.count
                    meal = meal.with(options: meal.options + [special.dish], preferredIndex: meal.preferredIndex)
                }
            }
            let mark = settled[index].map { log.meals[$0] }
            // Trocar o preferido depois de comer não muda o que foi comido.
            let had = mark?.eaten.flatMap { eaten in
                eaten.isOther ? nil : meal.options.firstIndex { $0.name == eaten.dish.name }
            }
            let chosen = log.choices[meal.id].flatMap { meal.options.indices.contains($0) ? $0 : nil }
            return MealEntry(
                slot: slot, planned: mark?.planned ?? Planned(slot, at: meal.minutes), meal: meal,
                optionIndex: had ?? temporary ?? chosen ?? meal.preferredIndex, eaten: mark?.eaten,
                isSkipped: mark.map { $0.eaten == nil } ?? false, minutes: mark?.minutes ?? meal.minutes, vitamins: byMeal[slot] ?? [])
        }
        let gathered = DayLog.gather(log.extras, around: meals.filter(\.isEaten).map { ($0.id, $0.minutes) })
        for index in meals.indices {
            meals[index].extras = gathered.meals[meals[index].id] ?? []
            meals[index].portion = log.portions[meals[index].meal.id] ?? 1
        }
        self.meals = meals
        snacks = gathered.snacks
        let withMeals = meals.filter { !$0.vitamins.isEmpty }
            .map { VitaminGroup(title: $0.meal.name, minutes: $0.meal.minutes, entries: $0.vitamins, isOutsideMeals: false) }
        let alone = loose.map {
            VitaminGroup(title: "Fora das refeições", minutes: $0, entries: $1, isOutsideMeals: true)
        }
        vitaminGroups = (withMeals + alone).sorted { $0.minutes < $1.minutes }
        kcalGoal = plan.kcalGoal(on: weekday)
        kcalEaten = log.eaten.reduce(0) { $0 + $1.kcal } + log.extras.reduce(0) { $0 + $1.kcal }
        macroGoals = plan.macroGoals(on: weekday)
        macrosEaten = log.eaten.reduce(log.extras.reduce(Macros()) { $0 + $1.dish.macros }) { sum, eaten in
            // Uma marca antiga só tem o nome: os alimentos vêm do cardápio, se o prato ainda estiver nele.
            let dish = !eaten.dish.items.isEmpty || eaten.isOther ? eaten.dish
                : plan.meals.lazy.flatMap(\.options).first { $0.name == eaten.dish.name } ?? eaten.dish
            return sum + (dish.items.isEmpty ? Macros(unknown: dish.name) : dish.macros)
        }
        waterMl = log.waterMl
    }

    /// As vitaminas do dia com o horário resolvido, em ordem.
    private static func doses(_ vitamins: [Vitamin], on weekday: Weekday, meals: [Meal]) -> [(Vitamin, Int)] {
        vitamins.filter { $0.days.contains(weekday) }
            .map { vitamin in
                switch vitamin.moment {
                case .time(let minutes): (vitamin, minutes)
                case .meal(let type): (vitamin, meals.first { $0.type == type }?.minutes ?? type.usualMinutes)
                }
            }
            .sorted { ($0.1, $0.0.name) < ($1.1, $1.0.name) }
    }

    /// O que está marcado em `DayLog` e o nome com que aparece.
    var marks: [AnyHashable: String] {
        let meals = meals.filter(\.isSettled).map { (AnyHashable($0.planned), $0.meal.name) }
        let taken = vitaminGroups.flatMap { group in
            group.entries.filter(\.isTaken).map {
                (AnyHashable($0.planned), group.isOutsideMeals ? $0.vitamin.name : "\($0.vitamin.name) (\(group.title.lowercasedFirst))")
            }
        }
        return Dictionary(uniqueKeysWithValues: meals + taken)
    }

    public var vitamins: [VitaminEntry] { vitaminGroups.flatMap(\.entries) }
    public var extras: [Extra] { meals.flatMap(\.extras) + snacks.flatMap(\.foods) }
    /// A refeição feita a que uma comida desta hora se juntaria.
    public func meal(around minutes: Int) -> MealEntry? {
        meals.filter { $0.isEaten && abs($0.minutes - minutes) <= Extra.together }.min { abs($0.minutes - minutes) < abs($1.minutes - minutes) }
    }
    public var takenCount: Int { vitamins.count { $0.isTaken } }
    public var eatenCount: Int { meals.count { $0.isEaten } }
    public var skippedCount: Int { meals.count { $0.isSkipped } }
    public var pendingVitamins: [VitaminEntry] { vitamins.filter { !$0.isTaken } }
    public var missingWaterMl: Int { max(plan.waterMl - waterMl, 0) }

    /// Refeições, vitaminas e água: o dia só fecha com as três.
    public var isComplete: Bool { progress == 1 }

    /// De 0 a 1. Cada refeição e cada vitamina vale um; a água vale um, na proporção do que foi bebido.
    /// Uma refeição pulada sai da conta: pular é uma escolha, não uma pendência.
    public var progress: Double {
        let water = plan.waterMl > 0 ? min(Double(waterMl) / Double(plan.waterMl), 1) : 1
        return (Double(eatenCount + takenCount) + water) / Double(meals.count - skippedCount + vitamins.count + 1)
    }

    /// A refeição da vez. Uma refeição esquecida não segura as seguintes: só volta quando não há outra depois dela.
    /// As que vêm logo em seguida, como almoço e sobremesa, são uma vez só e seguem a ordem.
    ///
    /// - Parameter minutes: a hora de agora; `nil` num dia que já passou.
    public func nextMeal(at minutes: Int?) -> MealEntry? {
        let left = meals.filter { !$0.isSettled }
        guard let minutes else { return left.first }
        // Pular o jantar ainda de manhã não adianta o relógio.
        let last = meals.last { $0.isEaten || $0.isSkipped && $0.meal.minutes <= minutes + Self.lead }?.meal.minutes ?? -1
        let ahead = left.filter { $0.meal.minutes > last }
        let candidates = ahead.isEmpty ? left : ahead
        guard var turn = candidates.lastIndex(where: { $0.meal.minutes <= minutes + Self.lead }) else { return candidates.first }
        while turn > 0, candidates[turn].meal.minutes - candidates[turn - 1].meal.minutes <= DayPlan.nearby { turn -= 1 }
        return candidates[turn]
    }
}
