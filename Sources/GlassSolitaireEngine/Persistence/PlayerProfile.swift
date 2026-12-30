import Foundation
/// Which card-handling samples the table plays. Deck ("Baralho") is the default for new players.
public enum CardSoundSet: String, Codable, Equatable, Sendable, CaseIterable {
    /// The bundled CC0 card recordings in `DeckSounds`.
    case deck
    /// Kenney Casino Audio clips bundled with the native app.
    case casino

    /// Older builds saved `"classic"` for legacy sound samples, which are no longer bundled.
    /// That choice, and any unknown value, reads as Deck so the table never looks for a missing file.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = raw == CardSoundSet.casino.rawValue ? .casino : .deck
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Legacy card motion choice. The table now always draws solid overlap: the card underneath
/// stays fully drawn and the moving card comes over it and covers it. The fade choice was removed;
/// this type only remains so profiles saved by older builds still decode.
public enum CardMotionStyle: String, Codable, Equatable, Sendable, CaseIterable {
    /// Legacy value from older profiles. Read as solid overlap.
    case fade
    /// The card underneath stays fully drawn. The other card comes over it and covers it.
    case overlap
}

/// How double-clicking a card on the table behaves.
public enum DoubleClickAssistMode: String, Codable, Equatable, Sendable, CaseIterable {
    /// Move the card to a foundation or its next valid pile (default).
    case anyValidMove
    /// Move the card only to a valid foundation pile.
    case foundationsOnly
    /// Double-clicking a card does not move it.
    case off

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = DoubleClickAssistMode(rawValue: raw) ?? .anyValidMove
    }

    public var localizationKey: String {
        switch self {
        case .anyValidMove: "settings.doubleClick.anyValidMove"
        case .foundationsOnly: "settings.doubleClick.foundationsOnly"
        case .off: "settings.doubleClick.off"
        }
    }
}

/// How far apart cascade cards fan down a column. Normal is the original layout.
public enum CardSpacing: String, Codable, Equatable, Sendable, CaseIterable {
    case compact
    case normal
    case relaxed

    /// Multiplier applied to the face-up and face-down fan offsets.
    public var fanFactor: Double {
        switch self {
        case .compact: 0.7
        case .normal: 1
        case .relaxed: 1.35
        }
    }
}

/// What a tableau column does when it grows taller than the visible table.
public enum TallColumnBehavior: String, Codable, Equatable, Sendable, CaseIterable {
    /// Compress the fan so the whole column fits (default).
    case shrinkToFit
    /// Keep the chosen card spacing and let the table scroll.
    case fixedSpacingScroll
}

/// Internal light color of the Frisco Liquid Glass deck.
public enum FriscoGlowColor: String, Codable, Equatable, Sendable, CaseIterable {
    /// Warm sunlit yellow (#F5DF4D).
    case goldenGate
    /// Soft sea-glass cyan (#87CED2).
    case theBay
    /// Frosted pearl white (default, #F0EEE9).
    case fogCity
    /// User-chosen custom hex / ColorPicker color.
    case custom

