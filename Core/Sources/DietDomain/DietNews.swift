/// O que uma dieta tem que a outra não tinha.
public struct DietNews: Equatable, Sendable {
    public struct Dish: Equatable, Sendable {
        public let plan: String
        public let meal: Meal
        public let dish: MealOption
    }

    /// Os pratos de sempre que são novos, uma vez cada.
    public let dishes: [Dish]

    public init(_ new: Diet, since old: Diet) {
        var seen = Set(old.dishes.map(\.slug))
        dishes = new.plans.flatMap { plan in
            plan.meals.compactMap { meal in
                let dish = meal.options[meal.preferredIndex]
                return seen.insert(dish.slug).inserted ? Dish(plan: plan.name, meal: meal, dish: dish) : nil
            }
        }
    }
}
