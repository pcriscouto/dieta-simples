/// Como e do que a pessoa quer ser lembrada. Ligar e desligar tudo é `Diary.wantsReminders`.
public struct ReminderSettings: Codable, Equatable, Sendable {
    public enum Style: String, Codable, Sendable, CaseIterable {
        /// Um aviso comum do iPhone.
        case notification
        /// Uma Atividade ao Vivo: fica na tela bloqueada até a refeição ser marcada.
        case live
    }

    /// Antecedências oferecidas, em minutos.
    public static let leads = [0, 10, 15, 30]

    public var style = Style.notification
    /// Minutos antes da refeição ou da vitamina.
    public var lead = 0
    /// `MealSlot.text` das refeições sem lembrete, em qualquer cardápio.
    public var muted: Set<String> = []
    /// As vitaminas longe de qualquer refeição.
    public var looseVitamins = true
    /// No fim do dia, um só lembrete com as vitaminas que faltaram.
    public var eveningCheck = true
    public var eveningMinutes = 21 * 60

    public init() {}
}

/// Uma refeição da dieta, para ligar ou desligar o lembrete dela.
public struct ReminderChoice: Equatable, Identifiable, Sendable {
    /// `MealSlot.text`
    public let id: String
    public let meal: Meal
    /// Os horários dela na semana, em ordem.
    public let minutes: [Int]

    /// "12:30", ou "12:00 e 12:30" quando muda com o dia.
    public var times: String { minutes.map(Format.time).joinedInPortuguese }
}

extension Diet {
    /// As refeições da semana, sem repetir a mesma refeição de cardápios diferentes, na ordem do dia.
    public var reminderChoices: [ReminderChoice] {
        var found: [String: [Meal]] = [:]
        for weekday in Weekday.allCases {
            guard let plan = plan(week[weekday]) else { continue }
            for entry in DayOverview(plan: plan, weekday: weekday, log: DayLog()).meals { found[entry.id, default: []].append(entry.meal) }
        }
        // Entre "Café da manhã" e "Café da manhã pós-treino", o nome curto serve aos dois.
        return found.map { id, meals in
            let meal = meals.min { $0.name.count < $1.name.count } ?? meals[0]
            return ReminderChoice(id: id, meal: meal, minutes: Set(meals.map(\.minutes)).sorted())
        }
            .sorted { ($0.minutes[0], $0.id) < ($1.minutes[0], $1.id) }
    }

    /// Se algum dia tem vitamina longe das refeições.
    public var hasLooseVitamins: Bool {
        Weekday.allCases.contains { weekday in
            plan(week[weekday]).map { DayOverview(plan: $0, weekday: weekday, log: DayLog()).vitaminGroups.contains(where: \.isOutsideMeals) } ?? false
        }
    }
}
