import DietDomain
import DietExchange
import Foundation
import Testing

@testable import DietGlance

struct GlanceTests {
    static let gregorian = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    /// A meia-noite de quarta, 16.
    static let midnight = gregorian.date(from: DateComponents(year: 2026, month: 12, day: 16))!
    let days = CalendarDay.days(0...6, from: Self.midnight, calendar: Self.gregorian)

    private func time(_ hour: Int, _ minute: Int = 0) -> Date { Self.midnight.addingTimeInterval(Double(hour * 60 + minute) * 60) }
    private func started(_ change: (inout Diary) -> Void = { _ in }) -> Diary {
        var diary = Diary()
        diary.use(.example, today: days[0])
        change(&diary)
        return diary
    }
    private func glance(_ diary: Diary, answer: Glance.Answer? = nil) -> Glance {
        Glance(diary, days: days, answer: answer, symbol: { _ in "fork.knife" }, photo: { $0.slug })
    }
    private func moment(_ glance: Glance, _ hour: Int, _ minute: Int = 0) -> Moment {
        Moment(glance, at: time(hour, minute), calendar: Self.gregorian)!
    }

    /// Um dia com `count` refeições de duas em duas horas, das 6h, com as `eaten` primeiras comidas.
    private func long(_ count: Int, eaten: Int, every step: Int = 120) -> Glance {
        let dish = MealOption(name: "Ovo", items: [])
        let meals = (0..<count).map {
            Meal(id: "\($0)", type: .custom, name: "Refeição \($0)", minutes: 360 + $0 * step, options: [dish])
        }
        var diary = Diary()
        diary.use(Diet(plans: [DayPlan(id: "a", name: "A", meals: meals)], week: [.wednesday: "a"], source: ""), today: days[0])
        for entry in diary.overview(of: days[0])!.meals.prefix(eaten) { diary.toggleMeal(entry, on: days[0]) }
        return glance(diary)
    }

    @Test func theTurnIsTheSameAsInTheApp() {
        let partial = started { diary in
            diary.complete(meal: "breakfast", vitamins: [], on: days[0])
            diary.skipMeal("dinner", on: days[0])
        }
        for diary in [started(), partial] {
            let glance = glance(diary)
            for day in 0...1 {
                let overview = diary.overview(of: days[day])!
                for minutes in stride(from: 0, to: 1440, by: 5) {
                    let date = Self.midnight.addingTimeInterval(Double(day * 1440 + minutes) * 60)
                    #expect(Moment(glance, at: date, calendar: Self.gregorian)?.meal?.id == overview.nextMeal(at: minutes)?.id)
                }
            }
        }
    }

    @Test func textsFollowTheClock() {
        let glance = glance(started())
        #expect(moment(glance, 12, 5).title == "Almoço em 25 min" && moment(glance, 12, 5).shortTitle == "Em 25 min")
        #expect(moment(glance, 13).title == "Almoço, 12:30" && moment(glance, 13).detail == "Frango com arroz")
        // Sem abrir o app, o dia vira sozinho e o resumo acaba depois de uma semana.
        #expect(moment(glance, 24).day.key == "2026-12-17" && moment(glance, 24).meal?.state == .open)
        #expect(Moment(glance, at: time(24 * 7), calendar: Self.gregorian) == nil)
        #expect(Moment(self.glance(Diary()), at: time(9), calendar: Self.gregorian) == nil)
    }

    @Test func answersAreShownForAMoment() {
        let diary = started { $0.complete(meal: "lunch", vitamins: [], on: days[0]) }
        let answered = glance(diary, answer: .init(time: time(12).timeIntervalSince1970, meal: "lunch"))
        #expect(moment(answered, 12).isAnswered && moment(answered, 12).title == "Almoço, feito" && moment(answered, 12).detail == "Marcado")
        let later = Moment(answered, at: time(12).addingTimeInterval(Moment.answerTime), calendar: Self.gregorian)!
        #expect(!later.isAnswered && later.meal?.name == "Lanche")
        #expect(answered.dates(from: time(12), hours: 6, calendar: Self.gregorian)[1] == time(12).addingTimeInterval(Moment.answerTime))
        // Desfeita antes do fim.
        let undone = glance(started(), answer: .init(time: time(12).timeIntervalSince1970, meal: "lunch"))
        #expect(!moment(undone, 12).isAnswered && moment(undone, 12).meal?.name == "Almoço")
    }

