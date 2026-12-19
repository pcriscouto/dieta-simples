import DietDomain
import Foundation

/// Uma resposta da Conversa: o texto e os cartões que o app desenha embaixo dele.
public struct ChatAnswer: Equatable, Sendable {
    public let text: String
    /// O nome da refeição cujo registro da semana vale mostrar. Os números são do app.
    public var week: String?
    /// O retrato de um dia do registro.
    public var day: DayView?
    /// Uma medida ao longo dos últimos dias.
    public var trend: Trend?
    /// Os pratos de um cardápio da dieta.
    public var menu: Menu?
    /// Uma mudança pronta para aceitar. Vazia quando não há.
    public var changes: [MealChange] = []
    /// Pratos para somar às opções de uma refeição, cada um com o próprio botão.
    public var options: [OptionIdea] = []
    /// O que a pessoa contou que comeu hoje, cada comida com o próprio botão.
    public var ate: [EatenIdea] = []
    /// Os alimentos das mudanças, das opções e do que foi comido que o app não conhece.
    public var estimated: [String] = []
    /// Uma mudança maior, que pede a dieta inteira de novo.
    public var adjust: String?
    /// Respostas prontas para a próxima fala.
    public var replies: [String] = []
    /// Veio um cartão que não dá para usar.
    public var isBroken = false

    public struct DayView: Equatable, Sendable {
        public let day: CalendarDay
        /// A medida que já abre por refeição. Sem ela, o dia inteiro.
        public let measure: DietDomain.Measure?
    }

    public struct Trend: Equatable, Sendable {
        public let measure: DietDomain.Measure
        /// De 2 a 30, com hoje no fim.
        public let count: Int
    }

    public struct Menu: Equatable, Sendable {
        public let plan: DayPlan.ID
        /// Uma refeição só, com todas as opções dela.
        public let meal: Meal.ID?
    }

    static let fence = "```"

    /// O texto de uma resposta que ainda está chegando, sem o trecho que é só para o app.
    public static func text(of answer: String) -> String {
        let text = answer.range(of: fence).map { answer[..<$0.lowerBound] } ?? answer[...]
        return String(text).trimmingCharacters(in: .whitespacesAndNewlines.union(["`"]))
    }

    /// - Parameters:
    ///   - today: o dia de hoje, para achar a refeição que a pessoa contou. `nil` se ela não mostra a dieta.
    ///   - now: a hora de agora, em minutos.
    public init(_ answer: String, diet: Diet?, own: [FoodPortion], today: DayOverview? = nil, now: Int = 24 * 60 - 1, showLog: Bool = true) {
        text = Self.text(of: answer)
        guard let fence = answer.range(of: Self.fence) else { return }
        let rest = answer[fence.upperBound...]
        guard let start = rest.firstIndex(of: "{"), let end = rest.lastIndex(of: "}"), start < end,
            let cards = try? JSONDecoder().decode(Cards.self, from: Data(rest[start...end].utf8))
        else {
            isBroken = true
            return
        }
        adjust = diet == nil ? nil : cards.adjust.flatMap(Self.clean)
        if showLog {
            week = cards.week.flatMap(Self.clean)
            day = cards.day.flatMap { wanted in
                CalendarDay(key: wanted.date).map { DayView(day: $0, measure: wanted.measure.flatMap(Self.measure).flatMap { $0.isFood ? $0 : nil }) }
            }
            trend = cards.days.map { Trend(measure: $0.measure.flatMap(Self.measure) ?? .calories, count: min(max($0.count ?? 7, 2), 30)) }
        }
        menu = cards.menu.flatMap { wanted in
            guard let plan = diet?.plan(wanted.plan) else { return nil }
            return Menu(plan: plan.id, meal: plan.meals.first { $0.id == wanted.meal }?.id)
        }
        replies = Array((cards.replies ?? []).compactMap(Self.clean).filter { $0.count <= 40 }.prefix(3))
        if let wanted = cards.options {
            if let diet, let resolved = Self.resolve(wanted, in: diet, own: own) {
                (options, estimated) = resolved
            } else {
                isBroken = true
            }
        }
        if let wanted = cards.ate, !wanted.isEmpty {
            if let resolved = Self.resolve(wanted, on: today, now: now, own: own) {
                ate = resolved.0
                estimated += resolved.1.filter { !estimated.contains($0) }
            } else {
                isBroken = true
            }
        }
        guard let wanted = cards.changes, !wanted.isEmpty else { return }
        if let diet, let resolved = Self.resolve(wanted, in: diet, own: own) {
            changes = resolved.0
            estimated += resolved.1.filter { !estimated.contains($0) }
        } else {
            isBroken = true
        }
    }

