/// O que se acompanha de um dia.
public enum Measure: String, CaseIterable, Sendable {
    case calories, protein, carbs, fat, water, vitamins

    public var name: String {
        switch self {
        case .calories: "Calorias"
        case .protein: "Proteína"
        case .carbs: "Carboidrato"
        case .fat: "Gordura"
        case .water: "Água"
        case .vitamins: "Vitaminas"
        }
    }

    /// Vazia nas vitaminas, que se contam.
    public var unit: String {
        switch self {
        case .calories: "kcal"
        case .protein, .carbs, .fat: "g"
        case .water: "L"
        case .vitamins: ""
        }
    }

    /// Só o número: "1.630", "2,5".
    public func number(_ value: Double) -> String {
        switch self {
        case .water: Format.number(value / 1000)
        case .vitamins: Format.number(value)
        default: Format.number(Int(value.rounded()))
        }
    }

    /// Com a unidade: "1.630 kcal", "2,5 L".
    public func text(_ value: Double) -> String { unit.isEmpty ? number(value) : "\(number(value)) \(unit)" }

    /// A média por dia, arredondada. Só dos dias com algo marcado; `nil` se não há nenhum.
    public func average(_ records: [DayRecord]) -> Double? {
        let values = records.map { $0.value(self) }.filter { $0 > 0 }
        guard !values.isEmpty else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        return switch self {
        case .calories: (mean / 10).rounded() * 10
        case .water: (mean / 100).rounded() * 100
        case .vitamins: (mean * 10).rounded() / 10
        default: mean.rounded()
        }
    }

    /// Da comida, e não da água nem das vitaminas.
    public var isFood: Bool { self != .water && self != .vitamins }

    /// Quanto um prato tem desta medida. `nil` se não dá para saber.
    public func amount(in entry: DayRecord.Entry) -> Double? {
        let macros = entry.dish.macros
        switch self {
        case .calories: return Double(entry.kcal)
        case .protein: return entry.dish.items.isEmpty ? nil : macros.proteinG
        case .carbs: return macros.isComplete && !entry.dish.items.isEmpty ? macros.carbsG : nil
        case .fat: return macros.isComplete && !entry.dish.items.isEmpty ? macros.fatG : nil
        case .water, .vitamins: return nil
        }
    }
}

/// O que ficou registrado num dia, para o histórico: o que foi comido, a água e as vitaminas.
public struct DayRecord: Equatable, Identifiable, Sendable {
    public struct Entry: Equatable, Identifiable, Sendable {
        /// O lugar no dia: "lunch/750".
        public let id: String
        /// "Almoço" ou, fora do plano, "Almoço, 12:50" e "17:05".
        public let mealName: String
        public let dish: MealOption
        public let kcal: Int
        /// A hora em que foi comido.
        public let minutes: Int
    }

    /// Uma refeição do cardápio que não foi comida.
    public struct Missed: Equatable, Identifiable, Sendable {
        public let id: String
        public let mealName: String
        public let minutes: Int
        /// `false` quando só não há marca: não dá para saber se foi comida.
        public let isSkipped: Bool
    }

    public struct Dose: Equatable, Identifiable, Sendable {
        public let id: String
        public let name: String
        /// "Almoço" ou, longe de qualquer refeição, "15:00".
        public let moment: String
        public let isTaken: Bool
    }

    public let day: CalendarDay
    /// Só o que foi comido, na ordem do dia. Pratos pulados e refeições sem marca não entram.
    public let entries: [Entry]
    /// O que o cardápio tinha e não foi comido, na ordem do dia.
    public let missed: [Missed]
    public let doses: [Dose]
    public let waterMl: Int
    fileprivate let macros: Macros
    /// Vazias num dia sem cardápio.
    fileprivate let goals: [Measure: Double]

    public var id: String { day.key }
    public var kcal: Int { entries.reduce(0) { $0 + $1.kcal } }
    public var isEmpty: Bool { entries.isEmpty && waterMl == 0 && !doses.contains(where: \.isTaken) }
    /// O prato que representa o dia.
    public var mainEntry: Entry? {
        entries.reduce(nil) { best, entry in best.map { $0.kcal >= entry.kcal } == true ? best : entry }
    }

