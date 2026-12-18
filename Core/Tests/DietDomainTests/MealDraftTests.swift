import DietExchange
import Foundation
import Testing

@testable import DietDomain

struct MealDraftTests {
    let wednesday = day(16)

    func started() -> Diary {
        var diary = Diary()
        diary.use(.example, today: wednesday)
        return diary
    }

    @Test(arguments: [
        ("150 g", 180, "180 g"), ("3 ovos", 1, "1 ovo"), ("1 fatia", 2, "2 fatias"), ("2 pães", 1, "1 pão"),
        ("1 colher de sopa", 2, "2 colheres de sopa"), ("2 colheres de sopa", 0.5, "0,5 colher de sopa"),
        ("2 porções", 1, "1 porção"), ("1.200 ml", 600, "600 ml"), ("1,5 pote", 2, "2 potes"), ("a gosto", 3, "a gosto"),
        ("2 filés médios", 1, "1 filé médio"), ("2 unidades médias", 1, "1 unidade média"),
    ])
    func quantityChangesTheWords(from: String, to: Double, expected: String) {
        #expect(FoodPortion(name: "X", amount: Amount(from), kcal: 100, proteinG: 10).with(quantity: to).amount.text == expected)
    }

    @Test(arguments: [
        ("1.5 fatias", 1.5, "1,5 fatias"), ("1/2 xícara", 0.5, "0,5 xícara"), ("1 1/2 xícara", 1.5, "1,5 xícaras"),
        ("30g", 30, "30 g"), ("1.500 ml", 1500, "1.500 ml"), ("a gosto", nil, "a gosto"), ("1/0 x", nil, "1/0 x"),
    ])
    func readsWhatIsWritten(written: String, quantity: Double?, shown: String) {
        #expect(Amount(written).quantity == quantity && Amount(written).text == shown)
    }

    @Test func caloriesFollowTheQuantity() {
        let rice = FoodPortion(name: "Arroz", amount: Amount("150 g"), kcal: 192, proteinG: 3.75)
        #expect(rice.with(quantity: 75).kcal == 96)
        #expect(rice.with(quantity: 0) == rice)
        #expect(rice.stepped(up: true).amount.text == "160 g" && rice.stepped(up: false).amount.text == "140 g")
        #expect(rice.with(quantity: 5).stepped(up: false).amount.text == "5 g")
        let egg = FoodPortion(name: "Ovo", amount: Amount("1 ovo"), kcal: 70, proteinG: 6)
        #expect(egg.stepped(up: true).amount.text == "2 ovos")
        #expect(egg.stepped(up: false).amount.text == "0,5 ovo")
        #expect(egg.stepped(up: false).stepped(up: false).amount.text == "0,5 ovo")
        #expect(egg.stepped(up: false).stepped(up: true).amount.text == "1 ovo")
    }

