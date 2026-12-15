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

    @Test func focusIsTheOpenedMealOrTheNextOne() {
        let diary = started()
        #expect(state(diary, at: 12).focus?.id == "lunch")
        #expect(state(diary, at: 12, opened: "dinner").focus?.id == "dinner")
        // Uma refeição que não existe mais não deixa a tela vazia.
        #expect(state(diary, at: 12, opened: "sumiu").focus?.id == "lunch")
        // Em outro dia, a hora não importa.
        #expect(state(diary, day: 1, at: 22).focus == state(diary, day: 1, at: 6).focus)
        #expect(state(diary).title == "Quarta, 16" && state(diary).canSwitch && state(diary).ending == nil)
    }

    @Test func endingSaysWhatIsMissing() throws {
        var diary = started(finish)
        diary.addWater(2500, on: today)
        let vitamins = try #require(diary.overview(of: today)).vitamins
        for vitamin in vitamins.dropFirst() { diary.toggleVitamin(vitamin, on: today) }
        #expect(state(diary).ending == .init(title: "Falta pouco", message: "Para fechar o dia: 1 vitamina e 1 L de água."))
        diary.addWater(1000, on: today)
        diary.toggleVitamin(vitamins[0], on: today)
        #expect(state(diary).ending == .init(title: "Dia completo", message: "Amanhã é descanso. Começa às 08:00."))
        // Voltar para uma refeição não apaga o fim do dia: ele é a página seguinte.
        #expect(state(diary, opened: "lunch").focus?.id == "lunch" && state(diary, opened: "lunch").ending != nil)
        diary.skipMeal("dinner", on: today)
        #expect(state(diary).ending?.title == "Dia fechado")
    }

    @Test func repeatedDosesSayTheirMeal() {
        #expect(state(started()).repeatedDoses == ["omega-3/lunch": "almoço", "omega-3/dinner": "jantar"])
    }

    @Test func dayWithoutPlanStillHasWater() {
        var diary = Diary()
        diary.addWater(250, on: today)
        let state = state(diary)
        #expect(state.overview == nil && state.focus == nil && state.ending == nil && !state.canSwitch)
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
        #expect(state.timeNote == .taken("Café da manhã já está às 08:30. Escolha outro horário."))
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
