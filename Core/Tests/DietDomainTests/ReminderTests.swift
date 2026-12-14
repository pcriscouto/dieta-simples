import DietExchange
import Testing

@testable import DietDomain

struct ReminderTests {
    let wednesday = day(16)

    func started() -> Diary {
        var diary = Diary()
        diary.use(.example, today: wednesday)
        return diary
    }

    @Test func tellsTheDishAndItsVitaminsAndEndsWithWhatIsMissing() throws {
        let all = Reminder.upcoming(in: started(), days: [wednesday], now: 12 * 60)
        #expect(all.map(\.minutes) == [12 * 60 + 30, 16 * 60, 19 * 60 + 30, 21 * 60])
        #expect(all[0].title == "Almoço: Frango com arroz")
        #expect(all[0].body.hasSuffix("kcal. Tome junto: Vitamina D3 e Ômega 3."))
        // O Ômega 3, tomado duas vezes ao dia, aparece uma vez só no resumo.
        #expect(all[3].body == "Creatina, Multivitamínico, Vitamina D3 e Ômega 3.")
        #expect(all[3].meal == nil && all[3].vitamins.count == 5)
    }

    @Test func staysQuietAboutWhatIsDone() throws {
        var diary = started()
        let day = try #require(diary.overview(of: wednesday))
        for meal in day.meals { diary.complete(meal: meal.id, vitamins: meal.vitamins.map(\.id), on: wednesday) }
        #expect(Reminder.upcoming(in: diary, days: [wednesday], now: 0).isEmpty)
    }

    @Test func aSkippedMealStillRemindsItsVitamins() throws {
        var diary = started()
        diary.skipMeal("lunch", on: wednesday)
        let first = try #require(Reminder.upcoming(in: diary, days: [wednesday], now: 12 * 60).first)
        #expect(first.minutes == 12 * 60 + 30 && first.meal == nil && first.title == "Hora da vitamina")
        #expect(first.body == "Vitamina D3 e Ômega 3.")
    }

    @Test func vitaminOutsideMealsHasItsOwnReminder() {
        let vitamin = Vitamin(id: "m", name: "Magnésio", dose: "1", moment: .time(22 * 60 + 45))
        let plan = DayPlan(id: "p", name: "Dia", meals: [], vitamins: [vitamin])
        var diary = Diary()
        diary.use(Diet(plans: [plan], week: [.wednesday: "p"], source: ""), today: wednesday)
        let all = Reminder.upcoming(in: diary, days: [wednesday], now: 0)
        #expect(all.map(\.title) == ["Hora da vitamina", "Ainda falta hoje"])
        #expect(all.map(\.minutes) == [22 * 60 + 45, 23 * 60 + 30])
    }

    /// Dois avisos com o mesmo `id` derrubariam a entrega ao iOS.
    @Test func aLateSkippedMealDoesNotCollideWithTheLastCheck() {
        let meal = Meal(id: "c", type: .eveningSnack, name: "Ceia", minutes: 23 * 60 + 30, options: [MealOption(name: "Chá", items: [])])
        let vitamin = Vitamin(id: "m", name: "Magnésio", dose: "1", moment: .time(23 * 60 + 20))
        var diary = Diary()
        diary.use(Diet(plans: [DayPlan(id: "p", name: "Dia", meals: [meal], vitamins: [vitamin])], week: [.wednesday: "p"], source: ""), today: wednesday)
        diary.skipMeal("eveningSnack", on: wednesday)
        #expect(Reminder.upcoming(in: diary, days: [wednesday], now: 0).map(\.title) == ["Hora da vitamina"])
    }

    @Test func fitsWhatTheSystemAccepts() {
        let days = CalendarDay.days(0...30, from: december(16), calendar: saoPaulo)
        let all = Reminder.upcoming(in: started(), days: days, now: 0)
        #expect(all.count == Reminder.limit)
        #expect(Set(all.map(\.id)).count == all.count)
    }

    @Test func followsWhatThePersonChose() throws {
        var diary = started()
        diary.adjustReminders {
            $0.lead = 15
            $0.muted = ["lunch"]
            $0.eveningMinutes = 22 * 60
        }
        let all = Reminder.upcoming(in: diary, days: [wednesday], now: 12 * 60)
        #expect(all.map(\.minutes) == [15 * 60 + 45, 19 * 60 + 15, 22 * 60])
        #expect(all[0].time == 16 * 60 && all[0].body.hasPrefix("Às 16:00. "))
        diary.adjustReminders { $0.eveningCheck = false }
        #expect(Reminder.upcoming(in: diary, days: [wednesday], now: 20 * 60).isEmpty)
    }

    /// O que está na tela bloqueada continua valendo depois da hora, até ser marcado.
    @Test func whatIsLateIsStillPending() {
        var diary = started()
        let late = { (diary: Diary) in Reminder.pending(in: diary, on: self.wednesday).contains { $0.meal == "lunch" } }
        #expect(late(diary))
        diary.skipMeal("lunch", on: wednesday)
        #expect(!late(diary))
    }

    @Test func listsEachMealOfTheWeekOnce() {
        let meal = { (minutes: Int) in
            Meal(id: "a\(minutes)", type: .lunch, name: "Almoço", minutes: minutes, options: [MealOption(name: "Arroz", items: [])])
        }
        let plans = [(1, 12 * 60 + 30), (2, 12 * 60)].map { DayPlan(id: "\($0)", name: "Dia", meals: [meal($1)], vitamins: []) }
        let diet = Diet(plans: plans, week: [.monday: "1", .tuesday: "2"], source: "")
        #expect(diet.reminderChoices.map(\.id) == ["lunch"])
        #expect(diet.reminderChoices.first?.times == "12:00 e 12:30")
        #expect(!diet.hasLooseVitamins)
    }
}
