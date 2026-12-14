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
            // "1.500 ml" são mil e quinhentos; "1.5 fatia" é uma e meia.
            let isThousands = match.1.wholeMatch(of: /[1-9]\d{0,2}\.\d{3}/) != nil
            let number = isThousands ? match.1.replacing(".", with: "") : match.1.replacing(",", with: ".")
            let base = Double(number) ?? 1
            total *= base
            noun = String(match.2)
            if base > 1 { return "\(Format.number(total)) \(noun)" }
        }
        return "\(Format.number(total)) \(total > 1 ? noun.plural : noun)"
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
