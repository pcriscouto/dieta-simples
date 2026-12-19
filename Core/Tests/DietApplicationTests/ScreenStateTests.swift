import DietDomain
import DietExchange
import Foundation
import Testing

@testable import DietApplication

struct TodayStateTests {
    /// De quarta, 16, a quinta, 17.
    let days = CalendarDay.days(0...1, from: Date(timeIntervalSince1970: 1_797_422_400), calendar: Self.gregorian)
    static let gregorian = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    private var today: CalendarDay { days[0] }

    private func started(_ change: (inout Diary) -> Void = { _ in }) -> Diary {
        var diary = Diary()
        diary.use(.example, today: days[0])
        change(&diary)
        return diary
    }
    private func state(_ diary: Diary, day: Int = 0, at hour: Int = 9, opened: String? = nil) -> TodayState {
        TodayState(diary, day: days[day], today: today, tomorrow: days[1], minutes: hour * 60, opened: opened)
    }
    private func finish(_ diary: inout Diary) {
        for meal in diary.overview(of: today)!.meals { diary.toggleMeal(meal, on: today) }
    }

    @Test func conversationFollowsTheTimeAndTheDiary() throws {
        var diary = started()
        func start(_ hour: Int) -> ConversationStart {
            ConversationStart(diary, today: today, minutes: hour * 60, sharesLog: true, sharesDiet: true)
        }
        #expect(start(9).greeting == "Bom dia" && start(9).meal?.id == "breakfast")
        #expect(start(12).greeting == "Boa tarde" && start(12).meal?.id == "lunch")
        #expect(start(21).greeting == "Boa noite" && start(21).meal?.id == "dinner")
        let breakfast = try #require(start(9).meal)
        diary.toggleMeal(breakfast, on: today)
        #expect(start(9).record?.kcal == 410 && start(9).meal?.id == "lunch")
        // Sem água marcada, a Conversa abre pelo que o app notou.
        #expect(start(9).suggestion == "Como chego na meta de água hoje?" && start(9).reading?.top?.measure == .water)
        diary.addWater(1000, on: today)
        #expect(start(9).reading?.top == nil && start(9).suggestion == "Qual opção de almoço tem mais proteína?")
        diary = started(finish)
        diary.addWater(3500, on: today)
        #expect(start(21).finished && start(21).meal == nil)
        #expect(start(21).suggestion == start(21).reading?.top?.question && start(21).reading?.top?.tone == .good)
    }

    @Test func openingTracksTheMealWithoutRepeatingOnNewChats() throws {
        var diary = started()
        func start(_ minute: Int) -> ConversationStart {
            ConversationStart(diary, today: today, minutes: minute, sharesLog: true, sharesDiet: true)
        }
        let morning = start(540)
        #expect(morning.opening(variation: 0).title == "Bom dia!")
        let breakfast = try #require(morning.meal)
        diary.toggleMeal(breakfast, on: today)
        let ahead = start(541).opening(variation: 0)
        #expect(ahead.invitation.contains("almoço"))
        #expect(ahead == start(542).opening(variation: 0))
        #expect(start(719).opening(variation: 0).title == "Bom dia!")
        let lunch = start(720)
        #expect(lunch.opening(variation: 0).title == "Hora do almoço.")
        #expect(Set((0..<6).map { lunch.opening(variation: $0).invitation }).count == 6)
        #expect(start(1439).opening(variation: 0).title == "Boa noite!")
        diary = started(finish)
        #expect(start(1260).opening(variation: 0).title == "Dia registrado.")
    }

    @Test func conversationKeepsHiddenDataOffTheStartScreen() {
        for (log, diet) in [(false, true), (true, false), (false, false), (true, true)] {
            let diary = log && diet ? Diary() : started(finish)
            let start = ConversationStart(diary, today: today, minutes: 540, sharesLog: log, sharesDiet: diet)
            #expect(start.meal == nil && start.record == nil && start.suggestion == nil)
            let hidden = ConversationStart(Diary(), today: today, minutes: 540, sharesLog: false, sharesDiet: false)
            for index in 0..<6 {
                #expect(start.opening(variation: index) == hidden.opening(variation: index))
            }
        }
    }

    @Test func focusIsTheOpenedMealOrTheNextOne() {
        let diary = started()
        #expect(state(diary, at: 12).focus?.id == "lunch")
        #expect(state(diary, at: 12, opened: "dinner").focus?.id == "dinner")
        // Uma refeição que não existe mais não deixa a tela vazia.
        #expect(state(diary, at: 12, opened: "sumiu").focus?.id == "lunch")
        // Em outro dia, a hora não importa.
        #expect(state(diary, day: 1, at: 22).focus == state(diary, day: 1, at: 6).focus)
        #expect(state(diary).title == "Quarta, 16" && state(diary).plans.count > 1 && state(diary).ending == nil)
    }

