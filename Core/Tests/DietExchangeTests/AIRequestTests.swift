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

    /// A IA copia o exemplo: ele precisa ser válido e trazer a sobremesa à parte.
    @Test func exampleInTheRequestKeepsDessertApart() throws {
        let line = try #require(Resource.text("pedido").split(separator: "\n").first { $0.hasPrefix("{\"format\"") })
        let meals = try DietImporter.read(String(line)).plans[0].meals
        #expect(meals.map(\.name) == ["Café da manhã", "Almoço", "Sobremesa"])
    }

    @Test(arguments: [1, 2, 5, 6, 9]) func photoRequestFitsOneImage(count: Int) {
        let dishes = Array(Diet.example.dishes.prefix(count))
        let text = AIRequest.photos(of: dishes)
        #expect(!text.contains("{{"))
        let included = min(count, PhotoGrid.capacity)
        for (index, dish) in dishes.enumerated() {
            let line = (count > 1 ? "\n\(index + 1). " : "\n") + dish.name + ": "
            #expect(text.contains(line) == (index < included))
        }
        #expect(text.contains("vazia") == (count > 1 && included < PhotoGrid.capacity))
    }

    @Test func photoRequestListsTheFood() throws {
        let dish = try #require(Diet.example.dishes.first { $0.name == "Frango com arroz" })
        #expect(AIRequest.photos(of: [dish]).hasSuffix("\nFrango com arroz: arroz, feijão, frango, salada e azeite"))
    }

    @Test func untouchedDietGoesAndComesBackTheSame() throws {
        let again = try DietImporter.read(DietExporter.json(.example))
        #expect(again.plans == Diet.example.plans)
        #expect(again.week == Diet.example.week)
    }

    @Test func adjustCarriesTheWaterGoal() throws {
        var diary = Diary()
        diary.use(.example, today: today)
        diary.setWaterGoal(2750, plan: "plan-1", today: today)
        let again = try DietImporter.read(DietExporter.json(try #require(diary.diet)))
        #expect(again.plans[0].waterMl == 2750 && again.plans[1].waterMl == Diet.example.plans[1].waterMl)
    }

    /// O pedido "Ajustar a atual" leva a dieta como está no app, e não como foi importada.
    @Test func adjustCarriesEveryChangeMadeInTheApp() throws {
        var diary = Diary()
        diary.use(.example, today: today)
        diary.assignPlan("plan-1", to: .sunday, today: today)
        diary.prefer(option: 1, meal: Diet.example.plans[0].meals[2].id, plan: "plan-1", today: today)
        diary.removeVitamin(Diet.example.plans[0].vitamins[0], today: today)
        diary.addVitamin(name: "Magnésio", dose: "1 cápsula", with: .dinner, today: today)

        let diet = try #require(diary.diet)
        let text = AIRequest.adjust.text(for: diet)
        #expect(text.contains(DietExporter.json(diet)))
        let again = try DietImporter.read(DietExporter.json(diet))
        #expect(again.week[.sunday] == "plan-1")
        #expect(again.plans[0].meals[2].options[0].name == "Carne com batata-doce")
        #expect(!again.plans.flatMap(\.vitamins).contains { $0.slug == "creatina" })
        #expect(text.contains("- Magnésio, 1 cápsula, junto com: jantar"))
    }

    /// O que foi mudado à mão volta igual pela IA, e o resto fica como veio.
    @Test func adjustCarriesEditedMeals() throws {
        var diary = Diary()
        diary.use(.example, today: today)
        let plan = Diet.example.plans[0]

        var lunch = MealDraft(plan.meals[2])
        lunch.minutes += 30
        lunch.dishes[0].foods[0].portion = lunch.dishes[0].foods[0].portion.with(quantity: 200)
        let cheese = try #require(FoodCatalog.search("queijo mus", in: []).first ?? FoodCatalog.search("queijo", in: []).first)
        lunch.dishes[0].foods.append(.init(cheese))
        lunch.dishes.append(DishDraft(plan.meals[0].options[0]))
        diary.save(try #require(lunch.meal), in: plan.id, today: today)

        var snack = MealDraft(newIn: plan)
        snack.name = "Lanche extra"
        snack.minutes = 22 * 60 + 45
        snack.dishes = [DishDraft(plan.meals[1].options[0])]
        diary.save(try #require(snack.meal), in: plan.id, today: today)
        diary.remove(plan.meals[0].id, from: plan.id, today: today)

        let diet = try #require(diary.diet)
        let again = try DietImporter.read(DietExporter.json(diet))
        let (sent, read) = (diet.plans[0], again.plans[0])
        #expect(read.meals.map(\.name) == sent.meals.map(\.name))
        #expect(read.meals.map(\.minutes) == sent.meals.map(\.minutes))
        for (a, b) in zip(sent.meals.flatMap(\.options), read.meals.flatMap(\.options)) {
            #expect(a.name == b.name && a.kcal == b.kcal)
            #expect(a.items.map(\.text) == b.items.map(\.text))
        }
        #expect(read.vitamins.map(\.moment) == sent.vitamins.map(\.moment))
        #expect(Array(again.plans.dropFirst()) == Array(Diet.example.plans.dropFirst()))
        // Só o queijo é novo: o arroz em outra quantidade continua sendo o mesmo alimento.
        let foods = { (text: String) in try JSONDecoder().decode(DietFile.self, from: Data(text.utf8)).foods?.count ?? 0 }
        #expect(try foods(again.source) == foods(Diet.example.source) + 1)
    }

    @Test func photoPromptNamesEveryCell() {
        #expect(PhotoPrompt.concepts(["eggs", "crepe", "oatmeal"]).dropFirst(2) == ["1. eggs", "2. crepe", "3. oatmeal", "4. eggs"])
        // O estilo de foto de revista vai em todo pedido, curto.
        #expect(PhotoPrompt.concepts(["eggs"]).contains(PhotoPrompt.style) && PhotoPrompt.style.count < 160)
        #expect(PhotoPrompt.concepts(["eggs"]).last == "eggs")
        #expect(PhotoPrompt.fallback(MealOption(name: "Iogurte com Canela", items: [])) == "Iogurte com cinnamon")
        // O gerador não conhece o prato brasileiro: vai junto o que ele é.
        #expect(PhotoPrompt.fallback(MealOption(name: "Escondidinho de carne moída", items: [])).contains("melted cheese crust"))
        #expect(PhotoPrompt.fallback(MealOption(name: "Baião de dois", items: [])).contains("black-eyed beans"))
    }

    @Test func photoDescriptionsMustMatchTheDishes() {
        #expect(PhotoPrompt.read("```json\n[\"eggs on toast\", \"a\n crepe\"]\n```", count: 2) == nil)
        #expect(PhotoPrompt.read("Aqui: [\"eggs on toast\", \"a  crepe\"]", count: 2) == ["eggs on toast", "a crepe"])
        #expect(PhotoPrompt.read("[\"eggs\"]", count: 2) == nil)
        #expect(PhotoPrompt.read("[\"eggs\", \" \"]", count: 2) == nil)
        #expect(PhotoPrompt.read("não sei", count: 1) == nil)
    }
}
