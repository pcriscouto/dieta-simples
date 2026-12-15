/// O código de barras de um produto, em 13 números ou, nas embalagens pequenas, em 8.
public struct Barcode: Hashable, Sendable {
    public let digits: String

    /// `nil` quando a quantidade de números ou o último deles, que confere os outros, não bate.
    public init?(_ text: String) {
        let digits = text.filter { !$0.isWhitespace && $0 != "-" }
        guard digits.allSatisfy({ "0"..."9" ~= $0 }), [8, 12, 13].contains(digits.count) else { return nil }
        // A partir do último, os pesos alternam entre 1 e 3.
        let sum = digits.reversed().enumerated().reduce(0) { $0 + $1.element.wholeNumberValue! * ($1.offset.isMultiple(of: 2) ? 1 : 3) }
        guard sum > 0, sum.isMultiple(of: 10) else { return nil }
        // O de 12, dos Estados Unidos, é o de 13 sem o zero da frente.
        self.digits = digits.count == 12 ? "0" + digits : digits
    }
}

/// Um alimento que a pessoa criou, com os números que ela conferiu.
public struct CreatedFood: Codable, Equatable, Sendable {
    public var food: FoodPortion
    /// Os números do código de barras. `nil` quando foi criado à mão.
    public var code: String?
}

/// O que uma base de produtos sabe sobre um código. Pode faltar parte dos números.
public struct Product: Equatable, Sendable {
    public var name: String
    public var amount: Amount
    public var kcal: Double?
    public var proteinG: Double?
    public var carbsG: Double?
    public var fatG: Double?

    public init(name: String, amount: Amount, kcal: Double?, proteinG: Double?, carbsG: Double? = nil, fatG: Double? = nil) {
        (self.name, self.amount, self.kcal) = (name, amount, kcal)
        (self.proteinG, self.carbsG, self.fatG) = (proteinG, carbsG, fatG)
    }
}
