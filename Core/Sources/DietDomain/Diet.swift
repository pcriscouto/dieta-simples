import Foundation

/// A dieta em uso: os cardápios (um por tipo de dia) e qual deles vale em cada dia da semana.
public struct Diet: Codable, Equatable, Sendable {
    public var plans: [DayPlan]
    /// Um dia ausente está sem cardápio.
    public var week: [Weekday: DayPlan.ID]
    /// O documento importado, como veio. Só a camada de troca (`DietExchange`) sabe lê-lo. Vazio nas versões antigas.
    public var source: String

    public init(plans: [DayPlan], week: [Weekday: DayPlan.ID], source: String) {
        self.plans = plans
        self.week = week
        self.source = source
    }

    public func plan(_ id: DayPlan.ID?) -> DayPlan? { plans.first { $0.id == id } }

    public func days(of plan: DayPlan.ID) -> [Weekday] { Weekday.allCases.filter { week[$0] == plan } }

    public var daysWithoutPlan: [Weekday] { Weekday.allCases.filter { week[$0] == nil } }

    /// Opções distintas pelo nome, na ordem em que aparecem.
    public var dishes: [MealOption] {
        var seen = Set<String>()
        return plans.flatMap(\.meals).flatMap(\.options).filter { seen.insert($0.slug).inserted }
    }

    /// As adicionadas à mão, uma vez cada. Um cardápio que já trazia a mesma vitamina não tem a cópia dela.
    public var manualVitamins: [Vitamin] {
        var seen = Set<String>()
        return plans.flatMap(\.vitamins).filter { $0.isManual && seen.insert($0.id).inserted }
    }

    /// Quando uma vitamina pode ser tomada: com uma das refeições da dieta.
    public struct VitaminTime: Equatable, Sendable {
        public let title: String
        public let moment: Vitamin.Moment
    }

    /// As refeições de todos os cardápios, uma vez cada, na ordem do dia. As que só têm nome, como o pré-treino, valem pelo
    /// horário: nos cardápios sem elas, a vitamina fica fora das refeições.
    public var vitaminTimes: [VitaminTime] {
        var seen = Set<String>()
        let meals = plans.flatMap(\.meals).sorted { $0.minutes < $1.minutes }.filter { seen.insert(MealSlot($0).text).inserted }
        // Dois lanches com o mesmo nome só se distinguem pelo horário.
        let repeated = Dictionary(grouping: meals, by: \.name).filter { $1.count > 1 }
        return meals.map { meal in
            let title = repeated[meal.name] == nil ? meal.name : "\(meal.name), \(Format.time(meal.minutes))"
            return VitaminTime(title: title, moment: meal.type == .custom ? .time(meal.minutes) : .meal(meal.type))
        }
    }

    /// Quantas vitaminas diferentes há, sem contar as doses.
    /// Uma de cada, de todos os cardápios.
    public var allVitamins: [Vitamin] {
        var seen = Set<String>()
        return plans.flatMap(\.vitamins).filter { seen.insert($0.slug).inserted }
    }

    public var vitaminCount: Int { Set(plans.flatMap(\.vitamins).map(\.slug)).count }
}
