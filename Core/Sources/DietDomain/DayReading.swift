/// O que o app nota sobre hoje e os últimos dias, com a conta pronta: o ritmo da água pela hora, como o dia fecha se a
/// pessoa seguir o que ainda está no plano, e o que se repete na semana. A Conversa parte daqui para dar opinião.
public struct DayReading: Equatable, Sendable {
    public struct Note: Equatable, Identifiable, Sendable {
        public enum Tone: Equatable, Sendable { case attention, good }

        public let id: String
        public let measure: Measure
        public let tone: Tone
        /// Uma frase com o número: "Faltam **38 g de proteína** para a meta, mesmo seguindo o plano."
        public let text: String
        /// O que a pessoa perguntaria ao ler a frase.
        public let question: String
        /// Quanto pesa, para ordenar: o que ainda dá para mudar hoje vem antes do padrão da semana.
        let weight: Double
    }

    /// Da mais importante para a menos.
    public let notes: [Note]
    /// A água que, pela hora, já devia ter sido tomada. `nil` antes da primeira refeição ou sem meta.
    public let expectedWaterMl: Int?
    /// Como o dia fecha se a pessoa comer o que ainda está no plano.
    public let projectedKcal: Int?
    public let projectedMacros: Macros?

    /// O que mais vale dizer agora: o que pede atenção, senão o que está bom.
    public var top: Note? { notes.first }

    /// - Parameter recent: os últimos dias, com hoje no fim.
    public init(_ diary: Diary, recent: [CalendarDay], minutes: Int) {
        guard let today = recent.last, let overview = diary.overview(of: today) else {
            (notes, expectedWaterMl, projectedKcal, projectedMacros) = ([], nil, nil, nil)
            return
        }
        var notes: [Note] = []
        let pace = Self.pace(overview, minutes: minutes)

        // A água, pelo relógio: a meta se espalha da primeira à última refeição.
        let waterGoal = overview.plan.waterMl
        let expected = pace.map { Int((Double(waterGoal) * $0 / 100).rounded()) * 100 }
        expectedWaterMl = waterGoal > 0 ? expected : nil
        if let expected, waterGoal > 0 {
            let gap = expected - overview.waterMl
            if overview.waterMl >= waterGoal {
                notes.append(Note(
                    id: "agua-hoje", measure: .water, tone: .good,
                    text: "Meta de água batida: **\(Format.liters(overview.waterMl))** hoje.",
                    question: "Como foi meu dia até agora?", weight: 0.15))
            } else if gap >= 400, pace ?? 0 >= 0.2 {
                notes.append(Note(
                    id: "agua-hoje", measure: .water, tone: .attention,
                    text: (overview.waterMl == 0 ? "Nenhuma água marcada hoje." : "Você tomou **\(Format.liters(overview.waterMl))** de água.")
                        + " Pela hora, já seria uns **\(Format.liters(expected))**.",
                    question: "Como chego na meta de água hoje?", weight: 0.4 + Double(gap) / Double(waterGoal)))
            }
        }

        // A comida: o que já foi, mais o que ainda está no plano.
        let open = overview.meals.filter { !$0.isSettled }
        let kcal = overview.kcalEaten + open.reduce(0) { $0 + $1.served.kcal }
        let macros = open.reduce(overview.macrosEaten) { $0 + $1.served.macros }
        projectedKcal = kcal
        projectedMacros = macros
        // Sem nada comido, o dia é o plano, que já bate as metas.
        let hasEaten = overview.meals.contains(where: \.isSettled) || !overview.extras.isEmpty
        if hasEaten {
            notes += Self.dayNotes(overview, kcal: kcal, macros: macros, isOver: open.isEmpty)
        }

        notes += Self.weekNotes(diary, days: recent.dropLast().suffix(7))
        self.notes = notes.sorted { $0.weight > $1.weight }
    }

    /// De 0, na primeira refeição, a 1, na última. `nil` antes da primeira.
    private static func pace(_ overview: DayOverview, minutes: Int) -> Double? {
        let times = overview.meals.map(\.meal.minutes)
        guard let first = times.min(), let last = times.max(), minutes >= first else { return nil }
        guard last > first else { return 1 }
        return min(Double(minutes - first) / Double(last - first), 1)
    }

