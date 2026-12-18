import Foundation

/// Uma refeição sendo criada ou mudada. Pode estar incompleta; só vira `Meal` quando não há `problem`.
public struct MealDraft: Equatable, Identifiable, Sendable {
    public let id: Meal.ID
    public let isNew: Bool
    public private(set) var type: MealType
    public var name: String
    public var minutes: Int
    public var dishes: [DishDraft]
    /// Os dias da semana em que a refeição vale, dentro dos dias do cardápio.
    public var days: Set<Weekday>
    /// O prato que aparece primeiro em Hoje. Sem ele, o primeiro da lista.
    public private(set) var preferred: DishDraft.ID?

    public init(_ meal: Meal) {
        id = meal.id
        isNew = false
        type = meal.type
        name = meal.name
        minutes = meal.minutes
        days = meal.days
        dishes = meal.options.map(DishDraft.init)
        preferred = dishes[meal.preferredIndex].id
    }

    /// Uma refeição nova, já com o tipo que falta no cardápio.
    public init(newIn plan: DayPlan) {
        let type = Self.missingTypes(in: plan).first ?? .custom
        id = "manual-\(UUID().uuidString)"
        isNew = true
        self.type = type
        name = type.title
        minutes = type.usualMinutes
        days = .everyDay
        dishes = []
        preferred = nil
    }

    /// Na ordem do dia.
    public static func missingTypes(in plan: DayPlan) -> [MealType] {
        MealType.allCases.filter { type in type != .custom && !plan.meals.contains { $0.type == type } }
    }

    /// Escolhe o tipo, com o nome e o horário de costume dele.
    public mutating func use(_ type: MealType) {
        self.type = type
        name = type.title
        minutes = type.usualMinutes
    }

    public func isPreferred(_ dish: DishDraft) -> Bool { (dishes.contains { $0.id == preferred } ? preferred : dishes.first?.id) == dish.id }

    public mutating func prefer(_ dish: DishDraft.ID) {
        if dishes.contains(where: { $0.id == dish }) { preferred = dish }
    }

    public mutating func toggle(_ day: Weekday) {
        if days.contains(day) { days.remove(day) } else { days.insert(day) }
    }

    public enum Problem: Equatable, Sendable {
        case noDays
        case noDishes
        case emptyDish(String)
        case timeTaken(by: String)
    }

    public func problem(in plan: DayPlan) -> Problem? {
        if days.isEmpty { return .noDays }
        if dishes.isEmpty { return .noDishes }
        if let empty = dishes.first(where: { $0.foods.isEmpty }) { return .emptyDish(empty.title) }
        return plan.meals.first { $0.id != id && $0.minutes == minutes && !$0.days.isDisjoint(with: days) }
            .map { .timeTaken(by: $0.name) }
    }

    /// `nil` enquanto faltar um prato.
    public var meal: Meal? {
        let options = dishes.compactMap(\.option)
        guard !options.isEmpty, options.count == dishes.count else { return nil }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return Meal(
            id: id, type: type, name: clean.isEmpty ? type.title : clean, minutes: minutes, days: days, options: options,
            preferredIndex: dishes.firstIndex { $0.id == preferred } ?? 0)
    }
}

/// Um prato sendo criado ou mudado.
public struct DishDraft: Equatable, Identifiable, Sendable {
    public struct Food: Equatable, Identifiable, Sendable {
        public let id = UUID()
        public var portion: FoodPortion

        public init(_ portion: FoodPortion) { self.portion = portion }
    }

    public let id = UUID()
    /// O prato de que este partiu.
    public let original: MealOption?
    public var name: String
    public var foods: [Food]

    public init() { (original, name, foods) = (nil, "", []) }
    public init(_ option: MealOption) { (original, name, foods) = (option, option.name, option.items.map(Food.init)) }

    /// Sem nome escrito, o dos dois primeiros alimentos.
    public var title: String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.isEmpty else { return clean }
        let foods = foods.prefix(2).map(\.portion.name.lowercasedFirst).joinedInPortuguese
        return foods.isEmpty ? "Prato novo" : foods.uppercasedFirst
    }

    public var isBlank: Bool { foods.isEmpty && name.allSatisfy(\.isWhitespace) }

    public var option: MealOption? {
        foods.isEmpty ? nil : MealOption(name: title, items: foods.map(\.portion), imageURL: original?.imageURL)
    }

    public func contains(_ food: String) -> Bool { foods.contains { $0.portion.name.slug == food.slug } }
}
