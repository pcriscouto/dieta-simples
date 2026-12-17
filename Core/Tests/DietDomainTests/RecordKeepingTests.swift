import Testing

@testable import DietDomain

/// Uma marca feita não pode sumir porque o cardápio do dia mudou.
struct RecordKeepingTests {
    static let dish = MealOption(name: "Prato", items: [FoodPortion(name: "Arroz", amount: Amount("100 g"), kcal: 130, proteinG: 2)])
    let today = day(14)

    func meal(_ type: MealType, _ name: String, _ minutes: Int) -> Meal {
        Meal(id: "\(type.rawValue)-\(minutes)", type: type, name: name, minutes: minutes, options: [Self.dish])
    }
    func maca(_ id: String, at minutes: Int) -> Vitamin {
        Vitamin(id: id, name: "Maca peruana 600 mg", dose: "2 cápsulas", moment: .time(minutes))
    }

    /// A mesma rotina descrita de dois jeitos, como uma IA costuma fazer.
    func started() -> Diary {
        let rest = DayPlan(
            id: "rest", name: "Descanso", meals: [meal(.breakfast, "Café da manhã", 450), meal(.lunch, "Almoço", 750)],
            vitamins: [maca("a", at: 450), maca("b", at: 750)])
        let training = DayPlan(
            id: "training", name: "Treino de manhã",
            meals: [
                meal(.breakfast, "Pré-treino", 360), meal(.custom, "Café da manhã", 480), meal(.custom, "Almoço e sobremesa", 750),
            ],
            vitamins: [maca("c", at: 480), maca("d", at: 750)])
        var diary = Diary()
        diary.use(Diet(plans: [rest, training], week: [.monday: "rest"], source: ""), today: today)
        return diary
    }

    func taken(_ diary: Diary) -> [Bool] { diary.overview(of: today)!.vitamins.map(\.isTaken) }

    @Test func marksSurviveAnotherKindOfDay() throws {
        var diary = started()
        let day = try #require(diary.overview(of: today))
        diary.toggleVitamin(day.vitamins[0], on: today)
        diary.toggleMeal(day.meals[0], on: today)
        #expect(taken(diary) == [true, false])
        diary.usePlan("training", onlyOn: today)
        #expect(taken(diary) == [true, false])
        let other = try #require(diary.overview(of: today))
        #expect(other.meals.map(\.isEaten) == [false, true, false])
        #expect(other.kcalEaten == 130)
        // Desmarcar no outro cardápio vale para os dois.
        diary.toggleVitamin(other.vitamins[0], on: today)
        diary.toggleMeal(other.meals[1], on: today)
        #expect(diary.logs[today.key]?.meals == [] && diary.logs[today.key]?.doses == [])
        diary.usePlan("rest", onlyOn: today)
        #expect(taken(diary) == [false, false])
    }

