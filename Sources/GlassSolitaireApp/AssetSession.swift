import AppKit
import ImageIO
import AVFoundation
import GlassSolitaireEngine

/// Loads card faces, backs, and table tiles the first time they are drawn, with a bounded LRU cache.
@MainActor
final class CardArt {
    static let defaultMaxCachedImages = 80
    let maxCachedImages: Int
    private var images: [String: NSImage] = [:]
    private var accessOrder: [String] = []
    private var missing: Set<String> = []

    init(maxCachedImages: Int = CardArt.defaultMaxCachedImages) {
        self.maxCachedImages = max(1, maxCachedImages)
    }

    var cachedCount: Int { images.count }

    func clear() {
        images.removeAll()
        accessOrder.removeAll()
        missing.removeAll()
    }

    /// External art above these limits is ignored instead of decoded, so a giant file dropped in a
    /// discovered data folder cannot exhaust memory. Real cardsets and tiles are far smaller.
    static let maxImageFileBytes = 50 * 1024 * 1024
    static let maxImagePixels = 8192

    static func isAcceptableImage(at url: URL) -> Bool {
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int) ?? 0
        guard size <= maxImageFileBytes else { return false }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
        guard CGImageSourceGetCount(source) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int else { return false }
        return width <= maxImagePixels && height <= maxImagePixels
    }

    func image(at url: URL) -> NSImage? {
        let path = url.path
        if let cached = images[path] {
            if let idx = accessOrder.firstIndex(of: path) {
                accessOrder.remove(at: idx)
            }
            accessOrder.append(path)
            return cached
        }
        if missing.contains(path) { return nil }
        guard Self.isAcceptableImage(at: url) else {
            missing.insert(path)
            return nil
        }
        guard let image = NSImage(contentsOf: url), image.isValid, image.size.width > 0 else {
            missing.insert(path)
            return nil
        }
        images[path] = image
        accessOrder.append(path)
        while accessOrder.count > maxCachedImages {
            let evicted = accessOrder.removeFirst()
            images.removeValue(forKey: evicted)
        }
        return image
    }
}

import AVFoundation
import GlassSolitaireEngine

/// One clip that played for a move, kept so Undo can play it backwards and Redo forward.
struct PlayedClip: Equatable {
    var event: String
    var url: URL
}

/// Plays the bundled CC0 sounds. The Deck pack uses the Signature Sounds card recordings, the
/// Casino pack uses the Kenney clips, and both use the same six win sounds.
/// Missing files and a disabled switch stay silent. Card events pick among a few variations.
@MainActor
final class SoundBoard {
    var enabled = true
    /// Kept for existing callers and tests: true when the Casino pack is selected.
    var usesCasino: Bool {
        get { pack == .casino }
        set { pack = newValue ? .casino : .deck }
    }
    var pack: CardSoundSet = .deck
    var settings = SoundSettings()
    /// Legacy original bank. Nothing bundled uses it any more; kept so older callers compile.
    var files: [String: URL] = [:]
    var variations: [String: [URL]] = [:]
    var deckVariations: [String: [URL]] = [:]
    var casinoVariations: [String: [URL]] = [:]
    var victoryClips: [URL] = []

    private var player: AVAudioPlayer?
    private var cachedPlayers: [URL: AVAudioPlayer] = [:]
    private var reversedPlayers: [URL: AVAudioPlayer] = [:]
    private var reversedData: [URL: Data] = [:]
    private var lastPlayed: [String: URL] = [:]
    private var lastPlayTime: [String: CFAbsoluteTime] = [:]

    /// What the most recent `play` call actually started, if anything.
    private(set) var lastStartedClip: PlayedClip?

    /// Stops the current clip and forgets the player that was playing it.
    func stopPlayback() {
        stopAllPlayers()
        player = nil
    }

    func use(_ bank: SoundBank) {
        var next: [String: URL] = [:]
        for (name, path) in bank.files {
            next[name] = URL(fileURLWithPath: path)
        }
        files = next
    }

    func useCasino(_ directory: URL?) {
        casinoVariations = directory.map { CasinoSounds.variations(in: $0) } ?? [:]
        refreshVariations()
    }

    func useDeck(_ directory: URL?) {
        deckVariations = directory.map { DeckSounds.variations(in: $0) } ?? [:]
        refreshVariations()
    }

