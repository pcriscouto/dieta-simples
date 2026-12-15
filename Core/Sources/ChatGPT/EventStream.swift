import Foundation

/// Junta o texto de uma resposta que chega aos poucos (SSE).
struct EventStream {
    /// Cada pedacinho de texto vem num envelope de uns 200 bytes, então o total passa muito do tamanho da dieta.
    static let maxBytes = 32 * 1024 * 1024
    static let maxText = 512 * 1024

    private var data: [String] = []
    private(set) var text = ""
    private(set) var isComplete = false

    /// - Returns: se o texto cresceu.
    mutating func feed(_ line: String) throws -> Bool {
        guard line.isEmpty else {
            if line.hasPrefix("data:") { data.append(String(line.dropFirst(5).drop { $0 == " " })) }
            return false
        }
        defer { data.removeAll(keepingCapacity: true) }
        let event = data.joined(separator: "\n")
        guard !event.isEmpty, event != "[DONE]" else { return false }
        guard let object = try? JSONSerialization.jsonObject(with: Data(event.utf8)) as? [String: Any],
            let type = object["type"] as? String
        else { throw ChatGPTFailure.refused("evento inválido") }
        let response = object["response"] as? [String: Any]
        switch type {
        // Uma recusa também é o que o ChatGPT tem a dizer.
        case "response.output_text.delta", "response.refusal.delta":
            text += object["delta"] as? String ?? ""
            guard text.utf8.count <= Self.maxText else { throw ChatGPTFailure.refused("resposta longa demais") }
            return true
        case "response.completed":
            isComplete = true
            if text.isEmpty {
                let output = response?["output"] as? [[String: Any]] ?? []
                text = output.flatMap { $0["content"] as? [[String: Any]] ?? [] }.compactMap { $0["text"] as? String ?? $0["refusal"] as? String }.joined()
            }
            guard !text.isEmpty else { throw ChatGPTFailure.refused("resposta vazia") }
            return false
        case "response.failed", "response.incomplete", "error":
            let error = response?["error"] as? [String: Any] ?? object["error"] as? [String: Any]
            let reason = (response?["incomplete_details"] as? [String: Any])?["reason"]
            throw ChatGPTFailure(code: (error?["code"] ?? object["code"] ?? reason) as? String ?? type)
        default: return false
        }
    }
}
