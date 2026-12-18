import Foundation

/// Um dia do calendário de quem usa o app, sem hora nem fuso.
public struct CalendarDay: Hashable, Identifiable, Sendable {
    /// "2026-12-16": a chave do registro gravado.
    public let key: String
    public let weekday: Weekday
    /// Dia do mês.
    public let number: Int
    public var id: String { key }

    public init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        let pad = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        key = "\(parts.year!)-\(pad(parts.month!))-\(pad(parts.day!))"
        // O calendário conta de domingo (1) a sábado (7).
        weekday = Weekday(rawValue: (parts.weekday! + 5) % 7)!
        number = parts.day!
    }

    /// O caminho de volta da chave. `nil` se ela não é uma data.
    public init?(key: String) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        // Meio-dia em Greenwich, para ler e escrever no mesmo fuso.
        guard parts.count == 3,
            let date = Self.reading.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
        else { return nil }
        self.init(date, calendar: Self.reading)
        guard self.key == key else { return nil }
    }

    private static let reading = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// O dia antes deste, ou depois com `offset` positivo.
    public func adding(days offset: Int) -> CalendarDay {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        let date = Self.reading.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2] + offset, hour: 12))!
        return CalendarDay(date, calendar: Self.reading)
    }

    public var year: Int { Int(key.prefix(4)) ?? 0 }
    /// De 1 a 12.
    public var month: Int { Int(key.dropFirst(5).prefix(2)) ?? 0 }

    /// "Dezembro"
    public var monthName: String {
        let names = [
            "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro", "Outubro", "Novembro",
            "Dezembro",
        ]
        return names[month - 1]
    }

    /// Todos os dias do mês, em ordem.
    public static func month(of day: CalendarDay) -> [CalendarDay] { month(year: day.year, month: day.month) }

    /// - Parameter month: de 1 a 12.
    public static func month(year: Int, month: Int) -> [CalendarDay] {
        let pad = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        return (1...31).compactMap { CalendarDay(key: "\(year)-\(pad(month))-\(pad($0))") }
    }

    /// Os dias a uma distância da data: `-6...0` são os últimos sete, com a própria data no fim.
    public static func days(_ offsets: ClosedRange<Int>, from date: Date, calendar: Calendar) -> [CalendarDay] {
        offsets.map { CalendarDay(calendar.date(byAdding: .day, value: $0, to: date)!, calendar: calendar) }
    }

    /// Os sete dias, de segunda a domingo, da semana que contém a data.
    public static func week(of date: Date, calendar: Calendar) -> [CalendarDay] {
        let today = CalendarDay(date, calendar: calendar).weekday.rawValue
        return days(-today...6 - today, from: date, calendar: calendar)
    }
}
