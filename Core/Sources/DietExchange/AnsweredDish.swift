import DietDomain
import Foundation

/// Um prato como o ChatGPT o descreve. Ele diz os alimentos e as quantidades; as calorias saem do app sempre que o
/// alimento é conhecido aqui.
struct AnsweredDish: Decodable {
    struct Item: Decodable {
        var food: String
        var quantity: Double
        var unit: String
        var kcal: Double
        var proteinG: Double
        var carbsG: Double?
        var fatG: Double?

        /// Números que uma refeição pode ter: acima disso a resposta está errada.
        var isPlausible: Bool {
            !food.allSatisfy(\.isWhitespace) && quantity > 0 && quantity <= 5000 && (0...6000).contains(kcal)
                && [proteinG, carbsG ?? 0, fatG ?? 0].allSatisfy((0...500).contains)
        }
    }
    var name: String?
    var items: [Item]
    /// Por que este prato, numa frase. Só nas opções.
    var why: String?

    /// - Returns: o prato e os alimentos que o app não conhece. `nil` quando os números não fazem sentido.
    func read(own: [FoodPortion]) -> (dish: MealOption, estimated: [String])? {
        guard !items.isEmpty, items.allSatisfy(\.isPlausible) else { return nil }
        let known = Dictionary(FoodCatalog.known(own).map { ($0.name.slug, $0) }) { first, _ in first }
        var estimated: [String] = []
        let portions = items.map { item in
            let amount = Amount("\(Format.number(item.quantity)) \(item.unit)").with(value: item.quantity)
            if let food = known[item.food.slug], food.amount.with(value: 1).unitText.slug == amount.with(value: 1).unitText.slug {
                var food = food.with(quantity: item.quantity)
                // Um alimento da pessoa pode não ter esses dois números.
                food.carbsG = food.carbsG ?? item.carbsG
                food.fatG = food.fatG ?? item.fatG
                return food
            }
            let name = item.food.trimmingCharacters(in: .whitespacesAndNewlines).uppercasedFirst
            estimated.append(name)
            return FoodPortion(name: name, amount: amount, kcal: item.kcal, proteinG: item.proteinG, carbsG: item.carbsG, fatG: item.fatG)
        }
        // Sem nome, o prato leva o dos primeiros alimentos.
        var draft = DishDraft()
        draft.name = String((name ?? "").prefix(60)).uppercasedFirst
        draft.foods = portions.map(DishDraft.Food.init)
        return (MealOption(name: draft.title, items: portions), estimated)
    }

    /// Os alimentos que o app conhece, cada um com a medida em que responder.
    static func foodList(own: [FoodPortion]) -> String {
        FoodCatalog.known(own).map { "- \($0.name): \($0.amount.with(value: 1).unitText)" }.joined(separator: "\n")
    }
}
