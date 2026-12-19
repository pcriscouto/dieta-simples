import DietExchange
import Foundation
import Testing

@testable import DietDomain

struct DayReadingTests {
    /// De quarta, 9, a quarta, 16.
    let days = CalendarDay.days(-7...0, from: Date(timeIntervalSince1970: 1_797_422_400), calendar: Self.gregorian)
    static let gregorian = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    private var today: CalendarDay { days.last! }

    private func started() -> Diary {
        var diary = Diary()
        diary.use(.example, today: days[0])
        return diary
    }

    private func reading(_ diary: Diary, at minutes: Int) -> DayReading { DayReading(diary, recent: days, minutes: minutes) }

    private func eatAll(_ diary: inout Diary, on day: CalendarDay) {
        for meal in diary.overview(of: day)!.meals { diary.toggleMeal(meal, on: day) }
    }

    @Test func waterFollowsTheClockFromTheFirstMealToTheLast() {
        var diary = started()
        #expect(reading(diary, at: 300).expectedWaterMl == nil && reading(diary, at: 300).notes.isEmpty)
        let noon = reading(diary, at: 772)
        #expect(noon.expectedWaterMl == 1700)
        #expect(noon.top?.id == "agua-hoje" && noon.top?.tone == .attention)
        #expect(noon.top?.plainText == "Nenhuma água marcada hoje. Pela hora, já seria uns 1,7 L.")
        #expect(noon.top?.question == "Como chego na meta de água hoje?")
        diary.addWater(1500, on: today)
        #expect(reading(diary, at: 772).notes.isEmpty)
        diary.addWater(2000, on: today)
        #expect(reading(diary, at: 772).top?.tone == .good)
    }

    @Test func theDayClosesWithWhatIsStillOnThePlan() throws {
        var diary = started()
        diary.addWater(3500, on: today)
        // Seguindo o plano, nada a dizer além da água.
        #expect(reading(diary, at: 800).notes.allSatisfy { $0.tone == .good })
        diary.skipMeal("lunch", on: today)
        let skipped = reading(diary, at: 800)
        #expect(skipped.projectedKcal == 1200)
        #expect(skipped.top?.id == "proteina-hoje")
        #expect(skipped.top?.plainText == "Faltam 58 g de proteína para a meta, mesmo seguindo o plano.")
        #expect(skipped.notes.contains { $0.id == "calorias-hoje" && $0.plainText.contains("610 kcal abaixo") })
    }

    @Test func extrasThatPushTheDayOverTheGoal() {
        var diary = started()
        diary.addWater(3500, on: today)
        let sweet = FoodPortion(name: "Brigadeiro", amount: Amount("100 g"), kcal: 500, proteinG: 5, carbsG: 60, fatG: 25)
        diary.save(Extra(MealOption(name: "Brigadeiro", items: [sweet]), at: 900), on: today)
        let note = reading(diary, at: 920).notes.first { $0.id == "calorias-hoje" }
        #expect(note?.plainText == "Com o que ainda está no plano, o dia passa 500 kcal da meta.")
        #expect(note?.question == "Como equilibro o resto do dia?")
        #expect(reading(diary, at: 920).notes.contains { $0.id == "fat-hoje" })
    }

    @Test func whatRepeatsInTheWeek() {
        var diary = started()
        for day in days.dropLast() {
            for meal in diary.overview(of: day)!.meals where meal.id != "lunch" { diary.toggleMeal(meal, on: day) }
            diary.skipMeal("lunch", on: day)
            diary.addWater(day == days[0] ? 3500 : 1500, on: day)
        }
        let week = reading(diary, at: 300)
        let protein = week.notes.first { $0.id == "proteina-semana" }
        #expect(protein?.plainText == "Proteína abaixo da meta nos últimos 7 dias, com média de 89 g para 144 g.")
        #expect(week.notes.contains { $0.id == "agua-semana" && $0.plainText == "Água abaixo da meta em 6 dos últimos 7 dias, perto de 1,5 L por dia para 3,3 L." })
        #expect(!week.notes.contains { $0.id == "calorias-semana" })
    }

    @Test func aGoodDaySaysSo() {
        var diary = started()
        eatAll(&diary, on: today)
        diary.addWater(3500, on: today)
        let done = reading(diary, at: 1260)
        #expect(done.notes.allSatisfy { $0.tone == .good })
        #expect(done.top?.id == "dia-certo")
    }
}
