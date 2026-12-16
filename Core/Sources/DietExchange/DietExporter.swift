import DietDomain
import Foundation

/// Devolve à IA a dieta como ela está no app.
///
/// Parte do documento original, que guarda dados que o app não usa, e aplica o que a pessoa mudou.
enum DietExporter {
    static func json(_ diet: Diet) -> String {
        guard let root = try? JSONSerialization.jsonObject(with: Data(diet.source.utf8)) as? [String: Any],
            let file = try? JSONDecoder().decode(DietFile.self, from: Data(diet.source.utf8))
        else { return diet.source }
        var builder = DietBuilder(file: file)
        var writer = Writer(root: root, foods: file.foods ?? [], original: builder.build(source: diet.source))
        return writer.write(diet) ?? diet.source
    }

    /// As vitaminas adicionadas à mão têm dose em texto livre, então vão por escrito. Vazio quando não há.
    static func manualVitamins(_ diet: Diet) -> String {
        let lines = diet.manualVitamins.map { vitamin in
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

/// Reaproveita o trecho original de tudo o que não mudou e escreve só o resto.
private struct Writer {
    typealias JSON = [String: Any]

    var root: JSON
    private var foods: [DietFile.Food]
    private var newFoods: [JSON] = []
    private let original: Diet
    /// Os pratos como vieram, para os que mudaram de refeição ou de cardápio.
    private var options: [(dish: MealOption, body: Any)] = []

    init(root: JSON, foods: [DietFile.Food], original: Diet) {
        self.root = root
        // Falam da leitura passada, não desta dieta.
        self.root["notes"] = nil
        self.foods = foods
        self.original = original
        for (plan, body) in zip(original.plans, Self.bodies(of: root)) {
            for (meal, item) in zip(plan.meals, body["meals"] as? [JSON] ?? []) {
                options += zip(meal.options, item["options"] as? [Any] ?? []).map { ($0, $1) }
            }
        }
    }

    /// Até a versão 3 o único cardápio fica na raiz.
    private static func bodies(of root: JSON) -> [JSON] { root["plans"] as? [JSON] ?? [root] }

    mutating func write(_ diet: Diet) -> String? {
        var bodies = Self.bodies(of: root)
        guard bodies.count == diet.plans.count, original.plans.count == diet.plans.count else { return nil }
        for (index, plan) in diet.plans.enumerated() { apply(plan, from: original.plans[index], to: &bodies[index]) }
        if root["plans"] == nil {
            root = bodies[0]
        } else {
            for (index, plan) in diet.plans.enumerated() {
                bodies[index]["days"] = diet.days(of: plan.id).map { $0.rawValue + 1 }
            }
            root["plans"] = bodies
        }
        if !newFoods.isEmpty { root["foods"] = (root["foods"] as? [Any] ?? []) + newFoods }
        return (try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .withoutEscapingSlashes]))
            .map { String(decoding: $0, as: UTF8.self) }
    }

    private mutating func apply(_ plan: DayPlan, from before: DayPlan, to body: inout JSON) {
        let meals = body["meals"] as? [JSON] ?? []
        body["meals"] = plan.meals.map { meal in
            let index = before.meals.firstIndex { $0.id == meal.id }
            return json(of: meal, from: index.map { before.meals[$0] }, index.map { meals[$0] })
        }
        if plan.waterMl != before.waterMl {
            body["hydration"] = (body["hydration"] as? JSON ?? [:]).merging(["dailyMl": plan.waterMl]) { $1 }
        }
        if let supplements = body["supplements"] as? [JSON] {
            body["supplements"] = self.supplements(supplements, of: plan)
        }
    }

    /// Só os horários mudam: os de uma refeição que foi para outra hora.
    private func supplements(_ supplements: [JSON], of plan: DayPlan) -> [JSON] {
        let kept = Set(plan.vitamins.filter { !$0.isManual }.map(\.slug))
        return supplements.enumerated().compactMap { index, supplement in
            guard kept.contains((supplement["name"] as? String ?? "").slug) else { return nil }
            var supplement = supplement
            supplement["schedules"] = (supplement["schedules"] as? [JSON] ?? []).enumerated().map { turn, schedule in
                let id = DietBuilder.vitaminID(plan: plan.id, supplement: index, schedule: turn)
                guard case .time(let minutes) = plan.vitamins.first(where: { $0.id == id })?.moment else { return schedule }
                return schedule.merging(["time": Format.time(minutes)]) { $1 }
            }
            return supplement
        }
    }

    private mutating func json(of meal: Meal, from before: Meal?, _ body: JSON?) -> JSON {
        var json = body ?? ["key": meal.id, "type": meal.type.rawValue, "days": "daily"]
        if meal.name != before?.name { json["name"] = meal.name }
        json["time"] = Format.time(meal.minutes)
        let own = before.map { Array(zip($0.options, body?["options"] as? [Any] ?? [])) } ?? []
        var options = meal.options.map { dish in
            own.first { $0.0 == dish }?.1 ?? self.options.first { $0.dish == dish }?.body ?? self.json(of: dish)
        }
        // No formato, a primeira opção é a padrão: a preferida sobe para o começo.
        options.insert(options.remove(at: meal.preferredIndex), at: 0)
        json["options"] = options
        return json
    }

    private mutating func json(of dish: MealOption) -> Any {
        var json: JSON = ["name": dish.name, "items": dish.items.map { item(of: $0) }]
        json["image"] = dish.imageURL?.absoluteString
        return json
    }

    private mutating func item(of portion: FoodPortion) -> JSON {
        for food in foods where food.name == portion.name {
            let quantity = portion.amount.quantity ?? 1
            // "4 fatias" pode ser 4 porções de "1 fatia" ou 2 de "2 fatias".
            let base = Amount(food.servingDescription ?? "").quantity ?? 1
            for (unit, quantity) in [
                ("grams", quantity), ("milliliters", quantity), ("servings", quantity), ("servings", quantity / max(base, 0.01)),
            ] {
                let item = DietFile.Item(food: food.key, quantity: quantity, unit: unit)
                if let same = DietBuilder.portion(of: food, item), same.amount.text == portion.amount.text,
                    abs(same.kcal - portion.kcal) < 0.5
                {
                    return ["food": food.key, "quantity": quantity, "unit": unit]
                }
            }
        }
        // Um alimento que a dieta não tinha, ou em outra medida: a própria quantidade vira a porção.
        var key = portion.name.slug
        while foods.contains(where: { $0.key == key }) { key += "-2" }
        foods.append(
            .init(
                key: key, name: portion.name, basis: "perServing", kcal: portion.kcal, proteinG: portion.proteinG,
                carbsG: portion.carbsG, fatG: portion.fatG, servingDescription: portion.amount.text))
        var new: JSON = [
            "key": key, "name": portion.name, "basis": "perServing", "kcal": portion.kcal, "proteinG": portion.proteinG,
            "servingDescription": portion.amount.text,
        ]
        new["carbsG"] = portion.carbsG
        new["fatG"] = portion.fatG
        newFoods.append(new)
        return ["food": key, "quantity": 1, "unit": "servings"]
    }
}
