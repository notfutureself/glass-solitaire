import AppKit
import Foundation
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// Centered alert panel that replaced the left-aligned system NSAlert. Headless: source wiring
/// and SwiftUI views drawn offscreen with ImageRenderer. No window is ordered front.
@MainActor
@Suite("Centered alerts (headless)")
struct CenteredAlertTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func source(_ relative: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent(relative), encoding: .utf8)
    }

    @Test func noUserFacingNSAlertRemains() throws {
        let dir = Self.repoRoot.appendingPathComponent("Sources")
        let files = try #require(FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            if text.contains("NSAlert(") { offenders.append(url.lastPathComponent) }
        }
        #expect(offenders.isEmpty, "NSAlert still used in \(offenders)")
    }

    @Test func formerAlertCallSitesUseTheCenteredAlert() throws {
        let diagnostics = try Self.source("Sources/GlassSolitaireApp/DiagnosticsExport.swift")
        #expect(diagnostics.components(separatedBy: "CenteredAlert.run(").count - 1 == 2)
        #expect(diagnostics.contains("diagnostics.offAlert.exportSnapshot"))
        #expect(diagnostics.contains("kind: .cancel"))
        let model = try Self.source("Sources/GlassSolitaireApp/AppModel.swift")
        #expect(model.contains("settings.customTableImageErrorTitle"))
        #expect(model.contains("CenteredAlert.run("))
        let history = try Self.source("Sources/GlassSolitaireApp/MoveHistoryView.swift")
        #expect(history.contains("CenteredAlert.run("))
    }

    @Test func centeredAlertNeverOpensAWindowDuringTests() {
        #expect(WhatsNewRelease.isRunningTests)
        let before = NSApp.windows.count
        let choice = CenteredAlert.run(
            title: "T",
            buttons: [
                CenteredAlertButton(title: "A", kind: .default),
                CenteredAlertButton(title: "B"),
                CenteredAlertButton(title: "C", kind: .cancel),
            ]
        )
        #expect(choice == 2)
        #expect(NSApp.windows.count == before)
    }

    @Test func okLabelIsLocalized() {
        #expect(StringCatalog.text("alert.ok", .en) == "OK")
        #expect(StringCatalog.text("alert.ok", .ptBR) == "OK")
    }

    private func inkBounds(_ rep: NSBitmapImageRep, top: Int, bottom: Int) -> (Int, Int) {
        var minX = rep.pixelsWide, maxX = -1
        for y in top..<bottom {
            for x in 0..<rep.pixelsWide {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let lum = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
                if c.alphaComponent > 0.5 && lum < 0.85 {
                    minX = min(minX, x)
                    maxX = max(maxX, x)
                }
            }
        }
        return (minX, maxX)
    }

    @Test func diagnosticsAlertDrawsCenteredInBothLanguages() throws {
        for language in [CatalogLanguage.en, .ptBR] {
            let view = CenteredAlertView(
                title: StringCatalog.text("diagnostics.offAlert.title", language),
                message: StringCatalog.text("diagnostics.offAlert.message", language),
                buttons: [
                    CenteredAlertButton(title: StringCatalog.text("diagnostics.offAlert.exportSnapshot", language), kind: .default),
                    CenteredAlertButton(title: StringCatalog.text("diagnostics.offAlert.openSettings", language)),
                    CenteredAlertButton(title: StringCatalog.text("diagnostics.offAlert.cancel", language), kind: .cancel),
                ],
                choose: { _ in }
            ).background(Color.white)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            let rep = NSBitmapImageRep(cgImage: image)
            let width = rep.pixelsWide
            let height = rep.pixelsHigh
            #expect(width == 600)
            // Icon band at the top and the title band under it: content centered horizontally.
            for (top, bottom) in [(0, height * 25 / 100), (height * 25 / 100, height * 36 / 100)] {
                let (minX, maxX) = inkBounds(rep, top: top, bottom: bottom)
                #expect(maxX > minX)
                let center = Double(minX + maxX) / 2
                #expect(abs(center - Double(width) / 2) < Double(width) * 0.06, "\(language) band \(top) center \(center) of \(width)")
            }
            if let png = rep.representation(using: .png, properties: [:]) {
                let out = FileManager.default.temporaryDirectory.appendingPathComponent("centered-alert-\(language).png")
                try? png.write(to: out)
            }
        }
    }

    @Test func singleButtonAlertDrawsCentered() throws {
        let view = CenteredAlertView(
            title: StringCatalog.text("settings.customTableImageErrorTitle", .ptBR),
            message: StringCatalog.text("settings.customTableImageErrorMessage", .ptBR),
            buttons: [CenteredAlertButton(title: "OK", kind: .default)],
            choose: { _ in }
        ).background(Color.white)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        let rep = NSBitmapImageRep(cgImage: image)
        let (minX, maxX) = inkBounds(rep, top: 0, bottom: rep.pixelsHigh * 25 / 100)
        #expect(maxX > minX)
        #expect(abs(Double(minX + maxX) / 2 - Double(rep.pixelsWide) / 2) < Double(rep.pixelsWide) * 0.06)
    }

    @Test func noSystemAlertOrConfirmationDialogRemains() throws {
        let dir = Self.repoRoot.appendingPathComponent("Sources")
        let files = try #require(FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            if text.contains(".alert(") || text.contains(".confirmationDialog(") {
                offenders.append(url.lastPathComponent)
            }
        }
        #expect(offenders.isEmpty, "system alert still used in \(offenders)")
    }

    @Test func centeredAlertUsesNativeSheetAnimation() throws {
        let alert = try Self.source("Sources/GlassSolitaireApp/CenteredAlert.swift")
        #expect(alert.contains("parent.beginSheet(panel)"))
        #expect(alert.contains("parent.endSheet(panel, returnCode: code)"))
        // The sheet path never orders the panel out by hand; only the fallback panel does.
        #expect(alert.components(separatedBy: "panel.orderOut(nil)").count - 1 == 1)
        #expect(alert.contains("panel.animationBehavior = .alertPanel"))
        let sheetPath = try #require(alert.range(of: "parent.beginSheet(panel)"))
        let fallback = try #require(alert.range(of: "panel.animationBehavior = .alertPanel"))
        let between = alert[sheetPath.upperBound..<fallback.lowerBound]
        #expect(!between.contains("orderOut"))
    }

    @Test func formerSwiftUIDialogsAreCenteredSheets() throws {
        let app = try Self.source("Sources/GlassSolitaireApp/GlassSolitaireApp.swift")
        #expect(app.contains(".sheet(isPresented: $model.confirmSolverCancel)"))
        #expect(app.contains(".sheet(isPresented: $model.confirmDealAction)"))
        // Solver interruption, replacement confirmation, and leaving the solver's solution path.
        #expect(app.contains("get: { model.solverPathLostAlert != nil }"))
        #expect(app.components(separatedBy: "CenteredAlertView(").count - 1 == 3)
        #expect(app.contains("model.solverDialogDismissed()"))
        let settings = try Self.source("Sources/GlassSolitaireApp/SoundSettingsView.swift")
        #expect(settings.contains(".sheet(isPresented: $confirmsEraseLocalData)"))
        #expect(settings.contains("kind: .destructive"))
        let alert = try Self.source("Sources/GlassSolitaireApp/CenteredAlert.swift")
        #expect(alert.contains(".foregroundStyle(.red)"))
    }

    @Test func destructiveConfirmationDrawsCentered() throws {
        for language in [CatalogLanguage.en, .ptBR] {
            let view = CenteredAlertView(
                title: StringCatalog.text("settings.eraseLocalData.title", language),
                message: StringCatalog.text("settings.eraseLocalData.message", language),
                buttons: [
                    CenteredAlertButton(title: StringCatalog.text("settings.eraseLocalData.confirm", language), kind: .destructive),
                    CenteredAlertButton(title: StringCatalog.text("settings.eraseLocalData.cancel", language), kind: .cancel),
                ],
                choose: { _ in }
            ).background(Color.white)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            let rep = NSBitmapImageRep(cgImage: image)
            let (minX, maxX) = inkBounds(rep, top: 0, bottom: rep.pixelsHigh * 25 / 100)
            #expect(maxX > minX)
            #expect(abs(Double(minX + maxX) / 2 - Double(rep.pixelsWide) / 2) < Double(rep.pixelsWide) * 0.06)
            if let png = rep.representation(using: .png, properties: [:]) {
                let out = FileManager.default.temporaryDirectory.appendingPathComponent("erase-alert-\(language).png")
                try? png.write(to: out)
            }
        }
    }
}
