import CoreGraphics
import GlassSolitaireEngine

/// Design-size card measures. Every length scales by the same factor so the aspect ratio,
/// gaps, margins, and cascade offsets stay in proportion.
struct CardMetrics: Equatable, Sendable {
    var width: CGFloat
    var height: CGFloat
    var gap: CGFloat
    var margin: CGFloat
    var fanUp: CGFloat
    var fanDown: CGFloat
    var corner: CGFloat
    /// Space between the top row and the tableau.
    var rowGap: CGFloat
    /// Space between the header and the first row of a wrapped grid.
    var gridGap: CGFloat
    /// Extra space between wrapped grid rows.
    var gridRowGap: CGFloat
    /// Space under a pyramid or peaks layout before the stock.
    var footGap: CGFloat
    /// Visible strip of an Accordion card.
    var accordionExpose: CGFloat
    /// Visible strip of a Royal Marriage card.
    var marriageExpose: CGFloat
    /// Space between the header and a horizontal spread.
    var spreadGap: CGFloat

    static let design = CardMetrics(
        width: 86,
        height: 120,
        gap: 12,
        margin: 20,
        fanUp: 24,
        fanDown: 12,
        corner: 8,
        rowGap: 28,
        gridGap: 36,
        gridRowGap: 28,
        footGap: 16,
        accordionExpose: 34,
        marriageExpose: 28,
        spreadGap: 24
    )

    /// Cards stay readable. Below this, the table scrolls instead of shrinking further.
    static let minimumWidth: CGFloat = 41
    /// Keeps a tiny endgame from turning into a poster on a very large display.
    static let maximumWidth: CGFloat = 360

    var size: CGSize { CGSize(width: width, height: height) }
    var step: CGFloat { width + gap }
    var scale: CGFloat { width / Self.design.width }

    func scaled(by factor: CGFloat) -> CardMetrics {
        CardMetrics(
            width: width * factor,
            height: height * factor,
            gap: gap * factor,
            margin: margin * factor,
            fanUp: fanUp * factor,
            fanDown: fanDown * factor,
            corner: corner * factor,
            rowGap: rowGap * factor,
            gridGap: gridGap * factor,
            gridRowGap: gridRowGap * factor,
            footGap: footGap * factor,
            accordionExpose: accordionExpose * factor,
            marriageExpose: marriageExpose * factor,
            spreadGap: spreadGap * factor
        )
    }

    /// The same card size with the cascade fan offsets scaled by the spacing choice.
    func withFanSpacing(_ spacing: CardSpacing) -> CardMetrics {
        guard spacing != .normal else { return self }
        var copy = self
        copy.fanUp = fanUp * CGFloat(spacing.fanFactor)
        copy.fanDown = fanDown * CGFloat(spacing.fanFactor)
        return copy
    }

    /// Largest uniform scale of `design` that fits `designSize` inside `area`, clamped to the readable range.
    static func factor(designSize: CGSize, area: CGSize) -> CGFloat {
        guard designSize.width > 1, designSize.height > 1, area.width > 1, area.height > 1 else {
            return 1
        }
        let fitWidth = max(area.width - 2, 1) / designSize.width
        let fitHeight = max(area.height - 2, 1) / designSize.height
        let fit = min(fitWidth, fitHeight)
        let minFactor = minimumWidth / design.width
        let maxFactor = maximumWidth / design.width
        return min(max(fit, minFactor), maxFactor)
    }

    static func fitting(designSize: CGSize, area: CGSize) -> CardMetrics {
        design.scaled(by: factor(designSize: designSize, area: area))
    }
}

/// What the split view is doing to the detail column. `visibleWidth` is the part still inside
/// the window. `columnWidth` is the column's own frame, which stays at the old width while the
/// sidebar opens and the column slides right.
struct TableColumnSpan: Equatable {
    var visibleWidth: CGFloat
    var columnWidth: CGFloat

    /// The column is still sliding open: its frame is the old width, hanging past the window.
    var isOpeningSlide: Bool {
        columnWidth > visibleWidth + 0.5
    }

    /// Ignore sub-point jitter. Larger than this, and the slow start and end of the sidebar ease are real motion.
    static let sampleEpsilon: CGFloat = 0.05

    func nearlyEquals(_ other: TableColumnSpan) -> Bool {
        abs(visibleWidth - other.visibleWidth) < Self.sampleEpsilon
            && abs(columnWidth - other.columnWidth) < Self.sampleEpsilon
    }

    /// Width the cards should use. Opening the sidebar leaves the column frame wide and slides
    /// it under the window edge, so a proposal from that frame stays large until the slide
    /// finishes. The visible width shrinks with the sidebar. Closing and resizing already change
    /// the proposal every frame; those keep the proposal so the existing animation is untouched.
    func layoutWidth(proposed: CGFloat) -> CGFloat {
        let overhangs = isOpeningSlide
        guard overhangs, visibleWidth > 40 else { return proposed }
        return min(proposed, visibleWidth)
    }

