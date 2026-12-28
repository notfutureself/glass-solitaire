# Diagnostics

Sources: `Sources/GlassSolitaireApp/DiagnosticsService.swift`, `Sources/GlassSolitaireApp/DiagnosticsExport.swift`, `Sources/GlassSolitaireApp/FrameTelemetry.swift`.

Diagnostics stay on this Mac. Nothing is sent automatically.

## Logging

`DiagnosticsService.shared` writes local logs only when the player opts in. The switch is stored in `UserDefaults` under `diagnosticsLoggingEnabled` and is off by default.

- Folder: `Library/Logs/Glass Solitaire` (`defaultLogsDirectory()`).
- Files: `diagnostics.log`, rotated to `diagnostics.previous.log` at `defaultMaxFileBytes` (2 MB).
- Categories (`DiagnosticsCategory`): `lifecycle`, `window`, `metal`, `metrickit`, `system`.
- `DiagnosticsMetricKitSubscriber` records MetricKit diagnostic payloads.
- `recordMetalFrame` feeds a rolling `MetalFrameSummary`.

`startMonitoring()` runs at launch from `AppDelegate`.

## Export

Help > Export Diagnostics… and Settings > Diagnostics call `AppModel.exportDiagnostics()`. `buildExportReport(snapshot:includeOSLog:now:)` writes a plain-text report with a technical snapshot (app version and build, system details) and recent log lines. `redactPaths(in:)` replaces the home directory and any `/Users/<name>` prefix with `~`. The report states that it holds no personal information or game content.

When continuous logging is off and no log files exist yet, `exportDiagnostics()` first asks with the centered alert `CenteredAlert` (`CenteredAlert.swift`): **Export Snapshot Only**, **Open Settings…**, or **Cancel**. If writing the report fails, a centered alert shows `diagnostics.export.failed`. Both appear as native sheets on the window the export started from, with the same slide-in and slide-out animation as About.

Settings > Diagnostics (`DiagnosticsSettingsTab`) also shows the logs folder, reveals it in Finder (`revealLogsFolder(for:)`), and clears the logs (`clearLogs()`).

## FPS HUD

`FrameTelemetry` collects presented frame rate and GPU frame time for the optional FPS HUD (`FPSHUDOverlay`). See [metal-rendering.md](metal-rendering.md).

## Tests

`Tests/GlassSolitaireAppTests/DiagnosticsTests.swift`, `FPSHUDTests.swift`.
