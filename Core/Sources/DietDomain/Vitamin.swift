public struct Vitamin: Codable, Equatable, Identifiable, Sendable {
    public enum Moment: Codable, Equatable, Sendable {
        case time(Int)
        case meal(MealType)
    }

    public var id: String
    public var name: String
    public var dose: String
    public var moment: Moment
    public var days: Set<Weekday>
    /// Adicionada à mão: continua valendo quando uma dieta nova é importada.
    public var isManual: Bool

    public init(
        id: String, name: String, dose: String, moment: Moment, days: Set<Weekday> = .everyDay, isManual: Bool = false
    ) {
        self.id = id
        self.name = name
        self.dose = dose
        self.moment = moment
        self.days = days
        self.isManual = isManual
    }

    /// Identifica a mesma vitamina entre doses e cardápios.
    public var slug: String { name.slug }
}