    /// `followVisible` stays on for the frame after the column frame catches up, while SwiftUI
    /// may still propose the pre-slide width. Using that proposal would pop the cards wide again.
    func displayWidth(proposed: CGFloat, followVisible: Bool) -> CGFloat {
        if followVisible, visibleWidth > 40, isOpeningSlide == false {
            return min(proposed, visibleWidth)
        }
        return layoutWidth(proposed: proposed)
    }

    /// Keep following the on-screen width through an opening slide. A growing width is a close
    /// or a resize, and those already update the proposal, so the follow ends.
    static func nextFollowVisible(
        followVisible: Bool,
        previous: TableColumnSpan?,
        next: TableColumnSpan
    ) -> Bool {
        if next.isOpeningSlide { return true }
        if let previous, next.visibleWidth > previous.visibleWidth + 0.5 {
            return false
        }
        return followVisible
    }
}

/// Draw rect for a save-aspect table image. The rect covers `bounds`, keeps the image's
/// ratio, and is centered so the felt does not show as bands. The view clips the overflow.
enum TableTileFrame {
    static func cover(imageSize: CGSize, bounds: CGSize) -> CGRect {
        guard imageSize.width > 1, imageSize.height > 1, bounds.width > 1, bounds.height > 1 else {
            return CGRect(origin: .zero, size: bounds)
        }
        let scale = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2)
        return CGRect(origin: origin, size: size)
    }
}

/// Height used to choose the card scale. It stays put while cascades grow, so a move does not
/// resize every card. A new deal measures again.
struct LayoutAnchor: Equatable {
    private(set) var key = ""
    private(set) var height: CGFloat = 0

    var basisHeight: CGFloat? { height > 1 ? height : nil }

    mutating func note(gameID: String, dealNumber: Int, designHeight: CGFloat, reset: Bool = false) {
        let next = "\(gameID)#\(dealNumber)"
        guard reset || next != key else { return }
        key = next
        height = max(designHeight, 1)
    }
}

struct CardFrame: Identifiable, Equatable {
    var cardID: Int
    var pile: Int
    var index: Int
    var count: Int
    var rect: CGRect
    var z: Double
    var id: Int { cardID }
}

struct SlotFrame: Identifiable, Equatable {
    var pile: Int
    var rect: CGRect
    var kind: PileKind
    var z: Double
    var id: Int { pile }
}

enum TableHit: Equatable {
    case card(CardFrame)
    case slot(SlotFrame)

    var pile: Int {
        switch self {
        case .card(let frame): frame.pile
        case .slot(let slot): slot.pile
        }
    }
}

struct TableGeometry: Equatable {
    var slots: [SlotFrame]
    var cards: [CardFrame]
    var size: CGSize
    var metrics: CardMetrics

    func hit(_ point: CGPoint, slop: CGFloat = 0) -> TableHit? {
        let cards = cards.sorted { $0.z > $1.z }
        if let card = cards.first(where: { $0.rect.insetBy(dx: -slop, dy: -slop).contains(point) }) {
            return .card(card)
        }
        let slots = slots.sorted { $0.z > $1.z }
        if let slot = slots.first(where: { $0.rect.insetBy(dx: -slop, dy: -slop).contains(point) }) {
            return .slot(slot)
        }
        return nil
    }

    static func build(game: PlayableGame, metrics: CardMetrics = .design, spacing: CardSpacing = .normal, compressTallColumns: Bool = true) -> TableGeometry {
        WasteFan.applying(to: placed(game: game, metrics: metrics, spacing: spacing), game: game)
    }

    private static func placed(game: PlayableGame, metrics: CardMetrics, spacing: CardSpacing) -> TableGeometry {
        switch game.metadata.id {
        case "pyramid", "relaxed-pyramid", "giza", "apophis":
            return pyramid(game, metrics: metrics)
        case "tripeaks", "tripeaks-open":
            return tripeaks(game, metrics: metrics)
        case "accordion", "relaxed-accordion", "23-skidoo", "accordion-2":
            return accordion(game, metrics: metrics)
        case "monte-carlo":
            return grid(game, columns: 5, metrics: metrics)
        case "fourteen":
            return grid(game, columns: 6, metrics: metrics)
        case "elevens":
            return grid(game, columns: 3, metrics: metrics)
        case "tens":
            return grid(game, columns: 7, metrics: metrics)
        case "black-hole":
            return grid(game, columns: 5, metrics: metrics)
        case "all-in-a-row":
            return grid(game, columns: 7, metrics: metrics)
        case "royal-marriage":
            return marriage(game, metrics: metrics)
        case "montana", "spaces", "station":
            return grid(game, columns: 13, metrics: metrics)
        case "blue-moon", "red-moon":
            return grid(game, columns: 14, metrics: metrics)
        case "carpet":
            return grid(game, columns: 5, metrics: metrics)
        case "clock", "relaxed-clock":
            return grid(game, columns: 4, metrics: metrics)
        default:
            return columns(game, metrics: metrics.withFanSpacing(spacing))
        }
    }

