import DietDomain
import Foundation

/// Converte o arquivo em dieta e junta todos os problemas, para a IA corrigir de uma vez só.
struct DietBuilder {
    static let waterLimits = 500...8000
    /// Folgado: só barra o que é erro de escrita, e não uma dieta diferente.
    static let saneNumbers = 0.0...100_000

    let file: DietFile
    private(set) var errors: [String] = []
    private var foods: [String: DietFile.Food] = [:]

    init(file: DietFile) { self.file = file }

    /// O resultado só vale se `errors` estiver vazio.
    mutating func build(source: String) -> Diet {
        guard DietFile.versions.contains(file.version) else {
            errors.append("Esta dieta usa a versão \(file.version) do formato, que o app ainda não conhece.")
            return Diet(plans: [], week: [:], source: source)
        }
        indexFoods()

        var plans: [DayPlan] = []
        var week: [Weekday: DayPlan.ID] = [:]
        for (index, body) in bodies.enumerated() {
            let plan = plan(body, number: index + 1)
            for day in (body.days?.weekdays ?? []).sorted() {
                if let other = plans.first(where: { $0.id == week[day] }) {
                    errors.append("\(day.name) está em dois cardápios: \(other.name) e \(plan.name).")
                }
                week[day] = plan.id
            }
            plans.append(plan)
        }
        if plans.allSatisfy({ $0.meals.isEmpty && $0.vitamins.isEmpty }), errors.isEmpty {
            errors.append("A dieta não tem refeições nem vitaminas.")
        }
        // Um único cardápio sem dias vale a semana inteira.
        if plans.count == 1, week.isEmpty {
            week = Dictionary(uniqueKeysWithValues: Weekday.allCases.map { ($0, plans[0].id) })
        }
        return Diet(plans: plans, week: week, source: source)
    }

    /// Até a versão 3 há um cardápio só, na raiz, e as refeições trazem os próprios dias.
    private var bodies: [DietFile.Body] {
        if file.version >= 4 { return file.plans ?? [] }
        var body = file.body
        body.days = .daily
        return [body]
    }

    private mutating func indexFoods() {
        for food in file.foods ?? [] where foods.updateValue(food, forKey: food.key) != nil {
            errors.append("O alimento \"\(food.name)\" aparece duas vezes.")
        }
        for food in file.foods ?? [] where ![food.kcal, food.proteinG].allSatisfy(Self.saneNumbers.contains) {
            errors.append("O alimento \"\(food.name)\" tem calorias ou proteína impossíveis.")
        }
    }

    // MARK: Cardápio

    private mutating func plan(_ body: DietFile.Body, number: Int) -> DayPlan {
        let id = "plan-\(number)"
        let given = body.plan?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name = given.isEmpty ? "Cardápio \(number)" : given

        var meals: [Meal] = []
        for (index, item) in (body.meals ?? []).enumerated() {
            if let meal = meal(item, id: "\(id)/\(index + 1)-\(item.key)", plan: name) { meals.append(meal) }
        }
        checkTimes(of: meals, plan: name)

        let water = body.hydration?.dailyMl ?? DayPlan.defaultWaterMl
        if !Self.waterLimits.contains(water) {
            errors.append("\(name): a meta de água (\(water) ml) está fora do limite de 500 a 8.000 ml.")
        }
        let target = body.targets?.kcal
        if let target, target < 1 || !Self.saneNumbers.contains(target) {
            errors.append("\(name): a meta de calorias não é válida.")
        }
        return DayPlan(
            id: id, name: name, targetKcal: target.flatMap { Int(exactly: $0.rounded()) }, waterMl: water, meals: meals,
            vitamins: vitamins(body.supplements ?? [], id: id, plan: name), macroGoals: goals(body.targets))
    }

    private func goals(_ targets: DietFile.Targets?) -> MacroGoals? {
        let positive = { (value: Double?) in value.flatMap(Self.sane).flatMap { $0 > 0 ? $0 : nil } }
        let goals = MacroGoals(
            proteinG: positive(targets?.proteinG), carbsG: positive(targets?.carbsG), fatG: positive(targets?.fatG))
        return goals == MacroGoals() ? nil : goals
    }

    /// Um carboidrato ou uma gordura impossível não impede de usar a dieta: só não se sabe quanto é.
    private static func sane(_ value: Double) -> Double? { saneNumbers.contains(value) ? value : nil }

