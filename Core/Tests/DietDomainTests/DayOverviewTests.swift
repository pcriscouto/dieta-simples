import DietExchange
import Foundation
import Testing

@testable import DietDomain

struct DayOverviewTests {
    func overview(_ log: DayLog = DayLog(), plan: DayPlan = Diet.example.plans[0]) -> DayOverview {
        DayOverview(plan: plan, weekday: .wednesday, log: log)
    }
    func eaten(_ entry: DayOverview.MealEntry) -> DayLog.MealMark { .init(entry.planned, eaten: .init(entry.option)) }
    func skipped(_ index: Int) -> DayLog.MealMark { .init(overview().meals[index].planned, eaten: nil) }
    func eating(_ count: Int) -> DayLog {
        var log = DayLog()
        for entry in overview().meals.prefix(count) { log.meals.append(eaten(entry)) }
        return log
    }

    @Test func weekStartsOnMonday() {
        #expect(day(16).weekday == .wednesday)
        #expect(day(16).key == "2026-12-16")
        let week = CalendarDay.week(of: december(20), calendar: saoPaulo)
        #expect(week.map(\.number) == Array(14...20))
        #expect(week.map(\.weekday) == Weekday.allCases)
    }

    @Test func eatingAdvancesAndKeepsMissedVitaminsVisible() {
        #expect(overview().nextMeal(at: nil)?.meal.name == "Pré-treino")
        let day = overview(eating(2))
        #expect(day.kcalEaten == 600)
        #expect(day.nextMeal(at: nil)?.meal.name == "Almoço")
        #expect(day.meals[1].isSettled && day.meals[1].pendingVitamins.map(\.vitamin.name) == ["Creatina", "Multivitamínico"])
    }

    @Test func completesTheDay() {
        var log = eating(5)
        var day = overview(log)
        #expect(day.kcalEaten == day.kcalGoal)
        #expect(!day.isComplete)
        log.doses = day.vitamins.map(\.planned)
        log.waterMl = day.plan.waterMl - 250
        day = overview(log)
        #expect(!day.isComplete && day.missingWaterMl == 250)
        log.waterMl += 500
        day = overview(log)
        #expect(day.isComplete && day.missingWaterMl == 0)
    }

    /// Pré-treino 06:15, café 08:30, almoço 12:30, lanche 16:00, jantar 19:30.
    @Test func focusFollowsTheClock() {
        func next(_ log: DayLog = DayLog(), at hour: Int, _ minute: Int = 0) -> String? {
            overview(log).nextMeal(at: hour * 60 + minute)?.id
        }
        let ids = overview().meals.map(\.id)
        #expect(next(at: 5) == ids[0])
        #expect(next(at: 8) == ids[1])
        #expect(next(at: 14) == ids[2])
        #expect(next(at: 22) == ids[4])
        // Pulou o pré-treino e o café: depois do almoço vem o lanche, não o que ficou para trás.
        var log = DayLog()
        log.meals = [eaten(overview().meals[2])]
        #expect(next(log, at: 12, 40) == ids[3])
        log.meals.append(eaten(overview().meals[4]))
        #expect(next(log, at: 20) == ids[3])
        #expect(next(eating(5), at: 20) == nil)
    }

    /// A sobremesa vem logo depois do almoço: não pode passar na frente dele, e pular uma não mexe na outra.
    @Test func dessertWaitsForLunch() throws {
        let dish = MealOption(name: "Banana", items: [])
        let meals = [("Almoço", MealType.lunch, 750), ("Sobremesa", .custom, 780), ("Lanche", .afternoonSnack, 960)]
            .map { Meal(id: $0.0, type: $0.1, name: $0.0, minutes: $0.2, options: [dish]) }
        let plan = DayPlan(id: "p", name: "Todo dia", meals: meals)
        func next(_ log: DayLog, at minutes: Int) -> String? {
            DayOverview(plan: plan, weekday: .monday, log: log).nextMeal(at: minutes)?.meal.name
        }
        let day = DayOverview(plan: plan, weekday: .monday, log: DayLog())
        var log = DayLog()
        #expect(next(log, at: 755) == "Almoço" && next(log, at: 800) == "Almoço" && next(log, at: 940) == "Lanche")
        log.meals = [eaten(day.meals[0])]
        #expect(next(log, at: 755) == "Sobremesa")
        log.meals.append(.init(day.meals[1].planned, eaten: nil))
        #expect(next(log, at: 755) == "Lanche")
    }

    @Test func skippingMovesOnWithoutCountingAgainstTheDay() {
        let ids = overview().meals.map(\.id)
        var log = DayLog()
        log.meals = [skipped(2)]
        #expect(overview(log).nextMeal(at: 12 * 60 + 40)?.id == ids[3])
        // Pular o jantar ao meio-dia não tira o almoço da vez.
        log.meals = [skipped(4)]
        #expect(overview(log).nextMeal(at: 12 * 60 + 40)?.id == ids[2])

        log = eating(4)
        log.meals.append(skipped(4))
        log.doses = overview().vitamins.map(\.planned)
        log.waterMl = overview().plan.waterMl
        #expect(overview(log).isComplete && overview(log).nextMeal(at: nil) == nil)
        log.doses = []
        #expect(!overview(log).isComplete)
        #expect(overview(log).meals.contains { $0.isSkipped && !$0.pendingVitamins.isEmpty })
    }

    /// A marca pertence à dose do jantar, exista ou não a do almoço.
    @Test func vitaminRecordBelongsToItsMeal() throws {
        var plan = Diet.example.plans[0]
        let doses = overview().vitamins.filter { $0.vitamin.slug == "omega-3" }
        #expect(doses.map(\.id) == ["omega-3/lunch", "omega-3/dinner"])
        var log = DayLog()
        log.doses = [doses[1].planned]
        plan.vitamins.removeAll { $0.id == doses[0].vitamin.id }
        let left = overview(log, plan: plan).vitamins.filter { $0.vitamin.slug == "omega-3" }
        #expect(left.map(\.isTaken) == [true])
        log.doses = [doses[0].planned]
        #expect(overview(log, plan: plan).takenCount == 0)
    }

    @Test func repeatedMealsHaveTheirOwnRecords() {
        let option = MealOption(name: "Fruta", items: [])
        let plan = DayPlan(
            id: "p", name: "Dia", meals: [600, 900].map { Meal(id: "\($0)", type: .custom, name: "Lanche", minutes: $0, options: [option]) })
        #expect(overview(plan: plan).meals.map(\.id) == ["custom-lanche", "custom-lanche-2"])
    }

    @Test(arguments: [
        ("Descanso", DayPlan.Kind.rest), ("Treino de manhã", .morning), ("Treino às 15h", .afternoon),
        ("Treino à noite", .evening), ("Treino", .training), ("Todo dia", .other),
    ])
    func recognizesTheKindOfDay(name: String, kind: DayPlan.Kind) {
        #expect(DayPlan(id: "p", name: name, meals: []).kind == kind)
    }

    @Test func formatsInPortuguese() {
        #expect(Format.liters([3500, 3000]) == "3 a 3,5 L")
        #expect(Format.liters([2000]) == "2 L")
        #expect(Format.days([.monday, .saturday]) == "segunda e sábado")
        #expect(Format.days(Weekday.allCases) == "todos os dias")
    }
}
