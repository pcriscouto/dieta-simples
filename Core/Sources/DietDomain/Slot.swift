/// Um lugar no dia: uma refeição ou uma dose. É igual nos vários cardápios e nas várias dietas.
public protocol Slot: Codable, Hashable, Sendable {
    /// Identifica o lugar dentro de um dia.
    var text: String { get }
    /// A partir de 2 quando o dia tem mais de um lugar igual.
    var turn: Int { get set }
    /// O horário de costume, para marcas que não guardaram o horário.
    var usualMinutes: Int? { get }
}

extension Slot {
    fileprivate var ending: String { turn > 1 ? "-\(turn)" : "" }
}

public struct MealSlot: Slot {
    public var type: MealType
    /// `slug` do nome, só em `custom`: nas outras, o tipo basta.
    public var name: String?
    public var turn: Int

    public init(type: MealType, name: String? = nil, turn: Int = 1) {
        self.type = type
        self.name = name
        self.turn = turn
    }

    init(_ meal: Meal) { self.init(type: meal.type, name: meal.type == .custom ? meal.name.slug : nil) }

    /// "lunch", "lunch-2", "custom-lanche"
    public var text: String { type.rawValue + (name.map { "-" + $0 } ?? "") + ending }
    public var usualMinutes: Int? { type == .custom ? nil : type.usualMinutes }
}

public struct DoseSlot: Slot {
    /// `slug` da vitamina.
    public var vitamin: String
    /// `nil` longe de qualquer refeição.
    public var meal: MealSlot?
    public var turn: Int

    public init(vitamin: String, meal: MealSlot?, turn: Int = 1) {
        self.vitamin = vitamin
        self.meal = meal
        self.turn = turn
    }

    /// "omega-3/lunch"
    public var text: String { "\(vitamin)/\(meal?.text ?? "solta")\(ending)" }
    public var usualMinutes: Int? { meal?.usualMinutes }
}

/// Um lugar no horário que ele tinha quando foi marcado. Com o horário, a marca continua valendo se o cardápio mudar.
public struct Planned<Place: Slot>: Codable, Hashable, Sendable {
    public var slot: Place
    /// As marcas mais antigas não têm.
    public var minutes: Int?

    public init(_ slot: Place, at minutes: Int?) {
        self.slot = slot
        self.minutes = minutes
    }
}

/// Numera os lugares iguais de um dia.
struct UniqueSlots {
    private var used = Set<String>()

    mutating func next<Place: Slot>(_ slot: Place) -> Place {
        var slot = slot
        while !used.insert(slot.text).inserted { slot.turn += 1 }
        return slot
    }
}
