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
}

public struct FoodPortion: Codable, Equatable, Sendable {
    public var name: String
    public var amount: String
    public var kcal: Double
    public var proteinG: Double

    public init(name: String, amount: String, kcal: Double, proteinG: Double) {
        self.name = name
        self.amount = amount
        self.kcal = kcal
        self.proteinG = proteinG
    }

    /// O número no começo de `amount`. `nil` em "a gosto".
    public var quantity: Double? {
        amount.prefixMatch(of: /\d[\d.]*(,\d+)?/).flatMap {
            Double($0.output.0.replacing(".", with: "").replacing(",", with: "."))
        }
    }

    /// A medida sem o número: "g", "fatias".
    public var unit: String {
        amount.replacing(/^\d[\d.]*(,\d+)?\s*/, with: "")
    }

    private var isWeighed: Bool { ["g", "ml", "kg", "l", "mg"].contains(unit.lowercased()) }

    /// A mesma comida em outra quantidade, com as calorias na proporção.
    public func with(quantity new: Double) -> FoodPortion {
        guard let quantity, quantity > 0, new > 0 else { return self }
        let single = quantity > 1 ? unit.singular : unit
        let name = isWeighed ? unit : new > 1 ? single.plural : single
        return FoodPortion(
            name: self.name, amount: name.isEmpty ? Format.number(new) : "\(Format.number(new)) \(name)",
            kcal: kcal * new / quantity, proteinG: proteinG * new / quantity)
    }

    /// Um toque em + ou −: de 10 em 10 gramas (5 nas porções pequenas) ou uma medida por vez (também quilo e litro), com
    /// meia no fim.
    public func stepped(up: Bool) -> FoodPortion {
        guard let quantity else { return self }
        let next: Double
        if ["g", "ml", "mg"].contains(unit.lowercased()) {
            let step: Double = quantity < 30 || (quantity == 30 && !up) ? 5 : 10
            next = up ? (quantity / step).rounded(.down) * step + step : (quantity / step).rounded(.up) * step - step
        } else {
            next = up ? quantity.rounded(.down) + 1 : quantity > 1 ? quantity.rounded(.up) - 1 : min(quantity, 0.5)
        }
        return next > 0 ? with(quantity: next) : self
    }

    /// Espaços inseparáveis mantêm a quantidade junto do alimento na quebra de linha.
    public var text: String {
        // Dietas importadas antes da correção do plural guardam "2 ovos sens cascas".
        let amount = amount.replacing(/\ sens (\w+)s\b/) { " sem \($0.1)" }
        // "3 ovos", e não "3 ovos de ovo".
        let start = String(name.slug.prefix(3))
        let same = !amount.contains(" de ") && amount.split(separator: " ").contains { $0.count > 2 && String($0).slug.hasPrefix(start) }
        return (same ? amount : "\(amount) de \(name.lowercasedFirst)").replacing(" ", with: "\u{00A0}")
    }
}
