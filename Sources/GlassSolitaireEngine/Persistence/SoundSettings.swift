import Foundation

/// The events the player can adjust one by one in Settings > Sound.
/// `droppair` (removing a pair) shares the `drop` settings.
public enum SoundEvent: String, Codable, CaseIterable, Sendable, Hashable {
    case deal01
    case dealwaste
    case turnwaste
    case move
    case drop
    case victory
    case specialVictory

    /// The settings event for a clip name the table asks to play.
    public static func forClipName(_ name: String) -> SoundEvent? {
        switch name {
        case "deal01": .deal01
        case "dealwaste": .dealwaste
        case "turnwaste": .turnwaste
        case "move": .move
        case "drop", "droppair": .drop
        case "gamewon", "victory": .victory
        case "gamewonSpecial", "specialVictory": .specialVictory
        default: nil
        }
    }

    public var isVictory: Bool { self == .victory || self == .specialVictory }
}

/// Per-event sound choice: on/off, which clip (or random), and its own volume.
public struct SoundEventSettings: Codable, Equatable, Sendable {
    public static let randomSelection = "random"

    public var enabled: Bool
    /// `random` or a clip id (the WAV file name without extension).
    public var selection: String
    /// 0...1, multiplied by the master volume when the clip plays.
    public var volume: Double

    public init(enabled: Bool = true, selection: String = SoundEventSettings.randomSelection, volume: Double = 1) {
        self.enabled = enabled
        self.selection = selection
        self.volume = SoundSettings.clampVolume(volume)
    }

    private enum CodingKeys: String, CodingKey { case enabled, selection, volume }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? container.decodeIfPresent(Bool.self, forKey: .enabled)) ?? true
        selection = (try? container.decodeIfPresent(String.self, forKey: .selection)) ?? SoundEventSettings.randomSelection
        volume = SoundSettings.clampVolume((try? container.decodeIfPresent(Double.self, forKey: .volume)) ?? 1)
    }
}

/// Everything in the Sound settings besides the on/off switch and the pack, which keep their own keys.
public struct SoundSettings: Codable, Equatable, Sendable {
    public var masterVolume: Double
    /// Undo plays the undone action's clip backwards. Redo always plays it forward.
    public var reversedUndoEnabled: Bool
    public var events: [String: SoundEventSettings]

    public init(
        masterVolume: Double = 1,
        reversedUndoEnabled: Bool = true,
        events: [String: SoundEventSettings] = [:]
    ) {
        self.masterVolume = SoundSettings.clampVolume(masterVolume)
        self.reversedUndoEnabled = reversedUndoEnabled
        self.events = events
    }

    public static func clampVolume(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return min(1, max(0, value))
    }

    /// The saved choice for an event, or its default for the current pack.
    public func settings(for event: SoundEvent) -> SoundEventSettings {
        settings(for: event, pack: .deck)
    }

    public func settings(for event: SoundEvent, pack: CardSoundSet) -> SoundEventSettings {
        events[SoundSettings.key(event, pack: pack)] ?? SoundSettings.defaultSettings(for: event, pack: pack)
    }

    /// Per-event choices are kept separately for each pack, so switching packs keeps each pack's
    /// own choices and defaults. The Deck pack stores plain event names, as earlier builds did.
    static func key(_ event: SoundEvent, pack: CardSoundSet) -> String {
        pack == .deck ? event.rawValue : pack.rawValue + "." + event.rawValue
    }

    /// Deck defaults chosen for the app: full deal, draw from stock, card tap 4, random moves,
    /// card slap 2, steel drum win, and the fanfare for a special win.
    /// Casino defaults stay random among the Kenney variations, with the same two win sounds.
    public static func defaultSettings(for event: SoundEvent, pack: CardSoundSet = .deck) -> SoundEventSettings {
        if event.isVictory {
            return SoundEventSettings(selection: event == .victory ? VictorySounds.defaultVictory : VictorySounds.defaultSpecialVictory)
        }
        guard pack == .deck else { return SoundEventSettings() }
        switch event {
        case .deal01: return SoundEventSettings(selection: "deal01-4-full-deal")
        case .dealwaste: return SoundEventSettings(selection: "dealwaste-5-draw-from-stock")
        case .turnwaste: return SoundEventSettings(selection: "turnwaste-4-card-tap")
        case .drop: return SoundEventSettings(selection: "drop-2-card-slap")
        default: return SoundEventSettings()
        }
    }

    public mutating func set(_ settings: SoundEventSettings, for event: SoundEvent) {
        set(settings, for: event, pack: .deck)
    }

    public mutating func set(_ settings: SoundEventSettings, for event: SoundEvent, pack: CardSoundSet) {
        events[SoundSettings.key(event, pack: pack)] = settings
    }

    public mutating func resetEvents() {
        events = [:]
    }

    /// Volume a clip of this event plays at.
    public func effectiveVolume(for event: SoundEvent, pack: CardSoundSet = .deck) -> Double {
        masterVolume * settings(for: event, pack: pack).volume
    }

    private enum CodingKeys: String, CodingKey { case masterVolume, reversedUndoEnabled, events }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        masterVolume = SoundSettings.clampVolume((try? container.decodeIfPresent(Double.self, forKey: .masterVolume)) ?? 1)
        reversedUndoEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .reversedUndoEnabled)) ?? true
        // Stored as a plain dictionary keyed by the event's raw value, so unknown events are skipped.
        let raw = (try? container.decodeIfPresent([String: SoundEventSettings].self, forKey: .events)) ?? [:]
        events = raw
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(masterVolume, forKey: .masterVolume)
        try container.encode(reversedUndoEnabled, forKey: .reversedUndoEnabled)
        try container.encode(events, forKey: .events)
    }
}

/// Clip ids of the bundled CC0 win sounds.
public enum VictorySounds {
    public static let all = [
        "01-piano-vitoria",
        "02-vibrafone-vitoria",
        "03-fanfarra-classica",
        "04-pizzicato-subindo",
        "05-cordas-dedilhadas-vitoria",
        "06-steeldrum-subindo"
    ]
    public static let defaultVictory = "06-steeldrum-subindo"
    public static let defaultSpecialVictory = "03-fanfarra-classica"

    /// The special win sound plays on the first win of a game type, or when the win beats the
    /// previous win of that game type in moves or in time.
    public static func isSpecialWin(
        previousWins: Int,
        lastWinMoves: Int?,
        lastWinSeconds: Double?,
        moves: Int,
        seconds: Double
    ) -> Bool {
        if previousWins <= 0 { return true }
        if let lastWinMoves, moves < lastWinMoves { return true }
        if let lastWinSeconds, seconds < lastWinSeconds { return true }
        return false
    }
}
