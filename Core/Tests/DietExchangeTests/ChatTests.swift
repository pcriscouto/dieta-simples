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

    @Test func showsTheCardWhileItArrives() throws {
        let whole = "Um pastel.\n```app\n{\"ate\":[{\"time\":\"17:00\",\"dish\":{\"name\":\"Pastel com abacate\",\"items\":[{\"food\":\"Pastel\",\"quantity\":90,\"unit\":\"g\",\"kcal\":250,\"proteinG\":8},{\"food\":\"Abacate\",\"quantity\":100,\"unit\":\"g\",\"kcal\":1,\"proteinG\":1}]},\"unsure\":true}]}\n```"
        #expect(ChatProgress("Um pastel.", own: []) == nil)
        var steps: [ChatProgress.Piece] = []
        for length in 0...whole.count {
            guard let progress = ChatProgress(String(whole.prefix(length)), own: []) else { continue }
            #expect(progress.kind == .ate && progress.pieces.count == 1)
            if steps.last != progress.pieces[0] { steps.append(progress.pieces[0]) }
        }
        // A hora, o nome e cada alimento, um de cada vez.
        #expect(steps.map(\.foods.count) == [0, 0, 0, 1, 2])
        #expect(steps.last?.name == "Pastel com abacate" && steps.last?.minutes == 17 * 60 && steps.last?.foods[1].kcal == 160)
        #expect(ChatAnswer(whole, diet: nil, own: []).ate.first?.isUnsure == true)
        let other = ChatProgress("Duas ideias.\n```app\n{\"options\":{\"meals\":[],\"dishes\":[{\"name\":\"Maçã\",", own: [])
        #expect(other?.kind == .options && other?.pieces.first?.name == "Maçã")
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

    @Test func eachOptionSaysWhy() throws {
        let cards = #"{"options":{"meals":[{"plan":"\#(plan.id)","meal":"\#(lunch.id)"}],"dishes":[{"name":"Abacate puro","why":" Gordura boa para segurar a fome ","items":[{"food":"Abacate","quantity":100,"unit":"g","kcal":1,"proteinG":1}]},{"name":"Coxinha","items":[{"food":"Coxinha","quantity":100,"unit":"g","kcal":280,"proteinG":10}]}]}}"#
        let options = answer(cards).options
        #expect(options.map(\.why) == ["Gordura boa para segurar a fome", nil])
    }

    @Test func todayTellsWhatEachOpenMealNeedsForTheGoals() throws {
        let today = days(16...16)[0]
        var diary = Diary()
        diary.use(diet, today: today)
        let overview = try #require(diary.overview(of: today))
        let first = overview.meals[0]
        diary.toggleMeal(first, on: today)
        let now = try #require(diary.overview(of: today))
        let text = ChatContext.goals(now)
        #expect(text.contains("Meta: \(now.kcalGoal) kcal"))
        #expect(text.contains("Já comido: \(now.kcalEaten) kcal"))
        #expect(!text.contains("- \(first.meal.name):"))
        let open = now.meals.filter { !$0.isSettled }
        let last = try #require(open.last)
        // A última refeição em aberto precisa do que sobra depois das outras.
        let expected = now.kcalGoal - now.kcalEaten - open.dropLast().reduce(0) { $0 + $1.served.kcal }
        #expect(text.contains("- \(last.meal.name): \(max(expected, 0)) kcal"))
        let all = ChatContext.instructions(diary, days: [today], minutes: 9 * 60, own: [], sharing: ChatSharing())
        #expect(all.contains("## Hoje, frente às metas"))
        // O ritmo da água e o que o app notou vão com a conta pronta.
        #expect(all.contains("## O que o app notou"))
        #expect(all.contains("Água: 0 L de 3,5 L; pela hora, o esperado seria"))
        #expect(all.contains("- Atenção: Nenhuma água marcada hoje."))
        #expect(!ChatContext.instructions(diary, days: [today], minutes: 9 * 60, own: [], sharing: ChatSharing(log: false)).contains("## Hoje, frente às metas"))
    }

    @Test func takesDishesOutOfAMealWithoutAskingForANewDiet() throws {
        #expect(lunch.options.count >= 2)
        let gone = lunch.options[0]
        let answer = answer(change(#""removes":["\#(gone.name.uppercased())"]"#))
        #expect(!answer.isBroken && answer.adjust == nil)
        let change = try #require(answer.changes.first)
        #expect(change.removed == [gone])
        #expect(change.dish == nil)
        #expect(change.after.options == Array(lunch.options.dropFirst()))
        // O prato de sempre saiu: o primeiro que fica passa a ser o de sempre.
        #expect(change.after.preferredIndex == 0)
        var diary = Diary()
        diary.use(diet, today: days(16...16)[0])
        #expect(diary.canApply(answer.changes))
        #expect(diary.apply(answer.changes, today: days(16...16)[0]) != nil)
        #expect(diary.diet?.plan(plan.id)?.meals.first { $0.id == lunch.id }?.options.contains(gone) == false)
    }

    @Test func aRemovalNeedsKnownDishesAndLeavesOne() {
        #expect(answer(change(#""removes":["Prato que não existe"]"#)).isBroken)
        let all = lunch.options.map { "\"\($0.name)\"" }.joined(separator: ",")
        #expect(answer(change(#""removes":[\#(all)]"#)).isBroken)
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

    @Test func registersWhatThePersonTellsThatSheAte() throws {
        let today = days(16...16)[0]
        var diary = Diary()
        diary.use(diet, today: today)
        let now = 17 * 60 + 5
        let read = { (items: String, now: Int) in
            ChatAnswer("Certo.\n```app\n{\"ate\":[\(items)]}\n```", diet: diet, own: [], today: diary.overview(of: today), now: now).ate
        }
        // Sem a hora, foi agora. Com ela, nunca depois de agora.
        #expect(read("{\(dish)}", now).map(\.minutes) == [now])
        #expect(read(#"{"time":"10:20",\#(dish)},{"time":"23:00",\#(dish)}"#, now).map(\.minutes) == [620, now])
        // O almoço contado às 17h foi comido na hora do almoço.
        let planned = try #require(read(#"{"meal":"\#(lunch.id)","option":"\#(lunch.options[1].name)"}"#, now).first)
        #expect(planned.minutes == lunch.minutes && planned.dish == lunch.options[1] && !planned.isOther)
        #expect(read(#"{"meal":"\#(lunch.id)"}"#, lunch.minutes + 40).first?.minutes == lunch.minutes + 40)

        for broken in ["{}", #"{"meal":"brunch"}"#, #"{"time":"25:00",\#(dish)}"#, #"{"dish":{"name":"x","items":[]}}"#] {
            let answer = answer("{\"ate\":[\(broken)]}")
            #expect(answer.isBroken && answer.ate.isEmpty)
        }

        // Fora do plano: entra, e desfazer tira.
        let fruit = try #require(read("{\(dish)}", now).first)
        #expect(diary.status(of: fruit, on: today) == .open)
        diary.register(fruit, on: today)
        diary.register(fruit, on: today)
        #expect(diary.status(of: fruit, on: today) == .registered && diary.overview(of: today)?.kcalEaten == 160)
        diary.unregister(fruit, on: today)
        #expect(diary.logs.isEmpty)

        // No lugar da refeição: a hora dita vale, mesmo longe da do plano.
        let pizza = try #require(read(#"{"time":"15:00","meal":"\#(lunch.id)",\#(dish)}"#, now).first)
        diary.register(pizza, on: today)
        let entry = try #require(diary.overview(of: today)?.meals.first { $0.meal.id == lunch.id })
        #expect(entry.minutes == 900 && entry.eaten?.isOther == true && entry.dish.name == "Abacate puro")
        // A refeição já marcada não muda por engano.
        #expect(diary.status(of: planned, on: today) == .settled)
        diary.register(planned, on: today)
        #expect(diary.status(of: pizza, on: today) == .registered)
        diary.unregister(pizza, on: today)
        diary.register(planned, on: today)
        #expect(diary.overview(of: today)?.kcalEaten == lunch.options[1].kcal)
    }

    @Test func ignoresLogCardsWhenTheLogIsHidden() {
        let answer = ChatAnswer("""
            Uma ideia.
            ```app
            {"day":{"date":"2026-12-15"},"days":{"count":7},"week":"Almoço","menu":{"plan":"\(plan.id)"}}
            ```
            """, diet: diet, own: [], showLog: false)
        #expect(answer.day == nil && answer.trend == nil && answer.week == nil)
        #expect(answer.menu?.plan == plan.id && answer.text == "Uma ideia.")
    }

    @Test func keepsYesterdayWhileExploringTheDay() throws {
        let dates = days(15...16)
        func ask(_ text: String, after previous: ChatAnswer? = nil) -> ChatAnswer? {
            ChatAnswer.localDay(text, days: dates, previous: previous?.day, sharing: .init())
        }
        let summary = try #require(ask("Me mostre como foi meu dia ontem."))
        #expect(summary.day?.day == dates[0] && summary.day?.measure == nil)
        let detail = try #require(ask("Poderia detalhar um pouco mais o que eu comi e essas coisas.", after: summary))
        #expect(detail.day?.measure == .calories)
        let feedback = try #require(ask("Certo a representação não tá ligando legal tá.", after: detail))
        #expect(feedback.day?.day == dates[0])
        let chart = try #require(ask("Quero algo mais visual", after: feedback))
        #expect(chart.day?.day == dates[0] && chart.day?.measure == .calories)
        let protein = try #require(ask("Ver proteínas por refeição", after: chart))
        #expect(protein.day?.day == dates[0] && protein.day?.measure == .protein)
        #expect(ask("Como foi meu dia hoje?", after: protein)?.day?.day == dates[1])
        #expect(ask("Quero algo mais visual") == nil)
        #expect(ask("O que posso melhorar no meu dia hoje?", after: chart) == nil)
        #expect(ask("Comi uma maçã hoje", after: chart) == nil)
        #expect(ChatAnswer.localDay("Como foi meu dia ontem?", days: dates, previous: nil, sharing: .init(log: false)) == nil)
    }

    @Test func showsADayATrendOrTheMenu() {
        let day = answer(#"{"day":{"date":"2026-12-15","measure":"protein"}}"#)
        #expect(day.day?.day.key == "2026-12-15" && day.day?.measure == .protein)
        // A água não vem das refeições.
        #expect(answer(#"{"day":{"date":"2026-12-15","measure":"water"}}"#).day?.measure == nil)
        #expect(answer(#"{"days":{"measure":"water","count":90}}"#).trend == .init(measure: .water, count: 30))
        #expect(answer(#"{"days":{}}"#).trend == .init(measure: .calories, count: 7))
        #expect(answer(#"{"menu":{"plan":"\#(plan.id)","meal":"\#(lunch.id)"}}"#).menu == .init(plan: plan.id, meal: lunch.id))
        #expect(ChatAnswer("a```app\n{\"menu\":{\"plan\":\"\(plan.id)\"}}```", diet: nil, own: []).menu == nil)
        // Um cartão torto some sem levar os outros.
        let broken = answer(#"{"day":"ontem","days":7,"menu":{"plan":"outro"},"replies":["Outra ideia"]}"#)
        #expect(broken.day == nil && broken.trend == nil && broken.menu == nil && !broken.isBroken && broken.replies == ["Outra ideia"])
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
        #expect(all.contains("Cardápio de hoje: \(diary.overview(of: days[15])!.plan.name)"))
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
