import DietDomain

/// Quantidades por extenso.
enum Measure {
    /// Medidas caseiras: "1 fatia" × 2 vira "2 fatias".
    static func serving(_ quantity: Double, _ description: String?) -> String {
        let clean = (description ?? "").replacing(/\s*\(.*\)/, with: "").trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return "\(Format.number(quantity)) \(quantity > 1 ? "porções" : "porção")" }
        var total = quantity
        var noun = clean
        if let match = clean.firstMatch(of: /^(\d+(?:[.,]\d+)?)\s+(.+)$/) {
            let base = Double(match.1.replacing(",", with: ".")) ?? 1
            total *= base
            noun = String(match.2)
            if base > 1 { return "\(Format.number(total)) \(noun)" }
        }
        return "\(Format.number(total)) \(total > 1 ? plural(noun) : noun)"
    }

    /// Flexiona até a primeira preposição: "colher de sopa" → "colheres de sopa".
    static func plural(_ text: String) -> String {
        var stopped = false
        return text.split(separator: " ").map { word in
            if ["de", "do", "da", "com", "em"].contains(word) { stopped = true }
            if stopped || word.hasSuffix("s") { return String(word) }
            if word == "pão" { return "pães" }
            if word.hasSuffix("ão") { return word.dropLast(2) + "ões" }
            if word.hasSuffix("r") || word.hasSuffix("z") { return word + "es" }
            if word.hasSuffix("m") { return word.dropLast() + "ns" }
            if word.hasSuffix("l") { return word.dropLast() + "is" }
            return word + "s"
        }.joined(separator: " ")
    }

    static func dose(_ dose: Double, _ unit: String) -> String {
        let many = dose > 1
        let name =
            switch unit {
            case "unit": many ? "unidades" : "unidade"
            case "capsule": many ? "cápsulas" : "cápsula"
            case "tablet": many ? "comprimidos" : "comprimido"
            case "scoop": many ? "medidas" : "medida"
            case "drop": many ? "gotas" : "gota"
            case "iu": "UI"
            default: unit
            }
        return "\(Format.number(dose)) \(name)"
    }
}
