import DietDomain
import DietExchange
import Foundation
import Testing

@testable import DietApplication

@MainActor final class AppModelTests {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    var file: URL { folder.appending(path: "dieta.json") }
    var date = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!

    deinit { try? FileManager.default.removeItem(at: folder) }

    func open() -> AppModel { AppModel(folder: folder, now: { [unowned self] in date }) }

    @Test func everythingIsThereAfterReopening() throws {
        let model = open()
        model.edit("") { $0.use(.example, today: $1) }
        model.edit("") { $0.addWater(500, on: $1) }
        let day = try #require(model.todayOverview)
        model.edit("") { $0.toggleMeal(day.meals[0], on: $1) }
        model.edit("") { $0.toggleVitamin(day.vitamins[0], on: $1) }
        model.flush()
        let again = open()
        #expect(again.diary == model.diary)
        #expect(again.todayOverview?.waterMl == 500)
        #expect(again.todayOverview?.takenCount == 1)
        #expect(again.notice == nil)
    }

    @Test func skippingAndEatingSomethingElseAreKeptAndCanBeUndone() throws {
        let model = open()
        model.edit("") { $0.use(.example, today: $1) }
        func lunch(_ model: AppModel) throws -> DayOverview.MealEntry {
            try #require(model.todayOverview?.meals.first { $0.id == "lunch" })
        }
        let pizza = MealOption(name: "Pizza", items: [FoodPortion(name: "Pizza", amount: Amount("1 porção"), kcal: 800, proteinG: 0)])
        let planned = try lunch(model).option
        model.edit("") { $0.skipMeal("lunch", on: $1) }
        #expect(try lunch(model).isSkipped)
        let skipped = try lunch(model)
        model.edit("") { $0.eat(pizza, insteadOf: skipped, on: $1) }
        model.flush()

        let again = open()
        #expect(try !lunch(again).isSkipped && lunch(again).dish == pizza)
        #expect(again.todayOverview?.kcalEaten == 800)
        #expect(again.diary.otherDishes() == [pizza])
        #expect(try lunch(again).option == planned)
        let eaten = try lunch(again)
        again.edit("") { $0.toggleMeal(eaten, on: $1) }
        #expect(try !lunch(again).isSettled && again.todayOverview?.kcalEaten == 0)

        // Pelo aviso: pulou e depois respondeu que comeu.
        again.edit("", dayKey: again.today.key) { $0.skipMeal("lunch", on: $1) }
        #expect(try lunch(again).isSkipped)
        again.edit("", dayKey: again.today.key) { $0.complete(meal: "lunch", vitamins: [], on: $1) }
        #expect(try lunch(again).isEaten && !lunch(again).isSkipped)
        again.edit("") { $0.skipMeal("lunch", on: $1) }
        let skippedAgain = try lunch(again)
        again.edit("") { $0.toggleMeal(skippedAgain, on: $1) }
        #expect(again.diary.logs.isEmpty)
    }

    /// Muitos toques seguidos viram poucas gravações, e a última é a que fica.
    @Test func quickTapsEndUpSavedInOrder() {
        let model = open()
        model.edit("") { $0.use(.example, today: $1) }
        for _ in 0..<200 { model.edit("") { $0.addWater(10, on: $1) } }
        model.edit("") { $0.addWater(-500, on: $1) }
        model.flush()
        #expect(open().diary == model.diary)
        #expect(open().todayOverview?.waterMl == 1500)
    }

    @Test func midnightStartsANewDay() {
        let model = open()
        model.edit("") { $0.use(.example, today: $1) }
        model.edit("") { $0.addWater(500, on: $1) }
        #expect(model.diary.overview(of: CalendarDay.days(1...1, from: date, calendar: .current)[0])?.plan.name == "Descanso")
        date = Calendar.current.date(byAdding: .day, value: 1, to: date)!
        model.refresh()
        #expect(model.today.weekday == .thursday)
        #expect(model.todayOverview?.waterMl == 0)
        #expect(model.todayOverview?.plan.name == "Descanso")
    }

