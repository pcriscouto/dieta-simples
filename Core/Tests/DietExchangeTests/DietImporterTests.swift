import DietDomain
import Foundation
import Testing

@testable import DietExchange

struct DietImporterTests {
    @Test func exampleMatchesTheApprovedMockup() {
        let diet = Diet.example
        #expect(diet.plans.map(\.name) == ["Treino de manhã", "Treino à tarde", "Descanso"])
        #expect(diet.plans.map { $0.kcalGoal(on: .monday) } == [1810, 1770, 1610])
        #expect(Int(diet.plans[0].macros(on: .monday).proteinG.rounded()) == 150)
        #expect(diet.days(of: "plan-1") == [.monday, .wednesday, .saturday])
        #expect(diet.days(of: "plan-3") == [.thursday, .sunday])
        #expect(diet.dishes.count == 9)
        let breakfast = diet.plans[0].meals[1].options[0].summary.replacing("\u{00A0}", with: " ")
        #expect(breakfast == "3 ovos, 2 fatias de pão integral e 1 banana")
    }

    @Test func readsTheNoPiqueFileInsideAConversation() throws {
        let url = try #require(Bundle.module.url(forResource: "no-pique-v2", withExtension: "json"))
        let json = try String(contentsOf: url, encoding: .utf8)
        let diet = try DietImporter.read("Claro { aqui está {sua dieta}:\n```json\n\(json)\n```\nBom apetite :}")
        #expect(diet.plans.count == 1)
        #expect(diet.days(of: diet.plans[0].id) == Weekday.allCases)
        // Jantar da semana e do fim de semana são refeições diferentes.
        #expect(diet.plans[0].meals(on: .monday).last?.name == "Jantar")
        #expect(diet.plans[0].meals(on: .sunday).last?.name == "Jantar livre")
        #expect(diet.plans[0].kcalGoal(on: .monday) == 1700)
        #expect(diet.plans[0].vitamins.map(\.dose).contains("2.000 UI"))
    }

    @Test func theConversationMayNameTheFormatFirst() throws {
        #expect(try DietImporter.read("Segue no formato liferoutine.diet:\n" + sample()).plans.count == 1)
        #expect(try DietImporter.read("Segue em \"liferoutine.diet\":\n" + sample() + "\nÉ liferoutine.diet.").plans.count == 1)
    }

    @Test func acceptsCurlyQuotes() throws {
        #expect(try DietImporter.read(sample().replacing("\"", with: "”")).plans.count == 1)
    }

    @Test(arguments: [
        ("oi", "Não encontrei", false),
        (String(sample().dropLast(3)), "cortado", true),
        (sample().replacing("[1,2]", with: "[1,2],"), "cortado", true),
        ("{\"format\":\"liferoutine.diet\",\"version\":9}", "versão 9", true),
        ("{\"format\":\"liferoutine.diet\",\"version\":4,\"plans\":[]}", "não tem refeições", true),
        (sample(food: "sumiu"), "não está na lista", true),
        (sample(unit: "milliliters"), "não dá para calcular", true),
        (sample(time: "25:00"), "inválido", true),
        (sample(days: "[1,9]"), "Valor inválido", true),
        (sample().replacing("\"kcal\":143,", with: "\"kcal\":1e300,"), "impossíveis", true),
        (sample().replacing("\"days\":[1,2],", with: "\"days\":[1,2],\"targets\":{\"kcal\":1e300},"), "meta de calorias", true),
        (sample().replacing("\"kcal\":143,", with: ""), "Falta o campo \"kcal\"", true),
    ])
    func explainsWhatIsWrong(text: String, expected: String, isFixable: Bool) {
        #expect { try DietImporter.read(text) } throws: { error in
            guard let failure = error as? DietImporter.Failure else { return false }
            return failure.isFixable == isFixable && failure.messages.contains { $0.contains(expected) }
        }
    }

    @Test func reportsEveryProblemAtOnce() {
        #expect { try DietImporter.read(sample(food: "sumiu", time: "8h")) } throws: { error in
            (error as? DietImporter.Failure)?.messages.count == 2
        }
    }

    @Test func rejectsADayInTwoPlans() throws {
        var root = try JSONSerialization.jsonObject(with: Data(sample().utf8)) as! [String: Any]
        let plan = (root["plans"] as! [Any])[0]
        root["plans"] = [plan, plan]
        let text = String(decoding: try JSONSerialization.data(withJSONObject: root), as: UTF8.self)
        #expect { try DietImporter.read(text) } throws: { error in
            (error as? DietImporter.Failure)?.messages.first?.contains("Segunda está em dois cardápios") == true
        }
    }

    @Test(arguments: [
        (2.0, "1 colher de sopa", "2 colheres de sopa"), (1.5, "1 unidade média", "1,5 unidades médias"),
        (1, "1 fatia (25 g)", "1 fatia"), (2, "2 castanhas", "4 castanhas"), (2, nil, "2 porções"),
        (1, "1.500 ml", "1.500 ml"), (2, "1.5 fatias", "3 fatias"),
        (0.5, "1 pão", "0,5 pão"), (3, "1 pão", "3 pães"),
    ])
    func writesHomeMeasures(quantity: Double, description: String?, expected: String) {
        #expect(Measure.serving(quantity, description).text == expected)
    }
}

func sample(food: String = "ovo", unit: String = "grams", time: String = "08:00", days: String = "[1,2]") -> String {
    """
    {"format":"liferoutine.diet","version":4,
     "foods":[{"key":"ovo","name":"Ovo","basis":"per100g","kcal":143,"proteinG":13,"carbsG":1,"fatG":9}],
     "plans":[{"plan":{"name":"Treino às 7h"},"days":\(days),"meals":[
       {"key":"cafe","type":"breakfast","time":"\(time)","days":"daily",
        "options":[{"name":"Ovos","items":[{"food":"\(food)","quantity":100,"unit":"\(unit)"}]}]}]}]}
    """
}
