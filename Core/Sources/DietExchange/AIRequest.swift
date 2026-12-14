import DietDomain
import Foundation

/// O texto que a pessoa copia e cola na IA dela. Os textos ficam em `Resources`.
public enum AIRequest: CaseIterable, Sendable {
    case transcribe, create, adjust

    public func text(for diet: Diet?) -> String {
        Resource.text("pedido").replacing("{{TAREFA}}", with: task(for: diet))
    }

    static func isRequest(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(Resource.text("pedido").prefix { $0 != "\n" })
    }

    private func task(for diet: Diet?) -> String {
        switch self {
        case .transcribe: Resource.text("pedido-passar")
        case .create: Resource.text("pedido-criar")
        case .adjust:
            Resource.text("pedido-ajustar")
                + (diet.map { "\n\n```json\n\(DietExporter.json($0))\n```" + DietExporter.manualVitamins($0) } ?? "")
        }
    }

    /// Pedido de uma imagem só, com até `PhotoGrid.capacity` pratos; `PhotoGrid` sabe recortar o resultado.
    public static func photos(of dishes: [MealOption]) -> String {
        let dishes = dishes.prefix(PhotoGrid.capacity)
        let grid = PhotoGrid(dishes: dishes.count)
        let list = dishes.enumerated().map { index, dish in
            (grid.cells > 1 ? "\(index + 1). " : "") + "\(dish.name): "
                + dish.items.map(\.name.lowercasedFirst).joinedInPortuguese
        }
        let empty =
            switch grid.cells - dishes.count {
            case 0: ""
            case 1: " A última célula fica vazia, só com o fundo."
            case let count: " As últimas \(count) células ficam vazias, só com o fundo."
            }
        return Resource.text(grid.cells > 1 ? "pedido-fotos" : "pedido-foto")
            .replacing("{{QUANTOS}}", with: "\(dishes.count)")
            .replacing("{{COLUNAS}}", with: "\(grid.columns)")
            .replacing("{{LINHAS}}", with: "\(grid.rows)")
            .replacing("{{CELULAS}}", with: "\(grid.cells)")
            .replacing("{{VAZIAS}}", with: empty)
            .replacing("{{PRATOS}}", with: list.joined(separator: "\n"))
    }

    /// Devolve os problemas da importação para a IA corrigir.
    public static func correction(of failure: DietImporter.Failure) -> String {
        "O app não conseguiu ler o JSON. Corrija os pontos abaixo e entregue o JSON inteiro de novo:\n"
            + failure.messages.map { "- " + $0 }.joined(separator: "\n")
    }
}

extension Diet {
    /// A dieta de demonstração. As fotos dos pratos dela vêm no app.
    public static let example = try! DietImporter.read(Resource.text("exemplo", "json"))
}

/// Arquivos que acompanham o módulo. Os testes leem todos, então um nome errado não chega ao app.
enum Resource {
    static func text(_ name: String, _ type: String = "md") -> String {
        let url = Bundle.module.url(forResource: name, withExtension: type)!
        return try! String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
