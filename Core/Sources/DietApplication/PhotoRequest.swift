import DietDomain

/// O pedido de uma imagem com vários pratos sem foto, e a volta dela.
public struct PhotoRequest: Equatable {
    public let missing: [MealOption]
    /// Os que cabem numa imagem.
    public let batch: [MealOption]
    /// Os que o iOS cria de uma vez.
    public let studio: [MealOption]

    /// - Parameter refused: os nomes (`slug`) que o iOS recusou. Ficam por último, para não travar os outros.
    public init(missing: [MealOption], refused: Set<String> = []) {
        self.missing = missing
        batch = Array(missing.prefix(PhotoGrid.capacity))
        let accepted = missing.filter { !refused.contains($0.slug) }
        studio = Array((accepted.isEmpty ? missing : accepted).prefix(PhotoGrid.studioCapacity))
    }

    /// O que guardar ao copiar o pedido, para reconhecer a imagem quando ela voltar.
    public var key: String { batch.map(\.slug).joined(separator: "\n") }

    /// O prato de cada célula da imagem. `nil` é um prato que já ganhou outra foto: a célula dele fica de fora.
    ///
    /// - Parameter key: a do último pedido copiado. Vale enquanto algum dos pratos dele ainda estiver sem foto.
    public func expected(from key: String) -> [MealOption?] {
        let dishes = key.split(separator: "\n").map { slug in missing.first { $0.slug == slug } }
        return dishes.contains { $0 != nil } ? dishes : batch
    }

    public var title: String { missing.count.counted("prato sem foto", "pratos sem foto") }

    public var createTitle: String {
        studio.count == 1 ? "Criar foto" : "Criar \(studio.count) fotos"
    }

    public var copyTitle: String {
        missing.count > batch.count ? "Copiar pedido de \(batch.count) fotos" : "Copiar pedido"
    }

    public var explanation: String {
        switch missing.count {
        case 1: "Cole o pedido na sua IA, salve a imagem e adicione aqui."
        case ...PhotoGrid.capacity:
            "Cole o pedido na sua IA. Ela cria uma imagem com todos, e o app separa as fotos."
        default:
            "Cole o pedido na sua IA. Ela cria uma imagem com \(batch.count) pratos, e o app separa as fotos. Depois é só repetir com os outros."
        }
    }
}
