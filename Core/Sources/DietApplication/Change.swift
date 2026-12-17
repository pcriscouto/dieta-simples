import DietDomain
import Foundation

/// O que um efeito recebe: o diário como ficou e o motivo.
public struct Change {
    public enum Cause: Equatable, Sendable {
        /// O diário acabou de ser lido.
        case opened
        /// O app voltou para a frente, ou o dia virou.
        case refreshed
        case edited(String)
    }

    public let cause: Cause
    public let diary: Diary
    public let changedDiet: Bool
    let date: Date
    let today: CalendarDay
    /// Hoje e os seis dias seguintes.
    public let upcoming: [CalendarDay]
    let minutes: Int

    /// Todos os avisos que devem estar agendados. Vazia enquanto a pessoa não quiser lembretes.
    public var reminders: [Reminder] {
        diary.wantsReminders == true ? Reminder.upcoming(in: diary, days: upcoming, now: minutes) : []
    }

    /// O que ainda falta hoje, mesmo o que já passou da hora: o que pode continuar na tela bloqueada.
    public var remindersOfToday: [Reminder] {
        diary.wantsReminders == true ? Reminder.pending(in: diary, on: today) : []
    }

    /// Uma linha do histórico de atividade. Voltar ao app não muda nada, então não entra.
    var note: String? {
        let action =
            switch cause {
            case .opened: "abriu"
            case .refreshed: String?.none
            case .edited(let name): name
            }
        guard let action else { return nil }
        let log = diary.logs[today.key] ?? DayLog()
        let slots = { (marks: [DayLog.MealMark]) in marks.map(\.planned.slot.text).sorted() }
        let (eaten, skipped) = (log.meals.filter { $0.eaten != nil }, log.meals.filter { $0.eaten == nil })
        return "\(date.formatted(.iso8601)) \(action) | \(today.key) comidas: \(slots(eaten)), puladas: \(slots(skipped)), "
            + (log.extras.isEmpty ? "" : "a mais: \(log.extras.map { Format.time($0.minutes) }.sorted()), ")
            + "tomadas: \(log.doses.map(\.slot.text).sorted()), água: \(log.waterMl)"
    }
}
