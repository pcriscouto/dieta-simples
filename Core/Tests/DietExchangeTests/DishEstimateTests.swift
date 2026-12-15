import DietDomain
import Foundation
import Testing

@testable import DietExchange

struct DishEstimateTests {
    private let bread = FoodPortion(name: "Pão da padaria", amount: Amount("2 fatias"), kcal: 200, proteinG: 8)

    private func item(_ food: String, _ quantity: Double, _ unit: String, kcal: Double = 999, proteinG: Double = 99) -> String {
        #"{"food":"\#(food)","quantity":\#(quantity),"unit":"\#(unit)","kcal":\#(kcal),"proteinG":\#(proteinG)}"#
    }

    private func answer(_ items: String..., name: String = "Teste") -> String {
        #"{"name":"\#(name)","items":[\#(items.joined(separator: ","))]}"#
    }

    @Test func theRequestListsTheFoodsTheAppKnows() {
        let free = FoodPortion(name: "Sal da casa", amount: Amount("a gosto"), kcal: 0, proteinG: 0)
        let text = DishEstimate.request(own: [bread, free])
        #expect(!text.contains("{{"))
        #expect(text.contains("- Pão da padaria: fatia\n"))
        #expect(text.contains("- Abacate: g\n"))
        #expect(!text.contains("Sal da casa"))
    }

    @Test func theCaloriesOfAKnownFoodComeFromTheApp() throws {
        let estimate = try DishEstimate(answer(item("abacate", 50, "g"), item("Pão da padaria", 1, "fatia")), own: [bread])
        #expect(estimate.dish.items.map(\.kcal) == [80, 100])
        #expect(estimate.dish.items.map(\.name) == ["Abacate", "Pão da padaria"])
        #expect(estimate.estimated.isEmpty)
        // Continua sendo o alimento da tabela: dá para ajustar como os outros.
        #expect(estimate.dish.items[0].amount == Amount(50, .grams))
    }

    @Test func anUnknownFoodOrMeasureKeepsTheEstimate() throws {
        let estimate = try DishEstimate(
            answer(item("coxinha", 120.5, "g", kcal: 340, proteinG: 12), item("Pão da padaria", 50, "g", kcal: 130, proteinG: 4)),
            own: [bread])
        #expect(estimate.dish.items.map(\.kcal) == [340, 130])
        #expect(estimate.dish.items[0].amount == Amount(120.5, .grams))
        #expect(estimate.estimated == ["Coxinha", "Pão da padaria"])
    }

    @Test func readsTheAnswerInsideACodeBlockAndNamesTheDish() throws {
        let estimate = try DishEstimate("```json\n" + answer(item("Abacate", 100, "g"), name: " ") + "\n```", own: [])
        #expect(estimate.dish.name == "Abacate")
    }

    @Test func saysWhatWasMissingWhenThereIsNoFood() {
        #expect(throws: DishEstimate.Failure.noFood("A foto está escura.")) { try DishEstimate("A foto está escura.\n", own: []) }
    }

    @Test func refusesWhatAMealCannotHave() {
        for broken in [
            "", "{}", answer(), answer(item("Abacate", 0, "g")), answer(item("Abacate", 90_000, "g")),
            answer(item("Coxinha", 100, "g", kcal: -1)), answer(item(" ", 100, "g")),
        ] {
            #expect(throws: DishEstimate.Failure.unreadable) { try DishEstimate(broken, own: []) }
        }
    }

    @Test func foodsAppearWhileTheAnswerArrives() {
        let whole = answer(item("abacate", 50, "g"), item("Coxinha", 100, "g", kcal: 280, proteinG: 10))
        var counts: [Int] = []
        for length in 0...whole.count {
            let foods = DishProgress.foods(in: String(whole.prefix(length)), own: [])
            if foods.count != counts.last { counts.append(foods.count) }
            // As calorias são as do app desde a primeira vez que aparecem.
            if let first = foods.first { #expect(first.kcal == 80) }
        }
        #expect(counts == [0, 1, 2])
    }

    @Test func splitsWhatWasWritten() {
        #expect(DishProgress.words(of: "1 quibe, 2 coxinhas e 1 mini pastel") == ["1 quibe", "2 coxinhas", "1 mini pastel"])
        #expect(DishProgress.words(of: "1,5 l de leite com Nescau") == ["1,5 l de leite", "Nescau"])
        #expect(DishProgress.words(of: " ").isEmpty)
    }
}
