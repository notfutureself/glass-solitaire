import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

private func makeIsolatedDiagnostics(
    tag: String,
    maxFileBytes: Int = 2 * 1024 * 1024
) -> (DiagnosticsService, UserDefaults, String, URL) {
    let suiteName = "io.glasssolitaire.tests.\(tag).\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-diag-\(tag)-\(UUID().uuidString)", isDirectory: true)
    let service = DiagnosticsService(
        defaults: defaults,
        logsDirectory: dir,
        maxFileBytes: maxFileBytes,
        subsystem: "io.glasssolitaire.mac.tests"
    )
    return (service, defaults, suiteName, dir)
}

private func cleanupIsolatedDiagnostics(_ defaults: UserDefaults, suiteName: String, dir: URL) {
    defaults.removePersistentDomain(forName: suiteName)
    try? FileManager.default.removeItem(at: dir)
}

private func sampleSnapshot() -> DiagnosticsSnapshot {
    DiagnosticsSnapshot(
        appVersion: "1.0.2",
        appBuild: "3",
        macOSVersion: "Version 26.0",
        chipModel: "Apple M4",
        hardwareModel: "Mac16,1",
        physicalMemoryGB: "16 GB",
        displaySummary: "1512x982 pt @2x (120 Hz)",
        thermalState: "Nominal",
        lowPowerMode: false,
        metalDeviceName: "Apple M4",
        rayTracingSupported: true,
        rayTracingEnabled: true,
        tableBackgroundStyle: "Procedural Metallic (lawn)",
        windowState: "Windowed (visible)",
        metalFrameSummary: nil
    )
}

@Suite struct DiagnosticsTests {
    @Test func disabledByDefaultAndWritesNothingWhileOff() {
        let (service, defaults, suite, dir) = makeIsolatedDiagnostics(tag: "default-off")
        defer { cleanupIsolatedDiagnostics(defaults, suiteName: suite, dir: dir) }

        #expect(service.isEnabled == false)
        #expect(service.hasLogFiles == false)

        service.record(category: .lifecycle, message: "should not be written")
        service.recordWindowEvent("entered native full screen")
        service.recordMetalFrame(gpuMs: 2.5, cpuEncodeMs: 0.4, rayTracing: true, drawableWidth: 2400, drawableHeight: 1600, now: 100)
        service.recordMetalFrame(gpuMs: 3.1, cpuEncodeMs: 0.5, rayTracing: true, drawableWidth: 2400, drawableHeight: 1600, now: 140)
        service.flushMetalSummary()
        service.flushPendingWrites()

        #expect(service.hasLogFiles == false)
        #expect(FileManager.default.fileExists(atPath: dir.path) == false)
        #expect(FileManager.default.fileExists(atPath: service.logFileURL.path) == false)
        #expect(service.currentMetalFrameSummary() == nil)
    }

    @Test func writesAndRedactsPathsWhenEnabled() {
        let (service, defaults, suite, dir) = makeIsolatedDiagnostics(tag: "write-redact")
        defer { cleanupIsolatedDiagnostics(defaults, suiteName: suite, dir: dir) }

        service.setEnabled(true)
        #expect(service.isEnabled == true)
        #expect(defaults.bool(forKey: DiagnosticsService.enabledDefaultsKey) == true)

        let fakePath = "\(NSHomeDirectory())/Desktop/secret.png and /Users/exampleperson/Documents/file.txt"
        service.record(category: .window, message: "checked \(fakePath)")
        service.flushPendingWrites()

        #expect(service.hasLogFiles == true)
        let lines = service.readRecentLogLines(maxLines: 50)
        #expect(lines.count >= 2) // enabled line + window line
        let combined = lines.joined(separator: "\n")
        #expect(combined.contains("checked ~/Desktop/secret.png"))
        #expect(combined.contains("~/Documents/file.txt"))
        #expect(!combined.contains(NSHomeDirectory()))
        #expect(!combined.contains("/Users/exampleperson"))
    }

    @Test func pathRedactionHandlesTrailingSlashAndMultipleUsers() {
        let redacted = DiagnosticsService.redactPaths(
            in: "A: /Users/alice/Library/Logs B: /Users/bob/Desktop/test.txt",
            homeDirectory: "/Users/alice/"
        )
        #expect(redacted == "A: ~/Library/Logs B: ~/Desktop/test.txt")
    }

    @Test func rotatesLogFileWhenSizeCapIsExceededAndClearsCleanly() {
        let (service, defaults, suite, dir) = makeIsolatedDiagnostics(tag: "rotate", maxFileBytes: 1024)
        defer { cleanupIsolatedDiagnostics(defaults, suiteName: suite, dir: dir) }

        service.setEnabled(true)
        let payload = String(repeating: "x", count: 120)
        for i in 0..<25 {
            service.record(category: .metal, message: "entry \(i) \(payload)")
        }
        service.flushPendingWrites()

        #expect(FileManager.default.fileExists(atPath: service.logFileURL.path))
        #expect(FileManager.default.fileExists(atPath: service.previousLogFileURL.path))
        // Bounded: active + 1 previous backup stays well under 3x maxFileBytes
        #expect(service.totalLogBytes < 3 * 1024)

        service.clearLogs()
        #expect(service.hasLogFiles == false)
        #expect(service.totalLogBytes == 0)
    }

