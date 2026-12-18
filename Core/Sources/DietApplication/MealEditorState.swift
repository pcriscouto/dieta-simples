import DietDomain

/// Uma refeição aberta no editor e o que muda no cardápio se ela for salva.
public struct MealEditorState: Equatable {
    public let plan: DayPlan
    public let original: MealDraft
    public var draft: MealDraft
    private let weekday: Weekday
    /// Os dias do cardápio: só neles a refeição pode valer.
    public let planDays: [Weekday]
    /// As da dieta toda, para escolher quais vão com a refeição.
    public let knownVitamins: [Vitamin]
    private let originalVitamins: Set<String>
    /// Os `slug` das que vão com ela.
    public var vitaminSlugs: Set<String>

    /// - Parameters:
    ///   - meal: `nil` para uma refeição nova.
    ///   - planDays: os dias da semana do cardápio. Sem eles, todos.
    public init(_ meal: Meal?, in plan: DayPlan, on weekday: Weekday, planDays: [Weekday] = Weekday.allCases, knownVitamins: [Vitamin] = []) {
        self.plan = plan
        self.weekday = weekday
        self.planDays = planDays.isEmpty ? Weekday.allCases : planDays
        self.knownVitamins = knownVitamins
        originalVitamins = Set(meal.map { plan.vitamins(with: $0).map(\.slug) } ?? [])
        vitaminSlugs = originalVitamins
        original = meal.map { MealDraft($0) } ?? MealDraft(newIn: plan)
        draft = original
    }

    public var hasChanges: Bool { draft != original || vitaminSlugs != originalVitamins }
    /// `nil` quando as vitaminas não mudaram.
    public var changedVitamins: Set<String>? { vitaminSlugs == originalVitamins ? nil : vitaminSlugs }

    public mutating func toggle(vitamin slug: String) {
        if vitaminSlugs.contains(slug) { vitaminSlugs.remove(slug) } else { vitaminSlugs.insert(slug) }
    }
    public var canSave: Bool { hasChanges && draft.problem(in: plan) == nil && !draft.days.isDisjoint(with: planDays) }

    /// O aviso embaixo do horário.
    public enum TimeNote: Equatable {
        case taken(String)
        case vitaminsFollow(String)
    }

    /// Embaixo dos dias: o que falta ou em quais ela vale.
    public var daysNote: String {
        if draft.days.isDisjoint(with: planDays) { return "Escolha pelo menos um dia." }
        return Format.mealDays(draft.days, among: planDays).map { "Vale \($0)." } ?? "Vale em todos os dias do cardápio."
    }

    public var timeNote: TimeNote? {
        if case .timeTaken(let name) = draft.problem(in: plan) {
            return .taken("\(name) já está às \(Format.time(draft.minutes)). Escolha outro horário.")
        }
        let vitamins = vitamins
        guard draft.minutes != original.minutes, !vitamins.isEmpty else { return nil }
        return .vitaminsFollow("\(vitamins.joinedInPortuguese) \(vitamins.count == 1 ? "vai" : "vão") junto.")
    }

    /// As que têm horário próprio e acompanham a refeição.
    private var vitamins: [String] {
        guard let meal = plan.meals.first(where: { $0.id == draft.id }) else { return [] }
        var seen = Set<String>()
        return plan.timedVitamins(with: meal).filter { seen.insert($0.slug).inserted }.map(\.name)
    }

    /// Como o dia fica com esta refeição.
    public var balance: String {
        var changed = plan
        changed.meals.removeAll { $0.id == draft.id }
        if let meal = draft.meal { changed.meals.append(meal) }
        let total = "O dia fica com \(Format.number(changed.kcalPlanned(on: weekday))) kcal"
        return plan.targetKcal.map { "\(total). A meta é \(Format.number($0))." } ?? total + "."
    }

    /// - Parameter lost: o que está marcado hoje e sai junto com a refeição.
    public func removalNote(lost: [String]) -> String {
        "Os outros cardápios, as vitaminas e os dias anteriores continuam iguais."
            + (lost.isEmpty ? "" : " Você já marcou \(lost.joinedInPortuguese) hoje: as calorias continuam na conta.")
    }

    /// Os pratos da dieta que esta refeição ainda não tem.
    public func otherDishes(in diet: Diet?) -> [MealOption] {
        let here = Set(draft.dishes.map(\.title.slug))
        return (diet?.dishes ?? []).filter { !here.contains($0.slug) }
    }

    /// Cada prato que já existia e como ele ficou, para a foto ir junto com o nome.
    public var changedDishes: [(old: MealOption, new: MealOption)] {
        draft.dishes.compactMap { dish in dish.original.flatMap { old in dish.option.map { (old, $0) } } }
    }

    /// Sem passar da meia-noite.
    public mutating func move(by minutes: Int) { draft.minutes = min(max(draft.minutes + minutes, 0), 24 * 60 - 1) }
}
