/// O que aconteceu num dia.
public struct DayLog: Codable, Equatable, Sendable {
    /// Guarda o prato e as calorias do momento: uma dieta nova não reescreve o passado.
    public struct Eaten: Codable, Equatable, Sendable {
        public var option: String
        public var kcal: Int

        public init(_ option: MealOption) {
            self.option = option.name
            kcal = option.kcal
        }
    }

    public var waterMl = 0
    /// `DayOverview.MealEntry.ID` → o que foi comido.
    public var eaten: [String: Eaten] = [:]
    /// `DayOverview.VitaminEntry.ID` das vitaminas tomadas.
    public var taken: Set<String> = []
    /// Opção trocada só neste dia: `Meal.ID` → posição.
    public var choices: [Meal.ID: Int] = [:]
    /// Cardápio trocado só neste dia.
    public var planID: DayPlan.ID?

    public init() {}
}
