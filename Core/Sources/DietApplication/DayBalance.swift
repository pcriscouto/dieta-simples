import DietDomain

/// Compara os registros às metas do próprio dia, na precisão que a tela mostra.
public struct DayBalance {
    public enum Result: Equatable {
        case below(Double), met, above(Double), partial, noGoal
    }

    public let record: DayRecord

    public init(_ record: DayRecord) { self.record = record }

    public var unmarked: Int { record.missed.count { !$0.isSkipped } }
    public var skipped: Int { record.missed.count { $0.isSkipped } }

    public func result(_ item: Measure) -> Result {
        guard let goal = record.goal(item), goal > 0 else { return .noGoal }
        if item.isFood && unmarked > 0 || record.isMinimum(item) { return .partial }
        let value = record.value(item)
        let delta = item == .water ? value - goal : value.rounded() - goal.rounded()
        if delta == 0 { return .met }
        return delta > 0 ? .above(delta) : .below(-delta)
    }

    public func difference(_ item: Measure) -> String {
        func amount(_ value: Double) -> String {
            if item == .water && value < 1000 { return "\(Format.number(Int(value))) ml" }
            return item.text(value)
        }
        switch result(item) {
        case .below(let gap): return "\(amount(gap)) abaixo"
        case .above(let gap): return "\(amount(gap)) acima"
        case .met: return "Na meta"
        case .partial: return "Dados parciais"
        case .noGoal: return "Sem meta"
        }
    }

    /// O maior desvio proporcional entre os nutrientes, sem comparar gramas com calorias.
    public var insight: String {
        if unmarked > 0 {
            return unmarked == 1 ? "Uma refeição ficou sem marca. O total é parcial." : "\(unmarked) refeições ficaram sem marca. O total é parcial."
        }
        if record.entries.isEmpty { return "Nenhuma comida registrada." }
        let macros: [Measure] = [.protein, .carbs, .fat]
        let deviations = macros.compactMap { item -> (Measure, Double)? in
            guard let goal = record.goal(item), goal > 0 else { return nil }
            switch result(item) {
            case .below(let gap), .above(let gap): return (item, gap / goal)
            default: return nil
            }
        }
        if let (item, _) = deviations.max(by: { $0.1 < $1.1 }) {
            return "\(item.name) ficou \(difference(item)) da meta."
        }
        if macros.allSatisfy({ result($0) == .met }) { return "Proteína, carboidrato e gordura na meta." }
        if macros.contains(where: record.isMinimum) { return "Faltam dados de alguns alimentos para comparar todos os nutrientes." }
        return "Confira o que foi registrado em cada refeição."
    }
}
