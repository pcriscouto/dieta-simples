import DietDomain
import DietExchange
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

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
        #expect(diary.logs["2026-12-16"]?.eaten["lunch"]?.kcal == 610)
        #expect(diary.logs["2026-12-16"]?.taken == ["creatina/breakfast"])
    }

    @Test func keepsADamagedFile() throws {
        try write("quebrado")
        guard case .damaged(let copy) = try file.load() else {
            Issue.record("Deveria acusar o arquivo")
            return
        }
        #expect(try String(contentsOf: copy, encoding: .utf8) == "quebrado")
        #expect(try file.load() == .diary(Diary()))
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

    func picture(side: Int) -> Data {
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    func width(of url: URL) throws -> Int {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)).width
    }
}
