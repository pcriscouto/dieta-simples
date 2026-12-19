import CoreGraphics

/// O pedaço quadrado de uma imagem que aparece no círculo do prato.
///
/// O centro é relativo ao tamanho da imagem, então o mesmo recorte vale para a prévia e para o original.
public struct PhotoCrop: Equatable, Sendable {
    public static let maxZoom = 4.0

    /// De 0 a 1 em cada eixo.
    public private(set) var center = CGPoint(x: 0.5, y: 0.5)
    /// 1 usa o maior quadrado que cabe na imagem.
    public private(set) var zoom = 1.0

    public init() {}

    /// O quadrado que mostra inteiro o que foi achado na imagem, com uma folga em volta, sem sair dela.
    /// - Parameter found: em pixels da imagem, como o prato que a visão achou.
    public init(fitting found: CGRect, in size: CGSize, margin: Double = 1.06) {
        let shortest = min(size.width, size.height)
        guard shortest > 0, found.width > 0, found.height > 0 else { return }
        setZoom(shortest / min(max(found.width, found.height) * margin, shortest), in: size)
        setCenter(CGPoint(x: found.midX / size.width, y: found.midY / size.height), in: size)
    }

    public func rect(in size: CGSize) -> CGRect {
        let side = side(in: size)
        return CGRect(
            x: center.x * size.width - side / 2, y: center.y * size.height - side / 2, width: side, height: side)
    }

    /// Acompanha o dedo. `frame` é o lado do quadrado na tela.
    public mutating func move(by translation: CGSize, frame: Double, in size: CGSize) {
        let scale = side(in: size) / frame
        center.x -= translation.width * scale / size.width
        center.y -= translation.height * scale / size.height
        clamp(in: size)
    }

    public mutating func setZoom(_ value: Double, in size: CGSize) {
        zoom = min(max(value, 1), Self.maxZoom)
        clamp(in: size)
    }

    mutating func setCenter(_ point: CGPoint, in size: CGSize) {
        center = point
        clamp(in: size)
    }

    private func side(in size: CGSize) -> Double { min(size.width, size.height) / zoom }

    /// O quadrado nunca sai da imagem, para o círculo nunca ficar com um vazio.
    private mutating func clamp(in size: CGSize) {
        let x = side(in: size) / size.width / 2
        let y = side(in: size) / size.height / 2
        center.x = min(max(center.x, x), 1 - x)
        center.y = min(max(center.y, y), 1 - y)
    }
}
