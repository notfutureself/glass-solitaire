import Foundation
import GlassSolitaireEngine
import Testing
@testable import GlassSolitaireApp

@Suite("Pro FPS HUD telemetry, idle detection, and preference")
@MainActor
struct FPSHUDTests {
    private func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("glass-solitaire-fps-hud-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Frames presented at a steady rate, ending at end.
    private func steady(fps: Double, count: Int, endingAt end: Double) -> [Double] {
        let step = 1.0 / fps
        return (0..<count).map { end - Double(count - 1 - $0) * step }
    }

    @Test("Presented cadence is the real interval between presentations")
    func cadenceFromPresentedTimes() {
        let sixty = steady(fps: 60, count: 120, endingAt: 100)
        #expect(FrameTelemetry.presentedFramesPerSecond(sixty, now: 100.005) == 60)
        let oneTwenty = steady(fps: 120, count: 120, endingAt: 50)
        #expect(FrameTelemetry.presentedFramesPerSecond(oneTwenty, now: 50.004) == 120)
        let thirty = steady(fps: 30, count: 40, endingAt: 10)
        #expect(FrameTelemetry.presentedFramesPerSecond(thirty, now: 10.02) == 30)
        // Dropped frames lower the measured rate instead of reporting the refresh rate.
        var dropped = steady(fps: 60, count: 61, endingAt: 20)
        dropped = dropped.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
        #expect(FrameTelemetry.presentedFramesPerSecond(dropped, now: 20.01) == 30)
    }

    @Test("Ring buffer keeps the newest samples in order and wraps")
    func ringBufferWraps() {
        let telemetry = FrameTelemetry()
        telemetry.setCollecting(true)
        // 200 frames at 60 fps: more than the 120-sample capacity.
        let times = steady(fps: 60, count: 200, endingAt: 1000)
        for t in times { telemetry.recordPresented(t) }
        // Skipped frames (presentedTime 0) are ignored.
        telemetry.recordPresented(0)
        #expect(telemetry.reading(at: 1000.005) == .live(fps: 60, gpuMilliseconds: nil, rayTracing: false))

        for i in 0..<150 {
            telemetry.recordGPU(milliseconds: i < 30 ? 99 : 8, rayTracing: true)
        }
        guard case .live(let fps, let gpu, let rt) = telemetry.reading(at: 1000.005) else {
            Issue.record("expected a live reading")
            return
        }
        #expect(fps == 60)
        #expect(gpu == 8)
        #expect(rt)
    }

    @Test("GPU milliseconds average only valid samples")
    func gpuAverage() {
        let telemetry = FrameTelemetry()
        telemetry.setCollecting(true)
        for t in steady(fps: 60, count: 10, endingAt: 5) { telemetry.recordPresented(t) }
        for ms in [10.0, 14.0, 12.0] { telemetry.recordGPU(milliseconds: ms, rayTracing: false) }
        telemetry.recordGPU(milliseconds: 0, rayTracing: false)
        guard case .live(_, let gpu, let rt) = telemetry.reading(at: 5.01) else {
            Issue.record("expected a live reading")
            return
        }
        #expect(gpu != nil && abs((gpu ?? 0) - 12) < 0.0001)
        #expect(!rt)
    }

    @Test("A paused, idle, or frozen surface reads Idle instead of a stale frame rate")
    func idleDetection() {
        let frames = steady(fps: 60, count: 60, endingAt: 100)
        #expect(FrameTelemetry.presentedFramesPerSecond(frames, now: 100.1) == 60)
        #expect(FrameTelemetry.presentedFramesPerSecond(frames, now: 100.4) == nil)
        #expect(FrameTelemetry.presentedFramesPerSecond([], now: 1) == nil)
        #expect(FrameTelemetry.presentedFramesPerSecond([5], now: 5) == nil)

        let telemetry = FrameTelemetry()
        telemetry.setCollecting(true)
        for t in frames { telemetry.recordPresented(t) }
        telemetry.recordGPU(milliseconds: 7, rayTracing: false)
        #expect(telemetry.reading(at: 100.05) != .idle)
        #expect(telemetry.reading(at: 100.5) == .idle)

        // Motion resumes after the pause: only the new run counts.
        for t in steady(fps: 120, count: 30, endingAt: 104) { telemetry.recordPresented(t) }
        #expect(telemetry.reading(at: 104.004) == .live(fps: 120, gpuMilliseconds: 7, rayTracing: false))

        telemetry.setSurfaceFrozen(true)
        #expect(telemetry.reading(at: 104.004) == .idle)
        telemetry.setSurfaceFrozen(false)
        #expect(telemetry.reading(at: 104.004) == .idle)

        // Collection off: samples are ignored and the reading is idle.
        telemetry.setCollecting(false)
        for t in steady(fps: 60, count: 10, endingAt: 200) { telemetry.recordPresented(t) }
        #expect(!telemetry.isCollecting)
        #expect(telemetry.reading(at: 200) == .idle)
    }

    @Test("HUD text is localized: Idle / Em repouso, decimal comma in pt-BR, RT badge")
    func localizedText() {
        #expect(FPSHUDFormatter.text(for: .idle, language: .en) == "Idle")
        #expect(FPSHUDFormatter.text(for: .idle, language: .ptBR) == "Em repouso")
        #expect(FPSHUDFormatter.text(for: .live(fps: 60, gpuMilliseconds: 14.2, rayTracing: false), language: .en) == "60 fps · 14.2 ms GPU")
        #expect(FPSHUDFormatter.text(for: .live(fps: 60, gpuMilliseconds: 14.2, rayTracing: true), language: .ptBR) == "60 fps · 14,2 ms GPU · RT")
        #expect(FPSHUDFormatter.text(for: .live(fps: 59, gpuMilliseconds: nil, rayTracing: false), language: .en) == "59 fps")
        #expect(FPSHUDFormatter.accessibilityValue(for: .idle, language: .ptBR) == "Em repouso")
        #expect(FPSHUDFormatter.accessibilityValue(for: .live(fps: 60, gpuMilliseconds: 7.4, rayTracing: true), language: .en).contains("Ray Tracing on"))
    }

    @Test("Off by default, saved in the profile, restored on relaunch, off again after Erase Local Data")
    func preferenceDefaultPersistenceAndReset() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(PlayerProfile().showFPSHUD == false)

        // A profile saved before the HUD existed has no key and reads as off.
        let legacy = Data(#"{"cardsetID":"classic","soundEnabled":true}"#.utf8)
        #expect(try JSONDecoder().decode(PlayerProfile.self, from: legacy).showFPSHUD == false)

        let model = AppModel(storeDirectory: dir)
        #expect(model.profile.showFPSHUD == false)
        model.setFPSHUD(true)
        #expect(model.profile.showFPSHUD)
        #expect(FrameTelemetry.shared.isCollecting)
        #expect(try GameStore(directory: dir).loadProfile().showFPSHUD)

        let relaunched = AppModel(storeDirectory: dir)
        #expect(relaunched.profile.showFPSHUD)
        #expect(FrameTelemetry.shared.isCollecting)

        var on = PlayerProfile()
        on.showFPSHUD = true
        #expect(on.preferencesDiffer(from: PlayerProfile()))
        #expect(try JSONDecoder().decode(PlayerProfile.self, from: JSONEncoder().encode(on)).showFPSHUD)

        relaunched.setFPSHUD(false)
        #expect(!FrameTelemetry.shared.isCollecting)
        relaunched.setFPSHUD(true)
        relaunched.eraseLocalData()
        #expect(relaunched.profile.showFPSHUD == false)
        #expect(!FrameTelemetry.shared.isCollecting)
        #expect(try GameStore(directory: dir).loadProfile().showFPSHUD == false)
        FrameTelemetry.shared.setCollecting(false)
    }

    @Test("Menu, Settings, and Help name the HUD the same way, with ⌥⌘F and no collision")
    func labelsAndShortcut() {
        #expect(MenuCatalog.shortcut(for: .toggleFPSHUD)?.signature == "opt-cmd-f")
        let signatures = MenuAction.allCases.compactMap { MenuCatalog.shortcut(for: $0)?.signature }
        #expect(signatures.filter { $0 == "opt-cmd-f" }.count == 1)
        #expect(StringCatalog.text("menu.fpsHUD", .en) == "FPS HUD")
        #expect(StringCatalog.text("menu.fpsHUD", .ptBR) == "Contador de FPS")
        let help = HelpContent.sections(for: .shortcuts).flatMap(\.blocks).flatMap { block -> [HelpShortcut] in
            if case .shortcuts(let rows) = block { return rows }
            return []
        }
        #expect(help.contains(HelpShortcut(keys: ["⌥", "⌘", "F"], labelKey: "menu.fpsHUD")))
        for language in [CatalogLanguage.en, .ptBR] {
            #expect(StringCatalog.text("settings.fpsHUDHelp", language).contains("⌥⌘F"))
        }
        let menu = (try? String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/GlassSolitaireAppTests/FPSHUDTests.swift", with: "Sources/GlassSolitaireApp/GlassSolitaireApp.swift"), encoding: .utf8)) ?? ""
        #expect(menu.contains("CommandGroup(replacing: .sidebar)"))
    }
}