    @Test func marksSurviveANewMealNearby() throws {
        var diary = started()
        diary.toggleVitamin(try #require(diary.overview(of: today)).vitamins[0], on: today)
        diary.save(meal(.custom, "Pré-treino", 455), in: "rest", today: today)
        var moved = try #require(diary.diet?.plans[0].meals[0])
        moved.minutes = 380
        diary.save(moved, in: "rest", today: today)
        #expect(taken(diary) == [true, false])
    }

    @Test func theWeekShowsDosesOfOtherKindsOfDay() throws {
        var diary = started()
        let sunday = CalendarDay.days(-1...(-1), from: december(14), calendar: saoPaulo)[0]
        diary.usePlan("training", onlyOn: sunday)
        diary.toggleVitamin(try #require(diary.overview(of: sunday)).vitamins[0], on: sunday)
        let doses = try #require(diary.overview(of: today)).vitamins
        #expect(doses.map { diary.isTaken($0, on: sunday) } == [true, false])
    }

    @Test func theRecordOfADayTellsWhatWasEaten() throws {
        var diary = started()
        let before = try #require(CalendarDay(key: "2026-11-30"))
        #expect(diary.record(of: before).isEmpty)
        let other = MealOption(name: "Pizza", items: [FoodPortion(name: "Pizza", amount: Amount("100 g"), kcal: 270, proteinG: 11)])
        let overview = try #require(diary.overview(of: before))
        // Na ordem do dia, e não na de marcar.
        diary.eat(other, insteadOf: overview.meals[1], on: before)
        diary.toggleMeal(overview.meals[0], on: before)
        diary.addWater(500, on: before)
        diary.toggleVitamin(overview.vitamins[1], on: before)
        let record = diary.record(of: before)
        #expect(record.entries.map(\.mealName) == ["Café da manhã", "Almoço"])
        #expect(record.entries.map(\.dish.name) == ["Prato", "Pizza"])
        #expect(record.entries.map(\.minutes) == [450, 750])
        #expect(record.missed.isEmpty)
        #expect(record.kcal == 400 && record.mainEntry?.dish.name == "Pizza")
        #expect(record.value(.calories) == 400 && record.goal(.calories) == 260 && record.share(.calories) == 1)
        #expect(record.value(.water) == 500 && record.share(.water) == 0.25)
        #expect(record.doses.map(\.isTaken) == [false, true] && record.doses.map(\.moment) == ["Café da manhã", "Almoço"])
        #expect(record.value(.vitamins) == 1 && record.goal(.vitamins) == 2)
        // Sem o carboidrato de um alimento, o total é só um mínimo, e a meta não dá para saber.
        #expect(record.isMinimum(.carbs) && !record.isMinimum(.calories) && record.goal(.carbs) == nil && record.share(.carbs) == 0)
        #expect(Measure.protein.amount(in: record.entries[1]) == 11 && Measure.fat.amount(in: record.entries[1]) == nil)

        // Só pular não é comer.
        diary.skipMeal(overview.meals[0].id, on: today)
        let skipped = diary.record(of: today)
        #expect(skipped.isEmpty)
        #expect(skipped.missed.map(\.isSkipped) == [true, false])
        #expect(skipped.missed.map(\.minutes) == [450, 750])
    }

    @Test func theTrendKeepsFractionalVitaminAverages() throws {
        var diary = started()
        let previous = day(7)
        let doses = try #require(diary.overview(of: today)).vitamins
        diary.toggleVitamin(doses[0], on: previous)
        for dose in doses { diary.toggleVitamin(dose, on: today) }
        let mean = try #require(Measure.vitamins.average([diary.record(of: previous), diary.record(of: today)]))
        #expect(Measure.vitamins.number(mean) == "1,5")
    }

    @Test func theRecordKeepsMealsThatLeftTheMenu() throws {
        var diary = started()
        diary.usePlan("training", onlyOn: today)
        for meal in try #require(diary.overview(of: today)).meals { diary.toggleMeal(meal, on: today) }
        diary.usePlan("rest", onlyOn: today)
        let record = diary.record(of: today)
        #expect(record.entries.count == 3 && record.kcal == diary.overview(of: today)?.kcalEaten)
        diary.remove("custom-750", from: "training", today: today)
        #expect(diary.record(of: today).entries.count == 3)
    }

    @Test func plansThatShareAnIconGetALetter() {
        func letters(_ names: String...) -> [String?] {
            let plans = names.enumerated().map { DayPlan(id: "\($0)", name: $1, meals: []) }
            return plans.map { $0.letter(among: plans) }
        }
        #expect(letters("Treino de manhã", "Treino à tarde", "Descanso") == [nil, nil, nil])
        #expect(letters("Treino A", "Treino B", "Descanso") == ["A", "B", nil])
        #expect(letters("Treino de peito", "Treino de perna") == ["Pei", "Per"])
        #expect(letters("Treino", "Treino pesado") == ["1", "2"])
    }

    @Test func listsTheDaysOfAMonth() {
        let february = CalendarDay.month(year: 2028, month: 2)
        #expect(february.count == 29 && february.first?.key == "2028-02-01" && february.last?.weekday == .tuesday)
    }

    @Test func readsADayBackFromItsKey() {
        #expect(CalendarDay(key: today.key) == today)
        #expect(CalendarDay(key: "2026-02-30") == nil && CalendarDay(key: "ontem") == nil)
        #expect(CalendarDay(key: "2026-03-01")?.monthName == "Março")
    }

    @Test func keepsPrepositionsOutOfThePlural() {
        #expect("ovo sem casca".plural == "ovos sem casca")
        let eggs = FoodPortion(name: "Ovo de galinha", amount: Amount("2 ovos sem casca"), kcal: 140, proteinG: 12)
        #expect(eggs.text.replacing("\u{00A0}", with: " ") == "2 ovos sem casca")
    }

    @Test func warnsOnlyAboutMarksWithoutAPlace() throws {
        var diary = started()
        let day = try #require(diary.overview(of: today))
        diary.toggleMeal(day.meals[0], on: today)
        #expect(diary.marksLost(on: today) { $0.usePlan("training", onlyOn: today) }.isEmpty)
        diary.save(meal(.dinner, "Jantar", 1200), in: "rest", today: today)
        diary.toggleMeal(try #require(diary.overview(of: today)).meals[2], on: today)
        #expect(diary.marksLost(on: today) { $0.usePlan("training", onlyOn: today) } == ["Jantar"])
        diary.toggleVitamin(day.vitamins[1], on: today)
        #expect(diary.marksLost(on: today) { $0.removeVitamin(day.vitamins[1].vitamin, today: today) } == ["Maca peruana 600 mg (almoço)"])
    }

    /// O prato comido aparece inteiro mesmo depois de sair da dieta.
    @Test func whatWasEatenKeepsItsFoods() throws {
        var diary = started()
        diary.toggleMeal(try #require(diary.overview(of: today)).meals[0], on: today)
        var changed = try #require(diary.diet?.plans[0].meals[0])
        changed = Meal(
            id: changed.id, type: changed.type, name: changed.name, minutes: changed.minutes,
            options: [MealOption(name: "Outro", items: [])])
        diary.save(changed, in: "rest", today: today)
        #expect(diary.overview(of: today)?.meals[0].dish == Self.dish)
    }

    /// Dois toques rápidos chegam com a mesma leitura do dia, de antes do primeiro.
    @Test func markingTwiceFromTheSameReadingLeavesOneMark() throws {
        var diary = started()
        let day = try #require(diary.overview(of: today))
        for _ in 1...2 {
            diary.toggleMeal(day.meals[0], on: today)
            diary.toggleVitamin(day.vitamins[0], on: today)
        }
        #expect(diary.logs[today.key]?.meals.count == 1 && diary.logs[today.key]?.doses.count == 1)
    }

    /// Nada do que se faz com a dieta muda como um dia passado aparece.
    @Test func thePastDoesNotChangeWithTheDiet() throws {
        var diary = started()
        let before = CalendarDay.days(-6...(-1), from: december(14), calendar: saoPaulo)
        for day in before where diary.plan(on: day) == nil { diary.usePlan("rest", onlyOn: day) }
        diary.toggleMeal(try #require(diary.overview(of: before[5])).meals[0], on: before[5])
        let pictures = before.map { diary.overview(of: $0) }
        diary.remove("breakfast-450", from: "rest", today: today)
        diary.removeVitamin(maca("", at: 0), today: today)
        diary.assignPlan("training", to: .sunday, today: today)
        #expect(before.map { diary.overview(of: $0) } == pictures)
        #expect(diary.weeklyPlan(on: .sunday, today: today)?.id == "training")
        #expect(diary.overview(of: today)?.meals.count == 1)
        // Corrigir um dia passado continua possível.
        diary.usePlan("training", onlyOn: before[5])
        #expect(diary.plan(on: before[5])?.id == "training")
    }

    /// Cada dia é lido com a dieta que valia nele, por mais antigo que seja.
    @Test func oldDaysKeepTheDietTheyHad() throws {
        var diary = started()
        let (first, second, third) = (today, day(21), day(28))
        diary.remove("breakfast-450", from: "rest", today: second)
        diary.remove("lunch-750", from: "rest", today: third)
        diary.save(meal(.dinner, "Jantar", 1200), in: "rest", today: third)
        #expect([first, second, third].map { diary.overview(of: $0)!.meals.map(\.meal.name) } == [
            ["Café da manhã", "Almoço"], ["Almoço"], ["Jantar"],
        ])
        // Antes da primeira dieta, vale a primeira.
        #expect(diary.overview(of: day(7))?.meals.count == 2)
    }

    @Test func aWrongClockDoesNotEraseTheHistory() {
        var diary = started()
        diary.remove("breakfast-450", from: "rest", today: day(21))
        diary.remove("lunch-750", from: "rest", today: day(28))
        let pictures = [today, day(21)].map { diary.overview(of: $0) }
        diary.addVitamin(name: "Magnésio", dose: "1", with: .dinner, today: day(1))
        #expect([today, day(21)].map { diary.overview(of: $0) } == pictures)
        #expect(diary.diet?.manualVitamins.count == 1)
    }

    /// Numa viagem para o oeste, o dia volta: a mudança precisa valer no dia que a pessoa está vendo.
    @Test func aChangeAfterTheDayGoesBackIsSeenAtOnce() {
        var diary = started()
        diary.addVitamin(name: "Magnésio", dose: "1", with: .dinner, today: day(22))
        diary.remove("breakfast-450", from: "rest", today: day(21))
        #expect(diary.overview(of: day(21))?.meals.count == 1)
        #expect(diary.overview(of: day(21))?.vitamins.count == 3)
        #expect(diary.overview(of: today)?.meals.count == 2)
    }

    @Test func theReplacedDietCanComeBack() {
        var diary = started()
        let old = diary.diet
        let new = Diet(plans: [DayPlan(id: "n", name: "Nova", meals: [])], week: [.monday: "n"], source: "")
        diary.use(new, today: today)
        #expect(diary.previousDiet == old)
        diary.use(diary.previousDiet!, today: today)
        #expect(diary.diet == old && diary.previousDiet == new)
    }
}
