import DietDomain
import Foundation
import Testing

@testable import DietExchange

struct ChatTests {
    let diet = Diet.example
    private var plan: DayPlan { diet.plans[0] }
    private var lunch: Meal { plan.meals.first { $0.name == "Almoço" }! }

    private func answer(_ cards: String) -> ChatAnswer { ChatAnswer("Que tal?\n```app\n\(cards)\n```", diet: diet, own: []) }

    private func change(_ rest: String, meal: String? = nil) -> String {
        #"{"changes":[{"plan":"\#(plan.id)","meal":"\#(meal ?? lunch.id)",\#(rest)}]}"#
    }

    private let dish = #""dish":{"name":"abacate puro","items":[{"food":"Abacate","quantity":100,"unit":"g","kcal":1,"proteinG":1}]}"#

    private func days(_ numbers: ClosedRange<Int>) -> [CalendarDay] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return numbers.map { CalendarDay(calendar.date(from: DateComponents(year: 2026, month: 12, day: $0, hour: 9))!, calendar: calendar) }
    }

    @Test func thePersonNeverSeesTheCardWhileItArrives() {
        let whole = "Que tal **atum**?\n```app\n{\"replies\":[\"Outra ideia\"]}\n```"
        for length in 0...whole.count {
            let text = ChatAnswer.text(of: String(whole.prefix(length)))
            #expect("Que tal **atum**?".hasPrefix(text))
        }
        #expect(ChatAnswer(whole, diet: diet, own: []).replies == ["Outra ideia"])
        #expect(ChatAnswer("Só texto.", diet: diet, own: []) == ChatAnswer("Só texto.", diet: nil, own: []))
    }

    @Test func proposesADishWithTheCaloriesOfTheApp() throws {
        let answer = answer(change(dish))
        #expect(!answer.isBroken && answer.estimated.isEmpty)
        let change = try #require(answer.changes.first)
        #expect(change.before == lunch)
        #expect(change.dish?.new.name == "Abacate puro")
        #expect(change.dish?.new.kcal == 160)
        #expect(change.after.options.count == lunch.options.count)
        // O prato de sempre é o que sai; os outros continuam.
        #expect(Array(change.after.options.dropFirst()) == Array(lunch.options.dropFirst()))
    }

    @Test func replacesTheDishItNames() throws {
        let last = try #require(lunch.options.last)
        let change = try #require(answer(change(dish + #","replaces":"\#(last.name)""#)).changes.first)
        #expect(change.after.options[0] == lunch.options[0])
        #expect(change.after.options.last?.name == "Abacate puro")
    }

    @Test func movesAMeal() throws {
        let change = try #require(answer(change(#""time":"13:15""#)).changes.first)
        #expect(change.after.minutes == 13 * 60 + 15 && change.dish == nil)
    }

    @Test func addsDishesToAMealWithoutTakingAnyOut() throws {
        let dishes = #"{"name":"Abacate puro","items":[{"food":"Abacate","quantity":100,"unit":"g","kcal":1,"proteinG":1}]},{"name":"Coxinha","items":[{"food":"Coxinha","quantity":100,"unit":"g","kcal":280,"proteinG":10,"carbsG":30,"fatG":13}]}"#
        let cards = { (meal: String) in #"{"options":{"meals":[{"plan":"\#(plan.id)","meal":"\#(meal)"}],"dishes":[\#(dishes)]}}"# }
        let answer = answer(cards(lunch.id))
        #expect(answer.options.map(\.dish.name) == ["Abacate puro", "Coxinha"] && answer.estimated == ["Coxinha"])
        #expect(!answer.options.contains { !$0.dish.macros.isComplete })
        #expect(self.answer(cards("brunch")).isBroken)

        let today = days(16...16)[0]
        var diary = Diary()
        diary.use(diet, today: today)
        let before = diary
        let meal = { (diary: Diary) in diary.diet!.plans[0].meals.first { $0.id == lunch.id }! }
        for idea in answer.options { diary.add(idea, today: today) }
        #expect(meal(diary).options == lunch.options + answer.options.map(\.dish) && meal(diary).preferredIndex == 0)
        #expect(diary.has(answer.options[0]))
        // De novo, nada muda.
        diary.add(answer.options[0], today: today)
        #expect(meal(diary).options.count == lunch.options.count + 2)
        // Tirar o primeiro não troca o prato de hoje, que era o segundo.
        let entry = try #require(diary.overview(of: today)?.meals.first { $0.meal.id == lunch.id })
        diary.choose(option: lunch.options.count + 1, for: entry, on: today)
        diary.remove(answer.options[0], today: today)
        #expect(diary.overview(of: today)?.meals.first { $0.meal.id == lunch.id }?.option.name == "Coxinha")
        diary.remove(answer.options[1], today: today)
        #expect(diary.diet == before.diet && diary.logs.isEmpty)
    }

    @Test func refusesWhatDoesNotFitTheMenu() {
        let other = plan.meals.first { $0.id != lunch.id }!
        for cards in [
            "{", change(dish, meal: "brunch"), change(#""time":"25:00""#), change(#""time":"\#(Format.time(other.minutes))""#),
            change(#""time":"\#(Format.time(lunch.minutes))""#), change(#""dish":{"name":"x","items":[]}"#),
        ] {
            let answer = answer(cards)
            #expect(answer.isBroken && answer.changes.isEmpty)
            #expect(answer.text == "Que tal?")
        }
        // Sem acesso à dieta, não há o que mudar.
        #expect(ChatAnswer("a```app\n\(change(dish))```", diet: nil, own: []).isBroken)
    }

    @Test func tellsTheDietAndWhatWasMarked() throws {
        let days = days(1...16)
        var diary = Diary()
        diary.use(diet, today: days[15])
        let entry = try #require(diary.overview(of: days[14])).meals.first { $0.meal.name == "Almoço" }!
        diary.eat(MealOption(name: "Pizza", items: [FoodPortion(name: "Pizza", amount: Amount("2 fatias"), kcal: 600, proteinG: 20)]), insteadOf: entry, on: days[14])
        diary.addWater(500, on: days[14])
        let text = { (sharing: ChatSharing) in
            ChatContext.instructions(diary, days: days, minutes: 9 * 60 + 5, own: [], sharing: sharing)
        }
        let all = text(ChatSharing())
        #expect(!all.contains("{{"))
        #expect(all.contains("Agora: quarta, 2026-12-16, 09:05."))
        #expect(all.contains("plan \"\(plan.id)\"") && all.contains("meal \"\(lunch.id)\""))
        #expect(all.contains("- Almoço: 0 no plano, 1 outra coisa, 0 pulou, 6 sem marca"))
        #expect(all.contains("Almoço: outra coisa, Pizza, 600 kcal"))
        #expect(all.contains("0,5 L de"))
        #expect(all.contains("Creatina"))

        // O que a pessoa esconde não vai.
        #expect(!text(ChatSharing(log: false)).contains("Pizza"))
        #expect(!text(ChatSharing(vitamins: false)).contains("Creatina"))
        let hidden = text(ChatSharing(diet: false, log: false, vitamins: false))
        #expect(!hidden.contains(lunch.options[0].name) && !hidden.contains("Creatina") && !hidden.contains("Pizza"))
    }

    @Test func buildingFromScratchIsASingleMessage() {
        #expect(!AIRequest.creating.contains("{{"))
        #expect(AIRequest.creating.contains("seis perguntas") && AIRequest.creating.contains("mensagem única"))
    }
}
