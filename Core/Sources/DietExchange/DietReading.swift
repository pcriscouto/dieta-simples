import DietDomain
import Foundation

/// O que o ChatGPT ligado ao app leu: a dieta e o que ele precisou supor.
public struct DietReading: Equatable, Sendable {
    public let diet: Diet
    /// Para a pessoa conferir. Vazio quando estava tudo escrito.
    public let notes: [String]

    public enum Failure: Error, Equatable, Sendable {
        /// O que a IA respondeu no lugar da dieta.
        case noDiet(String)
        /// A dieta veio com erros, mesmo depois de corrigida.
        case invalid(DietImporter.Failure)
    }

    /// Lê a resposta e, se ela vier com erros, pede a correção uma vez.
    ///
    /// - Parameter ask: faz o pedido. Recebe `nil` na primeira vez e, na segunda, o que corrigir, já com a resposta anterior.
    public static func read(
        isolation: isolated (any Actor)? = #isolation, ask: (_ correction: String?) async throws -> String
    ) async throws -> DietReading {
        let answer = try await ask(nil)
        do throws(DietImporter.Failure) {
            return try DietReading(answer)
        } catch {
            guard error.isFixable else {
                throw Failure.noDiet(String(answer.trimmingCharacters(in: .whitespacesAndNewlines).prefix(280)))
            }
            let corrected = try await ask(AIRequest.correction(of: error) + "\n\nO JSON com os erros:\n\n" + answer)
            do throws(DietImporter.Failure) { return try DietReading(corrected) } catch { throw Failure.invalid(error) }
        }
    }

    init(_ answer: String) throws(DietImporter.Failure) {
        diet = try DietImporter.read(answer)
        let root = try? JSONSerialization.jsonObject(with: Data(diet.source.utf8)) as? [String: Any]
        notes = (root?["notes"] as? [Any] ?? []).compactMap { $0 as? String }.filter { !$0.isEmpty }
    }
}
