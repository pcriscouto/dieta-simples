import DietDomain
import Foundation

/// O que a versão 1 gravava. Só existe para converter.
struct DiaryV1: Decodable {
    struct Content: Decodable { var diary: DiaryV1 }

    var diet: Diet?
    var previousDiet: Diet?
    /// `CalendarDay.key` → o cardápio fixado naquele dia.
    var past: [String: DayPlan]?
    var logs: [String: DiaryV2.Log]
    var wantsReminders: Bool?

    /// Cada dia continua mostrando o mesmo: os fixados, o cardápio deles; os outros, a dieta atual.
    var converted: DiaryV2 {
        var logs = logs
        var versions: [DietVersion] = []
        if let diet {
            // As antigas não precisam do documento original.
            var plain = diet
            plain.source = ""
            versions = [DietVersion(since: DietVersion.beginning, diet: plain)]
            for (key, plan) in (past ?? [:]).sorted(by: { $0.key < $1.key }) {
                guard let (day, next) = CalendarDay.named(key) else { continue }
                if versions.last?.since == key { versions.removeLast() }
                versions.append(DietVersion(since: key, diet: plain.with(plan, on: day.weekday)))
                versions.append(DietVersion(since: next.key, diet: plain))
                // A troca feita só naquele dia já está no cardápio fixado.
                logs[key]?.planID = nil
            }
            versions = versions.reduce(into: []) { if $0.last?.diet != $1.diet { $0.append($1) } }
            versions[versions.count - 1].diet = diet
        }
        return DiaryV2(versions: versions, previousDiet: previousDiet, logs: logs, wantsReminders: wantsReminders)
    }
}

extension Diet {
    /// Esta dieta com outro cardápio no dia da semana.
    fileprivate func with(_ plan: DayPlan, on weekday: Weekday) -> Diet {
        var diet = self
        if let index = diet.plans.firstIndex(where: { $0.id == plan.id }) { diet.plans[index] = plan } else { diet.plans.append(plan) }
        diet.week[weekday] = plan.id
        return diet
    }
}
