import SwiftUI

/// Fills rows of three columns from left to right. A row that is not full stretches to the edge.
nonisolated struct WidgetGrid: Layout {
    static let columns = 3
    var spacing: CGFloat
    var rowHeight: CGFloat

    /// The items of each row, for items that span `spans` columns.
    static func rows(_ spans: [Int]) -> [Range<Int>] {
        var rows: [Range<Int>] = []
        var (start, used) = (0, 0)
        for (index, span) in spans.enumerated() {
            if used + span > columns {
                rows.append(start..<index)
                (start, used) = (index, 0)
            }
            used += span
        }
        return spans.isEmpty ? [] : rows + [start..<spans.count]
    }

    static func height(rows: Int, rowHeight: CGFloat, spacing: CGFloat) -> CGFloat {
        CGFloat(rows) * rowHeight + CGFloat(max(rows - 1, 0)) * spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = Self.rows(subviews.map { $0[Span.self] }).count
        return CGSize(
            width: proposal.width ?? 600, height: Self.height(rows: rows, rowHeight: rowHeight, spacing: spacing))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let spans = subviews.map { $0[Span.self] }
        for (row, items) in Self.rows(spans).enumerated() {
            let total = spans[items].reduce(0, +)
            let unit = (bounds.width - spacing * CGFloat(items.count - 1)) / CGFloat(total)
            var x = bounds.minX
            for index in items {
                let width = unit * CGFloat(spans[index])
                subviews[index].place(
                    at: CGPoint(x: x, y: bounds.minY + CGFloat(row) * (rowHeight + spacing)),
                    proposal: ProposedViewSize(width: width, height: rowHeight))
                x += width + spacing
            }
        }
    }

    nonisolated struct Span: LayoutValueKey {
        static let defaultValue = 1
    }
}
