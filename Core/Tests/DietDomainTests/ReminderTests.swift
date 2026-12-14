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

    @Test func vitaminOutsideMealsHasItsOwnReminder() {
        let vitamin = Vitamin(id: "m", name: "Magnésio", dose: "1", moment: .time(22 * 60 + 45))
        let plan = DayPlan(id: "p", name: "Dia", meals: [], vitamins: [vitamin])
        var diary = Diary()
        diary.use(Diet(plans: [plan], week: [.wednesday: "p"], source: ""), today: wednesday)
        let all = Reminder.upcoming(in: diary, days: [wednesday], now: 0)
        #expect(all.map(\.title) == ["Hora da vitamina", "Ainda falta hoje"])
        #expect(all.map(\.minutes) == [22 * 60 + 45, 23 * 60 + 30])
    }

    @Test func fitsWhatTheSystemAccepts() {
        let days = CalendarDay.days(0...30, from: december(16), calendar: saoPaulo)
        let all = Reminder.upcoming(in: started(), days: days, now: 0)
        #expect(all.count == Reminder.limit)
        #expect(Set(all.map(\.id)).count == all.count)
    }
}
