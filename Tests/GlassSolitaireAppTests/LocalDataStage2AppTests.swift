import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
private func stage2Fixture(_ tag: String) -> (dir: URL, defaults: UserDefaults, suite: String) {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-stage2-app-\(tag)-\(UUID().uuidString)", isDirectory: true)
    let suite = "io.glasssolitaire.tests.stage2.\(tag).\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return (dir, defaults, suite)
}

@Suite("v1.1.0 theme migration and local data reset")
@MainActor
struct LocalDataStage2AppTests {
    @Test("A felt saved by v1.0.x in UserDefaults moves into the profile once, keeping deck, glow, and stats")
    func legacyUserDefaultsThemeMigrates() throws {
        let f = stage2Fixture("migrate")
        defer {
            try? FileManager.default.removeItem(at: f.dir)
            f.defaults.removePersistentDomain(forName: f.suite)
        }
        try FileManager.default.createDirectory(at: f.dir, withIntermediateDirectories: true)
        let json = """
        {"tableID": "felt.lawn", "cardsetID": "classic", "friscoGlow": "fogCity", "favorites": ["klondike"],
         "stats": {"klondike": {"played": 7, "won": 3, "currentStreak": 2, "bestStreak": 2}}}
        """
        try Data(json.utf8).write(to: f.dir.appendingPathComponent(GameStore.profileFileName))
        f.defaults.set("burgundy", forKey: LegacyThemeDefaults.themeKey)

        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        #expect(model.profile.tableID == AppearanceID.felt(FeltTheme.forbiddenFruit.rawValue))
        #expect(model.theme == .forbiddenFruit)
        #expect(model.profile.friscoGlow == .fogCity)
        #expect(model.profile.favorites == ["klondike"])
        #expect(model.profile.stats["klondike"]?.played == 7)
        #expect(model.profile.stats["klondike"]?.won == 3)
        #expect(!LegacyThemeDefaults.hasStoredTheme(in: f.defaults))
        let onDisk = try GameStore(directory: f.dir).loadProfile()
        #expect(onDisk.tableID == model.profile.tableID)
        #expect(UUID(uuidString: onDisk.installId) != nil)
        #expect(onDisk.schemaVersion == PlayerProfile.currentSchemaVersion)

        // A stale legacy key written later never overrides the profile again.
        f.defaults.set("slate", forKey: LegacyThemeDefaults.legacyThemeKey)
        let again = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        #expect(again.theme == .forbiddenFruit)
        #expect(!LegacyThemeDefaults.hasStoredTheme(in: f.defaults))
    }

