/// Um lembrete a dar num horário: uma refeição com as vitaminas dela, ou só vitaminas.
public struct Reminder: Equatable, Identifiable, Sendable {
    public let day: CalendarDay
    /// Quando avisar.
    public let minutes: Int
    /// O horário da refeição ou da vitamina: igual a `minutes`, sem antecedência.
    public let time: Int
    /// "Almoço", "Hora da vitamina"
    public let name: String
    /// `DayOverview.MealEntry.ID`; `nil` quando o lembrete é só de vitaminas.
    public let meal: String?
    /// A refeição no cardápio e o prato dela no dia.
    public let planned: Meal?
    public let dish: MealOption?
    /// `DayOverview.VitaminEntry.ID` de cada uma.
    public let vitamins: [String]
    /// "Vitamina D3 e Ômega 3"
    public let vitaminNames: String

    public var id: String { "\(day.key)/\(time)/\(meal ?? "vitaminas")" }

    public var title: String { dish.map { "\(name): \($0.name)" } ?? name }
    public var body: String {
        let early = minutes < time ? "Às \(Format.time(time)). " : ""
        guard let dish else { return early + vitaminNames + "." }
        return early + "\(Format.number(dish.kcal)) kcal." + (vitaminNames.isEmpty ? "" : " Tome junto: \(vitaminNames).")
    }

    /// O iOS guarda no máximo 64 avisos agendados por app.
    static let limit = 60
    private static let latest = 23 * 60 + 30

    /// Os próximos lembretes do diário. O que já foi marcado não avisa.
    ///
    /// - Parameter days: em ordem, a partir de hoje.
    /// - Parameter now: minutos desde a meia-noite de hoje.
    public static func upcoming(in diary: Diary, days: [CalendarDay], now: Int) -> [Reminder] {
        let all = days.enumerated().flatMap { index, day in
            pending(in: diary, on: day).filter { index > 0 || $0.minutes > now }
        }
        return Array(all.prefix(limit))
    }

    /// Tudo que ainda falta no dia, mesmo o que já passou da hora.
    public static func pending(in diary: Diary, on day: CalendarDay) -> [Reminder] {
        guard let overview = diary.overview(of: day) else { return [] }
        let settings = diary.reminderSettings
        let wanted = overview.meals.filter { !settings.muted.contains($0.id) }
        let meals = wanted.filter { !$0.isSettled }.map { entry in
            Reminder(
                day: day, minutes: max(entry.meal.minutes - settings.lead, 0), time: entry.meal.minutes, name: entry.meal.name,
                meal: entry.id, planned: entry.meal, dish: entry.option, vitamins: entry.pendingVitamins.map(\.id),
                vitaminNames: entry.pendingVitamins.map(\.vitamin.name).joinedInPortuguese)
        }
        let alone = !settings.looseVitamins ? [] : overview.vitaminGroups.filter(\.isOutsideMeals).compactMap {
            vitamins($0.entries, name: "Hora da vitamina", on: day, at: $0.minutes, lead: settings.lead)
        }
        // Pular a refeição não dispensa as vitaminas dela.
        let skipped = wanted.filter(\.isSkipped).compactMap {
            vitamins($0.vitamins, name: "Hora da vitamina", on: day, at: $0.meal.minutes, lead: settings.lead)
        }
        // No fim do dia, um só lembrete com o que ficou para trás.
        // Depois de todos os outros: dois de vitaminas no mesmo minuto teriam o mesmo `id`.
        let last = (overview.vitamins.map(\.minutes) + overview.vitaminGroups.map(\.minutes)).max() ?? 0
        let check = settings.eveningCheck && last < latest
            ? vitamins(
                overview.vitamins, name: "Ainda falta hoje", on: day, at: min(max(settings.eveningMinutes, last + 60), latest))
            : nil
        return (meals + alone + skipped + [check].compactMap { $0 }).sorted { $0.minutes < $1.minutes }
    }

    private static func vitamins(
        _ entries: [DayOverview.VitaminEntry], name: String, on day: CalendarDay, at time: Int, lead: Int = 0
    ) -> Reminder? {
        let pending = entries.filter { !$0.isTaken }
        guard !pending.isEmpty else { return nil }
        var seen = Set<String>()
        let names = pending.map(\.vitamin.name).filter { seen.insert($0).inserted }
        return Reminder(
            day: day, minutes: max(time - lead, 0), time: time, name: name, meal: nil, planned: nil, dish: nil,
            vitamins: pending.map(\.id), vitaminNames: names.joinedInPortuguese)
    }
}