    /// Fits the design board into `area`. `basisHeight` is the height used for the scale, so a taller
    /// cascade can scroll instead of shrinking the cards under the player's hand.
    static func fitted(game: PlayableGame, area: CGSize, basisHeight: CGFloat? = nil, spacing: CardSpacing = .normal, compressTallColumns: Bool = true) -> TableGeometry {
        let design = build(game: game, metrics: .design, spacing: spacing)
        let height = max(basisHeight ?? design.size.height, 1)
        let basis = CGSize(width: max(design.size.width, 1), height: height)
        let metrics = CardMetrics.fitting(designSize: basis, area: area)
        let built = build(game: game, metrics: metrics, spacing: spacing)
        guard area.height > 40, compressTallColumns else { return built }
        return built.compressingOverflowingColumns(maxHeight: area.height, game: game)
    }

    /// Automatically compresses vertical fanning of any tableau/reserve column that would overflow
    /// the visible viewport height (e.g. tall Double Russian Solitaire stacks), keeping cards at
    /// full readable size and avoiding impossible drag-while-scrolling situations.
    func compressingOverflowingColumns(maxHeight: CGFloat, game: PlayableGame) -> TableGeometry {
        let limitY = maxHeight - metrics.margin
        guard size.height > maxHeight + 0.5, limitY > metrics.height + metrics.margin else { return self }
        var updatedCards = cards
        var updatedSlots = slots
        var changed = false

        // Group card indices by pile for vertical columns that exceed limitY.
        var indicesByPile: [Int: [Int]] = [:]
        for (i, card) in updatedCards.enumerated() {
            indicesByPile[card.pile, default: []].append(i)
        }

        for (slotIdx, slot) in updatedSlots.enumerated() {
            guard slot.kind == .tableau || slot.kind == .reserve else { continue }
            guard let cardIndices = indicesByPile[slot.pile], cardIndices.count > 1 else { continue }
            let sorted = cardIndices.sorted { updatedCards[$0].index < updatedCards[$1].index }
            let firstRect = updatedCards[sorted.first!].rect
            let lastRect = updatedCards[sorted.last!].rect
            // Only touch vertical columns (same X, increasing Y) that actually overflow the viewport.
            guard abs(firstRect.minX - lastRect.minX) < 0.5, lastRect.minY > firstRect.minY + 0.5 else { continue }
            guard lastRect.maxY > limitY + 0.5 else { continue }

            let topY = firstRect.minY
            let availableSpan = max(limitY - topY - metrics.height, 0)
            let naturalSpan = lastRect.minY - topY
            guard naturalSpan > 0.5 else { continue }

            // Scale each step proportionally so face-down cards remain tighter than face-up cards,
            // while keeping a minimum readable strip (falling back further only if needed to fit).
            let ratio = availableSpan / naturalSpan
            let pileModel = game.state.piles.indices.contains(slot.pile) ? game.state.piles[slot.pile] : nil
            let minFaceDown: CGFloat = max(metrics.height * 0.045, 4)
            let minFaceUp: CGFloat = max(metrics.height * 0.12, 9)
            var steps: [CGFloat] = []
            steps.reserveCapacity(sorted.count - 1)
            for k in 0..<(sorted.count - 1) {
                let naturalStep = updatedCards[sorted[k + 1]].rect.minY - updatedCards[sorted[k]].rect.minY
                let faceUp = pileModel?.cards.indices.contains(k) == true ? pileModel!.cards[k].faceUp : true
                let floorStep = faceUp ? minFaceUp : minFaceDown
                steps.append(max(naturalStep * ratio, min(naturalStep, floorStep)))
            }
            // If even the readable floor exceeds availableSpan, compress uniformly to fit cleanly.
            let floorTotal = steps.reduce(0, +)
            if floorTotal > availableSpan, availableSpan > 0 {
                let squeeze = availableSpan / floorTotal
                steps = steps.map { max($0 * squeeze, 4) }
            }

            var cursor = topY
            for k in 0..<sorted.count {
                updatedCards[sorted[k]].rect.origin.y = cursor
                if k < steps.count { cursor += steps[k] }
            }
            let newSlotHeight = (cursor - topY) + metrics.height
            updatedSlots[slotIdx].rect.size.height = max(metrics.height, newSlotHeight)
            changed = true
        }

        guard changed else { return self }
        var maxX = size.width
        var maxY = metrics.margin + metrics.height
        for slot in updatedSlots {
            maxX = max(maxX, slot.rect.maxX + metrics.margin)
            maxY = max(maxY, slot.rect.maxY + metrics.margin)
        }
        for card in updatedCards {
            maxX = max(maxX, card.rect.maxX + metrics.margin)
            maxY = max(maxY, card.rect.maxY + metrics.margin)
        }
        return TableGeometry(slots: updatedSlots, cards: updatedCards, size: CGSize(width: maxX, height: maxY), metrics: metrics)
    }