    @Test func theDayEndsWithTomorrow() {
        let diary = started { diary in
            for meal in diary.overview(of: days[0])!.meals { diary.toggleMeal(meal, on: days[0]) }
        }
        let end = moment(glance(diary), 21)
        #expect(end.meal == nil && end.title == "Refeições feitas" && end.detail == "Amanhã começa às 08:00")
        let complete = started { diary in
            let overview = diary.overview(of: days[0])!
            for meal in overview.meals { diary.complete(meal: meal.id, vitamins: overview.vitamins.map(\.id), on: days[0]) }
            diary.addWater(3500, on: days[0])
        }
        #expect(moment(glance(complete), 21).title == "Dia completo")
    }

    @Test func dosesAreTheOnesOfTheHour() {
        let diary = started()
        #expect(moment(glance(diary), 6).doses?.meal == "Café da manhã")
        // Na hora do almoço, as do almoço; depois de tomadas, a esquecida do café.
        #expect(moment(glance(diary), 12, 30).doses?.meal == "Almoço")
        let lunch = diary.overview(of: days[0])!.meals.first { $0.id == "lunch" }!
        let taken = started { $0.toggleVitamins(of: lunch, on: days[0]) }
        #expect(moment(glance(taken), 13).doses?.meal == "Café da manhã")
        let answer = Glance.Answer(time: time(13).timeIntervalSince1970, doses: lunch.meal.minutes)
        #expect(moment(glance(taken, answer: answer), 13).doses?.isTaken == true)
    }

    @Test func datesCoverEveryChangeAndStayFew() {
        let glance = glance(started())
        for hour in 0..<24 {
            let dates = glance.dates(from: time(hour, 7), hours: 6, followsSun: true, calendar: Self.gregorian)
            #expect(dates == dates.sorted() && dates.first == time(hour, 7) && dates.count <= 60)
            // Entre um instante e o seguinte, a refeição da vez não muda.
            for (date, next) in zip(dates, dates.dropFirst()) {
                let before = next.addingTimeInterval(-60)
                guard before > date else { continue }
                #expect(
                    Moment(glance, at: date, calendar: Self.gregorian)?.meal == Moment(glance, at: before, calendar: Self.gregorian)?.meal)
            }
        }
        #expect(glance.dates(from: time(20), hours: 6, calendar: Self.gregorian).contains(time(24)))
    }

    @Test func platesNeverOverlapOnTheArc() {
        for (count, step) in [(1, 0), (3, 45), (5, 180), (5, 20), (6, 150), (8, 120), (8, 15), (12, 80)] {
            for eaten in 0...count {
                let glance = long(count, eaten: eaten, every: step)
                for hour in [5, 9, 13, 18, 22] {
                    let moment = moment(glance, hour)
                    let path = SunPath(moment)
                    #expect(path.places.count <= SunPath.limit)
                    #expect(path.places.allSatisfy { (0.0199...0.9801).contains($0.position) })
                    for (a, b) in zip(path.places, path.places.dropFirst()) { #expect(b.position - a.position > 0.084) }
                }
            }
        }
        // As resolvidas que não cabem viram uma só, e a da vez continua lá.
        let path = SunPath(moment(long(12, eaten: 7, every: 80), 15))
        #expect(path.places.first?.stop == .done(count: 5) && path.places.contains { $0.stop == .meal(7) })
        #expect(SunPath(moment(long(12, eaten: 0, every: 80), 22)).places.last?.stop == .meal(11))
    }

    @Test func theTableStacksWhatIsDone() {
        #expect(Table(moment(long(5, eaten: 3), 12)) == Table(stacked: 0, meals: [0, 1, 2, 3, 4], more: 0))
        #expect(Table(moment(long(8, eaten: 4), 14)) == Table(stacked: 4, meals: [4, 5, 6, 7], more: 0))
        #expect(Table(moment(long(8, eaten: 0), 5)) == Table(stacked: 0, meals: [0, 1, 2, 3, 4], more: 3))
        // Nenhuma marcada até a noite: a da vez não some da fila.
        #expect(Table(moment(long(8, eaten: 0), 20)).meals.last == 7)
    }

    @Test func survivesTheTripThroughTheFile() throws {
        let glance = glance(started(), answer: .init(time: 1, meal: "lunch"))
        #expect(try JSONDecoder().decode(Glance.self, from: JSONEncoder().encode(glance)) == glance)
    }
}
