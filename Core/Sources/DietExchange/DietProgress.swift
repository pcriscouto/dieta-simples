import DietDomain
import Foundation

/// O que já dá para mostrar de uma dieta que ainda está chegando.
public struct DietProgress: Equatable, Sendable {
    public struct Meal: Equatable, Sendable {
        public let name: String
        public let time: String
        /// `nil` enquanto o prato não chega.
        public let dish: String?
    }

    public struct Plan: Equatable, Sendable {
        public let name: String?
        public let meals: [Meal]
    }

    /// Alimentos lidos. Eles vêm antes dos cardápios.
    public private(set) var foods = 0
    public private(set) var plans: [Plan] = []
    /// As refeições com o prato já inteiro.
    public var ready: Int { plans.flatMap(\.meals).count { $0.dish != nil } }

    public init() {}

    public init(_ partial: String) {
        guard let root = PartialJSON.object(in: partial) else { return }
        foods = (root["foods"] as? [Any])?.count ?? 0
        plans = (root["plans"] as? [[String: Any]] ?? []).map { plan in
            Plan(name: (plan["plan"] as? [String: Any])?["name"] as? String, meals: (plan["meals"] as? [[String: Any]] ?? []).compactMap(Self.meal))
        }
    }

    private static func meal(_ meal: [String: Any]) -> Meal? {
        guard let time = meal["time"] as? String else { return nil }
        let dish = (meal["options"] as? [[String: Any]])?.first
        // Sem alimentos, o prato ainda está pela metade.
        let isRead = (dish?["items"] as? [Any])?.isEmpty == false
        return Meal(name: meal["name"] as? String ?? "Refeição", time: time, dish: isRead ? dish?["name"] as? String : nil)
    }
}

/// Quanto falta para uma dieta que muda outra: o tamanho da nova é quase o da atual.
public struct DietPace: Sendable {
    /// Quantas refeições a dieta atual tem.
    public let meals: Int
    private let foods: Int
    /// A parte dos alimentos no total do que o ChatGPT escreve, contada em campos.
    private let foodShare: Double

    public init(_ diet: Diet) {
        let meals = diet.plans.flatMap(\.meals)
        let options = meals.flatMap(\.options)
        let names = Set(options.flatMap(\.items).map(\.name.slug))
        (self.meals, foods) = (meals.count, names.count)
        let first = Double(names.count * 8)
        foodShare = first / max(first + Double(meals.count * 5 + options.count + options.reduce(0) { $0 + $1.items.count * 3 }), 1)
    }

    /// De 0 a 1.
    public func share(of progress: DietProgress) -> Double {
        guard progress.plans.isEmpty else {
            return min(foodShare + (1 - foodShare) * Double(progress.ready) / Double(max(meals, 1)), 1)
        }
        return foodShare * min(Double(progress.foods) / Double(max(foods, 1)), 1)
    }

    /// Pelo ritmo até aqui, sempre arredondado. `nil` enquanto não há ritmo para medir.
    /// - Parameter elapsed: os segundos desde o primeiro pedaço da resposta.
    public func left(_ progress: DietProgress, elapsed: Double) -> String? {
        let share = share(of: progress)
        guard elapsed >= 3, share >= 0.04 else { return nil }
        let seconds = elapsed * (1 - share) / share
        return seconds < 12 ? "quase pronta" : seconds < 50 ? "menos de 1 min" : "cerca de \(Int((seconds / 60).rounded(.up))) min"
    }
}

/// Retoma uma dieta que a internet cortou no meio, sem pedir de novo o que já chegou.
public enum DietResumption {
    /// O que já chegou, até o último ponto em que estava inteiro. `nil` quando é melhor começar de novo.
    public static func kept(of partial: String) -> String? {
        guard DietProgress(partial).foods >= 3 else { return nil }
        return PartialJSON.cut(partial)
    }

    public static func request(after kept: String) -> String {
        "A internet caiu e a sua resposta foi cortada. O que chegou termina em:\n\n\(kept.suffix(120))\n\n"
            + "Continue exatamente daí, a partir do próximo caractere, sem repetir nada e sem nenhum texto antes."
    }

    /// Junta os dois pedaços. Se a IA recomeçou do zero, vale só a resposta nova.
    public static func join(_ kept: String, _ rest: String) -> String {
        let rest = rest.replacing(/^\s*(?:```(?:json)?\s*)?/, with: "")
        guard let first = rest.first, let last = kept.last else { return kept }
        if first == "{", rest.prefix(80).contains("\"format\"") { return rest }
        let isOpen = last == "[" || last == "{"
        if first == ",", isOpen { return kept + rest.dropFirst() }
        return kept + (!isOpen && first != "," && first != "]" && first != "}" ? "," : "") + rest
    }
}

/// Fecha um JSON cortado no meio, no último ponto em que ele estava inteiro.
enum PartialJSON {
    static func object(in text: String) -> [String: Any]? {
        guard let (bytes, open) = whole(text) else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(bytes + open.reversed())) as? [String: Any]
    }

    /// Só o começo que estava inteiro, sem fechar nada.
    static func cut(_ text: String) -> String? { whole(text).map { String(decoding: $0.bytes, as: UTF8.self) } }

    /// O trecho inteiro e o que falta fechar nele.
    private static func whole(_ text: String) -> (bytes: ArraySlice<UInt8>, open: [UInt8])? {
        let bytes = Array(text.utf8.drop { $0 != UInt8(ascii: "{") })
        var open: [UInt8] = []
        var inString = false
        var isEscaped = false
        var safe: (end: Int, open: [UInt8])?
        for (index, byte) in bytes.enumerated() {
            if inString {
                if isEscaped {
                    isEscaped = false
                } else if byte == UInt8(ascii: "\\") {
                    isEscaped = true
                } else if byte == UInt8(ascii: "\"") {
                    inString = false
                }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""): inString = true
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                open.append(byte == UInt8(ascii: "{") ? UInt8(ascii: "}") : UInt8(ascii: "]"))
                safe = (index + 1, open)
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                guard open.popLast() == byte else { return nil }
                safe = (index + 1, open)
            // Antes da vírgula, o valor está completo.
            case UInt8(ascii: ","): safe = (index, open)
            default: break
            }
            if open.isEmpty, safe != nil { break }
        }
        return safe.map { (bytes[..<$0.end], $0.open) }
    }
}
