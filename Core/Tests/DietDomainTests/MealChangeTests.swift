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

    @Test(arguments: DishProposal.Action.allCases)
    func scopesAndUndo(_ action: DishProposal.Action) throws {
        var diary = started()
        let lunch = try #require(diary.overview(of: today)).meals[2]
        let place = OptionIdea.Place(plan: "plan-1", meal: lunch.meal.id)
        let initial = diary
        let proposal = try #require(DishProposal(diary, place: place, dish: tuna, today: today))
        #expect(proposal.planned == 1810)
        let accepted = diary.use(proposal, as: action, today: today)
        let edit = try #require(accepted)
        let future = try #require(diary.overview(of: day(23))).meals[2]
        #expect(future.meal.options.contains(tuna) == (action != .once))
        #expect((future.option == tuna) == (action == .usual))
        #expect((diary.overview(of: today)?.meals[2].option == tuna) == (action != .add))
        #expect(diary.use(proposal, as: action, today: today) == nil)
        diary.undo(edit, today: today)
        // As edições permanentes criam uma versão do cardápio a partir de hoje.
        #expect(diary.diet == initial.diet)
        #expect(diary.logs == initial.logs)
        for date in [day(15), today, day(17), day(23)] {
            #expect(diary.overview(of: date) == initial.overview(of: date))
        }
    }

    @Test func proposalUsesChosenDishAndExtrasAndRestoresChoice() throws {
        var diary = started()
        let lunch = try #require(diary.overview(of: today)).meals[2]
        diary.choose(option: 1, for: lunch, on: today)
        let place = OptionIdea.Place(plan: "plan-1", meal: lunch.meal.id)
        let original = try #require(DishProposal(diary, place: place, dish: tuna, today: today))
        #expect(original.current == lunch.meal.options[1])
        diary.save(Extra(tuna, at: 600), on: today)
        #expect(diary.use(original, as: .once, today: today) == nil)
        let updated = try #require(DishProposal(diary, place: place, dish: tuna, today: today))
        #expect(updated.planned == original.planned.map { $0 + tuna.kcal })
        let saved = diary
        let accepted = diary.use(updated, as: .once, today: today)
        let edit = try #require(accepted)
        #expect(!diary.canUndo(edit, today: day(17)))
        diary.undo(edit, today: day(17))
        #expect(diary.overview(of: today)?.meals[2].option == tuna)
        diary.undo(edit, today: today)
        #expect(diary == saved)
    }

    @Test func comparisonExpiresAndNeverReplacesARecordedMeal() throws {
        var diary = started()
        let lunch = try #require(diary.overview(of: today)).meals[2]
        let place = OptionIdea.Place(plan: "plan-1", meal: lunch.meal.id)
        let proposal = try #require(DishProposal(diary, place: place, dish: tuna, today: today))
        #expect(diary.use(proposal, as: .once, today: day(17)) == nil)
        let accepted = diary.use(proposal, as: .once, today: today)
        let edit = try #require(accepted)
        let changed = try #require(diary.overview(of: today)).meals[2]
        diary.toggleMeal(changed, on: today)
        #expect(!diary.canUndo(edit))
        let settled = try #require(DishProposal(diary, place: place, dish: tuna, today: today))
        #expect(!settled.actions.contains(.once))
        #expect(settled.planned == nil)
        #expect(diary.use(proposal, as: .usual, today: today) == nil)
        #expect(diary.overview(of: today)?.meals[2].dish == tuna)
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
