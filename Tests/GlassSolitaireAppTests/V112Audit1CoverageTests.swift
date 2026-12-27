import AppKit
import Foundation
import Metal
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// Pre-release audit 1 for v1.1.2: regression coverage for the behaviors checked by eye
/// that had no regression test yet. Everything here is headless: source wiring, offscreen Metal
/// renders, and SwiftUI views drawn with ImageRenderer. No window is ordered front.
@MainActor
@Suite("Glass Solitaire v1.1.2 audit 1 coverage (headless)")
struct V112Audit1CoverageTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func source(_ relative: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent(relative), encoding: .utf8)
    }

    // MARK: - Blue Liquid Glass sidebar buttons

    @Test func everySidebarCommandUsesTheBlueProminentGlassStyle() throws {
        let browser = try Self.source("Sources/GlassSolitaireApp/BrowserView.swift")
        // TextCommand draws every current-game and solver command (Check This Deal, Find Solvable Deals, ...).
        let commandStart = try #require(browser.range(of: "private struct TextCommand: View"))
        let commandBody = browser[commandStart.lowerBound...].prefix(900)
        #expect(commandBody.contains(".sidebarButtonChrome(prominent: true)"))
        #expect(!commandBody.contains(".sidebarButtonChrome(prominent: prominent)"))
        #expect(!commandBody.contains(".sidebarButtonChrome(prominent: false)"))
        // Surprise Me on the Games page.
        let surprise = try #require(browser.range(of: "FrameMarker(name: \"sidebar.surprise\")"))
        let before = browser[..<surprise.lowerBound].suffix(400)
        #expect(before.contains(".sidebarButtonChrome(prominent: true)"))
        // The prominent branch is the native blue Liquid Glass style.
        let chrome = try #require(browser.range(of: "func sidebarButtonChrome(prominent: Bool)"))
        let chromeBody = browser[chrome.lowerBound...].prefix(500)
        #expect(chromeBody.contains(".buttonStyle(.glassProminent)"))
        #expect(browser.contains("title: model.text(\"solver.check\")"))
        #expect(browser.contains("TextCommand(title: model.text(\"solvable.find\")"))
    }

    @Test func prominentSidebarChromeDrawsBlueAndDisabledChromeDims() throws {
        let enabled = try #require(Self.chromeSample(enabled: true))
        let disabled = try #require(Self.chromeSample(enabled: false))
        #expect(enabled.blueShare > 0.5, "enabled prominent chrome blue share \(enabled.blueShare)")
        #expect(disabled.blueShare < enabled.blueShare * 0.6, "disabled \(disabled.blueShare) vs enabled \(enabled.blueShare)")
    }

    struct ChromeSample { var blueShare: Double }

    static func chromeSample(enabled: Bool) -> ChromeSample? {
        let renderer = ImageRenderer(
            content: Button("Sample") {}
                .sidebarButtonChrome(prominent: true)
                .disabled(!enabled)
                .frame(width: 220)
                .padding(8)
        )
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(width: 236, height: 64)
        guard let image = renderer.cgImage else { return nil }
        let rep = NSBitmapImageRep(cgImage: image)
        var accent = 0
        var counted = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.15 else { continue }
                counted += 1
                if color.blueComponent > color.redComponent + 0.08, color.blueComponent > color.greenComponent, color.blueComponent > 0.32 {
                    accent += 1
                }
            }
        }
        guard counted > 0 else { return nil }
        return ChromeSample(blueShare: Double(accent) / Double(counted))
    }

    @Test func findSolvableDealsHasNoEllipsisAnywhereInTheAppOrHelp() throws {
        for language in [CatalogLanguage.en, CatalogLanguage.ptBR] {
            let label = StringCatalog.text("solvable.find", language)
            #expect(!label.hasSuffix("…") && !label.hasSuffix("..."), "\(language): \(label)")
        }
        for relative in [
            "Sources/GlassSolitaireApp/HelpStrings.swift",
            "Sources/GlassSolitaireEngine/Localization/StringCatalog.swift",
            "Sources/GlassSolitaireApp/BrowserView.swift",
            "Sources/GlassSolitaireApp/GlassSolitaireApp.swift"
        ] {
            let text = try Self.source(relative)
            #expect(!text.contains("Find Solvable Deals…") && !text.contains("Find Solvable Deals..."), "ellipsis in \(relative)")
        }
    }

    // MARK: - Solver strategy picker and About > Algorithms

    @Test func solverPaneShowsTheStrategyPickerAndItsNote() throws {
        let browser = try Self.source("Sources/GlassSolitaireApp/BrowserView.swift")
        #expect(browser.contains(".accessibilityIdentifier(\"sidebar.solver.strategy\")"))
        #expect(browser.contains(".accessibilityIdentifier(\"sidebar.solver.strategyNote\")"))
        for strategy in ["automatic", "exact", "heuristic"] {
            #expect(browser.contains("Text(model.text(\"solver.strategy.\(strategy)\")).tag(SolverStrategy.\(strategy))"))
        }
        #expect(browser.contains("model.setSolverStrategy(value)"))
    }

    @Test func aboutAlgorithmsDescribesTheHeuristicSolver() throws {
        let about = try Self.source("Sources/GlassSolitaireApp/AboutView.swift")
        for key in ["about.algo.heuristic.heading", "about.algo.heuristic.p1", "about.algo.future"] {
            #expect(about.contains("\"\(key)\""), "About > Algorithms misses \(key)")
        }
    }

    // MARK: - Solvable search indicator

    @Test func searchIndicatorIsCenteredOnTheStatusLineAndRespectsReduceMotion() throws {
        let browser = try Self.source("Sources/GlassSolitaireApp/BrowserView.swift")
        let row = try #require(browser.range(of: "SolvableSearchIndicator(model: model)"))
        let before = browser[..<row.lowerBound].suffix(120)
        #expect(before.contains("HStack(alignment: .center, spacing: 6)"), "indicator row should center vertically")
        let start = try #require(browser.range(of: "private struct SolvableSearchIndicator: View"))
        let end = try #require(browser.range(of: "struct SolvableSearchSheet"))
        let body = browser[start.lowerBound..<end.lowerBound]
        #expect(body.contains("@Environment(\\.accessibilityReduceMotion)"))
        #expect(body.contains("pulse && !reduceMotion"))
        #expect(body.contains("anchor: .center"))
        #expect(body.contains(".animation(reduceMotion ? nil"))
        #expect(body.contains("symbolEffect(.bounce, value: reduceMotion ? 0 : 1)"))
        #expect(body.contains("Image(systemName: \"sparkle\")"))
        #expect(body.contains("Image(systemName: \"checkmark.seal.fill\")"))
        #expect(body.contains("Image(systemName: \"cloud.drizzle\")"))
        #expect(body.contains(".frame(width: 16, height: 16, alignment: .center)"))
        // The sparkle only fires while searching and only when the found count grows.
        #expect(body.contains("guard model.solvableSearchRunning, new > old else { return }"))
    }

    @Test func indicatorStateFollowsTheModelThroughASearch() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-audit1-ind-\(UUID().uuidString)", isDirectory: true)
        let suite = "io.glasssolitaire.tests.audit1.ind.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: dir); defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(storeDirectory: dir, defaults: defaults)
        #expect(model.solvableSearchIndicatorState == .idle)
        model.solvableSearchRunning = true
        #expect(model.solvableSearchIndicatorState == .searching)
        model.solvableSearchRunning = false
        model.solvableSearchStopped = true
        model.solvableSearchBaseline = 3
        model.solvableSearchFound = 5
        model.solvableSearchCancelled = false
        #expect(model.solvableSearchIndicatorState == .finishedFound)
        model.solvableSearchFound = 3
        #expect(model.solvableSearchIndicatorState == .finishedEmpty)
        model.solvableSearchCancelled = true
        #expect(model.solvableSearchIndicatorState == .cancelled)
    }

    // MARK: - Centered update result sheet

    @Test func manualUpdateResultIsACenteredSheetNotAnAlert() throws {
        let app = try Self.source("Sources/GlassSolitaireApp/GlassSolitaireApp.swift")
        #expect(app.contains("UpdateCheckResultSheet(model: model, outcome: outcome)"))
        let checker = try Self.source("Sources/GlassSolitaireApp/ReleaseUpdateChecker.swift")
        #expect(!checker.contains("NSAlert()"))
        let start = try #require(checker.range(of: "struct UpdateCheckResultSheet: View"))
        let body = checker[start.lowerBound...]
        #expect(body.contains("VStack(alignment: .center, spacing: 12)"))
        #expect(body.components(separatedBy: ".multilineTextAlignment(.center)").count - 1 >= 2)
    }

    @Test func updateResultSheetDrawsItsContentCentered() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-audit1-sheet-\(UUID().uuidString)", isDirectory: true)
        let suite = "io.glasssolitaire.tests.audit1.sheet.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: dir); defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(storeDirectory: dir, defaults: defaults)
        model.setLanguage(.en)
        for outcome in [UpdateCheckOutcome.upToDate, .failed] {
            let renderer = ImageRenderer(content: UpdateCheckResultSheet(model: model, outcome: outcome).background(Color.white))
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            let rep = NSBitmapImageRep(cgImage: image)
            let width = rep.pixelsWide
            let height = rep.pixelsHigh
            #expect(width > 200 && height > 200)
            // Rows: icon at the top, then title, message, and the button.
            let bands = [(0, height * 35 / 100), (height * 35 / 100, height * 62 / 100), (height * 62 / 100, height)]
            for (top, bottom) in bands {
                var minX = width, maxX = -1
                for y in top..<bottom {
                    for x in 0..<width {
                        guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                        let lum = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
                        if c.alphaComponent > 0.5 && lum < 0.85 {
                            minX = min(minX, x)
                            maxX = max(maxX, x)
                        }
                    }
                }
                try #require(maxX >= 0, "band \(top)-\(bottom) has no content")
                let center = Double(minX + maxX) / 2
                let middle = Double(width - 1) / 2
                #expect(abs(center - middle) <= Double(width) * 0.06, "band \(top)-\(bottom) center \(center) vs \(middle), span \(minX)-\(maxX)")
            }
        }
    }

    // MARK: - Shaders: Frisco ink smoothing and the full-screen RT hairline

    @Test func shaderKeepsTheV112InkSmoothingAndFeltHairlineFixes() throws {
        let shader = try Self.source("Sources/GlassSolitaireApp/Shaders/CardTableShaders.metal")
        #expect(shader.contains("float inkFootprint = fwidth(ink);"))
        #expect(shader.contains("float inkAA = clamp(inkFootprint * 1.6, 0.12, 0.34);"))
        #expect(shader.contains("float rimCalm = mix(1.0, 0.22, thinInk);"))
        #expect(shader.contains("float specCalm = mix(1.0, 0.30, thinInk);"))
        #expect(!shader.contains("float inkAA = max(fwidth(ink) * 0.75, 0.06);"))
        #expect(shader.contains("normalize(float3(cos(ang) * 0.35, sin(ang) * 0.35, 0.94))"))
        #expect(!shader.contains("normalize(float3(cos(ang) * 0.75, sin(ang) * 0.75, 0.66))"))
        #expect(shader.contains("profile = (sd < 0.0) ? 1.0 : exp(-outside / 4.5);"))
        #expect(!shader.contains("profile = (sd < 0.0) ? 0.0 : exp(-outside / 4.5);"))
    }

    static func luminance(_ b: [UInt8], _ w: Int, _ x: Int, _ y: Int) -> Double {
        let i = (y * w + x) * 4
        return 0.2126 * Double(b[i + 2]) / 255 + 0.7152 * Double(b[i + 1]) / 255 + 0.0722 * Double(b[i]) / 255
    }

    /// Full-screen sized offscreen render of a thick resting stock pile, with and without Ray Tracing.
    /// The old half-resolution felt lighting left a dark hairline on the felt just outside the
    /// left and top edges of thick piles only when the cards were large.
    @Test func fullScreenRayTracingLeavesNoDarkHairlineBesideAThickPile() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = try MetalTableRenderer(device: device)
        guard renderer.supportsRayTracing else { return }
        let pw = 3420, ph = 2146
        let ppp: Float = 2
        let pts = CGSize(width: CGFloat(pw) / CGFloat(ppp), height: CGFloat(ph) / CGFloat(ppp))
        let theme = FeltTheme.allCases[0]
        let atlas = try V111CoverageAuditTests.atlas(renderer, theme: theme)
        let uniforms = FeltUniforms.make(theme: theme, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: pts, pixelsPerPoint: CGFloat(ppp))
        let scale: Float = 1.9
        let size = SIMD2<Float>(86 * scale, 120 * scale)
        let center = SIMD2<Float>(Float(pts.width) * 0.25, Float(pts.height) * 0.35)
        var cards: [CardInstance] = []
        for var edge in PileStackVolume.makeEdgeSlices(slotCenter: center, cardSize: size, cornerRadius: 8 * scale, cardScale: scale, restingCount: 20, pileIndex: 0) {
            edge.flags |= CardInstance.flagGlassEdge
            edge.motionPad = 20
            cards.append(edge)
        }
        cards.append(CardInstance(center: center, size: size, cornerRadius: 8 * scale, sliceIndex: CardSliceLayout.backSlice, cardScale: scale, flags: 0, cardID: 1, faceSlice: 0, flipAngle: .pi))

        func render(rayTracing: Bool) throws -> [UInt8] {
            let glass = GlassAppearance(glow: .goldenGate, rayTracing: rayTracing)
            return try #require(renderer.renderOffscreen(uniforms: uniforms, tile: nil, cards: cards, cardAtlas: atlas, pixelWidth: pw, pixelHeight: ph, glass: glass))
        }
        let rt = try render(rayTracing: true)
        let plain = try render(rayTracing: false)

        // Card bounds in pixels (origin top-left, matching the texture rows).
        let left = Int(((center.x - size.x / 2) * ppp).rounded())
        let top = Int(((center.y - size.y / 2) * ppp).rounded())
        let bottom = Int(((center.y + size.y / 2) * ppp).rounded())
        let right = Int(((center.x + size.x / 2) * ppp).rounded())

        // Along the left edge, compare the strip 1-3 px outside the card with the felt 14-20 px away.
        var worstLeft = 0.0
        for y in stride(from: top + 30, to: bottom - 30, by: 3) {
            var near = 0.0, far = 0.0
            for x in (left - 4)..<(left - 1) { near += Self.luminance(rt, pw, x, y) - Self.luminance(plain, pw, x, y) }
            for x in (left - 21)..<(left - 14) { far += Self.luminance(rt, pw, x, y) - Self.luminance(plain, pw, x, y) }
            near /= 3; far /= 7
            worstLeft = min(worstLeft, near - far)
        }
        var worstTop = 0.0
        for x in stride(from: left + 30, to: right - 30, by: 3) {
            var near = 0.0, far = 0.0
            for y in (top - 4)..<(top - 1) { near += Self.luminance(rt, pw, x, y) - Self.luminance(plain, pw, x, y) }
            for y in (top - 21)..<(top - 14) { far += Self.luminance(rt, pw, x, y) - Self.luminance(plain, pw, x, y) }
            near /= 3; far /= 7
            worstTop = min(worstTop, near - far)
        }
        // Guard against a vacuous pass: Ray Tracing must actually change the rendered felt.
        var changed = 0
        for y in stride(from: 0, to: ph, by: 4) {
            for x in stride(from: 0, to: pw, by: 4) {
                if abs(Self.luminance(rt, pw, x, y) - Self.luminance(plain, pw, x, y)) > 0.004 { changed += 1 }
            }
        }
        print("RT_HAIRLINE changedSamples=\(changed)")
        #expect(changed > 500, "Ray Tracing did not change the offscreen render (\(changed) samples)")
        print(String(format: "RT_HAIRLINE worstLeft=%.4f worstTop=%.4f left=%d top=%d", worstLeft, worstTop, left, top))
        #expect(worstLeft > -0.06, "dark hairline on the felt left of the thick pile: \(worstLeft)")
        #expect(worstTop > -0.06, "dark hairline on the felt above the thick pile: \(worstTop)")
    }

    // MARK: - Mounted DMG volume icon

    @Test func dmgScriptInstallsTheVolumeIconAndChecksTheCustomIconBit() throws {
        let script = try Self.source("scripts/build-dmg.sh")
        #expect(script.contains("scripts/make-dmg-volume-icon.swift") || script.contains("$script_dir/make-dmg-volume-icon.swift"))
        #expect(script.contains(".VolumeIcon.icns"))
        #expect(script.contains("0x0400"))
        #expect(script.contains("SetFile"))
        let generator = try Self.source("scripts/make-dmg-volume-icon.swift")
        #expect(generator.contains("iconutil"))
    }

    @Test func volumeIconGeneratorProducesAMultiSizeIcns() throws {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("gs-audit1-volicon-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        let appIcon = Self.repoRoot.appendingPathComponent("Glass Solitaire.app/Contents/Resources/AppIcon.icns")
        guard fm.fileExists(atPath: appIcon.path) else { return }
        func run(_ tool: String, _ args: [String]) throws -> Int32 {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: tool)
            p.arguments = args
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus
        }
        let iconset = work.appendingPathComponent("AppIcon.iconset")
        try #require(run("/usr/bin/iconutil", ["--convert", "iconset", "--output", iconset.path, appIcon.path]) == 0)
        let pngs = try fm.contentsOfDirectory(at: iconset, includingPropertiesForKeys: [.fileSizeKey])
            .filter { $0.pathExtension == "png" }
            .sorted { (try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) ?? 0 > (try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) ?? 0 }
        let largest = try #require(pngs.first)
        let binary = work.appendingPathComponent("make-dmg-volume-icon")
        try #require(run("/usr/bin/xcrun", ["swiftc", "-O", Self.repoRoot.appendingPathComponent("scripts/make-dmg-volume-icon.swift").path, "-o", binary.path]) == 0)
        let output = work.appendingPathComponent(".VolumeIcon.icns")
        try #require(run(binary.path, [largest.path, output.path]) == 0)
        let size = try #require(fm.attributesOfItem(atPath: output.path)[.size] as? NSNumber)
        #expect(size.intValue > 10_000)
        let image = try #require(NSImage(contentsOf: output))
        let widths = Set(image.representations.map(\.pixelsWide))
        #expect(widths.contains(512) || widths.contains(1024), "volume icon sizes \(widths.sorted())")
        #expect(widths.count >= 4, "volume icon sizes \(widths.sorted())")
    }
}