    func useVictory(_ directory: URL?) {
        victoryClips = VictorySoundBank.clips(in: directory)
    }

    private func refreshVariations() {
        variations = pack == .casino ? casinoVariations : deckVariations
        cachedPlayers.removeAll()
        stopPlayback()
    }

    func select(pack newPack: CardSoundSet) {
        guard newPack != pack else { return }
        pack = newPack
        refreshVariations()
    }

    private func packVariations(_ pack: CardSoundSet) -> [String: [URL]] {
        pack == .casino ? casinoVariations : deckVariations
    }

    /// Every clip that can play for an event in the current pack, in list order.
    func choices(for event: SoundEvent) -> [URL] {
        choices(for: event, pack: pack)
    }

    func choices(for event: SoundEvent, pack: CardSoundSet) -> [URL] {
        if event.isVictory { return victoryClips }
        return packVariations(pack)[event.rawValue] ?? []
    }

    /// Clip choices for undo/redo when reversed undo is off.
    private func fallbackChoices(_ name: String) -> [URL] {
        packVariations(pack)[name] ?? []
    }

    /// Picks the clip for an event from the per-event selection.
    private func choose(event: SoundEvent, choices: [URL], key: String) -> URL? {
        guard !choices.isEmpty else { return nil }
        let selection = settings.settings(for: event, pack: pack).selection
        if selection != SoundEventSettings.randomSelection,
           let fixed = choices.first(where: { SoundClipLists.clipID($0) == selection }) {
            return fixed
        }
        // Random, the default for win sounds (a fixed default clip), or a clip the other pack does not have.
        if choices.count == 1 { return choices[0] }
        if event.isVictory, selection != SoundEventSettings.randomSelection {
            let wanted = event == .victory ? VictorySounds.defaultVictory : VictorySounds.defaultSpecialVictory
            if let fallback = choices.first(where: { SoundClipLists.clipID($0) == wanted }) { return fallback }
        }
        let previous = lastPlayed[key]
        let pool = choices.filter { $0 != previous }
        return (pool.isEmpty ? choices : pool).randomElement()
    }

    /// The clip that would play next for this event, without starting it. Tests read this.
    func url(for name: String) -> URL? {
        if let event = SoundEvent.forClipName(name) {
            return choose(event: event, choices: choices(for: event), key: name)
        }
        let choices = fallbackChoices(name)
        if choices.isEmpty { return files[name] }
        if choices.count == 1 { return choices[0] }
        let previous = lastPlayed[name]
        let pool = choices.filter { $0 != previous }
        return (pool.isEmpty ? choices : pool).randomElement()
    }

    /// Plays an event. Returns the clip that started, or nil when nothing played.
    @discardableResult
    func play(_ name: String) -> PlayedClip? {
        lastStartedClip = nil
        guard enabled else { return nil }
        let event = SoundEvent.forClipName(name)
        if let event, !settings.settings(for: event, pack: pack).enabled { return nil }
        guard let url = url(for: name) else { return nil }
        let volume = event.map { settings.effectiveVolume(for: $0, pack: pack) } ?? settings.masterVolume
        let now = CFAbsoluteTimeGetCurrent()
        // Throttle rapid repeat bursts (e.g. holding Cmd+Z) so CoreAudio never stalls the main thread.
        if let prev = lastPlayTime[name], now - prev < 0.055 {
            lastPlayed[name] = url
            return nil
        }
        lastPlayTime[name] = now
        lastPlayed[name] = url
        guard let next = forwardPlayer(for: url) else { return nil }
        start(next, volume: volume)
        let clip = PlayedClip(event: name, url: url)
        lastStartedClip = clip
        return clip
    }

    /// Plays the Settings preview of an event at master volume times the event volume.
    func preview(_ event: SoundEvent) {
        guard enabled else { return }
        guard let url = choose(event: event, choices: choices(for: event), key: "preview." + event.rawValue) else { return }
        lastPlayed["preview." + event.rawValue] = url
        guard let next = forwardPlayer(for: url) else { return }
        start(next, volume: settings.effectiveVolume(for: event, pack: pack))
    }

