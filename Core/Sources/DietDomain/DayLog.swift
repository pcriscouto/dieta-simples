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

        public init(_ planned: Planned<MealSlot>, eaten: Eaten?) {
            self.planned = planned
            self.eaten = eaten
        }
    }

    public var waterMl = 0
    public var meals: [MealMark] = []
    /// As vitaminas tomadas.
    public var doses: [Planned<DoseSlot>] = []
    /// Opção trocada só neste dia: `Meal.ID` → posição.
    public var choices: [Meal.ID: Int] = [:]
    /// Cardápio trocado só neste dia.
    public var planID: DayPlan.ID?

    public init() {}

    public var eaten: [Eaten] { meals.compactMap(\.eaten) }

    /// Cada lugar tem no máximo uma marca: a nova entra no lugar da que havia.
    mutating func mark(_ planned: Planned<MealSlot>, as new: MealMark) {
        if let index = meals.firstIndex(where: { $0.planned == planned }) { meals[index] = new } else { meals.append(new) }
    }

    mutating func unmark(_ planned: Planned<MealSlot>) { meals.removeAll { $0.planned == planned } }
}
