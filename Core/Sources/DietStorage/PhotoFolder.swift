import DietDomain
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// As fotos dos pratos, uma por prato. A própria pasta é o índice: `frango-com-arroz~1A2B3C4D.jpg`.
///
/// O sufixo muda a cada troca, então um endereço sempre aponta para a mesma imagem.
public struct PhotoFolder: Sendable {
    public struct NotAnImage: Error {}

    static let maxPixels = 1000
    let folder: URL

    public init(folder: URL) { self.folder = folder }

    /// Nome do prato (slug) → foto.
    public func all() -> [String: URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.reduce(into: [:]) { photos, name in
            let parts = name.split(separator: "~")
            if parts.count == 2 { photos[String(parts[0])] = folder.appending(path: name) }
        }
    }

    /// Recorta, reduz, grava e apaga a foto anterior do prato.
    public func save(_ content: Data, crop: PhotoCrop = PhotoCrop(), for slug: String) async throws -> URL {
        let jpeg = try Self.reduced(content, to: crop)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let old = all()[slug]
        let new = folder.appending(path: "\(slug)~\(UUID().uuidString.prefix(8)).jpg")
        try jpeg.write(to: new, options: .atomic)
        if let old { try? FileManager.default.removeItem(at: old) }
        return new
    }

    public func remove(_ slug: String) throws {
        if let photo = all()[slug] { try FileManager.default.removeItem(at: photo) }
    }

    /// Só o recorte, em quadrado, sem transparência e com no máximo `maxPixels` de lado.
    private static func reduced(_ content: Data, to crop: PhotoCrop) throws -> Data {
        guard let source = CGImageSourceCreateWithData(content as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Double,
            let height = properties[kCGImagePropertyPixelHeight] as? Double, width > 0, height > 0
        else { throw NotAnImage() }
        // O bastante para o recorte, e não a imagem inteira, chegar a `maxPixels`.
        let needed = Double(maxPixels) * max(width, height) / min(width, height) * crop.zoom
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(min(needed.rounded(.up), max(width, height))),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw NotAnImage()
        }
        let size = CGSize(width: image.width, height: image.height)
        let rect = crop.rect(in: size)
        let side = max(1, min(Int(rect.width.rounded()), maxPixels))
        let result = NSMutableData()
        guard
            let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
            let destination = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw NotAnImage() }
        let scale = Double(side) / rect.width
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.interpolationQuality = .high
        // O Core Graphics conta o eixo vertical de baixo para cima.
        context.draw(
            image,
            in: CGRect(
                x: -rect.minX * scale, y: -(size.height - rect.maxY) * scale,
                width: size.width * scale, height: size.height * scale))
        guard let square = context.makeImage() else { throw NotAnImage() }
        CGImageDestinationAddImage(
            destination, square, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw NotAnImage() }
        return result as Data
    }
}
