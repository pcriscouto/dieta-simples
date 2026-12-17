import DietDomain
import Testing

@testable import DietExchange

struct VoicePromptTests {
    @Test func speaksWholeSentencesAsTheyArrive() throws {
        let answer = "Você comeu **1.810 kcal** hoje. Faltam 40 g de proteína. Quer"
        #expect(VoicePrompt.next(in: "Você comeu **1.8", after: 0, isWhole: false) == nil)
        let first = try #require(VoicePrompt.next(in: answer, after: 0, isWhole: false))
        #expect(first.text == "Você comeu 1.810 quilocalorias hoje. Faltam 40 gramas de proteína.")
        #expect(VoicePrompt.next(in: answer, after: first.end, isWhole: false) == nil)
        let whole = answer + " trocar o jantar?"
        let last = try #require(VoicePrompt.next(in: whole, after: first.end, isWhole: true))
        #expect(last.text == "Quer trocar o jantar?" && last.end == whole.count)
        #expect(VoicePrompt.next(in: whole, after: last.end, isWhole: true) == nil)
    }

    @Test func recognizesFoodsWhileThePersonSpeaks() {
        let foods = { (text: String) in SpokenFood.all(in: text).map { "\($0.emoji) \($0.label)" } }
        #expect(foods("Comi dois ovos, um pão francês e um café sem açúcar") == ["🥚 2 ovos", "🥖 1 pão francês", "☕️ 1 café"])
        #expect(foods("Comi 2 ovos e") == ["🥚 2 ovos"])
        #expect(foods("duas fatias de queijo com suco de laranja") == ["🧀 2 fatias de queijo", "🧃 Suco"])
        #expect(foods("dois pães, não, três pães") == ["🥖 3 pães"])
        #expect(foods("um pão de queijo e batata doce") == ["🧆 1 pão de queijo", "🍠 Batata doce"])
        #expect(foods("Como foi minha semana?").isEmpty)
        #expect(SpokenFood.all(in: "Comi dois ovos").first?.words == 1..<3)
    }

    @Test(arguments: ["Comi dois ovos e", "um pão com", "dois ovos,", "e também"]) func waitsForAnUnfinishedSentence(text: String) {
        #expect(VoicePrompt.isUnfinished(text))
    }

    @Test(arguments: ["Comi dois ovos", "Quanto falta?", "Pode.", ""]) func sendsAWholeSentence(text: String) { #expect(!VoicePrompt.isUnfinished(text)) }

    @Test func tellsThePersonFromTheEcho() {
        let spoken = "Dois ovos, um pão e um café. Confirmo?"
        #expect(!VoicePrompt.interrupts("dois ovos um pão", spoken))
        #expect(VoicePrompt.withoutEcho("dois ovos um pão três ovos", of: spoken) == "três ovos")
        #expect(VoicePrompt.interrupts("pode", spoken) && VoicePrompt.interrupts("três ovos", spoken))
        #expect(!VoicePrompt.interrupts("confirma", "Confirmo? confirma"))
    }

    @Test func understandsShortRepliesOnItsOwn() {
        for text in ["Pode.", "Isso mesmo!", "sim"] { #expect(VoiceReply(text) == .yes) }
        for text in ["Foi às 8h", "Foi às 8:00.", "foi às oito", "às 8 horas", "foi às oito horas da manhã"] { #expect(VoiceReply(text) == .time(480), "\(text)") }
        for text in ["8h30", "oito e meia da manhã, às", "foi às 8:30"] { #expect(VoiceReply(text) == .time(510), "\(text)") }
        #expect(VoiceReply("às duas da tarde") == .time(840) && VoiceReply("foi ao meio-dia") == .time(720))
        for text in ["pode trocar o café", "três ovos", "comi às 8h um pão", "não", ""] { #expect(VoiceReply(text) == nil, "\(text)") }
    }

    @Test func correctsTheAmountOfWhatWasEaten() throws {
        let egg = FoodPortion(name: "Ovo cozido", amount: Amount("2 ovos"), kcal: 156, proteinG: 12)
        let bread = FoodPortion(name: "Pão francês", amount: Amount("1 unidade"), kcal: 140, proteinG: 4)
        let idea = EatenIdea(MealOption(name: "Ovos com pão", items: [egg, bread]), at: 9 * 60)
        let three = try #require(idea.corrected(by: "Não, foram três ovos."))
        #expect(three.dish.items[0].text == "3\u{A0}ovos" && three.dish.items[0].kcal == 234 && three.id == idea.id)
        #expect(idea.corrected(by: "dois pães")?.dish.items[1].kcal == 280)
        for text in ["três ovos e um café", "três bananas", "ovos", "três"] { #expect(idea.corrected(by: text) == nil, "\(text)") }
        #expect(idea.replies(now: 9 * 60) == ["Pode", "Três ovos", "Foi às 8h"])
        for reply in idea.replies(now: 9 * 60) { #expect(VoiceReply(reply) != nil || idea.corrected(by: reply) != nil) }
    }
}