    private static func columns(_ game: PlayableGame, metrics: CardMetrics) -> TableGeometry {
        var builder = Builder(game: game, metrics: metrics)
        let layout = game.layout
        var left: [Int] = []
        if game.presentsStock { left.append(contentsOf: layout.talon) }
        if game.presentsWaste { left.append(contentsOf: layout.waste) }
        left.append(contentsOf: layout.freeCells)
        left.append(contentsOf: layout.reserves)
        let right = layout.foundations

        // Wrap ultra-wide tableaus (> 13 columns, e.g. 18-pile Fans, 16-column Trefoil/Carnation/
        // Quadruple Yukon, 14-column Express, or 26-column Baker's Dozen 2 Decks) into balanced rows
        // so cards stay legible and every pile fits cleanly inside the viewport.
        let maxTableauPerRow = 13
        let tableauRows: [[Int]]
        if layout.tableau.count > maxTableauPerRow {
            let rowCount = (layout.tableau.count + 9) / 10
            let perRow = (layout.tableau.count + rowCount - 1) / rowCount
            tableauRows = stride(from: 0, to: layout.tableau.count, by: perRow).map { start in
                Array(layout.tableau[start..<min(start + perRow, layout.tableau.count)])
            }
        } else {
            tableauRows = layout.tableau.isEmpty ? [] : [layout.tableau]
        }

        let maxTopPerRow = 10
        let tableauWidthSlots = tableauRows.map(\.count).max() ?? 0
        let topFitsSingleRow = (left.count + right.count) <= max(tableauWidthSlots, maxTopPerRow)

        let topRowSlots: Int
        if topFitsSingleRow {
            topRowSlots = left.count + right.count
        } else {
            let leftRowCount = left.isEmpty ? 0 : (left.count + maxTopPerRow - 1) / maxTopPerRow
            let leftPerRow = leftRowCount > 0 ? (left.count + leftRowCount - 1) / leftRowCount : 0
            let rightRowCount = right.isEmpty ? 0 : (right.count + maxTopPerRow - 1) / maxTopPerRow
            let rightPerRow = rightRowCount > 0 ? (right.count + rightRowCount - 1) / rightRowCount : 0
            topRowSlots = max(leftPerRow, rightPerRow)
        }

        let rowSlots = max(tableauWidthSlots, topRowSlots, 1)
        var cursorY = metrics.margin

        if topFitsSingleRow {
            if !left.isEmpty || !right.isEmpty {
                for (offset, pile) in left.enumerated() {
                    builder.placeSingle(pile: pile, column: offset, y: cursorY, z: 2)
                }
                let rightStart = rowSlots - right.count
                for (offset, pile) in right.enumerated() {
                    builder.placeSingle(pile: pile, column: rightStart + offset, y: cursorY, z: 2)
                }
                cursorY += metrics.height + metrics.rowGap
            }
        } else {
            if !left.isEmpty {
                let leftRowCount = (left.count + maxTopPerRow - 1) / maxTopPerRow
                let perRow = (left.count + leftRowCount - 1) / leftRowCount
                var idx = 0
                while idx < left.count {
                    let end = min(idx + perRow, left.count)
                    for offset in 0..<(end - idx) {
                        builder.placeSingle(pile: left[idx + offset], column: offset, y: cursorY, z: 2)
                    }
                    cursorY += metrics.height + metrics.gap
                    idx = end
                }
            }
            if !right.isEmpty {
                let rightRowCount = (right.count + maxTopPerRow - 1) / maxTopPerRow
                let perRow = (right.count + rightRowCount - 1) / rightRowCount
                var idx = 0
                while idx < right.count {
                    let end = min(idx + perRow, right.count)
                    let count = end - idx
                    let rightStart = rowSlots - count
                    for offset in 0..<count {
                        builder.placeSingle(pile: right[idx + offset], column: rightStart + offset, y: cursorY, z: 2)
                    }
                    cursorY += metrics.height + (end < right.count ? metrics.gap : metrics.rowGap)
                    idx = end
                }
            } else {
                cursorY += max(0, metrics.rowGap - metrics.gap)
            }
        }

        for (rowIndex, rowPiles) in tableauRows.enumerated() {
            let columnOffset = max(0, (rowSlots - rowPiles.count) / 2)
            var rowMaxY = cursorY + metrics.height
            for (offset, pile) in rowPiles.enumerated() {
                builder.placeColumn(pile: pile, column: columnOffset + offset, y: cursorY)
                if let placed = builder.slots.last, placed.pile == pile {
                    rowMaxY = max(rowMaxY, placed.rect.maxY)
                }
            }
            if rowIndex < tableauRows.count - 1 {
                cursorY = rowMaxY + metrics.rowGap
            }
        }

        return builder.finish(minWidth: metrics.margin * 2 + CGFloat(rowSlots) * metrics.step - metrics.gap)
    }

