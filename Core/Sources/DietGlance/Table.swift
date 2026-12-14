/// Os pratos do dia em fila. Com mais de cinco, os resolvidos viram uma pilha e os últimos, um número.
public struct Table: Equatable, Sendable {
    /// Quantas refeições estão na pilha; 0 sem ela.
    public let stacked: Int
    /// Posições em `Glance.Day.meals`.
    public let meals: [Int]
    /// Quantas ficaram de fora.
    public let more: Int

    init(stacked: Int, meals: [Int], more: Int) { (self.stacked, self.meals, self.more) = (stacked, meals, more) }

    public init(_ moment: Moment) {
        let all = moment.day.meals.indices
        let settled = all.filter { $0 != moment.focus && moment.day.meals[$0].state != .open }
        guard all.count > 5 else {
            (stacked, meals, more) = (0, Array(all), 0)
            return
        }
        let hasStack = settled.count > 1
        let left = hasStack ? all.filter { !settled.contains($0) } : Array(all)
        var shown = Array(left.prefix(hasStack ? 4 : 5))
        // A da vez sempre aparece, mesmo com várias esquecidas antes dela.
        if let focus = moment.focus, !shown.contains(focus) { shown[shown.count - 1] = focus }
        stacked = hasStack ? settled.count : 0
        meals = shown
        more = left.count - shown.count
    }
}
