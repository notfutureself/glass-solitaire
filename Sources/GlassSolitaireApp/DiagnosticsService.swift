import AppKit
import Darwin
import Foundation
import GlassSolitaireEngine
import OSLog
import os
#if canImport(MetricKit)
import MetricKit
#endif

/// Categories for local-only technical diagnostics.
enum DiagnosticsCategory: String, Sendable {
    case lifecycle
    case window
    case metal
    case metrickit
    case system
}

/// Rolling summary of recent Metal frame timings.
struct MetalFrameSummary: Equatable, Sendable {
    var sampleCount: Int
    var gpuAverageMs: Double
    var gpuP95Ms: Double
    var cpuEncodeAverageMs: Double
    var rayTracingActive: Bool
    var drawableWidth: Int
    var drawableHeight: Int

    var formattedLine: String {
        let gpuAvg = String(format: "%.2f", gpuAverageMs)
        let gpuP95 = String(format: "%.2f", gpuP95Ms)
        let cpuAvg = String(format: "%.2f", cpuEncodeAverageMs)
        let rt = rayTracingActive ? "on" : "off"
        return "frames=\(sampleCount) gpu_avg=\(gpuAvg)ms gpu_p95=\(gpuP95)ms cpu_avg=\(cpuAvg)ms rt=\(rt) drawable=\(drawableWidth)x\(drawableHeight)"
    }
}

/// Technical-only snapshot of the app and Mac environment. Never contains personal info.
struct DiagnosticsSnapshot: Equatable, Sendable {
    var appVersion: String
    var appBuild: String
    var macOSVersion: String
    var chipModel: String
    var hardwareModel: String
    var physicalMemoryGB: String
    var displaySummary: String
    var thermalState: String
    var lowPowerMode: Bool
    var metalDeviceName: String
    var rayTracingSupported: Bool
    var rayTracingEnabled: Bool
    var tableBackgroundStyle: String
    var windowState: String
    var metalFrameSummary: MetalFrameSummary?
}

/// Privacy-first, opt-in local diagnostics & logging service.
/// Disabled by default: when off, writes zero files and records zero runtime events.
final class DiagnosticsService: @unchecked Sendable {
    static let shared = DiagnosticsService()

    static let enabledDefaultsKey = "diagnosticsLoggingEnabled"
    static let defaultMaxFileBytes = 2 * 1024 * 1024 // 2 MB active file (+ 1 rotated backup)
    static let logFileName = "diagnostics.log"
    static let previousLogFileName = "diagnostics.previous.log"

    static var subsystem: String {
        Bundle.main.bundleIdentifier ?? "io.glasssolitaire.mac"
    }

    static func defaultLogsDirectory() -> URL {
        if let libraryURL = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first {
            return libraryURL
                .appendingPathComponent("Logs", isDirectory: true)
                .appendingPathComponent("Glass Solitaire", isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library/Logs/Glass Solitaire", isDirectory: true)
    }

    let logsDirectory: URL
    let maxFileBytes: Int
    private let defaults: UserDefaults
    private let subsystemName: String

    var logFileURL: URL {
        logsDirectory.appendingPathComponent(Self.logFileName)
    }

    var previousLogFileURL: URL {
        logsDirectory.appendingPathComponent(Self.previousLogFileName)
    }

    var displayLogsDirectoryPath: String {
        Self.redactPaths(in: logsDirectory.path)
    }

    var displayLogFilePath: String {
        Self.redactPaths(in: logFileURL.path)
    }

    private struct MetalSample {
        var gpuMs: Double
        var cpuEncodeMs: Double
    }

    private struct State {
        var enabled: Bool
        var monitoringStarted: Bool = false
        var metalSamples: [MetalSample] = []
        var lastMetalFlushTime: TimeInterval = 0
        var lastRayTracing: Bool = false
        var lastDrawableWidth: Int = 0
        var lastDrawableHeight: Int = 0
    }

    private let stateLock: OSAllocatedUnfairLock<State>
    private let fileQueue = DispatchQueue(label: "io.glasssolitaire.mac.diagnostics.file", qos: .utility)

    #if canImport(MetricKit)
    private var metricKitSubscriber: DiagnosticsMetricKitSubscriber?
    #endif

    init(
        defaults: UserDefaults = .standard,
        logsDirectory: URL = DiagnosticsService.defaultLogsDirectory(),
        maxFileBytes: Int = DiagnosticsService.defaultMaxFileBytes,
        subsystem: String = DiagnosticsService.subsystem
    ) {
        self.defaults = defaults
        self.logsDirectory = logsDirectory
        self.maxFileBytes = max(1024, maxFileBytes)
        self.subsystemName = subsystem
        let initialEnabled = defaults.bool(forKey: Self.enabledDefaultsKey)
        self.stateLock = OSAllocatedUnfairLock(initialState: State(enabled: initialEnabled))
    }

    /// Current opt-in state. Always defaults to false unless explicitly enabled by the user.
    var isEnabled: Bool {
        stateLock.withLock { $0.enabled }
    }

    func setEnabled(_ enabled: Bool) {
        let changed = stateLock.withLock { state -> Bool in
            let prev = state.enabled
            state.enabled = enabled
            if !enabled {
                state.metalSamples.removeAll(keepingCapacity: false)
                state.lastMetalFlushTime = 0
            }
            return prev != enabled
        }
        defaults.set(enabled, forKey: Self.enabledDefaultsKey)
        if changed && enabled {
            record(category: .lifecycle, message: "Local diagnostic logging enabled by user")
        }
    }

    var hasLogFiles: Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: logFileURL.path) || fm.fileExists(atPath: previousLogFileURL.path)
    }

