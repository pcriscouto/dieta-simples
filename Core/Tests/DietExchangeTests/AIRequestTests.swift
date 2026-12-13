import DietDomain
import Foundation
import Testing

@testable import DietExchange

struct AIRequestTests {
    let today = CalendarDay(.now, calendar: .current)

    @Test(arguments: AIRequest.allCases) func requestIsComplete(request: AIRequest) {
        let text = request.text(for: .example)
        #expect(!text.contains("{{"))
        #expect(text.contains(DietFile.format))
    }

    @Test(arguments: AIRequest.allCases) func pastingTheRequestItselfIsNotADiet(request: AIRequest) {
        #expect { try DietImporter.read("\n" + request.text(for: .example)) } throws: { error in
            (error as? DietImporter.Failure)?.messages.first?.hasPrefix("Isto é o pedido") == true
        }
    }

    @Test func photoRequestListsTheFood() {
        #expect(
            AIRequest.photos(of: Diet.example.dishes).contains("- Frango com arroz: arroz, feijão, frango, salada e azeite"))
    }

    @Test func untouchedDietGoesAndComesBackTheSame() throws {
        let again = try DietImporter.read(DietExporter.json(.example))
        #expect(again.plans == Diet.example.plans)
        #expect(again.week == Diet.example.week)
    }

    /// O pedido "Ajustar a atual" leva a dieta como está no app, e não como foi importada.
    @Test func adjustCarriesEveryChangeMadeInTheApp() throws {
        var diary = Diary()
        diary.use(.example, today: today)
        diary.assignPlan("plan-1", to: .sunday, today: today)
        diary.prefer(option: 1, meal: Diet.example.plans[0].meals[2].id, plan: "plan-1", today: today)
        diary.removeVitamin(Diet.example.plans[0].vitamins[0])
        diary.addVitamin(name: "Magnésio", dose: "1 cápsula", with: .dinner)

        let diet = try #require(diary.diet)
        let text = AIRequest.adjust.text(for: diet)
        #expect(text.contains(DietExporter.json(diet)))
        let again = try DietImporter.read(DietExporter.json(diet))
        #expect(again.week[.sunday] == "plan-1")
        #expect(again.plans[0].meals[2].options[0].name == "Carne com batata-doce")
        #expect(!again.plans.flatMap(\.vitamins).contains { $0.slug == "creatina" })
        #expect(text.contains("- Magnésio, 1 cápsula, junto com: jantar"))
    }
}
