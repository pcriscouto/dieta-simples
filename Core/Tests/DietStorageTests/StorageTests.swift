import DietDomain
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import DietExchange
@testable import DietStorage

final class StorageTests {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    var file: DiaryFile { DiaryFile(folder: folder) }
    let today = CalendarDay(Date(timeIntervalSince1970: 1_797_000_000), calendar: .current)

    deinit { try? FileManager.default.removeItem(at: folder) }

    func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file.file)
    }

    @Test func savesAndLoads() throws {
        #expect(try file.load() == .diary(Diary()))
        var diary = Diary()
        diary.use(.example, today: today)
        diary.addWater(500, on: today)
        try file.save(diary)
        #expect(try file.load() == .diary(diary))
    }

    @Test func temporaryDishSurvivesReloadOnlyOnItsDay() throws {
        var diary = Diary()
        diary.use(.example, today: today)
        let overview = try #require(diary.overview(of: today))
        let meal = try #require(overview.meals.first)
        let place = OptionIdea.Place(plan: overview.plan.id, meal: meal.meal.id)
        let dish = MealOption(name: "Atum", items: [FoodPortion(name: "Atum", amount: Amount("100 g"), kcal: 120, proteinG: 25)])
        let proposal = try #require(DishProposal(diary, place: place, dish: dish, today: today))
        try #require(diary.use(proposal, as: .once, today: today) != nil)
        try file.save(diary)
        guard case .diary(let loaded) = try file.load() else { Issue.record("Não abriu"); return }
        #expect(loaded.overview(of: today)?.meals.first?.option == dish)
        #expect(loaded.diet == Diet.example)
        let tomorrow = CalendarDay(Date(timeIntervalSince1970: 1_797_086_400), calendar: .current)
        #expect(loaded.overview(of: tomorrow)?.meals.first?.option != dish)
    }

    /// Um arquivo gravado pela primeira versão do app. Se este teste quebrar, quem já usa o app perde a dieta:
    /// converta o formato antigo em `DiaryFile.load` em vez de regravar o arquivo de teste.
    @Test func opensFilesFromTheFirstVersion() throws {
        let url = try #require(Bundle.module.url(forResource: "dieta-v1", withExtension: "json"))
        try write(String(contentsOf: url, encoding: .utf8))
        guard case .diary(let diary) = try file.load() else {
            Issue.record("Não abriu")
            return
        }
        #expect(diary.diet?.plans.count == 3)
        #expect(diary.diet?.week[.monday] == "plan-1")
        #expect(diary.logs["2026-12-16"]?.waterMl == 500)
        #expect(diary.logs["2026-12-16"]?.eaten.map(\.kcal) == [610])
        #expect(diary.logs["2026-12-16"]?.doses.map(\.slot.text) == ["creatina/breakfast"])
    }

    /// Os arquivos e os textos saíram do app nas versões antigas, antes de cada conversão. Nenhum dia pode mudar.
    ///
    /// O da versão 2 tem 40 dias de uso ao acaso, com refeições de nomes parecidos e marcas sem horário.
    @Test(arguments: [("dieta-v1-editada", 1, -12...6), ("dieta-v2", 2, -40...6)])
    func everyDayLooksTheSameAfterTheConversion(name: String, version: Int, offsets: ClosedRange<Int>) throws {
        func fixture(_ type: String) throws -> String {
            try String(contentsOf: #require(Bundle.module.url(forResource: name, withExtension: type)), encoding: .utf8)
        }
        let original = try fixture("json")
        try write(original)
        guard case .diary(let diary) = try file.load() else {
            Issue.record("Não abriu")
            return
        }
        let diet = try #require(diary.diet)
        let seen = summary(of: diary, days: days(offsets)) + (version == 1 ? "" : DietExporter.json(diet) + "\n")
        let expected = try fixture("txt")
        for (now, before) in zip(seen.split(separator: "\n"), expected.split(separator: "\n")) where now != before {
            Issue.record("\(now)\nantes: \(before)")
        }
        #expect(seen.count == expected.count)
        #expect(!diet.source.isEmpty)
        // O arquivo antigo fica guardado, e o novo abre igual.
        try file.save(diary)
        #expect(try file.load() == .diary(diary))
        #expect(try String(contentsOf: folder.appending(path: "dieta-v\(version).json"), encoding: .utf8) == original)
    }

    /// O que uma versão antiga gravou em texto continua escrito do mesmo jeito.
    @Test(arguments: [
        ("150 g", "150 g", 150.0), ("1.500 ml", "1.500 ml", 1500), ("2,5 ovos", "2,5 ovos", 2.5), ("1 L", "1 L", 1),
        ("3", "3", 3), ("a gosto", "a gosto", nil), ("1/2 xícara", "1/2 xícara", nil), ("1 1/2 xícara", "1 1/2 xícara", nil),
        ("0,125 kg", "0,125 kg", nil), ("2 ovos sens cascas", "2 ovos sem casca", 2), ("100g", "100 g", 100),
        ("1000 ml", "1.000 ml", 1000), ("1,5 pote", "1,5 potes", 1.5),
    ])
    func readsAmountsWrittenAsText(saved: String, shown: String, quantity: Double?) throws {
        let amount = try JSONDecoder().decode([Amount].self, from: JSONEncoder().encode([saved]))[0]
        #expect(amount.text == shown && amount.quantity == quantity)
        #expect(try JSONDecoder().decode([Amount].self, from: JSONEncoder().encode([amount])) == [amount])
    }

    @Test func keepsADamagedFile() throws {
        try write("quebrado")
        guard case .damaged(let copy, backup: nil) = try file.load() else {
            Issue.record("Deveria acusar o arquivo")
            return
        }
        #expect(try String(contentsOf: copy, encoding: .utf8) == "quebrado")
        #expect(try file.load() == .diary(Diary()))
    }

    @Test func recoversTheDailyCopyOfADamagedFile() throws {
        var diary = Diary()
        diary.use(.example, today: today)
        try file.save(diary)
        _ = try file.load()
        try write("quebrado")
        guard case .damaged(_, let backup) = try file.load() else {
            Issue.record("Deveria acusar o arquivo")
            return
        }
        #expect(backup == diary)
        // Fechar o app antes da primeira gravação não pode perder a cópia.
        #expect(try file.load() == .diary(diary))
    }

    @Test func activityIsAppendedAndStaysSmall() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let log = ActivityLog(folder: folder)
        log.append("um\n")
        log.append("dois\n")
        #expect(try String(contentsOf: log.file, encoding: .utf8) == "um\ndois\n")
        for _ in 0..<30 { log.append(String(repeating: "x", count: 10_000)) }
        #expect(try Data(contentsOf: log.file).count <= ActivityLog.maxBytes + 20_000)
    }

    @Test func refusesAFileFromANewerVersion() throws {
        try write("{\"version\":99,\"diary\":{}}")
        #expect(throws: DiaryFile.NewerVersion.self) { try self.file.load() }
        #expect(FileManager.default.fileExists(atPath: file.file.path))
    }

    @Test func photosAreReducedReplacedAndRemoved() async throws {
        let photos = PhotoFolder(folder: folder)
        #expect(photos.all().isEmpty)
        let first = try await photos.save(picture(side: 2400), for: "ovos-com-pao")
        #expect(try width(of: first) == PhotoFolder.maxPixels)
        let second = try await photos.save(picture(side: 300), for: "ovos-com-pao")
        #expect(first != second && photos.all() == ["ovos-com-pao": second])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 1)
        // Um arquivo que não é imagem não apaga a foto que já existe.
        await #expect(throws: PhotoFolder.NotAnImage.self) { try await photos.save(Data("x".utf8), for: "ovos-com-pao") }
        #expect(photos.all().count == 1)
        try photos.remove("ovos-com-pao")
        #expect(photos.all().isEmpty)
    }

    /// Uma imagem deitada, metade vermelha e metade azul: o recorte decide qual cor fica.
    @Test func keepsOnlyTheChosenSquare() async throws {
        let size = CGSize(width: 800, height: 400)
        let content = png(width: 800, height: 400) { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
            // No Core Graphics, y = 200 é a metade de cima.
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(x: 400, y: 200, width: 400, height: 200))
        }
        let photos = PhotoFolder(folder: folder)
        var crop = PhotoCrop()
        crop.move(by: CGSize(width: 900, height: 0), frame: 300, in: size)
        let left = try await photos.save(content, crop: crop, for: "prato")
        #expect(try width(of: left) == 400)
        #expect(try color(of: left) == [255, 0, 0])

        crop.setZoom(2, in: size)
        crop.move(by: CGSize(width: -9000, height: 9000), frame: 300, in: size)
        let topRight = try await photos.save(content, crop: crop, for: "prato")
        #expect(try width(of: topRight) == 200)
        #expect(try color(of: topRight) == [0, 0, 255])

        // O que era transparente vira branco, e não preto.
        crop.move(by: CGSize(width: 0, height: -9000), frame: 300, in: size)
        #expect(try color(of: await photos.save(content, crop: crop, for: "prato")) == [255, 255, 255])
    }

    func picture(side: Int) -> Data { png(width: side, height: side) { _ in } }

    func png(width: Int, height: Int, draw: (CGContext) -> Void) -> Data {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(context)
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    /// A cor do meio, arredondada para o JPEG não atrapalhar.
    func color(of url: URL) throws -> [Int] {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return pixel.prefix(3).map { $0 < 8 ? 0 : $0 > 247 ? 255 : Int($0) }
    }

    func width(of url: URL) throws -> Int {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)).width
    }
}
