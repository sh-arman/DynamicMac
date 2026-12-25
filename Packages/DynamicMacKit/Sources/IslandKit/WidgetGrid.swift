import DesignSystem
import DropletKit
import SwiftUI

/// Places cards on three columns. A card takes the first gap it fits into. Then every card grows into the free space
/// beside and below it. A row has two units, so a card can be half a row taller or lower than another one.
nonisolated struct WidgetGrid: Layout {
    static let columns = 3
    static let row: CGFloat = 62

    struct Card: Equatable {
        var columns: Int
        var units: Int

        init(columns: Int, units: Int) { (self.columns, self.units) = (columns, units) }

        /// A tall card gets shorter where fewer rows fit.
        init(_ info: DropletInfo, columns: Int, rows: Int) {
            self.init(columns: columns, units: min(info.units(columns: columns), 2 * rows))
        }

        /// It shows all it has, so the space above is better used by the cards there.
        var isFlat: Bool { columns > 1 && units < 4 }
    }

    struct Place: Equatable {
        var column: Int
        /// In units, from the top.
        var row: Int
        var card: Card
    }

    var spacing: CGFloat
    /// Smaller in the drawing under Settings.
    var row = WidgetGrid.row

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
        let units = self.units(places)
        for index in places.indices.sorted(by: { places[$0].row > places[$1].row })
        where places[index].card.isFlat && places[index].row > 0 {
            while true {
                var lower = places[index]
                lower.row += 1
                let own = Set(cells(places[index]))
                guard lower.row + lower.card.units <= units,
                    taken.subtracting(own).isDisjoint(with: cells(lower))
                else { break }
                taken = taken.subtracting(own).union(cells(lower))
                places[index] = lower
            }
        }
        for index in places.indices {
            for grow in [\Card.columns, \Card.units] {
                while true {
                    var larger = places[index]
                    larger.card[keyPath: grow] += 1
                    let added = Set(cells(larger)).subtracting(cells(places[index]))
                    guard larger.column + larger.card.columns <= columns, larger.row + larger.card.units <= units,
                        taken.isDisjoint(with: added)
                    else { break }
                    taken.formUnion(added)
                    places[index] = larger
                }
            }
        }
        return places
    }

    static func units(_ places: [Place]) -> Int { places.map { $0.row + $0.card.units }.max() ?? 0 }

    static func height(units: Int, spacing: CGFloat, row: CGFloat = WidgetGrid.row) -> CGFloat {
        max(CGFloat(units) * (row + spacing) / 2 - spacing, 0)
    }

    /// The places stay until a card changes. SwiftUI asks for them again whenever a number in a card does.
    struct Cache {
        private var cards: [Card] = []
        private(set) var places: [Place] = []

        mutating func update(_ new: [Card]) {
            guard new != cards else { return }
            (cards, places) = (new, WidgetGrid.places(new))
        }
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        cache.update(subviews.map { $0[Size.self] })
        return CGSize(
            width: proposal.width ?? 600,
            height: Self.height(units: Self.units(cache.places), spacing: spacing, row: row))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        cache.update(subviews.map { $0[Size.self] })
        let column = (bounds.width - spacing * CGFloat(Self.columns - 1)) / CGFloat(Self.columns)
        for (subview, place) in zip(subviews, cache.places) {
            subview.place(
                at: CGPoint(
                    x: bounds.minX + CGFloat(place.column) * (column + spacing),
                    y: bounds.minY + CGFloat(place.row) * (row + spacing) / 2),
                proposal: ProposedViewSize(
                    width: CGFloat(place.card.columns) * (column + spacing) - spacing,
                    height: Self.height(units: place.card.units, spacing: spacing, row: row)))
        }
    }

    nonisolated struct Size: LayoutValueKey {
        static let defaultValue = Card(columns: 1, units: 4)
    }
}

/// The cards of the user, in the island and on the dashboard.
public struct CardGrid: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let registry: DropletRegistry
    private let rows: Int
    private let spacing: CGFloat

    public init(registry: DropletRegistry, rows: Int, spacing: CGFloat) {
        (self.registry, self.rows, self.spacing) = (registry, rows, spacing)
    }

    public var body: some View {
        WidgetGrid(spacing: spacing) {
            ForEach(registry.cards, id: \.info.id) { droplet in
                droplet.makeView()
                    .padding(Spacing.card)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .cardSurface(radius: Radius.widget)
                    .layoutValue(key: WidgetGrid.Size.self, value: registry.card(for: droplet, rows: rows))
                    .transition(.opacity)
            }
        }
        .animation(look.motion.reduced(reduceMotion).quick, value: registry.cards.map(\.info.id))
    }
}
