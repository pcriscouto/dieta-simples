import DietDomain
import Foundation

/// Uma resposta falada que o app entende sozinho, na hora. O resto vai para o ChatGPT.
public enum VoiceReply: Equatable, Sendable {
    /// "Pode", "isso mesmo"
    case yes
    /// "Foi às 8h", em minutos desde a meia-noite.
    case time(Int)

    public init?(_ text: String) {
        let words = text.slug.split(separator: "-").map(String.init)
        guard !words.isEmpty else { return nil }
        if Self.agreements.contains(words.joined(separator: "-")) { self = .yes } else if let minutes = Self.time(text) { self = .time(minutes) } else { return nil }
    }

    /// A frase inteira precisa ser um sim: "pode trocar o café" é outra coisa.
    private static let agreements: Set<String> = [
        "pode", "sim", "isso", "isso-mesmo", "isso-ai", "e-isso", "e-isso-mesmo", "e-isso-ai", "ok", "okay", "certo", "ta-certo", "esta-certo", "confirmo",
        "confirma", "confirmar", "confirmado", "pode-sim", "sim-pode", "pode-ser", "pode-registrar", "pode-confirmar", "pode-marcar", "pode-anotar",
        "pode-salvar", "claro", "exato", "exatamente", "correto", "perfeito", "beleza", "aham", "uhum", "sim-isso", "sim-isso-mesmo", "isso-pode", "comi", "registra", "anota",
    ]

    /// O que pode vir em volta da resposta sem mudar o sentido dela.
    static let fillers: Set<String> = [
        "foi", "foram", "eram", "era", "nao", "na", "verdade", "sao", "comi", "so", "tinha", "tinham", "la", "pelas", "por", "volta", "das", "umas", "as", "a", "o", "os",
        "ah", "acho", "que", "tipo", "de", "do", "da",
    ]

    private static func time(_ text: String) -> Int? {
        let text = text.lowercased().replacing(/(\d{1,2})\s*(?:h|:|horas?\s+e)\s*(\d{2})\b/) { " \($0.1) hora \($0.2) " }.replacing(/(\d{1,2})\s*h(?:s|rs)?\b/) { " \($0.1) hora " }
        let words = text.slug.split(separator: "-").map(String.init)
        let period = words.contains("tarde") || words.contains("noite") ? 12 : 0
        let hours = ["hora", "horas"]
        guard words.contains("as") || words.contains("pelas") || words.contains("das") || words.contains(where: hours.contains) || words.contains("meio") && words.contains("dia")
        else { return nil }
        if words.contains("meio"), words.contains("dia") {
            let rest = words.filter { !fillers.contains($0) && !["meio", "dia", "ao", "e", "meia"].contains($0) }
            return rest.isEmpty ? 12 * 60 + (words.contains("meia") ? 30 : 0) : nil
        }
        var numbers: [Int] = []
        for word in words where !fillers.contains(word) && !hours.contains(word) && !["e", "manha", "tarde", "noite", "minutos", "em", "ponto"].contains(word) {
            if word == "meia", numbers.count == 1 { numbers.append(30) } else if let value = Int(word) ?? SpokenNumber.value(word).flatMap({ Int(exactly: $0) }) { numbers.append(value) } else { return nil }
        }
        guard (1...2).contains(numbers.count), (0..<24).contains(numbers[0]), numbers.count == 1 || (0..<60).contains(numbers[1]) else { return nil }
        return (numbers[0] < 12 ? numbers[0] + period : numbers[0]) * 60 + (numbers.count == 2 ? numbers[1] : 0)
    }
}

extension EatenIdea {
    /// "Três ovos", "não, foram duas fatias": a mesma comida em outra quantidade. `nil` se a frase diz mais que isso.
    public func corrected(by text: String) -> EatenIdea? {
        var value: Double?
        var rest: [String] = []
        for word in text.split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == "." }) {
            let slug = String(word).slug
            if slug.isEmpty || VoiceReply.fillers.contains(slug) { continue }
            if let number = SpokenNumber.value(slug) {
                guard value == nil else { return nil }
                value = number
            } else { rest.append(String(word).lowercased().singular.slug) }
        }
        guard let value, !rest.isEmpty else { return nil }
        let places = dish.items.indices.filter { index in
            guard case .household(let one, _) = dish.items[index].amount.unit else { return false }
            let known = (dish.items[index].name + " " + one).lowercased().split(separator: " ").map { String($0).singular.slug }
            return rest.allSatisfy(known.contains)
        }
        guard places.count == 1 else { return nil }
        var idea = self
        idea.dish.items[places[0]] = dish.items[places[0]].with(quantity: value)
        return idea
    }

    /// O que dá para responder falando: serve de exemplo e também de botão.
    public func replies(now: Int) -> [String] {
        guard !isUnsure else { return ["Isso"] }
        var replies = ["Pode"]
        let another = dish.items.lazy.compactMap { item -> String? in
            guard case .household(let one, _) = item.amount.unit, let value = item.amount.quantity, value == value.rounded(),
                let word = one.split(separator: " ").first.map(String.init), let number = SpokenNumber.text(Int(value) + 1, isFeminine: word.hasSuffix("a"))
            else { return nil }
            // "unidade média" não diz o que é; o nome diz.
            let name = word == "unidade" ? item.name.split(separator: " ").first.map { String($0).lowercased() } ?? word : word
            let count = word == "unidade" ? SpokenNumber.text(Int(value) + 1, isFeminine: name.hasSuffix("a") || name.hasSuffix("ã")) ?? number : number
            return "\(count) \(name.plural)".uppercasedFirst
        }.first
        if let another, corrected(by: another) != nil { replies.append(another) }
        if now >= 120, minutes >= now - 5 { replies.append("Foi às \(now / 60 - 1)h") }
        return replies
    }
}
