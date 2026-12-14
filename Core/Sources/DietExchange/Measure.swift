import DietDomain

/// Quantidades por extenso.
enum Measure {
    /// Medidas caseiras: "1 fatia" × 2 vira "2 fatias".
    static func serving(_ quantity: Double, _ description: String?) -> Amount {
        let clean = (description ?? "").replacing(/\s*\(.*\)/, with: "").trimmingCharacters(in: .whitespaces)
        var one = Amount(clean.isEmpty ? "1 porção" : clean)
        // Só o nome da medida: "fatia".
        if case .free(let name) = one.unit { one = Amount("1 \(name)") }
        return Amount(quantity * one.value, one.unit)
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
