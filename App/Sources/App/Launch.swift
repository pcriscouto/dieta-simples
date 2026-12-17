import ChatGPT
import Foundation
import UIKit

/// Onde o app grava e que horas são. Os testes de interface trocam os dois para não depender da hora nem da dieta que já
/// está no aparelho; fora do Debug, isso não existe.
enum Launch {
    static var folder: URL {
        #if DEBUG
            if let name = setting("DIETA_PASTA") { return .temporaryDirectory.appending(path: name) }
        #endif
        return .applicationSupportDirectory.appending(path: "Dieta")
    }

    /// Um teste não mostra a dieta dele nos widgets de quem usa o aparelho nem depende do que o simulador oferece.
    static var isTest: Bool {
        #if DEBUG
            setting("DIETA_PASTA") != nil
        #else
            false
        #endif
    }

    static var now: () -> Date {
        #if DEBUG
            if let hour = setting("DIETA_HORA").flatMap({ Int($0) }) {
                // Uma quarta-feira.
                let date = Calendar(identifier: .gregorian).date(
                    from: DateComponents(year: 2026, month: 12, day: 16, hour: hour))!
                return { date }
            }
        #endif
        return { .now }
    }

    /// A resposta da base de produtos, no lugar da internet. `nil` fora dos testes.
    static var fetchProduct: (@Sendable (URL) async throws -> Data)? {
        #if DEBUG
            if let answer = setting("DIETA_PRODUTO") { return { _ in Data(answer.utf8) } }
        #endif
        return nil
    }

    /// Nos testes, uma conta de mentira, com a resposta pronta: a de verdade, se houver, não é usada.
    static var chatGPT: ChatGPTSession {
        #if DEBUG
            if let answer = setting("DIETA_CHATGPT") ?? (isTest ? "" : nil) { return ChatGPTSession(rehearsing: answer) }
        #endif
        return ChatGPTSession(browser: ChatGPTPage())
    }

    /// O que a pessoa diria ao microfone. `nil` fora dos testes.
    static var speech: String? {
        #if DEBUG
            setting("DIETA_FALA")
        #else
            nil
        #endif
    }

    /// O iOS pede permissão para colar o que veio de outro app, até do teste: aqui o próprio app copia.
    static func prepare() {
        #if DEBUG
            if let text = setting("DIETA_COPIADO") { UIPasteboard.general.string = text }
        #endif
    }

    #if DEBUG
        private static func setting(_ name: String) -> String? { ProcessInfo.processInfo.environment[name] }
    #endif
}
