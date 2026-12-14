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
