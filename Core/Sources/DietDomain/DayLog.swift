/// O que aconteceu num dia.
public struct DayLog: Codable, Equatable, Sendable {
    /// Guarda o prato inteiro do momento: uma dieta nova não reescreve o passado.
    public struct Eaten: Codable, Equatable, Sendable {
        /// Sem alimentos nas marcas feitas até a versão 2 do arquivo, que só guardavam o nome e as calorias.
        public var dish: MealOption
        public var kcal: Int
        /// Outra coisa no lugar do prato da dieta.
        public var isOther: Bool

        public init(_ dish: MealOption, kcal: Int? = nil, isOther: Bool = false) {
            self.dish = dish
            self.kcal = kcal ?? dish.kcal
            self.isOther = isOther
        }
    }

    /// Uma refeição decidida: comida ou pulada.
    public struct MealMark: Codable, Equatable, Sendable {
        public var planned: Planned<MealSlot>
        /// `nil` quando foi pulada.
        public var eaten: Eaten?
        /// A hora em que foi comida. `nil` quando não se sabe: nos arquivos antigos e num dia corrigido depois.
        public var minutes: Int?

        public init(_ planned: Planned<MealSlot>, eaten: Eaten?, at minutes: Int? = nil) {
            self.planned = planned
            self.eaten = eaten
            self.minutes = minutes
        }
    }

    public var waterMl = 0
    public var meals: [MealMark] = []
    /// As vitaminas tomadas.
    public var doses: [Planned<DoseSlot>] = []
    /// Opção trocada só neste dia: `Meal.ID` → posição.
    public var choices: [Meal.ID: Int] = [:]
    /// Pratos avulsos da Conversa, sem alterar a lista permanente de opções.
    struct Special: Codable, Equatable, Sendable {
        let plan: DayPlan.ID
        var dish: MealOption
    }
    var specials: [Meal.ID: Special]?

    mutating func setSpecial(_ special: Special?, for meal: Meal.ID) {
        var values = specials ?? [:]
        values[meal] = special
        specials = values.isEmpty ? nil : values
    }

    /// Porção diferente de uma só, neste dia: `Meal.ID` → quanto. `nil` nos arquivos de antes e enquanto não há nenhuma.
    private var portionsByMeal: [Meal.ID: Double]?

    public var portions: [Meal.ID: Double] {
        get { portionsByMeal ?? [:] }
        set { portionsByMeal = newValue.isEmpty ? nil : newValue }
    }

    /// Cardápio trocado só neste dia.
    public var planID: DayPlan.ID?
    /// `nil` nos arquivos de antes das comidas fora do plano, e enquanto não há nenhuma.
    private var added: [Extra]?

    public init() {}

    /// Comidas fora do plano.
    public var extras: [Extra] {
        get { added ?? [] }
        set { added = newValue.isEmpty ? nil : newValue }
    }

    public var eaten: [Eaten] { meals.compactMap(\.eaten) }

    /// Cada lugar tem no máximo uma marca: a nova entra no lugar da que havia.
    mutating func mark(_ planned: Planned<MealSlot>, as new: MealMark) {
        if let index = meals.firstIndex(where: { $0.planned == planned }) { meals[index] = new } else { meals.append(new) }
    }

    mutating func unmark(_ planned: Planned<MealSlot>) { meals.removeAll { $0.planned == planned } }
}
