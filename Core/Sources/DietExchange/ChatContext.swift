import DietDomain
import Foundation

/// O que a pessoa deixa a Conversa ver.
public struct ChatSharing: Equatable, Sendable {
    public var diet: Bool
    public var log: Bool
    public var vitamins: Bool

    public init(diet: Bool = true, log: Bool = true, vitamins: Bool = true) {
        (self.diet, self.log, self.vitamins) = (diet, log, vitamins)
    }
}

/// As instruções da Conversa, com a dieta e o registro de agora. São refeitas a cada pergunta.
public enum ChatContext {
    /// - Parameters:
    ///   - days: os dias do registro, com hoje no fim.
    ///   - minutes: a hora de agora.
    ///   - own: os alimentos da pessoa.
    public static func instructions(
        _ diary: Diary, days: [CalendarDay], minutes: Int, own: [FoodPortion], sharing: ChatSharing
    ) -> String {
        var parts: [String] = []
        if let today = days.last { parts.append("Agora: \(today.weekday.name.lowercased()), \(today.key), \(Format.hhmm(minutes)).") }
        let hidden = "a pessoa preferiu não mostrar. Se precisar, diga que dá para liberar na conta do ChatGPT, dentro do app."
        if let diet = diary.diet, sharing.diet {
            if let today = days.last, let plan = diary.overview(of: today)?.plan { parts.append("Cardápio de hoje: \(plan.name), plan \"\(plan.id)\".") }
            parts.append("## A dieta\n\n" + diet.plans.map { plan($0, of: diet) }.joined(separator: "\n\n"))
        } else {
            parts.append("## A dieta\n\nSem acesso: \(hidden) Sem a dieta, não use \"menu\", \"options\", \"changes\", \"adjust\" nem \"meal\" em \"ate\".")
        }
        if sharing.vitamins {
            let lines = (diary.diet?.plans ?? []).map { plan in
                "- \(plan.name): " + (plan.vitamins.isEmpty ? "nenhuma" : plan.vitamins.map(vitamin).joined(separator: "; "))
            }
            parts.append("## Vitaminas\n\n" + lines.joined(separator: "\n"))
        } else {
            parts.append("## Vitaminas\n\nSem acesso: \(hidden)")
        }
        if sharing.log, sharing.diet, let today = days.last, let overview = diary.overview(of: today) {
            parts.append("## Hoje, frente às metas\n\n" + goals(overview))
            parts.append("## O que o app notou\n\n" + reading(diary, days: days, minutes: minutes, overview))
        }
        parts.append("## O que foi marcado\n\n" + (sharing.log ? log(diary, days) : "Sem acesso: \(hidden) Não use \"day\", \"days\" nem \"week\"."))
        if sharing.diet { parts.append("## Alimentos do app, cada um com a sua medida\n\n" + AnsweredDish.foodList(own: own)) }
        return Resource.text("pedido-conversa").replacing("{{DADOS}}", with: parts.joined(separator: "\n\n"))
    }

    private static func plan(_ plan: DayPlan, of diet: Diet) -> String {
        let days = diet.days(of: plan.id)
        let goal = plan.kcalGoal(on: days.first ?? .monday)
        let macros = plan.macroGoals(on: days.first ?? .monday).text
        let meals = plan.meals.sorted { $0.minutes < $1.minutes }.map { meal in
            let options = meal.options.enumerated().map { index, dish in
                "  - \(dish.name)\(index == meal.preferredIndex ? " (o de sempre)" : ""), \(dish.kcal) kcal, "
                    + "\(dish.macros.text): \(dish.items.map { "\($0.amount.text) de \($0.name)" }.joined(separator: "; "))"
            }
            return "- \(meal.name), \(Format.hhmm(meal.minutes)), meal \"\(meal.id)\"\n" + options.joined(separator: "\n")
        }
        return "### \(plan.name), plan \"\(plan.id)\"\n\nDias: \(Format.days(days)). Meta: \(goal) kcal, \(macros); \(Format.liters(plan.waterMl)) de água.\n\n"
            + meals.joined(separator: "\n")
    }

