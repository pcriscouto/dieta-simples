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

    @Test func switchingThePlanKeepsWhatWasDone() throws {
        var diary = started()
        let breakfast = try meals(diary)[1]
        diary.toggleMeal(breakfast, on: wednesday)
        diary.toggleVitamin(breakfast.vitamins[0].id, on: wednesday)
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
        diary.swapOption(lunch, on: wednesday)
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
        diary.swapOption(try meals(diary)[2], on: wednesday)
        #expect(diary.overview(of: wednesday)?.kcalEaten == 580)
    }

    @Test func removingAVitaminTakesItOutOfEveryPlanAndTime() throws {
        var diary = started()
        let omega = try #require(diary.overview(of: wednesday)).vitamins.filter { $0.vitamin.name == "Ômega 3" }
        #expect(omega.count == 2)
        diary.removeVitamin(omega[0].vitamin)
        #expect(diary.diet?.plans.flatMap(\.vitamins).contains { $0.name == "Ômega 3" } == false)
        #expect(diary.diet?.vitaminCount == 3)
    }

    @Test func manualVitaminsFollowTheMealAndSurviveANewDiet() throws {
        var diary = started()
        diary.addVitamin(name: "Magnésio", dose: "1 cápsula", with: .dinner)
        let dinner = try #require(diary.overview(of: wednesday)?.vitaminGroups.last)
        #expect(dinner.entries.map(\.vitamin.name).sorted() == ["Magnésio", "Ômega 3"])
        diary.use(breakfastOnly, today: wednesday)
        #expect(diary.diet?.plans[0].vitamins.map(\.name) == ["Magnésio"])
        // Sem jantar neste cardápio, ela aparece fora das refeições.
        #expect(diary.overview(of: day(14))?.vitaminGroups.first?.title == "Fora das refeições")
        // Se a dieta nova já traz a vitamina, vale a da dieta.
        diary.use(.example, today: wednesday)
        diary.addVitamin(name: "creatina", dose: "3 g", with: .lunch)
        diary.use(.example, today: wednesday)
        #expect(diary.diet?.plans[0].vitamins.count { $0.slug == "creatina" } == 1)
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
