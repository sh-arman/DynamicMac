import DropletKit
import SwiftUI

/// Places cards on three columns. A card is one to four units tall and fills the first gap it fits into. Then every
/// card grows into the free space beside and below it.
nonisolated struct WidgetGrid: Layout {
    static let columns = 3
    static let unit: CGFloat = 62

    struct Card: Equatable {
        var columns: Int
        var units: Int

        init(columns: Int, units: Int) { (self.columns, self.units) = (columns, units) }

        /// A tall card gets shorter where fewer rows fit.
        init(_ info: DropletInfo, columns: Int, rows: Int) {
            self.init(columns: columns, units: min(info.units(columns: columns), rows))
        }
    }

    struct Place: Equatable {
        var column: Int
        var row: Int
        var card: Card
    }

    var spacing: CGFloat
    /// Smaller in the drawing under Settings.
    var unit = WidgetGrid.unit

    static func places(_ cards: [Card]) -> [Place] {
        var taken: Set<SIMD2<Int>> = []
        func cells(_ place: Place) -> [SIMD2<Int>] {
            (place.row..<place.row + place.card.units).flatMap { row in
                (place.column..<place.column + place.card.columns).map { SIMD2($0, row) }
            }
        }
        var places: [Place] = []
        for card in cards {
            var place = Place(column: 0, row: 0, card: card)
            while cells(place).contains(where: taken.contains) {
                place.column += 1
                if place.column + card.columns > columns { (place.column, place.row) = (0, place.row + 1) }
            }
            taken.formUnion(cells(place))
            places.append(place)
        }
        let rows = self.rows(places)
        for index in places.indices {
            for grow in [\Card.columns, \Card.units] {
                while true {
                    var larger = places[index]
                    larger.card[keyPath: grow] += 1
                    let added = Set(cells(larger)).subtracting(cells(places[index]))
                    guard larger.column + larger.card.columns <= columns, larger.row + larger.card.units <= rows,
                        taken.isDisjoint(with: added)
                    else { break }
                    taken.formUnion(added)
                    places[index] = larger
                }
            }
        }
        return places
    }

    static func rows(_ places: [Place]) -> Int { places.map { $0.row + $0.card.units }.max() ?? 0 }

    static func height(rows: Int, spacing: CGFloat, unit: CGFloat = WidgetGrid.unit) -> CGFloat {
        CGFloat(rows) * unit + CGFloat(max(rows - 1, 0)) * spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = Self.rows(Self.places(subviews.map { $0[Size.self] }))
        return CGSize(width: proposal.width ?? 600, height: Self.height(rows: rows, spacing: spacing, unit: unit))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = (bounds.width - spacing * CGFloat(Self.columns - 1)) / CGFloat(Self.columns)
        for (subview, place) in zip(subviews, Self.places(subviews.map { $0[Size.self] })) {
            subview.place(
                at: CGPoint(
                    x: bounds.minX + CGFloat(place.column) * (column + spacing),
                    y: bounds.minY + CGFloat(place.row) * (unit + spacing)),
                proposal: ProposedViewSize(
                    width: CGFloat(place.card.columns) * (column + spacing) - spacing,
                    height: Self.height(rows: place.card.units, spacing: spacing, unit: unit)))
        }
    }

    nonisolated struct Size: LayoutValueKey {
        static let defaultValue = Card(columns: 1, units: 2)
    }
}
