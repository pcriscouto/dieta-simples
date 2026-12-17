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
            #expect(progress.foods >= last.foods && progress.plans.count >= last.plans.count && progress.ready >= last.ready)
            if let meal = progress.plans.last?.meals.last, meal.dish == nil { sawPending = true }
            last = progress
        }
        #expect(sawPending)
        let whole = DietProgress(source)
        #expect(whole.plans.map(\.name) == Diet.example.plans.map(\.name))
        #expect(whole.ready == DietPace(.example).meals)
    }

    @Test func tellsHowLongItTakesByThePace() {
        let source = Diet.example.source
        let pace = DietPace(.example)
        let shares = stride(from: 0, through: source.count, by: 37).map { pace.share(of: DietProgress(String(source.prefix($0)))) }
        #expect(shares.first == 0 && shares.last == 1 && zip(shares, shares.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(pace.left(DietProgress(), elapsed: 60) == nil)
        let half = DietProgress(String(source.prefix(source.count / 2)))
        #expect(pace.left(half, elapsed: 1) == nil)
        #expect(pace.left(half, elapsed: 120)?.hasPrefix("cerca de") == true)
        #expect(pace.left(DietProgress(source), elapsed: 120) == "quase pronta")
    }

    @Test func continuesFromWhereTheConnectionDropped() throws {
        let source = Diet.example.source
        #expect(DietResumption.kept(of: String(source.prefix(60))) == nil)
        for length in stride(from: source.count / 3, to: source.count, by: 211) {
            let kept = try #require(DietResumption.kept(of: String(source.prefix(length))))
            #expect(source.hasPrefix(kept) && DietResumption.request(after: kept).contains(kept.suffix(50)))
            let rest = String(source.dropFirst(kept.count))
            #expect(DietProgress(DietResumption.join(kept, rest)) == DietProgress(source))
            // Com um bloco de código em volta, ou sem a vírgula, também.
            #expect(DietProgress(DietResumption.join(kept, "```json\n" + (rest.hasPrefix(",") ? String(rest.dropFirst()) : rest))) == DietProgress(source))
        }
        #expect(DietResumption.join("{\"foods\":[", source) == source)
    }

    @Test(arguments: ["", "Claro!", "{", "{\"a", "{\"format\":\"x\\", "}{", "{]"])
    func brokenTextShowsNothing(text: String) { #expect(DietProgress(text) == DietProgress()) }
}
