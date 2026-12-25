import Foundation
import Testing
@testable import GlassSolitaireEngine

private func temporaryStore(_ tag: String) -> (GameStore, URL) {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-stage2-\(tag)-\(UUID().uuidString)", isDirectory: true)
    return (GameStore(directory: dir), dir)
}

@Suite("v1.1.0 local sync groundwork")
struct LocalSyncGroundworkTests {
    @Test("A v1.0.x profile without sync metadata decodes with defaults and keeps every choice")
    func legacyProfileDecodesWithMetadataDefaults() throws {
        let json = """
        {
          "stats": {"klondike": {"played": 4, "won": 2, "currentStreak": 1, "bestStreak": 2, "fewestMoves": 90}},
          "favorites": ["klondike", "freecell"],
          "dealNumbers": {"klondike": 12},
          "language": "pt-BR",
          "cardsetID": "frisco.classic",
          "tableID": "felt.obsidian",
          "soundEnabled": false,
          "cardSpacing": "compact",
          "friscoGlow": "theBay",
          "friscoRayTracing": false
        }
        """
        let profile = try JSONDecoder().decode(PlayerProfile.self, from: Data(json.utf8))
        #expect(profile.schemaVersion == PlayerProfile.legacySchemaVersion)
        #expect(profile.installId.isEmpty)
        #expect(profile.modifiedAt == nil)
        #expect(profile.preferencesModifiedAt == nil)
        #expect(profile.favoritesModifiedAt == nil)
        #expect(profile.favoriteTombstones.isEmpty)
        #expect(profile.lastFeltID == nil)
        #expect(profile.stats["klondike"]?.played == 4)
        #expect(profile.stats["klondike"]?.modifiedAt == nil)
        #expect(profile.favorites == ["klondike", "freecell"])
        #expect(profile.dealNumber(for: "klondike") == 12)
        #expect(profile.language == .ptBR)
        #expect(profile.tableID == "felt.obsidian")
        #expect(profile.soundEnabled == false)
        #expect(profile.cardSpacing == .compact)
        #expect(profile.friscoGlow == .theBay)
        #expect(profile.friscoRayTracing == false)
    }

    @Test("Saving a v1.0.x profile writes schema version, installId, and change dates without losing data")
    func savingLegacyProfileAddsMetadata() throws {
        let (store, dir) = temporaryStore("legacy-save")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let json = """
        {"favorites": ["spider"], "tableID": "felt.resonance", "stats": {"spider": {"played": 3, "won": 1, "currentStreak": 0, "bestStreak": 1}}}
        """
        try Data(json.utf8).write(to: dir.appendingPathComponent(GameStore.profileFileName))
        let legacy = try store.loadProfile()
        try store.saveProfile(legacy)
        let saved = try store.loadProfile()
        #expect(saved.schemaVersion == PlayerProfile.currentSchemaVersion)
        #expect(UUID(uuidString: saved.installId) != nil)
        #expect(saved.modifiedAt != nil)
        #expect(saved.preferencesModifiedAt != nil)
        #expect(saved.favoritesModifiedAt != nil)
        #expect(saved.stats["spider"]?.modifiedAt != nil)
        #expect(saved.favorites == ["spider"])
        #expect(saved.tableID == "felt.resonance")
        #expect(saved.stats["spider"]?.played == 3)
        #expect(saved.stats["spider"]?.won == 1)
    }

    @Test("installId is random per install, stored once, and stable across saves and loads")
    func installIDPersists() throws {
        let (storeA, dirA) = temporaryStore("install-a")
        let (storeB, dirB) = temporaryStore("install-b")
        defer {
            try? FileManager.default.removeItem(at: dirA)
            try? FileManager.default.removeItem(at: dirB)
        }
        try storeA.saveProfile(PlayerProfile())
        try storeB.saveProfile(PlayerProfile())
        let first = try storeA.loadProfile().installId
        #expect(UUID(uuidString: first) != nil)
        #expect(first != (try storeB.loadProfile().installId))
        var changed = try storeA.loadProfile()
        changed.toggleFavorite("klondike")
        try storeA.saveProfile(changed)
        #expect(try storeA.loadProfile().installId == first)
        // A snapshot that lost the identifier keeps the one already on disk.
        var withoutID = try storeA.loadProfile()
        withoutID.installId = ""
        try storeA.saveProfile(withoutID)
        #expect(try storeA.loadProfile().installId == first)
    }

