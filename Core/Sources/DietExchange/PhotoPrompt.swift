import DietDomain
import Foundation

/// O pedido de fotos para o Image Playground, em partes curtas: ele resume um texto longo e perde os pratos pelo caminho.
///
/// Vai em inglês. Em português, o filtro dele recusa comida comum: "canela" barra a imagem inteira, e "cinnamon" passa.
public enum PhotoPrompt {
    /// Para o ChatGPT ligado ao app: descreve cada prato em inglês.
    public static let request = Resource.text("pedido-descricoes")

    public static func list(_ dishes: [MealOption]) -> String {
        dishes.enumerated().map { "\($0 + 1). \($1.name): \($1.items.map(\.name.lowercasedFirst).joinedInPortuguese)" }
            .joined(separator: "\n")
    }

    /// - Returns: uma descrição por prato, na ordem; `nil` se a resposta não serve.
    public static func read(_ answer: String, count: Int) -> [String]? {
        guard let start = answer.firstIndex(of: "["), let end = answer.lastIndex(of: "]"), start < end,
            let read = try? JSONDecoder().decode([String].self, from: Data(answer[start...end].utf8))
        else { return nil }
        let lines = read.map { String($0.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(160)) }
        return lines.count == count && !lines.contains("") ? lines : nil
    }

    /// A descrição de quando não há ChatGPT: o nome do prato, sem a palavra que o filtro recusa.
    public static func fallback(_ dish: MealOption) -> String {
        dish.name.replacing(/\bcanela\b/.ignoresCase(), with: "cinnamon")
    }

    /// O jeito de uma foto de revista: luz de janela, sombra macia, textura e cor de verdade. Curto, porque ele resume o
    /// que é longo.
    static let style = "Professional editorial food photography, soft natural window light, gentle shadows, rich textures, vibrant fresh colors, styled plating, appetizing"

    /// As células que sobrariam repetem os pratos, porque ele não sabe deixar uma vazia.
    public static func concepts(_ descriptions: [String]) -> [String] {
        let grid = PhotoGrid.studio(dishes: descriptions.count)
        guard grid.cells > 1 else {
            return ["Food photo of one round white plate seen from directly above, whole and centered", style] + descriptions
        }
        return ["\(grid.columns)x\(grid.rows) grid of equal photos, edge to edge, one round white plate of food in each, seen from directly above", style]
            + (0..<grid.cells).map { "\($0 + 1). \(descriptions[$0 % descriptions.count])" }
    }
}
