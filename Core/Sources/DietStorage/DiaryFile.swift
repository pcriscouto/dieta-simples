import DietDomain
import Foundation

/// O diário num único arquivo JSON, com a versão do formato.
///
/// Ao mudar o que é gravado: se um arquivo antigo deixar de abrir, aumente `currentVersion` e converta em `load`.
/// O teste com `dieta-v1.json` acusa quando isso for preciso.
public struct DiaryFile: Sendable {
    public enum Loaded: Equatable, Sendable {
        case diary(Diary)
        /// O arquivo estava danificado e foi guardado neste endereço.
        case damaged(keptAt: URL)
    }

    /// Gravado por uma versão mais nova do app: não é seguro abrir nem substituir.
    public struct NewerVersion: Error {}

    private struct Version: Decodable { var version: Int }
    private struct Content: Codable {
        var version = DiaryFile.currentVersion
        var diary: Diary
    }

    static let currentVersion = 1
    let folder: URL
    var file: URL { folder.appending(path: "dieta.json") }

    public init(folder: URL) { self.folder = folder }

    public func load() throws -> Loaded {
        guard FileManager.default.fileExists(atPath: file.path) else { return .diary(Diary()) }
        let data = try Data(contentsOf: file)
        if let found = try? JSONDecoder().decode(Version.self, from: data), found.version > Self.currentVersion {
            throw NewerVersion()
        }
        if let content = try? JSONDecoder().decode(Content.self, from: data) { return .diary(content.diary) }
        // Nunca grava por cima de um arquivo que não conseguiu ler.
        let copy = folder.appending(path: "dieta-ilegivel-\(UUID().uuidString.prefix(8)).json")
        try FileManager.default.moveItem(at: file, to: copy)
        return .damaged(keptAt: copy)
    }

    public func save(_ diary: Diary) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(Content(diary: diary)).write(to: file, options: .atomic)
    }
}