    /// Pyramid rows match `PyramidGame.position`: row 0 is the apex.
    private static func pyramid(_ game: PlayableGame, metrics: CardMetrics) -> TableGeometry {
        var builder = Builder(game: game, metrics: metrics)
        let maxColumns = 7
        let rowStep = metrics.height * 0.46
        for pile in game.layout.special {
            guard let position = PyramidGame.position(ofPile: pile) else { continue }
            let rowCount = position.row + 1
            let rowWidth = CGFloat(rowCount) * metrics.width + CGFloat(position.row) * metrics.gap
            let total = CGFloat(maxColumns) * metrics.width + CGFloat(maxColumns - 1) * metrics.gap
            let x = metrics.margin + (total - rowWidth) / 2 + CGFloat(position.column) * metrics.step
            let y = metrics.margin + CGFloat(position.row) * rowStep
            builder.placeSingle(pile: pile, origin: CGPoint(x: x, y: y), z: Double(position.row + 1))
        }
        let footY = metrics.margin + 6 * rowStep + metrics.height + metrics.footGap
        let total = CGFloat(maxColumns) * metrics.width + CGFloat(maxColumns - 1) * metrics.gap
        if game.layout.reserves.isEmpty {
            let stockX = metrics.margin + total / 2 - metrics.step
            builder.placeSingle(pile: PyramidGame.talonIndex, origin: CGPoint(x: stockX, y: footY), z: 20)
            builder.placeSingle(pile: PyramidGame.wasteIndex, origin: CGPoint(x: stockX + metrics.step, y: footY), z: 20)
            builder.placeSingle(
                pile: PyramidGame.foundationIndex,
                origin: CGPoint(x: stockX + metrics.step * 2.4, y: footY),
                z: 20
            )
        } else {
            if game.presentsStock {
                builder.placeSingle(
                    pile: PyramidGame.talonIndex,
                    origin: CGPoint(x: metrics.margin, y: footY),
                    z: 20
                )
            }
            for pile in game.layout.foundations {
                builder.placeSingle(pile: pile, origin: CGPoint(x: total - metrics.width, y: footY), z: 20)
            }
            let reserveY = game.metadata.id == "giza" ? footY + metrics.height + metrics.gap : footY
            let reserveColumn = game.metadata.id == "apophis" ? 1 : 0
            for (offset, pile) in game.layout.reserves.enumerated() {
                builder.placeColumn(pile: pile, column: reserveColumn + offset, y: reserveY)
            }
        }
        return builder.finish(minWidth: total + metrics.margin * 2)
    }

    /// TriPeaks coordinates follow PySol's row placement: three peaks, then 6, 9, and 10 cards.
    private static func tripeaks(_ game: PlayableGame, metrics: CardMetrics) -> TableGeometry {
        var builder = Builder(game: game, metrics: metrics)
        let places = peakPlaces()
        for (offset, pile) in game.layout.special.enumerated() where offset < places.count {
            let place = places[offset]
            let origin = CGPoint(
                x: metrics.margin + place.x * metrics.width,
                y: metrics.margin + place.y * metrics.height
            )
            builder.placeSingle(pile: pile, origin: origin, z: place.y * 10 + 1)
        }
        let footY = metrics.margin + 2.5 * metrics.height + metrics.footGap
        builder.placeSingle(pile: TriPeaksGame.talonIndex, origin: CGPoint(x: metrics.margin, y: footY), z: 40)
        builder.placeSingle(
            pile: TriPeaksGame.wasteIndex,
            origin: CGPoint(x: metrics.margin + metrics.step, y: footY),
            z: 40
        )
        return builder.finish(minWidth: metrics.margin * 2 + 10 * metrics.width)
    }

    private static func peakPlaces() -> [CGPoint] {
        var places: [CGPoint] = []
        for index in 0..<3 {
            places.append(CGPoint(x: 1.5 + CGFloat(index) * 3, y: 0))
        }
        for x in [CGFloat(1), 2, 4, 5, 7, 8] {
            places.append(CGPoint(x: x, y: 0.5))
        }
        for index in 0..<9 {
            places.append(CGPoint(x: 0.5 + CGFloat(index), y: 1))
        }
        for index in 0..<10 {
            places.append(CGPoint(x: CGFloat(index), y: 1.5))
        }
        return places
    }

