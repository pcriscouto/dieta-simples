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
        model.addWater(500)
        let day = try #require(model.todayOverview)
        model.toggle(day.meals[0])
        model.toggle(day.vitamins[0])
        let again = open()
        #expect(again.diary == model.diary)
        #expect(again.waterMl == 500)
        #expect(again.todayOverview?.takenCount == 1)
        #expect(again.notice == nil)
    }

    @Test func midnightStartsANewDay() {
        let model = open()
        model.use(.example)
        model.addWater(500)
        #expect(model.tomorrowOverview?.plan.name == "Descanso")
        date = Calendar.current.date(byAdding: .day, value: 1, to: date)!
        model.refresh()
        #expect(model.today.weekday == .thursday)
        #expect(model.waterMl == 0)
        #expect(model.todayOverview?.plan.name == "Descanso")
    }

    @Test func damagedFileStartsOverAndSaysSo() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("quebrado".utf8).write(to: file)
        let model = open()
        #expect(model.notice == .startedOver)
        model.use(.example)
        #expect(open().diet != nil)
    }

    @Test func neverWritesOverAFileItCouldNotOpen() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let newer = Data("{\"version\":99}".utf8)
        try newer.write(to: file)
        let model = open()
        #expect(model.notice == .cannotOpen)
        model.use(.example)
        #expect(try Data(contentsOf: file) == newer)
    }

    @Test func failureToSaveIsShownAndCanBeRetried() throws {
        // Um arquivo no lugar da pasta impede a gravação.
        try Data().write(to: folder)
        let model = open()
        model.use(.example)
        #expect(model.notice == .cannotSave)
        try FileManager.default.removeItem(at: folder)
        model.notice = nil
        model.retry()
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

    @Test func rejectsWhatIsNotAnImage() async {
        let library = PhotoLibrary(folder: folder)
        await #expect(throws: PhotoLibrary.Failure.notAnImage) {
            try await library.set(Data("x".utf8), for: self.dishes[0])
        }
    }
}
