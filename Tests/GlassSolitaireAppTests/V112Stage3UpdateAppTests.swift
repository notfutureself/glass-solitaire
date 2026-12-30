import AppKit
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

private func stage3Fixture(_ tag: String) -> (dir: URL, defaults: UserDefaults, suite: String) {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-v112-stage3-\(tag)-\(UUID().uuidString)", isDirectory: true)
    let suite = "io.glasssolitaire.tests.v112stage3.\(tag).\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return (dir, defaults, suite)
}

private func releaseData(_ tag: String, draft: Bool = false, prerelease: Bool = false) -> Data {
    try! JSONSerialization.data(withJSONObject: [
        "tag_name": tag, "draft": draft, "prerelease": prerelease,
        "html_url": "https://github.com/notfutureself/glass-solitaire/releases/tag/\(tag)"
    ])
}

private struct Offline: Error {}

@Suite("v1.1.2 Stage 3 update checker in the app (headless)")
@MainActor
struct V112Stage3UpdateAppTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test("The automatic launch check shows a notice for a newer release and sends the polite headers")
    func automaticCheckShowsNotice() async throws {
        let f = stage3Fixture("auto")
        defer { try? FileManager.default.removeItem(at: f.dir); f.defaults.removePersistentDomain(forName: f.suite) }
        let seen = RequestBox()
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults, updateDistribution: .directDownload) { request in
            await seen.store(request)
            return UpdateHTTPResponse(statusCode: 200, data: releaseData("v2.2.0"))
        }
        let checker = try #require(model.updateChecker)
        await checker.checkAutomatically()
        #expect(checker.notice?.version == "2.2.0")
        let request = try #require(await seen.request)
        #expect(request.url == ReleaseUpdatePolicy.latestReleaseURL)
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
        #expect(request.value(forHTTPHeaderField: "User-Agent")?.hasPrefix("GlassSolitaire/") == true)
    }

    @Test("Offline and HTTP errors stay silent on the automatic check")
    func automaticErrorsAreSilent() async throws {
        let f = stage3Fixture("offline")
        defer { try? FileManager.default.removeItem(at: f.dir); f.defaults.removePersistentDomain(forName: f.suite) }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults, updateDistribution: .directDownload) { _ in
            throw Offline()
        }
        let checker = try #require(model.updateChecker)
        await checker.checkAutomatically()
        #expect(checker.notice == nil)
        #expect(checker.lastOutcome == .failed)

        let g = stage3Fixture("ratelimit")
        defer { try? FileManager.default.removeItem(at: g.dir); g.defaults.removePersistentDomain(forName: g.suite) }
        let limited = AppModel(storeDirectory: g.dir, defaults: g.defaults, updateDistribution: .directDownload) { _ in
            UpdateHTTPResponse(statusCode: 403, data: Data())
        }
        await limited.updateChecker?.checkAutomatically()
        #expect(limited.updateChecker?.notice == nil)
        #expect(limited.updateChecker?.lastOutcome == .failed)
        #expect(await limited.updateChecker?.checkManually() == .failed)
    }

    @Test("Skip This Version is saved in profile.json and hides only that version next launch")
    func skipPersists() async throws {
        let f = stage3Fixture("skip")
        defer { try? FileManager.default.removeItem(at: f.dir); f.defaults.removePersistentDomain(forName: f.suite) }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults, updateDistribution: .directDownload) { _ in
            UpdateHTTPResponse(statusCode: 200, data: releaseData("v2.2.0"))
        }
        let checker = try #require(model.updateChecker)
        await checker.checkAutomatically()
        #expect(checker.notice != nil)
        checker.skipNoticedVersion()
        #expect(checker.notice == nil)
        #expect(model.profile.skippedUpdateVersion == "2.2.0")

        let again = AppModel(storeDirectory: f.dir, defaults: f.defaults, updateDistribution: .directDownload) { _ in
            UpdateHTTPResponse(statusCode: 200, data: releaseData("v2.2.0"))
        }
        #expect(again.profile.skippedUpdateVersion == "2.2.0")
        await again.updateChecker?.checkAutomatically()
        #expect(again.updateChecker?.notice == nil)
        // The menu check still reports the skipped version.
        if case .updateAvailable(let release, _)? = await again.updateChecker?.checkManually() {
            #expect(release.version == "2.2.0")
        } else {
            Issue.record("manual check should report the skipped version")
        }
        #expect(again.updateChecker?.notice != nil)
    }

    @Test("Later hides the notice without skipping the version")
    func laterDoesNotSkip() async throws {
        let f = stage3Fixture("later")
        defer { try? FileManager.default.removeItem(at: f.dir); f.defaults.removePersistentDomain(forName: f.suite) }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults, updateDistribution: .directDownload) { _ in
            UpdateHTTPResponse(statusCode: 200, data: releaseData("v2.2.0"))
        }
        await model.updateChecker?.checkAutomatically()
        model.updateChecker?.dismissNotice()
        #expect(model.updateChecker?.notice == nil)
        #expect(model.profile.skippedUpdateVersion == nil)
    }

    @Test("Turning automatic checks off is saved and stops the launch check")
    func toggleOff() async throws {
        let f = stage3Fixture("toggle")
        defer { try? FileManager.default.removeItem(at: f.dir); f.defaults.removePersistentDomain(forName: f.suite) }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults, updateDistribution: .directDownload) { _ in
            UpdateHTTPResponse(statusCode: 200, data: releaseData("v2.2.0"))
        }
        #expect(model.profile.automaticUpdateChecksEnabled)
        model.setAutomaticUpdateChecks(false)
        await model.updateChecker?.checkAutomatically()
        #expect(model.updateChecker?.notice == nil)
        #expect(model.updateChecker?.lastOutcome == .disabled)
        let again = AppModel(storeDirectory: f.dir, defaults: f.defaults, updateDistribution: .directDownload)
        #expect(!again.profile.automaticUpdateChecksEnabled)
    }

    @Test("Mac App Store builds do not check, and hide the menu item and the Settings toggle")
    func macAppStoreGuard() async throws {
        let f = stage3Fixture("mas")
        defer { try? FileManager.default.removeItem(at: f.dir); f.defaults.removePersistentDomain(forName: f.suite) }
        let calls = RequestBox()
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults, updateDistribution: .macAppStore) { request in
            await calls.store(request)
            return UpdateHTTPResponse(statusCode: 200, data: releaseData("v9.0.0"))
        }
        #expect(!model.updateChecksSupported)
        await model.updateChecker?.checkAutomatically()
        #expect(await model.updateChecker?.checkManually() == .disabled)
        #expect(model.updateChecker?.notice == nil)
        #expect(await calls.request == nil)
    }

    @Test("A Mac App Store receipt or distribution flag marks a store build")
    func detectsStoreBuild() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("GS-bundle-\(UUID().uuidString).app", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let bundle = try #require(Bundle(url: dir))
        #if APP_STORE
        // Compiled for the Mac App Store, every bundle is a store build.
        #expect(AppDistribution.detect(bundle: bundle) == .macAppStore)
        #else
        #expect(AppDistribution.detect(bundle: bundle) == .directDownload)
        #endif
        let receiptDir = dir.appendingPathComponent("Contents/_MASReceipt", isDirectory: true)
        try FileManager.default.createDirectory(at: receiptDir, withIntermediateDirectories: true)
        try Data("receipt".utf8).write(to: receiptDir.appendingPathComponent("receipt"))
        #expect(AppDistribution.detect(bundle: bundle) == .macAppStore)
    }

    @Test("Drafts and pre-releases never raise the notice")
    func ignoresUnpublished() async throws {
        let f = stage3Fixture("draft")
        defer { try? FileManager.default.removeItem(at: f.dir); f.defaults.removePersistentDomain(forName: f.suite) }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults, updateDistribution: .directDownload) { _ in
            UpdateHTTPResponse(statusCode: 200, data: releaseData("v2.0.0", prerelease: true))
        }
        await model.updateChecker?.checkAutomatically()
        #expect(model.updateChecker?.notice == nil)
        #expect(model.updateChecker?.lastOutcome == .upToDate)
    }

    @Test("Update strings, the menu item, the Settings toggle, and version 1.1.2 are in place")
    func stringsAndWiring() throws {
        let keys = [
            "update.menu", "update.notice.title", "update.download", "update.skip", "update.later",
            "update.available.title", "update.available.message", "update.upToDate.title", "update.upToDate.message",
            "update.failed.title", "update.failed.message", "update.settings.section",
            "update.settings.automatic", "update.settings.help"
        ]
        for key in keys {
            let en = StringCatalog.text(key, .en)
            let pt = StringCatalog.text(key, .ptBR)
            #expect(en != key && !en.isEmpty, "missing en \(key)")
            #expect(pt != key && !pt.isEmpty, "missing pt-BR \(key)")
        }
        #expect(StringCatalog.text("update.menu", .en) == "Check for Updates…")
        #expect(StringCatalog.text("update.menu", .ptBR) == "Verificar atualizações…")
        #expect(StringCatalog.text("update.download", .ptBR) == "Baixar")
        #expect(StringCatalog.text("update.skip", .en) == "Skip This Version")
        #expect(StringCatalog.text("update.later", .ptBR) == "Depois")

        func source(_ relative: String) throws -> String {
            try String(contentsOf: Self.repoRoot.appendingPathComponent(relative), encoding: .utf8)
        }
        let app = try source("Sources/GlassSolitaireApp/GlassSolitaireApp.swift")
        #expect(app.contains("CommandGroup(after: .appInfo)"))
        #expect(app.contains("update.menu"))
        #expect(app.contains("checkAutomatically()"))
        let settings = try source("Sources/GlassSolitaireApp/SoundSettingsView.swift")
        #expect(settings.contains("update.settings.automatic"))
        let project = try source("GlassSolitaire.xcodeproj/project.pbxproj")
        #expect(project.components(separatedBy: "MARKETING_VERSION = 2.1.3;").count - 1 == 3)
        #expect(WhatsNewRelease.currentID == "2.1.3")
        let entitlements = try source("Resources/GlassSolitaire.entitlements")
        #expect(entitlements.contains("com.apple.security.network.client"))

        for id in ["look", "shortcuts", "fpshud", "storage", "polish", "volume"] {
            for lang in [CatalogLanguage.en, CatalogLanguage.ptBR] {
                for field in ["title", "body"] {
                    let value = StringCatalog.text("whatsNew.\(id).\(field)", lang)
                    #expect(!value.isEmpty && value != "whatsNew.\(id).\(field)")
                    #expect(!value.localizedCaseInsensitiveContains("pan" + "tone") && !value.localizedCaseInsensitiveContains("brux" + "o"))
                }
            }
        }
    }
}

private actor RequestBox {
    var request: URLRequest?
    func store(_ request: URLRequest) { self.request = request }
}
