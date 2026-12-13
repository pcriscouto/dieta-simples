import DietDomain
import Foundation

/// Devolve à IA a dieta como ela está no app.
///
/// Parte do documento original, que guarda dados que o app não usa, e aplica o que a pessoa mudou.
enum DietExporter {
    static func json(_ diet: Diet) -> String {
        guard var root = try? JSONSerialization.jsonObject(with: Data(diet.source.utf8)) as? [String: Any] else {
            return diet.source
        }
        if var bodies = root["plans"] as? [[String: Any]], bodies.count == diet.plans.count {
            for (index, plan) in diet.plans.enumerated() {
                bodies[index]["days"] = diet.days(of: plan.id).map { $0.rawValue + 1 }
                apply(plan, to: &bodies[index])
            }
            root["plans"] = bodies
        } else if let plan = diet.plans.first {
            apply(plan, to: &root)
        }
        guard let data = try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .withoutEscapingSlashes])
        else { return diet.source }
        return String(decoding: data, as: UTF8.self)
    }

    private static func apply(_ plan: DayPlan, to body: inout [String: Any]) {
        if let supplements = body["supplements"] as? [[String: Any]] {
            let kept = Set(plan.vitamins.map(\.slug))
            body["supplements"] = supplements.filter { kept.contains(($0["name"] as? String ?? "").slug) }
        }
        // No formato, a primeira opção é a padrão: a preferida sobe para o começo.
        if var meals = body["meals"] as? [[String: Any]], meals.count == plan.meals.count {
            for (index, meal) in plan.meals.enumerated() where meal.preferredIndex > 0 {
                guard var options = meals[index]["options"] as? [Any], options.indices.contains(meal.preferredIndex)
                else { continue }
                options.insert(options.remove(at: meal.preferredIndex), at: 0)
                meals[index]["options"] = options
            }
            body["meals"] = meals
        }
    }

    /// As vitaminas adicionadas à mão têm dose em texto livre, então vão por escrito. Vazio quando não há.
    static func manualVitamins(_ diet: Diet) -> String {
        let lines = (diet.plans.first?.vitamins ?? []).filter(\.isManual).map { vitamin in
            let moment =
                switch vitamin.moment {
                case .meal(let type): "junto com: \(type.title.lowercasedFirst)"
                case .time(let minutes): "às \(Format.time(minutes))"
                }
            return "- \(vitamin.name), \(vitamin.dose), \(moment)"
        }
        guard !lines.isEmpty else { return "" }
        return "\n\nTambém tomo estas vitaminas. Inclua em todos os cardápios:\n" + lines.joined(separator: "\n")
    }
}