    @Test func mealsLeftBehindAreForgottenOnlyToday() {
        var diary = started()
        // Às 6h nada passou; às 12h, o que vem antes do almoço.
        #expect(state(diary, at: 6).forgotten.isEmpty)
        #expect(state(diary, at: 12).forgotten.count == 2)
        #expect(state(diary, day: 1, at: 12).forgotten.isEmpty)
        // Marcar o jantar faz a vez voltar, e o que ficou no meio continua esquecido.
        diary.toggleMeal(diary.overview(of: today)!.meals.last!, on: today)
        #expect(state(diary, at: 21).forgotten.count == 4)
    }

    /// Às 9h, depois do café e antes do almoço; e sempre na hora dele.
    @Test func thePlusStaysAtTheTimeOfTheFood() throws {
        let diary = started()
        func ids(_ state: TodayState) -> [String] { state.stops.map(\.id) }
        func adding(_ state: TodayState) -> DayStop.Adding? {
            state.stops.lazy.compactMap { if case .adding(let adding) = $0 { adding } else { nil } }.first
        }
        #expect(ids(state(diary, at: 9)).firstIndex(of: "adding") == 2)
        #expect(adding(state(diary, at: 9)) == .init(minutes: 540, latest: 540, moment: "Agora", showsTime: true))
        // Ele anda com o relógio, mas a refeição da vez espera a pessoa voltar ao app.
        let later = TodayState(diary, day: today, today: today, tomorrow: days[1], minutes: 540, now: 12 * 60 + 30, opened: nil)
        #expect(later.focus?.id == "breakfast" && adding(later)?.minutes == 750 && adding(later)?.showsTime == false)
        // Ninguém comeu mais tarde do que agora.
        let chosen = TodayState(diary, day: today, today: today, tomorrow: days[1], minutes: 540, opened: nil, adding: 600)
        #expect(adding(chosen)?.minutes == 540)
        let earlier = TodayState(diary, day: today, today: today, tomorrow: days[1], minutes: 540, opened: nil, adding: 420)
        #expect(adding(earlier)?.moment == "Mais cedo" && ids(earlier).firstIndex(of: "adding") == 1)
        // Num dia que passou, vem depois de tudo.
        let past = TodayState(diary, day: today, today: days[1], tomorrow: days[1], minutes: 540, opened: nil)
        #expect(past.stops.last?.id == "adding" && adding(past) == .init(minutes: 1230, latest: 1439, moment: "Quarta", showsTime: false))
    }

    @Test func theFoodOpensTheCardItJoined() throws {
        var diary = started()
        let fruit = Extra(MealOption(name: "Maçã", items: []), at: 12 * 60 + 50)
        diary.save(fruit, on: today)
        #expect(state(diary, at: 13, opened: fruit.key).focus?.id == fruit.key)
        let lunch = try #require(diary.overview(of: today)?.meals.first { $0.id == "lunch" })
        diary.toggleMeal(lunch, on: today, at: 12 * 60 + 40)
        let joined = state(diary, at: 13, opened: fruit.key)
        #expect(joined.focus?.id == "lunch" && joined.stops.count == 6)
        let next = joined.stops.lazy.compactMap { if case .adding(let adding) = $0 { adding } else { nil } }.first
        #expect(next?.moment == "Com o almoço")
    }

    @Test func aDayOfAnotherMonthSaysWhichOne() throws {
        let day = try #require(CalendarDay(key: "2026-11-30"))
        let state = TodayState(started(), day: day, today: today, tomorrow: days[1], minutes: 540, opened: nil)
        #expect(state.title == "Segunda, 30/11" && state.overview != nil)
    }

    @Test func endingSaysWhatIsMissing() throws {
        var diary = started(finish)
        diary.addWater(2500, on: today)
        let vitamins = try #require(diary.overview(of: today)).vitamins
        for vitamin in vitamins.dropFirst() { diary.toggleVitamin(vitamin, on: today) }
        #expect(state(diary).ending == .init(title: "Falta pouco", message: nil))
        diary.addWater(1000, on: today)
        #expect(state(diary).ending?.title == "Só falta uma")
        diary.toggleVitamin(vitamins[0], on: today)
        #expect(state(diary).ending == .init(title: "Dia completo", message: "Amanhã é descanso. Começa às 8h."))
        // Voltar para uma refeição não apaga o fim do dia: ele é a página seguinte.
        #expect(state(diary, opened: "lunch").focus?.id == "lunch" && state(diary, opened: "lunch").ending != nil)
        diary.skipMeal("dinner", on: today)
        #expect(state(diary).ending?.title == "Dia fechado")
    }