    private static func accordion(_ game: PlayableGame, metrics: CardMetrics) -> TableGeometry {
        var builder = Builder(game: game, metrics: metrics)
        let top = metrics.margin
        builder.placeSingle(pile: AccordionGame.talonIndex, origin: CGPoint(x: metrics.margin, y: top), z: 2)
        builder.placeSingle(
            pile: AccordionGame.foundationIndex,
            origin: CGPoint(x: metrics.margin + metrics.step, y: top),
            z: 2
        )
        let rowY = top + metrics.height + metrics.spreadGap
        guard game.state.piles.indices.contains(AccordionGame.rowIndex) else {
            return builder.finish(minWidth: metrics.margin * 2 + metrics.step)
        }
        let row = game.state.piles[AccordionGame.rowIndex].cards
        let expose = metrics.accordionExpose
        if row.isEmpty {
            builder.placeSingle(
                pile: AccordionGame.rowIndex,
                origin: CGPoint(x: metrics.margin, y: rowY),
                z: 1
            )
        } else {
            for (index, card) in row.enumerated() {
                let rect = CGRect(
                    x: metrics.margin + CGFloat(index) * expose,
                    y: rowY,
                    width: metrics.width,
                    height: metrics.height
                )
                builder.cards.append(CardFrame(
                    cardID: card.id,
                    pile: AccordionGame.rowIndex,
                    index: index,
                    count: 1,
                    rect: rect,
                    z: Double(index + 1)
                ))
            }
            builder.slots.append(SlotFrame(
                pile: AccordionGame.rowIndex,
                rect: CGRect(x: metrics.margin, y: rowY, width: metrics.width, height: metrics.height),
                kind: .tableau,
                z: 0
            ))
        }
        let width = metrics.margin * 2 + max(metrics.width, CGFloat(max(row.count - 1, 0)) * expose + metrics.width)
        return builder.finish(minWidth: width)
    }

    /// Pairing grids: stock and reserves on the top row, tableau wrapped at `columns`.
    private static func grid(_ game: PlayableGame, columns: Int, metrics: CardMetrics) -> TableGeometry {
        var builder = Builder(game: game, metrics: metrics)
        let layout = game.layout
        var left: [Int] = []
        if game.presentsStock { left.append(contentsOf: layout.talon) }
        if game.presentsWaste { left.append(contentsOf: layout.waste) }
        left.append(contentsOf: layout.reserves)
        let top = metrics.margin
        for (offset, pile) in left.enumerated() {
            builder.placeSingle(pile: pile, column: offset, y: top, z: 2)
        }
        let topRight = layout.foundations
        let rowSlots = max(columns, left.count + topRight.count)
        let rightStart = rowSlots - topRight.count
        for (offset, pile) in topRight.enumerated() {
            builder.placeSingle(pile: pile, column: rightStart + offset, y: top, z: 2)
        }
        let originY = top + metrics.height + metrics.gridGap
        for (offset, pile) in layout.tableau.enumerated() {
            let column = offset % columns
            let row = offset / columns
            builder.placeColumn(
                pile: pile,
                column: column,
                y: originY + CGFloat(row) * (metrics.height + metrics.gridRowGap)
            )
        }
        return builder.finish(minWidth: metrics.margin * 2 + CGFloat(rowSlots) * metrics.step - metrics.gap)
    }

    /// Royal Marriage keeps one card in each place and closes gaps, so only the filled prefix is dealt across.
    private static func marriage(_ game: PlayableGame, metrics: CardMetrics) -> TableGeometry {
        var builder = Builder(game: game, metrics: metrics)
        let top = metrics.margin
        if let talon = game.layout.talon.first {
            builder.placeSingle(pile: talon, origin: CGPoint(x: metrics.margin, y: top), z: 2)
        }
        if let foundation = game.layout.foundations.first {
            builder.placeSingle(
                pile: foundation,
                origin: CGPoint(x: metrics.margin + metrics.step, y: top),
                z: 2
            )
        }
        let rowY = top + metrics.height + metrics.spreadGap
        let expose = metrics.marriageExpose
        var shown = 0
        for pile in game.layout.tableau {
            guard game.state.piles.indices.contains(pile) else { continue }
            let cards = game.state.piles[pile].cards
            if cards.isEmpty {
                builder.slots.append(SlotFrame(
                    pile: pile,
                    rect: CGRect(x: 0, y: 0, width: 0, height: 0),
                    kind: .tableau,
                    z: 0
                ))
                continue
            }
            for (index, card) in cards.enumerated() {
                let rect = CGRect(
                    x: metrics.margin + CGFloat(shown) * expose,
                    y: rowY,
                    width: metrics.width,
                    height: metrics.height
                )
                builder.cards.append(CardFrame(
                    cardID: card.id,
                    pile: pile,
                    index: index,
                    count: 1,
                    rect: rect,
                    z: Double(shown + 1)
                ))
                builder.slots.append(SlotFrame(pile: pile, rect: rect, kind: .tableau, z: 0))
            }
            shown += 1
        }
        let width = metrics.margin * 2 + max(metrics.width, CGFloat(max(shown - 1, 0)) * expose + metrics.width)
        return builder.finish(minWidth: width)
    }
}

private struct Builder {
    var game: PlayableGame
    var metrics: CardMetrics
    var slots: [SlotFrame] = []
    var cards: [CardFrame] = []

    mutating func placeSingle(pile: Int, column: Int, y: CGFloat, z: Double) {
        let x = metrics.margin + CGFloat(column) * metrics.step
        placeSingle(pile: pile, origin: CGPoint(x: x, y: y), z: z)
    }

