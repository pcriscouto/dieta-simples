/// Um cardápio aplicado a um dia e combinado com o registro dele. Só leitura: quem muda o dia é o `Diary`.
public struct DayOverview: Equatable, Sendable {
    public struct MealEntry: Equatable, Identifiable, Sendable {
        /// Chave do registro ("lunch", "lunch-2"). Não depende do cardápio: trocar o tipo do dia mantém o que já foi
        /// marcado.
        public let id: String
        public let meal: Meal
        public let optionIndex: Int
        public let eaten: DayLog.Eaten?
        public let vitamins: [VitaminEntry]

        public var option: MealOption { meal.options[optionIndex] }
        public var optionName: String { eaten?.option ?? option.name }
        public var kcal: Int { eaten?.kcal ?? option.kcal }
        public var isEaten: Bool { eaten != nil }
        public var pendingVitamins: [VitaminEntry] { vitamins.filter { !$0.isTaken } }
    }

    public struct VitaminEntry: Equatable, Identifiable, Sendable {
        /// Chave do registro: a vitamina e a refeição ("omega-3/lunch"). Excluir uma dose não mexe na outra.
        public let id: String
        public let vitamin: Vitamin
        public let minutes: Int
        public let isTaken: Bool
    }

    public struct VitaminGroup: Equatable, Identifiable, Sendable {
        public let title: String
        public let minutes: Int
        public let entries: [VitaminEntry]

        public var id: String { "\(minutes)-\(title)" }
    }

    /// Um pedaço do aro do dia, em frações da volta.
    public struct Arc: Equatable, Sendable {
        public let entry: MealEntry
        public let start: Double
        public let end: Double
    }

    /// Distância máxima, em minutos, entre a vitamina e a refeição para aparecerem juntas.
    static let nearby = 45

    public let plan: DayPlan
    public let meals: [MealEntry]
    /// Agrupadas pela refeição; as que ficam longe de qualquer refeição têm grupo próprio.
    public let vitaminGroups: [VitaminGroup]
    public let kcalGoal: Int
    /// Inclui refeições marcadas que o cardápio atual não tem, para a conta do dia não encolher numa troca.
    public let kcalEaten: Int

    public init(plan: DayPlan, weekday: Weekday, log: DayLog) {
        var keys = UniqueKeys()
        let planned = plan.meals(on: weekday).map { meal in
            (key: keys.next(meal.type == .custom ? "custom-" + meal.name.slug : meal.type.rawValue), meal: meal)
        }

        var byMeal: [String: [VitaminEntry]] = [:]
        var loose: [Int: [VitaminEntry]] = [:]
        for (vitamin, minutes) in Self.doses(plan.vitamins, on: weekday, meals: planned.map(\.meal)) {
            let closest = planned.min { abs($0.meal.minutes - minutes) < abs($1.meal.minutes - minutes) }
            let meal = closest.flatMap { abs($0.meal.minutes - minutes) <= Self.nearby ? $0.key : nil }
            let id = keys.next("\(vitamin.slug)/\(meal ?? "solta")")
            let entry = VitaminEntry(id: id, vitamin: vitamin, minutes: minutes, isTaken: log.taken.contains(id))
            if let meal { byMeal[meal, default: []].append(entry) } else { loose[minutes, default: []].append(entry) }
        }

        self.plan = plan
        meals = planned.map { key, meal in
            let chosen = log.choices[meal.id].flatMap { meal.options.indices.contains($0) ? $0 : nil }
            return MealEntry(
                id: key, meal: meal, optionIndex: chosen ?? meal.preferredIndex, eaten: log.eaten[key],
                vitamins: byMeal[key] ?? [])
        }
        let withMeals = meals.filter { !$0.vitamins.isEmpty }
            .map { VitaminGroup(title: $0.meal.name, minutes: $0.meal.minutes, entries: $0.vitamins) }
        let alone = loose.map { VitaminGroup(title: "Fora das refeições", minutes: $0, entries: $1) }
        vitaminGroups = (withMeals + alone).sorted { $0.minutes < $1.minutes }
        kcalGoal = plan.kcalGoal(on: weekday)
        kcalEaten = log.eaten.values.reduce(0) { $0 + $1.kcal }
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

    public var vitamins: [VitaminEntry] { vitaminGroups.flatMap(\.entries) }
    public var takenCount: Int { vitamins.count { $0.isTaken } }
    public var eatenCount: Int { meals.count { $0.isEaten } }
    public var nextMeal: MealEntry? { meals.first { !$0.isEaten } }
    public var isComplete: Bool { !meals.isEmpty && nextMeal == nil }

    /// As demais refeições: primeiro as que deixaram vitamina para trás, depois as que faltam, por fim as concluídas.
    public func others(than id: MealEntry.ID?) -> [MealEntry] {
        func weight(_ entry: MealEntry) -> Int {
            !entry.isEaten ? 1 : entry.pendingVitamins.isEmpty ? 2 : 0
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

/// "lunch", "lunch-2", "lunch-3"…
private struct UniqueKeys {
    private var seen: [String: Int] = [:]

    mutating func next(_ base: String) -> String {
        seen[base, default: 0] += 1
        return seen[base]! == 1 ? base : "\(base)-\(seen[base]!)"
    }
}
