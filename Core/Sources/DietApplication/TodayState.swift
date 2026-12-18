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
    /// Em outro mês, o número do dia não basta.
    private let isThisMonth: Bool
    /// `nil` num dia sem cardápio.
    public let overview: DayOverview?
    /// A faixa do dia: as refeições, o que foi comido fora do plano e o "+". Vazia num dia sem cardápio.
    public let stops: [DayStop]
    /// O cartão em destaque: o aberto pelo toque ou a refeição da vez. `nil` quando todas foram resolvidas.
    public let focus: DayStop?
    /// A refeição da vez, mesmo com outra aberta. `nil` quando todas foram resolvidas.
    public let turn: DayOverview.MealEntry?
    /// Os cardápios da dieta que vale no dia.
    public let plans: [DayPlan]
    public let waterMl: Int
    /// `nil` enquanto a pessoa não decidiu.
    public let wantsReminders: Bool?
    private let tomorrow: DayOverview?

    /// - Parameters:
    ///   - minutes: a hora de quando a pessoa abriu ou usou o app: a refeição da vez não troca sozinha na mão dela.
    ///   - now: a hora de agora, para o "+". Sem ela, vale `minutes`.
    ///   - opened: o lugar da faixa ou a comida fora do plano que foi aberta.
    ///   - adding: a hora escolhida para o "+".
    init(
        _ diary: Diary, day: CalendarDay, today: CalendarDay, tomorrow: CalendarDay, minutes: Int,
        now: Int? = nil, opened: DayStop.ID?, adding: Int? = nil
    ) {
        self.day = day
        isToday = day == today
        isThisMonth = (day.year, day.month) == (today.year, today.month)
        overview = diary.overview(of: day)
        // Num dia que já passou, a hora não importa: vale a primeira que falta.
        turn = overview?.nextMeal(at: day == today ? minutes : nil)
        stops = overview.map { DayStop.stops(of: $0, on: day, now: day == today ? now ?? minutes : nil, chosen: adding) } ?? []
        focus = stops.first { $0.opens(with: opened) } ?? turn.map(DayStop.meal)
        plans = diary.diet(on: day)?.plans ?? []
        waterMl = diary.waterMl(on: day)
        wantsReminders = diary.wantsReminders
        self.tomorrow = day == today ? diary.overview(of: tomorrow) : nil
    }

    /// "Quarta, 16" ou, em outro mês, "Segunda, 30/11".
    public var title: String { "\(day.weekday.name), \(date)" }
    /// "Qua, 16", para letras grandes.
    public var shortTitle: String { "\(day.weekday.shortName), \(date)" }
    private var date: String { "\(day.number)\(isThisMonth ? "" : "/\(day.month)")" }
    /// As de hoje que ficaram para trás: a vez já é de outra, depois delas. Num dia que passou, todas seriam.
    public var forgotten: Set<DayOverview.MealEntry.ID> {
        guard isToday, let overview else { return [] }
        let turn = turn?.meal.minutes ?? .max
        let last = overview.meals.last(where: \.isEaten)?.meal.minutes ?? 0
        return Set(overview.meals.filter { !$0.isSettled && $0.meal.minutes < max(turn, last) }.map(\.id))
    }
    /// Um dia que passou sem nenhuma marca: dá para dizer de uma vez que foi como o plano.
    public var canFollowPlan: Bool {
        guard !isToday, let overview else { return false }
        return overview.meals.allSatisfy { !$0.isSettled } && overview.extras.isEmpty && !overview.meals.isEmpty
    }
    /// A comida fora do plano que pode entrar agora. `nil` num dia sem cardápio.
    public var adding: DayStop.Adding? { stops.lazy.compactMap { if case .adding(let adding) = $0 { adding } else { nil } }.first }
    public var waterGoalMl: Int { overview?.plan.waterMl ?? DayPlan.defaultWaterMl }

    /// Existe assim que não falta nenhuma refeição, mesmo com uma delas aberta.
    public var ending: Ending? {
        guard let overview, turn == nil else { return nil }
        guard overview.isComplete else { return Ending(title: missing(in: overview), message: nil) }
        return Ending(
            title: overview.skippedCount > 0 ? "Dia fechado" : "Dia completo",
            message: tomorrow.flatMap { next in
                next.meals.first.map {
                    "Amanhã é \(next.plan.name.lowercasedFirst). Começa às \(Format.time($0.meal.minutes))."
                }
            })
    }

    /// Quais vitaminas e quanta água, a própria tela mostra.
    private func missing(in overview: DayOverview) -> String {
        if overview.pendingVitamins.isEmpty { return "Só falta a água" }
        return overview.missingWaterMl > 0 ? "Falta pouco" : overview.pendingVitamins.count == 1 ? "Só falta uma" : "Só faltam estas"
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
