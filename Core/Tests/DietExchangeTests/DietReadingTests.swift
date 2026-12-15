import DietDomain
import Foundation
import Testing

@testable import DietExchange

struct DietReadingTests {
    @Test func theRequestInsideTheAppNeverAsksQuestions() {
        for text in [AIRequest.reading, AIRequest.correcting(.example)] {
            #expect(!text.contains("{{"))
            #expect(text.contains("mensagem única"))
            #expect(!text.contains("Converse comigo"))
        }
        #expect(AIRequest.correcting(.example).contains("Frango com batata-doce"))
        #expect(AIRequest.transcribe.text(for: nil).contains("Converse comigo"))
    }

    @Test func keepsWhatTheAISupposed() async throws {
        let answer = sample().replacing("\"version\":4,", with: "\"version\":4,\"notes\":[\"Supus o jantar.\",\"\"],")
        let reading = try await DietReading.read { _ in answer }
        #expect(reading.notes == ["Supus o jantar."])
        // As notas falam desta leitura: não voltam para a IA no próximo pedido.
        #expect(!AIRequest.correcting(reading.diet).contains("Supus o jantar."))
    }

    @Test func asksForACorrectionOnce() async throws {
        var corrections: [String?] = []
        let reading = try await DietReading.read { correction in
            corrections.append(correction)
            return correction == nil ? sample(time: "8h") : sample()
        }
        #expect(reading.diet.plans.count == 1)
        #expect(corrections.count == 2)
        #expect(corrections[1]?.contains("\"time\":\"8h\"") == true)

        var asked = 0
        await #expect {
            try await DietReading.read { _ in
                asked += 1
                return sample(time: "8h")
            }
        } throws: {
            if case .invalid = $0 as? DietReading.Failure { true } else { false }
        }
        #expect(asked == 2)
    }

    @Test func saysWhatWasMissingWhenThereIsNoDiet() async {
        await #expect(throws: DietReading.Failure.noDiet("A foto está escura.")) {
            try await DietReading.read { _ in "A foto está escura.\n" }
        }
    }

    @Test func showsTheDietWhileItArrives() {
        let source = Diet.example.source
        var last = DietProgress()
        var sawPending = false
        for length in stride(from: 0, through: source.count, by: 37) {
            let progress = DietProgress(String(source.prefix(length)))
            #expect(progress.foods >= last.foods)
            if progress.plan == last.plan { #expect(progress.meals.count >= last.meals.count) }
            if progress.meals.last?.dish == nil, !progress.meals.isEmpty { sawPending = true }
            last = progress
        }
        #expect(sawPending)
        let whole = DietProgress(source)
        #expect(whole.plan == "Descanso")
        #expect(whole.meals.allSatisfy { $0.dish != nil })
        #expect(whole.meals.count == 4)
    }

    @Test(arguments: ["", "Claro!", "{", "{\"a", "{\"format\":\"x\\", "}{", "{]"])
    func brokenTextShowsNothing(text: String) { #expect(DietProgress(text) == DietProgress()) }
}
