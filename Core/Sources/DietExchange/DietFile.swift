import DietDomain

/// O formato `liferoutine.diet` como ele vem, só com os campos que o app usa.
struct DietFile: Decodable {
    static let format = "liferoutine.diet"
    static let versions = 1...4

    struct Food: Decodable {
        var key: String
        var name: String
        var basis: String
        var kcal: Double
        var proteinG: Double
        var carbsG: Double?
        var fatG: Double?
        var servingDescription: String?
        var servingSize: Double?
    }
    struct Item: Decodable {
        var food: String
        var quantity: Double
        var unit: String
    }
    struct Option: Decodable {
        var name: String
        var items: [Item]
        var image: String?
    }
    struct Meal: Decodable {
        var key: String
        var type: String
        var name: String?
        var time: String
        var days: Days
        var options: [Option]
    }
    struct Schedule: Decodable {
        var time: String
        var days: Days
    }
    struct Supplement: Decodable {
        var name: String
        var dose: Double
        var doseUnit: String
        var schedules: [Schedule]
    }
    struct PlanInfo: Decodable { var name: String }
    struct Targets: Decodable {
        var kcal: Double?
        var proteinG: Double?
        var carbsG: Double?
        var fatG: Double?
    }
    struct Hydration: Decodable { var dailyMl: Int }
    struct Body: Decodable {
        var plan: PlanInfo?
        var days: Days?
        var targets: Targets?
        var hydration: Hydration?
        var meals: [Meal]?
        var supplements: [Supplement]?
    }

    /// "daily" ou dias ISO (1 = segunda … 7 = domingo).
    enum Days: Decodable {
        case daily
        case list([Int])

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self), text == "daily" {
                self = .daily
                return
            }
            let days = try container.decode([Int].self)
            guard days.allSatisfy({ (1...7).contains($0) }) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Dia fora de 1 a 7")
            }
            self = .list(days)
        }

        var weekdays: Set<Weekday> {
            switch self {
            case .daily: .everyDay
            case .list(let days): Set(days.compactMap { Weekday(rawValue: $0 - 1) })
            }
        }
    }

    var version: Int
    var foods: [Food]?
    var plans: [Body]?
    var body: Body

    enum CodingKeys: CodingKey { case version, foods, plans }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        foods = try container.decodeIfPresent([Food].self, forKey: .foods)
        plans = try container.decodeIfPresent([Body].self, forKey: .plans)
        body = try Body(from: decoder)
    }
}
