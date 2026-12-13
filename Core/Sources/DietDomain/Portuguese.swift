import Foundation

extension String {
    /// Minúsculas, sem acento, com hífens: usado para comparar nomes.
    public var slug: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: "-")
    }

    public var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

extension [String] {
    public var joinedInPortuguese: String {
        guard let last, count > 1 else { return first ?? "" }
        return dropLast().joined(separator: ", ") + " e " + last
    }
}

public enum Format {
    private static let locale = Locale(identifier: "pt_BR")

    public static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }
    public static func number(_ value: Int) -> String { value.formatted(.number.locale(locale)) }

    public static func liters(_ ml: Int) -> String { number(Double(ml) / 1000) + " L" }

    /// "3 L" ou, quando variam, "3 a 3,5 L".
    public static func liters(_ amounts: [Int]) -> String {
        guard let low = amounts.min(), let high = amounts.max() else { return "" }
        return low == high ? liters(low) : "\(number(Double(low) / 1000)) a \(liters(high))"
    }

    public static func time(_ minutes: Int) -> String {
        let pad = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        return "\(pad(minutes / 60)):\(pad(minutes % 60))"
    }

    public static func days(_ days: [Weekday]) -> String {
        switch days.count {
        case 0: "sem dia fixo"
        case 7: "todos os dias"
        default: days.map { $0.name.lowercased() }.joinedInPortuguese
        }
    }
}