    @Test func yesterdayCanBeCorrected() throws {
        let model = open()
        model.edit("") { $0.use(.example, today: $1) }
        #expect(model.recent.count == 7 && model.recent.last == model.today)
        let yesterday = model.recent[5]
        let meal = try #require(model.todayState(on: yesterday, opened: nil).focus)
        model.edit("") { diary, _ in diary.toggleMeal(meal, on: yesterday) }
        #expect(model.diary.overview(of: yesterday)?.eatenCount == 1)
        #expect(model.todayOverview?.eatenCount == 0)
    }

    @Test func remindersFollowTheDiaryAndAnswersMarkTheRightDay() throws {
        var sent: [Reminder] = []
        let model = AppModel(folder: folder, now: { [unowned self] in date })
        model.observe { sent = $0.reminders }
        model.edit("") { $0.use(.example, today: $1) }
        #expect(sent.isEmpty)
        model.edit("") { diary, _ in diary.setReminders(true) }
        let lunch = try #require(sent.first)
        #expect(lunch.meal == "lunch" && lunch.vitamins.count == 2)
        // Responde à meia-noite e meia: conta para o dia do aviso.
        date = Calendar.current.date(byAdding: .minute, value: 12 * 60 + 30, to: date)!
        model.edit("", dayKey: lunch.day.key) { $0.complete(meal: lunch.meal, vitamins: lunch.vitamins, on: $1) }
        model.edit("", dayKey: lunch.day.key) { $0.complete(meal: lunch.meal, vitamins: lunch.vitamins, on: $1) }
        let wednesday = try #require(model.diary.overview(of: lunch.day))
        #expect(wednesday.eatenCount == 1 && wednesday.takenCount == 2)
        #expect(model.today.weekday == .thursday && model.todayOverview?.eatenCount == 0)
        #expect(sent.allSatisfy { $0.day != lunch.day })
        model.edit("") { diary, _ in diary.adjustReminders { $0.style = .live } }
        model.edit("") { diary, _ in diary.setReminders(false) }
        #expect(sent.isEmpty)
        model.flush()
        #expect(open().diary.wantsReminders == false)
        #expect(open().diary.reminderSettings.style == .live)
    }

    @Test func effectsHearEveryChangeInOrder() throws {
        let model = open()
        var heard: [String] = []
        model.observe { heard.append("1 \($0.cause) \($0.changedDiet)") }
        model.observe { heard.append("2 \($0.diary.waterMl(on: model.today))") }
        model.edit("dieta") { $0.use(.example, today: $1) }
        model.edit("água") { $0.addWater(250, on: $1) }
        model.refresh()
        #expect(heard == ["1 edited(\"dieta\") true", "2 0", "1 edited(\"água\") false", "2 250", "1 refreshed false", "2 250"])
        model.flush()
        open().flush()
        let notes = try String(contentsOf: folder.appending(path: "atividade.txt"), encoding: .utf8).split(separator: "\n")
        #expect(notes.suffix(2).first?.contains(" água | ") == true && notes.last?.contains(" abriu | ") == true)
    }

    /// Sem ter lido o diário, um efeito apagaria avisos que ainda valem.
    @Test func effectsStayQuietWithoutTheDiary() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{\"version\":99}".utf8).write(to: file)
        let model = open()
        model.observe { _ in Issue.record("Não deveria rodar") }
        model.refresh()
        model.edit("água") { $0.addWater(250, on: $1) }
    }

    @Test func previewChangesNothing() throws {
        let model = open()
        model.edit("") { $0.use(.example, today: $1) }
        let creatine = try #require(model.todayOverview?.vitamins.first)
        #expect(model.preview { $0.removeVitamin(creatine.vitamin, today: $1) }.isEmpty)
        model.edit("") { $0.toggleVitamin(creatine, on: $1) }
        let before = model.diary
        #expect(model.preview { $0.removeVitamin(creatine.vitamin, today: $1) }.count == 1)
        #expect(model.diary == before)
    }

    @Test func damagedFileStartsOverAndSaysSo() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("quebrado".utf8).write(to: file)
        let model = open()
        #expect(model.notice == .startedOver)
        model.edit("") { $0.use(.example, today: $1) }
        model.flush()
        #expect(open().diet != nil)
    }

    @Test func neverWritesOverAFileItCouldNotOpen() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let newer = Data("{\"version\":99}".utf8)
        try newer.write(to: file)
        let model = open()
        #expect(model.notice == .cannotOpen)
        model.edit("") { $0.use(.example, today: $1) }
        model.flush()
        #expect(try Data(contentsOf: file) == newer)
    }

    @Test func failureToSaveIsShownAndCanBeRetried() throws {
        // Um arquivo no lugar da pasta impede a gravação.
        try Data().write(to: folder)
        let model = open()
        model.edit("") { $0.use(.example, today: $1) }
        model.flush()
        #expect(model.notice == .cannotSave)
        try FileManager.default.removeItem(at: folder)
        model.notice = nil
        model.retry()
        model.flush()
        #expect(model.notice == nil)
        #expect(open().diet != nil)
    }
}

