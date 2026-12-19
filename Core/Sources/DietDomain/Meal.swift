import Foundation

public enum MealType: String, Codable, Sendable, CaseIterable {
    case breakfast, morningSnack, lunch, afternoonSnack, dinner, eveningSnack, custom

    public var title: String {
        switch self {
        case .breakfast: "Café da manhã"
        case .morningSnack: "Lanche da manhã"
        case .lunch: "Almoço"
        case .afternoonSnack: "Lanche da tarde"
        case .dinner: "Jantar"
        case .eveningSnack: "Ceia"
        case .custom: "Refeição"
        }
    }

    /// Para situar uma vitamina quando o cardápio do dia não tem essa refeição.
    var usualMinutes: Int {
        switch self {
        case .breakfast: 8 * 60
        case .morningSnack: 10 * 60
        case .lunch, .custom: 12 * 60 + 30
        case .afternoonSnack: 16 * 60
        case .dinner: 19 * 60 + 30
        case .eveningSnack: 22 * 60
        }
    }
}

public struct Meal: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var type: MealType
    public var name: String
    /// Minutos desde a meia-noite, hora local.
    public var minutes: Int
    public var days: Set<Weekday>
    /// Nunca vazia. A primeira é a padrão da dieta.
    public let options: [MealOption]
    /// A opção escolhida no Cardápio, sempre uma posição válida de `options`.
    public private(set) var preferredIndex = 0

    public init(
        id: String, type: MealType, name: String, minutes: Int, days: Set<Weekday> = .everyDay, options: [MealOption],
        preferredIndex: Int = 0
    ) {
        precondition(!options.isEmpty, "Refeição sem opções")
        self.id = id
        self.type = type
        self.name = name
        self.minutes = minutes
        self.days = days
        self.options = options
        prefer(preferredIndex)
    }

    /// A mesma refeição com outros pratos.
    func with(options: [MealOption], preferredIndex: Int) -> Meal {
        Meal(id: id, type: type, name: name, minutes: minutes, days: days, options: options, preferredIndex: preferredIndex)
    }

    mutating func prefer(_ index: Int) {
        if options.indices.contains(index) { preferredIndex = index }
    }
}

/// Um prato: o que aparece na foto.
public struct MealOption: Codable, Equatable, Sendable {
    public var name: String
    public var items: [FoodPortion]
    /// Link `https` da foto, quando a dieta traz um.
    public var imageURL: URL?

    public init(name: String, items: [FoodPortion], imageURL: URL? = nil) {
        self.name = name
        self.items = items
        self.imageURL = imageURL
    }

    /// Identifica o prato entre cardápios e entre dietas: a foto acompanha o nome.
    public var slug: String { name.slug }

    /// Arredondado à dezena: é uma estimativa, não uma medição.
    public var kcal: Int { Int((items.reduce(0) { $0 + $1.kcal } / 10).rounded()) * 10 }
    public var proteinG: Int { Int(items.reduce(0) { $0 + $1.proteinG }.rounded()) }

    /// "150 g de arroz, 100 g de feijão e 1 banana"
    public var summary: String { items.map(\.text).joinedInPortuguese }

    /// O mesmo prato em outra porção: as quantidades e os números acompanham. Sem quantidade ("a gosto"), a medida fica
    /// e só os números mudam.
    public func portioned(_ factor: Double) -> MealOption {
        guard factor > 0, factor != 1 else { return self }
        let scaled = items.map { item in
            item.amount.quantity.map { item.with(quantity: $0 * factor) } ?? FoodPortion(
                name: item.name, amount: item.amount, kcal: item.kcal * factor, proteinG: item.proteinG * factor,
                carbsG: item.carbsG.map { $0 * factor }, fatG: item.fatG.map { $0 * factor })
        }
        return MealOption(name: name, items: scaled, imageURL: imageURL)
    }
}

public struct FoodPortion: Codable, Equatable, Sendable {
    public var name: String
    public var amount: Amount
    public var kcal: Double
    public var proteinG: Double
    /// `nil` quando não se sabe: nos arquivos antigos e em alimentos criados sem esse número.
    public var carbsG: Double?
    public var fatG: Double?

    public init(name: String, amount: Amount, kcal: Double, proteinG: Double, carbsG: Double? = nil, fatG: Double? = nil) {
        self.name = name
        self.amount = amount
        self.kcal = kcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
    }

    /// A mesma comida em outra quantidade, com as calorias na proporção.
    public func with(quantity new: Double) -> FoodPortion {
        guard let quantity = amount.quantity, quantity > 0, new > 0 else { return self }
        return FoodPortion(
            name: name, amount: Amount(new, amount.unit), kcal: kcal * new / quantity, proteinG: proteinG * new / quantity,
            carbsG: carbsG.map { $0 * new / quantity }, fatG: fatG.map { $0 * new / quantity })
    }

    public func stepped(up: Bool) -> FoodPortion { with(quantity: amount.stepped(up: up)) }

    /// A medida já diz o alimento: "3 ovos", e não "3 ovos de ovo".
    private var isNamedByAmount: Bool {
        let start = String(name.slug.prefix(3))
        let amount = amount.text
        return !amount.contains(" de ") && amount.split(separator: " ").contains { $0.count > 2 && String($0).slug.hasPrefix(start) }
    }

    /// Espaços inseparáveis mantêm a quantidade junto do alimento na quebra de linha.
    public var text: String {
        (isNamedByAmount ? amount.text : "\(amount.text) de \(name.lowercasedFirst)").replacing(" ", with: "\u{00A0}")
    }

    /// Em duas partes, para uma lista: "150 g" e "arroz", "3" e "ovos".
    public var line: (amount: String, food: String) {
        if isNamedByAmount, let quantity = amount.quantity { return (Format.number(quantity), amount.unitText) }
        return (amount.text, name.lowercasedFirst)
    }
}
