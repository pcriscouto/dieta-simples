/// Proteína, carboidrato e gordura de um prato ou de um dia, em gramas.
public struct Macros: Equatable, Sendable {
    public private(set) var proteinG = 0.0
    public private(set) var carbsG = 0.0
    public private(set) var fatG = 0.0
    /// Alimentos sem o carboidrato ou a gordura: com eles, o total é só um mínimo.
    public private(set) var unknown: [String] = []

    private var missing: Set<Measure> = []
    public var isComplete: Bool { missing.isEmpty }
    public func isMinimum(_ measure: Measure) -> Bool { missing.contains(measure) }

    public init(_ foods: [FoodPortion] = []) {
        for food in foods {
            proteinG += food.proteinG
            carbsG += food.carbsG ?? 0
            fatG += food.fatG ?? 0
            // Água, sal e temperos não fazem falta na conta.
            if food.carbsG == nil || food.fatG == nil, food.kcal >= 5 {
                addUnknown(food.name)
                if food.carbsG == nil { missing.insert(.carbs) }
                if food.fatG == nil { missing.insert(.fat) }
            }
        }
    }

    /// Um prato de que só se sabem as calorias.
    init(unknown dish: String) {
        unknown = [dish]
        missing = [.protein, .carbs, .fat]
    }

    private mutating func addUnknown(_ name: String) { if !unknown.contains(name) { unknown.append(name) } }

    public static func + (a: Macros, b: Macros) -> Macros {
        var sum = a
        sum.proteinG += b.proteinG
        sum.carbsG += b.carbsG
        sum.fatG += b.fatG
        sum.missing.formUnion(b.missing)
        for name in b.unknown { sum.addUnknown(name) }
        return sum
    }

    /// Só a proteína quando falta saber o resto.
    public var text: String {
        let protein = "\(Format.grams(proteinG)) de proteína"
        return isComplete ? "\(protein), \(Format.grams(carbsG)) de carboidrato e \(Format.grams(fatG)) de gordura" : protein
    }
}

/// As metas do dia, em gramas. Vazia a que a dieta não permite saber.
public struct MacroGoals: Codable, Equatable, Sendable {
    public var proteinG: Double?
    public var carbsG: Double?
    public var fatG: Double?

    public init(proteinG: Double? = nil, carbsG: Double? = nil, fatG: Double? = nil) {
        (self.proteinG, self.carbsG, self.fatG) = (proteinG, carbsG, fatG)
    }

    public var text: String {
        [proteinG.map { "\(Format.grams($0)) de proteína" }, carbsG.map { "\(Format.grams($0)) de carboidrato" },
         fatG.map { "\(Format.grams($0)) de gordura" }].compactMap { $0 }.joinedInPortuguese
    }
}

extension MealOption {
    public var macros: Macros { Macros(items) }
}

extension Format {
    public static func grams(_ value: Double) -> String { "\(number(Int(value.rounded()))) g" }
}

extension Diary {
    /// Preenche o que faltar saber dos alimentos guardados, sem mudar nada do que já se sabe.
    ///
    /// - Parameters:
    ///   - fill: devolve o mesmo alimento, completo se der.
    ///   - goals: as metas declaradas de cada cardápio da dieta atual.
    public mutating func complete(goals: [DayPlan.ID: MacroGoals], _ fill: (FoodPortion) -> FoodPortion) {
        rewriteFoods { food in
            guard food.carbsG == nil || food.fatG == nil else { return food }
            let filled = fill(food)
            var food = food
            food.carbsG = food.carbsG ?? filled.carbsG
            food.fatG = food.fatG ?? filled.fatG
            return food
        }
        rewritePlans { if $0.macroGoals == nil { $0.macroGoals = goals[$0.id] } }
    }

    public var hasUnknownMacros: Bool {
        var found = false
        var copy = self
        copy.rewriteFoods { food in
            if food.carbsG == nil || food.fatG == nil { found = true }
            return food
        }
        return found
    }
}
