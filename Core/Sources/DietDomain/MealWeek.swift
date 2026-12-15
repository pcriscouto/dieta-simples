/// Uma refeição ao longo de vários dias: o que seguiu o plano e o que fugiu.
public struct MealWeek: Equatable, Sendable {
    public enum Mark: Equatable, Sendable {
        case planned(MealOption)
        case other(MealOption)
        case skipped
        /// Sem registro: não dá para saber o que foi comido.
        case open
        /// O cardápio do dia não tem esta refeição.
        case absent
    }

    public struct Day: Equatable, Identifiable, Sendable {
        public let day: CalendarDay
        public let mark: Mark
        public var id: String { day.key }
    }

    public let name: String
    public let days: [Day]

    /// - Parameter name: o nome da refeição, sem diferença de acento ou maiúscula. `nil` se nenhum dia tem uma assim.
    public init?(_ name: String, in days: [CalendarDay], of diary: Diary) {
        var found: String?
        self.days = days.map { day in
            guard let entry = diary.overview(of: day)?.meals.first(where: { $0.meal.name.slug == name.slug }) else {
                return Day(day: day, mark: .absent)
            }
            found = entry.meal.name
            let mark: Mark =
                if entry.isSkipped { .skipped } else if let eaten = entry.eaten { eaten.isOther ? .other(entry.dish) : .planned(entry.dish) }
                else { .open }
            return Day(day: day, mark: mark)
        }
        guard let found else { return nil }
        self.name = found
    }

    public var plannedCount: Int { days.count { if case .planned = $0.mark { true } else { false } } }
    public var otherCount: Int { days.count { if case .other = $0.mark { true } else { false } } }
    public var skippedCount: Int { days.count { $0.mark == .skipped } }
    /// Os dias que já têm um registro desta refeição.
    public var settledCount: Int { plannedCount + otherCount + skippedCount }
    /// Os dias que entram na conta. Hoje só entra depois de marcado: a refeição ainda pode vir.
    public var countedDays: Int {
        days.count { $0.mark != .absent } - (days.last?.mark == .open ? 1 : 0)
    }
    public var openCount: Int { days.count { $0.mark == .open } }
}