    public func value(_ measure: Measure) -> Double {
        switch measure {
        case .calories: Double(kcal)
        case .protein: macros.proteinG
        case .carbs: macros.carbsG
        case .fat: macros.fatG
        case .water: Double(waterMl)
        case .vitamins: Double(doses.count { $0.isTaken })
        }
    }

    /// `nil` quando a dieta não permite saber.
    public func goal(_ measure: Measure) -> Double? { goals[measure] }

    /// De 0 a 1.
    public func share(_ measure: Measure) -> Double {
        guard let goal = goals[measure], goal > 0 else { return 0 }
        return min(value(measure) / goal, 1)
    }

    /// Com um alimento que o app não conhece por inteiro, o que se sabe dos macros é só um mínimo.
    public func isMinimum(_ measure: Measure) -> Bool {
        [.protein, .carbs, .fat].contains(measure) && !macros.isComplete
    }
}

extension Diary {
    /// Sai das marcas, e não do cardápio: uma refeição que ele não tem mais também foi comida.
    public func record(of day: CalendarDay) -> DayRecord {
        let overview = overview(of: day)
        let plans = diet(on: day)?.plans ?? []
        let minutes = { (mark: DayLog.MealMark) in mark.minutes ?? mark.planned.minutes ?? mark.planned.slot.usualMinutes ?? 0 }
        let meals = (logs[day.key]?.meals ?? [])
            .sorted { (minutes($0), $0.planned.slot.text) < (minutes($1), $1.planned.slot.text) }
            .compactMap { mark -> (minutes: Int, entry: DayRecord.Entry)? in
                guard let eaten = mark.eaten else { return nil }
                let slot = mark.planned.slot
                let entry = overview?.meals.first { $0.isEaten && $0.planned == mark.planned }
                // Fora do cardápio do dia, o registro só tem o nome sem acentos: o original pode estar em outro cardápio.
                let name = entry?.meal.name
                    ?? slot.name.flatMap { name in plans.lazy.flatMap(\.meals).first { $0.name.slug == name }?.name }
                    ?? slot.type.title
                return (minutes(mark), DayRecord.Entry(
                    id: "\(slot.text)/\(mark.planned.minutes ?? -1)", mealName: name, dish: entry?.dish ?? eaten.dish, kcal: eaten.kcal,
                    minutes: minutes(mark)))
            }
        let extras = (logs[day.key]?.extras ?? []).map { extra in
            let meal = overview?.meals.first { $0.extras.contains(extra) }?.meal.name
            return (minutes: extra.minutes, entry: DayRecord.Entry(
                id: extra.key, mealName: [meal, Format.time(extra.minutes)].compactMap(\.self).joined(separator: ", "), dish: extra.dish, kcal: extra.kcal,
                minutes: extra.minutes))
        }
        // Na mesma hora, a refeição vem antes do que foi comido com ela.
        let entries = (meals + extras).enumerated().sorted { ($0.element.minutes, $0.offset) < ($1.element.minutes, $1.offset) }.map(\.element.entry)
        let doses = (overview?.vitaminGroups ?? []).flatMap { group in
            group.entries.map {
                DayRecord.Dose(
                    id: $0.id, name: $0.vitamin.name, moment: group.isOutsideMeals ? Format.time($0.minutes) : group.title,
                    isTaken: $0.isTaken)
            }
        }
        let missed = (overview?.meals ?? []).filter { !$0.isEaten }.map {
            DayRecord.Missed(id: "falta/\($0.id)", mealName: $0.meal.name, minutes: $0.meal.minutes, isSkipped: $0.isSkipped)
        }
        var goals: [Measure: Double] = [:]
        if let overview {
            goals = [.calories: Double(overview.kcalGoal), .water: Double(overview.plan.waterMl), .vitamins: Double(doses.count)]
            goals[.protein] = overview.macroGoals.proteinG
            goals[.carbs] = overview.macroGoals.carbsG
            goals[.fat] = overview.macroGoals.fatG
        }
        return DayRecord(
            day: day, entries: entries, missed: missed, doses: doses, waterMl: waterMl(on: day),
            macros: overview?.macrosEaten ?? entries.reduce(Macros()) { $0 + $1.dish.macros }, goals: goals)
    }
}
