import DietDomain
import DietStorage
import Foundation

/// O que está escrito na tela de um alimento novo, à mão ou a partir de um código de barras.
public struct FoodForm: Equatable, Sendable {
    public enum Origin: Equatable, Sendable {
        case typed
        /// Um código que a pessoa já conferiu antes.
        case known
        case found
        /// O produto existe na base, mas sem as calorias ou sem a proteína.
        case incomplete
        case unknown, offline
    }

    public let origin: Origin
    public let code: Barcode?
    public var name: String
    public private(set) var amount = ""
    public private(set) var kcal = ""
    public private(set) var protein = ""
    /// Podem ficar em branco.
    public private(set) var carbs = ""
    public private(set) var fat = ""
    /// De onde sai a conta quando a quantidade muda. `nil` no que foi escrito à mão do começo ao fim.
    private var reference: Reference?

    private struct Reference: Equatable {
        var amount: Amount
        var kcal: Double?
        var protein: Double?
        var carbs: Double?
        var fat: Double?
    }

    public init(name: String = "") { (origin, code, self.name) = (.typed, nil, name) }

    init(offline code: Barcode) { (origin, self.code, name) = (.offline, code, "") }

    init(_ known: FoodPortion, code: Barcode) {
        (origin, self.code, name) = (.known, code, known.name)
        show(Reference(amount: known.amount, kcal: known.kcal, protein: known.proteinG, carbs: known.carbsG, fat: known.fatG))
    }

    init(_ product: Product?, code: Barcode) {
        self.code = code
        name = product?.name ?? ""
        guard let product else {
            origin = .unknown
            return
        }
        origin = product.name.isEmpty || product.kcal == nil || product.proteinG == nil ? .incomplete : .found
        show(Reference(amount: product.amount, kcal: product.kcal, protein: product.proteinG, carbs: product.carbsG, fat: product.fatG))
    }

    private mutating func show(_ reference: Reference) {
        self.reference = reference
        amount = reference.amount.text
        show(reference, times: 1)
    }

    private mutating func show(_ reference: Reference, times factor: Double?) {
        let text = { (value: Double?, decimals: Int) in
            Self.text(factor.flatMap { factor in value.map { $0 * factor } }, decimals: decimals)
        }
        kcal = text(reference.kcal, 0)
        protein = text(reference.protein, 1)
        carbs = text(reference.carbs, 1)
        fat = text(reference.fat, 1)
    }

    // MARK: O que a pessoa escreve

    /// Na mesma medida do produto, as calorias acompanham a quantidade. Em outra, não há como saber: ficam em branco.
    public mutating func write(amount text: String) {
        guard text != amount else { return }
        amount = text
        guard let reference, let base = reference.amount.quantity, base > 0 else { return }
        let new = written
        let factor = new.quantity.flatMap { $0 > 0 && new.unitMatches(reference.amount) ? $0 / base : nil }
        show(reference, times: factor)
    }

    public mutating func write(kcal text: String) {
        guard text != kcal else { return }
        kcal = text
        correctReference()
    }

    public mutating func write(protein text: String) {
        guard text != protein else { return }
        protein = text
        correctReference()
    }

    public mutating func write(carbs text: String) {
        guard text != carbs else { return }
        carbs = text
        correctReference()
    }

    public mutating func write(fat text: String) {
        guard text != fat else { return }
        fat = text
        correctReference()
    }

    /// O número corrigido vale também para as próximas quantidades.
    private mutating func correctReference() {
        guard reference != nil, written.value > 0 else { return }
        reference = Reference(
            amount: written, kcal: Self.number(kcal), protein: Self.number(protein), carbs: Self.number(carbs), fat: Self.number(fat))
    }

    // MARK: O resultado

    private var written: Amount {
        let clean = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        let written = Amount(clean.isEmpty ? "1 porção" : clean)
        return written.quantity == nil ? Amount("1 \(written.text)") : written
    }

    /// `nil` enquanto faltar o nome ou as calorias.
    public var food: FoodPortion? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let calories = Self.number(kcal), written.value > 0 else { return nil }
        return FoodPortion(
            name: clean, amount: written, kcal: calories, proteinG: Self.number(protein) ?? 0, carbsG: Self.number(carbs),
            fatG: Self.number(fat))
    }

    public var hint: String {
        switch origin {
        case .typed: "Use os números do rótulo para essa quantidade."
        case .known: "Você já conferiu este produto. Se algo mudou no rótulo, corrija aqui."
        case .found: "Confira com o rótulo antes de adicionar. Dados do Open Food Facts, uma base colaborativa."
        case .incomplete: "Faltam dados deste produto. Complete com o rótulo. Dados do Open Food Facts, uma base colaborativa."
        case .unknown: "Este produto não está na base. Preencha com o rótulo uma vez, e o app reconhece o código na próxima."
        case .offline: "Não deu para consultar o produto agora. Preencha com o rótulo, ou volte e leia o código de novo."
        }
    }

    private static func number(_ text: String) -> Double? {
        Double(text.replacing(",", with: ".").trimmingCharacters(in: .whitespaces)).flatMap { 0...10_000 ~= $0 ? $0 : nil }
    }

    /// Sem ponto de milhar, que o campo leria como vírgula.
    private static func text(_ value: Double?, decimals: Int) -> String {
        value?.formatted(
            .number.precision(.fractionLength(0...decimals)).grouping(.never).locale(Locale(identifier: "pt_BR"))) ?? ""
    }
}

extension Amount {
    /// "1 fatia" e "2 fatias" são a mesma medida.
    fileprivate func unitMatches(_ other: Amount) -> Bool {
        if case .household(let one, _) = unit, case .household(let otherOne, _) = other.unit { return one == otherOne }
        return unit == other.unit
    }
}