    /// Plays a recorded clip backwards. Falls back to the pack's move clip when nothing was recorded.
    func playReversed(_ clip: PlayedClip?) {
        guard enabled else { return }
        let resolved: PlayedClip?
        if let clip {
            resolved = clip
        } else if let url = url(for: "move") ?? url(for: "undo") {
            resolved = PlayedClip(event: "move", url: url)
        } else {
            resolved = nil
        }
        guard let resolved else { return }
        let event = SoundEvent.forClipName(resolved.event)
        if let event, !settings.settings(for: event, pack: pack).enabled { return }
        let volume = event.map { settings.effectiveVolume(for: $0, pack: pack) } ?? settings.masterVolume
        let now = CFAbsoluteTimeGetCurrent()
        if let prev = lastPlayTime["undo"], now - prev < 0.055 { return }
        lastPlayTime["undo"] = now
        if let cached = reversedPlayers[resolved.url] {
            cached.currentTime = 0
            start(cached, volume: volume)
            return
        }
        guard Self.isAcceptableSound(at: resolved.url),
              let data = try? Data(contentsOf: resolved.url),
              let reversed = WAVFile.reversed(data) else {
            // Not a PCM WAV we can reverse: play it forward rather than stay silent.
            if let next = forwardPlayer(for: resolved.url) { start(next, volume: volume) }
            return
        }
        reversedData[resolved.url] = reversed
        guard let created = try? AVAudioPlayer(data: reversed) else { return }
        created.prepareToPlay()
        reversedPlayers[resolved.url] = created
        start(created, volume: volume)
    }

    /// Plays a recorded clip forward again (Redo).
    func playForward(_ clip: PlayedClip?) {
        guard enabled else { return }
        guard let clip else {
            play("redo")
            return
        }
        let event = SoundEvent.forClipName(clip.event)
        if let event, !settings.settings(for: event, pack: pack).enabled { return }
        let volume = event.map { settings.effectiveVolume(for: $0, pack: pack) } ?? settings.masterVolume
        guard let next = forwardPlayer(for: clip.url) else { return }
        start(next, volume: volume)
    }

    /// Tests read whether a reversed copy was built for a clip.
    func hasReversedCopy(of url: URL) -> Bool { reversedData[url] != nil }
    func reversedCopy(of url: URL) -> Data? {
        if let cached = reversedData[url] { return cached }
        guard let data = try? Data(contentsOf: url), let reversed = WAVFile.reversed(data) else { return nil }
        reversedData[url] = reversed
        return reversed
    }

    private func forwardPlayer(for url: URL) -> AVAudioPlayer? {
        if let cached = cachedPlayers[url] {
            cached.currentTime = 0
            return cached
        }
        guard Self.isAcceptableSound(at: url), let created = try? AVAudioPlayer(contentsOf: url) else { return nil }
        created.prepareToPlay()
        cachedPlayers[url] = created
        return created
    }

    /// Single voice: only one clip is ever audible. Before a new clip starts, every player the
    /// board owns (forward and reversed copies) is stopped, so a clip whose reference was lost,
    /// or the same clip retriggered, never keeps sounding under the next one.
    private func start(_ next: AVAudioPlayer, volume: Double) {
        stopAllPlayers()
        next.currentTime = 0
        peakPlayingPlayerCount = max(peakPlayingPlayerCount, playingPlayerCount)
        next.volume = Float(SoundSettings.clampVolume(volume))
        player = next
        next.play()
        peakPlayingPlayerCount = max(peakPlayingPlayerCount, playingPlayerCount)
    }

    private func stopAllPlayers() {
        player?.stop()
        for cached in cachedPlayers.values where cached.isPlaying { cached.stop() }
        for cached in reversedPlayers.values where cached.isPlaying { cached.stop() }
    }

    /// How many players the board currently has sounding. Tests check it never exceeds one.
    private(set) var peakPlayingPlayerCount = 0

    var playingPlayerCount: Int {
        var seen = Set<ObjectIdentifier>()
        var count = 0
        for candidate in [player].compactMap({ $0 }) + Array(cachedPlayers.values) + Array(reversedPlayers.values) {
            guard seen.insert(ObjectIdentifier(candidate)).inserted else { continue }
            if candidate.isPlaying { count += 1 }
        }
        return count
    }

    static let maxSoundFileBytes = 20 * 1024 * 1024

    static func isAcceptableSound(at url: URL) -> Bool {
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int) ?? 0
        return size <= maxSoundFileBytes
    }
}
