import CoreGraphics

/// Vários pratos em uma imagem só, um por célula, na ordem da lista.
///
/// Nos testes com o ChatGPT, pedir uma grade funcionou de primeira; pedir imagens separadas, não.
public struct PhotoGrid: Equatable, Sendable {
    /// Com mais pratos por imagem, cada foto fica pequena demais para a tela Hoje.
    public static let capacity = 6

    public let columns: Int
    public let rows: Int

    public init(dishes: Int) { (columns, rows) = dishes > 1 ? (3, 2) : (1, 1) }

    public var cells: Int { columns * rows }

    /// O recorte da célula, um pouco mais justo que ela para tirar a sobra de fundo.
    public func crop(of index: Int, in size: CGSize) -> PhotoCrop {
        guard cells > 1 else { return PhotoCrop() }
        let cell = CGSize(width: size.width / Double(columns), height: size.height / Double(rows))
        var crop = PhotoCrop()
        crop.setZoom(min(size.width, size.height) / min(cell.width, cell.height) * 1.04, in: size)
        crop.setCenter(
            CGPoint(
                x: (Double(index % columns) + 0.5) / Double(columns), y: (Double(index / columns) + 0.5) / Double(rows)),
            in: size)
        return crop
    }
}