    private static func dayNotes(_ overview: DayOverview, kcal: Int, macros: Macros, isOver: Bool) -> [Note] {
        var notes: [Note] = []
        let closing = isOver ? "" : ", mesmo seguindo o plano"
        let goal = overview.kcalGoal
        if goal > 0 {
            let delta = kcal - goal
            let share = Double(abs(delta)) / Double(goal)
            if delta > 0, share >= 0.1 {
                notes.append(Note(
                    id: "calorias-hoje", measure: .calories, tone: .attention,
                    text: isOver ? "O dia fechou **\(Format.number(delta)) kcal** acima da meta."
                        : "Com o que ainda está no plano, o dia passa **\(Format.number(delta)) kcal** da meta.",
                    question: isOver ? "Como equilibro amanhã?" : "Como equilibro o resto do dia?", weight: 0.5 + share))
            } else if delta < 0, share >= 0.15, macros.proteinG > 0 || isOver {
                notes.append(Note(
                    id: "calorias-hoje", measure: .calories, tone: .attention,
                    text: "O dia fecha **\(Format.number(-delta)) kcal** abaixo da meta\(closing).",
                    question: isOver ? "Comi pouco hoje?" : "Como completo as calorias hoje?", weight: 0.3 + share))
            }
        }
        if let target = overview.macroGoals.proteinG, target > 0, !macros.isMinimum(.protein) {
            let gap = target - macros.proteinG
            if gap / target >= 0.1 {
                notes.append(Note(
                    id: "proteina-hoje", measure: .protein, tone: .attention,
                    text: "Faltam **\(Format.grams(gap)) de proteína** para a meta\(closing).",
                    question: isOver ? "Como caprichar na proteína amanhã?" : "Como fecho a proteína hoje?", weight: 0.55 + gap / target))
            }
        }
        for measure in [Measure.carbs, .fat] {
            let target = measure == .carbs ? overview.macroGoals.carbsG : overview.macroGoals.fatG
            let value = measure == .carbs ? macros.carbsG : macros.fatG
            guard let target, target > 0, !macros.isMinimum(measure) else { continue }
            let excess = value - target
            if excess / target >= 0.2 {
                notes.append(Note(
                    id: "\(measure.rawValue)-hoje", measure: measure, tone: .attention,
                    text: "\(measure.name) vai passar **\(Format.grams(excess))** da meta\(isOver ? "" : " com o resto do plano").",
                    question: isOver ? "Como equilibro amanhã?" : "Como equilibro o resto do dia?", weight: 0.3 + excess / target / 2))
            }
        }
        if notes.isEmpty, isOver {
            notes.append(Note(
                id: "dia-certo", measure: .calories, tone: .good,
                text: "Dia fechado perto das metas de calorias e proteína.",
                question: "Como foi meu dia?", weight: 0.2))
        }
        return notes
    }

    /// O que se repete nos dias com marca, sem contar hoje, que ainda está aberto.
    private static func weekNotes(_ diary: Diary, days: ArraySlice<CalendarDay>) -> [Note] {
        let records = days.map { diary.record(of: $0) }.filter { record in
            !record.entries.isEmpty && !record.missed.contains { !$0.isSkipped }
        }
        let watered = days.map { diary.record(of: $0) }.filter { $0.waterMl > 0 || !$0.entries.isEmpty }
        var notes: [Note] = []
        func period(_ count: Int, of total: Int) -> String { count == total ? "nos últimos **\(total) dias**" : "em **\(count) dos últimos \(total) dias**" }

        if records.count >= 3 {
            let protein = records.filter { $0.goal(.protein) ?? 0 > 0 && !$0.isMinimum(.protein) }
            let low = protein.filter { $0.value(.protein) < ($0.goal(.protein) ?? 0) * 0.9 }
            if protein.count >= 3, low.count * 2 >= protein.count, let average = Measure.protein.average(low), let goal = Self.goal(.protein, of: low) {
                notes.append(Note(
                    id: "proteina-semana", measure: .protein, tone: .attention,
                    text: "Proteína abaixo da meta \(period(low.count, of: protein.count)), com média de **\(Format.grams(average))** para \(Format.grams(goal)).",
                    question: "Como bater a proteína todo dia?", weight: 0.3 + Double(low.count) / Double(protein.count) / 5))
            } else if protein.count >= 3, low.isEmpty {
                notes.append(Note(
                    id: "proteina-semana", measure: .protein, tone: .good,
                    text: "Proteína na meta \(period(protein.count, of: protein.count)).",
                    question: "Como foi minha semana?", weight: 0.12))
            }
            let high = records.filter { record in record.goal(.calories).map { record.value(.calories) > $0 * 1.1 } ?? false }
            if high.count * 2 >= records.count, let average = Measure.calories.average(high), let goal = Self.goal(.calories, of: high) {
                notes.append(Note(
                    id: "calorias-semana", measure: .calories, tone: .attention,
                    text: "Calorias acima da meta \(period(high.count, of: records.count)), com média de **\(Format.number(Int(average))) kcal** para \(Format.number(Int(goal))).",
                    question: "O que está passando das calorias?", weight: 0.28 + Double(high.count) / Double(records.count) / 5))
            }
        }
        if watered.count >= 3 {
            let goals = watered.filter { $0.goal(.water) ?? 0 > 0 }
            let low = goals.filter { $0.value(.water) < ($0.goal(.water) ?? 0) - 500 }
            if goals.count >= 3, low.count * 2 >= goals.count, let goal = Self.goal(.water, of: low) {
                let average = low.reduce(0) { $0 + $1.waterMl } / low.count
                let text = average < 100 ? "Nenhuma água marcada \(period(low.count, of: goals.count))."
                    : "Água abaixo da meta \(period(low.count, of: goals.count)), perto de **\(Format.liters(average / 100 * 100))** por dia para \(Format.liters(Int(goal)))."
                notes.append(Note(
                    id: "agua-semana", measure: .water, tone: .attention,
                    text: text,
                    question: "Como lembrar de tomar água?", weight: 0.27 + Double(low.count) / Double(goals.count) / 5))
            }
        }
        return notes
    }

    /// A meta média dos dias, que muda com o cardápio de cada um.
    private static func goal(_ measure: Measure, of records: [DayRecord]) -> Double? {
        let goals = records.compactMap { $0.goal(measure) }
        guard !goals.isEmpty else { return nil }
        let mean = goals.reduce(0, +) / Double(goals.count)
        return measure == .water ? (mean / 100).rounded() * 100 : mean.rounded()
    }
}

extension DayReading.Note {
    /// Sem os asteriscos do negrito, para quem não desenha markdown.
    public var plainText: String { text.replacing("**", with: "") }
}
