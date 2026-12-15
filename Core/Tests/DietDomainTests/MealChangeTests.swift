import DietExchange
import Testing

@testable import DietDomain

struct MealChangeTests {
    let today = day(16)
    let tuna = MealOption(name: "Atum", items: [FoodPortion(name: "Atum", amount: Amount("100 g"), kcal: 120, proteinG: 25)])

    private func started() -> Diary {
        var diary = Diary()
        diary.use(.example, today: today)
        return diary
    }

    /// O almoço de hoje, com outro prato ou em outro horário.
    private func change(_ diary: Diary, dish: MealOption? = nil, shift: Int = 0) throws -> MealChange {
        let overview = try #require(diary.overview(of: today))
        let meal = overview.meals[2].meal
        var options = meal.options
        if let dish { options[meal.preferredIndex] = dish }
        let after = Meal(
            id: meal.id, type: meal.type, name: meal.name, minutes: meal.minutes + shift, days: meal.days, options: options,
            preferredIndex: meal.preferredIndex)
        return MealChange(plan: overview.plan.id, before: meal, after: after)
    }

    @Test func acceptingAChangeCanBeUndoneExactly() throws {
        var diary = started()
        let before = diary.diet
        let change = try change(diary, dish: tuna, shift: 60)
        let accepted = diary.apply([change], today: today)
        let edit = try #require(accepted)
        #expect(diary.overview(of: today)?.meals[2].option == tuna)
        // Aceitar de novo não faz nada: o cardápio já não é o da proposta.
        #expect(diary.apply([change], today: today) == nil)
        #expect(diary.canUndo(edit))
        diary.undo(edit, today: today)
        #expect(diary.diet == before)
    }

    @Test func anotherEditBlocksTheUndo() throws {
        var diary = started()
        let accepted = diary.apply([try change(diary, dish: tuna)], today: today)
        let edit = try #require(accepted)
        let dinner = try #require(diary.overview(of: today)).meals[4].meal
        diary.remove(dinner.id, from: "plan-1", today: today)
        let after = diary
        diary.undo(edit, today: today)
        #expect(!diary.canUndo(edit) && diary == after)
    }

    @Test func servingOnceKeepsTheUsualDish() throws {
        var diary = started()
        let change = try change(diary, dish: tuna)
        let served = diary.serveOnce(change, today: today)
        let edit = try #require(served)
        #expect(diary.overview(of: today)?.meals[2].option == tuna)
        #expect(diary.overview(of: day(23))?.meals[2].option == change.before.options[0])
        diary.undo(edit, today: today)
        #expect(diary.overview(of: today)?.meals[2].option == change.before.options[0])
        #expect(diary.logs.isEmpty)
    }

    @Test func servingOnceNeedsAnOpenMealToday() throws {
        var diary = started()
        let change = try change(diary, dish: tuna)
        #expect(diary.canServeOnce(change, today: today))
        // Quinta tem outro cardápio.
        #expect(!diary.canServeOnce(change, today: day(17)))
        #expect(!diary.canServeOnce(try self.change(diary, shift: 10), today: today))
        diary.toggleMeal(try #require(diary.overview(of: today)).meals[2], on: today)
        #expect(!diary.canServeOnce(change, today: today))
    }

    @Test func saysWhatChangesInTheDish() {
        func dish(_ items: (String, String)...) -> MealOption {
            MealOption(name: "", items: items.map { FoodPortion(name: $0.0, amount: Amount($0.1), kcal: 1, proteinG: 1) })
        }
        let diff = DishDiff(dish(("Frango", "150 g"), ("Arroz", "100 g"), ("Salada", "a gosto")), dish(("Atum", "180 g"), ("Arroz", "120 g"), ("Salada", "a gosto")))
        #expect(diff.removed.map(\.name) == ["Frango", "Arroz"])
        #expect(diff.added.map(\.amount.text) == ["180 g", "120 g"])
        #expect(diff.kept.map(\.name) == ["Salada"])
    }

    @Test func countsTheWeekOfAMeal() throws {
        var diary = started()
        let days = (10...16).map(day)
        let lunch = { (diary: Diary, day: CalendarDay) in diary.overview(of: day)!.meals.first { $0.meal.name == "Almoço" }! }
        diary.toggleMeal(lunch(diary, days[0]), on: days[0])
        diary.toggleMeal(lunch(diary, days[1]), on: days[1])
        diary.eat(tuna, insteadOf: lunch(diary, days[2]), on: days[2])
        diary.skipMeal(lunch(diary, days[3]).id, on: days[3])
        let week = try #require(MealWeek("almoco", in: days, of: diary))
        #expect(week.name == "Almoço")
        #expect([week.plannedCount, week.otherCount, week.skippedCount, week.openCount] == [2, 1, 1, 3])
        #expect(week.settledCount == 4 && week.countedDays == 6)
        #expect(week.days[2].mark == .other(tuna))
        #expect(MealWeek("Brunch", in: days, of: diary) == nil)
    }
}
