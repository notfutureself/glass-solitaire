import Foundation
import GlassSolitaireEngine

/// One reading of the Pro FPS HUD.
enum FPSHUDReading: Equatable, Sendable {
    /// The Metal surface is paused, idle, or frozen: no new frames are being presented.
    case idle
    /// Frames are being presented. fps is the real presented cadence; gpuMilliseconds
    /// is the average GPU time per frame, nil until the first GPU sample arrives.
    case live(fps: Int, gpuMilliseconds: Double?, rayTracing: Bool)
}

/// Real frame telemetry for the Pro FPS HUD.
///
/// - Presented cadence comes from drawable.addPresentedHandler (presentedTime).
/// - GPU time comes from commandBuffer.addCompletedHandler (gpuEndTime - gpuStartTime).
///
/// Both handlers run off the main thread, so samples land in fixed-size ring buffers guarded
/// by a lock, with no allocation per frame. While collection is off, the renderer never
/// attaches those handlers, and nothing here runs.
///
/// The HUD never asks the renderer for a frame: it only reads reading(at:) on its own
/// throttled refresh, so an idle table stays idle.
final class FrameTelemetry: @unchecked Sendable {
    static let shared = FrameTelemetry()

    /// Samples kept for the moving averages (about two seconds at 60 fps).
    static let capacity = 120
    /// How often the HUD refreshes its text (4 Hz).
    static let refreshInterval: TimeInterval = 0.25
    /// Shortest silence that counts as idle. Longer than two refreshes at 30 fps.
    static let minimumIdleGap: TimeInterval = 0.25
    /// A gap this many times the typical frame interval also counts as idle, so a table
    /// presenting slowly is not mistaken for a paused one.
    static let idleGapFactor: Double = 3

    private let lock = NSLock()
    private var collecting = false
    private var frozen = false

    private var presented = [Double](repeating: 0, count: FrameTelemetry.capacity)
    private var presentedCount = 0
    private var presentedNext = 0

    private var gpu = [Double](repeating: 0, count: FrameTelemetry.capacity)
    private var gpuCount = 0
    private var gpuNext = 0
    private var rayTracing = false

    init() {}

    var isCollecting: Bool {
        lock.lock()
        defer { lock.unlock() }
        return collecting
    }

    /// Turns collection on or off. Turning it off drops every sample.
    func setCollecting(_ on: Bool) {
        lock.lock()
        defer { lock.unlock() }
        collecting = on
        if !on { clearLocked() }
    }

    /// The Metal surface was frozen to a static snapshot (app inactive or window hidden), or thawed.
    func setSurfaceFrozen(_ value: Bool) {
        lock.lock()
        defer { lock.unlock() }
        frozen = value
        if value { clearLocked() }
    }

    /// Records when a frame reached the display. A presentedTime of 0 means the frame was skipped.
    func recordPresented(_ time: Double) {
        guard time > 0, time.isFinite else { return }
        lock.lock()
        defer { lock.unlock() }
        guard collecting else { return }
        presented[presentedNext] = time
        presentedNext = (presentedNext + 1) % Self.capacity
        presentedCount = min(presentedCount + 1, Self.capacity)
    }

    /// Records one frame's GPU duration in milliseconds.
    func recordGPU(milliseconds: Double, rayTracing active: Bool) {
        guard milliseconds > 0, milliseconds.isFinite else { return }
        lock.lock()
        defer { lock.unlock() }
        guard collecting else { return }
        gpu[gpuNext] = milliseconds
        gpuNext = (gpuNext + 1) % Self.capacity
        gpuCount = min(gpuCount + 1, Self.capacity)
        rayTracing = active
    }

    /// The reading to show at now (same clock as presentedTime, CACurrentMediaTime).
    func reading(at now: Double) -> FPSHUDReading {
        lock.lock()
        defer { lock.unlock() }
        guard collecting, !frozen else { return .idle }
        let times = orderedPresentedLocked()
        guard let fps = Self.presentedFramesPerSecond(times, now: now) else { return .idle }
        let gpuMs = gpuCount > 0 ? orderedGPULocked().reduce(0, +) / Double(gpuCount) : nil
        return .live(fps: fps, gpuMilliseconds: gpuMs, rayTracing: rayTracing)
    }

    private func clearLocked() {
        presentedCount = 0
        presentedNext = 0
        gpuCount = 0
        gpuNext = 0
        rayTracing = false
    }

    private func orderedPresentedLocked() -> [Double] {
        guard presentedCount > 0 else { return [] }
        let start = (presentedNext - presentedCount + Self.capacity) % Self.capacity
        return (0..<presentedCount).map { presented[(start + $0) % Self.capacity] }
    }

    private func orderedGPULocked() -> [Double] {
        let start = (gpuNext - gpuCount + Self.capacity) % Self.capacity
        return (0..<gpuCount).map { gpu[(start + $0) % Self.capacity] }
    }

    /// Presented frames per second from presentation timestamps in ascending order,
    /// or nil when the surface is idle (no cadence to report).
    ///
    /// Only the latest run of frames counts: a gap larger than the idle gap ends the
    /// previous run, so frames from before a pause never dilute the current cadence.
    /// A single fresh frame has no interval yet, so it reads as idle rather than a guess.
    static func presentedFramesPerSecond(_ times: [Double], now: Double) -> Int? {
        guard let last = times.last, times.count >= 2 else { return nil }
        // Typical interval of the most recent frames, ignoring pauses.
        var recent: [Double] = []
        var index = times.count - 1
        while index > 0, recent.count < 8 {
            let gap = times[index] - times[index - 1]
            if gap > 0, gap <= minimumIdleGap { recent.append(gap) }
            index -= 1
        }
        let typical = recent.isEmpty ? minimumIdleGap : recent.sorted()[recent.count / 2]
        let idleGap = max(minimumIdleGap, idleGapFactor * typical)
        guard now - last <= idleGap else { return nil }
        var start = times.count - 1
        while start > 0, times[start] - times[start - 1] <= idleGap {
            start -= 1
        }
        let intervals = times.count - 1 - start
        guard intervals >= 1 else { return nil }
        let span = last - times[start]
        guard span > 0 else { return nil }
        return Int((Double(intervals) / span).rounded())
    }
}

/// Text for the HUD pill, in the app's language.
enum FPSHUDFormatter {
    private static func milliseconds(_ value: Double, _ language: CatalogLanguage) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(language.locale))
    }

    static func text(for reading: FPSHUDReading, language: CatalogLanguage) -> String {
        switch reading {
        case .idle:
            return StringCatalog.text("hud.fps.idle", language)
        case .live(let fps, let gpu, let rayTracing):
            var parts = ["\(fps) fps"]
            if let gpu {
                parts.append("\(milliseconds(gpu, language)) ms GPU")
            }
            if rayTracing { parts.append("RT") }
            return parts.joined(separator: " · ")
        }
    }

    static func accessibilityValue(for reading: FPSHUDReading, language: CatalogLanguage) -> String {
        switch reading {
        case .idle:
            return StringCatalog.text("hud.fps.idle", language)
        case .live(let fps, let gpu, let rayTracing):
            var sentence = StringCatalog.format("hud.fps.accessibility.fps", language, fps)
            if let gpu {
                sentence += ", " + StringCatalog.format("hud.fps.accessibility.gpu", language, milliseconds(gpu, language))
            }
            if rayTracing {
                sentence += ", " + StringCatalog.text("hud.fps.accessibility.rt", language)
            }
            return sentence
        }
    }
}
