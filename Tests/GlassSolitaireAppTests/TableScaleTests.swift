import AppKit
import CoreGraphics
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@Test func largerAreaUsesLargerCards() throws {
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 1))
    let windowed = TableGeometry.fitted(game: game, area: CGSize(width: 950, height: 700))
    let full = TableGeometry.fitted(game: game, area: CGSize(width: 1450, height: 900))
    #expect(full.metrics.width > windowed.metrics.width)
    #expect(full.metrics.height > windowed.metrics.height)
    #expect(full.metrics.fanUp > windowed.metrics.fanUp)
    #expect(full.metrics.gap > windowed.metrics.gap)
    #expect(full.metrics.width > CardMetrics.design.width)
}

@Test func narrowAreaFitsEveryColumn() throws {
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 1))
    let area = CGSize(width: 860, height: 640)
    let fitted = TableGeometry.fitted(game: game, area: area)
    #expect(fitted.metrics.width < CardMetrics.design.width)
    #expect(fitted.metrics.width > CardMetrics.minimumWidth)
    #expect(fitted.size.width <= area.width)
    let rightEdge = try #require(fitted.cards.map(\.rect.maxX).max())
    #expect(rightEdge <= area.width)
    let columns = Set(fitted.cards.filter { game.layout.tableau.contains($0.pile) }.map(\.pile))
    #expect(columns.count == game.layout.tableau.count)
}

@Test func unreadablySmallScaleScrollsInstead() throws {
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 1))
    let area = CGSize(width: 480, height: 360)
    let fitted = TableGeometry.fitted(game: game, area: area)
    #expect(abs(fitted.metrics.width - CardMetrics.minimumWidth) < 0.05)
    #expect(fitted.size.width > area.width)
}

@Test func cardAspectRatioAndCascadeStayProportional() throws {
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 1))
    let fitted = TableGeometry.fitted(game: game, area: CGSize(width: 1450, height: 900))
    let designRatio = CardMetrics.design.width / CardMetrics.design.height
    #expect(abs(fitted.metrics.width / fitted.metrics.height - designRatio) < 0.000_1)
    #expect(abs(fitted.metrics.fanUp / fitted.metrics.width - CardMetrics.design.fanUp / CardMetrics.design.width) < 0.000_1)
    #expect(abs(fitted.metrics.fanDown / fitted.metrics.height - CardMetrics.design.fanDown / CardMetrics.design.height) < 0.000_1)
    #expect(abs(fitted.metrics.gap / fitted.metrics.width - CardMetrics.design.gap / CardMetrics.design.width) < 0.000_1)

    let design = TableGeometry.build(game: game, metrics: .design)
    let pile = try #require(game.layout.tableau.first { pile in
        design.cards.filter { $0.pile == pile }.count >= 3
    })
    let designStep = try cascadeStep(in: design, pile: pile)
    let fittedStep = try cascadeStep(in: fitted, pile: pile)
    #expect(abs(fittedStep / designStep - fitted.metrics.scale) < 0.01)
}

@Test func scaledLayoutsMatchTheDesignProportions() throws {
    let area = CGSize(width: 1280, height: 820)
    for id in ["klondike", "freecell", "spider-4", "double-russian-solitaire", "pyramid", "tripeaks", "clock", "accordion", "montana", "royal-marriage"] {
        let game = try #require(GameCatalog.make(id: id, dealNumber: 1))
        let design = TableGeometry.build(game: game, metrics: .design)
        let fitted = TableGeometry.fitted(game: game, area: area)
        let scale = fitted.metrics.scale
        #expect(abs(fitted.metrics.width / fitted.metrics.height - CardMetrics.design.width / CardMetrics.design.height) < 0.000_1)
        #expect(abs(fitted.size.width - design.size.width * scale) < 0.75, "board width \(id)")
        #expect(abs(fitted.size.height - design.size.height * scale) < 0.75, "board height \(id)")
        for card in design.cards {
            let scaled = try #require(fitted.cards.first { $0.cardID == card.cardID })
            #expect(abs(scaled.rect.minX - card.rect.minX * scale) < 0.75, "x \(id) card \(card.cardID)")
            #expect(abs(scaled.rect.minY - card.rect.minY * scale) < 0.75, "y \(id) card \(card.cardID)")
            #expect(abs(scaled.rect.width - card.rect.width * scale) < 0.75, "w \(id)")
            #expect(abs(scaled.rect.height - card.rect.height * scale) < 0.75, "h \(id)")
        }
        if fitted.metrics.width > CardMetrics.minimumWidth + 0.5 {
            #expect(fitted.size.width <= area.width + 0.5, "fit width \(id)")
            #expect(fitted.size.height <= area.height + 0.5, "fit height \(id)")
        }
    }
}

@Test func tallerBasisKeepsCardsFromGrowingWithoutBound() throws {
    let game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
    let area = CGSize(width: 2000, height: 700)
    let low = TableGeometry.fitted(game: game, area: area, basisHeight: 400)
    let high = TableGeometry.fitted(game: game, area: area, basisHeight: 800)
    #expect(low.metrics.width > high.metrics.width)
    #expect(abs(low.metrics.width / low.metrics.height - high.metrics.width / high.metrics.height) < 0.000_1)
}

