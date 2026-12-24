import CoreGraphics
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite(.serialized)
struct AllVariantsBoundsAuditTests {

    @Test func all220VariantsFitStrictlyInsideVisibleViewportAcrossSizesAndSpacings() throws {
        let all = GameCatalog.allMetadata
        #expect(all.count == 220)

        let areas: [(label: String, size: CGSize)] = [
            ("1280x800-closed", CGSize(width: 1280, height: 800)),
            ("988x800-sidebar", CGSize(width: 988, height: 800)),
            ("960x640-closed", CGSize(width: 960, height: 640)),
            ("668x640-sidebar", CGSize(width: 668, height: 640)),
        ]

        var failures: [String] = []

        for meta in all {
            let game = try #require(GameCatalog.make(id: meta.id, dealNumber: 1), "Missing game \(meta.id)")
            for spacing in CardSpacing.allCases {
                for (label, area) in areas {
                    let geom = TableGeometry.fitted(game: game, area: area, spacing: spacing)
                    let tag = "\(meta.id) [\(label), \(spacing.rawValue)]"

                    if geom.size.width > area.width + 0.5 {
                        failures.append("\(tag): board width \(geom.size.width) exceeds viewport \(area.width)")
                        continue
                    }
                    if geom.size.height > area.height + 0.5 {
                        failures.append("\(tag): board height \(geom.size.height) exceeds viewport \(area.height)")
                        continue
                    }

                    // Every non-empty pile must be placed in slots.
                    let placedPiles = Set(geom.slots.map(\.pile))
                    for (idx, pile) in game.state.piles.enumerated() where !pile.cards.isEmpty {
                        if !placedPiles.contains(idx) {
                            failures.append("\(tag): non-empty pile \(idx) (\(pile.kind)) missing from geometry")
                        }
                    }

                    // Every non-zero slot must lie strictly inside the visible viewport with comfortable margin.
                    let marginFloor: CGFloat = 4
                    for slot in geom.slots where slot.rect.width > 0 && slot.rect.height > 0 {
                        if slot.rect.minX < marginFloor || slot.rect.minY < marginFloor ||
                           slot.rect.maxX > area.width - marginFloor || slot.rect.maxY > area.height - marginFloor {
                            failures.append("\(tag): slot \(slot.pile) rect \(slot.rect) outside \(area)")
                        }
                    }

                    // Every card must lie strictly inside the visible viewport with comfortable margin.
                    for card in geom.cards {
                        if card.rect.minX < marginFloor || card.rect.minY < marginFloor ||
                           card.rect.maxX > area.width - marginFloor || card.rect.maxY > area.height - marginFloor {
                            failures.append("\(tag): card \(card.cardID) rect \(card.rect) outside \(area)")
                        }
                    }
                }
            }
        }

        if !failures.isEmpty {
            let preview = failures.prefix(20).joined(separator: "\n")
            Issue.record("\(failures.count) layout bound violation(s):\n\(preview)")
        }
    }

    @Test func all220VariantsKeepDealOriginAndPileBadgesInsideViewport() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-bounds-scene-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        model.setCardSpacing(.relaxed)

        let area = CGSize(width: 988, height: 800)
        model.updateTableArea(area)

        var failures: [String] = []
        for meta in GameCatalog.allMetadata {
            let game = try #require(GameCatalog.make(id: meta.id, dealNumber: 1))
            model.installGame(game)
            let scene = TableCanvas.buildMetalScene(model: model, area: area)

            if let origin = scene.dealOrigin {
                if origin.x < 0 || origin.y < 0 || CGFloat(origin.x) > area.width || CGFloat(origin.y) > area.height {
                    failures.append("\(meta.id): dealOrigin \(origin) outside \(area)")
                }
            }

            for badge in scene.pileBadges {
                if badge.center.x < 0 || badge.center.y < 0 ||
                   CGFloat(badge.center.x) > area.width || CGFloat(badge.center.y) > area.height {
                    failures.append("\(meta.id): pile badge '\(badge.text)' at \(badge.center) outside \(area)")
                }
            }
        }

        if !failures.isEmpty {
            Issue.record("\(failures.count) scene bound violation(s):\n\(failures.prefix(20).joined(separator: "\n"))")
        }
    }
}

