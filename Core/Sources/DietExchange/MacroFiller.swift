import DietDomain
import Foundation

/// Descobre o carboidrato e a gordura dos alimentos guardados antes de o app usar esses números.
///
/// O documento original da dieta quase sempre os traz. Para o resto, vale a tabela do app, se o alimento tiver o mesmo nome
/// e as mesmas calorias.
public enum MacroFiller {
    public static func fill(_ diary: inout Diary) {
        guard diary.hasUnknownMacros else { return }
        let originals = [diary.diet, diary.previousDiet].compactMap { $0.flatMap(original) }
        let foods = originals.flatMap(\.plans).flatMap(\.meals).flatMap(\.options).flatMap(\.items) + diary.createdFoods.map(\.food)
        let known = Dictionary(grouping: foods.filter { $0.carbsG != nil && $0.fatG != nil }, by: \.name.slug)
        let goals = diary.diet.flatMap(original)?.plans.compactMap { plan in plan.macroGoals.map { (plan.id, $0) } } ?? []
        diary.complete(goals: Dictionary(goals) { first, _ in first }) { food in
            let slug = food.name.slug
            let same = (known[slug] ?? []) + FoodCatalog.common(named: slug)
            // A porção idêntica vem antes, para a conta não mudar nem na última casa.
            let exact = same.first { $0.amount == food.amount && $0.kcal == food.kcal && $0.proteinG == food.proteinG }
            return exact ?? same.lazy.compactMap { scaled($0, to: food) }.first ?? food
        }
    }

    private static func original(_ diet: Diet) -> Diet? {
        guard let file = try? JSONDecoder().decode(DietFile.self, from: Data(diet.source.utf8)) else { return nil }
        var builder = DietBuilder(file: file)
        return builder.build(source: diet.source)
    }

    /// `nil` quando o nome é igual, mas a comida é outra.
    private static func scaled(_ known: FoodPortion, to food: FoodPortion) -> FoodPortion? {
        let unit = { (food: FoodPortion) in food.amount.with(value: 1).unitText.slug }
        let factor: Double? =
            if let quantity = food.amount.quantity, let base = known.amount.quantity, base > 0, unit(food) == unit(known) {
                quantity / base
            } else if known.kcal > 0 { food.kcal / known.kcal } else { nil }
        guard let factor, abs(known.kcal * factor - food.kcal) <= max(3, food.kcal * 0.05),
            abs(known.proteinG * factor - food.proteinG) <= max(0.6, food.proteinG * 0.08)
        else { return nil }
        var filled = food
        filled.carbsG = known.carbsG.map { $0 * factor }
        filled.fatG = known.fatG.map { $0 * factor }
        return filled
    }
}
