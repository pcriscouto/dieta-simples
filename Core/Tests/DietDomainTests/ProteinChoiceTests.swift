import Testing

@testable import DietDomain

struct ProteinChoiceTests {
    private func dish(_ foods: String...) -> MealOption {
        MealOption(name: foods.joined(separator: " com "), items: foods.map { FoodPortion(name: $0, amount: Amount("100 g"), kcal: 100, proteinG: 10) })
    }

    private func meal(_ id: String, _ type: MealType, _ options: MealOption...) -> Meal {
        Meal(id: id, type: type, name: type.title, minutes: 12 * 60, options: options)
    }

    @Test func comesFromTheDietMealFirst() {
        let lunch = meal("almoco", .lunch, dish("Peito de frango grelhado", "Arroz"), dish("Frango desfiado", "Batata"), dish("Patinho moído", "Arroz"))
        let dinner = meal("jantar", .dinner, dish("Tilápia grelhada", "Legumes"), dish("Omelete de 2 ovos"), dish("Atum em água", "Salada"))
        let snack = meal("lanche", .afternoonSnack, dish("Ovo cozido"), dish("Pão francês"))
        let diet = Diet(plans: [DayPlan(id: "p", name: "Dia", meals: [lunch, dinner, snack])], week: [:], source: "")
        let families = ProteinChoice.families(for: lunch, in: diet)
        #expect(families == ["Frango", "Carne", "Peixe", "Ovos"])
        #expect(!families.contains("Camarão"))
    }

    @Test func readsHowPeopleNameFoods() {
        #expect(ProteinChoice.family(of: "Carne moída refogada") == "Carne")
        #expect(ProteinChoice.family(of: "Atum em água") == "Atum")
        #expect(ProteinChoice.family(of: "Salmão assado") == "Peixe")
        #expect(ProteinChoice.family(of: "Ovomaltine") == nil)
        #expect(ProteinChoice.family(of: "Arroz branco cozido") == nil)
    }

    @Test func asksOnlyAboutMainMeals() {
        #expect(ProteinChoice.asks(about: meal("a", .lunch, dish("Arroz"))))
        #expect(!ProteinChoice.asks(about: meal("c", .breakfast, dish("Pão"))))
    }
}
