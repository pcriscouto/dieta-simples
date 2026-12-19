/// Uma refeição antes e depois de uma mudança proposta. Só vale quando a pessoa aceita.
public struct MealChange: Equatable, Sendable {
    public let plan: DayPlan.ID
    public let before: Meal
    public let after: Meal

    public init(plan: DayPlan.ID, before: Meal, after: Meal) { (self.plan, self.before, self.after) = (plan, before, after) }

    /// O prato que entra no lugar de outro. `nil` quando só o horário muda ou quando pratos saem.
    public var dish: (old: MealOption, new: MealOption)? {
        guard before.options.count == after.options.count else { return nil }
        return zip(before.options, after.options).first { $0 != $1 }.map { ($0, $1) }
    }

    /// Os pratos que saem das opções da refeição.
    public var removed: [MealOption] {
        guard after.options.count < before.options.count else { return [] }
        return before.options.filter { old in !after.options.contains { $0.slug == old.slug } }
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
    /// Por que este prato, numa frase: o que ele resolve no dia da pessoa.
    public let why: String?

    public init(places: [Place], dish: MealOption, why: String? = nil) { (self.places, self.dish, self.why) = (places, dish, why) }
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
    var selection: Selection?
    struct Selection: Equatable, Sendable {
        let day: CalendarDay
        let meal: Meal.ID
        let previous: DayLog.Special?
        let current: DayLog.Special?
        let oldIndex: Int?
        let newIndex: Int?
    }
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

    /// A escolha só aparece no registro de hoje.
    public mutating func serveOnce(_ change: MealChange, today: CalendarDay) -> MenuEdit? {
        guard canServeOnce(change, today: today), let dish = change.dish?.new,
            let proposal = DishProposal(self, place: .init(plan: change.plan, meal: change.before.id), dish: dish, today: today)
        else { return nil }
        return use(proposal, as: .once, today: today)
    }

    public func canUndo(_ edit: MenuEdit, today: CalendarDay? = nil) -> Bool {
        guard edit.after.allSatisfy({ diet?.plan($0.id) == $0 }) else { return false }
        guard let selection = edit.selection else { return true }
        if let today, today != selection.day { return false }
        let log = logs[selection.day.key]
        return log?.specials?[selection.meal] == selection.current && log?.choices[selection.meal] == selection.newIndex
            && overview(of: selection.day)?.meals.contains { $0.meal.id == selection.meal && !$0.isSettled } == true
    }

    public mutating func undo(_ edit: MenuEdit, today: CalendarDay) {
        guard canUndo(edit, today: today) else { return }
        for plan in edit.before where diet?.plan(plan.id) != plan { replace(plan, today: today) }
        if let selection = edit.selection {
            log(selection.day) {
                $0.setSpecial(selection.previous, for: selection.meal)
                $0.choices[selection.meal] = selection.oldIndex
            }
        }
    }

    public mutating func use(_ proposal: DishProposal, as action: DishProposal.Action, today: CalendarDay) -> MenuEdit? {
        guard proposal == DishProposal(self, place: proposal.place, dish: proposal.dish, today: today),
            proposal.actions.contains(action) else { return nil }
        let place = proposal.place
        let before = logs[today.key]
        var result = edit([place.plan]) { diary in
            if action == .once {
                diary.log(today) {
                    $0.setSpecial(.init(plan: place.plan, dish: proposal.dish), for: place.meal)
                    $0.choices[place.meal] = nil
                }
            } else {
                diary.add(OptionIdea(places: [place], dish: proposal.dish), today: today)
                if action == .usual, let meal = diary.diet?.plan(place.plan)?.meals.first(where: { $0.id == place.meal }),
                    let index = meal.options.firstIndex(of: proposal.dish) {
                    diary.prefer(option: index, meal: place.meal, plan: place.plan, today: today)
                }
            }
        }
        if proposal.open {
            result.selection = .init(day: today, meal: place.meal, previous: before?.specials?[place.meal],
                                     current: logs[today.key]?.specials?[place.meal], oldIndex: before?.choices[place.meal],
                                     newIndex: logs[today.key]?.choices[place.meal])
        }
        return result
    }

    private mutating func edit(_ plans: [DayPlan.ID], _ change: (inout Diary) -> Void) -> MenuEdit {
        let current = { (diary: Diary) in (diary.diet?.plans ?? []).filter { plans.contains($0.id) } }
        let before = current(self)
        change(&self)
        return MenuEdit(before: before, after: current(self))
    }
}
