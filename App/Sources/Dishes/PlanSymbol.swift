import DietDomain

extension DayPlan {
    /// O ícone do tipo de dia (SF Symbols).
    var symbol: String {
        switch kind {
        case .rest: "moon"
        case .morning: "sunrise"
        case .afternoon: "sun.max"
        case .evening: "moon.stars"
        case .training: "dumbbell"
        case .other: "fork.knife"
        }
    }
}
