/// O cardápio de um tipo de dia, como "Treino de manhã" ou "Descanso".
public struct DayPlan: Codable, Equatable, Identifiable, Sendable {
    public static let defaultWaterMl = 2000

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
            proteinG: macroGoals?.proteinG ?? usual.proteinG, carbsG: macroGoals?.carbsG ?? (usual.isComplete ? usual.carbsG : nil),
            fatG: macroGoals?.fatG ?? (usual.isComplete ? usual.fatG : nil))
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
}
