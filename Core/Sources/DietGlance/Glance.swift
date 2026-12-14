import DietDomain

/// O que os widgets mostram: hoje e os próximos dias, já resolvidos. O app grava, a extensão lê.
///
/// A extensão desenha horas à frente sem o app aberto, então a refeição da vez vem calculada para o dia inteiro (`turns`).
public struct Glance: Codable, Equatable, Sendable {
    public struct Meal: Codable, Equatable, Identifiable, Sendable {
        public enum State: String, Codable, Sendable { case open, eaten, skipped }

        /// `DayOverview.MealEntry.ID`
        public var id: String
        public var name: String
        public var minutes: Int
        public var dish: String
        /// SF Symbols
        public var symbol: String
        /// Nome do arquivo na pasta dos widgets.
        public var photo: String?
        public var state: State
    }

    /// A partir de `from`, em minutos, a vez é de `meal`, uma posição em `meals`.
    public struct Turn: Codable, Equatable, Sendable {
        public var from: Int
        public var meal: Int
    }

    public struct Dose: Codable, Equatable, Identifiable, Sendable {
        /// `DayOverview.VitaminEntry.ID`
        public var id: String
        public var name: String
        public var isTaken: Bool
    }

    public struct DoseGroup: Codable, Equatable, Sendable {
        /// "Almoço"; `nil` fora das refeições.
        public var meal: String?
        public var minutes: Int
        public var doses: [Dose]
        public var isTaken: Bool { doses.allSatisfy(\.isTaken) }
    }

    public struct Day: Codable, Equatable, Sendable {
        /// `CalendarDay.key`
        public var key: String
        /// Vazia num dia sem cardápio.
        public var meals: [Meal]
        /// Em ordem. Vazia quando não falta nenhuma refeição.
        public var turns: [Turn]
        public var vitamins: [DoseGroup]
        public var waterMl: Int
        public var waterGoalMl: Int

        public var isComplete: Bool {
            turns.isEmpty && vitamins.allSatisfy(\.isTaken) && waterMl >= waterGoalMl
        }
    }

    /// O que acabou de ser marcado num widget, para ele confirmar por um instante.
    public struct Answer: Codable, Equatable, Sendable {
        /// Segundos desde 1970.
        public var time: Double
        /// `Meal.ID`
        public var meal: String?
        /// `DoseGroup.minutes`
        public var doses: Int?

        public init(time: Double, meal: String? = nil, doses: Int? = nil) {
            (self.time, self.meal, self.doses) = (time, meal, doses)
        }
    }

    /// A partir de hoje. Vazia sem dieta.
    public var days: [Day]
    public var answer: Answer?

    public init(days: [Day], answer: Answer? = nil) {
        self.days = days
        self.answer = answer
    }

    /// - Parameters:
    ///   - days: em ordem, a partir de hoje.
    ///   - symbol: o ícone de uma refeição sem foto.
    ///   - photo: o nome do arquivo com a foto do prato.
    public init(
        _ diary: Diary, days: [CalendarDay], answer: Answer? = nil, symbol: (DietDomain.Meal) -> String,
        photo: (MealOption) -> String?
    ) {
        self.answer = answer
        guard diary.diet != nil else {
            self.days = []
            return
        }
        self.days = days.map { day in
            guard let overview = diary.overview(of: day) else {
                return Day(
                    key: day.key, meals: [], turns: [], vitamins: [], waterMl: diary.waterMl(on: day),
                    waterGoalMl: DayPlan.defaultWaterMl)
            }
            return Day(
                key: day.key,
                meals: overview.meals.map {
                    Meal(
                        id: $0.id, name: $0.meal.name, minutes: $0.meal.minutes, dish: $0.optionName, symbol: symbol($0.meal),
                        photo: photo($0.dish), state: $0.isEaten ? .eaten : $0.isSkipped ? .skipped : .open)
                },
                turns: Self.turns(of: overview),
                vitamins: overview.vitaminGroups.map { group in
                    DoseGroup(
                        meal: group.isOutsideMeals ? nil : group.title, minutes: group.minutes,
                        doses: group.entries.map { Dose(id: $0.id, name: $0.vitamin.name, isTaken: $0.isTaken) })
                },
                waterMl: overview.waterMl, waterGoalMl: overview.plan.waterMl)
        }
    }

    /// A vez só muda quando uma refeição entra na antecedência dela.
    private static func turns(of overview: DayOverview) -> [Turn] {
        let moments = Set([0] + overview.meals.map { max($0.meal.minutes - DayOverview.lead, 0) }).sorted()
        var turns: [Turn] = []
        for minutes in moments {
            guard let next = overview.nextMeal(at: minutes), let meal = overview.meals.firstIndex(where: { $0.id == next.id }),
                meal != turns.last?.meal
            else { continue }
            turns.append(Turn(from: minutes, meal: meal))
        }
        return turns
    }
}
