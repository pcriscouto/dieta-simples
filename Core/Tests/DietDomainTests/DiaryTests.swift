import DietExchange
import Foundation
import Testing

@testable import DietDomain

struct DiaryTests {
    let wednesday = day(16)
    let nextWednesday = day(23)

    func started() -> Diary {
        var diary = Diary()
        diary.use(.example, today: wednesday)
        return diary
    }
    func meals(_ diary: Diary, on day: CalendarDay? = nil) throws -> [DayOverview.MealEntry] {
        try #require(diary.overview(of: day ?? wednesday)).meals
    }

    @Test func vitaminsOfAMealAreMarkedTogether() throws {
        var diary = started()
        let lunch = { (diary: Diary) in diary.overview(of: wednesday)!.meals[2] }
        diary.toggleVitamin(lunch(diary).vitamins[0], on: wednesday)
        // Com uma já tomada, o toque completa em vez de desmarcar.
        diary.toggleVitamins(of: lunch(diary), on: wednesday)
        #expect(lunch(diary).pendingVitamins.isEmpty && diary.overview(of: wednesday)?.takenCount == 2)
        diary.toggleVitamins(of: lunch(diary), on: wednesday)
        #expect(diary.overview(of: wednesday)?.takenCount == 0)
    }

    @Test func versionsAreNumberedOncePerDay() throws {
        var diary = started()
        // A primeira vale desde antes de qualquer dia: mudar já no primeiro cria a segunda.
        #expect(diary.dietVersions.count == 1 && diary.versionNumber(changingOn: wednesday) == 2)
        diary.assignPlan("plan-1", to: .friday, today: wednesday)
        #expect(diary.dietVersions.count == 2 && diary.versionNumber(changingOn: wednesday) == 2)
        #expect(diary.versionNumber(changingOn: nextWednesday) == 3)
    }

    @Test func followingThePlanMarksWhatIsOpenAndUndoesOnlyThat() throws {
        var diary = started()
        diary.skipMeal(try meals(diary)[0].id, on: wednesday)
        let followed = diary.followPlan(on: wednesday)
        let overview = try #require(diary.overview(of: wednesday))
        // A pulada continua pulada; as outras, comidas com o prato do dia.
        #expect(overview.meals[0].isSkipped && overview.meals.dropFirst().allSatisfy(\.isEaten))
        #expect(overview.pendingVitamins.isEmpty && followed.meals.count == overview.meals.count - 1)
        diary.unfollow(followed, on: wednesday)
        let undone = try #require(diary.overview(of: wednesday))
        #expect(undone.meals[0].isSkipped && undone.meals.dropFirst().allSatisfy { !$0.isSettled })
        #expect(undone.takenCount == 0)
    }

    @Test(arguments: [("150 g", "Arroz", "150 g", "arroz"), ("3 ovos", "Ovo", "3", "ovos"), ("a gosto", "Salada", "a gosto", "salada")])
    func splitsAPortionForAList(amount: String, name: String, quantity: String, food: String) {
        let line = FoodPortion(name: name, amount: Amount(amount), kcal: 1, proteinG: 1).line
        #expect(line.amount == quantity && line.food == food)
    }