    private mutating func checkTimes(of meals: [Meal], plan: String) {
        for weekday in Weekday.allCases {
            let times = meals.filter { $0.days.contains(weekday) }.map(\.minutes)
            if let twice = times.first(where: { time in times.count { $0 == time } > 1 }) {
                errors.append("\(plan): duas refeições às \(Format.time(twice)) de \(weekday.name.lowercased()).")
                return
            }
        }
    }

    static func vitaminID(plan: String, supplement: Int, schedule: Int) -> String {
        "\(plan)/vit-\(supplement + 1)-\(schedule + 1)"
    }

    private mutating func vitamins(_ supplements: [DietFile.Supplement], id: String, plan: String) -> [Vitamin] {
        var vitamins: [Vitamin] = []
        for (index, supplement) in supplements.enumerated() {
            for (turn, schedule) in supplement.schedules.enumerated() {
                guard let minutes = minutes(schedule.time, at: "\(plan), \(supplement.name)") else { continue }
                vitamins.append(
                    Vitamin(
                        id: Self.vitaminID(plan: id, supplement: index, schedule: turn), name: supplement.name,
                        dose: Measure.dose(supplement.dose, supplement.doseUnit), moment: .time(minutes),
                        days: schedule.days.weekdays))
            }
        }
        return vitamins
    }

    // MARK: Refeição

    private mutating func meal(_ meal: DietFile.Meal, id: String, plan: String) -> Meal? {
        let type = MealType(rawValue: meal.type) ?? .custom
        let name = meal.name ?? type.title
        let place = "\(plan), \(name)"
        var options: [MealOption] = []
        for item in meal.options { options.append(option(item, at: "\(place), \(item.name)")) }
        if options.isEmpty { errors.append("\(place): nenhuma opção de prato.") }
        guard let minutes = minutes(meal.time, at: place), !options.isEmpty else { return nil }
        return Meal(id: id, type: type, name: name, minutes: minutes, days: meal.days.weekdays, options: options)
    }

    private mutating func option(_ option: DietFile.Option, at place: String) -> MealOption {
        if option.items.isEmpty { errors.append("\(place): nenhum alimento.") }
        var portions: [FoodPortion] = []
        for item in option.items {
            guard let food = foods[item.food] else {
                errors.append("\(place): o alimento \"\(item.food)\" não está na lista de alimentos.")
                continue
            }
            guard let portion = Self.portion(of: food, item) else {
                errors.append("\(place): não dá para calcular \(food.name) em \(item.unit).")
                continue
            }
            portions.append(portion)
        }
        let image = option.image.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
        return MealOption(name: option.name, items: portions, imageURL: image)
    }

    static func portion(of food: DietFile.Food, _ item: DietFile.Item) -> FoodPortion? {
        guard item.quantity > 0, saneNumbers.contains(item.quantity) else { return nil }
        // Quantas vezes a base (100 g, 100 ml ou uma porção) cabe na quantidade.
        let factor: Double? =
            switch (food.basis, item.unit) {
            case ("per100g", "grams"), ("per100ml", "milliliters"): item.quantity / 100
            case ("per100g", "servings"), ("per100ml", "servings"): food.servingSize.map { item.quantity * $0 / 100 }
            case ("perServing", "servings"): item.quantity
            case ("perServing", "grams"), ("perServing", "milliliters"):
                food.servingSize.flatMap { $0 > 0 ? item.quantity / $0 : nil }
            default: nil
            }
        guard let factor else { return nil }
        let amount =
            switch item.unit {
            case "grams": Amount(item.quantity, .grams)
            case "milliliters": Amount(item.quantity, .milliliters)
            default: Measure.serving(item.quantity, food.servingDescription)
            }
        return FoodPortion(name: food.name, amount: amount, kcal: food.kcal * factor, proteinG: food.proteinG * factor,
            carbsG: food.carbsG.flatMap(sane).map { $0 * factor }, fatG: food.fatG.flatMap(sane).map { $0 * factor })
    }

    private mutating func minutes(_ time: String, at place: String) -> Int? {
        if let match = time.wholeMatch(of: /(\d{1,2}):(\d{2})/), let h = Int(match.1), let m = Int(match.2), h < 24,
            m < 60
        {
            return h * 60 + m
        }
        errors.append("\(place): horário \"\(time)\" inválido.")
        return nil
    }
}
