import Foundation

/// Uma quantidade de alimento: "150 g", "2 fatias". O texto só aparece na hora de mostrar.
public struct Amount: Equatable, Sendable {
    public enum Unit: Codable, Equatable, Sendable {
        case grams, milliliters, milligrams
        /// "fatia" e "fatias"; em quilos e litros, as duas são iguais.
        case household(one: String, many: String)
        /// Sem número: "a gosto".
        case free(String)
    }

    public var value: Double
    public var unit: Unit

    public init(_ value: Double, _ unit: Unit) {
        self.value = value
        self.unit = unit
    }

    /// Lê o que alguém escreveu: "2 fatias", "1,5 l", "1/2 xícara". Sem número no começo, vira texto livre.
    public init(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = text.wholeMatch(of: /(?:(\d+)\s+)?(\d+)\/(\d+)\s*(.*)/), let top = Double(match.2),
            let bottom = Double(match.3), bottom > 0
        {
            self.init((match.1.flatMap { Double($0) } ?? 0) + top / bottom, word: String(match.4))
        } else if let match = text.wholeMatch(of: /(\d[\d.]*(?:,\d+)?)\s*(.*)/), !match.2.hasPrefix("/"), let value = Self.number(match.1)
        {
            self.init(value, word: String(match.2))
        } else {
            self.init(1, .free(text))
        }
    }

    private init(_ value: Double, word: String) {
        let unit: Unit =
            switch word.lowercased() {
            case "g": .grams
            case "ml": .milliliters
            case "mg": .milligrams
            case "kg", "l": .household(one: word, many: word)
            // "1,5 pote" também é plural.
            case _ where value > 1 && word != word.singular: .household(one: word.singular, many: word)
            default: .household(one: word, many: word.plural)
            }
        self.init(value, unit)
    }

    /// "1.500" são mil e quinhentos; "1.5" e "1,5" são um e meio.
    private static func number(_ text: Substring) -> Double? {
        let isThousands = text.contains(",") || text.wholeMatch(of: /[1-9]\d{0,2}(?:\.\d{3})+/) != nil
        return Double((isThousands ? text.filter { $0 != "." } : String(text)).replacing(",", with: "."))
    }

    /// `nil` em "a gosto".
    public var quantity: Double? {
        if case .free = unit { nil } else { value }
    }

    /// A mesma medida com outro número.
    public func with(value: Double) -> Amount { Amount(value, unit) }

    /// A medida sem o número: "g", "fatias".
    public var unitText: String {
        switch unit {
        case .grams: "g"
        case .milliliters: "ml"
        case .milligrams: "mg"
        case .household(let one, let many): value > 1 ? many : one
        case .free(let text): text
        }
    }

    public var text: String {
        guard let quantity else { return unitText }
        return unitText.isEmpty ? Format.number(quantity) : "\(Format.number(quantity)) \(unitText)"
    }

    /// Um toque em + ou −: de 10 em 10 gramas (5 nas porções pequenas) ou uma medida por vez (também quilo e litro), com
    /// meia no fim.
    func stepped(up: Bool) -> Double {
        switch unit {
        case .grams, .milliliters, .milligrams:
            let step: Double = value < 30 || (value == 30 && !up) ? 5 : 10
            return up ? (value / step).rounded(.down) * step + step : (value / step).rounded(.up) * step - step
        case .household, .free:
            return up ? value.rounded(.down) + 1 : value > 1 ? value.rounded(.up) - 1 : min(value, 0.5)
        }
    }
}

extension Amount: Codable {
    private enum CodingKeys: CodingKey { case value, unit }

    /// Até a versão 2 do arquivo, a quantidade era um texto.
    public init(from decoder: any Decoder) throws {
        if let text = try? decoder.singleValueContainer().decode(String.self) {
            self.init(saved: text)
        } else {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            self.init(try values.decode(Double.self, forKey: .value), try values.decode(Unit.self, forKey: .unit))
        }
    }

    /// Só vira número o que continua escrito igual, fora espaços e pontuação: "1 1/2 xícara" fica como está.
    private init(saved: String) {
        // Dietas importadas antes da correção do plural guardam "2 ovos sens cascas".
        let saved = saved.replacing(/\ sens (\w+)s\b/) { " sem \($0.1)" }
        let plain = { (text: String) in text.lowercased().filter { !$0.isWhitespace && $0 != "." && $0 != "," } }
        let read = Amount(saved)
        var written = [read.text]
        if case .household(let one, _) = read.unit { written.append("\(Format.number(read.value)) \(one)") }
        self = written.map(plain).contains(plain(saved)) ? read : Amount(1, .free(saved))
    }
}
