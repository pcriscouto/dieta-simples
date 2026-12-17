import Foundation

/// Comida fora do plano, na hora em que foi comida: a fruta das 17:05.
public struct Extra: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    /// Minutos desde a meia-noite, hora local.
    public var minutes: Int
    public var dish: MealOption

    public init(_ dish: MealOption, at minutes: Int, id: UUID = UUID()) {
        (self.id, self.minutes, self.dish) = (id, minutes, dish)
    }

    public var kcal: Int { dish.kcal }
    /// Na faixa do dia: "extra-…"
    public var key: String { "extra-\(id.uuidString)" }

    /// Até quantos minutos de distância duas comidas são a mesma refeição: o iogurte logo depois do almoço.
    public static let together = 30

    /// Uma porção a mais ou a menos. `nil` num prato com vários alimentos, que se ajusta por inteiro.
    public func stepped(up: Bool) -> Extra? {
        guard dish.items.count == 1, dish.items[0].amount.quantity != nil else { return nil }
        var new = self
        new.dish.items[0] = dish.items[0].stepped(up: up)
        return new
    }
}

/// Comidas fora do plano, no mesmo momento, longe de qualquer refeição feita.
public struct Snack: Equatable, Identifiable, Sendable {
    /// Nunca vazia, em ordem. A primeira dá o horário.
    public internal(set) var foods: [Extra]

    public var id: String { foods[0].key }
    public var minutes: Int { foods[0].minutes }
    public var kcal: Int { foods.reduce(0) { $0 + $1.kcal } }
}

extension DayLog {
    /// Em que refeição feita, ou em que lanche, cada comida fora do plano entra.
    ///
    /// - Parameter eaten: a hora das refeições feitas.
    static func gather<ID: Hashable>(_ extras: [Extra], around eaten: [(id: ID, minutes: Int)]) -> (meals: [ID: [Extra]], snacks: [Snack]) {
        var meals: [ID: [Extra]] = [:]
        var snacks: [Snack] = []
        for extra in extras.sorted(by: { $0.minutes < $1.minutes }) {
            let distance = { (minutes: Int) in abs(minutes - extra.minutes) }
            // A refeição do plano vem antes de outro lanche, mesmo mais longe.
            if let meal = eaten.min(by: { distance($0.minutes) < distance($1.minutes) }), distance(meal.minutes) <= Extra.together {
                meals[meal.id, default: []].append(extra)
            } else if let last = snacks.indices.last, distance(snacks[last].minutes) <= Extra.together {
                snacks[last].foods.append(extra)
            } else {
                snacks.append(Snack(foods: [extra]))
            }
        }
        return (meals, snacks)
    }
}
