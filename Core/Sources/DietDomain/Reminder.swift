/// Um aviso a dar num horário: uma refeição com as vitaminas dela, ou só vitaminas.
public struct Reminder: Equatable, Identifiable, Sendable {
    public let day: CalendarDay
    public let minutes: Int
    public let title: String
    public let body: String
    /// `DayOverview.MealEntry.ID`; `nil` quando o aviso é só de vitaminas.
    public let meal: String?
    /// `DayOverview.VitaminEntry.ID` de cada uma.
    public let vitamins: [String]

    public var id: String { "\(day.key)/\(minutes)/\(meal ?? "vitaminas")" }

    /// O iOS guarda no máximo 64 avisos agendados por app.
    static let limit = 60
    private static let eveningCheck = 21 * 60
    private static let latest = 23 * 60 + 30

    /// Os próximos avisos do diário. O que já foi marcado não avisa.
    ///
    /// - Parameter days: em ordem, a partir de hoje.
    /// - Parameter now: minutos desde a meia-noite de hoje.
    public static func upcoming(in diary: Diary, days: [CalendarDay], now: Int) -> [Reminder] {
        let all = days.enumerated().flatMap { index, day in
            (diary.overview(of: day).map { reminders(for: $0, on: day) } ?? []).filter { index > 0 || $0.minutes > now }
        }
        return Array(all.prefix(limit))
    }

    private static func reminders(for overview: DayOverview, on day: CalendarDay) -> [Reminder] {
        let meals = overview.meals.filter { !$0.isSettled }.map { entry in
            let names = entry.pendingVitamins.map(\.vitamin.name).joinedInPortuguese
            return Reminder(
                day: day, minutes: entry.meal.minutes, title: "\(entry.meal.name): \(entry.option.name)",
                body: "\(Format.number(entry.option.kcal)) kcal." + (names.isEmpty ? "" : " Tome junto: \(names)."),
                meal: entry.id, vitamins: entry.pendingVitamins.map(\.id))
        }
        let alone = overview.vitaminGroups.filter(\.isOutsideMeals).compactMap {
            vitamins($0.entries, title: "Hora da vitamina", on: day, at: $0.minutes)
        }
        // Pular a refeição não dispensa as vitaminas dela.
        let skipped = overview.meals.filter(\.isSkipped).compactMap {
            vitamins($0.vitamins, title: "Hora da vitamina", on: day, at: $0.meal.minutes)
        }
        // No fim do dia, um só aviso com o que ficou para trás.
        // Depois de todos os outros: dois avisos de vitaminas no mesmo minuto teriam o mesmo `id`.
        let last = (overview.vitamins.map(\.minutes) + overview.vitaminGroups.map(\.minutes)).max() ?? 0
        let check = last < latest
            ? vitamins(overview.vitamins, title: "Ainda falta hoje", on: day, at: min(max(eveningCheck, last + 60), latest))
            : nil
        return (meals + alone + skipped + [check].compactMap { $0 }).sorted { $0.minutes < $1.minutes }
    }

    private static func vitamins(
        _ entries: [DayOverview.VitaminEntry], title: String, on day: CalendarDay, at minutes: Int
    ) -> Reminder? {
        let pending = entries.filter { !$0.isTaken }
        guard !pending.isEmpty else { return nil }
        var seen = Set<String>()
        let names = pending.map(\.vitamin.name).filter { seen.insert($0).inserted }
        return Reminder(
            day: day, minutes: minutes, title: title, body: names.joinedInPortuguese + ".", meal: nil,
            vitamins: pending.map(\.id))
    }
}
