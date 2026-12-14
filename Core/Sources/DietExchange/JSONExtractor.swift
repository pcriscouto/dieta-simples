import Foundation

/// Acha o JSON da dieta no meio da conversa da IA.
enum JSONExtractor {
    /// O texto fala desta dieta, ainda que o JSON esteja quebrado.
    static func mentionsDiet(_ text: String) -> Bool { text.contains(DietFile.format) }

    static func find(in text: String) -> String? {
        // Alguns apps trocam as aspas retas por curvas ao copiar.
        for candidate in [text, text.replacing("“", with: "\"").replacing("”", with: "\"")] {
            // Entre aspas, porque a conversa pode citar o nome do formato antes do JSON.
            for marker in candidate.ranges(of: "\"\(DietFile.format)\"") {
                // A dieta começa numa chave anterior ao nome do formato; a conversa pode ter outras antes.
                for start in candidate[..<marker.lowerBound].indices where candidate[start] == "{" {
                    guard let end = endOfObject(in: candidate[...], from: start), end > marker.lowerBound else { continue }
                    let object = String(candidate[start...end])
                    if let parsed = try? JSONSerialization.jsonObject(with: Data(object.utf8)) as? [String: Any],
                        parsed["format"] as? String == DietFile.format
                    {
                        return object
                    }
                }
            }
        }
        return nil
    }

    private static func endOfObject(in text: Substring, from start: String.Index) -> String.Index? {
        var depth = 0
        var inString = false
        var escaped = false
        for index in text[start...].indices {
            let character = text[index]
            if escaped {
                escaped = false
            } else if character == "\\" {
                escaped = inString
            } else if character == "\"" {
                inString.toggle()
            } else if !inString {
                if character == "{" { depth += 1 }
                if character == "}" { depth -= 1 }
                if depth == 0 { return index }
            }
        }
        return nil
    }
}
