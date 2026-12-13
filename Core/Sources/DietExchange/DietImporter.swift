import DietDomain
import Foundation

/// Lê o formato `liferoutine.diet` (versões 1 a 4), o mesmo do No Pique.
///
/// Campos que o app não usa (rotina, lembretes, modo de preparo) são ignorados.
public enum DietImporter {
    /// Mensagens prontas para mostrar à pessoa e para devolver à IA.
    public struct Failure: Error, Equatable, Sendable {
        public let messages: [String]
        /// Há uma dieta no texto, então a IA consegue corrigir.
        public let isFixable: Bool
    }

    /// Aceita o JSON puro ou cercado pela conversa da IA.
    public static func read(_ text: String) throws(Failure) -> Diet {
        // O pedido traz um exemplo válido, que não é a dieta de ninguém.
        guard !AIRequest.isRequest(text) else {
            throw Failure(messages: ["Isto é o pedido. Cole na sua IA e copie a resposta dela."], isFixable: false)
        }
        guard let json = JSONExtractor.find(in: text) else {
            if JSONExtractor.mentionsDiet(text) {
                throw Failure(messages: ["O JSON está cortado ou tem um erro de escrita."], isFixable: true)
            }
            throw Failure(
                messages: [
                    "Não encontrei uma dieta neste texto. Copie a resposta inteira da IA, com o bloco que começa em { e termina em }."
                ], isFixable: false)
        }
        let file: DietFile
        do {
            file = try JSONDecoder().decode(DietFile.self, from: Data(json.utf8))
        } catch {
            throw Failure(messages: [describe(error)], isFixable: true)
        }
        var builder = DietBuilder(file: file)
        let diet = builder.build(source: json)
        guard builder.errors.isEmpty else { throw Failure(messages: builder.errors, isFixable: true) }
        return diet
    }

    private static func describe(_ error: Error) -> String {
        func place(_ path: [CodingKey]) -> String {
            path.map { $0.intValue.map { "item \($0 + 1)" } ?? $0.stringValue }.joined(separator: " › ")
        }
        return switch error as? DecodingError {
        case .keyNotFound(let key, let context):
            "Falta o campo \"\(key.stringValue)\" em \(context.codingPath.isEmpty ? "dieta" : place(context.codingPath))."
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            "Valor inválido em \(place(context.codingPath))."
        default: "O arquivo da dieta está incompleto."
        }
    }
}