@MainActor final class PhotoLibraryTests {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    /// Um PNG de 1 × 1.
    nonisolated static let pixel = Data(
        base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
    let dishes = ["ok", "falha"].map {
        MealOption(name: "Prato \($0)", items: [], imageURL: URL(string: "https://exemplo.com/\($0).png"))
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    @Test func downloadsWhatIsMissingAndToleratesFailures() async {
        let library = PhotoLibrary(folder: folder) { $0.lastPathComponent == "ok.png" ? Self.pixel : nil }
        library.download(for: dishes)
        await library.downloading?.value
        #expect(library.url(of: dishes[0]) != nil)
        #expect(library.url(of: dishes[1]) == nil)
        // A pasta é o índice: outra biblioteca encontra as mesmas fotos.
        #expect(PhotoLibrary(folder: folder).url(of: dishes[0]) == library.url(of: dishes[0]))
        library.remove(dishes[0])
        #expect(library.url(of: dishes[0]) == nil)
    }

    @Test func oneImageFillsSeveralDishes() async throws {
        let library = PhotoLibrary(folder: folder)
        try await library.set(Self.pixel, crops: dishes.map { ($0, PhotoCrop()) })
        #expect(dishes.allSatisfy { library.url(of: $0) != nil })
        #expect(library.url(of: dishes[0]) != library.url(of: dishes[1]))
    }

    @Test func rejectsWhatIsNotAnImage() async {
        let library = PhotoLibrary(folder: folder)
        await #expect(throws: PhotoLibrary.Failure.notAnImage) {
            try await library.set(Data("x".utf8), for: self.dishes[0])
        }
    }

    /// Uma marca só sai quando a própria pessoa a desmarca, seja qual for a ordem dos toques ou das reaberturas.
    @Test(arguments: 1...20) func nothingElseRemovesAMark(seed: UInt64) throws {
        var random = Seeded(state: seed)
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let custom = ProcessInfo.processInfo.environment["DIETA_TESTE"].flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }
        var model = AppModel(folder: folder)
        let diet = try custom.map { try DietImporter.read($0) } ?? .example
        model.edit("") { $0.use(diet, today: $1) }
        var taken = 0
        for _ in 0..<150 {
            let day = try #require(model.todayOverview)
            let meal = try #require(day.meals.randomElement(using: &random))
            let plan = try #require(model.diet?.plans.randomElement(using: &random))
            var expected = taken
            switch Int.random(in: 0..<11, using: &random) {
            case 0, 1:
                guard let vitamin = day.vitamins.randomElement(using: &random) else { continue }
                expected += vitamin.isTaken ? -1 : 1
                model.edit("") { $0.toggleVitamin(vitamin, on: $1) }
            case 2: model.edit("") { $0.toggleMeal(meal, on: $1) }
            case 3: model.edit("") { $0.skipMeal(meal.id, on: $1) }
            case 4: model.edit("") { $0.eat(meal.option, insteadOf: meal, on: $1) }
            case 5: model.edit("") { $0.choose(option: meal.meal.options.count - 1, for: meal, on: $1) }
            case 6: model.edit("") { $0.usePlan(plan.id, onlyOn: $1) }
            case 7: model.edit("") { $0.assignPlan(plan.id, to: $1.weekday, today: $1) }
            case 8: model.edit("") { $0.prefer(option: 0, meal: meal.meal.id, plan: day.plan.id, today: $1) }
            case 9: model.edit("", dayKey: model.today.key) { $0.complete(meal: meal.id, vitamins: [], on: $1) }
            default:
                model.flush()
                model = AppModel(folder: folder)
            }
            taken = model.diary.logs[model.today.key]?.doses.count ?? 0
            #expect(taken == expected)
        }
    }
}

private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 29)
    }
}
