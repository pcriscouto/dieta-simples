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
        id: String, type: MealType, name: String, minutes: Int, days: Set<Weekday> = .everyDay, options: [MealOption]
    ) {
        precondition(!options.isEmpty, "Refeição sem opções")
        self.id = id
        self.type = type
        self.name = name
        self.minutes = minutes
        self.days = days
        self.options = options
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

    /// Espaços inseparáveis mantêm a quantidade junto do alimento na quebra de linha.
    public var text: String {
        // "3 ovos", e não "3 ovos de ovo".
        let noun = amount.split(separator: " ").last.map { String($0).slug } ?? ""
        let same = noun.count > 2 && noun.hasPrefix(String(name.slug.prefix(3))) && !amount.contains(" de ")
        return (same ? amount : "\(amount) de \(name.lowercasedFirst)").replacing(" ", with: "\u{00A0}")
    }
}
