import Foundation

extension String {
    /// Minúsculas, sem acento, com hífens: usado para comparar nomes.
    public var slug: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: "-")
    }

    /// Cada palavra buscada precisa começar uma palavra deste texto.
    public func matches(search: String) -> Bool {
        let own = slug.split(separator: "-")
        return search.slug.split(separator: "-").allSatisfy { word in own.contains { $0.hasPrefix(word) } }
    }

    public var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
    public var uppercasedFirst: String { prefix(1).uppercased() + dropFirst() }

    /// "o almoço", "a ceia". Pelo fim da primeira palavra, que nos nomes de refeição basta.
    public var withArticle: String {
        let first = split(separator: " ").first.map(String.init) ?? self
        return (first.hasSuffix("a") || first.hasSuffix("ção") ? "a " : "o ") + self
    }

    /// Uma medida no plural: "colher de sopa" → "colheres de sopa".
    public var plural: String {
        inflected { word in
            if word.hasSuffix("s") { return word }
            if word == "pão" { return "pães" }
            if word.hasSuffix("ão") { return word.dropLast(2) + "ões" }
            if word.hasSuffix("r") || word.hasSuffix("z") { return word + "es" }
            if word.hasSuffix("m") { return word.dropLast() + "ns" }
            if word.hasSuffix("el") { return word.dropLast(2) + "éis" }
            if word.hasSuffix("l") { return word.dropLast() + "is" }
            return word + "s"
        }
    }

    /// O caminho de volta de `plural`.
    public var singular: String {
        inflected { word in
            if !word.hasSuffix("s") || word.hasSuffix("ês") || ["pires", "lápis"].contains(word) { return word }
            for (end, single) in [("ões", "ão"), ("ães", "ão"), ("res", "r"), ("zes", "z"), ("ns", "m"), ("ais", "al"), ("éis", "el")]
            where word.hasSuffix(end) { return word.dropLast(end.count) + single }
            return String(word.dropLast())
        }
    }

    /// Flexiona até a primeira preposição.
    private func inflected(_ change: (String) -> String) -> String {
        var stopped = false
        return split(separator: " ").map { word in
            if ["de", "do", "da", "com", "sem", "em", "para"].contains(word) || word.hasPrefix("(") { stopped = true }
            return stopped ? String(word) : change(String(word))
        }.joined(separator: " ")
    }
}

extension [String] {
    public var joinedInPortuguese: String {
        guard let last, count > 1 else { return first ?? "" }
        return dropLast().joined(separator: ", ") + " e " + last
    }
}

extension Int {
    /// "1 refeição", "5 refeições".
    public func counted(_ one: String, _ many: String) -> String { "\(Format.number(self)) \(self == 1 ? one : many)" }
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

    /// A hora como se fala e se escreve no dia a dia: "7h", "19h30", "7h05".
    public static func time(_ minutes: Int) -> String {
        let rest = minutes % 60
        return "\(minutes / 60)h" + (rest == 0 ? "" : rest < 10 ? "0\(rest)" : "\(rest)")
    }

    /// A hora dos arquivos e do que vai para o ChatGPT: "07:00", "19:30".
    public static func hhmm(_ minutes: Int) -> String {
        let pad = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        return "\(pad(minutes / 60)):\(pad(minutes % 60))"
    }

    /// Os dias de uma refeição, dentro dos do cardápio: `nil` quando ela vale em todos. "menos ter", "só seg e qua".
    public static func mealDays(_ days: Set<Weekday>, among planDays: [Weekday]) -> String? {
        let on = planDays.filter(days.contains)
        let off = planDays.filter { !days.contains($0) }
        guard !off.isEmpty else { return nil }
        if on.isEmpty { return "nenhum dia" }
        let short = { (list: [Weekday]) in list.map { $0.shortName.lowercased() }.joinedInPortuguese }
        return off.count < on.count ? "menos \(short(off))" : "só \(short(on))"
    }

    public static func days(_ days: [Weekday]) -> String {
        switch days.count {
        case 0: "sem dia fixo"
        case 7: "todos os dias"
        default: days.map { $0.name.lowercased() }.joinedInPortuguese
        }
    }
}
