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
    public var waterMl: Int
    public var meals: [Meal]
    public var vitamins: [Vitamin]

    public init(
        id: String, name: String, targetKcal: Int? = nil, waterMl: Int = defaultWaterMl, meals: [Meal],
        vitamins: [Vitamin] = []
    ) {
        self.id = id
        self.name = name
        self.targetKcal = targetKcal
        self.waterMl = waterMl
        self.meals = meals
        self.vitamins = vitamins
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

    /// Proteína dos pratos preferidos.
    public func proteinG(on weekday: Weekday) -> Int {
        meals(on: weekday).reduce(0) { $0 + $1.options[$1.preferredIndex].proteinG }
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