    /// A conta pronta do que falta hoje, e de quanto cada refeição em aberto precisa para as metas fecharem.
    static func goals(_ overview: DayOverview) -> String {
        let goal = overview.macroGoals
        let eaten = overview.macrosEaten
        let open = overview.meals.filter { !$0.isSettled }
        func grams(_ value: Double?) -> String { value.map { Format.grams(max($0, 0)) } ?? "sem meta" }
        var lines = [
            "Meta: \(overview.kcalGoal) kcal; proteína \(grams(goal.proteinG)), carboidrato \(grams(goal.carbsG)), gordura \(grams(goal.fatG)).",
            "Já comido: \(overview.kcalEaten) kcal, \(eaten.text)\(eaten.isComplete ? "" : " (falta saber de \(eaten.unknown.map(\.lowercasedFirst).joinedInPortuguese))").",
        ]
        guard !open.isEmpty else {
            lines.append("Nenhuma refeição em aberto.")
            return lines.joined(separator: "\n")
        }
        lines.append("Em aberto, como está no plano:")
        for entry in open {
            lines.append("- \(entry.meal.name), \(Format.hhmm(entry.meal.minutes)), meal \"\(entry.meal.id)\": \(entry.served.name), \(entry.served.kcal) kcal, \(entry.served.macros.text)")
        }
        lines.append("Para as metas fecharem, contando o plano das outras refeições em aberto, cada uma precisa de cerca de:")
        for entry in open {
            let others = open.filter { $0.id != entry.id }
            let kcal = overview.kcalGoal - overview.kcalEaten - others.reduce(0) { $0 + $1.served.kcal }
            let rest = others.reduce(Macros()) { $0 + $1.served.macros } + eaten
            func need(_ goal: Double?, _ done: Double) -> String { goal.map { Format.grams(max($0 - done, 0)) } ?? "sem meta" }
            lines.append("- \(entry.meal.name): \(max(kcal, 0)) kcal; proteína \(need(goal.proteinG, rest.proteinG)), "
                + "carboidrato \(need(goal.carbsG, rest.carbsG)), gordura \(need(goal.fatG, rest.fatG))")
        }
        return lines.joined(separator: "\n")
    }

    /// O ritmo de hoje e o que se repete na semana, com a conta feita: é daqui que sai a opinião.
    static func reading(_ diary: Diary, days: [CalendarDay], minutes: Int, _ overview: DayOverview) -> String {
        let reading = DayReading(diary, recent: days, minutes: minutes)
        var lines: [String] = []
        let water = "Água: \(Format.liters(overview.waterMl)) de \(Format.liters(overview.plan.waterMl))"
        lines.append(water + (reading.expectedWaterMl.map { "; pela hora, o esperado seria \(Format.liters($0))." } ?? "; o dia ainda não começou."))
        if let kcal = reading.projectedKcal, let macros = reading.projectedMacros {
            lines.append("Se seguir o que ainda está no plano, o dia fecha com \(kcal) de \(overview.kcalGoal) kcal e \(macros.text).")
        }
        lines.append(reading.notes.isEmpty ? "Nada fora do comum." : "Em ordem de importância:")
        lines += reading.notes.map { "- \($0.tone == .good ? "Bom" : "Atenção"): \($0.plainText)" }
        return lines.joined(separator: "\n")
    }

    private static func vitamin(_ vitamin: Vitamin) -> String {
        let moment =
            switch vitamin.moment {
            case .time(let minutes): Format.hhmm(minutes)
            case .meal(let type): "com: \(type.title.lowercasedFirst)"
            }
        return "\(vitamin.name), \(vitamin.dose), \(moment)"
    }

    /// A conta dos últimos sete dias vai pronta: contar linhas é onde a IA mais erra.
    private static func log(_ diary: Diary, _ days: [CalendarDay]) -> String {
        let recent = Array(days.suffix(7))
        var seen = Set<String>()
        let names = recent.compactMap { diary.overview(of: $0) }.flatMap(\.meals)
            .sorted { $0.meal.minutes < $1.meal.minutes }.map(\.meal.name).filter { seen.insert($0.slug).inserted }
        let week = names.compactMap { MealWeek($0, in: recent, of: diary) }.map {
            "- \($0.name): \($0.plannedCount) no plano, \($0.otherCount) outra coisa, \($0.skippedCount) pulou, \($0.openCount) sem marca"
        }
        let lines = days.compactMap { day -> String? in
            guard diary.logs[day.key] != nil, let overview = diary.overview(of: day) else { return nil }
            let meals = overview.meals.map { entry in
                let what =
                    if entry.isSkipped { "pulou" } else if let eaten = entry.eaten {
                        "\(eaten.isOther ? "outra coisa, " : "")\(entry.dish.name), \(entry.kcal) kcal"
                    } else { "sem marca" }
                return "\(entry.meal.name): \(what)"
            }
            let extras = overview.extras.isEmpty ? "" : "; fora do plano: " + overview.extras.sorted { $0.minutes < $1.minutes }
                .map { "\($0.dish.name) às \(Format.hhmm($0.minutes)), \($0.kcal) kcal" }.joined(separator: ", ")
            return "- \(day.key), \(day.weekday.name.lowercased()), \(overview.plan.name): \(overview.kcalEaten) de \(overview.kcalGoal) kcal, "
                + "\(overview.macrosEaten.text)\(overview.macrosEaten.isComplete ? "" : " (falta saber de \(overview.macrosEaten.unknown.map(\.lowercasedFirst).joinedInPortuguese))"), "
                + "\(Format.liters(overview.waterMl)) de \(Format.liters(overview.plan.waterMl)) de água. \(meals.joined(separator: "; "))\(extras)"
        }
        return "Últimos 7 dias, com hoje:\n" + week.joined(separator: "\n") + "\n\nDia a dia, só os que têm alguma marca:\n"
            + (lines.isEmpty ? "nenhum" : lines.joined(separator: "\n"))
    }
}
