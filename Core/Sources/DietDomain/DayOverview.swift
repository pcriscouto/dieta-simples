/// Um cardápio aplicado a um dia e combinado com o registro dele. Só leitura: quem muda o dia é o `Diary`.
public struct DayOverview: Equatable, Sendable {
    public struct MealEntry: Equatable, Identifiable, Sendable {
        /// O tipo da refeição ("lunch", "lunch-2"), igual nos vários cardápios.
        public let id: String
        /// A chave em `DayLog`: a da marca que já existe ou a de uma nova.
        let recordID: String
        public let meal: Meal
        public let optionIndex: Int
        public let eaten: DayLog.Eaten?
        public let isSkipped: Bool
        public let vitamins: [VitaminEntry]

        public var option: MealOption { meal.options[optionIndex] }
        /// O que mostrar: o que foi comido ou, em aberto, o prato da dieta. De um prato que saiu do cardápio só resta o nome.
        public var dish: MealOption {
            guard let eaten, eaten.option != option.name || eaten.other != nil else { return option }
            return eaten.other ?? MealOption(name: eaten.option, items: [])
        }
        public var optionName: String { eaten?.option ?? option.name }
        public var kcal: Int { eaten?.kcal ?? option.kcal }
        public var isEaten: Bool { eaten != nil }
        /// Comida ou pulada: não há mais o que decidir.
        public var isSettled: Bool { isEaten || isSkipped }
        public var pendingVitamins: [VitaminEntry] { vitamins.filter { !$0.isTaken } }
    }

    public struct VitaminEntry: Equatable, Identifiable, Sendable {
        /// A vitamina e a refeição ("omega-3/lunch"). Excluir uma dose não mexe na outra.
        public let id: String
        /// A chave em `DayLog`: a da marca que já existe ou a de uma nova.
        let recordID: String
        public let vitamin: Vitamin
        public let minutes: Int
        public let isTaken: Bool
    }

    public struct VitaminGroup: Equatable, Identifiable, Sendable {
        public let title: String
        public let minutes: Int
        public let entries: [VitaminEntry]
        public let isOutsideMeals: Bool

        public var id: String { "\(minutes)-\(title)" }
        public var isTaken: Bool { entries.allSatisfy(\.isTaken) }
    }

    /// Um pedaço do aro do dia, em frações da volta.
    public struct Arc: Equatable, Sendable {
        public let entry: MealEntry
        public let start: Double
        public let end: Double
    }

    /// Antecedência, em minutos, com que a próxima refeição já entra em destaque.
    static let lead = 30
    /// Até que distância, em minutos, uma marca vale para outro horário. A de refeição é curta para o pré-treino de um
    /// cardápio não passar pelo café da manhã do outro; a mesma refeição vale em qualquer horário.
    private static let mealWindow = 30
    static let doseWindow = 150

    public let plan: DayPlan
    public let meals: [MealEntry]
    /// Agrupadas pela refeição; as que ficam longe de qualquer refeição têm grupo próprio.
    public let vitaminGroups: [VitaminGroup]
    public let kcalGoal: Int
    /// Inclui refeições marcadas que o cardápio atual não tem, para a conta do dia não encolher numa troca.
    public let kcalEaten: Int
    public let waterMl: Int

