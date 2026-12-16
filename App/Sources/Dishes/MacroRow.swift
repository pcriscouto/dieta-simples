import DietDomain
import SwiftUI

/// Proteína, carboidrato e gordura lado a lado. Só a proteína quando falta saber o resto.
struct MacroRow: View {
    let macros: Macros

    private var values: [(name: String, grams: Double)] {
        [("proteína", macros.proteinG)] + (macros.isComplete ? [("carboidrato", macros.carbsG), ("gordura", macros.fatG)] : [])
    }

    var body: some View {
        // Com letra muito grande, as três não cabem numa linha.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 22) { ForEach(values, id: \.name) { column($0.name, $0.grams) } }
            VStack(alignment: .leading, spacing: 4) { ForEach(values, id: \.name) { column($0.name, $0.grams) } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(macros.text)
    }

    private func column(_ name: String, _ grams: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Format.grams(grams)).display(.subheadline).foregroundStyle(.ink)
            Text(name).font(.footnote).foregroundStyle(.muted)
        }
        .fixedSize()
    }
}
