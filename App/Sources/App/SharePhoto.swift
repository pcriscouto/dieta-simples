import UIKit

extension SharedPhotos {
    /// Deixa uma cópia pequena da foto onde a extensão enxerga.
    @MainActor func share(_ image: DishImage?) async -> String? {
        guard let image, let folder else { return nil }
        let name = image.sharedName
        let file = folder.appending(path: name)
        if FileManager.default.fileExists(atPath: file.path) { return name }
        guard let full = await image.load(), let small = await full.byPreparingThumbnail(ofSize: CGSize(width: pixels, height: pixels)),
            let data = small.jpegData(compressionQuality: 0.85), (try? SharedFolder.write(data, to: file)) != nil
        else { return nil }
        return name
    }

    @concurrent func keepOnly(_ used: Set<String>) async {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return }
        for file in files where !used.contains(file.lastPathComponent) { try? FileManager.default.removeItem(at: file) }
    }
}

extension DishImage {
    fileprivate var sharedName: String {
        switch self {
        case .file(let url): url.deletingPathExtension().lastPathComponent + ".jpg"
        case .bundled(let name): name + ".jpg"
        }
    }
}
