import DietDomain

/// Um mês do histórico: o que o calendário mostra.
public struct HistoryMonth: Equatable {
    public struct Cell: Equatable, Identifiable {
        public let day: CalendarDay
        /// `nil` num dia que ainda não chegou.
        public let record: DayRecord?
        public var id: String { day.key }
    }

    private let today: CalendarDay
    /// O primeiro mês que dá para abrir, como número: 2026-12 é 24.323.
    private let first: Int
    private let index: Int
    /// Só as semanas que já começaram.
    public let cells: [Cell]

    /// - Parameter day: qualquer dia do mês.
    public init(_ diary: Diary, of day: CalendarDay, today: CalendarDay) {
        self.today = today
        index = day.monthIndex
        // Até o mês do primeiro registro, e sempre até o anterior: ontem pode ter sido no outro mês.
        let oldest = diary.logs.keys.min().flatMap(CalendarDay.init(key:))?.monthIndex ?? index
        first = min(oldest, today.monthIndex - 1)
        let days = CalendarDay.month(of: day)
        let past = days.last { $0.key <= today.key }
        // Domingo fecha a semana.
        let last = past.flatMap { past in days.first { $0.number >= past.number && $0.weekday == .sunday } } ?? days.last
        cells = days.filter { $0.number <= last?.number ?? 0 }
            .map { Cell(day: $0, record: $0.key <= today.key ? diary.record(of: $0) : nil) }
    }

    /// "Dezembro" ou, em outro ano, "Dezembro de 2025".
    public var title: String {
        guard let day = cells.first?.day else { return "" }
        return day.monthName + (day.year == today.year ? "" : " de \(day.year)")
    }
    /// Quantos lugares ficam vazios antes do dia 1.
    public var blanks: Int { cells.first?.day.weekday.rawValue ?? 0 }

    public func record(of day: CalendarDay) -> DayRecord? { cells.first { $0.day == day }?.record }

    /// "média de 1.630 kcal". Só dos dias com algo marcado, e sem hoje, que ainda não acabou.
    public func average(_ measure: Measure) -> String? {
        let values = cells.compactMap { $0.day == today ? nil : $0.record?.value(measure) }.filter { $0 > 0 }
        guard !values.isEmpty else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let text = switch measure {
        case .calories: measure.text((mean / 10).rounded() * 10)
        case .water: measure.text((mean / 100).rounded() * 100)
        case .vitamins: Format.number((mean * 10).rounded() / 10) + " por dia"
        default: measure.text(mean)
        }
        return "média de \(text)"
    }

    /// Um dia do mês anterior (-1) ou do seguinte (1), já escolhido: hoje ou o último com algo marcado. `nil` sem mês para lá.
    public func opening(_ step: Int, in diary: Diary) -> CalendarDay? {
        let target = index + step
        guard (first...today.monthIndex).contains(target) else { return nil }
        if target == today.monthIndex { return today }
        let days = CalendarDay.month(year: target / 12, month: target % 12 + 1)
        return days.last { !diary.record(of: $0).isEmpty } ?? days.last
    }
}

extension CalendarDay {
    fileprivate var monthIndex: Int { year * 12 + month - 1 }
}