    public init(plan: DayPlan, weekday: Weekday, log: DayLog) {
        var keys = UniqueKeys()
        let planned = plan.meals(on: weekday).map { meal in
            (key: keys.next(meal.type == .custom ? "custom-" + meal.name.slug : meal.type.rawValue), meal: meal)
        }

        var byMeal: [String: [VitaminEntry]] = [:]
        var loose: [Int: [VitaminEntry]] = [:]
        let doses = Self.doses(plan.vitamins, on: weekday, meals: planned.map(\.meal)).map { vitamin, minutes in
            let closest = planned.min { abs($0.meal.minutes - minutes) < abs($1.meal.minutes - minutes) }
            let meal = closest.flatMap { abs($0.meal.minutes - minutes) <= DayPlan.nearby ? $0.key : nil }
            return (id: keys.next("\(vitamin.slug)/\(meal ?? "solta")"), vitamin: vitamin, minutes: minutes, meal: meal)
        }
        // Uma marca só vale para a mesma vitamina.
        var taken: [String: String] = [:]
        let records = Dictionary(grouping: log.taken) { String($0.prefix { $0 != "/" }) }
        for (slug, doses) in Dictionary(grouping: doses, by: \.vitamin.slug) {
            let found = RecordMatcher.match(
                (records[slug] ?? []).map(log.record), to: doses.map { .init(id: $0.id, minutes: $0.minutes) },
                window: Self.doseWindow)
            for (index, key) in found { taken[doses[index].id] = key }
        }
        for (id, vitamin, minutes, meal) in doses {
            let entry = VitaminEntry(
                id: id, recordID: taken[id] ?? log.freeKey(id, at: minutes), vitamin: vitamin, minutes: minutes,
                isTaken: taken[id] != nil)
            if let meal { byMeal[meal, default: []].append(entry) } else { loose[minutes, default: []].append(entry) }
        }

        let settled = RecordMatcher.match(
            log.skipped.union(log.eaten.keys).map(log.record),
            to: planned.map { .init(id: $0.key, minutes: $0.meal.minutes) }, window: Self.mealWindow)

        self.plan = plan
        meals = planned.enumerated().map { index, item in
            let (key, meal) = item
            let record = settled[index]
            let eaten = record.flatMap { log.eaten[$0] }
            // Trocar o preferido depois de comer não muda o que foi comido.
            let had = eaten.flatMap { eaten in
                eaten.other == nil ? meal.options.firstIndex { $0.name == eaten.option } : nil
            }
            let chosen = log.choices[meal.id].flatMap { meal.options.indices.contains($0) ? $0 : nil }
            return MealEntry(
                id: key, recordID: record ?? log.freeKey(key, at: meal.minutes), meal: meal,
                optionIndex: had ?? chosen ?? meal.preferredIndex, eaten: eaten,
                isSkipped: record.map(log.skipped.contains) ?? false, vitamins: byMeal[key] ?? [])
        }
        let withMeals = meals.filter { !$0.vitamins.isEmpty }
            .map { VitaminGroup(title: $0.meal.name, minutes: $0.meal.minutes, entries: $0.vitamins, isOutsideMeals: false) }
        let alone = loose.map {
            VitaminGroup(title: "Fora das refeições", minutes: $0, entries: $1, isOutsideMeals: true)
        }
        vitaminGroups = (withMeals + alone).sorted { $0.minutes < $1.minutes }
        kcalGoal = plan.kcalGoal(on: weekday)
        kcalEaten = log.eaten.values.reduce(0) { $0 + $1.kcal }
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

    /// O que está marcado, pela chave em `DayLog`.
    var marks: [String: String] {
        let meals = meals.filter(\.isSettled).map { ($0.recordID, $0.meal.name) }
        let taken = vitaminGroups.flatMap { group in
            group.entries.filter(\.isTaken).map {
                ($0.recordID, group.isOutsideMeals ? $0.vitamin.name : "\($0.vitamin.name) (\(group.title.lowercasedFirst))")
            }
        }
        return Dictionary(uniqueKeysWithValues: meals + taken)
    }

    public var vitamins: [VitaminEntry] { vitaminGroups.flatMap(\.entries) }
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
    ///
    /// - Parameter minutes: a hora de agora; `nil` num dia que já passou.
    public func nextMeal(at minutes: Int?) -> MealEntry? {
        let left = meals.filter { !$0.isSettled }
        guard let minutes else { return left.first }
        // Pular o jantar ainda de manhã não adianta o relógio.
        let last = meals.last { $0.isEaten || $0.isSkipped && $0.meal.minutes <= minutes + Self.lead }?.meal.minutes ?? -1
        let ahead = left.filter { $0.meal.minutes > last }
        let candidates = ahead.isEmpty ? left : ahead
        return candidates.last { $0.meal.minutes <= minutes + Self.lead } ?? candidates.first
    }

    /// As demais refeições: primeiro as que deixaram vitamina para trás, depois as que faltam, por fim as concluídas.
    public func others(than id: MealEntry.ID?) -> [MealEntry] {
        func weight(_ entry: MealEntry) -> Int {
            !entry.isSettled ? 1 : entry.pendingVitamins.isEmpty ? 2 : 0
        }
        return meals.filter { $0.id != id }.sorted { (weight($0), $0.meal.minutes) < (weight($1), $1.meal.minutes) }
    }

    /// Um arco por refeição, proporcional às calorias.
    public var arcs: [Arc] {
        // Um piso evita que uma refeição muito leve suma do aro.
        let weights = meals.map { Double(max($0.option.kcal, 100)) }
        let total = weights.reduce(0, +)
        var position = 0.0
        return zip(meals, weights).map { entry, weight in
            defer { position += weight / total }
            return Arc(entry: entry, start: position, end: position + weight / total)
        }
    }
}

extension DayLog {
    fileprivate func record(_ key: String) -> RecordMatcher.Record { .init(key: key, minutes: plannedMinutes[key]) }

    /// A chave de uma marca nova. A de costume pode já ser de uma marca feita em outro horário.
    fileprivate func freeKey(_ id: String, at minutes: Int) -> String {
        eaten[id] != nil || skipped.contains(id) || taken.contains(id) ? "\(id)@\(minutes)" : id
    }
}

/// "lunch", "lunch-2", "lunch-3"…
private struct UniqueKeys {
    private var seen: [String: Int] = [:]

    mutating func next(_ base: String) -> String {
        seen[base, default: 0] += 1
        return seen[base]! == 1 ? base : "\(base)-\(seen[base]!)"
    }
}