    @Test func untouchedDraftIsTheSameMeal() {
        for meal in Diet.example.plans.flatMap(\.meals) { #expect(MealDraft(meal).meal == meal) }
    }

    @Test func newTimeTakesTheVitaminsAlongOnlyInThisPlan() throws {
        var diary = started()
        let plan = try #require(diary.diet?.plans[0])
        let breakfast = try #require(plan.meals.first { $0.type == .breakfast })
        let together = plan.timedVitamins(with: breakfast).map(\.id)
        #expect(!together.isEmpty)
        let before = try #require(diary.overview(of: wednesday))
        var draft = MealDraft(breakfast)
        draft.minutes -= 60
        diary.save(try #require(draft.meal), in: plan.id, today: wednesday)
        let after = try #require(diary.overview(of: wednesday))
        #expect(after.meals.first { $0.id == "breakfast" }?.vitamins.map(\.id)
            == before.meals.first { $0.id == "breakfast" }?.vitamins.map(\.id))
        for vitamin in plan.vitamins {
            guard case .time(let old) = vitamin.moment,
                case .time(let new) = diary.diet?.plans[0].vitamins.first(where: { $0.id == vitamin.id })?.moment
            else { continue }
            #expect(new == (together.contains(vitamin.id) ? old - 60 : old))
        }
        #expect(diary.diet?.plans[1] == Diet.example.plans[1])
    }

    @Test func dishesComeAndGoKeepingThePreferred() throws {
        var diary = started()
        var lunch = try #require(diary.diet?.plans[0].meals[2])
        diary.prefer(option: 1, meal: lunch.id, plan: "plan-1", today: wednesday)
        lunch = try #require(diary.diet?.plans[0].meals[2])
        var draft = MealDraft(lunch)
        draft.dishes.remove(at: 0)
        #expect(draft.meal?.preferredIndex == 0)
        #expect(draft.meal?.options[0].name == "Carne com batata-doce")
        draft.dishes.append(DishDraft())
        let plan = try #require(diary.diet?.plans[0])
        #expect(draft.meal == nil && draft.problem(in: plan) == .emptyDish("Prato novo"))
        let egg = FoodPortion(name: "Ovo mexido", amount: Amount("2 ovos"), kcal: 180, proteinG: 12)
        draft.dishes[draft.dishes.count - 1].foods.append(.init(egg))
        #expect(draft.problem(in: plan) == nil)
        #expect(draft.meal?.options.last?.name == "Ovo mexido")
        draft.dishes = []
        #expect(draft.problem(in: plan) == .noDishes)
    }

    @Test func preferredDishAndDaysAreChosenInTheDraft() throws {
        let diary = started()
        let lunch = try #require(diary.diet?.plans[0].meals[2])
        var draft = MealDraft(lunch)
        #expect(draft.isPreferred(draft.dishes[0]))
        draft.prefer(draft.dishes[1].id)
        #expect(draft.isPreferred(draft.dishes[1]) && !draft.isPreferred(draft.dishes[0]))
        #expect(draft.meal?.preferredIndex == 1)
        // Sem o padrão na lista, o primeiro volta a ser.
        draft.dishes.remove(at: 1)
        #expect(draft.isPreferred(draft.dishes[0]) && draft.meal?.preferredIndex == 0)

        draft.toggle(.tuesday)
        #expect(draft.meal?.days == Set<Weekday>.everyDay.subtracting([.tuesday]))
        draft.days = []
        #expect(draft.problem(in: try #require(diary.diet?.plans[0])) == .noDays)
    }

    @Test func vitaminsOfAMealAreChosenOnlyInItsPlan() throws {
        var diary = started()
        let plan = try #require(diary.diet?.plans[0])
        let lunch = try #require(plan.meals.first { $0.type == .lunch })
        let before = Set(plan.vitamins(with: lunch).map(\.slug))
        let others = try #require(diary.diet?.allVitamins.first { !before.contains($0.slug) })
        let chosen = Set([others.slug])
        diary.save(lunch, in: plan.id, vitamins: chosen, today: wednesday)
        let after = try #require(diary.diet?.plans[0])
        #expect(Set(after.vitamins(with: lunch).map(\.slug)) == chosen)
        // Os outros cardápios não mudam.
        #expect(diary.diet?.plans[1] == Diet.example.plans[1])
    }

    @Test(arguments: [
        (Set<Weekday>.everyDay, nil), (Set<Weekday>.everyDay.subtracting([.tuesday]), "menos ter"),
        ([.monday, .wednesday], "só seg e qua"), ([], "nenhum dia"),
    ] as [(Set<Weekday>, String?)])
    func mealDaysAreSaidInFewWords(days: Set<Weekday>, said: String?) {
        #expect(Format.mealDays(days, among: Weekday.allCases) == said)
    }

    @Test func newMealStartsAtItsUsualTimeAndCannotShareOne() throws {
        var diary = started()
        var plan = try #require(diary.diet?.plans[0])
        let dish = plan.meals[0].options[0]
        var draft = MealDraft(newIn: plan)
        #expect(MealDraft.missingTypes(in: plan).first ?? .custom == draft.type)
        draft.dishes = [DishDraft(dish)]
        draft.minutes = plan.meals[1].minutes
        #expect(draft.problem(in: plan) == .timeTaken(by: plan.meals[1].name))
        draft.minutes = 23 * 60
        #expect(draft.problem(in: plan) == nil)
        let eaten = try #require(diary.overview(of: wednesday)?.meals[1])
        diary.toggleMeal(eaten, on: wednesday)
        diary.save(try #require(draft.meal), in: plan.id, today: wednesday)
        plan = try #require(diary.diet?.plans[0])
        #expect(plan.meals.count == Diet.example.plans[0].meals.count + 1)
        diary.remove(eaten.meal.id, from: plan.id, today: wednesday)
        let overview = try #require(diary.overview(of: wednesday))
        #expect(overview.meals.count == plan.meals.count - 1)
        #expect(overview.kcalEaten == eaten.kcal)
    }
}
