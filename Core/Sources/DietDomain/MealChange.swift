/// Uma refeição antes e depois de uma mudança proposta. Só vale quando a pessoa aceita.
public struct MealChange: Equatable, Sendable {
    public let plan: DayPlan.ID
    public let before: Meal
    public let after: Meal

    public init(plan: DayPlan.ID, before: Meal, after: Meal) { (self.plan, self.before, self.after) = (plan, before, after) }

    /// O prato que entra no lugar de outro. `nil` quando só o horário muda.
    public var dish: (old: MealOption, new: MealOption)? {
        zip(before.options, after.options).first { $0 != $1 }.map { ($0, $1) }
    }
}

/// Um prato sugerido como mais uma opção de uma refeição, em um ou mais cardápios.
public struct OptionIdea: Equatable, Sendable {
    public struct Place: Equatable, Sendable {
        public let plan: DayPlan.ID
        public let meal: Meal.ID

        public init(plan: DayPlan.ID, meal: Meal.ID) { (self.plan, self.meal) = (plan, meal) }
    }

    public let places: [Place]
    public let dish: MealOption

    public init(places: [Place], dish: MealOption) { (self.places, self.dish) = (places, dish) }
}

extension Diary {
    private func meals(of idea: OptionIdea) -> [Meal] {
        idea.places.compactMap { place in diet?.plan(place.plan)?.meals.first { $0.id == place.meal } }
    }

    /// As refeições da sugestão ainda existem.
    public func hasPlaces(of idea: OptionIdea) -> Bool { !idea.places.isEmpty && meals(of: idea).count == idea.places.count }

    /// Todas as refeições da sugestão já têm um prato com este nome.
    public func has(_ idea: OptionIdea) -> Bool {
        hasPlaces(of: idea) && meals(of: idea).allSatisfy { $0.options.contains { $0.slug == idea.dish.slug } }
    }
}

/// Os cardápios antes e depois de uma mudança aceita, para dar para desfazer.
public struct MenuEdit: Equatable, Sendable {
    let before: [DayPlan]
    let after: [DayPlan]
}

/// O que muda de um prato para outro.
public struct DishDiff: Equatable, Sendable {
    public let removed: [FoodPortion]
    public let added: [FoodPortion]
    /// Continuam na mesma quantidade.
    public let kept: [FoodPortion]

    public init(_ old: MealOption, _ new: MealOption) {
        let same = { (a: FoodPortion, b: FoodPortion) in a.name.slug == b.name.slug && a.amount.text == b.amount.text }
        removed = old.items.filter { item in !new.items.contains { same($0, item) } }
        added = new.items.filter { item in !old.items.contains { same($0, item) } }
        kept = new.items.filter { item in old.items.contains { same($0, item) } }
    }
}

extension Diary {
    /// O cardápio está como as mudanças esperavam encontrar.
    public func canApply(_ changes: [MealChange]) -> Bool {
        !changes.isEmpty && changes.allSatisfy { change in
            diet?.plan(change.plan)?.meals.first { $0.id == change.before.id } == change.before
        }
    }

    /// Muda as refeições de hoje em diante.
    ///
    /// - Returns: o que desfazer. `nil`, sem mudar nada, se o cardápio já mudou desde a proposta.
    public mutating func apply(_ changes: [MealChange], today: CalendarDay) -> MenuEdit? {
        guard canApply(changes) else { return nil }
        return edit(changes.map(\.plan)) { diary in
            for change in changes { diary.save(change.after, in: change.plan, today: today) }
        }
    }

    /// A refeição de hoje é a da proposta e ainda está em aberto.
    public func canServeOnce(_ change: MealChange, today: CalendarDay) -> Bool {
        guard change.dish != nil, change.before.minutes == change.after.minutes, canApply([change]),
            let overview = overview(of: today), overview.plan.id == change.plan
        else { return false }
        return overview.meals.contains { $0.meal.id == change.before.id && !$0.isSettled }
    }

    /// Serve um prato só hoje: ele entra como mais uma opção da refeição, e o de sempre continua o mesmo.
    public mutating func serveOnce(_ change: MealChange, today: CalendarDay) -> MenuEdit? {
        guard canServeOnce(change, today: today), let dish = change.dish?.new else { return nil }
        let meal = change.before
        return edit([change.plan]) { diary in
            let after = Meal(
                id: meal.id, type: meal.type, name: meal.name, minutes: meal.minutes, days: meal.days,
                options: meal.options + [dish], preferredIndex: meal.preferredIndex)
            diary.save(after, in: change.plan, today: today)
            if let entry = diary.overview(of: today)?.meals.first(where: { $0.meal.id == meal.id }) {
                diary.choose(option: after.options.count - 1, for: entry, on: today)
            }
        }
    }

    /// Outra mudança no mesmo cardápio impede de desfazer: ela se perderia junto.
    public func canUndo(_ edit: MenuEdit) -> Bool { edit.after.allSatisfy { diet?.plan($0.id) == $0 } }

    public mutating func undo(_ edit: MenuEdit, today: CalendarDay) {
        guard canUndo(edit) else { return }
        for plan in edit.before { replace(plan, today: today) }
    }

    private mutating func edit(_ plans: [DayPlan.ID], _ change: (inout Diary) -> Void) -> MenuEdit {
        let current = { (diary: Diary) in (diary.diet?.plans ?? []).filter { plans.contains($0.id) } }
        let before = current(self)
        change(&self)
        return MenuEdit(before: before, after: current(self))
    }
}