    @Test func balanceCountsExtrasAndUpdatesAfterCorrections() throws {
        var diary = started(finish)
        func balance() -> DayBalance { DayBalance(diary.record(of: today)) }
        #expect(balance().result(.calories) == .met)
        #expect(balance().result(.protein) == .met)
        diary.addWater(3250, on: today)
        #expect(balance().difference(.water) == "250 ml abaixo")
        diary.addWater(500, on: today)
        #expect(balance().difference(.water) == "250 ml acima")
        let food = FoodPortion(name: "Iogurte", amount: Amount("100 g"), kcal: 100, proteinG: 18, carbsG: 6, fatG: 0)
        let extra = Extra(MealOption(name: "Iogurte", items: [food]), at: 900)
        diary.save(extra, on: today)
        #expect(balance().result(.calories) == .above(100))
        #expect(balance().insight == "Proteína ficou 18 g acima da meta.")
        diary.remove(extra, on: today)
        #expect(balance().result(.calories) == .met)
        let lunch = try #require(diary.overview(of: today)?.meals.first { $0.id == "lunch" })
        diary.toggleMeal(lunch, on: today)
        #expect(balance().result(.calories) == .partial && balance().unmarked == 1)
        diary.skipMeal(lunch.id, on: today)
        #expect(balance().result(.calories) == .below(Double(lunch.kcal)) && balance().skipped == 1)
    }

    @Test func partialMacrosAndMissingGoalsAreNotShortfalls() {
        var diary = started(finish)
        let food = FoodPortion(name: "Bolo", amount: Amount("1 fatia"), kcal: 170, proteinG: 3)
        diary.save(Extra(MealOption(name: "Bolo", items: [food]), at: 1000), on: today)
        let balance = DayBalance(diary.record(of: today))
        #expect(balance.result(.carbs) == .partial && balance.result(.fat) == .partial)
        #expect(balance.result(.protein) == .above(3))
        #expect(balance.result(.calories) == .above(170))
        let partial = Macros([FoodPortion(name: "Bolo", amount: Amount("1 fatia"), kcal: 170, proteinG: 3, carbsG: 20)])
        #expect(partial.isMinimum(.fat) && !partial.isMinimum(.carbs) && !partial.isMinimum(.protein))
        #expect(DayBalance(Diary().record(of: today)).result(.calories) == .noGoal)
    }

    @Test func repeatedDosesSayTheirMeal() {
        #expect(state(started()).repeatedDoses == ["omega-3/lunch": "almoço", "omega-3/dinner": "jantar"])
    }

    @Test func dayWithoutPlanStillHasWater() {
        var diary = Diary()
        diary.addWater(250, on: today)
        let state = state(diary)
        #expect(state.overview == nil && state.focus == nil && state.ending == nil && state.plans.count < 2)
        #expect(state.waterMl == 250 && state.waterGoalMl == DayPlan.defaultWaterMl)
    }
}

struct PhotoRequestTests {
    private let dishes = (1...8).map { MealOption(name: "Prato \($0)", items: []) }

    @Test func asksForOneImageAtATime() {
        let request = PhotoRequest(missing: dishes)
        #expect(request.batch == Array(dishes.prefix(6)) && request.copyTitle == "Copiar pedido de 6 fotos")
        #expect(request.createTitle == "Criar 4 fotos")
        let some = Array(dishes.prefix(2))
        #expect(PhotoRequest(missing: some, refused: [some[0].slug]).studio == [some[1]])
        #expect(PhotoRequest(missing: some, refused: Set(some.map(\.slug))).studio == some)
        #expect(request.title == "8 pratos sem foto" && PhotoRequest(missing: [dishes[0]]).title == "1 prato sem foto")
        #expect(PhotoRequest(missing: Array(dishes.prefix(6))).copyTitle == "Copiar pedido")
    }

    /// A imagem pode voltar depois de um dos pratos ganhar outra foto: as outras células não podem mudar de prato.
    @Test func cellsKeepTheirDishes() {
        let key = PhotoRequest(missing: dishes).key
        let later = PhotoRequest(missing: dishes.filter { $0 != dishes[1] })
        #expect(later.expected(from: key) == [dishes[0], nil, dishes[2], dishes[3], dishes[4], dishes[5]])
        // Todos os do pedido já têm foto: a imagem é de um pedido novo.
        let rest = PhotoRequest(missing: Array(dishes.suffix(2)))
        #expect(rest.expected(from: key) == Array(dishes.suffix(2)))
        #expect(rest.expected(from: "") == Array(dishes.suffix(2)))
    }
}

