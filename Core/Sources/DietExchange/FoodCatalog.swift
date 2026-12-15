import DietDomain
import Foundation

/// Os alimentos para montar um prato: os da dieta e os comuns.
///
/// Os comuns vêm da base USDA FoodData Central (SR Legacy, domínio público), por 100 g.
public enum FoodCatalog {
    private struct Entry: Decodable {
        var name: String
        var kcal: Double
        var proteinG: Double
        var carbsG: Double
        var fatG: Double
        var isLiquid: Bool?
        var serving: String?
        var servingG: Double?
        /// Uma porção comum, quando 100 g seria demais.
        var usualG: Double?

        /// Na medida caseira, quando há uma, e em gramas ou mililitros.
        var portions: [FoodPortion] {
            let base = FoodPortion(
                name: name, amount: Amount(100, isLiquid == true ? .milliliters : .grams), kcal: kcal, proteinG: proteinG,
                carbsG: carbsG, fatG: fatG)
            let whole = base.with(quantity: isLiquid == true ? 200 : usualG ?? 100)
            guard let serving, let servingG else { return [whole] }
            return [
                FoodPortion(name: name, amount: Amount(serving), kcal: kcal * servingG / 100, proteinG: proteinG * servingG / 100,
                    carbsG: carbsG * servingG / 100, fatG: fatG * servingG / 100),
                whole,
            ]
        }
    }

    private static let common = try! JSONDecoder().decode(
        [Entry].self, from: Data(Resource.text("alimentos", "json").utf8)
    ).map(\.portions)

    /// Os criados pela pessoa, do mais recente ao mais antigo, e os da dieta, em ordem alfabética, cada um na primeira
    /// quantidade em que aparece.
    public static func foods(of diet: Diet?, created: [CreatedFood] = []) -> [FoodPortion] {
        var seen = Set<String>()
        return created.map(\.food).filter { seen.insert($0.name.slug).inserted }
            + (diet?.plans ?? []).flatMap(\.meals).flatMap(\.options).flatMap(\.items)
            .filter { seen.insert($0.name.slug).inserted }
            .sorted { $0.name.slug < $1.name.slug }
    }

    /// Cada palavra buscada precisa começar uma palavra do nome. Os da pessoa vêm antes.
    public static func search(_ text: String, in own: [FoodPortion]) -> [FoodPortion] {
        guard !text.slug.isEmpty else { return own }
        let names = Set(own.map(\.name.slug))
        return (own + common.map { $0[0] }.filter { !names.contains($0.name.slug) }).filter { $0.name.matches(search: text) }
    }

    /// Todos os que o app conhece e sabe medir, cada um numa medida só: os da pessoa e, para o resto, os comuns.
    static func known(_ own: [FoodPortion]) -> [FoodPortion] {
        let own = own.filter { $0.amount.quantity != nil }
        let names = Set(own.map(\.name.slug))
        return own + common.compactMap(\.last).filter { !names.contains($0.name.slug) }
    }

    /// As porções conhecidas de um alimento comum, pelo nome.
    static func common(named slug: String) -> [FoodPortion] { common.first { $0[0].name.slug == slug } ?? [] }

    /// A mesma comida na outra medida, com cerca das mesmas calorias. `nil` quando só há uma.
    public static func otherMeasure(of food: FoodPortion) -> FoodPortion? {
        guard let portions = common.first(where: { $0[0].name == food.name }), portions.count > 1 else { return nil }
        let isWhole = food.amount.unit == portions[1].amount.unit
        guard isWhole || food.amount.unit == portions[0].amount.unit else { return nil }
        let other = portions[isWhole ? 0 : 1]
        guard let quantity = other.amount.quantity, other.kcal > 0 else { return nil }
        let step = isWhole ? 0.5 : 5
        return other.with(quantity: max((quantity * food.kcal / other.kcal / step).rounded() * step, step))
    }
}
