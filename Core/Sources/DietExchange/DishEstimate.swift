import DietDomain
import Foundation

/// O que a pessoa comeu, estimado pelo ChatGPT a partir de um texto ou de uma foto.
///
/// Ele diz os alimentos e as quantidades. As calorias saem do app sempre que o alimento é conhecido aqui.
public struct DishEstimate: Equatable, Sendable {
    public let dish: MealOption
    /// Os alimentos que o app não conhece: as calorias deles também são do ChatGPT.
    public let estimated: [String]

    public enum Failure: Error, Equatable, Sendable {
        /// O que a IA respondeu no lugar do prato.
        case noFood(String)
        case unreadable
    }

    /// - Parameter own: os alimentos da pessoa, que valem antes dos comuns.
    public static func request(own: [FoodPortion]) -> String {
        Resource.text("pedido-prato").replacing("{{ALIMENTOS}}", with: AnsweredDish.foodList(own: own))
    }

    public init(_ answer: String, own: [FoodPortion]) throws(Failure) {
        guard let start = answer.firstIndex(of: "{"), let end = answer.lastIndex(of: "}"), start < end else {
            let reason = answer.trimmingCharacters(in: .whitespacesAndNewlines)
            throw reason.isEmpty ? .unreadable : .noFood(String(reason.prefix(280)))
        }
        guard let read = try? JSONDecoder().decode(AnsweredDish.self, from: Data(answer[start...end].utf8)).read(own: own) else {
            throw .unreadable
        }
        (dish, estimated) = read
    }
}