    mutating func placeSingle(pile: Int, origin: CGPoint, z: Double) {
        guard game.state.piles.indices.contains(pile) else { return }
        let rect = CGRect(origin: origin, size: metrics.size)
        let pileModel = game.state.piles[pile]
        slots.append(SlotFrame(pile: pile, rect: rect, kind: pileModel.kind, z: z))
        if let index = pileModel.cards.indices.last {
            let card = pileModel.cards[index]
            cards.append(CardFrame(
                cardID: card.id,
                pile: pile,
                index: index,
                count: 1,
                rect: rect,
                z: z + 0.5
            ))
        }
    }

    mutating func placeColumn(pile: Int, column: Int, y: CGFloat) {
        guard game.state.piles.indices.contains(pile) else { return }
        let x = metrics.margin + CGFloat(column) * metrics.step
        let pileModel = game.state.piles[pile]
        var cursor = y
        for (index, card) in pileModel.cards.enumerated() {
            let rect = CGRect(x: x, y: cursor, width: metrics.width, height: metrics.height)
            cards.append(CardFrame(
                cardID: card.id,
                pile: pile,
                index: index,
                count: pileModel.cards.count - index,
                rect: rect,
                z: Double(index + 1)
            ))
            if index < pileModel.cards.count - 1 {
                cursor += card.faceUp ? metrics.fanUp : metrics.fanDown
            }
        }
        let height = pileModel.cards.isEmpty ? metrics.height : (cursor - y + metrics.height)
        slots.append(SlotFrame(
            pile: pile,
            rect: CGRect(x: x, y: y, width: metrics.width, height: height),
            kind: pileModel.kind,
            z: 0
        ))
    }

    func finish(minWidth: CGFloat) -> TableGeometry {
        var maxX = minWidth
        var maxY = metrics.margin + metrics.height
        for slot in slots {
            maxX = max(maxX, slot.rect.maxX + metrics.margin)
            maxY = max(maxY, slot.rect.maxY + metrics.margin)
        }
        for card in cards {
            maxX = max(maxX, card.rect.maxX + metrics.margin)
            maxY = max(maxY, card.rect.maxY + metrics.margin)
        }
        return TableGeometry(slots: slots, cards: cards, size: CGSize(width: maxX, height: maxY), metrics: metrics)
    }
}



/// Classic horizontal waste fan for games that turn more than one card onto the waste per stock click
/// (Klondike Draw 3, Canfield, Chinaman, Tasmanian Patience, Little Forty, ...).
///
/// The waste keeps `slots` fan positions. The cards of the latest stock draw fan out to the right, the
/// newest (playable) card on top at the right end. Older cards from earlier draws sit stacked under
/// slot 0. Once every card of the latest draw has been played, the top card of the earlier waste shows
/// alone at slot 0 instead of fanning the older draw out again.
enum WasteFan {
    /// Most cards a fan shows at once.
    static let maxSlots = 3
    /// Horizontal step between fanned cards, as a fraction of the card width. Wide enough to show the
    /// top-left rank and suit of the cards underneath.
    static let stepFraction: CGFloat = 0.30
    /// Smallest step that still reads as a fan. Below this the layout makes room instead.
    static let minimumStepFraction: CGFloat = 0.20

    static func slotCount(for game: PlayableGame) -> Int {
        guard game.presentsWaste, game.wasteDrawCount > 1, !game.layout.waste.isEmpty else { return 1 }
        return min(game.wasteDrawCount, maxSlots)
    }

    /// How many of the top waste cards the fan shows right now (1 when the fan is collapsed).
    static func visibleCount(game: PlayableGame, slots: Int) -> Int {
        guard let waste = game.layout.waste.first, game.state.piles.indices.contains(waste) else { return 0 }
        let wasteCount = game.state.piles[waste].cards.count
        guard wasteCount > 0 else { return 0 }
        let talon = game.layout.talon.first
        struct Group {
            var remaining: Int
            var open: Bool
        }
        func wasteCards(_ piles: [Pile]) -> Int {
            piles.indices.contains(waste) ? piles[waste].cards.count : 0
        }
        func talonCards(_ piles: [Pile]) -> Int {
            guard let talon, piles.indices.contains(talon) else { return 0 }
            return piles[talon].cards.count
        }
        let moves = game.history.undoStack
        var initialWaste = wasteCount
        if let first = moves.first, let before = first.checkpointBefore {
            initialWaste = wasteCards(before.piles)
        }
        var groups: [Group] = initialWaste > 0 ? [Group(remaining: initialWaste, open: true)] : []
        var previous: [Pile]? = moves.first?.checkpointBefore?.piles
        for move in moves {
            guard let after = move.checkpointAfter else {
                // Old saves without checkpoints: fall back to fanning the top cards.
                return min(slots, wasteCount)
            }
            if let before = move.checkpointBefore?.piles ?? previous {
                let dw = wasteCards(after.piles) - wasteCards(before)
                let dt = talonCards(after.piles) - talonCards(before)
                if dw > 0 {
                    groups.append(Group(remaining: dw, open: true))
                } else if dw < 0 {
                    if dt > 0 {
                        // The waste went back to the stock.
                        groups.removeAll()
                    } else {
                        var left = -dw
                        while left > 0, !groups.isEmpty {
                            let last = groups.count - 1
                            if groups[last].remaining > left {
                                groups[last].remaining -= left
                                left = 0
                            } else {
                                left -= groups[last].remaining
                                groups.removeLast()
                                if !groups.isEmpty { groups[groups.count - 1].open = false }
                            }
                        }
                    }
                }
            }
            previous = after.piles
        }
        guard let top = groups.last else { return min(1, wasteCount) }
        let total = groups.reduce(0) { $0 + $1.remaining }
        guard total == wasteCount else {
            // History and position disagree (for example a restored session): fan the top cards.
            return min(slots, wasteCount)
        }
        return top.open ? min(slots, top.remaining, wasteCount) : 1
    }