    @Test("Change dates move only for the section that changed")
    func modifiedDatesFollowChanges() throws {
        let (store, dir) = temporaryStore("dates")
        defer { try? FileManager.default.removeItem(at: dir) }
        try store.saveProfile(PlayerProfile())
        let initial = try store.loadProfile()
        // Saving the same content keeps every date.
        try store.saveProfile(initial)
        let unchanged = try store.loadProfile()
        #expect(unchanged.modifiedAt == initial.modifiedAt)
        #expect(unchanged.preferencesModifiedAt == initial.preferencesModifiedAt)
        #expect(unchanged.favoritesModifiedAt == initial.favoritesModifiedAt)

        var prefs = unchanged
        prefs.cardSpacing = .compact
        try store.saveProfile(prefs)
        let afterPrefs = try store.loadProfile()
        #expect(afterPrefs.preferencesModifiedAt! >= unchanged.preferencesModifiedAt!)
        #expect(afterPrefs.favoritesModifiedAt == unchanged.favoritesModifiedAt)

        var favs = afterPrefs
        favs.toggleFavorite("yukon")
        try store.saveProfile(favs)
        let afterFavs = try store.loadProfile()
        #expect(afterFavs.favoritesModifiedAt! >= afterPrefs.favoritesModifiedAt!)
        #expect(afterFavs.preferencesModifiedAt == afterPrefs.preferencesModifiedAt)

        var stats = afterFavs
        stats.noteResult(gameID: "yukon", won: true, moves: 50, seconds: 120)
        try store.saveProfile(stats)
        let afterStats = try store.loadProfile()
        #expect(afterStats.stats["yukon"]?.modifiedAt != nil)
        #expect(afterStats.favoritesModifiedAt == afterFavs.favoritesModifiedAt)
        #expect(afterStats.preferencesModifiedAt == afterFavs.preferencesModifiedAt)
    }

    @Test("Favorite tombstones: add, remove records the removal, re-add clears it")
    func favoriteTombstones() throws {
        let (store, dir) = temporaryStore("tombstones")
        defer { try? FileManager.default.removeItem(at: dir) }
        var profile = PlayerProfile()
        let t1 = Date(timeIntervalSinceReferenceDate: 1_000)
        let t2 = Date(timeIntervalSinceReferenceDate: 2_000)
        profile.toggleFavorite("klondike", at: t1)
        #expect(profile.isFavorite("klondike"))
        #expect(profile.favoriteRemovedAt("klondike") == nil)
        profile.toggleFavorite("klondike", at: t2)
        #expect(!profile.isFavorite("klondike"))
        #expect(profile.favoriteRemovedAt("klondike") == t2)
        try store.saveProfile(profile)
        let reloaded = try store.loadProfile()
        #expect(reloaded.favoriteTombstones["klondike"] == t2)
        profile = reloaded
        profile.toggleFavorite("klondike", at: Date(timeIntervalSinceReferenceDate: 3_000))
        #expect(profile.isFavorite("klondike"))
        #expect(profile.favoriteTombstones["klondike"] == nil)
        try store.saveProfile(profile)
        #expect(try store.loadProfile().favoriteTombstones.isEmpty)
    }

