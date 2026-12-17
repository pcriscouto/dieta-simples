import ChatGPT
import DietDomain
import DietExchange
import UIKit

/// A conta de um prato com o ChatGPT: do que a pessoa disse, escreveu ou fotografou aos alimentos com as calorias.
@Observable
final class DishCalculator {
    /// Um pedido em andamento.
    struct Request: Identifiable {
        let id = UUID()
        let text: String
        let photo: UIImage?
        let isSpoken: Bool
    }

    /// O prato calculado, que a pessoa ainda pode ajustar.
    struct Estimate {
        var dish: DishDraft
        var estimated: [String]
    }

    private(set) var request: Request?
    /// Os alimentos que já chegaram do cálculo em andamento.
    private(set) var arriving: [FoodPortion] = []
    var estimate: Estimate?
    var problem: ChatGPTProblem?
    /// Do último pedido, para quem quiser corrigir.
    private(set) var text = ""
    private(set) var photo: UIImage?
    @ObservationIgnored private var work: Task<Void, Never>?

    /// - Parameter settles: espera cada alimento pousar no prato antes de mostrar o resultado.
    func ask(
        _ text: String, photo: UIImage? = nil, isSpoken: Bool = false, foods: [FoodPortion], settles: Bool, with chatGPT: ChatGPTSession
    ) {
        forget()
        (self.text, self.photo) = (text, photo)
        let request = Request(text: text, photo: photo, isSpoken: isSpoken)
        self.request = request
        work = Task { await LongWork.run { await self.calculate(request, foods, settles, chatGPT) } }
    }

    /// Cancela o que estiver em andamento e esquece o resultado.
    func forget() {
        work?.cancel()
        (work, request, estimate, problem, arriving, text, photo) = (nil, nil, nil, nil, [], "", nil)
    }

    private func calculate(_ request: Request, _ foods: [FoodPortion], _ settles: Bool, _ chatGPT: ChatGPTSession) async {
        var input: [ChatGPTInput] = []
        // A foto foi refeita ao abrir: não leva o local nem a data.
        if let data = request.photo?.jpegData(compressionQuality: 0.8) { input.append(.jpeg(data)) }
        input.append(.text(request.text.isEmpty ? "Foi isto que eu comi." : request.text))
        do {
            let instructions = DishEstimate.request(own: foods) + (request.isSpoken ? VoicePrompt.note : "")
            let answer = try await chatGPT.respond(instructions: instructions, input: input) { text in
                let read = DishProgress.foods(in: text, own: foods)
                if self.request?.id == request.id, read.count != self.arriving.count { self.arriving = read }
            }
            guard !Task.isCancelled else { return }
            let result = try DishEstimate(answer, own: foods)
            if settles { await settle(result.dish.items) }
            guard !Task.isCancelled else { return }
            estimate = Estimate(dish: DishDraft(result.dish), estimated: result.estimated)
        } catch {
            guard !Task.isCancelled else { return }
            problem = ChatGPTProblem(error)
        }
        self.request = nil
    }

    /// Deixa o último alimento pousar e a conta terminar de subir antes de trocar o prato pelo resultado.
    private func settle(_ items: [FoodPortion]) async {
        let missing = items.count - arriving.count
        arriving = items
        try? await Task.sleep(for: LivingPlate.beat * min(max(missing, 0), 6) + .milliseconds(900))
    }
}
