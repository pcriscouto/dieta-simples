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

    /// A descrição de quando não há ChatGPT: o nome do prato, sem a palavra que o filtro recusa, e o que ele é quando o
    /// gerador não conhece o prato brasileiro. Sem isso, "escondidinho" vira uma bola de purê num mar de molho.
    public static func fallback(_ dish: MealOption) -> String {
        let name = dish.name.replacing(/\bcanela\b/.ignoresCase(), with: "cinnamon")
        let folded = dish.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
        guard let known = brazilian.first(where: { folded.contains($0.key) }) else { return name }
        return "\(name): \(known.look)"
    }

    /// Como cada prato brasileiro comum é servido em casa, em inglês. Na ordem em que vale conferir.
    static let brazilian: [(key: String, look: String)] = [
        ("escondidinho", "Brazilian baked casserole in a round ceramic oven dish, filling hidden under smooth mashed potato, golden bubbly melted cheese crust"),
        ("strogonoff", "creamy beige stroganoff sauce with tender pieces, white rice and crispy shoestring potato sticks beside it"),
        ("estrogonofe", "creamy beige stroganoff sauce with tender pieces, white rice and crispy shoestring potato sticks beside it"),
        ("feijoada", "dark black bean stew with pieces of pork in a clay bowl, white rice, sauteed collard greens and orange slices"),
        ("baiao", "rice cooked together with black-eyed beans, diced cheese and herbs, home style"),
        ("cuscuz", "steamed yellow cornmeal couscous cake, crumbly golden texture"),
        ("crepioca", "thin golden egg and tapioca crepe folded over a filling"),
        ("tapioca", "folded white tapioca crepe with a filling, slightly crisp edges"),
        ("farofa", "toasted golden cassava flour crumbs"),
        ("pao de queijo", "small round golden cheese bread rolls"),
        ("arroz e feijao", "white rice with brown beans in their broth, home style"),
        ("omelete", "golden folded omelette, soft inside"),
        ("panqueca", "rolled savory crepes covered with tomato sauce and melted cheese"),
        ("moqueca", "orange coconut and palm oil fish stew with peppers in a clay pot"),
        ("salpicao", "creamy shredded chicken salad with diced vegetables and shoestring potato sticks"),
    ]

    /// O jeito de uma foto de comida de verdade: como o prato sai de uma cozinha de casa, com luz de janela. Nada de
    /// "styled plating", que fazia montagens de restaurante que ninguém reconhece. Curto, porque ele resume o que é longo.
    static let style = "Realistic photo of real home-cooked food as it is normally served, natural window light, true colors and textures, appetizing"

    /// As células que sobrariam repetem os pratos, porque ele não sabe deixar uma vazia.
    public static func concepts(_ descriptions: [String]) -> [String] {
        let grid = PhotoGrid.studio(dishes: descriptions.count)
        guard grid.cells > 1 else {
            return ["Food photo seen from directly above of one serving in a round plate, bowl or dish, whole and centered with space around it", style] + descriptions
        }
        return ["\(grid.columns)x\(grid.rows) grid of equal photos, edge to edge, each seen from directly above with one round plate, bowl or dish whole and centered in it", style]
            + (0..<grid.cells).map { "\($0 + 1). \(descriptions[$0 % descriptions.count])" }
    }
}
