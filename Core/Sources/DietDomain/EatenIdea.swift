import Foundation

/// O que a pessoa contou que comeu, pronto para entrar no dia com um toque.
public struct EatenIdea: Equatable, Identifiable, Sendable {
    public enum Status: Equatable {
        case open, registered
        /// A refeição já tinha outra marca.
        case settled
        /// O cardápio do dia mudou, e a refeição não está mais nele.
        case outdated
    }

    /// De uma comida fora do plano, é também o `Extra.id`.
    public let id: UUID
    public var dish: MealOption
    /// A refeição do dia em que entra. `nil` fora do plano.
    public let meal: DayOverview.MealEntry.ID?
    /// Não é um dos pratos que a refeição já tinha.
    public let isOther: Bool
    public var minutes: Int
    /// Ouvida pela metade: o nome é um palpite, e a pessoa precisa dizer se é isso.
    public var isUnsure: Bool

    public init(_ dish: MealOption, at minutes: Int, meal: DayOverview.MealEntry.ID? = nil, isOther: Bool = true, isUnsure: Bool = false, id: UUID = UUID()) {
        (self.id, self.dish, self.meal, self.isOther, self.isUnsure, self.minutes) = (id, dish, meal, isOther, isUnsure, minutes)
    }
}

extension Diary {
    public func status(of idea: EatenIdea, on day: CalendarDay) -> EatenIdea.Status {
        guard let meal = idea.meal else {
            return logs[day.key]?.extras.contains { $0.id == idea.id } == true ? .registered : .open
        }
        guard let entry = overview(of: day)?.meals.first(where: { $0.id == meal }) else { return .outdated }
        if let eaten = entry.eaten, eaten.isOther == idea.isOther, eaten.dish.name == idea.dish.name { return .registered }
        return entry.isSettled ? .settled : .open
    }

    /// Uma refeição que já tem marca fica como está.
    public mutating func register(_ idea: EatenIdea, on day: CalendarDay) {
        guard status(of: idea, on: day) == .open else { return }
        guard let meal = idea.meal else { return save(Extra(idea.dish, at: idea.minutes, id: idea.id), on: day) }
        guard let entry = overview(of: day)?.meals.first(where: { $0.id == meal }) else { return }
        record(.init(idea.dish, isOther: idea.isOther), for: entry, on: day, at: idea.minutes, isExact: true)
    }

    public mutating func unregister(_ idea: EatenIdea, on day: CalendarDay) {
        guard status(of: idea, on: day) == .registered else { return }
        if let entry = overview(of: day)?.meals.first(where: { $0.id == idea.meal }) {
            toggleMeal(entry, on: day)
        } else {
            remove(Extra(idea.dish, at: idea.minutes, id: idea.id), on: day)
        }
    }
}
