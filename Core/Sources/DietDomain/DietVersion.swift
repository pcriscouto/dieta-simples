/// A dieta como ela valia a partir de um dia, até a versão seguinte.
public struct DietVersion: Codable, Equatable, Sendable {
    /// Vem antes de qualquer dia.
    public static let beginning = "0000-00-00"

    /// `CalendarDay.key`. Em ordem alfabética, os dias ficam em ordem de data.
    public var since: String
    public var diet: Diet

    public init(since: String, diet: Diet) {
        self.since = since
        self.diet = diet
    }
}