    @Test func whatWasEatenKeepsItsDishWhenTheMenuChanges() throws {
        var diary = started()
        let lunch = try meals(diary)[2]
        diary.toggleMeal(lunch, on: wednesday)
        diary.prefer(option: 1, meal: lunch.meal.id, plan: "plan-1", today: wednesday)
        #expect(try meals(diary)[2].dish == lunch.option)
        #expect(try meals(diary, on: nextWednesday)[2].dish == lunch.meal.options[1])
        // O prato saiu da dieta: fica o nome, e não a foto e os alimentos de outro.
        var draft = MealDraft(lunch.meal)
        draft.dishes.removeFirst()
        diary.save(try #require(draft.meal), in: "plan-1", today: wednesday)
        #expect(try meals(diary)[2].dish.name == lunch.option.name)
        #expect(try meals(diary)[2].kcal == lunch.option.kcal)
    }

    @Test func manualVitaminsSurviveWhenOnlySomePlansHaveThem() {
        func plan(_ id: String, _ vitamins: [Vitamin] = []) -> DayPlan { DayPlan(id: id, name: id, meals: [], vitamins: vitamins) }
        let own = Vitamin(id: "x", name: "Magnésio", dose: "1", moment: .time(480))
        var diary = started()
        diary.addVitamin(name: "Magnésio", dose: "2", with: .dinner, today: wednesday)
        diary.use(Diet(plans: [plan("a", [own]), plan("b")], week: [:], source: ""), today: wednesday)
        diary.use(Diet(plans: [plan("c")], week: [:], source: ""), today: wednesday)
        #expect(diary.diet?.plans[0].vitamins.map(\.dose) == ["2"])
    }

    @Test func aVitaminNamedWithAnEmojiCanBeTaken() throws {
        var diary = started()
        diary.addVitamin(name: "💊", dose: "1", with: .lunch, today: wednesday)
        let pill = try #require(diary.overview(of: wednesday)?.vitamins.first { $0.vitamin.name == "💊" })
        diary.toggleVitamin(pill, on: wednesday)
        #expect(diary.overview(of: wednesday)?.takenCount == 1)
    }

    @Test func stepsStaySensible() {
        let liter = FoodPortion(name: "Leite", amount: Amount("1 l"), kcal: 600, proteinG: 30)
        #expect(liter.stepped(up: true).amount.text == "2 l")
        let pinch = FoodPortion(name: "Mel", amount: Amount("0,25 colher"), kcal: 10, proteinG: 0)
        #expect(pinch.stepped(up: false) == pinch)
        #expect("pastel".plural == "pastéis")
        #expect(FoodPortion(name: "Pastel", amount: Amount("2 pastéis"), kcal: 400, proteinG: 8).with(quantity: 1).amount.text == "1 pastel")
    }

    @Test func switchingThePlanKeepsWhatWasDone() throws {
        var diary = started()
        let breakfast = try meals(diary)[1]
        diary.toggleMeal(breakfast, on: wednesday)
        diary.toggleVitamin(breakfast.vitamins[0], on: wednesday)
        diary.usePlan("plan-3", onlyOn: wednesday)
        let rest = try #require(diary.overview(of: wednesday))
        #expect(rest.plan.name == "Descanso")
        #expect(rest.meals[0].isEaten)
        #expect(rest.takenCount == 1)
        #expect(diary.diet?.week[.wednesday] == "plan-1")
        #expect(diary.plan(on: nextWednesday)?.id == "plan-1")
    }

    @Test func swapIsForTodayAndPreferenceIsForAlways() throws {
        var diary = started()
        let lunch = try meals(diary)[2]
        diary.choose(option: 1, for: lunch, on: wednesday)
        #expect(try meals(diary)[2].option.name == "Carne com batata-doce")
        #expect(try meals(diary, on: nextWednesday)[2].option.name == "Frango com arroz")
        #expect(diary.overview(of: wednesday)?.kcalGoal == 1810)
        diary.prefer(option: 1, meal: lunch.meal.id, plan: "plan-1", today: wednesday)
        #expect(try meals(diary, on: nextWednesday)[2].option.name == "Carne com batata-doce")
        diary.prefer(option: 9, meal: lunch.meal.id, plan: "plan-1", today: wednesday)
        #expect(try meals(diary, on: nextWednesday)[2].optionIndex == 1)
    }

    @Test func swappingAnEatenMealCorrectsTheRecord() throws {
        var diary = started()
        diary.toggleMeal(try meals(diary)[2], on: wednesday)
        diary.choose(option: 1, for: try meals(diary)[2], on: wednesday)
        #expect(diary.overview(of: wednesday)?.kcalEaten == 580)
    }

    @Test func aPortionIsForTheDayAndFollowsTheMark() throws {
        var diary = started()
        let lunch = try meals(diary)[2]
        let whole = lunch.option.kcal
        diary.setPortion(1.5, for: lunch, on: wednesday)
        let bigger = try meals(diary)[2]
        #expect(bigger.portion == 1.5)
        #expect(bigger.option == lunch.option)
        #expect(abs(bigger.kcal - whole * 3 / 2) <= 10)
        #expect(try meals(diary, on: nextWednesday)[2].portion == 1)
        // Comer marca a porção escolhida; mudar depois corrige a marca.
        diary.toggleMeal(bigger, on: wednesday)
        #expect(diary.overview(of: wednesday)?.kcalEaten == bigger.kcal)
        diary.setPortion(0.5, for: try meals(diary)[2], on: wednesday)
        let half = try meals(diary)[2]
        #expect(half.isEaten)
        #expect(abs(half.kcal - whole / 2) <= 10)
        #expect(diary.overview(of: wednesday)?.kcalEaten == half.kcal)
        // De volta a uma, o dia não guarda nada.
        diary.setPortion(1, for: half, on: wednesday)
        #expect(try meals(diary)[2].kcal == whole)
    }

    @Test func aPortionSurvivesSaving() throws {
        var diary = started()
        diary.setPortion(2, for: try meals(diary)[2], on: wednesday)
        let saved = try JSONDecoder().decode(Diary.self, from: JSONEncoder().encode(diary))
        #expect(try meals(saved)[2].portion == 2)
    }

    @Test func aPortionLeavesSomethingElseAsItIs() throws {
        var diary = started()
        let lunch = try meals(diary)[2]
        let pizza = MealOption(name: "Pizza", items: [FoodPortion(name: "Pizza", amount: Amount("2 fatias"), kcal: 560, proteinG: 22)])
        diary.eat(pizza, insteadOf: lunch, on: wednesday)
        diary.setPortion(2, for: try meals(diary)[2], on: wednesday)
        #expect(try meals(diary)[2].kcal == 560)
    }

    @Test func removingAVitaminTakesItOutOfEveryPlanAndTime() throws {
        var diary = started()
        let omega = try #require(diary.overview(of: wednesday)).vitamins.filter { $0.vitamin.name == "Ômega 3" }
        #expect(omega.count == 2)
        diary.removeVitamin(omega[0].vitamin, today: wednesday)
        #expect(diary.diet?.plans.flatMap(\.vitamins).contains { $0.name == "Ômega 3" } == false)
        #expect(diary.diet?.vitaminCount == 3)
    }

    @Test func manualVitaminsFollowTheMealAndSurviveANewDiet() throws {
        var diary = started()
        diary.addVitamin(name: "Magnésio", dose: "1 cápsula", with: .dinner, today: wednesday)
        let dinner = try #require(diary.overview(of: wednesday)?.vitaminGroups.last)
        #expect(dinner.entries.map(\.vitamin.name).sorted() == ["Magnésio", "Ômega 3"])
        diary.use(breakfastOnly, today: wednesday)
        #expect(diary.diet?.plans[0].vitamins.map(\.name) == ["Magnésio"])
        // Sem jantar neste cardápio, ela aparece fora das refeições.
        #expect(diary.overview(of: day(21))?.vitaminGroups.first?.title == "Fora das refeições")
        // Se a dieta nova já traz a vitamina, vale a da dieta.
        diary.use(.example, today: wednesday)
        diary.addVitamin(name: "creatina", dose: "3 g", with: .lunch, today: wednesday)
        diary.use(.example, today: wednesday)
        #expect(diary.diet?.plans[0].vitamins.count { $0.slug == "creatina" } == 1)
    }

    @Test func theWaterGoalChangesFromTodayOn() {
        var diary = started()
        diary.setWaterGoal(3000, plan: "plan-1", today: nextWednesday)
        #expect(diary.overview(of: nextWednesday)?.plan.waterMl == 3000)
        #expect(diary.overview(of: wednesday)?.plan.waterMl == 3500)
        diary.setWaterGoal(99_999, plan: "plan-1", today: nextWednesday)
        #expect(diary.overview(of: nextWednesday)?.plan.waterMl == DayPlan.waterLimits.upperBound)
    }

    @Test func aVitaminCanGoWithAnyMealOfTheDiet() throws {
        var diary = started()
        let times = try #require(diary.diet).vitaminTimes
        #expect(Set(times.map(\.title)).count == times.count)
        #expect(times.contains { $0.moment == .meal(.lunch) })
        let preWorkout = try #require(times.first { $0.title == "Pré-treino" })
        diary.addVitamin(name: "Cafeína", dose: "200 mg", at: preWorkout.moment, today: wednesday)
        #expect(try meals(diary).first { $0.meal.name == "Pré-treino" }?.vitamins.map(\.vitamin.name) == ["Cafeína"])
    }

    @Test func dayWithoutPlanUntilOneIsChosen() {
        var diary = Diary()
        #expect(diary.overview(of: wednesday) == nil)
        diary.use(breakfastOnly, today: wednesday)
        #expect(diary.overview(of: wednesday) == nil)
        diary.usePlan("a", onlyOn: wednesday)
        #expect(diary.overview(of: wednesday)?.meals.count == 1)
        #expect(diary.overview(of: nextWednesday) == nil)
        diary.assignPlan("a", to: .wednesday, today: wednesday)
        #expect(diary.overview(of: nextWednesday)?.meals.count == 1)
    }

    @Test func waterStaysWithinLimits() {
        var diary = started()
        diary.addWater(-250, on: wednesday)
        #expect(diary.waterMl(on: wednesday) == 0)
        // Um dia sem nada marcado não ocupa espaço no arquivo.
        #expect(diary.logs.isEmpty)
        for _ in 0..<50 { diary.addWater(250, on: wednesday) }
        #expect(diary.waterMl(on: wednesday) == Diary.maxWaterMl)
    }
}

/// Um dia de dezembro de 2026, às 12h20. O dia 16 é uma quarta-feira.
func day(_ number: Int) -> CalendarDay { CalendarDay(december(number), calendar: saoPaulo) }
func december(_ day: Int) -> Date {
    saoPaulo.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 12, minute: 20))!
}
let saoPaulo: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
    return calendar
}()

let breakfastOnly = Diet(
    plans: [
        DayPlan(
            id: "a", name: "Treino às 7h",
            meals: [Meal(id: "a/1", type: .breakfast, name: "Café", minutes: 480, options: [.init(name: "Ovos", items: [])])])
    ], week: [.monday: "a"], source: "")
