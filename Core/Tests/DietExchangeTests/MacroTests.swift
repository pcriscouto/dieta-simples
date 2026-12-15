import DietDomain
import Foundation
import Testing

@testable import DietExchange

struct MacroTests {
    private func days() -> [CalendarDay] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return CalendarDay.days(0...1, from: Date(timeIntervalSince1970: 1_797_422_400), calendar: calendar)
    }

    /// Como o app gravava antes: sem carboidrato, gordura e metas.
    private func old(_ diary: Diary) throws -> Diary {
        func strip(_ value: Any) -> Any {
            if let object = value as? [String: Any] {
                return object.filter { !["carbsG", "fatG", "macroGoals"].contains($0.key) }.mapValues(strip)
            }
            return (value as? [Any])?.map(strip) ?? value
        }
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(diary))
        return try JSONDecoder().decode(Diary.self, from: JSONSerialization.data(withJSONObject: strip(json)))
    }

    @Test func anOldDiaryRecoversTheMacrosFromTheOriginalDiet() throws {
        let today = days()[0]
        var diary = Diary()
        diary.use(.example, today: today)
        diary.toggleMeal(try #require(diary.overview(of: today)).meals[2], on: today)
        var read = try old(diary)
        #expect(read.hasUnknownMacros && read.overview(of: today)?.macrosEaten.isComplete == false)
        MacroFiller.fill(&read)
        // Idêntico, até o que volta para a IA.
        #expect(read == diary)
        #expect(read.overview(of: today)?.macrosEaten.isComplete == true)
    }

    @Test func fillsOnlyWhatIsTheSameFood() {
        func filled(_ food: FoodPortion) -> FoodPortion {
            var diary = Diary()
            diary.remember(food)
            MacroFiller.fill(&diary)
            return diary.createdFoods[0].food
        }
        let avocado = filled(FoodPortion(name: "abacate", amount: Amount("50 g"), kcal: 80, proteinG: 1))
        #expect(abs((avocado.fatG ?? 0) - 7.33) < 0.01)
        // Mesmo nome, outras calorias: não é o da tabela.
        #expect(filled(FoodPortion(name: "Abacate", amount: Amount("50 g"), kcal: 200, proteinG: 1)).fatG == nil)
    }

    @Test func goalsComeFromTheDietOrFromItsUsualDishes() throws {
        var plan = Diet.example.plans[0]
        let usual = plan.macros(on: .monday)
        plan.macroGoals = MacroGoals(proteinG: 160)
        let goals = plan.macroGoals(on: .monday)
        #expect(goals.proteinG == 160 && goals.carbsG == usual.carbsG && goals.fatG == usual.fatG)
    }

    @Test func aTotalWithUnknownFoodsIsAMinimum() {
        let foods = [
            FoodPortion(name: "Arroz", amount: Amount("100 g"), kcal: 130, proteinG: 3, carbsG: 28, fatG: 0),
            FoodPortion(name: "Coxinha", amount: Amount("1 unidade"), kcal: 280, proteinG: 10),
            FoodPortion(name: "Sal", amount: Amount("a gosto"), kcal: 0, proteinG: 0),
        ]
        #expect(Macros(foods).unknown == ["Coxinha"] && Macros(foods).text == "13 g de proteína")
        #expect(Macros([foods[0], foods[2]]).text == "3 g de proteína, 28 g de carboidrato e 0 g de gordura")
    }
}
