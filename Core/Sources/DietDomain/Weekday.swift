public enum Weekday: Int, Codable, CodingKeyRepresentable, CaseIterable, Comparable, Sendable {
    case monday, tuesday, wednesday, thursday, friday, saturday, sunday

    public static func < (a: Weekday, b: Weekday) -> Bool { a.rawValue < b.rawValue }

    public var name: String {
        ["Segunda", "Terça", "Quarta", "Quinta", "Sexta", "Sábado", "Domingo"][rawValue]
    }
    public var shortName: String { String(name.prefix(3)) }
}

extension Set<Weekday> {
    public static var everyDay: Set<Weekday> { Set(Weekday.allCases) }
}
