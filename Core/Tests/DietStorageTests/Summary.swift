import DietDomain
import Foundation

/// Como cada dia aparece no app, em texto: a referência para saber se uma conversão mudou alguma coisa.
func summary(of diary: Diary, days: [CalendarDay]) -> String {
    days.map { day in
        guard let overview = diary.overview(of: day) else { return "\(day.key) sem cardápio, água \(diary.waterMl(on: day))" }
        let meals = overview.meals.map {
            "  \($0.meal.minutes) \($0.meal.name): \($0.dish.name) (\($0.dish.summary)), \($0.kcal) kcal\($0.isEaten ? ", comida" : "")\($0.isSkipped ? ", pulada" : "")"
        }
        let vitamins = overview.vitamins.map { "  \($0.minutes) \($0.vitamin.name), \($0.vitamin.dose)\($0.isTaken ? ", tomada" : "")" }
        let title = "\(day.key) \(overview.plan.name), \(overview.kcalEaten) de \(overview.kcalGoal) kcal, água \(overview.waterMl) de \(overview.plan.waterMl)"
        return ([title] + meals + vitamins).joined(separator: "\n").replacing("\u{00A0}", with: " ")
    }.joined(separator: "\n") + "\n"
}

/// Sempre o mesmo calendário, para o teste valer em qualquer fuso.
func days(_ offsets: ClosedRange<Int>) -> [CalendarDay] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return CalendarDay.days(offsets, from: Date(timeIntervalSince1970: 1_797_422_400), calendar: calendar)  // 2026-12-16
}
