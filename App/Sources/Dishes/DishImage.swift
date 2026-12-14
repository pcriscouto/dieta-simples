import DietApplication
import DietDomain
import ImageIO
import UIKit

/// De onde vem a foto de um prato: a da pessoa ou da dieta e, na falta delas, uma das que vêm no app com o mesmo nome.
enum DishImage: Hashable, Sendable {
    case file(URL)
    case bundled(String)

    /// O maior prato do app, na tela mais densa. Decodificar além disso só gastaria memória.
    private static let maxPixels = 640
    private static let cache = NSCache<NSString, UIImage>()

    /// Procurar uma imagem que não existe custa caro, e a resposta nunca muda.
    private static var bundled: [String: Bool] = [:]

    fileprivate static func isBundled(_ name: String) -> Bool {
        if let known = bundled[name] { return known }
        let exists = UIImage(named: name) != nil
        bundled[name] = exists
        return exists
    }

    /// Um endereço sempre aponta para a mesma imagem, então nada precisa expirar.
    private var key: NSString {
        switch self {
        case .file(let url): url.path as NSString
        case .bundled(let name): name as NSString
        }
    }

    /// Pronta para desenhar; `nil` se ainda não foi carregada.
    var loaded: UIImage? { Self.cache.object(forKey: key) }

    /// Lê e decodifica fora da thread principal, para a rolagem nunca esperar uma foto.
    @discardableResult func load() async -> UIImage? {
        if let loaded { return loaded }
        let image: UIImage? =
            switch self {
            case .file(let url): await UIImage.reduced(from: url, maxPixels: Self.maxPixels)
            case .bundled(let name): await UIImage(named: name)?.byPreparingForDisplay()
            }
        if let image { Self.cache.setObject(image, forKey: key) }
        return image
    }
}

extension UIImage {
    /// Decodifica fora da thread principal, já no tamanho em que vai aparecer.
    @concurrent nonisolated static func reduced(from content: Data, maxPixels: Int) async -> UIImage? {
        decode(CGImageSourceCreateWithData(content as CFData, nil), maxPixels: maxPixels)
    }

    @concurrent nonisolated static func reduced(from file: URL, maxPixels: Int) async -> UIImage? {
        decode(CGImageSourceCreateWithURL(file as CFURL, nil), maxPixels: maxPixels)
    }

    private nonisolated static func decode(_ source: CGImageSource?, maxPixels: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let source, let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image)
    }
}

extension PhotoLibrary {
    /// Só diz qual é a foto; não lê nem decodifica nada.
    func image(of dish: MealOption) -> DishImage? {
        if let url = url(of: dish) { return .file(url) }
        let name = "prato-" + dish.slug
        return DishImage.isBundled(name) ? .bundled(name) : nil
    }

    /// Deixa as fotos prontas antes de aparecerem.
    func preload(_ dishes: [MealOption]) async {
        for dish in dishes {
            guard !Task.isCancelled else { return }
            await image(of: dish)?.load()
        }
    }
}
