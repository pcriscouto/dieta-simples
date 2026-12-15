import Foundation

/// O que já dá para mostrar de uma dieta que ainda está chegando.
public struct DietProgress: Equatable, Sendable {
    public struct Meal: Equatable, Sendable {
        public let name: String
        public let time: String
        /// `nil` enquanto o prato não chega.
        public let dish: String?
    }

    /// Alimentos lidos. Eles vêm antes dos cardápios.
    public private(set) var foods = 0
    /// O cardápio que está sendo lido.
    public private(set) var plan: String?
    public private(set) var meals: [Meal] = []

    public init() {}

    public init(_ partial: String) {
        guard let root = PartialJSON.object(in: partial) else { return }
        foods = (root["foods"] as? [Any])?.count ?? 0
        guard let last = (root["plans"] as? [[String: Any]])?.last else { return }
        plan = (last["plan"] as? [String: Any])?["name"] as? String
        meals = (last["meals"] as? [[String: Any]] ?? []).compactMap { meal in
            guard let time = meal["time"] as? String else { return nil }
            let dish = (meal["options"] as? [[String: Any]])?.first
            // Sem alimentos, o prato ainda está pela metade.
            let isRead = (dish?["items"] as? [Any])?.isEmpty == false
            return Meal(name: meal["name"] as? String ?? "Refeição", time: time, dish: isRead ? dish?["name"] as? String : nil)
        }
    }
}

/// Fecha um JSON cortado no meio, no último ponto em que ele estava inteiro.
enum PartialJSON {
    static func object(in text: String) -> [String: Any]? {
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
        guard let safe else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(bytes[..<safe.end] + safe.open.reversed())) as? [String: Any]
    }
}