    @Test("The older PySolNative theme key migrates too, and an explicit profile table wins over a default")
    func legacyNamedThemeKeyMigrates() throws {
        let f = stage2Fixture("migrate-old")
        defer {
            try? FileManager.default.removeItem(at: f.dir)
            f.defaults.removePersistentDomain(forName: f.suite)
        }
        f.defaults.set("royalBlue", forKey: LegacyThemeDefaults.legacyThemeKey)
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        #expect(model.theme == .resonance)
        #expect(!LegacyThemeDefaults.hasStoredTheme(in: f.defaults))

        let g = stage2Fixture("profile-wins")
        defer {
            try? FileManager.default.removeItem(at: g.dir)
            g.defaults.removePersistentDomain(forName: g.suite)
        }
        try FileManager.default.createDirectory(at: g.dir, withIntermediateDirectories: true)
        try Data(#"{"tableID": "felt.obsidian"}"#.utf8).write(to: g.dir.appendingPathComponent(GameStore.profileFileName))
        g.defaults.set("burgundy", forKey: LegacyThemeDefaults.themeKey)
        let kept = AppModel(storeDirectory: g.dir, defaults: g.defaults)
        #expect(kept.theme == .obsidian)
    }

    @Test("Choosing a felt saves it only in the profile and never writes the old UserDefaults key")
    func choosingFeltWritesProfileOnly() throws {
        let f = stage2Fixture("choose")
        defer {
            try? FileManager.default.removeItem(at: f.dir)
            f.defaults.removePersistentDomain(forName: f.suite)
        }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        model.selectFelt(.obsidian)
        let onDisk = try GameStore(directory: f.dir).loadProfile()
        #expect(onDisk.tableID == AppearanceID.felt(FeltTheme.obsidian.rawValue))
        #expect(onDisk.lastFeltID == FeltTheme.obsidian.rawValue)
        #expect(!LegacyThemeDefaults.hasStoredTheme(in: f.defaults))
        #expect(f.defaults.string(forKey: LegacyThemeDefaults.themeKey) == nil)
        let relaunched = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        #expect(relaunched.theme == .obsidian)
    }

    @Test("Erase Local Data clears saved games, stats, favorites, tombstones, preferences, and legacy keys, and starts fresh")
    func eraseLocalDataResetsEverything() throws {
        let f = stage2Fixture("erase")
        defer {
            try? FileManager.default.removeItem(at: f.dir)
            f.defaults.removePersistentDomain(forName: f.suite)
        }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        let originalInstall = model.profile.installId
        #expect(UUID(uuidString: originalInstall) != nil)
        model.selectFelt(.obsidian)
        model.setFriscoGlow(.theBay)
        model.toggleFavorite("spider")
        model.toggleFavorite("yukon")
        model.toggleFavorite("yukon")
        model.profile.noteResult(gameID: "klondike", won: true, moves: 80, seconds: 200)
        model.profile.noteDeal(9, for: "klondike")
        model.searchText = "spider"
        model.favoritesOnly = true
        model.persist()
        let store = GameStore(directory: f.dir)
        #expect(try store.loadSession() != nil)
        #expect(try store.loadProfile().favoriteTombstones["yukon"] != nil)
        f.defaults.set("burgundy", forKey: LegacyThemeDefaults.themeKey)
        f.defaults.set("slate", forKey: LegacyThemeDefaults.legacyThemeKey)
        f.defaults.set(true, forKey: DiagnosticsService.enabledDefaultsKey)
        f.defaults.set("1.0.0", forKey: WhatsNewRelease.defaultsKey)

        model.eraseLocalData()

        let fresh = try store.loadProfile()
        #expect(fresh.favorites.isEmpty)
        #expect(fresh.favoriteTombstones.isEmpty)
        #expect(fresh.stats.isEmpty)
        #expect(fresh.dealNumbers.isEmpty)
        #expect(fresh.tableID == AppearanceID.defaultTable)
        #expect(fresh.friscoGlow == .fogCity)
        #expect(fresh.customTableBackground == nil)
        #expect(UUID(uuidString: fresh.installId) != nil)
        #expect(fresh.installId != originalInstall)
        #expect(try store.loadSession() == nil)
        #expect(try store.loadPreviousSession() == nil)
        #expect(!LegacyThemeDefaults.hasStoredTheme(in: f.defaults))
        #expect(f.defaults.object(forKey: DiagnosticsService.enabledDefaultsKey) == nil)
        #expect(f.defaults.object(forKey: WhatsNewRelease.defaultsKey) == nil)

        #expect(model.profile.favorites.isEmpty)
        #expect(model.profile.stats.isEmpty)
        #expect(model.theme == .itanhaem)
        #expect(model.game.metadata.id == "klondike")
        #expect(model.elapsed == 0)
        #expect(model.searchText.isEmpty)
        #expect(model.favoritesOnly == false)
        #expect(model.canReturnToPreviousGame == false)

        // Later saves keep the fresh state; nothing old comes back after relaunch.
        model.persist()
        let relaunched = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        #expect(relaunched.theme == .itanhaem)
        #expect(relaunched.profile.favorites.isEmpty)
        #expect(relaunched.profile.stats.isEmpty)
        #expect(relaunched.profile.installId == fresh.installId)
    }

    @Test("Help documents Erase Local Data in English and Brazilian Portuguese with the Settings labels")
    func helpDocumentsEraseLocalData() {
        #expect(HelpContent.missingKeys().isEmpty)
        let sections = HelpContent.sections(for: .diagnostics)
        #expect(sections.contains { $0.id == "diag.erase" })
        let en = HelpContent.text("help.diag.erase.p1", .en)
        let pt = HelpContent.text("help.diag.erase.p1", .ptBR)
        #expect(en.contains(StringCatalog.text("settings.eraseLocalData", .en)))
        #expect(pt.contains(StringCatalog.text("settings.eraseLocalData", .ptBR)))
        #expect(en.contains(StringCatalog.text("settings.data.section", .en)))
        #expect(pt.contains(StringCatalog.text("settings.data.section", .ptBR)))
        // Since v1.1.1, Erase Local Data… lives on its own Data tab, no longer under Appearance.
        #expect(!en.contains("Appearance tab"))
        #expect(!pt.contains("aba Aparência"))
        #expect(en.contains("⌘,"))
        #expect(pt.contains("⌘,"))
        #expect(!en.contains("Command"))
        #expect(!pt.contains("Comando"))
        #expect(HelpContent.text("help.diag.erase.callout", .en).contains("cannot be undone"))
        #expect(HelpContent.text("help.diag.erase.callout", .ptBR).contains("não pode ser desfeito"))
        #expect(HelpContent.topics(matching: "erase local data", language: .en).contains(.diagnostics))
        #expect(HelpContent.topics(matching: "apagar dados locais", language: .ptBR).contains(.diagnostics))
    }
}