    @Test func metalFrameRollingSummaryComputesAverageAndP95() {
        let (service, defaults, suite, dir) = makeIsolatedDiagnostics(tag: "metal-summary")
        defer { cleanupIsolatedDiagnostics(defaults, suiteName: suite, dir: dir) }

        service.setEnabled(true)
        let values = [1.0, 2.0, 3.0, 4.0, 10.0]
        for (idx, gpu) in values.enumerated() {
            service.recordMetalFrame(
                gpuMs: gpu,
                cpuEncodeMs: 0.5,
                rayTracing: true,
                drawableWidth: 2560,
                drawableHeight: 1600,
                now: 1000.0 + Double(idx)
            )
        }
        let summary = service.currentMetalFrameSummary()
        #expect(summary != nil)
        #expect(summary?.sampleCount == 5)
        #expect(summary?.gpuAverageMs == 4.0)
        #expect(summary?.gpuP95Ms == 10.0)
        #expect(summary?.rayTracingActive == true)
        #expect(summary?.drawableWidth == 2560)
        #expect(summary?.drawableHeight == 1600)

        // Trigger 30-second periodic flush
        service.recordMetalFrame(
            gpuMs: 2.0,
            cpuEncodeMs: 0.5,
            rayTracing: true,
            drawableWidth: 2560,
            drawableHeight: 1600,
            now: 1035.0
        )
        service.flushPendingWrites()
        let lines = service.readRecentLogLines(maxLines: 50)
        #expect(lines.contains { $0.contains("[metal]") && $0.contains("gpu_avg=") && $0.contains("gpu_p95=") })
    }

    @Test func exportReportFormattingWhenOffAndWhenOn() {
        let (service, defaults, suite, dir) = makeIsolatedDiagnostics(tag: "export")
        defer { cleanupIsolatedDiagnostics(defaults, suiteName: suite, dir: dir) }

        let fixedDate = Date(timeIntervalSince1970: 1_766_664_000) // 2025-12-25
        let offReport = service.buildExportReport(snapshot: sampleSnapshot(), includeOSLog: false, now: fixedDate)
        #expect(offReport.contains("Local Diagnostic Logging: Disabled (default)"))
        #expect(offReport.contains("App Version: 1.0.2 (Build 3)"))
        #expect(offReport.contains("Chip: Apple M4"))
        #expect(offReport.contains("Continuous diagnostic logging is currently disabled (default)"))
        #expect(!offReport.contains(NSHomeDirectory()))

        service.setEnabled(true)
        service.recordWindowEvent("entered native full screen")
        service.flushPendingWrites()

        let onReport = service.buildExportReport(snapshot: sampleSnapshot(), includeOSLog: false, now: fixedDate)
        #expect(onReport.contains("Local Diagnostic Logging: Enabled"))
        #expect(onReport.contains("entered native full screen"))
        #expect(!onReport.contains(NSHomeDirectory()))

        let fileName = DiagnosticsService.defaultExportFileName(now: fixedDate)
        #expect(fileName.hasPrefix("Glass-Solitaire-Diagnostics-"))
        #expect(fileName.hasSuffix(".txt"))
    }

    @MainActor
    @Test func appModelWritesDiagnosticsReportToDisk() throws {
        let (service, defaults, suite, dir) = makeIsolatedDiagnostics(tag: "appmodel-write")
        defer { cleanupIsolatedDiagnostics(defaults, suiteName: suite, dir: dir) }

        let storeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-diag-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: storeDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: storeDir) }

        let model = AppModel(storeDirectory: storeDir)
        let exportURL = storeDir.appendingPathComponent("report.txt")
        let ok = model.writeDiagnosticsReport(to: exportURL, service: service, includeOSLog: false)
        #expect(ok == true)
        let text = try String(contentsOf: exportURL, encoding: .utf8)
        #expect(text.contains("Glass Solitaire — Local Diagnostics Report"))
        #expect(text.contains("Technical Snapshot"))
    }

    @Test func localizationParityForDiagnosticsStringsAndHelpTopic() {
        let keys = [
            "settings.diagnostics",
            "diagnostics.exportMenu",
            "diagnostics.toggle.title",
            "diagnostics.toggle.caption",
            "diagnostics.storage.section",
            "diagnostics.storage.folder",
            "diagnostics.storage.retention",
            "diagnostics.actions.export",
            "diagnostics.actions.reveal",
            "diagnostics.actions.clear",
            "diagnostics.export.title",
            "diagnostics.export.failed",
            "diagnostics.offAlert.title",
            "diagnostics.offAlert.message",
            "diagnostics.offAlert.exportSnapshot",
            "diagnostics.offAlert.openSettings",
            "diagnostics.offAlert.cancel"
        ]
        for language in CatalogLanguage.allCases {
            for key in keys {
                let value = StringCatalog.text(key, language)
                #expect(value != key && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Missing \(key) in \(language)")
            }
        }
        #expect(StringCatalog.text("diagnostics.exportMenu", .en) == "Export Diagnostics…")
        #expect(StringCatalog.text("diagnostics.exportMenu", .ptBR) == "Exportar diagnóstico…")

        #expect(HelpContent.missingKeys() == [])
        #expect(HelpContent.text("help.topic.diagnostics", .en) == "Diagnostics & Privacy")
        #expect(HelpContent.text("help.topic.diagnostics", .ptBR) == "Diagnóstico e privacidade")
        #expect(HelpContent.topics(matching: "diagnostics", language: .en).contains(.diagnostics))
        #expect(HelpContent.topics(matching: "privacidade", language: .ptBR).contains(.diagnostics))
        #expect(HelpContent.topics(matching: "oslog", language: .en).contains(.diagnostics))
    }
}
