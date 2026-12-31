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

    /// True while this board must keep every player at volume 0.
    /// The test host has no override and no audible exception.
    private var isRunningUnderTest: Bool {
        WhatsNewRelease.isRunningTests
    }

    /// Volume last applied to a player. Under the test host this is always 0.
    private(set) var lastAppliedVolume: Float = 0
    /// Times a player was left with volume above 0 while under the test host. Must stay 0.
    private(set) var audibleVolumeViolations = 0
    /// Process-wide copy of `audibleVolumeViolations`, so a suite can catch any board.
    private(set) static var audibleVolumeViolationsUnderTest = 0

    /// Volume of the board's current player, if any. Tests read it.
    var currentPlayerVolume: Float? { player?.volume }

    /// Resets the process-wide audible-volume counter. Only tests call this.
    static func resetAudibleVolumeViolationsUnderTest() {
        audibleVolumeViolationsUnderTest = 0
    }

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
    private var cachedData: [URL: Data] = [:]
    private var dealSegmentsCache: [URL: DealAudioSegments] = [:]
    private var synthesizedDealCache: [String: Data] = [:]
    private var reversedPlayers: [URL: AVAudioPlayer] = [:]
    private var reversedData: [URL: Data] = [:]
    private var lastPlayed: [String: URL] = [:]
    private var lastPlayTime: [String: CFAbsoluteTime] = [:]
    private var playbackGeneration: UInt64 = 0
    private var pendingStartTask: Task<Void, Never>?

    /// What the most recent `play` call actually started, if anything.
    private(set) var lastStartedClip: PlayedClip?

    /// Forgets the last started clip so a test can tell whether the next action starts a sound.
    func clearLastStartedClipForTesting() {
        lastStartedClip = nil
    }
    /// Exact duration of the most recently scheduled deal clip (natural or duration-synced).
    private(set) var lastDealAudioDuration: TimeInterval?
    /// How many deal clips have successfully started playing (monotonic counter for tests).
    private(set) var dealPlayCount = 0

    /// Stops the current clip and forgets the player that was playing it.
    func stopPlayback() {
        playbackGeneration &+= 1
        pendingStartTask?.cancel()
        pendingStartTask = nil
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
        synthesizedDealCache.removeAll()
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
        if name == "deal01" {
            return playDeal(duration: nil)
        }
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
        start(next, volume: volume, fallbackURL: url)
        let clip = PlayedClip(event: name, url: url)
        lastStartedClip = clip
        return clip
    }

    /// Top-priority deal playback: never throttled, cleanly fades out any currently sounding clip
    /// without overlap, adapts the deal clip to match `duration` when supplied, and always creates
    /// a fresh in-memory AVAudioPlayer so consecutive deals never drop audio on macOS CoreAudio.
    @discardableResult
    func playDeal(duration targetDuration: TimeInterval?) -> PlayedClip? {
        lastStartedClip = nil
        lastDealAudioDuration = nil
        guard enabled, settings.settings(for: .deal01, pack: pack).enabled else {
            stopPlayback()
            return nil
        }
        guard let url = url(for: "deal01") else {
            stopPlayback()
            return nil
        }
        lastPlayed["deal01"] = url
        lastPlayTime["deal01"] = CFAbsoluteTimeGetCurrent()
        let volume = settings.effectiveVolume(for: .deal01, pack: pack)
        guard let wavData = dealAudioData(for: url, targetDuration: targetDuration),
              let next = try? AVAudioPlayer(data: wavData) else {
            stopPlayback()
            return nil
        }
        silencePlayerIfTesting(next)
        next.prepareToPlay()
        lastDealAudioDuration = WAVFile.duration(wavData) ?? next.duration
        dealPlayCount += 1
        startPriorityDeal(next, volume: volume)
        let clip = PlayedClip(event: "deal01", url: url)
        lastStartedClip = clip
        return clip
    }

    private func rawData(for url: URL) -> Data? {
        if let cached = cachedData[url] { return cached }
        guard Self.isAcceptableSound(at: url), let data = try? Data(contentsOf: url) else { return nil }
        cachedData[url] = data
        return data
    }

    private func dealAudioData(for url: URL, targetDuration: TimeInterval?) -> Data? {
        guard let source = rawData(for: url) else { return nil }
        guard let targetDuration, targetDuration.isFinite, targetDuration > 0 else {
            return source
        }
        let clamped = min(DealAudioSynthesizer.maximumDuration, max(DealAudioSynthesizer.minimumDuration, targetDuration))
        let bucketMs = Int((clamped * 20.0).rounded()) * 50
        let cacheKey = "\(url.path)#\(bucketMs)"
        if let cached = synthesizedDealCache[cacheKey] {
            return cached
        }
        let seg: DealAudioSegments?
        if let existing = dealSegmentsCache[url] {
            seg = existing
        } else if let analyzed = DealAudioSynthesizer.analyze(source) {
            dealSegmentsCache[url] = analyzed
            seg = analyzed
        } else {
            seg = nil
        }
        guard let synthesized = DealAudioSynthesizer.synthesize(from: source, targetDuration: clamped, segments: seg) else {
            return source
        }
        if synthesizedDealCache.count >= 24 {
            synthesizedDealCache.removeAll()
        }
        synthesizedDealCache[cacheKey] = synthesized
        return synthesized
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
        silencePlayerIfTesting(created)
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
        silencePlayerIfTesting(created)
        created.prepareToPlay()
        cachedPlayers[url] = created
        return created
    }

    /// AVAudioPlayer defaults to volume 1. Under the test host, drop that to 0 as soon as
    /// the player exists, before prepare or play.
    private func silencePlayerIfTesting(_ target: AVAudioPlayer) {
        guard isRunningUnderTest else { return }
        target.volume = 0
        if target.volume > 0 {
            audibleVolumeViolations += 1
            Self.audibleVolumeViolationsUnderTest += 1
        }
    }

    /// Volume that may reach the hardware. Under the test host this is always 0, so every
    /// clip path stays silent while audio tests still exercise start, clip choice and counters.
    private func playbackVolume(for requested: Double) -> Float {
        if isRunningUnderTest { return 0 }
        return Float(SoundSettings.clampVolume(requested))
    }

    /// Sets a player's volume and records any audible start under the test host.
    private func applyVolume(_ requested: Double, to target: AVAudioPlayer) {
        let applied = playbackVolume(for: requested)
        target.volume = applied
        lastAppliedVolume = applied
        // Catch a future change that writes a non-zero volume under the test host.
        if isRunningUnderTest && target.volume > 0 {
            audibleVolumeViolations += 1
            Self.audibleVolumeViolationsUnderTest += 1
        }
    }

    /// Single voice: only one clip is ever audible. Before a new clip starts, every player the
    /// board owns (forward and reversed copies) is stopped, so a clip whose reference was lost,
    /// or the same clip retriggered, never keeps sounding under the next one.
    private func start(_ next: AVAudioPlayer, volume: Double, fallbackURL: URL? = nil) {
        playbackGeneration &+= 1
        pendingStartTask?.cancel()
        pendingStartTask = nil
        stopAllPlayers()
        next.currentTime = 0
        applyVolume(volume, to: next)
        next.prepareToPlay()
        peakPlayingPlayerCount = max(peakPlayingPlayerCount, playingPlayerCount)
        player = next
        if !next.play(), let fallbackURL, let data = rawData(for: fallbackURL), let fresh = try? AVAudioPlayer(data: data) {
            silencePlayerIfTesting(fresh)
            applyVolume(volume, to: fresh)
            fresh.prepareToPlay()
            cachedPlayers[fallbackURL] = fresh
            player = fresh
            _ = fresh.play()
        }
        peakPlayingPlayerCount = max(peakPlayingPlayerCount, playingPlayerCount)
    }

    /// Starts a top-priority deal player. If another clip is currently audible, applies a brief
    /// 25 ms fade-out before stopping it and starting the deal so there is never a click/pop or
    /// more than one sounding voice at a time.
    private func startPriorityDeal(_ next: AVAudioPlayer, volume: Double) {
        playbackGeneration &+= 1
        let gen = playbackGeneration
        pendingStartTask?.cancel()
        pendingStartTask = nil

        if let active = player, active.isPlaying {
            // Stop any other stray cached players immediately, then softly fade the active voice.
            for cached in cachedPlayers.values where cached !== active && cached.isPlaying { cached.stop() }
            for cached in reversedPlayers.values where cached !== active && cached.isPlaying { cached.stop() }
            active.setVolume(0, fadeDuration: 0.025)
            pendingStartTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(26))
                guard let self, self.playbackGeneration == gen else { return }
                self.pendingStartTask = nil
                active.stop()
                self.stopAllPlayers()
                next.currentTime = 0
                self.applyVolume(volume, to: next)
                next.prepareToPlay()
                self.player = next
                _ = next.play()
                self.peakPlayingPlayerCount = max(self.peakPlayingPlayerCount, self.playingPlayerCount)
            }
        } else {
            stopAllPlayers()
            next.currentTime = 0
            applyVolume(volume, to: next)
            next.prepareToPlay()
            player = next
            _ = next.play()
            peakPlayingPlayerCount = max(peakPlayingPlayerCount, playingPlayerCount)
        }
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
