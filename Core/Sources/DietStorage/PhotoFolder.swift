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

    /// Reduz, grava e apaga a foto anterior do prato.
    public func save(_ content: Data, for slug: String) async throws -> URL {
        let jpeg = try Self.reduced(content)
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

    private static func reduced(_ content: Data) throws -> Data {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        let result = NSMutableData()
        guard let source = CGImageSourceCreateWithData(content as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            let destination = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw NotAnImage() }
        CGImageDestinationAddImage(
            destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw NotAnImage() }
        return result as Data
    }
}
