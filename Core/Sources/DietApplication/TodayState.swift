import DietDomain

/// O que a tela Hoje mostra de um dia.
public struct TodayState: Equatable {
    /// Quando não falta nenhuma refeição.
    public struct Ending: Equatable {
        public let title: String
        public let message: String?
    }

    public let day: CalendarDay
    public let isToday: Bool
    /// `nil` num dia sem cardápio.
    public let overview: DayOverview?
    /// A refeição em destaque: a aberta pelo toque ou a da vez. `nil` quando todas foram resolvidas.
    public let focus: DayOverview.MealEntry?
    /// A refeição da vez, mesmo com outra aberta. `nil` quando todas foram resolvidas.
    public let turn: DayOverview.MealEntry?
    /// Se há outro cardápio para escolher.
    public let canSwitch: Bool
    public let waterMl: Int
    /// `nil` enquanto a pessoa não decidiu.
    public let wantsReminders: Bool?
    private let tomorrow: DayOverview?

    /// - Parameter minutes: a hora de agora.
    init(
        _ diary: Diary, day: CalendarDay, today: CalendarDay, tomorrow: CalendarDay, minutes: Int,
        opened: DayOverview.MealEntry.ID?
    ) {
        self.day = day
        isToday = day == today
        overview = diary.overview(of: day)
        // Num dia que já passou, a hora não importa: vale a primeira que falta.
        turn = overview?.nextMeal(at: day == today ? minutes : nil)
        focus = overview?.meals.first { $0.id == opened } ?? turn
        canSwitch = diary.diet(on: day)?.plans.count ?? 0 > 1
        waterMl = diary.waterMl(on: day)
        wantsReminders = diary.wantsReminders
        self.tomorrow = day == today ? diary.overview(of: tomorrow) : nil
    }

    public var title: String { "\(day.weekday.name), \(day.number)" }
    public var waterGoalMl: Int { overview?.plan.waterMl ?? DayPlan.defaultWaterMl }

    /// Existe assim que não falta nenhuma refeição, mesmo com uma delas aberta.
    public var ending: Ending? {
        guard let overview, turn == nil else { return nil }
        guard overview.isComplete else { return Ending(title: "Falta pouco", message: missing(in: overview)) }
        return Ending(
            title: overview.skippedCount > 0 ? "Dia fechado" : "Dia completo",
            message: tomorrow.flatMap { next in
                next.meals.first.map {
                    "Amanhã é \(next.plan.name.lowercasedFirst). Começa às \(Format.time($0.meal.minutes))."
                }
            })
    }

    /// "Para fechar o dia: 2 vitaminas e 1 L de água."
    private func missing(in overview: DayOverview) -> String {
        let vitamins = overview.pendingVitamins.count
        var parts: [String] = []
        if vitamins > 0 { parts.append(vitamins.counted("vitamina", "vitaminas")) }
        if overview.missingWaterMl > 0 { parts.append("\(Format.liters(overview.missingWaterMl)) de água") }
        return "Para fechar o dia: \(parts.joinedInPortuguese)."
    }

    /// As vitaminas tomadas mais de uma vez no dia precisam dizer de qual refeição são: `VitaminEntry.ID` → "almoço".
    public var repeatedDoses: [DayOverview.VitaminEntry.ID: String] {
        guard let overview else { return [:] }
        let doses = Dictionary(grouping: overview.vitamins, by: \.vitamin.slug).filter { $1.count > 1 }
        return Dictionary(
            uniqueKeysWithValues: doses.values.joined().map { dose in
                let meal = overview.meals.first { $0.vitamins.contains(dose) }?.meal.name.lowercasedFirst
                return (dose.id, meal ?? Format.time(dose.minutes))
            })
    }
}
