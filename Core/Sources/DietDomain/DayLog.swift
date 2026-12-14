/// O que aconteceu num dia.
public struct DayLog: Codable, Equatable, Sendable {
    /// Guarda o prato e as calorias do momento: uma dieta nova não reescreve o passado.
    public struct Eaten: Codable, Equatable, Sendable {
        public var option: String
        public var kcal: Int
        /// Os alimentos, só quando foi outra coisa no lugar do prato da dieta.
        public var otherItems: [FoodPortion]?

        public init(_ option: MealOption, insteadOfPlanned: Bool = false) {
            self.option = option.name
            kcal = option.kcal
            otherItems = insteadOfPlanned ? option.items : nil
        }

        /// O que foi comido no lugar do prato da dieta.
        public var other: MealOption? { otherItems.map { MealOption(name: option, items: $0) } }
    }

    public var waterMl = 0
    /// `recordID` da refeição → o que foi comido.
    public var eaten: [String: Eaten] = [:]
    /// `recordID` das refeições puladas. Nunca está também em `eaten`.
    public var skipped: Set<String> = []
    /// `recordID` das vitaminas tomadas.
    public var taken: Set<String> = []
    /// `recordID` → o horário previsto no momento da marca. Com ele, a marca continua valendo se o cardápio mudar.
    public var plannedMinutes: [String: Int] = [:]
    /// Opção trocada só neste dia: `Meal.ID` → posição.
    public var choices: [Meal.ID: Int] = [:]
    /// Cardápio trocado só neste dia.
    public var planID: DayPlan.ID?

    public init() {}
}

extension DayLog {
    /// Os campos que não existiam na primeira versão do app podem faltar.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        waterMl = try values.decode(Int.self, forKey: .waterMl)
        eaten = try values.decode([String: Eaten].self, forKey: .eaten)
        skipped = try values.decodeIfPresent(Set<String>.self, forKey: .skipped) ?? []
        taken = try values.decode(Set<String>.self, forKey: .taken)
        plannedMinutes = try values.decodeIfPresent([String: Int].self, forKey: .plannedMinutes) ?? [:]
        choices = try values.decode([Meal.ID: Int].self, forKey: .choices)
        planID = try values.decodeIfPresent(DayPlan.ID.self, forKey: .planID)
    }
}