struct MealEditorStateTests {
    private let plan = Diet.example.plans[0]
    private func editing(_ index: Int?) -> MealEditorState {
        MealEditorState(index.map { plan.meals[$0] }, in: plan, on: .wednesday)
    }

    @Test func savesOnlyAValidChange() {
        var state = editing(2)
        #expect(!state.hasChanges && !state.canSave)
        state.move(by: 15)
        #expect(state.canSave)
        state.draft.minutes = plan.meals[1].minutes
        #expect(!state.canSave)
        #expect(state.timeNote == .taken("Café da manhã já está às 8h30. Escolha outro horário."))
        #expect(!editing(nil).canSave)
    }

    @Test func vitaminsFollowTheMeal() {
        var state = editing(2)
        #expect(state.timeNote == nil)
        state.move(by: 15)
        #expect(state.timeNote == .vitaminsFollow("Vitamina D3 e Ômega 3 vão junto."))
    }

    @Test func timeStaysInsideTheDay() {
        var state = editing(0)
        state.move(by: -2000)
        #expect(state.draft.minutes == 0)
        state.move(by: 5000)
        #expect(state.draft.minutes == 24 * 60 - 1)
    }

    @Test func balanceCountsTheMealBeingEdited() {
        var state = editing(0)
        #expect(state.balance.hasPrefix("O dia fica com 1.810 kcal"))
        state.draft.dishes = []
        #expect(state.balance.hasPrefix("O dia fica com \(Format.number(1810 - plan.meals[0].options[0].kcal)) kcal"))
    }

    @Test func removalWarnsAboutTodaysMarks() {
        #expect(!editing(0).removalNote(lost: []).contains("marcou"))
        #expect(editing(0).removalNote(lost: ["Almoço"]).hasSuffix("Você já marcou Almoço hoje: as calorias continuam na conta."))
    }

    @Test func offersOnlyDishesItDoesNotHaveAndTracksRenames() {
        var state = editing(2)
        let own = Set(plan.meals[2].options.map(\.slug))
        #expect(state.otherDishes(in: .example).allSatisfy { !own.contains($0.slug) })
        #expect(state.otherDishes(in: nil).isEmpty)
        let old = plan.meals[2].options[0]
        state.draft.dishes[0].name = "Outro nome"
        #expect(state.changedDishes[0].old == old && state.changedDishes[0].new.name == "Outro nome")
    }
}

struct HistoryMonthTests {
    private let today = CalendarDay(key: "2026-12-16")!
    private func day(_ key: String) -> CalendarDay { CalendarDay(key: key)! }
    private func started() -> Diary {
        var diary = Diary()
        diary.use(.example, today: today)
        return diary
    }

    @Test func showsOnlyWeeksThatStarted() {
        let month = HistoryMonth(started(), of: today, today: today)
        // Dezembro de 2026 começa numa terça, e a semana de hoje vai até domingo, 20.
        #expect(month.title == "Dezembro" && month.blanks == 1 && month.cells.count == 20)
        #expect(month.cells[15].record != nil && month.cells[16].record == nil)
        let past = HistoryMonth(started(), of: day("2025-11-10"), today: today)
        #expect(past.title == "Novembro de 2025" && past.cells.count == 30 && past.cells.allSatisfy { $0.record != nil })
        // Na última semana do mês, o domingo pode já ser do outro.
        #expect(HistoryMonth(started(), of: day("2026-12-30"), today: day("2026-12-30")).cells.count == 31)
    }

    @Test func theAverageLeavesOutTodayAndEmptyDays() {
        var diary = started()
        #expect(HistoryMonth(diary, of: today, today: today).average(.water) == nil)
        diary.addWater(2000, on: day("2026-12-14"))
        diary.addWater(3100, on: day("2026-12-10"))
        diary.addWater(250, on: today)
        let month = HistoryMonth(diary, of: today, today: today)
        #expect(month.average(.water) == "média de 2,6 L" && month.average(.calories) == nil)
    }

    @Test func opensTheMonthsWithRecords() {
        var diary = started()
        let month = HistoryMonth(diary, of: today, today: today)
        #expect(month.opening(1, in: diary) == nil && month.opening(-1, in: diary)?.key == "2026-11-30")
        diary.addWater(250, on: day("2026-10-08"))
        let november = HistoryMonth(diary, of: day("2026-11-30"), today: today)
        #expect(november.opening(1, in: diary) == today && november.opening(-1, in: diary)?.key == "2026-10-08")
        #expect(HistoryMonth(diary, of: day("2026-10-08"), today: today).opening(-1, in: diary) == nil)
    }
}
