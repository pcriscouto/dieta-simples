import DietApplication
import DietDomain
import UIKit

/// A foto de um prato: a da pessoa ou da dieta e, na falta delas, uma das que vêm no app com o mesmo nome.
extension PhotoLibrary {
    func image(of dish: MealOption) -> UIImage? {
        url(of: dish).flatMap(ImageCache.image) ?? UIImage(named: "prato-" + dish.slug)
    }
}

/// Evita ler o disco a cada quadro. Um endereço sempre aponta para a mesma imagem, então nada precisa expirar.
private enum ImageCache {
    private static let images = NSCache<NSURL, UIImage>()

    static func image(at url: URL) -> UIImage? {
        if let image = images.object(forKey: url as NSURL) { return image }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        images.setObject(image, forKey: url as NSURL)
        return image
    }
}
