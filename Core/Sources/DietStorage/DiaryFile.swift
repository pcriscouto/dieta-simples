import DietDomain
import Foundation

/// O diário num único arquivo JSON, com a versão do formato.
///
/// Ao mudar o que é gravado: se um arquivo antigo deixar de abrir, aumente `currentVersion` e converta em `read`.
/// Os testes com `dieta-v*.json` acusam quando isso for preciso.
///
/// - Versão 1: uma dieta só, e os cardápios dos últimos dias fixados em `past` (`DiaryV1`).
/// - Versão 2: a dieta em versões com data; quantidades e chaves das marcas em texto (`DiaryV2`).
/// - Versão 3: quantidades com valor e unidade; marcas com campos e o prato inteiro.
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

    static let currentVersion = 3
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
        let version = Self.version(of: data)
        if let version, version > Self.currentVersion { throw NewerVersion() }
        if let diary = Self.read(data) {
            if let version, version < Self.currentVersion { keepOriginal(data, version: version) }
            keepDailyCopy(of: data)
            return .diary(diary)
        }
        // Nunca grava por cima de um arquivo que não conseguiu ler.
        let copy = folder.appending(path: "dieta-ilegivel-\(UUID().uuidString.prefix(8)).json")
        try FileManager.default.moveItem(at: file, to: copy)
        return .damaged(keptAt: copy, backup: readBackup())
    }

    private func readBackup() -> Diary? { (try? Data(contentsOf: backup)).flatMap(Self.read) }

    private static func version(of data: Data) -> Int? { (try? JSONDecoder().decode(Version.self, from: data))?.version }

    /// De qualquer versão conhecida. `nil` quando o arquivo está danificado.
    private static func read(_ data: Data) -> Diary? {
        switch version(of: data) {
        case 1: (try? JSONDecoder().decode(DiaryV1.Content.self, from: data))?.diary.converted.converted
        case 2: (try? JSONDecoder().decode(DiaryV2.Content.self, from: data))?.diary.converted
        case currentVersion: (try? JSONDecoder().decode(Content.self, from: data))?.diary
        default: nil
        }
    }

    /// O arquivo de antes de uma conversão, para dar para voltar. O primeiro é o que vale.
    private func keepOriginal(_ data: Data, version: Int) {
        let copy = folder.appending(path: "dieta-v\(version).json")
        if !FileManager.default.fileExists(atPath: copy.path) { try? data.write(to: copy, options: .atomic) }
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
