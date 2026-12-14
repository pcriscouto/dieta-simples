import SwiftUI

/// Uma fileira que continua na linha de baixo quando falta largura. Com `columns`, todos têm a mesma largura.
struct FlowLayout: Layout {
    var alignment = HorizontalAlignment.leading
    var spacing: CGFloat = 8
    var columns: Int?

    private struct Row {
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        let column = columns.map { (width - spacing * CGFloat($0 - 1)) / CGFloat($0) }.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        for view in subviews {
            let ideal = view.sizeThatFits(.unspecified)
            let limit = column ?? (ideal.width > width ? width : nil)
            var size = limit.map { view.sizeThatFits(ProposedViewSize(width: $0, height: nil)) } ?? ideal
            if let column { size.width = column }
            if !rows[rows.count - 1].sizes.isEmpty, rows[rows.count - 1].width + spacing + size.width > width + 0.5 {
                rows.append(Row())
            }
            rows[rows.count - 1].width += size.width + (rows[rows.count - 1].sizes.isEmpty ? 0 : spacing)
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
            rows[rows.count - 1].sizes.append(size)
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(subviews, width: proposal.width ?? .infinity)
        return CGSize(
            width: proposal.width ?? rows.map(\.width).max() ?? 0,
            height: rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(rows.count - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var views = subviews.makeIterator()
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = alignment == .center ? bounds.midX - row.width / 2 : bounds.minX
            for size in row.sizes {
                views.next()?.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }
}
