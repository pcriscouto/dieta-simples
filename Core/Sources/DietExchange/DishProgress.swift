import DietDomain
import Foundation

/// O que já dá para mostrar de um prato que ainda está sendo calculado.
public enum DishProgress {
    /// Os alimentos que já chegaram inteiros, na ordem.
    public static func foods(in partial: String, own: [FoodPortion]) -> [FoodPortion] {
        foods(PartialJSON.object(in: partial)?["items"] as? [[String: Any]] ?? [], own: own)
    }

    static func foods(_ items: [[String: Any]], own: [FoodPortion]) -> [FoodPortion] {
        guard !items.isEmpty else { return [] }
        let read = items.compactMap { item in
            (try? JSONSerialization.data(withJSONObject: item)).flatMap { try? JSONDecoder().decode(AnsweredDish.Item.self, from: $0) }
        }
        return AnsweredDish(name: nil, items: read).read(own: own)?.dish.items ?? []
    }

    /// O que a pessoa escreveu, um alimento de cada vez: "1 quibe", "2 coxinhas". A vírgula de "1,5 l" não separa.
    public static func words(of text: String) -> [String] {
        text.replacing(/,(?!\d)|[;+\n]|\s+(?:e|com)\s+/.ignoresCase(), with: "\u{1F}").split(separator: "\u{1F}")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
