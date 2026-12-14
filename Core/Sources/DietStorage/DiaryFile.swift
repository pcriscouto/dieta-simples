import DietDomain
import Foundation

/// O diário num único arquivo JSON, com a versão do formato.
///
/// Ao mudar o que é gravado: se um arquivo antigo deixar de abrir, aumente `currentVersion` e converta em `load`.
/// O teste com `dieta-v1.json` acusa quando isso for preciso.
public struct DiaryFile: Sendable {
    public enum Loaded: Equatable, Sendable {
        case diary(Diary)
        /// O arquivo estava danificado e foi guardado neste endereço. `backup` é a cópia do último dia de uso.
        case damaged(keptAt: URL, backup: Diary?)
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
    var backup: URL { folder.appending(path: "dieta-copia.json") }

    public init(folder: URL) { self.folder = folder }

    public func load() throws -> Loaded {
        guard FileManager.default.fileExists(atPath: file.path) else {
            // Depois de uma recuperação, o arquivo só volta a existir na primeira gravação. Até lá, vale a cópia.
            return .diary(readBackup() ?? Diary())
        }
        let data = try Data(contentsOf: file)
        if let found = try? JSONDecoder().decode(Version.self, from: data), found.version > Self.currentVersion {
            throw NewerVersion()
        }
        if let content = try? JSONDecoder().decode(Content.self, from: data) {
            keepDailyCopy(of: data)
            return .diary(content.diary)
        }
        // Nunca grava por cima de um arquivo que não conseguiu ler.
        let copy = folder.appending(path: "dieta-ilegivel-\(UUID().uuidString.prefix(8)).json")
        try FileManager.default.moveItem(at: file, to: copy)
        return .damaged(keptAt: copy, backup: readBackup())
    }

    private func readBackup() -> Diary? {
        (try? JSONDecoder().decode(Content.self, from: Data(contentsOf: backup)))?.diary
    }

    /// Uma por dia, do arquivo que acabou de ser lido sem erro.
    private func keepDailyCopy(of data: Data) {
        let last = try? backup.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        if let last, Calendar.current.isDateInToday(last) { return }
        try? data.write(to: backup, options: .atomic)
    }

    public func save(_ diary: Diary) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(Content(diary: diary)).write(to: file, options: .atomic)
    }
}
