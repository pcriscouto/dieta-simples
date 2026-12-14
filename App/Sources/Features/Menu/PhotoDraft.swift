import UIKit

/// Uma imagem escolhida que ainda não foi salva.
struct PhotoDraft: Identifiable {
    let id = UUID()
    let content: Data
    /// Menor que o original, só para mostrar.
    let image: UIImage

    init?(_ content: Data?) async {
        guard let content, let image = await UIImage.reduced(from: content, maxPixels: 1600) else { return nil }
        self.content = content
        self.image = image
    }
}
