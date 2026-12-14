import DietGlance
import UIKit

/// A pasta do App Group: o que o app deixa para a extensão, que não enxerga os arquivos dele.
nonisolated enum SharedFolder {
    static let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.liferoutine.dietasimples")

    /// Legível com o iPhone bloqueado, depois do primeiro desbloqueio.
    static func write(_ data: Data, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// As fotos pequenas dos pratos. O mesmo nome é sempre a mesma imagem.
nonisolated struct SharedPhotos {
    static let reminders = SharedPhotos(folder: "lembretes", pixels: 220)
    static let widgets = SharedPhotos(folder: "widgets", pixels: 480)

    let folder: URL?
    /// O lado da imagem gravada.
    let pixels: CGFloat

    private init(folder: String, pixels: CGFloat) {
        self.folder = SharedFolder.url?.appending(path: folder, directoryHint: .isDirectory)
        self.pixels = pixels
    }

    /// No tamanho em que aparece: o iOS troca por um espaço vazio uma imagem maior que o lugar dela.
    func image(_ name: String, size: CGFloat) -> UIImage? {
        guard let folder else { return nil }
        return UIImage(contentsOfFile: folder.appending(path: name).path)?
            .preparingThumbnail(of: CGSize(width: size * 3, height: size * 3))
    }
}

/// O resumo do dia que os widgets desenham.
nonisolated enum GlanceFile {
    private static let url = SharedFolder.url?.appending(path: "resumo.json")

    static func read() -> Glance? {
        url.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Glance.self, from: $0) }
    }

    static func write(_ glance: Glance) throws {
        guard let url else { return }
        try SharedFolder.write(JSONEncoder().encode(glance), to: url)
    }
}

extension URL {
    nonisolated static let today = URL(string: "dieta-simples://hoje")
}
