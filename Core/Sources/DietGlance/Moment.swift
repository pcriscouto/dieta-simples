import DietDomain
import Foundation

/// O resumo visto num instante: o que um widget mostra naquela hora.
public struct Moment: Equatable, Sendable {
    /// Por quanto tempo a marca recém-feita fica à mostra, em segundos.
    public static let answerTime = 5.0
    /// A antecedência, em minutos, com que o título passa a contar: "em 25 min".
    private static let countdown = 60

    public let day: Glance.Day
    public let tomorrow: Glance.Day?
    /// Desde a meia-noite.
    public let minutes: Int
    /// A posição da refeição da vez ou, por um instante, da que acabou de ser marcada.
    public let focus: Int?
    /// A refeição em foco acabou de ser marcada.
    public let isAnswered: Bool
    private let answeredDoses: Int?

    /// `nil` sem dieta ou quando o app não é aberto há tantos dias que o resumo acabou.
    public init?(_ glance: Glance, at date: Date, calendar: Calendar = .local) {
        let key = CalendarDay(date, calendar: calendar).key
        guard let index = glance.days.firstIndex(where: { $0.key == key }) else { return nil }
        let day = glance.days[index]
        self.day = day
        tomorrow = glance.days.indices.contains(index + 1) ? glance.days[index + 1] : nil
        let time = calendar.dateComponents([.hour, .minute], from: date)
        let minutes = time.hour! * 60 + time.minute!
        self.minutes = minutes
        let answer = glance.answer.flatMap { $0.time + Self.answerTime > date.timeIntervalSince1970 ? $0 : nil }
        answeredDoses = answer?.doses
        // Desfeita logo em seguida, ela já voltou a ser a da vez.
        let answered = day.meals.firstIndex { $0.id == answer?.meal && $0.state != .open }
        isAnswered = answered != nil
        focus = answered ?? day.turns.last { $0.from <= minutes }?.meal
    }

    public var meal: Glance.Meal? { focus.map { day.meals[$0] } }

    /// "Almoço em 25 min", "Almoço, 12:30", "Almoço, feito"
    public var title: String {
        guard let meal else { return day.meals.isEmpty ? "Hoje" : day.isComplete ? "Dia completo" : "Refeições feitas" }
        return isAnswered ? "\(meal.name), feito" : minutesLeft.map { "\(meal.name) em \($0) min" } ?? "\(meal.name), \(Format.time(meal.minutes))"
    }

    /// O título sem o nome da refeição, para quando ele não cabe.
    public var shortTitle: String {
        guard let meal else { return day.meals.isEmpty ? "Hoje" : "Tudo feito" }
        return isAnswered ? "Feito" : minutesLeft.map { "Em \($0) min" } ?? "Às \(Format.time(meal.minutes))"
    }

    /// O prato ou, sem refeição da vez, o que vem depois.
    public var detail: String {
        if let meal { return isAnswered ? "Marcado" : meal.dish }
        if day.meals.isEmpty { return "Sem cardápio hoje" }
        return tomorrow?.meals.first.map { "Amanhã começa às \(Format.time($0.minutes))" } ?? "Até amanhã"
    }

    private var minutesLeft: Int? {
        guard let meal, (1...Self.countdown).contains(meal.minutes - minutes) else { return nil }
        return meal.minutes - minutes
    }

    public var eatenCount: Int { day.meals.count { $0.state == .eaten } }
    public var missingWaterMl: Int { max(day.waterGoalMl - day.waterMl, 0) }
    /// De 0 a 1.
    public var waterLevel: Double { day.waterGoalMl > 0 ? min(Double(day.waterMl) / Double(day.waterGoalMl), 1) : 1 }

    /// As vitaminas da vez: as da última hora que chegou, depois as esquecidas e, por fim, as próximas. Sem nada por
    /// tomar, as últimas do dia. `nil` sem vitaminas hoje.
    public var doses: Glance.DoseGroup? {
        if let answered = day.vitamins.first(where: { $0.minutes == answeredDoses }) { return answered }
        let left = day.vitamins.filter { !$0.isTaken }
        return left.last { $0.minutes <= minutes + DayOverview.lead } ?? left.first ?? day.vitamins.last
    }

    // MARK: Luz do dia

    public enum Light: Sendable { case dawn, day, dusk, night }

    public var light: Light {
        switch minutes {
        case ..<330: .night
        case ..<540: .dawn
        case ..<1020: .day
        case ..<1140: .dusk
        default: .night
        }
    }
    fileprivate static let lightChanges = [330, 540, 1020, 1140]
}

extension Glance {
    /// Os instantes em que um widget muda de aparência, do agora até `hours` à frente.
    ///
    /// - Parameter followsSun: também a cada quarto de hora.
    public func dates(from now: Date, hours: Int, followsSun: Bool = false, calendar: Calendar = .local) -> [Date] {
        let end = now.addingTimeInterval(Double(hours) * 3600)
        var dates: Set<Date> = []
        if let answer { dates.insert(Date(timeIntervalSince1970: answer.time + Moment.answerTime)) }
        for offset in 0...1 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            let key = CalendarDay(date, calendar: calendar).key
            var minutes = Set([0] + Moment.lightChanges)
            if let day = days.first(where: { $0.key == key }) {
                minutes.formUnion(day.turns.map(\.from))
                minutes.formUnion(day.vitamins.map { max($0.minutes - DayOverview.lead, 0) })
                // A contagem da última hora, de cinco em cinco minutos.
                for turn in day.turns {
                    let time = day.meals[turn.meal].minutes
                    minutes.formUnion(stride(from: time - 60, through: time, by: 5).filter { $0 >= 0 })
                }
            }
            if followsSun { minutes.formUnion(stride(from: 330, through: 1350, by: 15)) }
            // Pela hora do relógio, e não somando à meia-noite: o dia pode ter 23 ou 25 horas.
            for minute in minutes {
                if let date = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: date) {
                    dates.insert(date)
                }
            }
        }
        return [now] + dates.filter { $0 > now && $0 <= end }.sorted()
    }
}

extension Calendar {
    /// Sempre o gregoriano: a chave do dia não pode mudar com um ajuste do iPhone.
    public static var local: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }
}
