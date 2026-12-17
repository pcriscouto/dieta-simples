import DietDomain

/// Um lugar na faixa do dia, com o cartão dele.
public enum DayStop: Equatable, Identifiable {
    case meal(DayOverview.MealEntry)
    /// Fora do plano, longe de qualquer refeição feita.
    case snack(Snack)
    /// O "+": o prato ainda vazio, na hora em que a comida vai entrar.
    case adding(Adding)

    /// A comida fora do plano que vai ser registrada.
    public struct Adding: Equatable {
        public static let id = "adding"
        public let minutes: Int
        /// Hoje, ninguém comeu mais tarde do que agora.
        public let latest: Int
        /// O que vem antes do horário: "Agora", "Com o almoço".
        public let moment: String
        /// Num dia que passou, ou com outro círculo na mesma hora, a faixa não repete o horário.
        public let showsTime: Bool
    }

    public var id: String {
        switch self {
        case .meal(let entry): entry.id
        case .snack(let snack): snack.id
        case .adding: Adding.id
        }
    }

    public var minutes: Int {
        switch self {
        case .meal(let entry): entry.minutes
        case .snack(let snack): snack.minutes
        case .adding(let adding): adding.minutes
        }
    }

    /// Uma comida fora do plano abre o cartão em que ela entrou.
    func opens(with key: String?) -> Bool {
        guard let key else { return false }
        if id == key { return true }
        switch self {
        case .meal(let entry): return entry.extras.contains { $0.key == key }
        case .snack(let snack): return snack.foods.contains { $0.key == key }
        case .adding: return false
        }
    }

    /// A faixa do dia, em ordem, com o "+" na hora dele.
    ///
    /// - Parameters:
    ///   - now: a hora de agora; `nil` num dia que já passou.
    ///   - chosen: a hora que a pessoa escolheu para o "+".
    static func stops(of overview: DayOverview, on day: CalendarDay, now: Int?, chosen: Int?) -> [DayStop] {
        let eaten = (overview.meals.map(DayStop.meal) + overview.snacks.map(DayStop.snack)).enumerated()
            .sorted { ($0.element.minutes, $0.offset) < ($1.element.minutes, $1.offset) }.map(\.element)
        let latest = now ?? 24 * 60 - 1
        // Num dia que passou, quem corrige costuma ter esquecido o que veio depois de tudo.
        let minutes = min(chosen ?? now ?? (eaten.last?.minutes ?? 0) + 60, latest)
        let near = overview.meal(around: minutes)
        let snack = overview.snacks.last { abs($0.minutes - minutes) <= Extra.together }
        let moment =
            if let near { "Com \(near.meal.name.lowercasedFirst.withArticle)" } else if let snack { "Com o das \(Format.time(snack.minutes))" }
            else if now == nil { day.weekday.name } else { minutes == now ? "Agora" : "Mais cedo" }
        let adding = Adding(
            minutes: minutes, latest: latest, moment: moment, showsTime: now != nil && !eaten.contains { $0.minutes == minutes })
        let place = eaten.firstIndex { $0.minutes > minutes } ?? eaten.count
        return Array(eaten[..<place]) + [.adding(adding)] + eaten[place...]
    }
}