    var totalLogBytes: Int64 {
        let fm = FileManager.default
        var total: Int64 = 0
        for url in [logFileURL, previousLogFileURL] {
            if let attrs = try? fm.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? NSNumber {
                total += size.int64Value
            }
        }
        return total
    }

    /// Registers system observers (thermal state, Low Power Mode, MetricKit).
    /// Observers stay silent unless isEnabled is true.
    @MainActor
    func startMonitoring() {
        let shouldStart = stateLock.withLock { state -> Bool in
            guard !state.monitoringStarted else { return false }
            state.monitoringStarted = true
            return true
        }
        guard shouldStart else { return }

        let center = NotificationCenter.default
        center.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isEnabled else { return }
            self.record(
                category: .system,
                message: "thermal_state=\(Self.thermalStateLabel(ProcessInfo.processInfo.thermalState))"
            )
        }
        center.addObserver(
            forName: NSNotification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.isEnabled else { return }
            let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            self.record(category: .system, message: "low_power_mode=\(lowPower ? "on" : "off")")
        }

        #if canImport(MetricKit)
        let subscriber = DiagnosticsMetricKitSubscriber(service: self)
        metricKitSubscriber = subscriber
        MXMetricManager.shared.add(subscriber)
        #endif

        if isEnabled {
            record(
                category: .lifecycle,
                message: "App launch macOS=\(ProcessInfo.processInfo.operatingSystemVersionString) chip=\(Self.chipModelString())"
            )
        }
    }

    /// Records a technical diagnostic event to OSLog and the rotating local file.
    /// Completely inert (no disk I/O, no OSLog write) while diagnostics are disabled.
    func record(category: DiagnosticsCategory, message: String) {
        guard isEnabled else { return }
        let safeMessage = Self.redactPaths(in: message)
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")

        let logger = Logger(subsystem: subsystemName, category: category.rawValue)
        logger.info("\(safeMessage, privacy: .public)")

        let timestamp = Self.isoTimestamp(Date())
        let line = "[\(timestamp)] [\(category.rawValue)] \(safeMessage)\n"
        fileQueue.async { [self] in
            self.appendLineLocked(line)
        }
    }

    func recordWindowEvent(_ event: String) {
        record(category: .window, message: event)
    }

    /// Records one Metal frame's CPU encode and GPU execution time into a small rolling ring buffer.
    /// Emits a summary at most once every 30 seconds to avoid adding render-loop or disk overhead.
    func recordMetalFrame(
        gpuMs: Double,
        cpuEncodeMs: Double,
        rayTracing: Bool,
        drawableWidth: Int,
        drawableHeight: Int,
        now: TimeInterval = Date().timeIntervalSinceReferenceDate
    ) {
        guard isEnabled else { return }
        let clampedGPU = max(0, gpuMs.isFinite ? gpuMs : 0)
        let clampedCPU = max(0, cpuEncodeMs.isFinite ? cpuEncodeMs : 0)

        let summaryToEmit: MetalFrameSummary? = stateLock.withLock { state in
            guard state.enabled else { return nil }
            state.metalSamples.append(MetalSample(gpuMs: clampedGPU, cpuEncodeMs: clampedCPU))
            if state.metalSamples.count > 120 {
                state.metalSamples.removeFirst(state.metalSamples.count - 120)
            }
            state.lastRayTracing = rayTracing
            state.lastDrawableWidth = drawableWidth
            state.lastDrawableHeight = drawableHeight

            if state.lastMetalFlushTime == 0 {
                state.lastMetalFlushTime = now
                return nil
            }
            if now - state.lastMetalFlushTime >= 30.0 && !state.metalSamples.isEmpty {
                let summary = Self.summarize(
                    samples: state.metalSamples,
                    rayTracing: state.lastRayTracing,
                    width: state.lastDrawableWidth,
                    height: state.lastDrawableHeight
                )
                state.metalSamples.removeAll(keepingCapacity: true)
                state.lastMetalFlushTime = now
                return summary
            }
            return nil
        }

        if let summary = summaryToEmit {
            record(category: .metal, message: summary.formattedLine)
        }
    }

    func currentMetalFrameSummary() -> MetalFrameSummary? {
        stateLock.withLock { state in
            guard !state.metalSamples.isEmpty else { return nil }
            return Self.summarize(
                samples: state.metalSamples,
                rayTracing: state.lastRayTracing,
                width: state.lastDrawableWidth,
                height: state.lastDrawableHeight
            )
        }
    }

    func flushMetalSummary() {
        guard isEnabled else { return }
        let summary: MetalFrameSummary? = stateLock.withLock { state in
            guard state.enabled, !state.metalSamples.isEmpty else { return nil }
            let result = Self.summarize(
                samples: state.metalSamples,
                rayTracing: state.lastRayTracing,
                width: state.lastDrawableWidth,
                height: state.lastDrawableHeight
            )
            state.metalSamples.removeAll(keepingCapacity: true)
            state.lastMetalFlushTime = Date().timeIntervalSinceReferenceDate
            return result
        }
        if let summary {
            record(category: .metal, message: summary.formattedLine)
        }
    }

    /// Waits for any queued file writes to complete. Useful in export and unit tests.
    func flushPendingWrites() {
        fileQueue.sync {}
    }

    /// Deletes local diagnostic log files and clears in-memory frame samples.
    func clearLogs() {
        stateLock.withLock { state in
            state.metalSamples.removeAll(keepingCapacity: false)
            state.lastMetalFlushTime = 0
        }
        fileQueue.sync {
            let fm = FileManager.default
            try? fm.removeItem(at: logFileURL)
            try? fm.removeItem(at: previousLogFileURL)
        }
    }

    /// Reads up to maxLines most recent lines from the local log files (previous + current).
    func readRecentLogLines(maxLines: Int = 500) -> [String] {
        flushPendingWrites()
        var lines: [String] = []
        for url in [previousLogFileURL, logFileURL] {
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                let parts = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
                lines.append(contentsOf: parts)
            }
        }
        if lines.count > maxLines {
            return Array(lines.suffix(maxLines))
        }
        return lines
    }

    /// Builds a clean, human-readable, privacy-redacted plain-text diagnostic report.
    func buildExportReport(
        snapshot: DiagnosticsSnapshot,
        includeOSLog: Bool = true,
        now: Date = Date()
    ) -> String {
        if isEnabled {
            flushMetalSummary()
        }
        flushPendingWrites()

        var out: [String] = []
        out.append("Glass Solitaire — Local Diagnostics Report")
        out.append("Generated: \(Self.isoTimestamp(now))")
        out.append("Local Diagnostic Logging: \(isEnabled ? "Enabled" : "Disabled (default)")")
        out.append("Local Logs Folder: \(displayLogsDirectoryPath)")
        out.append("")
        out.append("Privacy Notice:")
        out.append("- This report was generated strictly on this Mac and is never transmitted automatically.")
        out.append("- Home directory paths are redacted as ~. No personal information or game content is included.")
        out.append("")
        out.append("=== Technical Snapshot ===")
        out.append("App Version: \(snapshot.appVersion) (Build \(snapshot.appBuild))")
        out.append("macOS: \(snapshot.macOSVersion)")
        out.append("Chip: \(snapshot.chipModel)")
        out.append("Hardware Model: \(snapshot.hardwareModel)")
        out.append("Physical Memory: \(snapshot.physicalMemoryGB)")
        out.append("Display: \(snapshot.displaySummary)")
        out.append("Thermal State: \(snapshot.thermalState)")
        out.append("Low Power Mode: \(snapshot.lowPowerMode ? "Enabled" : "Disabled")")
        out.append("Metal GPU: \(snapshot.metalDeviceName)")
        out.append("Ray Tracing Supported: \(snapshot.rayTracingSupported ? "Yes" : "No")")
        out.append("Ray Tracing Enabled: \(snapshot.rayTracingEnabled ? "Yes" : "No")")
        out.append("Table Background: \(snapshot.tableBackgroundStyle)")
        out.append("Window State: \(snapshot.windowState)")
        if let frameSummary = snapshot.metalFrameSummary {
            out.append("Recent Metal Frames: \(frameSummary.formattedLine)")
        }

        out.append("")
        out.append("=== Local Diagnostic Log Entries ===")
        let localLines = readRecentLogLines(maxLines: 500)
        if !localLines.isEmpty {
            out.append(contentsOf: localLines)
        } else if !isEnabled {
            out.append("Continuous diagnostic logging is currently disabled (default). Only the current technical snapshot above is included.")
        } else {
            out.append("No local log entries have been recorded yet.")
        }

        if isEnabled && includeOSLog {
            let osLines = Self.recentOSLogEntries(subsystem: subsystemName, maxEntries: 150)
            if !osLines.isEmpty {
                out.append("")
                out.append("=== Recent Unified Log (OSLog, Current Process) ===")
                out.append(contentsOf: osLines)
            }
        }

        return Self.redactPaths(in: out.joined(separator: "\n") + "\n")
    }

    static func defaultExportFileName(now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return "Glass-Solitaire-Diagnostics-\(formatter.string(from: now)).txt"
    }

    /// Replaces the current user's home directory path (and any /Users/<name> prefix) with ~.
    static func redactPaths(in text: String, homeDirectory: String = NSHomeDirectory()) -> String {
        var result = text
        let trimmedHome = homeDirectory.hasSuffix("/") ? String(homeDirectory.dropLast()) : homeDirectory
        if !trimmedHome.isEmpty && trimmedHome != "/" {
            result = result.replacingOccurrences(of: trimmedHome, with: "~")
        }
        if let regex = try? NSRegularExpression(pattern: "/Users/[^/\\s:]+") {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "~")
        }
        return result
    }

    // MARK: - Private helpers

    private func appendLineLocked(_ line: String) {
        guard let data = line.data(using: .utf8) else { return }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
            if fm.fileExists(atPath: logFileURL.path) {
                let attrs = try fm.attributesOfItem(atPath: logFileURL.path)
                let currentSize = (attrs[.size] as? NSNumber)?.intValue ?? 0
                if currentSize + data.count > maxFileBytes {
                    try? fm.removeItem(at: previousLogFileURL)
                    try? fm.moveItem(at: logFileURL, to: previousLogFileURL)
                }
            }
            if !fm.fileExists(atPath: logFileURL.path) {
                fm.createFile(atPath: logFileURL.path, contents: data)
            } else {
                let handle = try FileHandle(forWritingTo: logFileURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            }
        } catch {
            // Diagnostics must never crash or disrupt gameplay.
        }
    }

    private static func summarize(
        samples: [MetalSample],
        rayTracing: Bool,
        width: Int,
        height: Int
    ) -> MetalFrameSummary {
        let count = samples.count
        let gpuSum = samples.reduce(0.0) { $0 + $1.gpuMs }
        let cpuSum = samples.reduce(0.0) { $0 + $1.cpuEncodeMs }
        let sortedGPU = samples.map(\.gpuMs).sorted()
        let p95Index = min(count - 1, max(0, Int((Double(count - 1) * 0.95).rounded())))
        return MetalFrameSummary(
            sampleCount: count,
            gpuAverageMs: gpuSum / Double(count),
            gpuP95Ms: sortedGPU[p95Index],
            cpuEncodeAverageMs: cpuSum / Double(count),
            rayTracingActive: rayTracing,
            drawableWidth: width,
            drawableHeight: height
        )
    }

    private static func isoTimestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    private static func recentOSLogEntries(subsystem: String, maxEntries: Int) -> [String] {
        do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let predicate = NSPredicate(format: "subsystem == %@", subsystem)
            let entries = try store.getEntries(matching: predicate)
            var collected: [String] = []
            for entry in entries {
                guard let logEntry = entry as? OSLogEntryLog else { continue }
                let ts = isoTimestamp(logEntry.date)
                collected.append("[\(ts)] [\(logEntry.category)] \(logEntry.composedMessage)")
            }
            if collected.count > maxEntries {
                return Array(collected.suffix(maxEntries))
            }
            return collected
        } catch {
            return []
        }
    }

    static func sysctlString(_ name: String) -> String? {
        var size: size_t = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func chipModelString() -> String {
        if let brand = sysctlString("machdep.cpu.brand_string"), !brand.isEmpty {
            return brand
        }
        return "Apple Silicon"
    }

    static func hardwareModelString() -> String {
        if let model = sysctlString("hw.model"), !model.isEmpty {
            return model
        }
        return "Mac"
    }

    static func thermalStateLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "Nominal"
        case .fair: "Fair"
        case .serious: "Serious"
        case .critical: "Critical"
        @unknown default: "Unknown"
        }
    }

    static func formattedMemoryGB(_ bytes: UInt64 = ProcessInfo.processInfo.physicalMemory) -> String {
        let gb = Double(bytes) / 1_073_741_824.0
        return String(format: "%.0f GB", gb.rounded())
    }

    @MainActor
    static func captureSnapshot(model: AppModel, service: DiagnosticsService = .shared) -> DiagnosticsSnapshot {
        let bundle = Bundle.main
        let version = (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? WhatsNewRelease.currentID
        let build = (bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "13"
        let info = ProcessInfo.processInfo

        let app: NSApplication? = NSApp
        let gameWindow = app?.windows.first(where: { $0.isVisible && !$0.isSheet && $0.canBecomeMain }) ?? app?.mainWindow
        let screen = gameWindow?.screen ?? NSScreen.main
        let displaySummary: String
        if let screen {
            let pts = screen.frame.size
            let scale = screen.backingScaleFactor
            let fps = screen.maximumFramesPerSecond
            displaySummary = "\(Int(pts.width))x\(Int(pts.height)) pt @\(String(format: "%.0f", scale))x (\(fps) Hz)"
        } else {
            displaySummary = "Unavailable"
        }

        let windowState: String
        if let window = gameWindow {
            let mode: String
            if window.styleMask.contains(.fullScreen) {
                mode = "Native Full Screen"
            } else if let visibleFrame = window.screen?.visibleFrame,
                      abs(window.frame.width - visibleFrame.width) <= 2,
                      abs(window.frame.height - visibleFrame.height) <= 2 {
                mode = "Fill"
            } else {
                mode = "Windowed"
            }
            let occlusion = window.occlusionState.contains(.visible) ? "visible" : "occluded"
            windowState = "\(mode) (\(occlusion))"
        } else {
            windowState = "No visible game window"
        }

        let tableBackgroundStyle: String
        if model.hasCustomTableBackground {
            tableBackgroundStyle = "Custom Image"
        } else if let theme = FeltTheme.allCases.first(where: { AppearanceID.felt($0.rawValue) == model.profile.tableID }) {
            tableBackgroundStyle = "Procedural Metallic (\(theme.rawValue))"
        } else {
            tableBackgroundStyle = "Tile"
        }

        let renderer = MetalTableSupport.renderer
        let metalDeviceName = renderer?.device.name ?? "Unavailable"
        let rtSupported = renderer?.supportsRayTracing ?? false
        let rtEnabled = rtSupported && model.profile.friscoRayTracing && AppearanceID.isLiquidGlassCardset(model.profile.cardsetID)

        return DiagnosticsSnapshot(
            appVersion: version,
            appBuild: build,
            macOSVersion: info.operatingSystemVersionString,
            chipModel: chipModelString(),
            hardwareModel: hardwareModelString(),
            physicalMemoryGB: formattedMemoryGB(info.physicalMemory),
            displaySummary: displaySummary,
            thermalState: thermalStateLabel(info.thermalState),
            lowPowerMode: info.isLowPowerModeEnabled,
            metalDeviceName: metalDeviceName,
            rayTracingSupported: rtSupported,
            rayTracingEnabled: rtEnabled,
            tableBackgroundStyle: tableBackgroundStyle,
            windowState: windowState,
            metalFrameSummary: service.currentMetalFrameSummary()
        )
    }

    @MainActor
    static func revealLogsFolder(for service: DiagnosticsService = .shared) {
        let fm = FileManager.default
        let url = service.logsDirectory
        if !fm.fileExists(atPath: url.path) {
            try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        }
        NSWorkspace.shared.open(url)
    }
}

#if canImport(MetricKit)
final class DiagnosticsMetricKitSubscriber: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    private weak var service: DiagnosticsService?

    init(service: DiagnosticsService) {
        self.service = service
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard let service, service.isEnabled else { return }
        for payload in payloads {
            let hangs = payload.hangDiagnostics?.count ?? 0
            let cpuExceptions = payload.cpuExceptionDiagnostics?.count ?? 0
            let diskExceptions = payload.diskWriteExceptionDiagnostics?.count ?? 0
            let crashes = payload.crashDiagnostics?.count ?? 0
            if hangs > 0 || cpuExceptions > 0 || diskExceptions > 0 || crashes > 0 {
                service.record(
                    category: .metrickit,
                    message: "MetricKit payload hangs=\(hangs) cpu_exceptions=\(cpuExceptions) disk_exceptions=\(diskExceptions) crashes=\(crashes)"
                )
            }
        }
    }
}
#endif
