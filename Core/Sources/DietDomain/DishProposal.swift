/// A comparação que a pessoa viu. Uma mudança no prato ou no dia invalida a confirmação.
public struct DishProposal: Equatable, Sendable {
    public enum Action: String, Sendable, CaseIterable {
        case once = "Trocar só hoje"
        case add = "Adicionar às opções"
        case usual = "Tornar o prato de sempre"
    }

    public let place: OptionIdea.Place
    public let day: CalendarDay
    public let plan: String
    public let meal: Meal
    public let dish: MealOption
    public let current: MealOption
    public let open: Bool
    public let planned: Int?

    public init?(_ diary: Diary, place: OptionIdea.Place, dish: MealOption, today: CalendarDay) {
        guard let plan = diary.diet?.plan(place.plan), let meal = plan.meals.first(where: { $0.id == place.meal }) else { return nil }
        self.place = place
        self.plan = plan.name
        self.meal = meal
        self.dish = dish
        day = today
        let overview = diary.overview(of: today)
        let entry = overview?.plan.id == plan.id ? overview?.meals.first { $0.meal.id == meal.id && !$0.isSettled } : nil
        open = entry != nil
        current = entry?.option ?? meal.options[meal.preferredIndex]
        // Consumo já marcado, inclusive extras, mais os pratos ainda em aberto.
        planned = open ? overview.map { $0.kcalEaten + $0.meals.filter { !$0.isSettled }.reduce(0) { $0 + $1.option.kcal } } : nil
    }

    public var actions: [Action] {
        let existing = meal.options.first { $0.slug == dish.slug }
        var actions: [Action] = []
        if open && current != dish { actions.append(.once) }
        if existing == nil { actions.append(.add) }
        if (existing == nil || existing == dish) && meal.options[meal.preferredIndex] != dish { actions.append(.usual) }
        return actions
    }
}