@Test func openingSidebarUsesTheVisibleColumnWhileItStillOverhangs() {
    let wide = TableColumnSpan(visibleWidth: 1200, columnWidth: 1200)
    #expect(wide.layoutWidth(proposed: 1200) == 1200)

    // The column keeps its old width and slides right. SwiftUI still proposes 1200.
    let mid = TableColumnSpan(visibleWidth: 980, columnWidth: 1200)
    #expect(mid.layoutWidth(proposed: 1200) == 980)
    let almost = TableColumnSpan(visibleWidth: 960, columnWidth: 1200)
    #expect(almost.layoutWidth(proposed: 1200) == 960)

    // Once the column frame catches up, the proposal wins again.
    let settled = TableColumnSpan(visibleWidth: 949, columnWidth: 949)
    #expect(settled.layoutWidth(proposed: 949) == 949)
    #expect(settled.layoutWidth(proposed: 1200) == 1200)
}

@Test func openingSlideKeepsTheVisibleWidthAfterTheColumnFrameCatchesUp() {
    let open = TableColumnSpan(visibleWidth: 1000, columnWidth: 1200)
    #expect(open.isOpeningSlide)
    #expect(open.displayWidth(proposed: 1200, followVisible: false) == 1000)

    // The column frame has snapped to the visible width, but SwiftUI still proposes the old width.
    let snapped = TableColumnSpan(visibleWidth: 960, columnWidth: 960)
    #expect(snapped.isOpeningSlide == false)
    #expect(snapped.layoutWidth(proposed: 1200) == 1200)
    #expect(snapped.displayWidth(proposed: 1200, followVisible: true) == 960)
    #expect(snapped.displayWidth(proposed: 960, followVisible: false) == 960)

    let follow = TableColumnSpan.nextFollowVisible(followVisible: false, previous: nil, next: open)
    #expect(follow)
    let still = TableColumnSpan.nextFollowVisible(followVisible: true, previous: open, next: snapped)
    #expect(still)
    let closed = TableColumnSpan(visibleWidth: 1200, columnWidth: 1200)
    let released = TableColumnSpan.nextFollowVisible(followVisible: true, previous: snapped, next: closed)
    #expect(released == false)
}

@MainActor
@Test func staleProposalDoesNotPopTheTableBackToFullWidth() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-span-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.noteColumnSpan(TableColumnSpan(visibleWidth: 1200, columnWidth: 1200))
    #expect(model.tableWidth(proposed: 1200) == 1200)

    model.noteColumnSpan(TableColumnSpan(visibleWidth: 1000, columnWidth: 1200))
    #expect(model.followOpeningWidth)
    #expect(model.tableWidth(proposed: 1200) == 1000)

    model.noteColumnSpan(TableColumnSpan(visibleWidth: 960, columnWidth: 960))
    #expect(model.followOpeningWidth)
    #expect(model.tableWidth(proposed: 1200) == 960)

    model.noteProposedWidth(960)
    #expect(model.followOpeningWidth == false)
    #expect(model.tableWidth(proposed: 960) == 960)

    model.noteColumnSpan(TableColumnSpan(visibleWidth: 1100, columnWidth: 1100))
    #expect(model.followOpeningWidth == false)
    #expect(model.tableWidth(proposed: 1100) == 1100)
}

@Test func tableMotionEasesInAndOutWithoutGettingShorter() {
    #expect(TableMotion.flightDuration >= 0.34)
    #expect(TableMotion.settleDuration >= 0.24)
    #expect(TableMotion.fadeDuration >= 0.40)
    #expect(TableMotion.reflowDuration >= 0.50)
    #expect(TableMotion.replayStep >= 0.15)
    #expect(TableMotion.flightHold + 0.001 >= TableMotion.flightDuration)
}

@Test func closingSidebarAndResizeKeepTheProposedWidth() {
    let growing = TableColumnSpan(visibleWidth: 1130, columnWidth: 1130)
    #expect(growing.layoutWidth(proposed: 1130) == 1130)
    let resized = TableColumnSpan(visibleWidth: 1600, columnWidth: 1600)
    #expect(resized.layoutWidth(proposed: 1600) == 1600)
    let closed = TableColumnSpan(visibleWidth: 1200, columnWidth: 1200)
    #expect(closed.layoutWidth(proposed: 1200) == 1200)
}

@Test func layoutAnchorIgnoresCascadeGrowthUntilTheNextDeal() {
    var anchor = LayoutAnchor()
    anchor.note(gameID: "double-russian-solitaire", dealNumber: 3, designHeight: 524)
    anchor.note(gameID: "double-russian-solitaire", dealNumber: 3, designHeight: 860)
    #expect(anchor.height == 524)
    anchor.note(gameID: "double-russian-solitaire", dealNumber: 4, designHeight: 530)
    #expect(anchor.height == 530)
    anchor.note(gameID: "klondike", dealNumber: 4, designHeight: 380, reset: true)
    #expect(anchor.height == 380)
}

