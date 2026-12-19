import DietDomain
import SwiftUI

/// Proteína, carboidrato e gordura lado a lado. Só a proteína quando falta saber o resto.
struct MacroRow: View {
    let macros: Macros

    private var values: [(name: String, grams: Double, color: Color)] {
        [("proteína", macros.proteinG, .protein)] + (macros.isComplete ? [("carboidrato", macros.carbsG, .carbs), ("gordura", macros.fatG, .fat)] : [])
    }

    var body: some View {
        // Com letra muito grande, as três não cabem numa linha.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 22) { ForEach(values, id: \.name) { column($0.name, $0.grams, $0.color) } }
            VStack(alignment: .leading, spacing: 4) { ForEach(values, id: \.name) { column($0.name, $0.grams, $0.color) } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(macros.text)
    }

    private func column(_ name: String, _ grams: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Format.grams(grams)).display(.subheadline).foregroundStyle(color)
            Text(name).font(.footnote).foregroundStyle(.muted)
        }
        .fixedSize()
    }
}
