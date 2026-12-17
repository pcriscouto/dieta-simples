import DietDomain
import SwiftUI

extension Measure {
    /// O azul é só da água.
    var tint: Color { self == .water ? .deepWater : .leaf }
}

extension DayRecord {
    /// "pelo menos 1.200 kcal de 1.810 kcal"
    func spoken(_ measure: Measure) -> String {
        "\(isMinimum(measure) ? "pelo menos " : "")\(measure.text(value(measure)))" + (goal(measure).map { " de \(measure.text($0))" } ?? "")
    }
}