@Test func saveAspectImageCoversTheTableAndKeepsItsRatio() {
    let image = CGSize(width: 1440, height: 906.75)
    let windowed = CGSize(width: 950, height: 700)
    let cover = TableTileFrame.cover(imageSize: image, bounds: windowed)
    #expect(cover.minX <= 0.01)
    #expect(cover.minY <= 0.01)
    #expect(cover.maxX >= windowed.width - 0.01)
    #expect(cover.maxY >= windowed.height - 0.01)
    #expect(abs(cover.height - windowed.height) < 0.01)
    #expect(cover.width > windowed.width)
    #expect(abs(cover.width / cover.height - image.width / image.height) < 0.001)

    let wide = CGSize(width: 2000, height: 700)
    let wideCover = TableTileFrame.cover(imageSize: image, bounds: wide)
    #expect(abs(wideCover.width - wide.width) < 0.01)
    #expect(wideCover.height > wide.height)
    #expect(wideCover.minY < 0)
    #expect(wideCover.maxY > wide.height)

    let tall = CGSize(width: 800, height: 1100)
    let tallCover = TableTileFrame.cover(imageSize: image, bounds: tall)
    #expect(abs(tallCover.height - tall.height) < 0.01)
    #expect(tallCover.width > tall.width)
    #expect(covers(tallCover, tall))
}

@MainActor
@Test func forestBackgroundHasNoFeltBandsAndATileStillRepeats() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let forestImage = NSImage(size: NSSize(width: 320, height: 180), flipped: false) { rect in
        NSColor(calibratedRed: 0.12, green: 0.22, blue: 0.65, alpha: 1).setFill()
        NSRect(x: 0, y: rect.height / 2, width: rect.width, height: rect.height / 2).fill()
        NSColor(calibratedRed: 0.78, green: 0.34, blue: 0.14, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: rect.width, height: rect.height / 2).fill()
        return true
    }
    let woodImage = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
        NSColor(calibratedRed: 0.56, green: 0.34, blue: 0.18, alpha: 1).setFill()
        rect.fill()
        return true
    }
    let size = CGSize(width: 950, height: 700)

    let felt = try render(FeltBackground(theme: .classicGreen, tile: nil, scale: .tile), size: size)
    let covered = try render(FeltBackground(theme: .classicGreen, tile: forestImage, scale: .aspect), size: size)
    let tiled = try render(FeltBackground(theme: .classicGreen, tile: woodImage, scale: .tile), size: size)

    let feltTop = sample(felt, x: felt.width / 2, y: 8)
    let top = sample(covered, x: covered.width / 2, y: 8)
    let bottom = sample(covered, x: covered.width / 2, y: covered.height - 9)
    #expect(distance(top, feltTop) > 40, "top band is still the felt \(top) vs \(feltTop)")
    #expect(distance(top, bottom) > 20, "top and bottom are the same felt band \(top)")

    let feltCorner = sample(felt, x: 8, y: 8)
    let woodCorner = sample(tiled, x: 8, y: 8)
    let woodRepeat = sample(tiled, x: 8, y: 8 + Int(woodImage.size.height))
    #expect(distance(woodCorner, feltCorner) > 40)
    #expect(distance(woodCorner, woodRepeat) < 8, "tile did not repeat \(woodCorner) vs \(woodRepeat)")
}

private func covers(_ rect: CGRect, _ bounds: CGSize) -> Bool {
    rect.minX <= 0.01 && rect.minY <= 0.01 && rect.maxX >= bounds.width - 0.01 && rect.maxY >= bounds.height - 0.01
}

@MainActor
private func render(_ view: some View, size: CGSize) throws -> CGImage {
    let framed = view.frame(width: size.width, height: size.height)
    let renderer = ImageRenderer(content: framed)
    renderer.scale = 1
    renderer.proposedSize = ProposedViewSize(width: size.width, height: size.height)
    return try #require(renderer.cgImage)
}

private func sample(_ image: CGImage, x: Int, y: Int) -> (Int, Int, Int, Int) {
    let data = image.dataProvider!.data! as Data
    let offset = y * image.bytesPerRow + x * (image.bitsPerPixel / 8)
    return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]), Int(data[offset + 3]))
}

private func distance(_ lhs: (Int, Int, Int, Int), _ rhs: (Int, Int, Int, Int)) -> Int {
    abs(lhs.0 - rhs.0) + abs(lhs.1 - rhs.1) + abs(lhs.2 - rhs.2)
}

private func cascadeStep(in geometry: TableGeometry, pile: Int) throws -> CGFloat {
    let cards = geometry.cards.filter { $0.pile == pile }.sorted { $0.index < $1.index }
    let upper = try #require(cards.first)
    let lower = try #require(cards.dropFirst().first)
    return lower.rect.minY - upper.rect.minY
}
