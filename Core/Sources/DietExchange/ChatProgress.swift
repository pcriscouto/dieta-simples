import DietDomain
import Foundation

/// O cartão de uma resposta da Conversa que ainda está chegando: o que já dá para desenhar dele.
public struct ChatProgress: Equatable, Sendable {
    public enum Kind: Sendable { case ate, options, changes }

    /// Um prato, do nome aos alimentos. Tudo pode faltar.
    public struct Piece: Equatable, Sendable {
        public var name: String?
        public var foods: [FoodPortion] = []
        public var minutes: Int?
    }

    public let kind: Kind
    /// Sempre ao menos um, mesmo vazio.
    public let pieces: [Piece]

    /// `nil` enquanto não se sabe que cartão vem.
    public init?(_ answer: String, own: [FoodPortion]) {
        guard let fence = answer.range(of: ChatAnswer.fence), let root = PartialJSON.object(in: String(answer[fence.upperBound...]))
        else { return nil }
        let list: [[String: Any]]
        if let ate = root["ate"] as? [[String: Any]] {
            (kind, list) = (.ate, ate)
        } else if let options = root["options"] as? [String: Any] {
            (kind, list) = (.options, (options["dishes"] as? [[String: Any]] ?? []).map { ["dish": $0] })
        } else if let changes = root["changes"] as? [[String: Any]] {
            (kind, list) = (.changes, changes)
        } else {
            return nil
        }
        let read = list.map { item in
            let dish = item["dish"] as? [String: Any]
            return Piece(
                name: (dish?["name"] ?? item["option"]) as? String,
                foods: DishProgress.foods(dish?["items"] as? [[String: Any]] ?? [], own: own),
                minutes: (item["time"] as? String).flatMap(ChatAnswer.minutes))
        }
        pieces = read.isEmpty ? [Piece()] : read
    }
}
