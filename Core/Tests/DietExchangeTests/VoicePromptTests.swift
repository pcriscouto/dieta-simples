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
}