    public static let defaultCustomHex = "#F5DF4D"

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "goldenGate", "solar":
            self = .goldenGate
        case "theBay", "seaGlass", "aqua":
            self = .theBay
        case "fogCity", "cloud":
            self = .fogCity
        case "custom":
            self = .custom
        default:
            self = .fogCity
        }
    }

    public var localizationKey: String {
        switch self {
        case .goldenGate: "settings.friscoGlow.goldenGate"
        case .theBay: "settings.friscoGlow.theBay"
        case .fogCity: "settings.friscoGlow.fogCity"
        case .custom: "settings.friscoGlow.custom"
        }
    }

    /// Core internal light, sRGB 0...1 (for .custom, uses defaultCustomHex; prefer coreSRGB(customHex:)).
    public var coreSRGB: SIMD3<Float> {
        switch self {
        case .goldenGate: SIMD3(245 / 255, 223 / 255, 77 / 255)
        case .theBay: SIMD3(135 / 255, 206 / 255, 210 / 255)
        case .fogCity: SIMD3(240 / 255, 238 / 255, 233 / 255)
        case .custom: Self.customCoreSRGB(fromHex: Self.defaultCustomHex)
        }
    }

    /// Bright highlight of the internal light, sRGB 0...1 (for .custom, uses defaultCustomHex; prefer highlightSRGB(customHex:)).
    public var highlightSRGB: SIMD3<Float> {
        switch self {
        case .goldenGate: SIMD3(1, 245 / 255, 184 / 255)
        case .theBay: SIMD3(204 / 255, 245 / 255, 247 / 255)
        case .fogCity: SIMD3(1, 1, 1)
        case .custom: Self.customHighlightSRGB(fromHex: Self.defaultCustomHex)
        }
    }

    /// Core internal light resolved with the profile custom hex when .custom is selected.
    public func coreSRGB(customHex: String) -> SIMD3<Float> {
        switch self {
        case .custom: Self.customCoreSRGB(fromHex: customHex)
        default: coreSRGB
        }
    }

    /// Highlight internal light resolved with the profile custom hex when .custom is selected.
    public func highlightSRGB(customHex: String) -> SIMD3<Float> {
        switch self {
        case .custom: Self.customHighlightSRGB(fromHex: customHex)
        default: highlightSRGB
        }
    }

    /// Normalizes #RRGGBB or RRGGBB (case-insensitive, trimmed) into uppercase #RRGGBB.
    public static func normalizeHex(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, s.allSatisfy({ $0.isHexDigit }) else { return nil }
        return "#\(s.uppercased())"
    }

    /// Parses #RRGGBB or RRGGBB into sRGB components in 0...1.
    public static func srgb(fromHex raw: String) -> SIMD3<Float>? {
        guard let norm = normalizeHex(raw) else { return nil }
        let hex = String(norm.dropFirst())
        guard let value = UInt32(hex, radix: 16) else { return nil }
        let r = Float((value >> 16) & 0xFF) / 255.0
        let g = Float((value >> 8) & 0xFF) / 255.0
        let b = Float(value & 0xFF) / 255.0
        return SIMD3(r, g, b)
    }

    /// Formats sRGB components in 0...1 as uppercase #RRGGBB.
    public static func hex(fromSRGB c: SIMD3<Float>) -> String {
        let r = Int((min(max(c.x, 0), 1) * 255).rounded())
        let g = Int((min(max(c.y, 0), 1) * 255).rounded())
        let b = Int((min(max(c.z, 0), 1) * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    /// Derives a luminous glass core sRGB color from a custom hex, with a gentle luminance floor
    /// so even very dark picked colors still produce a clean tinted glow instead of muddy black.
    public static func customCoreSRGB(fromHex raw: String) -> SIMD3<Float> {
        guard let c = srgb(fromHex: raw) else { return FriscoGlowColor.goldenGate.coreSRGB }
        let peak = max(c.x, max(c.y, c.z))
        if peak < 0.28 {
            let lift = (0.28 - peak) * 0.65
            return SIMD3(min(c.x + lift, 1), min(c.y + lift, 1), min(c.z + lift, 1))
        }
        return c
    }

    /// Derives a soft luminous highlight sRGB color from a custom hex, matching the highlight
    /// lift proportion of the curated presets.
    public static func customHighlightSRGB(fromHex raw: String) -> SIMD3<Float> {
        let core = customCoreSRGB(fromHex: raw)
        let white = SIMD3<Float>(1, 1, 1)
        return core + (white - core) * 0.52
    }
}

/// Statistics, favorites, the deal number last chosen for each game, the interface language,
/// and the optional cardset, table, sound, hint, and motion choices.
public struct PlayerProfile: Codable, Equatable, Sendable {
    public var stats: [String: GameStats]
    public var favorites: [String]
    public var dealNumbers: [String: Int]
    /// Deal numbers already won in each game. New Deal and New Solvable Deal skip them.
    public var wonDealsByGameID: [String: Set<Int>]
    public var language: AppLanguage
    /// `builtin` keeps the canvas cards. `classic` selects the bundled Classic deck.
    /// Any other value is a discovered cardset directory name.
    public var cardsetID: String
    /// `felt.<name>` selects a built-in felt. `tile.<relative path>` selects a file under `data/tiles`.
    public var tableID: String
    public var soundEnabled: Bool
    /// Deck plays the bundled CC0 card recordings. Casino plays the Kenney clips.
    public var soundSet: CardSoundSet
    /// Master volume, reversed undo, and the per-event choices.
    public var soundSettings: SoundSettings
    /// Orange outlines on legal places while a card is selected. A hint the player asks for is separate.
    public var automaticHints: Bool
    /// Background winnability check for games that finished inside the automatic budget.
    public var automaticSolver: Bool
    /// Which search the solver uses. `.automatic` picks per game.
    public var solverStrategy: SolverStrategy
    /// Direct-download builds check GitHub Releases in the background at launch. On by default.
    public var automaticUpdateChecksEnabled: Bool
    /// The release version the player chose to skip with **Skip This Version**. nil when none.
    /// Only automatic checks respect it; **Check for Updates…** still reports that version.
    public var skippedUpdateVersion: String?
    /// Always `.overlap`. Kept so older saved profiles keep their key; a stored `"fade"` reads as overlap.
    /// Cascade fan spacing. Compact fits long Spider and Klondike columns; relaxed shows more of each card.
    public var cardSpacing: CardSpacing
    /// Tall columns shrink to fit (default) or keep fixed spacing and scroll.
    public var tallColumnBehavior: TallColumnBehavior
    /// Default Ray Tracing preference for fresh profiles: off, so the table starts at 60 fps.
    /// Ray Tracing stays available as an opt-in in Settings, paced at 30 fps.
    public static var defaultRayTracingEnabled: Bool { false }

    /// Frisco internal light color.
    public var friscoGlow: FriscoGlowColor
    /// User-chosen hex color (#RRGGBB) used when friscoGlow == .custom.
    public var friscoCustomGlowHex: String
    /// Frisco hardware ray tracing (soft shadows, glass reflections, caustics).
    public var friscoRayTracing: Bool
    /// Pro FPS HUD: a small Liquid Glass pill with the real presented frame rate and GPU time.
    /// Off by default, on a fresh install and after Erase Local Data.
    public var showFPSHUD: Bool
    /// How double-clicking a card behaves (any valid move, foundations only, or off).
    public var doubleClickAssist: DoubleClickAssistMode
    /// When enabled, safe foundation moves advance automatically after each player move.
    public var automaticAutoComplete: Bool
    /// File name (inside the app's Application Support folder) of the player's own table
    /// background image, a HEIC or JPEG copied there by "Choose Image from Mac…". nil uses the felt.
    public var customTableBackground: String?
    /// Layout of the saved profile. Profiles from v1.0.x have no value and read as 1.
    public var schemaVersion: Int
    /// Random identifier for this installation, created once and kept locally. Contains no personal data.
    /// Empty until the store assigns one.
    public var installId: String
    /// When any part of the profile last changed.
    public var modifiedAt: Date?
    /// When appearance, sound, play settings, language, deal numbers, or the table image last changed.
    public var preferencesModifiedAt: Date?
    /// When favorites or their removal records last changed.
    public var favoritesModifiedAt: Date?
    /// When each removed favorite was removed, so a later merge can keep the removal
    /// instead of bringing the favorite back from an older copy.
    public var favoriteTombstones: [String: Date]
    /// The felt last chosen, kept while a tile or the player's own image is the table background,
    /// so the felt returns when that background is removed.
    public var lastFeltID: String?
    public var cardMotion: CardMotionStyle {
        get { .overlap }
        set { _ = newValue }
    }

    public init(
        stats: [String: GameStats] = [:],
        favorites: [String] = [],
        dealNumbers: [String: Int] = [:],
        wonDealsByGameID: [String: Set<Int>] = [:],
        language: AppLanguage = .system,
        cardsetID: String = AppearanceID.defaultCardset,
        tableID: String = AppearanceID.defaultTable,
        soundEnabled: Bool = true,
        soundSet: CardSoundSet = .deck,
        soundSettings: SoundSettings = SoundSettings(),
        automaticHints: Bool = true,
        automaticSolver: Bool = false,
        solverStrategy: SolverStrategy = .automatic,
        automaticUpdateChecksEnabled: Bool = true,
        skippedUpdateVersion: String? = nil,
        cardSpacing: CardSpacing = .relaxed,
        tallColumnBehavior: TallColumnBehavior = .shrinkToFit,
        friscoGlow: FriscoGlowColor = .fogCity,
        friscoCustomGlowHex: String = FriscoGlowColor.defaultCustomHex,
        friscoRayTracing: Bool = PlayerProfile.defaultRayTracingEnabled,
        showFPSHUD: Bool = false,
        doubleClickAssist: DoubleClickAssistMode = .anyValidMove,
        automaticAutoComplete: Bool = false,
        customTableBackground: String? = nil,
        cardMotion: CardMotionStyle = .overlap,
        schemaVersion: Int = PlayerProfile.currentSchemaVersion,
        installId: String = "",
        modifiedAt: Date? = nil,
        preferencesModifiedAt: Date? = nil,
        favoritesModifiedAt: Date? = nil,
        favoriteTombstones: [String: Date] = [:],
        lastFeltID: String? = nil
    ) {
        self.stats = stats
        self.favorites = favorites
        self.dealNumbers = dealNumbers
        self.wonDealsByGameID = wonDealsByGameID
        self.language = language
        self.cardsetID = cardsetID
        self.tableID = tableID
        self.soundEnabled = soundEnabled
        self.soundSet = soundSet
        self.soundSettings = soundSettings
        self.automaticHints = automaticHints
        self.automaticSolver = automaticSolver
        self.solverStrategy = solverStrategy
        self.automaticUpdateChecksEnabled = automaticUpdateChecksEnabled
        self.skippedUpdateVersion = Self.cleanVersion(skippedUpdateVersion)
        self.cardSpacing = cardSpacing
        self.tallColumnBehavior = tallColumnBehavior
        self.friscoGlow = friscoGlow
        self.friscoCustomGlowHex = FriscoGlowColor.normalizeHex(friscoCustomGlowHex)
            ?? FriscoGlowColor.defaultCustomHex
        self.friscoRayTracing = friscoRayTracing
        self.showFPSHUD = showFPSHUD
        self.doubleClickAssist = doubleClickAssist
        self.automaticAutoComplete = automaticAutoComplete
        self.customTableBackground = customTableBackground
        self.schemaVersion = schemaVersion
        self.installId = installId
        self.modifiedAt = modifiedAt
        self.preferencesModifiedAt = preferencesModifiedAt
        self.favoritesModifiedAt = favoritesModifiedAt
        self.favoriteTombstones = favoriteTombstones
        self.lastFeltID = lastFeltID
        self.cardMotion = .overlap
        _ = cardMotion
    }

    /// Version written by this build.
    public static let currentSchemaVersion = 2
    /// Version assumed for profiles saved before schemaVersion existed (v1.0.x).
    public static let legacySchemaVersion = 1

    private enum CodingKeys: String, CodingKey {
        case stats
        case favorites
        case dealNumbers
        case wonDealsByGameID
        case language
        case cardsetID
        case tableID
        case soundEnabled
        case soundSet
        case soundSettings
        case automaticHints
        case automaticSolver
        case solverStrategy
        case automaticUpdateChecksEnabled
        case skippedUpdateVersion
        case cardMotion
        case cardMotionStyle
        case cardSpacing
        case tallColumnBehavior
        case friscoGlow
        case friscoCustomGlowHex
        case friscoRayTracing
        case showFPSHUD
        case doubleClickAssist
        case automaticAutoComplete
        case customTableBackground
        case schemaVersion
        case installId
        case modifiedAt
        case preferencesModifiedAt
        case favoritesModifiedAt
        case favoriteTombstones
        case lastFeltID
        // Legacy keys from earlier builds (read-only migration)
        case legacySanFranciscoGlow = "sanFranciscoGlow"
        case legacySanFranciscoCustomGlowHex = "sanFranciscoCustomGlowHex"
        case legacySanFranciscoRayTracing = "sanFranciscoRayTracing"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        stats = try container.decodeIfPresent([String: GameStats].self, forKey: .stats) ?? [:]
        favorites = try container.decodeIfPresent([String].self, forKey: .favorites) ?? []
        dealNumbers = try container.decodeIfPresent([String: Int].self, forKey: .dealNumbers) ?? [:]
        wonDealsByGameID = (try? container.decodeIfPresent([String: Set<Int>].self, forKey: .wonDealsByGameID)) ?? [:]
        language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        let rawCardset = try container.decodeIfPresent(String.self, forKey: .cardsetID) ?? AppearanceID.defaultCardset
        cardsetID = AppearanceID.migrateLegacyCardsetID(rawCardset)
        // A saved profile without a table predates this key and was shown on the earlier default.
        tableID = try container.decodeIfPresent(String.self, forKey: .tableID) ?? AppearanceID.previousDefaultTable
        soundEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        soundSet = (try? container.decodeIfPresent(CardSoundSet.self, forKey: .soundSet)) ?? .deck
        soundSettings = (try? container.decodeIfPresent(SoundSettings.self, forKey: .soundSettings)) ?? SoundSettings()
        automaticHints = try container.decodeIfPresent(Bool.self, forKey: .automaticHints) ?? true
        automaticSolver = try container.decodeIfPresent(Bool.self, forKey: .automaticSolver) ?? false
        // Missing or unknown values read as Automatic, the default.
        solverStrategy = ((try? container.decodeIfPresent(SolverStrategy.self, forKey: .solverStrategy)) ?? nil) ?? .automatic
        // Profiles saved before update checks existed have no keys: checks on, nothing skipped.
        automaticUpdateChecksEnabled = ((try? container.decodeIfPresent(Bool.self, forKey: .automaticUpdateChecksEnabled)) ?? nil) ?? true
        skippedUpdateVersion = Self.cleanVersion((try? container.decodeIfPresent(String.self, forKey: .skippedUpdateVersion)) ?? nil)
        // Missing or unknown values fall back to the default spacing, Relaxed (Amplo).
        // A profile that saved a spacing keeps that choice.
        cardSpacing = (try? container.decodeIfPresent(CardSpacing.self, forKey: .cardSpacing)) ?? .relaxed
        tallColumnBehavior = (try? container.decodeIfPresent(TallColumnBehavior.self, forKey: .tallColumnBehavior)) ?? .shrinkToFit
        let decodedGlow = (try? container.decodeIfPresent(FriscoGlowColor.self, forKey: .friscoGlow))
            ?? (try? container.decodeIfPresent(FriscoGlowColor.self, forKey: .legacySanFranciscoGlow))
        friscoGlow = decodedGlow ?? .fogCity
        let decodedHex = (try? container.decodeIfPresent(String.self, forKey: .friscoCustomGlowHex))
            ?? (try? container.decodeIfPresent(String.self, forKey: .legacySanFranciscoCustomGlowHex))
            ?? nil
        friscoCustomGlowHex = decodedHex.flatMap(FriscoGlowColor.normalizeHex)
            ?? FriscoGlowColor.defaultCustomHex
        let decodedRT = (try? container.decodeIfPresent(Bool.self, forKey: .friscoRayTracing))
            ?? (try? container.decodeIfPresent(Bool.self, forKey: .legacySanFranciscoRayTracing))
        friscoRayTracing = decodedRT ?? PlayerProfile.defaultRayTracingEnabled
        // Profiles saved before the FPS HUD existed have no key and keep it off.
        showFPSHUD = ((try? container.decodeIfPresent(Bool.self, forKey: .showFPSHUD)) ?? nil) ?? false
        doubleClickAssist = ((try? container.decodeIfPresent(DoubleClickAssistMode.self, forKey: .doubleClickAssist)) ?? nil) ?? .anyValidMove
        automaticAutoComplete = ((try? container.decodeIfPresent(Bool.self, forKey: .automaticAutoComplete)) ?? nil) ?? false
        let customBackground = (try? container.decodeIfPresent(String.self, forKey: .customTableBackground)) ?? nil
        customTableBackground = customBackground.flatMap { name in
            // Only a plain file name inside the app folder is accepted.
            guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains(".."),
                  !name.contains("\\"), !name.contains(":"), !name.contains("\0") else { return nil }
            return name
        }
        // Older builds saved "fade" (or used the key cardMotionStyle). Both read without error,
        // and the table always uses solid overlap now.
        if (try? container.decodeIfPresent(String.self, forKey: .cardMotion)) == nil {
            _ = try? container.decodeIfPresent(String.self, forKey: .cardMotionStyle)
        }
        schemaVersion = (try? container.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? PlayerProfile.legacySchemaVersion
        let decodedInstall = (try? container.decodeIfPresent(String.self, forKey: .installId)) ?? nil
        installId = decodedInstall.flatMap { UUID(uuidString: $0)?.uuidString } ?? ""
        modifiedAt = (try? container.decodeIfPresent(Date.self, forKey: .modifiedAt)) ?? nil
        preferencesModifiedAt = (try? container.decodeIfPresent(Date.self, forKey: .preferencesModifiedAt)) ?? nil
        favoritesModifiedAt = (try? container.decodeIfPresent(Date.self, forKey: .favoritesModifiedAt)) ?? nil
        favoriteTombstones = ((try? container.decodeIfPresent([String: Date].self, forKey: .favoriteTombstones)) ?? nil) ?? [:]
        // A game that is a favorite is not recorded as removed.
        for id in favorites { favoriteTombstones.removeValue(forKey: id) }
        let decodedFelt = (try? container.decodeIfPresent(String.self, forKey: .lastFeltID)) ?? nil
        lastFeltID = decodedFelt.flatMap { $0.isEmpty ? nil : $0 }
        cardMotion = .overlap
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(stats, forKey: .stats)
        try container.encode(favorites, forKey: .favorites)
        try container.encode(dealNumbers, forKey: .dealNumbers)
        try container.encode(wonDealsByGameID, forKey: .wonDealsByGameID)
        try container.encode(language, forKey: .language)
        try container.encode(cardsetID, forKey: .cardsetID)
        try container.encode(tableID, forKey: .tableID)
        try container.encode(soundEnabled, forKey: .soundEnabled)
        try container.encode(soundSet, forKey: .soundSet)
        try container.encode(soundSettings, forKey: .soundSettings)
        try container.encode(automaticHints, forKey: .automaticHints)
        try container.encode(automaticSolver, forKey: .automaticSolver)
        try container.encode(solverStrategy, forKey: .solverStrategy)
        try container.encode(automaticUpdateChecksEnabled, forKey: .automaticUpdateChecksEnabled)
        try container.encodeIfPresent(skippedUpdateVersion, forKey: .skippedUpdateVersion)
        try container.encode(cardSpacing, forKey: .cardSpacing)
        try container.encode(tallColumnBehavior, forKey: .tallColumnBehavior)
        try container.encode(friscoGlow, forKey: .friscoGlow)
        try container.encode(friscoCustomGlowHex, forKey: .friscoCustomGlowHex)
        try container.encode(friscoRayTracing, forKey: .friscoRayTracing)
        try container.encode(showFPSHUD, forKey: .showFPSHUD)
        try container.encode(doubleClickAssist, forKey: .doubleClickAssist)
        try container.encode(automaticAutoComplete, forKey: .automaticAutoComplete)
        try container.encodeIfPresent(customTableBackground, forKey: .customTableBackground)
        try container.encode(CardMotionStyle.overlap, forKey: .cardMotion)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        if !installId.isEmpty {
            try container.encode(installId, forKey: .installId)
        }
        try container.encodeIfPresent(modifiedAt, forKey: .modifiedAt)
        try container.encodeIfPresent(preferencesModifiedAt, forKey: .preferencesModifiedAt)
        try container.encodeIfPresent(favoritesModifiedAt, forKey: .favoritesModifiedAt)
        if !favoriteTombstones.isEmpty {
            try container.encode(favoriteTombstones, forKey: .favoriteTombstones)
        }
        try container.encodeIfPresent(lastFeltID, forKey: .lastFeltID)
    }

    /// A skipped version is kept only when it parses as a release version.
    public static func cleanVersion(_ raw: String?) -> String? {
        guard let raw, let version = ReleaseVersion(raw) else { return nil }
        return version.description
    }

    public func isFavorite(_ gameID: String) -> Bool {
        favorites.contains(gameID)
    }

    /// Appends a new favorite. Toggling an existing favorite removes it and keeps the rest in order.
    public mutating func toggleFavorite(_ gameID: String, at date: Date = Date()) {
        if let index = favorites.firstIndex(of: gameID) {
            favorites.remove(at: index)
            favoriteTombstones[gameID] = date
        } else {
            favorites.append(gameID)
            favoriteTombstones.removeValue(forKey: gameID)
        }
    }

    /// When this game was removed from favorites, if it is not a favorite now.
    public func favoriteRemovedAt(_ gameID: String) -> Date? {
        guard !favorites.contains(gameID) else { return nil }
        return favoriteTombstones[gameID]
    }

    /// True when appearance, sound, play settings, language, deal numbers, or the table image differ.
    /// Same saved content, ignoring schema version, installation identifier, and change dates.
    public func hasSameContent(as other: PlayerProfile) -> Bool {
        !preferencesDiffer(from: other)
            && favorites == other.favorites
            && favoriteTombstones == other.favoriteTombstones
            && stats.count == other.stats.count
            && stats.allSatisfy { id, record in
                other.stats[id].map { record.hasSameResults(as: $0) } ?? false
            }
    }

    public func preferencesDiffer(from other: PlayerProfile) -> Bool {
        language != other.language
            || cardsetID != other.cardsetID
            || tableID != other.tableID
            || soundEnabled != other.soundEnabled
            || soundSet != other.soundSet
            || soundSettings != other.soundSettings
            || automaticHints != other.automaticHints
            || automaticSolver != other.automaticSolver
            || solverStrategy != other.solverStrategy
            || automaticUpdateChecksEnabled != other.automaticUpdateChecksEnabled
            || skippedUpdateVersion != other.skippedUpdateVersion
            || cardSpacing != other.cardSpacing
            || tallColumnBehavior != other.tallColumnBehavior
            || friscoGlow != other.friscoGlow
            || friscoCustomGlowHex != other.friscoCustomGlowHex
            || friscoRayTracing != other.friscoRayTracing
            || showFPSHUD != other.showFPSHUD
            || doubleClickAssist != other.doubleClickAssist
            || automaticAutoComplete != other.automaticAutoComplete
            || customTableBackground != other.customTableBackground
            || dealNumbers != other.dealNumbers
            || wonDealsByGameID != other.wonDealsByGameID
            || lastFeltID != other.lastFeltID
    }

    /// Prepares the profile for writing: current schema version, an installation identifier,
    /// and change dates. A section's date moves only when that section changed since the profile
    /// already on disk, so saving an unchanged profile keeps its dates. Sections saved by v1.0.x
    /// have no date yet and receive one on this save.
    public mutating func prepareForSave(previous: PlayerProfile?, at now: Date = Date()) {
        schemaVersion = max(schemaVersion, PlayerProfile.currentSchemaVersion)
        if installId.isEmpty || UUID(uuidString: installId) == nil {
            if let kept = previous?.installId, UUID(uuidString: kept) != nil {
                installId = kept
            } else {
                installId = UUID().uuidString
            }
        }
        var preferencesChanged = preferencesModifiedAt == nil
        var favoritesChanged = favoritesModifiedAt == nil
        if let previous {
            if preferencesDiffer(from: previous) { preferencesChanged = true }
            if favorites != previous.favorites || favoriteTombstones != previous.favoriteTombstones {
                favoritesChanged = true
            }
        }
        if preferencesChanged {
            preferencesModifiedAt = now
        }
        if favoritesChanged {
            favoritesModifiedAt = now
        }

        var statsChanged = false
        for (id, record) in stats {
            var updated = record
            if let old = previous?.stats[id] {
                if !record.hasSameResults(as: old) {
                    updated.modifiedAt = now
                    statsChanged = true
                } else if updated.modifiedAt == nil {
                    updated.modifiedAt = old.modifiedAt ?? now
                    if old.modifiedAt == nil { statsChanged = true }
                }
            } else {
                if updated.modifiedAt == nil { updated.modifiedAt = now }
                statsChanged = true
            }
            stats[id] = updated
        }
        if let previous, previous.stats.keys.contains(where: { stats[$0] == nil }) {
            statsChanged = true
        }

        if modifiedAt == nil || preferencesChanged || favoritesChanged || statsChanged {
            modifiedAt = now
        }
    }


    public func dealNumber(for gameID: String) -> Int {
        DealNumberLimits.clamp(dealNumbers[gameID] ?? 1)
    }

    /// Deal numbers already won in this game.
    public func wonDeals(for gameID: String) -> Set<Int> {
        wonDealsByGameID[gameID] ?? []
    }

    /// Remembers that this deal was won, so New Deal and New Solvable Deal skip it later.
    public mutating func noteWonDeal(_ number: Int, for gameID: String) {
        guard DealNumberLimits.contains(number) else { return }
        wonDealsByGameID[gameID, default: []].insert(number)
    }

    public mutating func noteDeal(_ number: Int, for gameID: String) {
        dealNumbers[gameID] = DealNumberLimits.clamp(number)
    }

    /// Brings deal numbers restored from a saved profile into the allowed range.
    public mutating func clampDealNumbers() {
        for (id, number) in dealNumbers {
            dealNumbers[id] = DealNumberLimits.clamp(number)
        }
    }

    public mutating func noteResult(gameID: String, won: Bool, moves: Int, seconds: Double) {
        var record = stats[gameID] ?? GameStats()
        if won {
            record.recordWin(moves: moves, seconds: seconds)
        } else {
            record.recordLoss()
        }
        stats[gameID] = record
    }

    public func stats(for gameID: String) -> GameStats {
        stats[gameID] ?? GameStats()
    }
}
