import AppKit
import Foundation
import UniformTypeIdentifiers
import GlassSolitaireEngine

/// Holds the SwiftUI openSettings action so non-View callers (like alerts) can open Settings natively.
@MainActor
enum SettingsWindowOpener {
    private static var opener: (() -> Void)?

    static func register(_ action: @escaping () -> Void) {
        opener = action
    }

    static func open() {
        if let opener {
            opener()
        } else {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
        NSApp.activate()
    }
}

extension AppModel {
    /// Writes a plain-text local diagnostics report to disk. Returns false on I/O failure.
    func writeDiagnosticsReport(
        to url: URL,
        service: DiagnosticsService = .shared,
        includeOSLog: Bool = true
    ) -> Bool {
        let snapshot = DiagnosticsService.captureSnapshot(model: self, service: service)
        let report = service.buildExportReport(snapshot: snapshot, includeOSLog: includeOSLog)
        guard let data = report.data(using: .utf8) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Help menu / Settings action: exports a privacy-safe local diagnostics report.
    /// If continuous logging is disabled (default) and no local logs exist yet, informs the user
    /// transparently before opening the save panel.
    func exportDiagnostics(service: DiagnosticsService = .shared) {
        if !service.isEnabled && !service.hasLogFiles {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = text("diagnostics.offAlert.title")
            alert.informativeText = text("diagnostics.offAlert.message")
            alert.addButton(withTitle: text("diagnostics.offAlert.exportSnapshot"))
            alert.addButton(withTitle: text("diagnostics.offAlert.openSettings"))
            alert.addButton(withTitle: text("diagnostics.offAlert.cancel"))
            let response = alert.runModal()
            switch response {
            case .alertFirstButtonReturn:
                presentDiagnosticsSavePanel(service: service)
            case .alertSecondButtonReturn:
                SettingsWindowOpener.open()
            default:
                return
            }
            return
        }
        presentDiagnosticsSavePanel(service: service)
    }

    private func presentDiagnosticsSavePanel(service: DiagnosticsService) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = DiagnosticsService.defaultExportFileName()
        panel.title = text("diagnostics.export.title")
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            if !self.writeDiagnosticsReport(to: url, service: service) {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = self.text("diagnostics.export.failed")
                alert.runModal()
            }
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
    }
}
