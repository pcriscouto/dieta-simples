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

    /// Pedido de fotos, no mesmo estilo para todos os pratos.
    public static func photos(of dishes: [MealOption]) -> String {
        let list = dishes.map { dish in
            "- \(dish.name): " + dish.items.map(\.name.lowercasedFirst).joinedInPortuguese
        }
        return Resource.text("pedido-fotos").replacing("{{PRATOS}}", with: list.joined(separator: "\n"))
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
