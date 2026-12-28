import AppKit
import SwiftUI
import UniformTypeIdentifiers
import GlassSolitaireEngine

/// Exports of the current deal's move history.
enum MoveHistoryExportFormat: String, CaseIterable, Identifiable {
    case json
    case csv

    var id: String { rawValue }

    var contentType: UTType {
        switch self {
        case .json: .json
        case .csv: .commaSeparatedText
        }
    }

    var titleKey: String {
        switch self {
        case .json: "history.exportJSON"
        case .csv: "history.exportCSV"
        }
    }
}

extension AppModel {
    /// The clean net move history of the current deal, in the app's language.
    func moveHistoryReport() -> MoveHistoryReport {
        MoveHistory.report(
            game: game,
            undoCount: undoCount,
            elapsedSeconds: elapsed,
            knownSolvable: currentDealStartedSolvable,
            language: catalogLanguage
        )
    }

    func moveHistoryCopyText() -> String {
        MoveHistory.copyText(moveHistoryReport(), language: catalogLanguage)
    }

    func moveHistoryExportData(_ format: MoveHistoryExportFormat) throws -> Data {
        let report = moveHistoryReport()
        switch format {
        case .json:
            return try MoveHistory.jsonData(report)
        case .csv:
            return Data(MoveHistory.csvText(report, language: catalogLanguage).utf8)
        }
    }

    /// Puts the history on the clipboard as clean Markdown text.
    @discardableResult
    func copyMoveHistory(to pasteboard: NSPasteboard = .general) -> Bool {
        let text = moveHistoryCopyText()
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    func moveHistoryDefaultFileName(_ format: MoveHistoryExportFormat) -> String {
        MoveHistory.defaultFileName(
            gameID: game.metadata.id,
            dealNumber: game.state.dealNumber,
            fileExtension: format.rawValue
        )
    }

    /// Writes an export to disk. Returns false when the write fails.
    func writeMoveHistory(_ format: MoveHistoryExportFormat, to url: URL) -> Bool {
        do {
            try moveHistoryExportData(format).write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Asks where to save with the native save panel, then writes the chosen format.
    func exportMoveHistory(_ format: MoveHistoryExportFormat) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.contentType]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = moveHistoryDefaultFileName(format)
        panel.title = text("history.export")
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            if !self.writeMoveHistory(format, to: url) {
                CenteredAlert.run(
                    title: self.text("history.exportFailed"),
                    buttons: [CenteredAlertButton(title: self.text("alert.ok"), kind: .default)]
                )
            }
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
    }
}

/// The Move History popover: summary, the net moves, Copy, and Export.
struct MoveHistoryPopover: View {
    @Bindable var model: AppModel
    @State private var copied = false
    @State private var copiedReset: Task<Void, Never>?

    var body: some View {
        let report = model.moveHistoryReport()
        VStack(alignment: .leading, spacing: 10) {
            Text(model.text("history.title"))
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 3) {
                summaryRow("history.game", "\(report.game.name)")
                summaryRow("history.seed", String(report.dealNumber))
                summaryRow("history.distribution", report.distributionLabel)
                summaryRow("history.status", report.statusLabel)
                summaryRow("history.time", report.elapsed)
                summaryRow("history.netMoves", String(report.netMoveCount))
                summaryRow("history.undos", String(report.undoCount))
            }
            .font(.callout)
            .accessibilityElement(children: .combine)

            Divider()

            if report.moves.isEmpty {
                Text(model.text("history.empty"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(report.moves, id: \.index) { move in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("\(move.index).")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .frame(minWidth: 26, alignment: .trailing)
                                Text(move.description)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.callout)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 2)
                }
                .frame(minHeight: 120, maxHeight: 320)
                .accessibilityLabel(model.text("history.listLabel"))
            }

            Divider()

            HStack(spacing: 8) {
                Button {
                    if model.copyMoveHistory() {
                        copied = true
                        copiedReset?.cancel()
                        copiedReset = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.6))
                            guard !Task.isCancelled else { return }
                            copied = false
                        }
                    }
                } label: {
                    Text(copied ? model.text("history.copied") : model.text("history.copy"))
                        .frame(minWidth: 64)
                }
                .accessibilityLabel(copied ? model.text("history.copied") : model.text("history.copy"))
                .accessibilityIdentifier("history.copy")

                Menu {
                    ForEach(MoveHistoryExportFormat.allCases) { format in
                        Button(model.text(format.titleKey)) {
                            model.exportMoveHistory(format)
                        }
                    }
                } label: {
                    Text(model.text("history.export"))
                }
                .fixedSize()
                .accessibilityLabel(model.text("history.export"))
                .accessibilityIdentifier("history.export")

                Spacer(minLength: 0)

                Button(model.text("history.done")) { model.showMoveHistory = false }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityLabel(model.text("history.done"))
                    .accessibilityIdentifier("history.done")
            }
            .controlSize(.regular)
        }
        .padding(16)
        .frame(width: 380)
        .accessibilityIdentifier("history.popover")
    }

    private func summaryRow(_ key: String, _ value: String) -> some View {
        GridRow {
            Text(model.text(key))
                .foregroundStyle(.secondary)
            Text(value)
                .monospacedDigit()
        }
    }
}
