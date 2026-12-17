import ChatGPT
import DietExchange
import SwiftUI

/// O que impediu um pedido ao ChatGPT, no texto que a pessoa vê.
struct ChatGPTProblem {
    let title: String
    let messages: [String]
    /// O uso do plano acabou: o próximo passo é nos ajustes do ChatGPT.
    var isLimit = false
    var canRetry = false

    init(_ title: String, _ messages: [String]) { (self.title, self.messages) = (title, messages) }

    init(paused message: String) {
        self.init("Parou no meio", [message])
        canRetry = true
    }

    init(_ failure: ChatGPTFailure) {
        title =
            switch failure {
            case .limitReached: "Limite de uso atingido"
            case .offline: "Sem conexão"
            case .expired: "Entre de novo"
            default: "Não deu certo"
            }
        messages = [failure.message]
        isLimit = failure == .limitReached
        canRetry = failure == .offline || failure == .unavailable
    }

    init(_ error: any Error) {
        switch error {
        case let failure as ChatGPTFailure: self.init(failure)
        case DietReading.Failure.noDiet(let answer): self.init("O ChatGPT respondeu", [answer])
        case DietReading.Failure.invalid(let failure):
            self.init("Não consegui ler a dieta", Array(failure.messages.prefix(3)))
            canRetry = true
        case DishEstimate.Failure.noFood(let answer): self.init("Não encontrei comida", [answer])
        case DishEstimate.Failure.unreadable:
            self.init("Não consegui calcular", ["A resposta veio incompleta."])
            canRetry = true
        default: self.init(.unavailable)
        }
    }
}

struct ProblemCard: View {
    let problem: ChatGPTProblem
    var background = Color.white
    var onRetry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(problem.title).display(.headline)
            ForEach(Array(problem.messages.enumerated()), id: \.offset) { _, message in Text(message).font(.subheadline) }
            Group {
                if problem.isLimit { Link("Gerenciar uso", destination: .chatGPTUsage).buttonStyle(.pill(.soft, height: 44)) }
                if problem.canRetry, let onRetry {
                    Button("Tentar de novo", action: onRetry).buttonStyle(.pill(.soft, height: 44))
                }
            }
            .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(background, in: .rect(cornerRadius: 22))
    }
}
