/// O cardápio de um tipo de dia, como "Treino de manhã" ou "Descanso".
public struct DayPlan: Codable, Equatable, Identifiable, Sendable {
    public static let defaultWaterMl = 2000
    public static let waterLimits = 500...8000

    /// O tipo de dia, deduzido do nome.
    public enum Kind: Sendable {
        case rest, morning, afternoon, evening, training, other
    }

    public var id: String
    public var name: String
    public var targetKcal: Int?
    /// As que a dieta declara. `nil` quando ela não declara nenhuma.
    public var macroGoals: MacroGoals?
    public var waterMl: Int
    public var meals: [Meal]
    public var vitamins: [Vitamin]

    public init(
        id: String, name: String, targetKcal: Int? = nil, waterMl: Int = defaultWaterMl, meals: [Meal],
        vitamins: [Vitamin] = [], macroGoals: MacroGoals? = nil
    ) {
        self.id = id
        self.name = name
        self.targetKcal = targetKcal
        self.waterMl = waterMl
        self.meals = meals
        self.vitamins = vitamins
        self.macroGoals = macroGoals
    }

    /// Refeições de um dia da semana, por horário.
    public func meals(on weekday: Weekday) -> [Meal] {
        meals.filter { $0.days.contains(weekday) }.sorted { $0.minutes < $1.minutes }
    }

    /// A meta declarada na dieta ou, sem ela, a soma da opção padrão de cada refeição.
    /// Não muda quando a pessoa troca de prato.
    public func kcalGoal(on weekday: Weekday) -> Int {
        targetKcal ?? meals(on: weekday).reduce(0) { $0 + ($1.options.first?.kcal ?? 0) }
    }

    /// Dos pratos preferidos.
    public func macros(on weekday: Weekday) -> Macros {
        meals(on: weekday).reduce(Macros()) { $0 + $1.options[$1.preferredIndex].macros }
    }

    /// As metas declaradas e, no lugar das que faltam, a soma da opção padrão de cada refeição.
    public func macroGoals(on weekday: Weekday) -> MacroGoals {
        let usual = meals(on: weekday).reduce(Macros()) { $0 + $1.options[0].macros }
        return MacroGoals(
            proteinG: macroGoals?.proteinG ?? usual.proteinG, carbsG: macroGoals?.carbsG ?? (!usual.isMinimum(.carbs) ? usual.carbsG : nil),
            fatG: macroGoals?.fatG ?? (!usual.isMinimum(.fat) ? usual.fatG : nil))
    }

    /// As calorias do dia com os pratos preferidos.
    public func kcalPlanned(on weekday: Weekday) -> Int {
        meals(on: weekday).reduce(0) { $0 + $1.options[$1.preferredIndex].kcal }
    }

    /// Distância máxima, em minutos, entre a vitamina e a refeição para aparecerem juntas.
    static let nearby = 45

    /// As vitaminas com hora marcada que são tomadas nesta refeição.
    public func timedVitamins(with meal: Meal) -> [Vitamin] {
        vitamins.filter { vitamin in
            guard case .time(let minutes) = vitamin.moment, let day = vitamin.days.intersection(meal.days).min()
            else { return false }
            let distance = { (meal: Meal) in abs(meal.minutes - minutes) }
            return distance(meal) <= Self.nearby
                && meals(on: day).min { distance($0) < distance($1) }?.id == meal.id
        }
    }

    /// As que vão com a refeição: pelo tipo dela ou pela hora marcada perto dela.
    public func vitamins(with meal: Meal) -> [Vitamin] {
        let timed = Set(timedVitamins(with: meal).map(\.id))
        return vitamins.filter { $0.moment == .meal(meal.type) && !$0.days.isDisjoint(with: meal.days) || timed.contains($0.id) }
    }

    /// Escolhe as vitaminas da refeição, só neste cardápio: as que entram vão para ela; as que saem deixam o cardápio.
    ///
    /// - Parameter known: de onde vêm as que ainda não estão no cardápio, pelo `slug`.
    mutating func choose(vitamins slugs: Set<String>, for meal: Meal, known: [Vitamin]) {
        let current = vitamins(with: meal)
        let leaving = Set(current.map(\.slug)).subtracting(slugs)
        vitamins.removeAll { leaving.contains($0.slug) && current.contains($0) }
        let moment: Vitamin.Moment = meal.type == .custom ? .time(meal.minutes) : .meal(meal.type)
        for slug in slugs.subtracting(current.map(\.slug)) {
            if let index = vitamins.firstIndex(where: { $0.slug == slug }) {
                vitamins[index].moment = moment
            } else if var vitamin = known.first(where: { $0.slug == slug }) {
                vitamin.moment = moment
                vitamin.days = .everyDay
                vitamins.append(vitamin)
            }
        }
    }

    /// Guarda a refeição, nova ou mudada. As vitaminas tomadas com ela acompanham o horário novo.
    mutating func save(_ meal: Meal) {
        guard let index = meals.firstIndex(where: { $0.id == meal.id }) else {
            meals.append(meal)
            return
        }
        let shift = meal.minutes - meals[index].minutes
        let together = Set(timedVitamins(with: meals[index]).map(\.id))
        for v in vitamins.indices where together.contains(vitamins[v].id) {
            if case .time(let minutes) = vitamins[v].moment {
                vitamins[v].moment = .time(min(max(minutes + shift, 0), 24 * 60 - 1))
            }
        }
        meals[index] = meal
    }

    public var kind: Kind {
        let text = name.slug
        if ["descanso", "sem-treino", "folga"].contains(where: text.contains) { return .rest }
        if text.contains("noite") { return .evening }
        if text.contains("manha") { return .morning }
        if text.contains("tarde") { return .afternoon }
        if let hour = text.firstMatch(of: /(\d{1,2})h/).flatMap({ Int($0.1) }) {
            return hour < 12 ? .morning : hour < 18 ? .afternoon : .evening
        }
        return text.contains("treino") ? .training : .other
    }

    /// O que distingue este cardápio dos outros do mesmo tipo, que teriam o mesmo ícone: "A" e "B", de "Treino A" e "Treino B".
    /// `nil` se ele é o único do tipo.
    public func letter(among plans: [DayPlan]) -> String? {
        let alike = plans.filter { $0.kind == kind }
        guard alike.count > 1, let place = alike.firstIndex(where: { $0.id == id }) else { return nil }
        let names = alike.map { $0.name.split(separator: " ") }
        // A primeira palavra em que os nomes diferem e, dela, o menor começo que não se repete.
        let shared = names[0].indices.prefix { index in names.allSatisfy { $0.indices.contains(index) && $0[index] == names[0][index] } }.count
        let words = names.map { $0.indices.contains(shared) ? String($0[shared]) : "" }
        for length in 1...3 where !words.contains("") {
            let starts = words.map { String($0.prefix(length)).uppercasedFirst }
            if Set(starts).count == starts.count { return starts[place] }
        }
        return "\(place + 1)"
    }
}