    private static func clean(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private struct Cards: Decodable {
        var week: String?
        @Lenient var day: Day?
        @Lenient var days: Days?
        @Lenient var menu: Place?
        var changes: [Change]?
        var options: Options?
        var ate: [Ate]?
        var adjust: String?
        var replies: [String]?
    }

    private struct Day: Decodable {
        var date: String
        var measure: String?
    }

    private struct Days: Decodable {
        var measure: String?
        var count: Int?
    }

    private struct Place: Decodable {
        var plan: String
        var meal: String?
    }

    private static func measure(_ name: String) -> DietDomain.Measure? { DietDomain.Measure(rawValue: name) }

    private struct Change: Decodable {
        var plan: String
        var meal: String
        var time: String?
        var replaces: String?
        var dish: AnsweredDish?
        /// Os nomes dos pratos que saem das opções.
        var removes: [String]?
    }

    private struct Ate: Decodable {
        var time: String?
        var meal: String?
        var option: String?
        var dish: AnsweredDish?
        var unsure: Bool?
    }

    private struct Options: Decodable {
        struct Place: Decodable {
            var plan: String
            var meal: String
        }
        var meals: [Place]
        var dishes: [AnsweredDish]
    }

    private static func resolve(_ wanted: Options, in diet: Diet, own: [FoodPortion]) -> ([OptionIdea], [String])? {
        let places = wanted.meals.map { OptionIdea.Place(plan: $0.plan, meal: $0.meal) }
        let exists = { (place: OptionIdea.Place) in diet.plan(place.plan)?.meals.contains { $0.id == place.meal } == true }
        let dishes = Array(wanted.dishes.prefix(5))
        let read = dishes.map { $0.read(own: own) }
        guard !places.isEmpty, places.allSatisfy(exists), !read.isEmpty, !read.contains(where: { $0 == nil }) else { return nil }
        var seen = Set<String>()
        var estimated: [String] = []
        let ideas = zip(read.compactMap { $0 }, dishes.map { $0.why.flatMap(Self.clean) }).filter { seen.insert($0.0.dish.slug).inserted }
            .map { read, why in
                estimated += read.estimated.filter { !estimated.contains($0) }
                return OptionIdea(places: places, dish: read.dish, why: why)
            }
        return (ideas, estimated)
    }

    private static func resolve(_ wanted: [Ate], on today: DayOverview?, now: Int, own: [FoodPortion]) -> ([EatenIdea], [String])? {
        var estimated: [String] = []
        var ideas: [EatenIdea] = []
        for ate in wanted.prefix(5) {
            let entry = today?.meals.first { $0.meal.id == ate.meal }
            let read = ate.dish?.read(own: own)
            guard (ate.dish == nil) == (read == nil) else { return nil }
            var said: Int?
            if let time = ate.time {
                guard let minutes = Self.minutes(time) else { return nil }
                said = minutes
            }
            // Uma refeição contada muito depois foi comida na hora dela.
            let usual = entry.map { abs($0.meal.minutes - now) <= DayOverview.lateness ? now : $0.meal.minutes }
            let minutes = min(said ?? usual ?? now, now)
            if let read {
                estimated += read.estimated.filter { !estimated.contains($0) }
                ideas.append(EatenIdea(read.dish, at: minutes, meal: entry?.id, isUnsure: ate.unsure == true))
            } else if let entry {
                let dish = ate.option.flatMap { name in entry.meal.options.first { $0.slug == name.slug } } ?? entry.option
                ideas.append(EatenIdea(dish, at: minutes, meal: entry.id, isOther: false))
            } else {
                return nil
            }
        }
        return (ideas, estimated)
    }

    /// Ou todas as mudanças servem, ou nenhuma: aceitar metade surpreenderia.
    private static func resolve(_ wanted: [Change], in diet: Diet, own: [FoodPortion]) -> ([MealChange], [String])? {
        var plans = diet.plans
        var estimated: [String] = []
        var touched: [(plan: Int, meal: Int)] = []
        for change in wanted {
            guard let plan = plans.firstIndex(where: { $0.id == change.plan }),
                let index = plans[plan].meals.firstIndex(where: { $0.id == change.meal })
            else { return nil }
            let meal = plans[plan].meals[index]
            var minutes = meal.minutes
            var options = meal.options
            if let time = change.time {
                guard let new = Self.minutes(time) else { return nil }
                minutes = new
            }
            if let dish = change.dish {
                guard let read = dish.read(own: own) else { return nil }
                let place = change.replaces.flatMap { name in options.firstIndex { $0.slug == name.slug } } ?? meal.preferredIndex
                options[place] = read.dish
                estimated += read.estimated.filter { !estimated.contains($0) }
            }
            var preferred = options[meal.preferredIndex].slug
            if let removes = change.removes, !removes.isEmpty {
                let gone = Set(removes.map(\.slug))
                // Todos os nomes precisam existir, e a refeição fica com pelo menos um prato.
                guard gone.allSatisfy({ name in options.contains { $0.slug == name } }) else { return nil }
                options.removeAll { gone.contains($0.slug) }
                guard !options.isEmpty else { return nil }
                if gone.contains(preferred) { preferred = options[0].slug }
            }
            plans[plan].meals[index] = Meal(
                id: meal.id, type: meal.type, name: meal.name, minutes: minutes, days: meal.days, options: options,
                preferredIndex: options.firstIndex { $0.slug == preferred } ?? 0)
            if !touched.contains(where: { $0 == (plan, index) }) { touched.append((plan, index)) }
        }
        let changes = touched.map { plan, meal in
            MealChange(plan: plans[plan].id, before: diet.plans[plan].meals[meal], after: plans[plan].meals[meal])
        }.filter { $0.before != $0.after }
        // Duas refeições na mesma hora não cabem no dia.
        let clashes = changes.contains { change in
            change.before.minutes != change.after.minutes
                && plans.first { $0.id == change.plan }!.meals.contains {
                    $0.id != change.after.id && $0.minutes == change.after.minutes && !$0.days.isDisjoint(with: change.after.days)
                }
        }
        return changes.isEmpty || clashes ? nil : (changes, estimated)
    }

    static func minutes(_ time: String) -> Int? {
        guard let match = time.wholeMatch(of: /(\d{1,2}):(\d{2})/), let hour = Int(match.1), let minute = Int(match.2),
            hour < 24, minute < 60
        else { return nil }
        return hour * 60 + minute
    }
}

/// Um cartão que só mostra dados e veio torto some sozinho, sem levar os outros junto.
@propertyWrapper private struct Lenient<Value: Decodable>: Decodable {
    var wrappedValue: Value?

    init(wrappedValue: Value?) { self.wrappedValue = wrappedValue }
    init(from decoder: any Decoder) { wrappedValue = try? Value(from: decoder) }
}

extension KeyedDecodingContainer {
    fileprivate func decode<Value>(_ type: Lenient<Value>.Type, forKey key: Key) throws -> Lenient<Value> {
        try decodeIfPresent(type, forKey: key) ?? Lenient(wrappedValue: nil)
    }
}
