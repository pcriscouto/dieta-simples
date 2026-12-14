import DietDomain
import Testing

@testable import DietExchange

struct FoodCatalogTests {
    let own = FoodCatalog.foods(of: .example)

    @Test func everyCommonFoodIsUsable() {
        let letters = "abcdefghijklmnopqrstuvwxyz".flatMap { FoodCatalog.search(String($0), in: []) }
        #expect(Set(letters.map(\.name)).count > 150)
        for food in letters {
            #expect((food.amount.quantity ?? 0) > 0 && food.kcal >= 0 && food.stepped(up: true) != food)
        }
    }

    @Test func searchIgnoresAccentsAndPutsTheDietFirst() {
        #expect(FoodCatalog.search("", in: own) == own)
        #expect(FoodCatalog.search("brocolis", in: own).contains { $0.name == "Brócolis cozido" })
        #expect(FoodCatalog.search("pao int", in: own).first == own.first { $0.name == "Pão integral" })
        #expect(FoodCatalog.search("pão integral", in: own).count { $0.name == "Pão integral" } == 1)
        #expect(FoodCatalog.search("xyz", in: own).isEmpty)
    }

    @Test func changesTheMeasureKeepingTheCalories() throws {
        let egg = try #require(FoodCatalog.search("ovo cozido", in: []).first).with(quantity: 2)
        let grams = try #require(FoodCatalog.otherMeasure(of: egg))
        #expect(egg.amount.text == "2 ovos" && grams.amount.text == "100 g")
        #expect(FoodCatalog.otherMeasure(of: grams)?.amount.text == "2 ovos")
        #expect(FoodCatalog.otherMeasure(of: FoodPortion(name: "Nada", amount: Amount("1 g"), kcal: 1, proteinG: 0)) == nil)
    }
}
