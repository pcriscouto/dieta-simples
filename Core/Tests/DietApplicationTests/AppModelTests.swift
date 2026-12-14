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
}
