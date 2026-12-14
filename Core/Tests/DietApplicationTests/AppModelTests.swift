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
        model.use(.example)
        model.addWater(500, on: model.today)
        let day = try #require(model.todayOverview)
        model.toggle(day.meals[0], on: model.today)
        model.toggle(day.vitamins[0], on: model.today)
        model.flush()
        let again = open()
        #expect(again.diary == model.diary)
        #expect(again.todayOverview?.waterMl == 500)
        #expect(again.todayOverview?.takenCount == 1)
        #expect(again.notice == nil)
    }

    @Test func skippingAndEatingSomethingElseAreKeptAndCanBeUndone() throws {
        let model = open()
        model.use(.example)
        func lunch(_ model: AppModel) throws -> DayOverview.MealEntry {
            try #require(model.todayOverview?.meals.first { $0.id == "lunch" })
        }
        let pizza = MealOption(name: "Pizza", items: [FoodPortion(name: "Pizza", amount: Amount("1 porção"), kcal: 800, proteinG: 0)])
        let planned = try lunch(model).option
        model.skip(try lunch(model), on: model.today)
        #expect(try lunch(model).isSkipped)
        model.eat(pizza, insteadOf: try lunch(model), on: model.today)
        model.flush()

        let again = open()
        #expect(try !lunch(again).isSkipped && lunch(again).dish == pizza)
        #expect(again.todayOverview?.kcalEaten == 800)
        #expect(again.diary.otherDishes() == [pizza])
        #expect(try lunch(again).option == planned)
        again.toggle(try lunch(again), on: again.today)
        #expect(try !lunch(again).isSettled && again.todayOverview?.kcalEaten == 0)

        // Pelo aviso: pulou e depois respondeu que comeu.
        again.skip(meal: "lunch", dayKey: again.today.key)
        #expect(try lunch(again).isSkipped)
        again.complete(meal: "lunch", vitamins: [], dayKey: again.today.key)
        #expect(try lunch(again).isEaten && !lunch(again).isSkipped)
        again.skip(try lunch(again), on: again.today)
        again.toggle(try lunch(again), on: again.today)
        #expect(again.diary.logs.isEmpty)
    }

    /// Muitos toques seguidos viram poucas gravações, e a última é a que fica.
    @Test func quickTapsEndUpSavedInOrder() {
        let model = open()
        model.use(.example)
        for _ in 0..<200 { model.addWater(10, on: model.today) }
        model.addWater(-500, on: model.today)
        model.flush()
        #expect(open().diary == model.diary)
        #expect(open().todayOverview?.waterMl == 1500)
    }

    @Test func midnightStartsANewDay() {
        let model = open()
        model.use(.example)
        model.addWater(500, on: model.today)
        #expect(model.tomorrowOverview?.plan.name == "Descanso")
        date = Calendar.current.date(byAdding: .day, value: 1, to: date)!
        model.refresh()
        #expect(model.today.weekday == .thursday)
        #expect(model.todayOverview?.waterMl == 0)
        #expect(model.todayOverview?.plan.name == "Descanso")
    }

    @Test func yesterdayCanBeCorrected() throws {
        let model = open()
        model.use(.example)
        #expect(model.recent.count == 7 && model.recent.last == model.today)
        let yesterday = model.recent[5]
        let meal = try #require(model.nextMeal(on: yesterday))
        model.toggle(meal, on: yesterday)
        #expect(model.diary.overview(of: yesterday)?.eatenCount == 1)
        #expect(model.todayOverview?.eatenCount == 0)
    }

    @Test func remindersFollowTheDiaryAndAnswersMarkTheRightDay() throws {
        var sent: [Reminder] = []
        let model = AppModel(folder: folder, now: { [unowned self] in date }, remind: { sent = $0 })
        model.use(.example)
        #expect(sent.isEmpty)
        model.setReminders(true)
        let lunch = try #require(sent.first)
        #expect(lunch.meal == "lunch" && lunch.vitamins.count == 2)
        // Responde à meia-noite e meia: conta para o dia do aviso.
        date = Calendar.current.date(byAdding: .minute, value: 12 * 60 + 30, to: date)!
        model.complete(meal: lunch.meal, vitamins: lunch.vitamins, dayKey: lunch.day.key)
        model.complete(meal: lunch.meal, vitamins: lunch.vitamins, dayKey: lunch.day.key)
        let wednesday = try #require(model.diary.overview(of: lunch.day))
        #expect(wednesday.eatenCount == 1 && wednesday.takenCount == 2)
        #expect(model.today.weekday == .thursday && model.todayOverview?.eatenCount == 0)
        #expect(sent.allSatisfy { $0.day != lunch.day })
        model.setReminders(false)
        #expect(sent.isEmpty)
        model.flush()
        #expect(open().diary.wantsReminders == false)
    }

    @Test func damagedFileStartsOverAndSaysSo() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("quebrado".utf8).write(to: file)
        let model = open()
        #expect(model.notice == .startedOver)
        model.use(.example)
        model.flush()
        #expect(open().diet != nil)
    }

    @Test func neverWritesOverAFileItCouldNotOpen() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let newer = Data("{\"version\":99}".utf8)
        try newer.write(to: file)
        let model = open()
        #expect(model.notice == .cannotOpen)
        model.use(.example)
        model.flush()
        #expect(try Data(contentsOf: file) == newer)
    }

    @Test func failureToSaveIsShownAndCanBeRetried() throws {
        // Um arquivo no lugar da pasta impede a gravação.
        try Data().write(to: folder)
        let model = open()
        model.use(.example)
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
        model.use(try custom.map { try DietImporter.read($0) } ?? .example)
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
                model.toggle(vitamin, on: model.today)
            case 2: model.toggle(meal, on: model.today)
            case 3: model.skip(meal, on: model.today)
            case 4: model.eat(meal.option, insteadOf: meal, on: model.today)
            case 5: model.swapOption(of: meal, on: model.today)
            case 6: model.usePlan(plan, onlyOn: model.today)
            case 7: model.assign(plan, to: model.today.weekday)
            case 8: model.prefer(0, for: meal.meal, in: day.plan)
            case 9: model.complete(meal: meal.id, vitamins: [], dayKey: model.today.key)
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
