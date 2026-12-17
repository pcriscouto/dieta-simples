import DietExchange
import Foundation
import Testing

@testable import DietDomain

/// Pré-treino 06:15, café 08:30, almoço 12:30, lanche 16:00, jantar 19:30.
struct ExtraTests {
    let today = day(16)
    func food(_ name: String, kcal: Double = 100) -> MealOption {
        MealOption(name: name, items: [FoodPortion(name: name, amount: Amount("1 unidade"), kcal: kcal, proteinG: 2, carbsG: 20, fatG: 1)])
    }
    func started() -> Diary {
        var diary = Diary()
        diary.use(.example, today: today)
        return diary
    }
    func eat(_ index: Int, at minutes: Int?, _ diary: inout Diary) {
        diary.toggleMeal(diary.overview(of: today)!.meals[index], on: today, at: minutes)
    }

    @Test func countsInTheDayAndCanBeTakenOff() throws {
        var diary = started()
        let fruit = Extra(food("Maçã"), at: 17 * 60 + 5)
        diary.save(fruit, on: today)
        var overview = try #require(diary.overview(of: today))
        #expect(overview.kcalEaten == 100 && overview.macrosEaten.carbsG == 20)
        #expect(overview.snacks.map(\.minutes) == [1025] && overview.eatenCount == 0)
        // Não conclui nem atrapalha nenhuma refeição.
        #expect(overview.nextMeal(at: 1030)?.meal.name == "Lanche" && overview.progress == 0)

        var changed = try #require(fruit.stepped(up: true))
        changed.minutes = 1000
        diary.save(changed, on: today)
        overview = try #require(diary.overview(of: today))
        #expect(overview.extras == [changed] && overview.kcalEaten > 100)

        diary.remove(changed, on: today)
        #expect(diary.logs.isEmpty)
    }

    @Test func joinsTheMealEatenUpTo30MinutesAway() throws {
        var diary = started()
        diary.save(Extra(food("Iogurte"), at: 12 * 60 + 50), on: today)
        // Enquanto o almoço não foi marcado, ou se ele foi pulado, fica sozinho.
        #expect(diary.overview(of: today)?.snacks.count == 1)
        diary.skipMeal("lunch", on: today)
        #expect(diary.overview(of: today)?.snacks.count == 1)
        eat(2, at: nil, &diary)
        eat(2, at: 12 * 60 + 25, &diary)
        var overview = try #require(diary.overview(of: today))
        let lunch = overview.meals[2]
        #expect(overview.snacks.isEmpty && lunch.extras.count == 1 && lunch.minutes == 745)
        #expect(lunch.totalKcal == lunch.kcal + 100 && overview.kcalEaten == lunch.totalKcal)

        diary.save(Extra(food("Café"), at: 12 * 60 + 56), on: today)
        overview = try #require(diary.overview(of: today))
        #expect(overview.snacks.map(\.minutes) == [776])
        // Desmarcar o almoço não apaga o que foi comido com ele.
        eat(2, at: nil, &diary)
        overview = try #require(diary.overview(of: today))
        #expect(overview.meals[2].extras.isEmpty && overview.snacks.map(\.foods.count) == [2])
    }

    @Test func aLateMarkKeepsTheTimeOfThePlan() {
        var diary = started()
        eat(1, at: 9 * 60 + 10, &diary)
        eat(2, at: 18 * 60, &diary)
        #expect(diary.overview(of: today)?.meals.map(\.minutes) == [375, 550, 750, 960, 1170])
    }

    @Test func goesToTheHistoryAndSurvivesADietChange() throws {
        var diary = started()
        eat(2, at: 12 * 60 + 35, &diary)
        diary.save(Extra(food("Iogurte"), at: 12 * 60 + 50), on: today)
        diary.save(Extra(food("Maçã"), at: 10 * 60), on: today)
        let record = diary.record(of: today)
        #expect(record.entries.map(\.mealName) == ["10:00", "Almoço", "Almoço, 12:50"])
        #expect(record.kcal == diary.overview(of: today)?.kcalEaten)
        diary.use(.example, today: today)
        #expect(diary.record(of: today) == record)
        #expect(diary.otherDishes().map(\.name) == ["Iogurte", "Maçã"])
    }

    @Test func suggestsWhatThePersonEatsMost() {
        var diary = started()
        // O lanche das 16h ainda vem: marca-se no lugar dele.
        #expect(diary.usualExtras(on: today).map(\.name) == ["Whey com banana"])
        eat(3, at: nil, &diary)
        #expect(diary.usualExtras(on: today).first?.name == "Iogurte com aveia")
        diary.save(Extra(food("Café"), at: 600), on: day(14))
        diary.save(Extra(food("Café"), at: 600), on: day(15))
        diary.save(Extra(food("Maçã"), at: 610), on: today)
        #expect(diary.usualExtras(on: today, limit: 2).map(\.name) == ["Café", "Maçã"])
    }

    @Test func readsLogsFromBefore() throws {
        var log = DayLog()
        log.waterMl = 250
        let old = try JSONEncoder().encode(log)
        #expect(!String(decoding: old, as: UTF8.self).contains("added"))
        #expect(try JSONDecoder().decode(DayLog.self, from: old) == log)
        log.extras = [Extra(food("Maçã"), at: 1025)]
        #expect(try JSONDecoder().decode(DayLog.self, from: JSONEncoder().encode(log)) == log)
    }

    @Test func articles() {
        #expect(["almoço", "ceia", "refeição", "café da manhã", "pré-treino"].map(\.withArticle)
            == ["o almoço", "a ceia", "a refeição", "o café da manhã", "o pré-treino"])
    }
}
