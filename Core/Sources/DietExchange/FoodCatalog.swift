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
        var isLiquid: Bool?
        var serving: String?
        var servingG: Double?
        /// Uma porção comum, quando 100 g seria demais.
        var usualG: Double?

        /// Na medida caseira, quando há uma, e em gramas ou mililitros.
        var portions: [FoodPortion] {
            let base = FoodPortion(
                name: name, amount: isLiquid == true ? "100 ml" : "100 g", kcal: kcal, proteinG: proteinG)
            let whole = base.with(quantity: isLiquid == true ? 200 : usualG ?? 100)
            guard let serving, let servingG else { return [whole] }
            return [
                FoodPortion(name: name, amount: serving, kcal: kcal * servingG / 100, proteinG: proteinG * servingG / 100),
                whole,
            ]
        }
    }

    private static let common = try! JSONDecoder().decode(
        [Entry].self, from: Data(Resource.text("alimentos", "json").utf8)
    ).map(\.portions)

    /// Os alimentos da dieta, cada um na primeira quantidade em que aparece, em ordem alfabética.
    public static func foods(of diet: Diet?) -> [FoodPortion] {
        var seen = Set<String>()
        return (diet?.plans ?? []).flatMap(\.meals).flatMap(\.options).flatMap(\.items)
            .filter { seen.insert($0.name.slug).inserted }
            .sorted { $0.name.slug < $1.name.slug }
    }

    /// Cada palavra buscada precisa começar uma palavra do nome. Os da dieta vêm antes.
    public static func search(_ text: String, in own: [FoodPortion]) -> [FoodPortion] {
        let words = text.slug.split(separator: "-")
        guard !words.isEmpty else { return own }
        let names = Set(own.map(\.name.slug))
        return (own + common.map { $0[0] }.filter { !names.contains($0.name.slug) }).filter { food in
            let name = food.name.slug.split(separator: "-")
            return words.allSatisfy { word in name.contains { $0.hasPrefix(word) } }
        }
    }

    /// A mesma comida na outra medida, com cerca das mesmas calorias. `nil` quando só há uma.
    public static func otherMeasure(of food: FoodPortion) -> FoodPortion? {
        guard let portions = common.first(where: { $0[0].name == food.name }), portions.count > 1 else { return nil }
        let isWhole = food.unit == portions[1].unit
        guard isWhole || food.unit == portions[0].unit || food.unit == portions[0].unit.plural else { return nil }
        let other = portions[isWhole ? 0 : 1]
        guard let quantity = other.quantity, other.kcal > 0 else { return nil }
        let step = isWhole ? 0.5 : 5
        return other.with(quantity: max((quantity * food.kcal / other.kcal / step).rounded() * step, step))
    }
}
