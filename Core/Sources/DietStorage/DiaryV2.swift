import DietDomain
import Foundation

/// O que a versão 2 gravava: as marcas com chaves em texto e, do prato, só o nome e as calorias. Só existe para converter.
///
/// As quantidades em texto são lidas pelo próprio `Amount`.
struct DiaryV2: Decodable {
    struct Content: Decodable { var diary: DiaryV2 }

    var versions: [DietVersion]
    var previousDiet: Diet?
    var logs: [String: Log]
    var wantsReminders: Bool?

    /// Cada dia continua mostrando o mesmo.
    var converted: Diary {
        let logs = logs.reduce(into: [String: DayLog]()) { logs, item in
            let (key, log) = item
            let diet = versions.last { $0.since <= key }?.diet
            logs[key] = log.converted(with: diet, on: CalendarDay.named(key)?.day.weekday)
        }
        return Diary(versions: versions, previousDiet: previousDiet, logs: logs, wantsReminders: wantsReminders)
    }

    /// Serve também à versão 1, em que alguns campos podiam faltar.
    struct Log: Decodable {
        struct Eaten: Decodable {
            var option: String
            var kcal: Int
            /// Só quando foi outra coisa no lugar do prato da dieta.
            var otherItems: [FoodPortion]?
        }

        var waterMl: Int
        /// "lunch", "lunch-2", "custom-lanche", ou com o horário no fim: "lunch@780".
        var eaten: [String: Eaten]
        var skipped: Set<String>?
        /// "omega-3/lunch"
        var taken: Set<String>
        var plannedMinutes: [String: Int]?
        var choices: [Meal.ID: Int]
        var planID: DayPlan.ID?

        func converted(with diet: Diet?, on weekday: Weekday?) -> DayLog {
            // "custom-lanche-2" é a segunda "Lanche" ou a "Lanche 2": quem sabe é o cardápio, primeiro o do dia.
            var days: [DayOverview] = []
            if let diet, let weekday {
                let own = planID ?? diet.week[weekday]
                days = (diet.plans.filter { $0.id == own } + diet.plans.filter { $0.id != own })
                    .map { DayOverview(plan: $0, weekday: weekday, log: DayLog()) }
            }
            let meals = Dictionary(days.flatMap(\.meals).map { ($0.id, $0.slot) }) { first, _ in first }
            let doses = Dictionary(days.flatMap(\.vitamins).map { ($0.id, $0.slot) }) { first, _ in first }
            func planned<Place: Slot>(_ key: String, _ known: [String: Place], _ read: (String) -> Place) -> Planned<Place> {
                let parts = key.split(separator: "@").map(String.init)
                return Planned(known[parts[0]] ?? read(parts[0]), at: plannedMinutes?[key] ?? parts.dropFirst().first.flatMap { Int($0) })
            }

            var log = DayLog()
            log.waterMl = waterMl
            log.choices = choices
            log.planID = planID
            // Em ordem alfabética, como a versão 2 fazia quando duas marcas serviam ao mesmo lugar.
            log.meals = (Array(eaten.keys) + (skipped ?? [])).sorted().map { key in
                let eaten = eaten[key].map {
                    DayLog.Eaten(
                        MealOption(name: $0.option, items: $0.otherItems ?? []), kcal: $0.kcal, isOther: $0.otherItems != nil)
                }
                return DayLog.MealMark(planned(key, meals, MealSlot.init(key:)), eaten: eaten)
            }
            log.doses = taken.sorted().map { planned($0, doses, DoseSlot.init(key:)) }
            return log
        }
    }
}

extension MealSlot {
    /// De uma marca que nenhum cardápio do dia explica mais.
    fileprivate init(key: String) {
        var parts = key.split(separator: "-").map(String.init)
        var turn = 1
        if parts.count > 1, let last = Int(parts[parts.count - 1]), last > 1 {
            turn = last
            parts.removeLast()
        }
        let type = parts.first.flatMap(MealType.init(rawValue:)) ?? .custom
        self.init(type: type, name: type == .custom ? parts.dropFirst().joined(separator: "-") : nil, turn: turn)
    }
}

extension DoseSlot {
    fileprivate init(key: String) {
        let parts = key.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let meal = parts.count > 1 && !parts[1].hasPrefix("solta") ? MealSlot(key: parts[1]) : nil
        self.init(vitamin: parts[0], meal: meal)
    }
}

extension CalendarDay {
    /// De `CalendarDay.key`: o dia e o seguinte.
    static func named(_ key: String) -> (day: CalendarDay, next: CalendarDay)? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
            let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
        else { return nil }
        let days = CalendarDay.days(0...1, from: date, calendar: calendar)
        return (days[0], days[1])
    }
}
