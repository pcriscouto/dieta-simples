import Foundation

/// As últimas ações no app, em texto, só neste iPhone. Serve para descobrir a causa quando um registro some.
struct ActivityLog: Sendable {
    static let maxBytes = 200_000
    let file: URL

    init(folder: URL) { file = folder.appending(path: "atividade.txt") }

    /// Uma falha aqui nunca atrapalha o app.
    func append(_ text: String) {
        guard let handle = try? FileHandle(forWritingTo: file) else {
            try? Data(text.utf8).write(to: file)
            return
        }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return }
        try? handle.write(contentsOf: Data(text.utf8))
        if size > Self.maxBytes, let all = try? Data(contentsOf: file) {
            try? all.suffix(Self.maxBytes / 2).write(to: file, options: .atomic)
        }
    }
}