    @Test("Saved deals from v1.0.x decode, and new saves carry modifiedAt")
    func savedSessionModifiedAt() throws {
        let (store, dir) = temporaryStore("session")
        defer { try? FileManager.default.removeItem(at: dir) }
        let game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        try store.saveSession(SavedSession(game: game, elapsedSeconds: 5))
        let loaded = try #require(try store.loadSession())
        #expect(loaded.modifiedAt != nil)
        #expect(loaded.elapsedSeconds == 5)

        // Strip modifiedAt to mimic a v1.0.x file.
        let url = dir.appendingPathComponent(GameStore.sessionFileName)
        var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        object.removeValue(forKey: "modifiedAt")
        try JSONSerialization.data(withJSONObject: object).write(to: url)
        let legacy = try #require(try store.loadSession())
        #expect(legacy.modifiedAt == nil)
        #expect(legacy.elapsedSeconds == 5)
        #expect(legacy.version == SavedSession.currentVersion)
    }

    @Test("Erasing local data removes profile, saved deals, quarantined copies, table image, and local solvable deals")
    func eraseAllLocalData() throws {
        let (store, dir) = temporaryStore("erase")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var profile = PlayerProfile()
        profile.toggleFavorite("klondike")
        profile.toggleFavorite("klondike")
        try store.saveProfile(profile)
        let game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        try store.saveSession(SavedSession(game: game, elapsedSeconds: 1))
        try store.savePreviousSession(SavedSession(game: game, elapsedSeconds: 1))
        for name in [GameStore.invalidProfileFileName, GameStore.invalidSessionFileName] + GameStore.customBackgroundFileNames {
            try Data("x".utf8).write(to: dir.appendingPathComponent(name))
        }
        let solvable = dir.appendingPathComponent(GameStore.localSolvableDealsFolderName, isDirectory: true)
        try FileManager.default.createDirectory(at: solvable, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: solvable.appendingPathComponent("klondike.json"))

        try store.eraseAllLocalData(fileManager: .default)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(remaining.isEmpty)
        #expect(try store.loadProfile() == PlayerProfile())
        #expect(try store.loadSession() == nil)
    }

    @Test("Legacy theme keys are read from either name and removed together")
    func legacyThemeDefaults() {
        let suite = "io.glasssolitaire.tests.theme.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(!LegacyThemeDefaults.hasStoredTheme(in: defaults))
        defaults.set("slate", forKey: LegacyThemeDefaults.legacyThemeKey)
        #expect(LegacyThemeDefaults.storedFeltRawValue(in: defaults) == "slate")
        defaults.set("burgundy", forKey: LegacyThemeDefaults.themeKey)
        #expect(LegacyThemeDefaults.storedFeltRawValue(in: defaults) == "burgundy")
        LegacyThemeDefaults.removeStoredTheme(from: defaults)
        #expect(!LegacyThemeDefaults.hasStoredTheme(in: defaults))
    }

    @Test("Erase Local Data strings exist in English and Brazilian Portuguese with the same meaning")
    func eraseStringsLocalized() {
        let en = StringCatalog.table(.en)
        let pt = StringCatalog.table(.ptBR)
        #expect(en["settings.eraseLocalData"] == "Erase Local Data…")
        #expect(pt["settings.eraseLocalData"] == "Apagar dados locais…")
        #expect(en["settings.eraseLocalData.confirm"] == "Erase Local Data")
        #expect(pt["settings.eraseLocalData.confirm"] == "Apagar dados locais")
        for key in ["settings.data.section", "settings.eraseLocalData.caption", "settings.eraseLocalData.title",
                    "settings.eraseLocalData.message", "settings.eraseLocalData.cancel"] {
            #expect(en[key]?.isEmpty == false, "missing en \(key)")
            #expect(pt[key]?.isEmpty == false, "missing pt \(key)")
            #expect(en[key] != pt[key], "untranslated \(key)")
        }
        for word in ["saved games", "statistics", "favorites", "preferences", "local configuration", "cannot be undone"] {
            #expect(en["settings.eraseLocalData.message"]?.contains(word) == true, "en message lacks \(word)")
        }
        for word in ["jogos salvos", "estatísticas", "favoritos", "preferências", "configuração local", "não pode ser desfeita"] {
            #expect(pt["settings.eraseLocalData.message"]?.contains(word) == true, "pt message lacks \(word)")
        }
    }
}
