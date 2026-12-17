import DietDomain

extension Meal {
    /// O ícone do momento da refeição (SF Symbols), para quando o prato não tem foto.
    var symbol: String {
        switch type {
        case .breakfast: "cup.and.saucer"
        case .lunch: "fork.knife"
        case .morningSnack, .afternoonSnack: "carrot"
        case .dinner, .eveningSnack: "moon"
        case .custom where name.localizedCaseInsensitiveContains("sobremesa"): "birthday.cake"
        case .custom: MealSymbol.at(minutes)
        }
    }
}

enum MealSymbol {
    /// O da hora, quando só se sabe dela.
    static func at(_ minutes: Int) -> String {
        switch minutes / 60 {
        case ..<11: "cup.and.saucer"
        case ..<15: "fork.knife"
        case ..<18: "carrot"
        default: "moon"
        }
    }
}
