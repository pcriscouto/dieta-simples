/// Onde ficam as refeições e o sol no arco do dia, de 0 (manhã) a 1 (noite).
public struct SunPath: Equatable, Sendable {
    public enum Stop: Equatable, Sendable {
        case meal(Int)
        /// Várias já resolvidas num lugar só, quando não cabem todas.
        case done(count: Int)
    }

    public struct Place: Equatable, Sendable {
        public let stop: Stop
        public let position: Double
    }

    /// Quantos pratos cabem sem se cobrir.
    public static let limit = 8
    public let places: [Place]
    /// Com muitas refeições, os pratos ficam menores.
    public let isCrowded: Bool
    private let range: ClosedRange<Double>

    public init(_ moment: Moment) {
        let meals = moment.day.meals
        let times = meals.map { Double($0.minutes) }
        let range = min(times.first.map { $0 - 15 } ?? 360, 360)...max(times.last.map { $0 + 30 } ?? 1260, 1260)
        self.range = range
        isCrowded = meals.count > 5

        var stops = meals.indices.map(Stop.meal)
        if stops.count > Self.limit {
            // As primeiras já resolvidas viram uma; se ainda sobrar, as últimas ficam de fora.
            let settled = meals.indices.prefix { $0 != moment.focus && meals[$0].state != .open }.count
            let joined = min(settled, stops.count - Self.limit + 1)
            if joined > 1 { stops.replaceSubrange(0..<joined, with: [.done(count: joined)]) }
            // A da vez sempre aparece, mesmo com muitas esquecidas antes dela.
            let turn = stops.firstIndex { $0 == moment.focus.map(Stop.meal) } ?? 0
            stops = Array(stops.dropFirst(max(turn - Self.limit + 1, 0)).prefix(Self.limit))
        }

        let anchor = stops.firstIndex { $0 == moment.focus.map(Stop.meal) } ?? stops.count - 1
        let gap = { (a: Int, b: Int) in
            if a == anchor || b == anchor { return stops.count > 5 ? 0.145 : 0.16 }
            let isSmall = { (stop: Stop) in if case .meal(let index) = stop { meals[index].state != .open } else { true } }
            return isSmall(stops[a]) && isSmall(stops[b]) ? 0.085 : 0.115
        }
        var positions = stops.enumerated().map { index, stop in
            if case .meal(let meal) = stop { Self.fraction(times[meal], in: range) } else { Double(index) }
        }
        // Os de horários próximos se afastam a partir do prato da vez e, no fim, voltam para dentro do arco.
        if !stops.isEmpty {
            for i in stops.indices.dropFirst(anchor + 1) { positions[i] = max(positions[i], positions[i - 1] + gap(i - 1, i)) }
            for i in stops.indices.prefix(anchor).reversed() { positions[i] = min(positions[i], positions[i + 1] - gap(i, i + 1)) }
            let last = stops.count - 1
            positions[last] = min(positions[last], 0.98)
            for i in stops.indices.dropLast().reversed() { positions[i] = min(positions[i], positions[i + 1] - gap(i, i + 1)) }
            positions[0] = max(positions[0], 0.02)
            for i in stops.indices.dropFirst() { positions[i] = max(positions[i], positions[i - 1] + gap(i - 1, i)) }
        }
        places = zip(stops, positions).map { Place(stop: $0, position: $1) }
    }

    public func position(at minutes: Int) -> Double { Self.fraction(Double(minutes), in: range) }

    private static func fraction(_ minutes: Double, in range: ClosedRange<Double>) -> Double {
        min(max((minutes - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }
}
