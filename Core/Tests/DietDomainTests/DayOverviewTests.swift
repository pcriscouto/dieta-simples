import DietExchange
import Foundation
import Testing

@testable import DietDomain

struct DayOverviewTests {
    func overview(_ log: DayLog = DayLog(), plan: DayPlan = Diet.example.plans[0]) -> DayOverview {
        DayOverview(plan: plan, weekday: .wednesday, log: log)
    }
    func eating(_ count: Int) -> DayLog {
        var log = DayLog()
        for entry in overview().meals.prefix(count) { log.eaten[entry.id] = .init(entry.option) }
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
        #expect(overview().nextMeal?.meal.name == "Pré-treino")
        let day = overview(eating(2))
        #expect(day.kcalEaten == 600)
        #expect(day.nextMeal?.meal.name == "Almoço")
        let first = day.others(than: day.nextMeal?.id).first
        #expect(first?.pendingVitamins.map(\.vitamin.name) == ["Creatina", "Multivitamínico"])
    }

    @Test func completesTheDay() {
        let day = overview(eating(5))
        #expect(day.isComplete && day.kcalEaten == day.kcalGoal)
        #expect(abs(day.arcs.last!.end - 1) < 0.0001)
        #expect(zip(day.arcs, day.arcs.dropFirst()).allSatisfy { $0.end == $1.start })
    }

    /// A marca pertence à dose do jantar, exista ou não a do almoço.
    @Test func vitaminRecordBelongsToItsMeal() throws {
        var plan = Diet.example.plans[0]
        let doses = overview().vitamins.filter { $0.vitamin.slug == "omega-3" }
        #expect(doses.map(\.id) == ["omega-3/lunch", "omega-3/dinner"])
        var log = DayLog()
        log.taken = ["omega-3/dinner"]
        plan.vitamins.removeAll { $0.id == doses[0].vitamin.id }
        let left = overview(log, plan: plan).vitamins.filter { $0.vitamin.slug == "omega-3" }
        #expect(left.map(\.isTaken) == [true])
        log.taken = ["omega-3/lunch"]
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