    static func applying(to geometry: TableGeometry, game: PlayableGame) -> TableGeometry {
        let slots = slotCount(for: game)
        guard slots > 1, let waste = game.layout.waste.first,
              let slotIndex = geometry.slots.firstIndex(where: { $0.pile == waste }) else { return geometry }
        var result = geometry
        let metrics = geometry.metrics
        var base = result.slots[slotIndex].rect
        guard base.width > 0 else { return geometry }

        // Fan away from the stock: right when the stock is on the left (every current Draw 3 layout).
        var direction: CGFloat = 1
        if let talon = game.layout.talon.first,
           let stock = geometry.slots.first(where: { $0.pile == talon }),
           abs(stock.rect.minY - base.minY) < metrics.height / 2,
           stock.rect.minX > base.minX {
            direction = -1
        }

        let desired = metrics.width * stepFraction
        let extra = CGFloat(slots - 1) * desired
        // Nearest pile on the same row in the fan direction.
        func neighbours() -> [SlotFrame] {
            result.slots.filter { other in
                guard other.pile != waste, other.rect.width > 0 else { return false }
                guard abs(other.rect.minY - base.minY) < metrics.height / 2 else { return false }
                return direction > 0 ? other.rect.minX >= base.maxX - 0.5 : other.rect.maxX <= base.minX + 0.5
            }
        }
        func room() -> CGFloat {
            let list = neighbours()
            if direction > 0 {
                guard let next = list.map(\.rect.minX).min() else { return .infinity }
                return next - base.maxX - metrics.gap
            }
            guard let next = list.map(\.rect.maxX).max() else { return .infinity }
            return base.minX - next - metrics.gap
        }

        var available = room()
        if available < extra - 0.01 {
            let delta = extra - max(available, 0)
            if direction > 0, let edge = neighbours().map(\.rect.minX).min() {
                // Make room: everything at or right of the neighbour moves right, on every row, so
                // columns stay aligned.
                for i in result.slots.indices where result.slots[i].rect.minX >= edge - 0.5 {
                    result.slots[i].rect.origin.x += delta
                }
                for i in result.cards.indices where result.cards[i].rect.minX >= edge - 0.5 {
                    result.cards[i].rect.origin.x += delta
                }
            } else if direction < 0 {
                if let edge = neighbours().map(\.rect.maxX).max(), edge <= base.minX + 0.5,
                   neighbours().allSatisfy({ $0.rect.minX < base.minX }) {
                    // Stock sits directly left: move the waste and everything right of it to the right.
                    for i in result.slots.indices where result.slots[i].rect.minX >= base.minX - 0.5 {
                        result.slots[i].rect.origin.x += delta
                    }
                    for i in result.cards.indices where result.cards[i].rect.minX >= base.minX - 0.5 {
                        result.cards[i].rect.origin.x += delta
                    }
                    base.origin.x += delta
                }
            }
            available = room()
        }
        var step = desired
        if available < extra {
            step = max(0, available) / CGFloat(slots - 1)
        }
        step *= direction

        // Replace the single waste top with the fanned cards.
        result.cards.removeAll { $0.pile == waste }
        let pile = game.state.piles[waste]
        let visible = min(visibleCount(game: game, slots: slots), pile.cards.count)
        if visible > 0 {
            let start = pile.cards.count - visible
            for offset in 0..<visible {
                let index = start + offset
                let card = pile.cards[index]
                var rect = base
                rect.origin.x += CGFloat(offset) * step
                result.cards.append(CardFrame(
                    cardID: card.id,
                    pile: waste,
                    index: index,
                    count: 1,
                    rect: rect,
                    z: result.slots[slotIndex].z + 0.5 + Double(offset) * 0.1
                ))
            }
        }
        // Slot stays one card wide at slot 0.

        var maxX = result.size.width
        var maxY = result.size.height
        for slot in result.slots where slot.rect.width > 0 {
            maxX = max(maxX, slot.rect.maxX + metrics.margin)
            maxY = max(maxY, slot.rect.maxY + metrics.margin)
        }
        for card in result.cards {
            maxX = max(maxX, card.rect.maxX + metrics.margin)
            maxY = max(maxY, card.rect.maxY + metrics.margin)
        }
        result.size = CGSize(width: maxX, height: maxY)
        return result
    }
}
