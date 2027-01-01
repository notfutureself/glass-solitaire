import AppKit
import UniformTypeIdentifiers
import Foundation
import SwiftUI
import GlassSolitaireEngine

struct CardSelection: Equatable {
    var pile: Int
    var index: Int
    var count: Int
}

struct DragSession: Equatable {
    var pile: Int
    var anchorIndex: Int
    var count: Int
    var translation: CGSize
}

/// Draw order for cards. Layout `z` stays below `flight`, so a held card is above every flight,
/// and a flight is above every card that is sitting still. Order inside a band follows layout `z`.
enum CardStacking {
    static let flight = 10_000.0
    static let held = 20_000.0

    static func order(z: Double, held: Bool, flying: Bool) -> Double {
        if held { return Self.held + z }
        if flying { return Self.flight + z }
        return z
    }
}

/// Timing for table motion. The curves ease in and out and do not bounce, so a move
/// does not start or stop with a snap. Durations stay long enough to follow the card.
enum TableMotion {
    /// A card crossing the table. Longer than a short spring, with no overshoot at the end.
    static let flightDuration: TimeInterval = 0.52
    /// How long a completed Spider suit stays as one pile at the top of the column before it flies home.
    static let suitPileHold: TimeInterval = 0.55
    /// A stock card turning face up.
    static let flipDuration: TimeInterval = 0.24
    /// The glide from the drop point into the slot.
    static let settleDuration: TimeInterval = 0.36
    /// A table message or the win card fading in or out.
    static let fadeDuration: TimeInterval = 0.50
    /// How long a card keeps the flight layer. It covers the whole glide.
    static let flightHold: TimeInterval = 0.70
    /// Pause between auto-complete steps, so the next card starts while the last one is still arriving.
    static let replayStep: TimeInterval = 0.38
    /// Show or hide the sidebar. The cards follow the column width each frame, so a cut here
    /// is a cut on the table. Long enough to follow, easing in and out, with no bounce.
    static let reflowDuration: TimeInterval = 0.60

    static var flight: Animation { .smooth(duration: flightDuration, extraBounce: 0) }
    static var flip: Animation { .smooth(duration: flipDuration / 2, extraBounce: 0) }
    static var settle: Animation { .smooth(duration: settleDuration, extraBounce: 0) }
    static var fade: Animation { .smooth(duration: fadeDuration, extraBounce: 0) }
    static var reflow: Animation { .smooth(duration: reflowDuration, extraBounce: 0) }
}

/// The timer runs only while a deal is in progress and the game window is the active window.
enum PlayClock {
    static func advances(won: Bool, replaying: Bool, appActive: Bool, gameWindowIsKey: Bool) -> Bool {
        !won && !replaying && appActive && gameWindowIsKey
    }
}

/// A card leaving the stock. It waits face-down on the stock, then flies to the waste and flips in mid-air.
struct StockDealCard: Identifiable, Equatable {
    var cardID: Int
    var card: Card
    var rect: CGRect
    var z: Double
    var showingFace: Bool
    var flipScale: CGFloat
    var id: Int { cardID }

    var visualCard: Card {
        var visual = card
        visual.faceUp = showingFace
        return visual
    }
}

/// What the table draws under a card that is in the hand. The deal itself does not change until the drop.
enum DragReveal {
    static func restingCards(_ pile: Pile, held: Set<Int>) -> [Card] {
        pile.cards.filter { !held.contains($0.id) }
    }

    /// An empty outline, including a foundation suit or a free-cell mark, while the last cards are held
    /// or still flying toward the slot. The outline stays until those cards have landed.
    static func showsEmptyOutline(_ pile: Pile, held: Set<Int>, inFlight: Set<Int> = []) -> Bool {
        restingCards(pile, held: held, inFlight: inFlight).isEmpty
    }

    static func restingCards(_ pile: Pile, held: Set<Int>, inFlight: Set<Int>) -> [Card] {
        pile.cards.filter { !held.contains($0.id) && !inFlight.contains($0.id) }
    }

    /// Cards that stay on the table. A single-card slot draws only its top card, so the card under
    /// a lifted top card is added at that same rect. A cascade already draws every card.
    static func homeFrames(cards: [CardFrame], piles: [Pile], held: Set<Int>) -> [CardFrame] {
        var frames = cards.filter { !held.contains($0.cardID) }
        let drawn = Dictionary(grouping: cards, by: \.pile)
        for (pileIndex, pileFrames) in drawn {
            guard piles.indices.contains(pileIndex) else { continue }
            let pile = piles[pileIndex]
            let resting = pile.cards.enumerated().filter { !held.contains($0.element.id) }
            guard let revealed = resting.last else { continue }
            if pileFrames.contains(where: { !held.contains($0.cardID) }) { continue }
            guard let anchor = pileFrames.min(by: { $0.index < $1.index }) else { continue }
            frames.append(CardFrame(
                cardID: revealed.element.id,
                pile: pileIndex,
                index: revealed.offset,
                count: max(1, pile.cards.count - revealed.offset),
                rect: anchor.rect,
                z: anchor.z
            ))
        }
        return frames
    }
}

/// Cards that left the layout but should stay fully drawn until another card covers them.
struct LingeringCard: Equatable {
    var frame: CardFrame
    var until: Date
}

enum CardMotionBoard {
    static func update(
        lingering: [LingeringCard],
        previous: [CardFrame],
        current: [CardFrame],
        now: Date,
        hold: TimeInterval
    ) -> [LingeringCard] {
        let currentIDs = Set(current.map(\.cardID))
        var kept = lingering.filter { !currentIDs.contains($0.frame.cardID) && $0.until > now }
        let keptIDs = Set(kept.map(\.frame.cardID))
        let until = now.addingTimeInterval(hold)
        for frame in previous where !currentIDs.contains(frame.cardID) && !keptIDs.contains(frame.cardID) {
            guard current.contains(where: { overlaps($0.rect, frame.rect) }) else { continue }
            kept.append(LingeringCard(frame: frame, until: until))
        }
        return kept
    }

    /// True when one card's body covers the other's. A gap of a couple of points still counts.
    static func overlaps(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        lhs.insetBy(dx: 2, dy: 2).intersects(rhs.insetBy(dx: 2, dy: 2))
    }

    /// True when a card that was drawn is gone, and another card now occupies that same place.
    static func covers(previous: [CardFrame], current: [CardFrame]) -> Bool {
        let currentIDs = Set(current.map(\.cardID))
        for frame in previous where !currentIDs.contains(frame.cardID) {
            if current.contains(where: { overlaps($0.rect, frame.rect) }) {
                return true
            }
        }
        return false
    }
}

@MainActor
@Observable
final class AppModel {
    let store: GameStore
    /// Deals a solver proved winnable, in the local SQLite database.
    @ObservationIgnored let solverDealDatabase: SolverDealDatabase
    /// Saved solvable deals in the SQLite database, shown in Settings > Data.
    var solverDealCount = 0
    /// Result of the latest import, this session or the one stored in the database.
    var lastSolverDealImport: ReconciliationSummary?
    /// Last export or import error, shown in Settings > Data. nil when the last action worked.
    var solverDealMessage: String?
    /// GitHub Releases update check for direct-download builds. Created after the profile loads.
    var updateChecker: ReleaseUpdateChecker?
    /// Preferences domain holding older builds' theme keys and other local app settings.
    @ObservationIgnored private let defaults: UserDefaults
    /// Older builds kept the felt in UserDefaults. Read once from the real app folder, or from
    /// a preferences domain a test passes in; tests with their own folder never touch the app's.
    @ObservationIgnored private let readsLegacyThemeDefaults: Bool
    @ObservationIgnored private let usesAppSupportFolder: Bool
    private var clock: Task<Void, Never>?
    @ObservationIgnored private var lastClockMediaTime: CFTimeInterval?
    @ObservationIgnored private var clockPersistTicks = 0
    private var clickTask: Task<Void, Never>?
    private var pendingHit: TableHit?
    private var replayTask: Task<Void, Never>?
    private var lastDragEnded: Date?
    /// The press that is in progress, in canvas coordinates. Ignored by observation so a drag
    /// does not publish a second change beside `drag`.
    @ObservationIgnored private var pointerOrigin: CGPoint?
    @ObservationIgnored private var pointerHit: TableHit?
    /// The canvas point of the latest press. A test reads it to confirm the window point was converted.
    @ObservationIgnored private(set) var lastPointerLocation: CGPoint?
    @ObservationIgnored private var pointerDragged = false
    @ObservationIgnored private var suppressPointerUp = false
    @ObservationIgnored private var pendingDoubleClick: TableHit?
    @ObservationIgnored private var autoCompleteScheduleTask: Task<Void, Never>?
    /// Set after Undo/Redo so automatic auto-complete does not immediately re-send an undone card.
    /// Cleared on the player's next forward move or fresh deal.
    @ObservationIgnored var suppressAutomaticAutoComplete = false

    /// Debounce before the background solver restarts after Cmd+Z / Cmd+Shift+Z.
    /// Every consecutive undo/redo resets this countdown so rapid bursts never wake the solver.
    @ObservationIgnored var solverUndoDebounce: Duration = .seconds(7)
    @ObservationIgnored private var lastUndoTime: CFTimeInterval = 0
    @ObservationIgnored private var lastRedoTime: CFTimeInterval = 0
    @ObservationIgnored private var cachedLayout: (gameID: String, dealNumber: Int, area: CGSize, basisHeight: CGFloat?, geometry: TableGeometry)?
    @ObservationIgnored private var cachedLegalMoves: [Move] = []
    @ObservationIgnored private var legalMovesDirty = true

    var game: PlayableGame {
        didSet {
            cachedLayout = nil
            legalMovesDirty = true
        }
    }
    var profile: PlayerProfile
    var library: AssetLibrary
    var theme: FeltTheme
    let art = CardArt()
    let metalBridge = MetalTableBridge()
    /// Bumped on every new deal, replay, or game switch so the Metal motion engine resets.
    private(set) var dealSerial = 0
    /// Whether the layout shown for the current dealSerial is dealt in with the opening
    /// deal animation. False when the current table came from a saved in-progress game,
    /// which appears already laid out.
    private(set) var dealAnimationEnabled = true
    private let sounds = SoundBoard()
    let classicDeckURL: URL?
    let friscoDeckURL: URL?

    var searchText = ""
    var favoritesOnly = false
    var showStats = false
    var showAbout = false
    var showWhatsNew = false
    /// The Find Solvable Deals sheet.
    var showSolvableSearch = false
    /// Result of the manual Check for Updates… sheet. nil hides the sheet.
    var updateCheckResult: UpdateCheckOutcome?
    var aboutTab: AboutTab = .credits
    var showRules = false
    var rulesTarget = "klondike"
    var dealField = "1"
    var elapsed: Double = 0
    var resultRecorded = false
    /// How many times the player pressed Undo in this deal. Auto-complete's internal rewind does not count.
    var undoCount = 0
    /// The Move History popover in the current-game sidebar page.
    var showMoveHistory = false
    var selection: CardSelection?
    /// Last message posted to VoiceOver with AccessibilityNotification.Announcement (tests read it).
    @ObservationIgnored var lastAccessibilityAnnouncement: String?
    var hintMove: Move?
    /// Distinct ranked hint moves for the board the player is cycling through with Hint / H.
    @ObservationIgnored private var hintCycle: [Move] = []
    /// Position of `hintMove` inside `hintCycle`.
    @ObservationIgnored private(set) var hintCycleIndex = 0
    var statusNote: String?
    var drag: DragSession?
    var legalMoves: [Move] {
        if legalMovesDirty {
            cachedLegalMoves = game.proposedMoves()
            legalMovesDirty = false
        }
        return cachedLegalMoves
    }
    var isReplaying = false
    private var isAutoCompleting = false
    /// Viewport the table last measured. Layout uses this when a gesture ends outside the canvas body.
    var tableArea = CGSize(width: 950, height: 700)
    /// Live split-view measurement. Nil until the detail column has been laid out.
    var columnSpan: TableColumnSpan?
    /// True from the start of an opening slide until the geometry proposal matches the visible width.
    /// A stale proposal at the end of the slide would otherwise pop the cards back to full size.
    var followOpeningWidth = false
    /// The sidebar page. A fresh launch stays on the game list. Starting a deal opens the current game.
    var sidebarPage: SidebarPage = .games
    /// Shared by the split view, the title-bar button, and the menu commands.
    var columnVisibility: NavigationSplitViewVisibility = .all
    /// What the split view is actually showing. Nil until the table has measured the window.
    /// The binding can say the sidebar is open while the column is still collapsed, and the
    /// reverse. The button follows this measurement so a second click can reopen the sidebar.
    var measuredSidebarHidden: Bool?
    /// The part of the canvas that is inside the window, in canvas coordinates.
    var visibleTable = CGRect(x: 0, y: 0, width: 950, height: 700)
    /// Bumped when Find should make the game search field the first responder.
    var searchFocusID = 0
    /// Bumped when the deal-number command should focus that field.
    var dealFocusID = 0
    /// Actions or the solver, inside the current-game page.
    var currentSection: CurrentSection = .actions
    enum PendingDealConfirmation: Equatable, Sendable {
        case newDeal
        case newSolvableDeal
        case restartDeal
        case randomGame
        /// The deal number field, or Previous / Next Deal.
        case dealNumber(Int)
        /// Back to the parked game, which ends the current deal.
        case returnToPrevious
    }

    /// The sheet that asks before a new game or deal cancels a running solver.
    var confirmSolverCancel = false
    /// Confirmation alert before replacing or restarting an in-progress deal.
    var pendingDealConfirmation: PendingDealConfirmation?
    var confirmDealAction = false
    var solverVerdict: SolverVerdict?
    /// Why the last finished search stopped. Used to offer Keep Mining after a budget stop.
    var solverStop: SolverStop?
    var solverNodes = 0
    /// Winning moves for the position that was searched. Not offered as a rewind in this round.
    var solverRoute: [MoveAction] = []
    var solverRunning = false
    /// The player's choice, off until the player turns it on (or enabled by default for solvable-pool deals).
    var solverAsHint = false
    /// Undo stack depth at the most recent known-predictable / solvable position.
    var lastPredictableUndoDepth: Int?
    /// Shown when the player leaves the solution path while using the solver as hint and the
    /// solver can no longer determine solvability (or proves the position unwinnable).
    var solverPathLostAlert: SolverPathLostAlert?
    /// Bundled lists shipped with the app, keyed by game id.
    var bundledSolvableDeals: [String: SolvableDealList] = [:] {
        didSet { invalidateSolvableDealCache() }
    }
    /// Deals this Mac proved after install. Kept in the app's own data folder.
    var localSolvableDeals: [String: SolvableDealList] = [:] {
        didSet { invalidateSolvableDealCache() }
    }
    @ObservationIgnored var cachedMergedSolvableDeals: [String: [Int]] = [:]
    @ObservationIgnored var cachedMergedSolvableSets: [String: Set<Int>] = [:]
    @ObservationIgnored var solvableDealMergeCount = 0
    var solvableSearchMinutes = 5
    var solvableSearchRunning = false
    var solvableSearchStopped = false
    var solvableSearchCancelled = false
    var solvableSearchBaseline = 0
    var solvableSearchDeal = 1
    var solvableSearchFound = 0
    var solvableSearchGameID = ""
    @ObservationIgnored var solvableSearchControl: SolverControl?
    @ObservationIgnored var solvableSearchTask: Task<Void, Never>?
    /// Route kept for the clicked hint. Survives a later search that starts after a move on that route.
    var hintRoute: [MoveAction] = []
    var hintRouteIndex = 0
    @ObservationIgnored var interruptChoice: InterruptChoice = .cancel
    @ObservationIgnored var solverManual = false
    @ObservationIgnored var solverControl: SolverControl?
    @ObservationIgnored var holdAutomatic = false
    @ObservationIgnored var pendingDealChange: DealChange?
    @ObservationIgnored var solverRunID: UInt64 = 0
    @ObservationIgnored var solverTask: Task<Void, Never>?
    @ObservationIgnored var solverDebounceTask: Task<Void, Never>?
    /// A decisive verdict (winnable or unwinnable) already proven for the current position.
    /// A later, shorter search of the same position that stops at a limit does not erase it.
    @ObservationIgnored var provenSolverResult: ProvenSolverResult?
    @ObservationIgnored private var persistDebounceTask: Task<Void, Never>?
    @ObservationIgnored private var persistGeneration: UInt64 = 0
    @ObservationIgnored private let persistenceGate = PersistenceGate()
    @ObservationIgnored private let persistenceQueue = DispatchQueue(label: "io.glasssolitaire.mac.persistence", qos: .utility)
    private var layoutAnchor = LayoutAnchor()
    private var settleOffsets: [Int: CGSize] = [:]
    private var settleGeneration = 0
    private var raisedUntil: [Int: Date] = [:]
    private var raiseTask: Task<Void, Never>?
    /// Cards that have left their source and have not yet arrived. The destination outline stays
    /// until this expires, even though the deal already holds the card on that pile.
    private var landingUntil: [Int: Date] = [:]
    private var landingTask: Task<Void, Never>?
    /// Cards already in the air when a drag starts. Their flight layer stays put until the drag ends,
    /// even if the raise timer runs out while the hand is still down.
    private var flightPinnedForDrag: Set<Int> = []
    /// Cards leaving the stock. Each one leaves face-down and flips in mid-air on the way to the waste.
    private(set) var stockDeal: [StockDealCard] = []
    /// Every card in the current stock draw, including ones that have not started flipping.
    private(set) var stockDealIDs: Set<Int> = []
    /// The waste card that was showing before this draw. Kept until the new cards cover it.
    private(set) var stockDealCover: CardFrame?
    /// Initial pose for newly visible cards that changed pile while buried (e.g. Draw-3 undo or recycle).
    private(set) var spawnTransitions: [Int32: CardSpawnTransition] = [:]
    private(set) var stockRowDeal: Set<Int32> = []
    private var stockDealTask: Task<Void, Never>?
    private var stockDealGeneration = 0
    /// Tests shorten the stock flip and slide so a check does not wait out the table timing.
    var stockFlightPace: TimeInterval = 1
    /// Completed Spider suits drawn on the column while they gather, then the Ace flying home.
    private(set) var suitGather: [CardFrame] = [] {
        didSet {
            gatheringCardIDs = Set(suitGather.map(\.cardID))
        }
    }
    @ObservationIgnored private(set) var gatheringCardIDs: Set<Int> = []
    private var suitGatherTask: Task<Void, Never>?
    private var suitGatherGeneration = 0
    /// Tests shorten the gather so a check does not wait out the table timing.
    var suitGatherPace: TimeInterval = 1
    private var statusTask: Task<Void, Never>?
    private(set) var statusGeneration = 0
    /// Covered cards kept on the table until the arriving card lands (solid overlap).
    private(set) var lingeringCards: [LingeringCard] = []
    private var lingerTask: Task<Void, Never>?
    /// The deal that was playing before the last game switch. Nil when there is nothing to return to.
    private(set) var parkedSession: SavedSession?
    /// In-progress deals kept per game id, so returning to a game later resumes it.
    @ObservationIgnored private(set) var savedSessionsByGameID: [String: SavedSession] = [:]
    /// The window that hosts the table. The clock pauses while this window is not key.
    @ObservationIgnored
    private weak var gameWindow: NSWindow?
    @ObservationIgnored
    private var gameWindowCloseObserver: NotificationObserverBag?
    /// How long a table message stays before it fades. Tests use a shorter wait.
    var statusLifetime: TimeInterval = AppModel.standardStatusLifetime
    /// How long a moved card keeps the flight layer. Tests use a shorter wait.
    var raiseDuration: TimeInterval = TableMotion.flightHold
    /// Whether the visual victory celebration (Won overlay, WinSparkle rain, Metal cascade, victory sound)
    /// is visible. Deferred until the final winning card or Spider suit gather finishes landing.
    private(set) var victoryCelebrationVisible = false
    private(set) var victoryCelebrationPending = false
    private var victoryCelebrationTask: Task<Void, Never>?
    private var victoryCelebrationGeneration = 0
    private var victoryCelebratedForCurrentDeal = false
    /// Pace multiplier for deferred victory celebration timing. Tests use a shorter wait.
    var victoryCelebrationPace: TimeInterval = 1
    /// Optional test override for Reduce Motion when deciding whether to defer victory celebration.
    var reduceMotionOverride: Bool?

    private var prefersReducedMotion: Bool {
        reduceMotionOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    nonisolated static let standardStatusLifetime: TimeInterval = 6

    init(
        storeDirectory: URL = GameStore.applicationSupportDirectory(),
        legacyStoreDirectories: [URL]? = nil,
        defaults: UserDefaults? = nil,
        updateDistribution: AppDistribution? = nil,
        updateFetch: UpdateFetcher? = nil
    ) {
        let usesAppFolder = storeDirectory.standardizedFileURL == GameStore.applicationSupportDirectory().standardizedFileURL
        self.defaults = defaults ?? .standard
        self.readsLegacyThemeDefaults = defaults != nil || usesAppFolder
        self.usesAppSupportFolder = usesAppFolder
        let legacyDirs = legacyStoreDirectories
            ?? (usesAppFolder ? GameStore.legacyDirectories() : [])
        if !legacyDirs.isEmpty {
            GameStore.migrateLegacyStoreIfNeeded(to: storeDirectory, legacyDirectories: legacyDirs)
        }
        let store = GameStore(directory: storeDirectory)
        self.store = store
        self.solverDealDatabase = SolverDealDatabase(directory: storeDirectory)
        let library = AssetLibrary.discoverInstalled()
        self.library = library
        let classicDeckURL = ClassicDeck.locate()
        self.classicDeckURL = classicDeckURL
        let friscoDeckURL = FriscoDeck.locate()
        self.friscoDeckURL = friscoDeckURL
        let profileFileExisted = FileManager.default.fileExists(
            atPath: store.directory.appendingPathComponent(GameStore.profileFileName).path
        )
        var loaded: PlayerProfile
        do {
            loaded = try store.loadProfile()
        } catch {
            // Keep the unreadable file for recovery instead of letting the next save replace it.
            store.quarantineProfile()
            loaded = PlayerProfile()
        }
        loaded.clampDealNumbers()
        // The profile is the only source of truth for the table. Older builds also saved the felt
        // in UserDefaults: copy that choice into the profile once, then remove the old keys.
        let legacyThemePresent = readsLegacyThemeDefaults && LegacyThemeDefaults.hasStoredTheme(in: self.defaults)
        let savedThemeRaw = legacyThemePresent
            ? (LegacyThemeDefaults.storedFeltRawValue(in: self.defaults) ?? "")
            : (loaded.lastFeltID ?? "")
        let savedTheme = FeltTheme(persistedRawValue: savedThemeRaw) ?? .lawn
        // Earlier builds saved the old default table (Lawn) until the felt moved into the profile,
        // so that value may still stand for a felt kept only in the legacy UserDefaults keys.
        if loaded.tableID == AppearanceID.previousDefaultTable, savedTheme != .lawn {
            loaded.tableID = AppearanceID.felt(savedTheme.rawValue)
        } else if legacyThemePresent, !profileFileExisted,
                  let legacyTheme = FeltTheme(persistedRawValue: savedThemeRaw) {
            // No profile yet, only a felt saved by an earlier build: that choice wins over the default.
            loaded.tableID = AppearanceID.felt(legacyTheme.rawValue)
        }
        if loaded.cardsetID == AppearanceID.builtinCardset {
            // The procedural deck is no longer offered; older profiles move to the default deck.
            loaded.cardsetID = friscoDeckURL != nil ? AppearanceID.friscoClassic : AppearanceID.classicCardset
        }
        if loaded.cardsetID == AppearanceID.classicCardset {
            if classicDeckURL == nil, friscoDeckURL != nil {
                loaded.cardsetID = AppearanceID.friscoClassic
            }
        } else if AppearanceID.isCathedraleCardset(loaded.cardsetID) {
            // Procedural deck: always available with zero external assets.
        } else if AppearanceID.isFriscoCardset(loaded.cardsetID) {
            if friscoDeckURL == nil {
                loaded.cardsetID = classicDeckURL != nil ? AppearanceID.classicCardset : AppearanceID.builtinCardset
            }
        } else if loaded.cardsetID != AppearanceID.builtinCardset, library.cardset(id: loaded.cardsetID) == nil {
            loaded.cardsetID = friscoDeckURL != nil
                ? AppearanceID.friscoClassic
                : (classicDeckURL != nil ? AppearanceID.classicCardset : AppearanceID.builtinCardset)
        }
        if AppearanceID.tileRelativePath(in: loaded.tableID) != nil, library.tile(tableID: loaded.tableID) == nil {
            loaded.tableID = AppearanceID.felt(savedTheme.rawValue)
        }
        let restored: PlayableGame
        let restoredElapsed: Double
        let restoredRecorded: Bool
        let restoredUndoCount: Int
        let loadedSession: SavedSession?
        let sessionFailed: Bool
        do {
            loadedSession = try store.loadSession()
            sessionFailed = false
        } catch {
            loadedSession = nil
            sessionFailed = true
        }
        if let session = loadedSession,
           var game = GameCatalog.make(id: session.gameID, dealNumber: session.state.dealNumber),
           session.apply(to: &game) {
            restored = game
            restoredElapsed = session.elapsedSeconds
            restoredRecorded = session.resultRecorded
            restoredUndoCount = session.undoCount
            loaded.noteDeal(session.state.dealNumber, for: session.gameID)
        } else {
            if sessionFailed || loadedSession != nil {
                store.quarantineSession()
            }
            let id = loaded.favorites.first ?? "klondike"
            restored = Self.make(id: id, dealNumber: loaded.dealNumber(for: id))
            restoredElapsed = 0
            restoredRecorded = false
            restoredUndoCount = 0
        }
        loaded.lastFeltID = (Self.felt(in: loaded.tableID) ?? savedTheme).rawValue
        let needsInstallID = loaded.installId.isEmpty
        profile = loaded
        FrameTelemetry.shared.setCollecting(loaded.showFPSHUD)
        theme = Self.felt(in: loaded.tableID) ?? savedTheme
        if legacyThemePresent || needsInstallID || loaded.schemaVersion < PlayerProfile.currentSchemaVersion {
            // Save the migrated profile before dropping the old keys, so a failed write loses nothing.
            if (try? store.saveProfile(loaded)) != nil {
                profile = (try? store.loadProfile()) ?? loaded
                if legacyThemePresent {
                    LegacyThemeDefaults.removeStoredTheme(from: self.defaults)
                }
            }
        }
        sounds.enabled = loaded.soundEnabled
        sounds.useDeck(DeckSounds.locate())
        sounds.useCasino(CasinoSounds.locate())
        sounds.useVictory(VictorySoundBank.locate())
        sounds.select(pack: loaded.soundSet)
        sounds.settings = loaded.soundSettings
        game = restored
        elapsed = restoredElapsed
        resultRecorded = restoredRecorded
        undoCount = restoredUndoCount
        if restored.state.won {
            victoryCelebrationVisible = true
            victoryCelebratedForCurrentDeal = true
        }
        metalBridge.onMotionSoundCues = { [weak self] cues in
            self?.playDealMotionCues(cues)
        }
        dealField = String(restored.state.dealNumber)
        rulesTarget = restored.metadata.id
        loadGameSessions(current: loadedSession, currentWon: restored.state.won)
        if let previous = try? store.loadPreviousSession(),
           previous.gameID != restored.metadata.id,
           GameCatalog.metadata(id: previous.gameID) != nil {
            parkedSession = previous
        } else if (try? store.loadPreviousSession()) != nil {
            try? store.clearPreviousSession()
        }
        reloadMoves()
        noteLayoutAnchor()
        loadSolvableDeals()
        startClock()
        scheduleAutomaticSolver()
        if let updateFetch {
            let checker = ReleaseUpdateChecker(
                model: self,
                distribution: updateDistribution ?? AppDistribution.detect(),
                fetch: updateFetch
            )
            checker.fetchIsInjectedForTests = true
            updateChecker = checker
        } else {
            updateChecker = ReleaseUpdateChecker(
                model: self,
                distribution: updateDistribution ?? AppDistribution.detect()
            )
        }
    }

    // MARK: - Update checks (direct-download builds)

    var updateChecksSupported: Bool { updateChecker?.isSupported ?? false }

    func setAutomaticUpdateChecks(_ enabled: Bool) {
        guard profile.automaticUpdateChecksEnabled != enabled else { return }
        profile.automaticUpdateChecksEnabled = enabled
        if !enabled { updateChecker?.dismissNotice() }
        persist()
    }

    func setSkippedUpdateVersion(_ version: String?) {
        profile.skippedUpdateVersion = PlayerProfile.cleanVersion(version)
        persist()
    }

    /// Check for Updates in the Glass Solitaire menu.
    func checkForUpdatesFromMenu() {
        guard let updateChecker, updateChecker.isSupported, !updateChecker.isChecking else { return }
        Task { @MainActor in
            let outcome = await updateChecker.checkManually()
            guard !WhatsNewRelease.isRunningTests else { return }
            updateCheckResult = outcome
        }
    }

    func noteGameWindow(_ window: NSWindow?) {
        let changed = gameWindow !== window
        if changed {
            // A closed window's last measurement must not decide the next window's button.
            measuredSidebarHidden = nil
            gameWindowCloseObserver = nil
        }
        gameWindow = window
        if let window {
            GameWindows.claim(window)
            GameWindowChrome.attach(to: window)
            if changed || gameWindowCloseObserver == nil {
                let token = NotificationCenter.default.addObserver(
                    forName: NSWindow.willCloseNotification,
                    object: window,
                    queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.stopAutomaticSolverOnWindowClose()
                    }
                }
                gameWindowCloseObserver = NotificationObserverBag([token])
            }
        }
    }

    func updateTableArea(_ area: CGSize) {
        guard area.width > 40, area.height > 40 else { return }
        guard abs(area.width - tableArea.width) > 0.5 || abs(area.height - tableArea.height) > 0.5 else { return }
        tableArea = area
        if visibleTable.width < 41 || visibleTable.height < 41 {
            visibleTable.size = area
        }
    }

    func noteVisibleTable(_ rect: CGRect) {
        guard rect.width > 40, rect.height > 40 else { return }
        let same = abs(rect.minX - visibleTable.minX) < 1
            && abs(rect.minY - visibleTable.minY) < 1
            && abs(rect.width - visibleTable.width) < 1
            && abs(rect.height - visibleTable.height) < 1
        guard !same else { return }
        visibleTable = rect
    }

    var sidebarIsHidden: Bool {
        measuredSidebarHidden ?? (columnVisibility == .detailOnly)
    }

    func sidebarToggleTitle() -> String {
        text(sidebarIsHidden ? "sidebar.show" : "sidebar.hide")
    }

    func toggleSidebar() {
        setSidebarShown(sidebarIsHidden)
    }

    /// The table reports whether the sidebar column is actually on screen.
    func noteSidebarHidden(_ hidden: Bool) {
        guard measuredSidebarHidden != hidden else { return }
        measuredSidebarHidden = hidden
        if let gameWindow {
            GameWindowChrome.sync(window: gameWindow)
        }
    }

    /// Shows the sidebar, then that page. Command-1 and Command-2 use this.
    func showSidebarPage(_ page: SidebarPage) {
        setSidebarShown(true)
        sidebarPage = page
    }

    /// The detail column's width is what the cards fit. Setting it with no animation jumps that
    /// width, and the cards jump with it. The sidebar eases, and the table follows that same slide.
    /// If the binding already names the requested state but the split view disagrees, the
    /// visibility is pulsed so SwiftUI applies it again. That is the case where hiding worked
    /// and the same button could not open the sidebar, while a menu command that wrote a new
    /// page still could.
    private func setSidebarShown(_ shown: Bool) {
        let next: NavigationSplitViewVisibility = shown ? .all : .detailOnly
        if columnVisibility == next {
            let visualHidden = measuredSidebarHidden
            if shown, visualHidden == true {
                columnVisibility = .detailOnly
                withAnimation(TableMotion.reflow) {
                    columnVisibility = .all
                }
            } else if !shown, visualHidden == false {
                columnVisibility = .all
                withAnimation(TableMotion.reflow) {
                    columnVisibility = .detailOnly
                }
            }
            if measuredSidebarHidden != nil {
                measuredSidebarHidden = !shown
            }
            return
        }
        withAnimation(TableMotion.reflow) {
            columnVisibility = next
        }
        if measuredSidebarHidden != nil {
            measuredSidebarHidden = !shown
        }
    }

    /// Settings are in the macOS Settings window. The menu item and ⌘, open it through SwiftUI.
    func openSettings() {
        setSidebarShown(true)
    }

    func focusGameSearch() {
        setSidebarShown(true)
        sidebarPage = .games
        searchFocusID += 1
    }

    func focusDealNumber() {
        setSidebarShown(true)
        sidebarPage = .current
        dealFocusID += 1
    }

    /// A new game or a new deal opens the current-game page. Launching the app does not.
    private func showCurrentGamePage() {
        sidebarPage = .current
    }

    func noteColumnSpan(_ span: TableColumnSpan) {
        if let columnSpan, columnSpan.nearlyEquals(span) { return }
        followOpeningWidth = TableColumnSpan.nextFollowVisible(
            followVisible: followOpeningWidth,
            previous: columnSpan,
            next: span
        )
        columnSpan = span
    }

    /// The raw width SwiftUI proposes for the detail column. When it has caught the visible
    /// width, the opening slide is over and later resizes can trust the proposal again.
    func noteProposedWidth(_ proposed: CGFloat) {
        guard followOpeningWidth, let columnSpan, columnSpan.isOpeningSlide == false else { return }
        if abs(proposed - columnSpan.visibleWidth) < 1.5 {
            followOpeningWidth = false
        }
    }

    func tableWidth(proposed: CGFloat) -> CGFloat {
        guard let columnSpan else { return proposed }
        return columnSpan.displayWidth(proposed: proposed, followVisible: followOpeningWidth)
    }

    func layout(in area: CGSize) -> TableGeometry {
        let basis = layoutAnchor.basisHeight
        let gameID = game.metadata.id
        let dealNumber = game.state.dealNumber
        if let cached = cachedLayout,
           cached.gameID == gameID,
           cached.dealNumber == dealNumber,
           cached.area == area,
           cached.basisHeight == basis {
            return cached.geometry
        }
        let built = TableGeometry.fitted(game: game, area: area, basisHeight: basis, spacing: profile.cardSpacing, compressTallColumns: profile.tallColumnBehavior == .shrinkToFit)
        cachedLayout = (gameID, dealNumber, area, basis, built)
        return built
    }

    private func layout() -> TableGeometry {
        layout(in: tableArea)
    }

    private func noteLayoutAnchor() {
        noteLayoutAnchor(for: game)
    }

    /// Records the fit basis of `upcoming` before that game is published.
    /// SwiftUI can lay the table out as soon as `game` changes. If the anchor still
    /// describes the previous game, a taller board (Carpet) is scaled from the shorter
    /// basis and the cards stay oversized until a later pass, such as Hint, rebuilds the scene.
    private func noteLayoutAnchor(for upcoming: PlayableGame) {
        let design = TableGeometry.build(game: upcoming, metrics: .design, spacing: profile.cardSpacing)
        layoutAnchor.note(
            gameID: upcoming.metadata.id,
            dealNumber: upcoming.state.dealNumber,
            designHeight: design.size.height,
            reset: true
        )
    }

    var canUndo: Bool { game.history.canUndo && !isReplaying }
    var canRedo: Bool { game.history.canRedo && !isReplaying }
    var canDealStock: Bool { game.canDealStock() && !game.state.won && !isReplaying }
    var timeText: String { ClockFormat.string(seconds: elapsed) }

    /// Tests can pin a language. The app itself follows the macOS per-app language.
    var languageOverride: CatalogLanguage?

    /// The language macOS chose for this app: System Settings > Language & Region > Applications,
    /// limited to the localizations the bundle ships (en and pt-BR).
    var catalogLanguage: CatalogLanguage {
        if let languageOverride { return languageOverride }
        return CatalogLanguage.forBundle(Bundle.main.preferredLocalizations, fallback: Locale.preferredLanguages)
    }

    func text(_ key: String) -> String {
        StringCatalog.text(key, catalogLanguage)
    }

    func gameTitle(_ meta: GameMetadata) -> String {
        StringCatalog.text("game.\(meta.id).name", catalogLanguage)
    }

    func categoryTitle(_ category: String) -> String {
        StringCatalog.text(StringCatalog.categoryKey(for: category), catalogLanguage)
    }

    func difficultyTitle(_ difficulty: Difficulty) -> String {
        StringCatalog.text(difficulty.localizationKey, catalogLanguage)
    }

    func rulesText(_ meta: GameMetadata) -> String {
        StringCatalog.text("game.\(meta.id).rules", catalogLanguage)
    }

    func languageTitle(_ language: AppLanguage) -> String {
        StringCatalog.languageTitle(language, displayedIn: catalogLanguage)
    }

    func feltTitle(_ theme: FeltTheme) -> String {
        text(theme.localizationKey)
    }

    var canReturnToPreviousGame: Bool {
        parkedSession != nil && !isReplaying
    }

    func backHelp() -> String {
        guard let parked = parkedSession else { return text("toolbar.back") }
        let name = StringCatalog.text("game.\(parked.gameID).name", catalogLanguage)
        return StringCatalog.format("toolbar.backHelp", catalogLanguage, name)
    }

    var activeCardset: CardsetInfo? {
        library.cardset(id: profile.cardsetID)
    }

    var hasClassicDeck: Bool { classicDeckURL != nil }
    var hasFriscoDeck: Bool { friscoDeckURL != nil }

    var activeTile: TableTileInfo? {
        library.tile(tableID: profile.tableID)
    }

    func faceImage(for card: Card) -> NSImage? {
        guard card.faceUp else { return nil }
        if profile.cardsetID == AppearanceID.classicCardset, let classicDeckURL {
            return art.image(at: ClassicDeck.faceURL(rank: card.rank, suit: card.suit, in: classicDeckURL))
        }
        if let variation = FriscoVariation.from(cardsetID: profile.cardsetID), let friscoDeckURL {
            return art.image(at: FriscoDeck.faceURL(rank: card.rank, suit: card.suit, variation: variation, in: friscoDeckURL))
        }
        guard let cardset = activeCardset else { return nil }
        return art.image(at: cardset.faceURL(rank: card.rank, suit: card.suit))
    }

    func backImage() -> NSImage? {
        if AppearanceID.isFriscoCardset(profile.cardsetID), let friscoDeckURL {
            return art.image(at: FriscoDeck.backURL(in: friscoDeckURL))
        }
        guard profile.cardsetID != AppearanceID.classicCardset, let cardset = activeCardset else { return nil }
        return art.image(at: cardset.backURL)
    }

    func tileImage() -> NSImage? {
        guard let tile = activeTile else { return nil }
        return art.image(at: tile.url)
    }

    // MARK: Custom table background chosen from the Mac (HEIC or JPEG)

    nonisolated static let customTableBackgroundBaseName = "custom-table-background"

    var customTableBackgroundURL: URL? {
        guard let name = profile.customTableBackground else { return nil }
        return store.directory.appendingPathComponent(name, isDirectory: false)
    }

    /// The player's own background image, loaded off the main thread once per file change.
    @ObservationIgnored private var customBackgroundCache: (url: URL, modified: Date?, image: NSImage)?
    @ObservationIgnored private var customBackgroundLoadingKey: (url: URL, modified: Date?)?
    @ObservationIgnored private var customBackgroundLoadTask: Task<Void, Never>?
    private var customBackgroundVersion: Int = 0

    var hasCustomTableBackground: Bool {
        guard let url = customTableBackgroundURL else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    func customTableBackgroundImage() -> NSImage? {
        _ = customBackgroundVersion
        guard let url = customTableBackgroundURL else { return nil }
        let modified = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
        if let cached = customBackgroundCache, cached.url == url, cached.modified == modified {
            return cached.image
        }
        if customBackgroundLoadingKey?.url != url || customBackgroundLoadingKey?.modified != modified {
            customBackgroundLoadingKey = (url, modified)
            customBackgroundLoadTask?.cancel()
            customBackgroundLoadTask = Task.detached(priority: .userInitiated) { [weak self] in
                let cg = Self.decodeFullResolutionCGImage(at: url)
                await MainActor.run {
                    guard let self else { return }
                    guard self.customBackgroundLoadingKey?.url == url,
                          self.customBackgroundLoadingKey?.modified == modified else { return }
                    self.customBackgroundLoadingKey = nil
                    if let cg {
                        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                        self.customBackgroundCache = (url, modified, image)
                        self.customBackgroundVersion &+= 1
                    }
                }
            }
        }
        return nil
    }

    /// Maximum decoded edge length (pixels) for a custom table background.
    /// Keeps 4K/Retina displays crisp while preventing 48 MP photos from exhausting RAM.
    nonisolated static let maxCustomBackgroundPixelSize = 4096
    nonisolated static let maxCustomBackgroundFileBytes = 50 * 1024 * 1024

    /// Decodes a validated HEIC/JPEG image capped to `maxCustomBackgroundPixelSize` and applies
    /// its EXIF orientation, safe to call off the main thread.
    nonisolated static func decodeFullResolutionCGImage(at url: URL) -> CGImage? {
        guard Self.isRegularFile(at: url, noLargerThan: Self.maxCustomBackgroundFileBytes) else { return nil }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 0 else { return nil }
        if let typeID = CGImageSourceGetType(source) as String?,
           let utType = UTType(typeID),
           !(utType.conforms(to: .heic) || utType.conforms(to: .jpeg)) {
            return nil
        }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let w = (props?[kCGImagePropertyPixelWidth] as? Int) ?? 0
        let h = (props?[kCGImagePropertyPixelHeight] as? Int) ?? 0
        let maxPixel = min(max(w, h, 1), Self.maxCustomBackgroundPixelSize)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Decodes a validated HEIC/JPEG image capped to `maxCustomBackgroundPixelSize` and applies
    /// its EXIF orientation, so 4K photos stay sharp on Retina and portrait shots are not rotated.
    static func loadFullResolutionImage(at url: URL) -> NSImage? {
        guard let cg = Self.decodeFullResolutionCGImage(at: url) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    /// True when the path is a regular file of at most the given byte limit.
    /// Callers that accept a symlink chosen by the player pass the resolved path.
    nonisolated static func isRegularFile(at url: URL, noLargerThan limit: Int) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attrs[.type] as? FileAttributeType) == .typeRegular,
              let size = (attrs[.size] as? NSNumber)?.int64Value else { return false }
        return size <= Int64(limit)
    }

    /// Accepts only HEIC and JPEG files (PNG is not offered).
    nonisolated static func isSupportedCustomBackground(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return false }
        return type.conforms(to: .heic) || type.conforms(to: .jpeg)
    }

    private struct PreparedCustomBackground: Sendable {
        var name: String
        var destination: URL
        var modified: Date?
        var cgImage: CGImage
    }

    /// Validates, copies via a temporary file, and decodes a custom background off the main thread
    /// before touching any existing background file.
    nonisolated private static func prepareCustomTableBackground(
        from source: URL,
        storeDirectory: URL
    ) -> PreparedCustomBackground? {
        guard Self.isSupportedCustomBackground(source) else { return nil }
        // attributesOfItem does not follow symlinks, so measure the file the link points to.
        let measured = source.resolvingSymlinksInPath()
        guard Self.isRegularFile(at: measured, noLargerThan: Self.maxCustomBackgroundFileBytes) else { return nil }
        let ext = source.pathExtension.lowercased() == "jpeg" ? "jpeg" : (source.pathExtension.lowercased() == "jpg" ? "jpg" : "heic")
        let name = "\(Self.customTableBackgroundBaseName).\(ext)"
        let destination = storeDirectory.appendingPathComponent(name, isDirectory: false)
        let tempURL = storeDirectory.appendingPathComponent(".\(Self.customTableBackgroundBaseName)-tmp-\(UUID().uuidString).\(ext)", isDirectory: false)
        defer { try? FileManager.default.removeItem(at: tempURL) }
        let decoded: CGImage
        do {
            try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
            let data = try Data(contentsOf: source)
            guard data.count <= Self.maxCustomBackgroundFileBytes else { return nil }
            try data.write(to: tempURL, options: .atomic)
            guard let cg = Self.decodeFullResolutionCGImage(at: tempURL) else {
                return nil
            }
            decoded = cg
            if FileManager.default.fileExists(atPath: destination.path) {
                _ = try FileManager.default.replaceItemAt(destination, withItemAt: tempURL)
            } else {
                try FileManager.default.moveItem(at: tempURL, to: destination)
            }
            for old in ["heic", "jpg", "jpeg"] {
                let oldURL = storeDirectory.appendingPathComponent("\(Self.customTableBackgroundBaseName).\(old)")
                if oldURL != destination { try? FileManager.default.removeItem(at: oldURL) }
            }
        } catch {
            return nil
        }
        let modified = (try? FileManager.default.attributesOfItem(atPath: destination.path)[.modificationDate]) as? Date
        return PreparedCustomBackground(name: name, destination: destination, modified: modified, cgImage: decoded)
    }

    private func applyPreparedCustomTableBackground(_ prepared: PreparedCustomBackground) {
        let image = NSImage(
            cgImage: prepared.cgImage,
            size: NSSize(width: prepared.cgImage.width, height: prepared.cgImage.height)
        )
        customBackgroundLoadTask?.cancel()
        customBackgroundLoadingKey = nil
        customBackgroundCache = (prepared.destination, prepared.modified, image)
        customBackgroundVersion &+= 1
        profile.customTableBackground = prepared.name
        persist()
    }

    /// Copies the chosen image into the app's own folder so it keeps working after relaunch
    /// and under the App Sandbox, then uses it as the table background.
    /// Validates and decodes via a temporary file before touching any existing background.
    @discardableResult
    func setCustomTableBackground(from source: URL) -> Bool {
        guard let prepared = Self.prepareCustomTableBackground(from: source, storeDirectory: store.directory) else {
            return false
        }
        applyPreparedCustomTableBackground(prepared)
        return true
    }

    /// Removes the player's image and returns to the selected felt.
    func clearCustomTableBackground() {
        customBackgroundLoadTask?.cancel()
        customBackgroundLoadingKey = nil
        if let url = customTableBackgroundURL {
            try? FileManager.default.removeItem(at: url)
        }
        customBackgroundCache = nil
        customBackgroundVersion &+= 1
        guard profile.customTableBackground != nil else { return }
        profile.customTableBackground = nil
        persist()
    }

    /// Presents a localized centered alert when a chosen background image is invalid or too large.
    private func presentCustomTableBackgroundError() {
        CenteredAlert.run(
            title: text("settings.customTableImageErrorTitle"),
            message: text("settings.customTableImageErrorMessage"),
            buttons: [CenteredAlertButton(title: text("alert.ok"), kind: .default)]
        )
    }

    /// Shows the native open panel limited to HEIC and JPEG, decoding the chosen image off the main thread.
    func chooseCustomTableBackground() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.heic, .jpeg]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = text("settings.chooseTableImagePrompt")
        panel.message = text("settings.chooseTableImageMessage")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let storeDirectory = store.directory
        Task.detached(priority: .userInitiated) { [weak self] in
            let prepared = Self.prepareCustomTableBackground(from: url, storeDirectory: storeDirectory)
            await MainActor.run {
                guard let self else { return }
                if let prepared {
                    self.applyPreparedCustomTableBackground(prepared)
                } else {
                    self.presentCustomTableBackgroundError()
                }
            }
        }
    }

    /// Background image drawn under the cards: the player's own image, else a discovered tile.
    func tableBackgroundImage() -> NSImage? {
        customTableBackgroundImage() ?? tileImage()
    }

    var tableBackgroundScale: TileScale {
        if hasCustomTableBackground { return .aspect }
        return activeTile?.scale ?? .tile
    }

    func selectFelt(_ theme: FeltTheme) {
        if profile.customTableBackground != nil {
            clearCustomTableBackground()
        }
        self.theme = theme
        profile.tableID = AppearanceID.felt(theme.rawValue)
        profile.lastFeltID = theme.rawValue
        persist()
    }

    func selectTile(_ tile: TableTileInfo) {
        if profile.customTableBackground != nil {
            clearCustomTableBackground()
        }
        profile.tableID = AppearanceID.tile(tile.id)
        persist()
    }

    func setFriscoGlow(_ glow: FriscoGlowColor) {
        guard profile.friscoGlow != glow else { return }
        profile.friscoGlow = glow
        persist()
    }

    func setFriscoCustomGlowHex(_ raw: String) {
        guard let normalized = FriscoGlowColor.normalizeHex(raw) else { return }
        guard profile.friscoCustomGlowHex != normalized else { return }
        profile.friscoCustomGlowHex = normalized
        persist()
    }

    /// Pro FPS HUD on or off. Saved in the profile like the other appearance settings.
    func setFPSHUD(_ enabled: Bool) {
        guard profile.showFPSHUD != enabled else { return }
        profile.showFPSHUD = enabled
        FrameTelemetry.shared.setCollecting(enabled)
        persist()
    }

    func setFriscoRayTracing(_ enabled: Bool) {
        guard profile.friscoRayTracing != enabled else { return }
        profile.friscoRayTracing = enabled
        persist()
    }

    /// Hardware ray tracing from the render pipeline, available on Apple Silicon.
    var supportsMetalRayTracing: Bool {
        MetalTableSupport.renderer?.supportsRayTracing ?? false
    }

    func selectCardset(_ id: String) {
        if id == AppearanceID.classicCardset {
            guard classicDeckURL != nil else { return }
        } else if AppearanceID.isCathedraleCardset(id) {
            // Procedural deck: always available.
        } else if AppearanceID.isFriscoCardset(id) {
            guard friscoDeckURL != nil else { return }
        } else if id != AppearanceID.builtinCardset, library.cardset(id: id) == nil {
            return
        }
        let switchingIntoCathedrale = AppearanceID.isCathedraleCardset(id)
            && !AppearanceID.isCathedraleCardset(profile.cardsetID)
        if profile.cardsetID != id {
            art.clear()
        }
        profile.cardsetID = id
        if switchingIntoCathedrale {
            // Signature pairing for Cathédrale: Fog City Internal Light + Universe table.
            // Both remain freely changeable by the user afterward.
            profile.friscoGlow = .fogCity
            selectFelt(.universe)
        } else {
            persist()
        }
    }

    func setSoundEnabled(_ enabled: Bool) {
        profile.soundEnabled = enabled
        sounds.enabled = enabled
        if !enabled {
            sounds.stopPlayback()
        }
        persist()
    }

    func setSoundSet(_ set: CardSoundSet) {
        profile.soundSet = set
        sounds.select(pack: set)
        persist()
    }

    func soundSetTitle(_ set: CardSoundSet) -> String {
        switch set {
        case .deck: text("settings.soundDeck")
        case .casino: text("settings.soundCasino")
        }
    }

    // MARK: Sound settings

    private func updateSoundSettings(_ change: (inout SoundSettings) -> Void) {
        change(&profile.soundSettings)
        sounds.settings = profile.soundSettings
        persist()
    }

    func setMasterVolume(_ volume: Double) {
        updateSoundSettings { $0.masterVolume = SoundSettings.clampVolume(volume) }
    }

    func setReversedUndoEnabled(_ enabled: Bool) {
        updateSoundSettings { $0.reversedUndoEnabled = enabled }
    }

    /// Read outside `profile` mutations, so a settings change never reads `profile` while it is being modified.
    private var soundPack: CardSoundSet { profile.soundSet }

    func soundEventSettings(_ event: SoundEvent) -> SoundEventSettings {
        profile.soundSettings.settings(for: event, pack: soundPack)
    }

    func setSoundEventEnabled(_ event: SoundEvent, _ enabled: Bool) {
        let pack = soundPack
        updateSoundSettings { settings in
            var value = settings.settings(for: event, pack: pack)
            value.enabled = enabled
            settings.set(value, for: event, pack: pack)
        }
    }

    func setSoundEventSelection(_ event: SoundEvent, _ selection: String) {
        let pack = soundPack
        updateSoundSettings { settings in
            var value = settings.settings(for: event, pack: pack)
            value.selection = selection
            settings.set(value, for: event, pack: pack)
        }
    }

    func setSoundEventVolume(_ event: SoundEvent, _ volume: Double) {
        let pack = soundPack
        updateSoundSettings { settings in
            var value = settings.settings(for: event, pack: pack)
            value.volume = SoundSettings.clampVolume(volume)
            settings.set(value, for: event, pack: pack)
        }
    }

    func resetSoundEvents() {
        updateSoundSettings { $0.resetEvents() }
    }

    func previewSound(_ event: SoundEvent) {
        sounds.preview(event)
    }

    /// Clip ids the picker offers for an event, in the current pack.
    func soundClipChoices(for event: SoundEvent) -> [String] {
        sounds.choices(for: event).map { SoundClipLists.clipID($0) }
    }

    /// The selection the picker shows: the saved clip if the current pack has it, else the default.
    func soundEventSelectionForDisplay(_ event: SoundEvent) -> String {
        let saved = soundEventSettings(event).selection
        let choices = soundClipChoices(for: event)
        if saved == SoundEventSettings.randomSelection, choices.count > 1 { return saved }
        if choices.contains(saved) { return saved }
        let fallback = SoundSettings.defaultSettings(for: event, pack: profile.soundSet).selection
        if choices.contains(fallback) { return fallback }
        return choices.count > 1 ? SoundEventSettings.randomSelection : (choices.first ?? saved)
    }

    /// Human name of a clip id for the Sound settings picker.
    func soundClipTitle(_ id: String, event: SoundEvent) -> String {
        let key = "sound.clip." + id
        let title = text(key)
        return title == key ? id : title
    }

    /// The clip that would play for this event. Tests read the chosen sound set from it.
    func playbackURL(for name: String) -> URL? {
        sounds.url(for: name)
    }

    func setCardSpacing(_ spacing: CardSpacing) {
        guard profile.cardSpacing != spacing else { return }
        profile.cardSpacing = spacing
        cachedLayout = nil
        // The fit basis follows the new cascade height, so cards rescale to the chosen spacing.
        noteLayoutAnchor()
        persist()
    }

    func setTallColumnBehavior(_ behavior: TallColumnBehavior) {
        guard profile.tallColumnBehavior != behavior else { return }
        profile.tallColumnBehavior = behavior
        cachedLayout = nil
        persist()
    }

    func tallColumnBehaviorTitle(_ behavior: TallColumnBehavior) -> String {
        switch behavior {
        case .shrinkToFit: text("settings.tallColumnsShrink")
        case .fixedSpacingScroll: text("settings.tallColumnsScroll")
        }
    }

    func cardSpacingTitle(_ spacing: CardSpacing) -> String {
        switch spacing {
        case .compact: text("settings.spacingCompact")
        case .normal: text("settings.spacingNormal")
        case .relaxed: text("settings.spacingRelaxed")
        }
    }

    func setAutomaticHints(_ enabled: Bool) {
        profile.automaticHints = enabled
        persist()
    }

    func setDoubleClickAssist(_ mode: DoubleClickAssistMode) {
        guard profile.doubleClickAssist != mode else { return }
        profile.doubleClickAssist = mode
        persist()
    }

    func doubleClickAssistTitle(_ mode: DoubleClickAssistMode) -> String {
        text(mode.localizationKey)
    }

    func setAutomaticAutoComplete(_ enabled: Bool) {
        guard profile.automaticAutoComplete != enabled else { return }
        profile.automaticAutoComplete = enabled
        if !enabled {
            cancelAutomaticAutoComplete()
        }
        persist()
    }

    /// Cards kept fully drawn under the card that is covering them.
    func lingeringFrames(at now: Date = Date()) -> [CardFrame] {
        lingeringCards.filter { $0.until > now }.map(\.frame)
    }

    private static func felt(in tableID: String) -> FeltTheme? {
        guard let raw = AppearanceID.feltRawValue(in: tableID) else { return nil }
        return FeltTheme(persistedRawValue: raw)
    }

    func movesLabel(_ count: Int) -> String {
        StringCatalog.format(count == 1 ? "toolbar.move.one" : "toolbar.move.many", catalogLanguage, count)
    }

    /// The toolbar subtitle under the game name: moves, time, pass and score, in that order.
    var toolbarStatsSubtitle: String {
        [
            movesLabel(game.state.moveCount),
            timeText,
            passLabel(game.state.round),
            scoreLabel(game.state.score)
        ].joined(separator: " · ")
    }

    func passLabel(_ round: Int) -> String {
        StringCatalog.format("toolbar.pass", catalogLanguage, round)
    }

    func scoreLabel(_ score: Int) -> String {
        StringCatalog.format("toolbar.score", catalogLanguage, score)
    }

    func winDetail() -> String {
        StringCatalog.format("win.detail", catalogLanguage, movesLabel(game.state.moveCount), timeText)
    }

    func phrase(_ move: Move) -> String {
        MovePhrases.describe(move, state: game.state, language: catalogLanguage)
    }

    /// Test hook. Pins the interface language without an in-app picker.
    func setLanguage(_ language: AppLanguage) {
        languageOverride = language == .system ? nil : language.resolved()
        // Spotlight titles follow the interface language, so refresh the indexed games.
        let spotlightLanguage = catalogLanguage
        Task { await SolitaireSpotlightIndexer.indexAllGames(language: spotlightLanguage) }
        if let hintMove {
            statusNote = hintStatusText(phrase(hintMove))
        }
    }

    /// What the games sidebar shows, computed once per change of the search text, the favorites
    /// filter, the favorites themselves or the interface language. Reading it never searches again.
    struct SidebarSnapshot {
        /// Games in display order: catalog order, or best match first while searching.
        var visibleGames: [GameMetadata]
        /// Categories in order of first appearance in `visibleGames`.
        var visibleCategories: [String]
        /// Games of each visible category, keeping the order of `visibleGames`.
        var gamesByCategory: [String: [GameMetadata]]

        static let empty = SidebarSnapshot(visibleGames: [], visibleCategories: [], gamesByCategory: [:])
    }

    private struct SidebarSnapshotKey: Equatable {
        var searchText: String
        var favoritesOnly: Bool
        var favorites: [String]
        var language: CatalogLanguage
    }

    /// Ignored by observation: it is only a memo of values derived from tracked properties,
    /// which `sidebarSnapshot()` reads on every call so SwiftUI still refreshes the sidebar.
    @ObservationIgnored private var sidebarCache: (key: SidebarSnapshotKey, snapshot: SidebarSnapshot)?
    /// Number of times the sidebar snapshot was recomputed (tests read it).
    @ObservationIgnored private(set) var sidebarSnapshotBuildCount = 0

    private func sidebarSnapshot() -> SidebarSnapshot {
        let language = catalogLanguage
        let favorites = profile.favorites
        let key = SidebarSnapshotKey(
            searchText: searchText,
            favoritesOnly: favoritesOnly,
            favorites: favoritesOnly ? favorites : [],
            language: language
        )
        if let sidebarCache, sidebarCache.key == key { return sidebarCache.snapshot }

        let favoriteSet = Set(favorites)
        let pool = GameCatalog.allMetadata.filter { !(favoritesOnly && !favoriteSet.contains($0.id)) }
        let games: [GameMetadata]
        if isSearching {
            // Ranking does not depend on the other entries, so searching the full catalog index
            // and keeping the favorites gives the same order as searching the filtered pool.
            let byID = Dictionary(pool.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            games = GameSearchIndex.catalog(language: language).rankedIDs(searchText).compactMap { byID[$0] }
        } else {
            games = pool
        }
        var categories: [String] = []
        var grouped: [String: [GameMetadata]] = [:]
        for meta in games {
            if grouped[meta.category] == nil { categories.append(meta.category) }
            grouped[meta.category, default: []].append(meta)
        }
        let snapshot = SidebarSnapshot(visibleGames: games, visibleCategories: categories, gamesByCategory: grouped)
        sidebarCache = (key, snapshot)
        sidebarSnapshotBuildCount += 1
        return snapshot
    }

    /// Games shown in the sidebar. With no search text this is the catalog order; while searching,
    /// matches come best first from the pre-normalized search index, so the intended game is the top row.
    /// Results stay grouped by category.
    var visibleGames: [GameMetadata] {
        sidebarSnapshot().visibleGames
    }

    /// True while the search field holds something other than whitespace.
    var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var visibleCategories: [String] {
        sidebarSnapshot().visibleCategories
    }

    func games(in category: String) -> [GameMetadata] {
        sidebarSnapshot().gamesByCategory[category] ?? []
    }

    /// The Won card's New Deal. The game is already finished, so cancel any lingering replay
    /// or background solver search and start a fresh deal immediately without prompting.
    func newDealFromWinCard() {
        cancelReplay()
        holdAutomatic = false
        cancelSolverSearch()
        performNewDeal()
    }

    /// True when the current deal has moves in progress and has not been won yet.
    var shouldConfirmDealReplacement: Bool {
        game.state.moveCount > 0 && !game.state.won
    }

    var dealConfirmationTitle: String {
        switch pendingDealConfirmation {
        case .newDeal, .none:
            return text("deal.confirm.newDeal.title")
        case .newSolvableDeal:
            return text("deal.confirm.newSolvableDeal.title")
        case .restartDeal:
            return text("deal.confirm.restartDeal.title")
        case .randomGame:
            return text("deal.confirm.randomGame.title")
        case .dealNumber(let number):
            return StringCatalog.format("deal.confirm.dealNumber.title", catalogLanguage, String(number))
        case .returnToPrevious:
            guard let parked = parkedSession else { return text("deal.confirm.returnToPrevious.confirm") }
            let name = StringCatalog.text("game.\(parked.gameID).name", catalogLanguage)
            return StringCatalog.format("deal.confirm.returnToPrevious.title", catalogLanguage, name)
        }
    }

    var dealConfirmationConfirmLabel: String {
        switch pendingDealConfirmation {
        case .newDeal, .none:
            return text("deal.confirm.newDeal.confirm")
        case .newSolvableDeal:
            return text("deal.confirm.newSolvableDeal.confirm")
        case .restartDeal:
            return text("deal.confirm.restartDeal.confirm")
        case .randomGame:
            return text("deal.confirm.randomGame.confirm")
        case .dealNumber:
            return text("deal.confirm.dealNumber.confirm")
        case .returnToPrevious:
            return text("deal.confirm.returnToPrevious.confirm")
        }
    }

    /// Each pending action explains what it does to the game in progress. Only New Deal mentions
    /// a shortcut, because only New Deal Immediately (⌃⌘N) skips this confirmation.
    var dealConfirmationMessage: String {
        switch pendingDealConfirmation {
        case .newDeal, .none:
            return text("deal.confirm.newDeal.message")
        case .newSolvableDeal:
            return text("deal.confirm.newSolvableDeal.message")
        case .restartDeal:
            return text("deal.confirm.restartDeal.message")
        case .randomGame:
            return text("deal.confirm.randomGame.message")
        case .dealNumber:
            return text("deal.confirm.dealNumber.message")
        case .returnToPrevious:
            return text("deal.confirm.returnToPrevious.message")
        }
    }

    func confirmPendingDealAction() {
        guard let action = pendingDealConfirmation else { return }
        pendingDealConfirmation = nil
        confirmDealAction = false
        switch action {
        case .newDeal:
            newDeal()
        case .newSolvableDeal:
            newSolvableDeal()
        case .restartDeal:
            restartDeal()
        case .randomGame:
            surpriseMe()
        case .dealNumber(let number):
            dealField = String(number)
            guard solverAllows(.commitField(number)) else { return }
            performCommitDealField(number)
        case .returnToPrevious:
            guard solverAllows(.returnToPrevious) else { return }
            performReturnToPreviousGame()
        }
    }

    func cancelPendingDealAction() {
        pendingDealConfirmation = nil
        confirmDealAction = false
        dealField = String(game.state.dealNumber)
    }

    func requestNewDeal() {
        guard !isReplaying else { return }
        if shouldConfirmDealReplacement {
            pendingDealConfirmation = .newDeal
            confirmDealAction = true
            return
        }
        newDeal()
    }

    func newDeal() {
        guard !isReplaying else { return }
        guard solverAllows(.newDeal) else { return }
        performNewDeal()
    }

    func performNewDeal() {
        closeDeal()
        // At the top of the allowed range the same number is dealt again instead of overflowing.
        let candidate = DealNumberLimits.adding(game.state.dealNumber, 1) ?? DealNumberLimits.clamp(game.state.dealNumber)
        let number = unwonDealNumber(startingAt: candidate, for: game.metadata.id)
        clearMotion()
        var next = game
        next.newDeal(number: number)
        noteLayoutAnchor(for: next)
        withAnimation(TableMotion.flight) {
            game = next
        }
        profile.noteDeal(number, for: game.metadata.id)
        beginFreshDeal()
    }

    func requestRestartDeal() {
        guard !isReplaying else { return }
        if shouldConfirmDealReplacement {
            pendingDealConfirmation = .restartDeal
            confirmDealAction = true
            return
        }
        restartDeal()
    }

    func restartDeal() {
        guard !isReplaying else { return }
        guard solverAllows(.restart) else { return }
        performRestartDeal()
    }

    func performRestartDeal() {
        closeDeal()
        clearMotion()
        var next = game
        next.restartDeal()
        noteLayoutAnchor(for: next)
        withAnimation(TableMotion.flight) {
            game = next
        }
        beginFreshDeal()
    }

    /// Deal numbers start at zero. Typing a number and the previous/next buttons share that floor.
    static let minimumDealNumber = DealNumberLimits.minimum
    /// Largest deal number the field accepts. Bigger values would overflow on the next deal.
    static let maximumDealNumber = DealNumberLimits.maximum

    var canStepToPreviousDeal: Bool { canStepDeal(by: -1) }
    var canStepToNextDeal: Bool { canStepDeal(by: 1) }

    func canStepDeal(by delta: Int) -> Bool {
        guard !isReplaying, delta != 0 else { return false }
        return DealNumberLimits.adding(game.state.dealNumber, delta) != nil
    }

    /// Loads the neighboring deal the same way confirming the deal field does.
    func stepDeal(by delta: Int) {
        guard canStepDeal(by: delta) else { return }
        guard let next = DealNumberLimits.adding(game.state.dealNumber, delta) else { return }
        dealField = String(next)
        commitDealField()
    }

    func commitDealField() {
        guard !isReplaying else { return }
        guard let number = Int(dealField.trimmingCharacters(in: .whitespaces)),
              number >= Self.minimumDealNumber, number <= Self.maximumDealNumber else {
            dealField = String(game.state.dealNumber)
            return
        }
        if shouldConfirmDealReplacement {
            pendingDealConfirmation = .dealNumber(number)
            confirmDealAction = true
            return
        }
        guard solverAllows(.commitField(number)) else { return }
        performCommitDealField(number)
    }

    func performCommitDealField(_ number: Int) {
        closeDeal()
        clearMotion()
        var next = game
        next.newDeal(number: number)
        noteLayoutAnchor(for: next)
        withAnimation(TableMotion.flight) {
            game = next
        }
        profile.noteDeal(number, for: game.metadata.id)
        beginFreshDeal()
    }

    func requestSurpriseMe() {
        guard !isReplaying else { return }
        if shouldConfirmDealReplacement {
            pendingDealConfirmation = .randomGame
            confirmDealAction = true
            return
        }
        surpriseMe()
    }

    func surpriseMe() {
        guard !isReplaying else { return }
        var generator = SystemRandomNumberGenerator()
        let id = GameCatalog.surpriseID(excluding: game.metadata.id, using: &generator)
        selectGame(id)
    }

    func selectGame(_ id: String) {
        guard id != game.metadata.id, !isReplaying else { return }
        guard GameCatalog.metadata(id: id) != nil else { return }
        guard solverAllows(.select(id)) else { return }
        performSelectGame(id)
    }

    func performSelectGame(_ id: String) {
        if parkedSession?.gameID == id, parkedSession?.state.won != true {
            // Same path as Back, so an in-progress current deal is asked about first.
            returnToPreviousGame()
            return
        }
        parkCurrentDeal()
        rememberCurrentGameSession()
        if let saved = savedSessionsByGameID[id], !saved.state.won,
           var restored = GameCatalog.make(id: id, dealNumber: saved.state.dealNumber),
           saved.apply(to: &restored), !restored.state.won {
            restore(saved)
            return
        }
        let number = unwonDealNumber(startingAt: profile.dealNumber(for: id), for: id)
        let next = Self.make(id: id, dealNumber: number)
        // The basis has to belong to the incoming game before `game` changes, otherwise the
        // first layout pass fits the new board with the previous game's height.
        noteLayoutAnchor(for: next)
        // A different ruleset has a different pile count. Animating that swap keeps the old
        // slot views alive for a frame and they index the new, shorter pile array.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            game = next
        }
        beginFreshDeal()
    }

    /// Restores the deal that was playing before the last switch, including its cards, undo stack, and time.
    func returnToPreviousGame() {
        guard canReturnToPreviousGame else { return }
        if shouldConfirmDealReplacement {
            pendingDealConfirmation = .returnToPrevious
            confirmDealAction = true
            return
        }
        guard solverAllows(.returnToPrevious) else { return }
        performReturnToPreviousGame()
    }

    func performReturnToPreviousGame() {
        guard canReturnToPreviousGame, let parked = parkedSession else { return }
        closeDeal()
        rememberCurrentGameSession()
        parkedSession = nil
        try? store.clearPreviousSession()
        if parked.state.won {
            // A finished deal is not resumed: start a fresh, not-yet-won deal of that game.
            let number = unwonDealNumber(startingAt: profile.dealNumber(for: parked.gameID), for: parked.gameID)
            let next = Self.make(id: parked.gameID, dealNumber: number)
            noteLayoutAnchor(for: next)
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                game = next
            }
            profile.noteDeal(number, for: parked.gameID)
            beginFreshDeal()
            return
        }
        restore(parked)
    }

    func toggleFavorite(_ id: String) {
        profile.toggleFavorite(id)
        persist()
    }

    func presentRules(for id: String? = nil) {
        rulesTarget = id ?? game.metadata.id
        showRules = true
    }

    func undo() {
        guard canUndo else { return }
        undoCount = DealNumberLimits.incremented(undoCount)
        suppressAutomaticAutoComplete = true
        cancelAutomaticAutoComplete()
        if isReplaying { cancelReplay() }
        let now = CACurrentMediaTime()
        let isRapidBurst = (now - lastUndoTime) < 0.16
        lastUndoTime = now
        lastRedoTime = 0

        settleGeneration += 1
        clearFlight()
        clearVictoryCelebration()
        if !stockDeal.isEmpty || stockDealCover != nil || stockDealTask != nil { clearStockDeal() }
        if !suitGather.isEmpty { clearSuitGather() }

        let undoneDepth = game.history.undoCount
        var movedIDs: Set<Int> = []
        if isRapidBurst {
            // Rapid Cmd+Z burst: skip intermediate SwiftUI settleOffsets/withAnimation/raise Task
            // churn and redundant TableGeometry passes; Metal springs smoothly track the latest state.
            if drag != nil { drag = nil }
            _ = game.undo()
        } else {
            let before = layout()
            let beforeState = game.state
            let after = playOverlapFlightReturningLayout(before: before, beforeState: beforeState) {
                game.undo()
            }
            if let after {
                movedIDs = movedCardIDs(from: before, beforeState: beforeState, to: after)
            }
        }
        if selection != nil { selection = nil }
        if hintMove != nil || statusNote != nil || statusTask != nil { clearHint() }
        reloadMoves()
        noteSolverPositionChanged(debounce: true)
        schedulePersist()
        playUndoSound(undoneDepth: undoneDepth)
        if !movedIDs.isEmpty {
            raise(movedIDs)
        }
    }

    func redo() {
        guard canRedo else { return }
        suppressAutomaticAutoComplete = true
        cancelAutomaticAutoComplete()
        if isReplaying { cancelReplay() }
        let now = CACurrentMediaTime()
        let isRapidBurst = (now - lastRedoTime) < 0.16
        lastRedoTime = now
        lastUndoTime = 0

        settleGeneration += 1
        clearFlight()
        if !stockDeal.isEmpty || stockDealCover != nil || stockDealTask != nil { clearStockDeal() }
        if !suitGather.isEmpty { clearSuitGather() }

        let redoDepth = game.history.undoCount + 1
        var movedIDs: Set<Int> = []
        if isRapidBurst {
            if drag != nil { drag = nil }
            _ = game.redo()
        } else {
            let before = layout()
            let beforeState = game.state
            let after = playOverlapFlightReturningLayout(before: before, beforeState: beforeState) {
                game.redo()
            }
            if let draw = wasteDraw(before: beforeState, after: game.state, layoutBefore: before) {
                for card in draw.cards {
                    settleOffsets[card.id] = nil
                }
                startStockDeal(draw)
            }
            if let after {
                movedIDs = movedCardIDs(from: before, beforeState: beforeState, to: after)
            }
        }
        if selection != nil { selection = nil }
        if hintMove != nil || statusNote != nil || statusTask != nil { clearHint() }
        reloadMoves()
        noteSolverPositionChanged(debounce: true)
        let wonBefore = game.state.won
        finishIfWon(flightDuration: isRapidBurst ? 0 : TableMotion.flightDuration)
        schedulePersist()
        if !wonBefore {
            playRedoSound(depth: redoDepth)
        }
        if !movedIDs.isEmpty {
            raise(movedIDs)
        }
    }

    func showHint() {
        guard !isReplaying, !game.state.won else { return }
        if solverAsHint {
            resetHintCycle()
            if let routed = solverHintMove() {
                hintMove = routed
                showStatus(phrase(routed))
                return
            }
            // With the solver as hint on, H never falls back to the generic hint, which can
            // suggest moving the same cards back and forth. Say what the solver is doing.
            hintMove = nil
            if solverRunning {
                showStatus(text("status.solverHintSearching"))
            } else {
                showStatus(text("status.solverHintNoRoute"))
                holdAutomatic = false
                scheduleAutomaticSolver()
            }
            return
        }
        showGenericHint()
    }

    /// Destination outlines and any hint the table shows on its own stay on the generic hint.
    /// Each press of Hint / H moves to the next distinct ranked hint, wrapping after the last.
    private func showGenericHint() {
        let hints = Self.distinctHints(game.hints()).filter { !reversesLastMove($0.action) }
        if !hints.isEmpty {
            // Keep cycling only while the hint on screen is still the one from this cycle.
            let continuing = hintMove != nil && hints == hintCycle
                && hintCycle.indices.contains(hintCycleIndex) && hintCycle[hintCycleIndex] == hintMove
            hintCycleIndex = continuing ? (hintCycleIndex + 1) % hints.count : 0
            hintCycle = hints
            let hint = hints[hintCycleIndex]
            hintMove = hint
            showStatus(hintStatusText(phrase(hint)))
        } else if game.canDealStock() {
            resetHintCycle()
            hintMove = Move(action: .stockDeal, label: "Deal from the stock")
            showStatus(text("status.dealFromStock"))
        } else {
            resetHintCycle()
            hintMove = nil
            showStatus(text("status.noMoves"))
        }
    }

    /// True when the action moves the same cards straight back to where the last move took them from.
    func reversesLastMove(_ action: MoveAction) -> Bool {
        guard let last = game.history.undoStack.last?.action,
              case .transfer(let lastFrom, let lastTo, let lastCount) = last,
              case .transfer(let from, let to, let count) = action else { return false }
        return from == lastTo && to == lastFrom && count == lastCount
    }

    /// Ranked hints without repeats of the same action, keeping the best-ranked copy.
    static func distinctHints(_ hints: [Move]) -> [Move] {
        var seen: Set<MoveAction> = []
        return hints.filter { seen.insert($0.action).inserted }
    }

    /// "1/3" while the board offers more than one hint, otherwise nil.
    var hintCycleIndicator: String? {
        guard hintMove != nil, hintCycle.count > 1, hintCycle.indices.contains(hintCycleIndex),
              hintCycle[hintCycleIndex] == hintMove else { return nil }
        return "\(hintCycleIndex + 1)/\(hintCycle.count)"
    }

    private func hintStatusText(_ phrase: String) -> String {
        guard let indicator = hintCycleIndicator else { return phrase }
        return "\(phrase)  ·  \(indicator)"
    }

    private func resetHintCycle() {
        hintCycle = []
        hintCycleIndex = 0
    }

    /// Shown once a solution for this position is stored, and kept on screen while the player
    /// has it on, even while the solver is looking for a route for a new position.
    var solverAsHintAvailable: Bool {
        guard !game.state.won else { return false }
        if solverAsHint { return true }
        return !solverRunning && hintRoute.indices.contains(hintRouteIndex)
    }

    func setSolverAsHint(_ enabled: Bool) {
        guard enabled else {
            solverAsHint = false
            return
        }
        guard solverAsHintAvailable else { return }
        solverAsHint = true
        if automaticSolverAvailable && !profile.automaticSolver {
            profile.automaticSolver = true
            persist()
        }
        if lastPredictableUndoDepth == nil,
           !hintRoute.isEmpty || solvableStartedText() != nil {
            lastPredictableUndoDepth = game.history.undoCount
        }
        holdAutomatic = false
        scheduleAutomaticSolver()
    }

    /// Next stored solution move, labeled the same way a generic hint is labeled.
    func solverHintMove() -> Move? {
        guard hintRoute.indices.contains(hintRouteIndex) else { return nil }
        let action = hintRoute[hintRouteIndex]
        if let move = game.proposedMoves().first(where: { $0.action == action }) {
            return move
        }
        if action == .stockDeal, game.canDealStock() {
            return Move(action: .stockDeal, label: "Deal from the stock")
        }
        return nil
    }

    func card(id: Int) -> Card? {
        for pile in game.state.piles {
            if let card = pile.cards.first(where: { $0.id == id }) {
                return card
            }
        }
        return nil
    }

    /// A table message. It fades on its own, and a move, a deal, or a new game clears it sooner.
    func showStatus(_ note: String) {
        statusNote = note
        announceForAccessibility(note)
        statusGeneration += 1
        let generation = statusGeneration
        statusTask?.cancel()
        let lifetime = statusLifetime
        statusTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(lifetime))
            guard let self, !Task.isCancelled else { return }
            self.dismissStatus(generation: generation)
        }
    }

    /// The scheduled end of the message now on screen. A newer message bumps the generation, so the old timer is ignored.
    func dismissStatus(generation: Int) {
        guard generation == statusGeneration else { return }
        clearHint()
    }

    func autoComplete() {
        guard !isReplaying, !game.state.won else { return }
        cancelAutomaticAutoComplete()
        cancelReplay()
        holdAutomatic = true
        cancelSolverSearch()
        isReplaying = true
        var moves: [Move] = []
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            moves = game.autoComplete()
            if !moves.isEmpty {
                for _ in moves {
                    _ = game.undo()
                }
            }
        }
        reloadMoves()
        guard !moves.isEmpty else {
            isReplaying = false
            holdAutomatic = false
            hintMove = nil
            showStatus(text("status.nothingToFinish"))
            scheduleAutomaticSolver()
            return
        }
        clearHint()
        isAutoCompleting = true
        replayTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for move in moves {
                guard !Task.isCancelled else { return }
                try? await Task.sleep(for: .seconds(TableMotion.replayStep))
                guard !Task.isCancelled else { return }
                _ = self.accessibilityApply(move)
            }
            guard !Task.isCancelled else { return }
            self.replayTask = nil
            self.isReplaying = false
            self.isAutoCompleting = false
            self.holdAutomatic = false
            self.reloadMoves()
            self.schedulePersist(delay: .milliseconds(100))
            self.scheduleAutomaticSolver()
        }
    }

    func dealStock() {
        guard canDealStock else { return }
        _ = accessibilityApply(Move(action: .stockDeal, label: "Deal"))
    }

    /// Stock and talon deals run on the first click. A paired `onTapGesture(count: 2)`
    /// would make SwiftUI wait out the double-click interval before that click.
    func dealsImmediately(_ hit: TableHit) -> Bool {
        guard isTalon(hit) else { return false }
        guard case .card(let frame) = hit else { return true }
        let candidate = CardSelection(pile: frame.pile, index: frame.index, count: max(frame.count, 1))
        return matchingMoves(candidate).isEmpty
    }

    func performClick(_ hit: TableHit?) {
        if let lastDragEnded, Date().timeIntervalSince(lastDragEnded) < 0.25 { return }
        cancelPendingClick()
        handleClick(hit)
    }

    private func cancelPendingClick() {
        clickTask?.cancel()
        clickTask = nil
        pendingHit = nil
    }

    /// A press on the table, in canvas coordinates. The canvas view converts the window
    /// point. A SwiftUI gesture in the scrolled column is shifted by the sidebar width.
    func pointerDown(at point: CGPoint, clickCount: Int) {
        let hit = layout().hit(point)
        if clickCount >= 2 {
            if case .card(let frame) = hit, canDrag(frame) {
                // Allow a click-then-immediate-drag on a selected card (within the system
                // double-click interval) to start a drag; if released without dragging, fire
                // the double-click on mouse-up.
                suppressPointerUp = false
                pendingDoubleClick = hit
                pointerOrigin = point
                pointerHit = hit
                pointerDragged = false
                lastPointerLocation = point
                return
            }
            suppressPointerUp = true
            pendingDoubleClick = nil
            pointerOrigin = nil
            pointerHit = nil
            pointerDragged = false
            if let hit {
                doubleClick(hit)
            }
            return
        }
        suppressPointerUp = false
        pendingDoubleClick = nil
        pointerOrigin = point
        pointerHit = hit
        pointerDragged = false
        lastPointerLocation = point
    }

    func pointerDragged(to point: CGPoint) {
        guard let origin = pointerOrigin, let hit = pointerHit, case .card(let frame) = hit else { return }
        let translation = CGSize(width: point.x - origin.x, height: point.y - origin.y)
        let distance = hypot(translation.width, translation.height)
        guard pointerDragged || distance >= 6 else { return }
        guard canDrag(frame) else { return }
        pendingDoubleClick = nil
        pointerDragged = true
        updateDrag(frame: frame, translation: translation)
    }

    func pointerUp(at point: CGPoint) {
        if suppressPointerUp {
            suppressPointerUp = false
            pendingDoubleClick = nil
            pointerOrigin = nil
            pointerHit = nil
            pointerDragged = false
            return
        }
        let dragged = pointerDragged
        let hit = pointerHit
        let doubleClickHit = pendingDoubleClick
        pendingDoubleClick = nil
        pointerOrigin = nil
        pointerHit = nil
        pointerDragged = false
        if dragged {
            endDrag(at: point, area: tableArea)
            return
        }
        if let doubleClickHit {
            doubleClick(doubleClickHit)
            return
        }
        if let hit {
            receiveTap(hit)
        } else {
            performClick(nil)
        }
    }

    /// Stock deals run immediately. Other taps wait through the system double-click interval
    /// so a second tap can auto-move instead.
    func receiveTap(_ hit: TableHit) {
        if dealsImmediately(hit) {
            performClick(hit)
            return
        }
        if let lastDragEnded, Date().timeIntervalSince(lastDragEnded) < 0.25 { return }
        if let pendingHit, clickTask != nil, sameTap(pendingHit, hit) {
            cancelPendingClick()
            doubleClick(hit)
            return
        }
        scheduleClick(hit)
    }

    func scheduleClick(_ hit: TableHit?) {
        if let hit, dealsImmediately(hit) {
            performClick(hit)
            return
        }
        if let lastDragEnded, Date().timeIntervalSince(lastDragEnded) < 0.25 { return }
        clickTask?.cancel()
        pendingHit = hit
        clickTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))
            guard let self, !Task.isCancelled else { return }
            self.pendingHit = nil
            self.clickTask = nil
            self.handleClick(hit)
        }
    }

    func doubleClick(_ hit: TableHit) {
        cancelPendingClick()
        guard !isReplaying, !game.state.won else { return }
        guard let move = accessibilityPreferredDoubleClick(hit), game.isLegal(move) else { return }
        _ = accessibilityApply(move)
    }

    private func sameTap(_ lhs: TableHit, _ rhs: TableHit) -> Bool {
        switch (lhs, rhs) {
        case (.card(let left), .card(let right)):
            return left.cardID == right.cardID && left.pile == right.pile && left.index == right.index
        case (.slot(let left), .slot(let right)):
            return left.pile == right.pile
        default:
            return false
        }
    }

    func canDrag(_ frame: CardFrame) -> Bool {
        guard !isReplaying, !game.state.won else { return false }
        return game.canPickUp(pile: frame.pile, at: frame.index)
    }

    func updateDrag(frame: CardFrame, translation: CGSize) {
        guard canDrag(frame) else { return }
        cancelPendingClick()
        let candidate = CardSelection(pile: frame.pile, index: frame.index, count: frame.count)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if drag == nil {
                flightPinnedForDrag = Set(raisedUntil.keys).union(settleOffsets.keys)
                drag = DragSession(pile: frame.pile, anchorIndex: frame.index, count: frame.count, translation: translation)
                selection = candidate
            } else if drag?.pile == frame.pile && drag?.anchorIndex == frame.index {
                drag?.translation = translation
            }
        }
    }

    func endDrag(at location: CGPoint, area: CGSize) {
        updateTableArea(area)
        lastDragEnded = Date()
        cancelPendingClick()
        guard let drag else { return }
        let before = layout()
        let moving = before.cards.filter { lifts($0, drag) }
        let current = CardSelection(pile: drag.pile, index: drag.anchorIndex, count: drag.count)
        let slop = max(12, 16 * before.metrics.scale)
        if !isReplaying, !game.state.won, let hit = before.hit(location, slop: slop), let move = accessibilityMove(from: current, to: hit) {
            var visuals: [Int: CGPoint] = [:]
            for card in moving {
                visuals[card.cardID] = CGPoint(
                    x: card.rect.midX + drag.translation.width,
                    y: card.rect.midY + drag.translation.height
                )
            }
            if commitDrag(move, visuals: visuals) {
                return
            }
        }
        returnHome(ids: Set(moving.map(\.cardID)), selection: current)
    }

    func presentationOffset(for frame: CardFrame) -> CGSize {
        if let drag, lifts(frame, drag) {
            return drag.translation
        }
        return settleOffsets[frame.cardID] ?? .zero
    }

    /// Cards that are in the hand or still flying. A slot treats them as absent, so an empty
    /// foundation keeps its outline until the card has landed.
    var absentCardIDs: Set<Int> {
        heldCardIDs.union(unlandedCardIDs)
    }

    /// Cards currently held at their pre-flight or drop position by `settleOffsets`.
    var pendingFlightCardIDs: Set<Int32> {
        Set(settleOffsets.keys.map { Int32($0) })
    }

    var unlandedCardIDs: Set<Int> {
        var ids = Set(settleOffsets.keys)
        ids.formUnion(gatheringCardIDs)
        let now = Date()
        for (id, until) in landingUntil where until > now {
            ids.insert(id)
        }
        return ids
    }

    /// A card in the hand stays above cards that are still flying. Order inside the hand follows the layout.
    /// The table's own stacking is settled again only after the drag is released.
    func stackOrder(for frame: CardFrame) -> Double {
        CardStacking.order(z: frame.z, held: isDragged(frame), flying: isFlying(frame))
    }

    func isDragged(_ frame: CardFrame) -> Bool {
        guard let drag else { return false }
        return lifts(frame, drag)
    }

    /// Cards currently in the hand. The piles still contain them until the drop.
    var heldCardIDs: Set<Int> {
        guard let drag, pilesContain(drag.pile) else { return [] }
        let cards = game.state.piles[drag.pile].cards
        let end = min(cards.count, drag.anchorIndex + drag.count)
        guard drag.anchorIndex >= 0, drag.anchorIndex < end else { return [] }
        return Set(cards[drag.anchorIndex..<end].map(\.id))
    }

    private func isFlying(_ frame: CardFrame) -> Bool {
        if isDragged(frame) { return false }
        if settleOffsets[frame.cardID] != nil || raisedUntil[frame.cardID] != nil {
            return true
        }
        // The raise timer can expire while the hand is still down. Keep that card in the flight
        // layer until the drag ends so the table does not reshuffle under the hand.
        return drag != nil && flightPinnedForDrag.contains(frame.cardID)
    }

    func isSelected(pile: Int, index: Int) -> Bool {
        guard let selection, selection.pile == pile else { return false }
        if game.metadata.category == "Accordion type" {
            return index == selection.index
        }
        return index >= selection.index
    }

    func isDestination(pile: Int, index: Int?) -> Bool {
        guard profile.automaticHints, let selection else { return false }
        for move in matchingMoves(selection) {
            switch move.action {
            case .transfer(_, let to, _):
                if to == pile { return index == nil || isTop(pile: pile, index: index) }
            case .pairRemove(let first, let second):
                let other = first == selection.pile ? second : first
                if other == pile { return true }
            case .singleRemove:
                if pilesContain(pile), game.state.piles[pile].kind == .foundation { return true }
            case .accordion(_, let to):
                if pile == AccordionGame.rowIndex && index == to { return true }
            case .stockDeal:
                break
            }
        }
        return false
    }

    func isHinted(pile: Int, index: Int?) -> Bool {
        guard let hintMove else { return false }
        switch hintMove.action {
        case .transfer(let from, let to, let count):
            if pile == to { return index == nil || isTop(pile: pile, index: index) }
            if pile == from {
                guard pilesContain(from) else { return false }
                guard let index else { return true }
                let total = game.state.piles[from].cards.count
                return index >= total - count
            }
            return false
        case .pairRemove(let first, let second):
            return pile == first || pile == second
        case .singleRemove(let source):
            if pile == source { return true }
            return game.metadata.id == "aces-up" && pilesContain(pile) && game.state.piles[pile].kind == .foundation
        case .accordion(let from, let to):
            return pile == AccordionGame.rowIndex && (index == from || index == to)
        case .stockDeal:
            guard pilesContain(pile) else { return false }
            return game.state.piles[pile].kind == .talon
        }
    }

    func card(at frame: CardFrame) -> Card? {
        guard pilesContain(frame.pile) else { return nil }
        return game.state.piles[frame.pile].cards.first { $0.id == frame.cardID }
    }

    func placeholder(for slot: SlotFrame) -> String {
        guard pilesContain(slot.pile) else { return "" }
        let pile = game.state.piles[slot.pile]
        guard DragReveal.showsEmptyOutline(pile, held: heldCardIDs, inFlight: unlandedCardIDs) else { return "" }
        return slotPlaceholderSymbol(for: slot)
    }

    /// The underlying placeholder symbol for a pile slot, independent of whether cards currently
    /// sit on top of it (Metal draws foundation placeholders underneath cards so they never
    /// disappear during gather flights or Undo).
    func slotPlaceholderSymbol(for slot: SlotFrame) -> String {
        guard pilesContain(slot.pile) else { return "" }
        let pile = game.state.piles[slot.pile]
        switch pile.kind {
        case .foundation:
            if let rank = game.state.baseRank { return rank.symbol }
            if let suit = pile.suit { return suit.symbol }
            return "A"
        case .talon:
            return game.canDealStock() ? "↻" : ""
        case .freeCell:
            return "·"
        case .waste, .reserve, .tableau:
            return ""
        }
    }

    func badge(for slot: SlotFrame) -> String? {
        guard pilesContain(slot.pile) else { return nil }
        let pile = game.state.piles[slot.pile]
        let count = DragReveal.restingCards(pile, held: heldCardIDs, inFlight: unlandedCardIDs).count
        switch pile.kind {
        case .talon:
            return count == 0 ? nil : "\(count)"
        case .waste, .reserve:
            return count > 1 ? "\(count)" : nil
        case .foundation, .tableau, .freeCell:
            return nil
        }
    }

    var rulesMetadata: GameMetadata {
        GameCatalog.metadata(id: rulesTarget) ?? game.metadata
    }

    private static func make(id: String, dealNumber: Int) -> PlayableGame {
        if let game = GameCatalog.make(id: id, dealNumber: dealNumber) {
            return game
        }
        guard let klondike = GameCatalog.make(id: "klondike", dealNumber: 1) else {
            preconditionFailure("Klondike is missing from the catalog")
        }
        return klondike
    }

    private func beginFreshDeal() {
        cancelAutomaticAutoComplete()
        suppressAutomaticAutoComplete = false
        dealSerial += 1
        dealAnimationEnabled = true
        moveSoundClips = [:]
        specialVictoryForCurrentDeal = false
        elapsed = 0
        resultRecorded = false
        undoCount = 0
        selection = nil
        // Keep the player's solver-hint choice across new deals; reset only the previous deal's path.
        lastPredictableUndoDepth = solverAsHint ? 0 : nil
        solverPathLostAlert = nil
        clearMotion()
        clearHint()
        noteLayoutAnchor()
        dealField = String(game.state.dealNumber)
        rulesTarget = game.metadata.id
        reloadMoves()
        noteSolverPositionChanged()
        persist()
        // Deal audio takes top priority: smoothly fades out any playing sound (including victory
        // fanfare), or stops playback if the deal sound is disabled, and syncs its duration to
        // this game's exact deal animation length.
        if !isReplaying || isAutoCompleting {
            sounds.playDeal(duration: estimatedDealAnimationDuration())
        } else {
            sounds.stopPlayback()
        }
        showCurrentGamePage()
    }

    /// Computes the exact initial-deal animation duration for the current game using the same
    /// DealAnimationTiming schedule that CardMotionEngine runs on the Metal canvas.
    func estimatedDealAnimationDuration() -> TimeInterval {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return 0.55
        }
        let area = tableArea.width > 100 && tableArea.height > 100
            ? tableArea
            : CGSize(width: 1200, height: 800)
        let geometry = layout(in: area)
        let piles = game.state.piles
        let talonIndex = game.layout.talon.first ?? piles.firstIndex { $0.kind == .talon }
        let origin: SIMD2<Float>
        if let talonIndex,
           let slot = geometry.slots.first(where: { $0.pile == talonIndex }) {
            origin = SIMD2(Float(slot.rect.midX), Float(slot.rect.midY))
        } else if let talonIndex,
                  let card = geometry.cards.first(where: { $0.pile == talonIndex }) {
            origin = SIMD2(Float(card.rect.midX), Float(card.rect.midY))
        } else {
            origin = SIMD2(
                Float(geometry.metrics.margin + geometry.metrics.width / 2),
                Float(geometry.metrics.margin + geometry.metrics.height / 2)
            )
        }

        var talonPiles = Set(game.layout.talon)
        var wastePiles = Set(game.layout.waste)
        for (index, pile) in piles.enumerated() {
            if pile.kind == .talon { talonPiles.insert(index) }
            if pile.kind == .waste { wastePiles.insert(index) }
        }

        var stage0: [(id: Int32, center: SIMD2<Float>)] = []
        var stage1: [(id: Int32, center: SIMD2<Float>)] = []
        var stage2: [(id: Int32, center: SIMD2<Float>)] = []
        for frame in geometry.cards {
            guard !talonPiles.contains(frame.pile) else { continue }
            guard let card = card(at: frame) else { continue }
            let center = SIMD2(Float(frame.rect.midX), Float(frame.rect.midY))
            if wastePiles.contains(frame.pile) {
                stage2.append((Int32(frame.cardID), center))
            } else if !card.faceUp {
                stage0.append((Int32(frame.cardID), center))
            } else {
                stage1.append((Int32(frame.cardID), center))
            }
        }
        // Buried cards of squarely stacked reserve piles fly in with the opening deal as well.
        let reservePiles = Set(game.layout.reserves)
        if !reservePiles.isEmpty {
            let drawnCounts = Dictionary(grouping: geometry.cards, by: \.pile).mapValues(\.count)
            var planned = Set(geometry.cards.map(\.cardID))
            for slot in geometry.slots where reservePiles.contains(slot.pile) && piles.indices.contains(slot.pile) {
                guard (drawnCounts[slot.pile] ?? 0) <= 1 else { continue }
                let base = geometry.cards.first { $0.pile == slot.pile }
                let rect = base?.rect ?? slot.rect
                let center = SIMD2(Float(rect.midX), Float(rect.midY))
                for card in piles[slot.pile].cards where !planned.contains(card.id) && !talonPiles.contains(slot.pile) {
                    planned.insert(card.id)
                    if wastePiles.contains(slot.pile) {
                        stage2.append((Int32(card.id), center))
                    } else if !card.faceUp {
                        stage0.append((Int32(card.id), center))
                    } else {
                        stage1.append((Int32(card.id), center))
                    }
                }
            }
        }
        guard !(stage0.isEmpty && stage1.isEmpty && stage2.isEmpty) else {
            return 0.55
        }
        let refSpan = Float(max(geometry.size.width, area.width))
        let result = DealAnimationTiming.schedule(
            origin: origin,
            stage0: stage0,
            stage1: stage1,
            stage2: stage2,
            refSpan: refSpan
        )
        // Small visual settle cushion (~60 ms) so the final landing beat hits right as the last card rests.
        return TimeInterval(result.totalDuration) + 0.06
    }

    private func closeDeal() {
        if game.state.won {
            recordWinIfNeeded()
        } else {
            abandonIfNeeded()
        }
    }

    /// Keeps the current deal so the player can come back to it. A deal that was already parked,
    /// and can no longer be restored, is recorded with the usual win or abandon rule.
    private func parkCurrentDeal() {
        if game.state.won {
            recordWinIfNeeded()
        }
        if let parked = parkedSession {
            recordLeftBehind(parked)
        }
        let parked = currentSession()
        parkedSession = parked
        try? store.savePreviousSession(parked)
    }

    private func restore(_ session: SavedSession) {
        guard var restored = GameCatalog.make(id: session.gameID, dealNumber: session.state.dealNumber),
              session.apply(to: &restored) else {
            beginFreshDeal()
            return
        }
        // Same ordering as a fresh selection: the restored board's basis is recorded first.
        noteLayoutAnchor(for: restored)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        dealSerial += 1
        // A saved in-progress game is shown already laid out, without replaying the deal.
        dealAnimationEnabled = false
        withTransaction(transaction) {
            game = restored
        }
        elapsed = session.elapsedSeconds
        resultRecorded = session.resultRecorded
        undoCount = session.undoCount
        selection = nil
        clearMotion()
        if game.state.won {
            victoryCelebrationVisible = true
            victoryCelebratedForCurrentDeal = true
        }
        clearHint()
        noteLayoutAnchor()
        dealField = String(game.state.dealNumber)
        rulesTarget = game.metadata.id
        reloadMoves()
        noteSolverPositionChanged()
        persist()
        // The restored table appears already laid out, so no deal sound plays.
        showCurrentGamePage()
    }

    private func recordLeftBehind(_ session: SavedSession) {
        var session = session
        SessionBookkeeping.recordIfNeeded(profile: &profile, session: &session, won: session.state.won)
        if session.state.won {
            profile.noteWonDeal(session.state.dealNumber, for: session.gameID)
            savedSessionsByGameID.removeValue(forKey: session.gameID)
        }
    }

    private func abandonIfNeeded() {
        guard !resultRecorded, game.state.moveCount > 0, !game.state.won else { return }
        var session = currentSession()
        SessionBookkeeping.recordIfNeeded(profile: &profile, session: &session, won: false)
        resultRecorded = session.resultRecorded
    }

    /// Whether the current deal's win gets the special win sound.
    private var specialVictoryForCurrentDeal = false

    @discardableResult
    private func recordWinIfNeeded() -> Bool {
        guard game.state.won else { return false }
        let alreadyRecorded = resultRecorded
        if !alreadyRecorded {
            specialVictoryForCurrentDeal = profile.stats(for: game.metadata.id)
                .isSpecialWin(moves: game.state.moveCount, seconds: elapsed)
        }
        var session = currentSession()
        SessionBookkeeping.recordIfNeeded(profile: &profile, session: &session, won: true)
        resultRecorded = session.resultRecorded
        profile.noteWonDeal(game.state.dealNumber, for: game.metadata.id)
        savedSessionsByGameID.removeValue(forKey: game.metadata.id)
        return !alreadyRecorded && resultRecorded
    }

    private func finishIfWon(flightDuration: TimeInterval = TableMotion.flightDuration) {
        guard game.state.won else { return }
        _ = recordWinIfNeeded()
        scheduleVictoryCelebrationIfNeeded(flightDuration: flightDuration)
    }

    private func scheduleVictoryCelebrationIfNeeded(flightDuration: TimeInterval) {
        guard game.state.won else { return }
        guard !victoryCelebrationVisible, !victoryCelebrationPending else { return }

        let hasActiveGather = !suitGather.isEmpty
        let hasActiveStockDeal = !stockDeal.isEmpty
        let hasActiveFlight = !settleOffsets.isEmpty || !spawnTransitions.isEmpty

        if prefersReducedMotion || (!hasActiveGather && !hasActiveStockDeal && !hasActiveFlight) {
            presentVictoryCelebration()
            return
        }

        victoryCelebrationGeneration += 1
        let generation = victoryCelebrationGeneration
        victoryCelebrationPending = true
        victoryCelebrationTask?.cancel()
        victoryCelebrationTask = nil

        if hasActiveGather || hasActiveStockDeal {
            // Driven by scheduleSuitGather / startStockDeal landing completion.
            return
        }

        let pace = max(0.01, victoryCelebrationPace)
        let settleLead: TimeInterval = 0.032
        let waitSeconds = (settleLead + max(0, flightDuration)) * pace
        victoryCelebrationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(waitSeconds))
            guard let self, !Task.isCancelled else { return }
            guard generation == self.victoryCelebrationGeneration, self.game.state.won else { return }
            guard self.suitGather.isEmpty, self.stockDeal.isEmpty else { return }
            self.victoryCelebrationTask = nil
            self.presentVictoryCelebration()
        }
    }

    private func completeDeferredVictoryIfReady() {
        guard victoryCelebrationPending, game.state.won else { return }
        guard suitGather.isEmpty, stockDeal.isEmpty else { return }
        presentVictoryCelebration()
    }

    private func presentVictoryCelebration() {
        guard game.state.won else { return }
        victoryCelebrationPending = false
        victoryCelebrationTask?.cancel()
        victoryCelebrationTask = nil
        guard !victoryCelebrationVisible else { return }
        victoryCelebrationVisible = true
        if !victoryCelebratedForCurrentDeal {
            victoryCelebratedForCurrentDeal = true
            play(specialVictoryForCurrentDeal ? "gamewonSpecial" : "gamewon")
            announceVictoryForAccessibility()
        }
    }

    private func clearVictoryCelebration() {
        victoryCelebrationGeneration += 1
        victoryCelebrationTask?.cancel()
        victoryCelebrationTask = nil
        victoryCelebrationPending = false
        victoryCelebrationVisible = false
        victoryCelebratedForCurrentDeal = false
    }

    @discardableResult
    func accessibilityApply(_ move: Move) -> Bool {
        let before = layout()
        let beforeState = game.state
        if isReplaying {
            // Auto-complete only plays single-card foundation moves; skip full history probe copy.
            settleGeneration += 1
            clearSuitGather()
            clearStockDeal()
            guard let after = playOverlapFlightReturningLayout(before: before, beforeState: beforeState, mutate: {
                game.apply(move)
            }) else { return false }
            recordApplied(move)
            raise(movedCardIDs(from: before, beforeState: beforeState, to: after))
            return true
        }
        var probe = game
        guard probe.apply(move) else { return false }
        let removals = SuitGatherPlan.removals(
            before: beforeState,
            after: probe.state,
            layout: game.layout,
            move: move
        )
        settleGeneration += 1
        var played = false
        if removals.isEmpty {
            clearSuitGather()
            clearStockDeal()
            let pendingDraw = wasteDraw(before: beforeState, after: probe.state, layoutBefore: before)
            if pendingDraw != nil {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    played = game.apply(move)
                    if played {
                        drag = nil
                        settleOffsets = [:]
                        absorbOverlap(before: before.cards)
                    }
                }
                if played, let draw = wasteDraw(before: beforeState, after: game.state, layoutBefore: before) {
                    startStockDeal(draw)
                }
            } else {
                played = playOverlapFlight(before: before, beforeState: beforeState) {
                    game.apply(move)
                }
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                played = game.apply(move)
                if played {
                    drag = nil
                    settleOffsets = [:]
                    absorbOverlap(before: before.cards)
                    startSuitGather(removals, visuals: nil)
                }
            }
            if played {
                scheduleSuitGather(afterSettle: false, generation: settleGeneration)
            }
        }
        guard played else { return false }
        recordApplied(move)
        if suitGather.isEmpty {
            raise(movedCardIDs(from: before, beforeState: beforeState, to: layout()))
        } else {
            raise(Set(suitGather.map(\.cardID)))
        }
        return true
    }

    /// Drop a drag on a legal pile without replaying the flight from the source.
    /// The cards keep the release position for one frame, then ease into the slot.
    private func commitDrag(_ move: Move, visuals: [Int: CGPoint]) -> Bool {
        let beforeCards = layout().cards
        let beforeState = game.state
        settleGeneration += 1
        let generation = settleGeneration
        var played = false
        var offsets: [Int: CGSize] = [:]
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            played = game.apply(move)
            guard played else { return }
            let removals = SuitGatherPlan.removals(
                before: beforeState,
                after: game.state,
                layout: game.layout,
                move: move
            )
            if !removals.isEmpty {
                startSuitGather(removals, visuals: visuals)
            } else {
                clearSuitGather()
            }
            if !removals.isEmpty {
                for card in suitGather {
                    guard let visual = visuals[card.cardID] else { continue }
                    let dx = visual.x - card.rect.midX
                    let dy = visual.y - card.rect.midY
                    if abs(dx) > 0.5 || abs(dy) > 0.5 {
                        offsets[card.cardID] = CGSize(width: dx, height: dy)
                    }
                }
            } else {
                let after = layout()
                for card in after.cards {
                    guard let visual = visuals[card.cardID] else { continue }
                    let dx = visual.x - card.rect.midX
                    let dy = visual.y - card.rect.midY
                    if abs(dx) > 0.5 || abs(dy) > 0.5 {
                        offsets[card.cardID] = CGSize(width: dx, height: dy)
                    }
                }
            }
            drag = nil
            settleOffsets = offsets
            selection = nil
            absorbOverlap(before: beforeCards)
        }
        guard played else { return false }
        recordApplied(move, flightDuration: TableMotion.settleDuration, placedByDrag: true)
        raise(Set(visuals.keys).union(suitGather.map(\.cardID)))
        if !suitGather.isEmpty {
            scheduleSuitGather(afterSettle: !settleOffsets.isEmpty, generation: generation)
            return true
        }
        guard generation == settleGeneration, !settleOffsets.isEmpty else { return true }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(32))
            guard let self, generation == self.settleGeneration, !self.settleOffsets.isEmpty else { return }
            withAnimation(TableMotion.settle) {
                guard generation == self.settleGeneration else { return }
                self.settleOffsets = [:]
            }
        }
        return true
    }

    private func returnHome(ids: Set<Int>, selection: CardSelection) {
        raise(ids)
        let keepSelection = !matchingMoves(selection).isEmpty
        withAnimation(TableMotion.flight) {
            drag = nil
            if !keepSelection {
                self.selection = nil
            }
        }
    }

    private func recordApplied(
        _ move: Move,
        flightDuration: TimeInterval = TableMotion.flightDuration,
        placedByDrag: Bool = false
    ) {
        selection = nil
        clearHint()
        if !isReplaying {
            suppressAutomaticAutoComplete = false
            reloadMoves()
            noteSolverPositionChanged(played: move.action)
        }
        if !game.state.won {
            noteMove(move, placedByDrag: placedByDrag)
        }
        finishIfWon(flightDuration: flightDuration)
        if !isReplaying {
            schedulePersist()
            if profile.automaticAutoComplete, !game.state.won {
                scheduleAutomaticAutoComplete(after: max(flightDuration, TableMotion.replayStep))
            }
        }
    }

    private func cancelAutomaticAutoComplete() {
        autoCompleteScheduleTask?.cancel()
        autoCompleteScheduleTask = nil
    }

    /// Schedules automatic safe foundation moves after a player's forward move settles.
    private func scheduleAutomaticAutoComplete(after delay: TimeInterval) {
        cancelAutomaticAutoComplete()
        autoCompleteScheduleTask = Task { @MainActor [weak self] in
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
            }
            guard let self, !Task.isCancelled else { return }
            self.autoCompleteScheduleTask = nil
            _ = self.startAutomaticAutoCompleteIfReady()
        }
    }

    /// Starts stepping through safe foundation moves when automatic auto-complete is enabled
    /// and no undo suppression, replay, drag, or solver run is active. Returns true if started.
    @discardableResult
    func startAutomaticAutoCompleteIfReady() -> Bool {
        guard profile.automaticAutoComplete,
              !suppressAutomaticAutoComplete,
              !isReplaying,
              !game.state.won,
              drag == nil,
              !solverRunning else {
            return false
        }
        var probe = game
        let moves = probe.autoComplete()
        guard !moves.isEmpty else { return false }

        holdAutomatic = true
        cancelSolverSearch()
        isReplaying = true
        isAutoCompleting = true
        clearHint()
        replayTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for move in moves {
                guard !Task.isCancelled,
                      self.profile.automaticAutoComplete,
                      !self.suppressAutomaticAutoComplete,
                      !self.game.state.won else {
                    break
                }
                guard self.game.isLegal(move) else { break }
                _ = self.accessibilityApply(move)
                try? await Task.sleep(for: .seconds(TableMotion.replayStep))
            }
            guard !Task.isCancelled else { return }
            self.replayTask = nil
            self.isReplaying = false
            self.isAutoCompleting = false
            self.holdAutomatic = false
            self.reloadMoves()
            self.schedulePersist(delay: .milliseconds(100))
            self.scheduleAutomaticSolver()
        }
        return true
    }

    private func lifts(_ frame: CardFrame, _ drag: DragSession) -> Bool {
        frame.pile == drag.pile && frame.index >= drag.anchorIndex && frame.index < drag.anchorIndex + drag.count
    }

    func installGame(_ game: PlayableGame) {
        noteLayoutAnchor(for: game)
        self.game = game
        dealSerial += 1
        dealAnimationEnabled = true
        clearMotion()
        if game.state.won {
            victoryCelebrationVisible = true
            victoryCelebratedForCurrentDeal = true
        }
        clearHint()
        reloadMoves()
        noteSolverPositionChanged()
        noteLayoutAnchor()
        dealField = String(game.state.dealNumber)
    }

    private func clearMotion() {
        clearFlight()
        clearLinger()
        clearSuitGather()
        clearStockDeal()
        clearVictoryCelebration()
    }

    /// Places the moved cards back at their old rects, then eases those offsets to zero.
    /// Animating the layout position itself crossfades the card, even with overlap.
    private func playOverlapFlight(before: TableGeometry, beforeState: GameState, mutate: () -> Bool) -> Bool {
        playOverlapFlightReturningLayout(before: before, beforeState: beforeState, mutate: mutate) != nil
    }

    private func playOverlapFlightReturningLayout(
        before: TableGeometry,
        beforeState: GameState,
        mutate: () -> Bool
    ) -> TableGeometry? {
        var afterLayout: TableGeometry?
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if mutate() {
                drag = nil
                let after = layout()
                let (offsets, spawns, row) = flightMotion(from: before, beforeState: beforeState, to: after)
                settleOffsets = offsets
                spawnTransitions = spawns
                stockRowDeal = row
                absorbOverlap(before: before.cards)
                afterLayout = after
            }
        }
        if afterLayout != nil {
            scheduleFlightSettle()
        }
        return afterLayout
    }

    private func flightMotion(
        from before: TableGeometry,
        beforeState: GameState,
        to after: TableGeometry
    ) -> (offsets: [Int: CGSize], spawns: [Int32: CardSpawnTransition], row: Set<Int32>) {
        var beforeRects: [Int: CGRect] = [:]
        for card in before.cards {
            beforeRects[card.cardID] = card.rect
        }
        var beforeSlotRects: [Int: CGRect] = [:]
        for slot in before.slots {
            beforeSlotRects[slot.pile] = slot.rect
        }
        var beforeCardsByID: [Int: (pile: Int, faceUp: Bool)] = [:]
        for (pileIndex, pile) in beforeState.piles.enumerated() {
            for card in pile.cards {
                beforeCardsByID[card.id] = (pileIndex, card.faceUp)
            }
        }
        var offsets: [Int: CGSize] = [:]
        var spawns: [Int32: CardSpawnTransition] = [:]
        for card in after.cards {
            if let old = beforeRects[card.cardID] {
                let dx = old.midX - card.rect.midX
                let dy = old.midY - card.rect.midY
                if abs(dx) > 0.5 || abs(dy) > 0.5 {
                    offsets[card.cardID] = CGSize(width: dx, height: dy)
                }
            } else if let prev = beforeCardsByID[card.cardID],
                      prev.pile != card.pile,
                      let oldSlot = beforeSlotRects[prev.pile] {
                let dx = oldSlot.midX - card.rect.midX
                let dy = oldSlot.midY - card.rect.midY
                if abs(dx) > 0.5 || abs(dy) > 0.5 {
                    offsets[card.cardID] = CGSize(width: dx, height: dy)
                }
                spawns[Int32(card.cardID)] = CardSpawnTransition(
                    origin: SIMD2(Float(oldSlot.midX), Float(oldSlot.midY)),
                    faceDown: !prev.faceUp
                )
            }
        }
        // Multi-card stock-row deals (Spider): the previously visible stock top card also flies
        // with the row, so drop its settle offset and let the motion engine's deal pipeline
        // carry it from the stock together with the spawned cards from the first frame.
        if spawns.count >= 2 {
            for card in after.cards where offsets[card.cardID] != nil && spawns[Int32(card.cardID)] == nil {
                guard let old = beforeRects[card.cardID] else { continue }
                let nearSpawnOrigin = spawns.values.contains {
                    hypot($0.origin.x - Float(old.midX), $0.origin.y - Float(old.midY)) <= 24
                }
                if nearSpawnOrigin {
                    offsets[card.cardID] = nil
                }
            }
        }
        // A stock-row deal (Spider) sends the spawned cards, plus the previously visible stock
        // top, from one stock slot onto several different piles. The destination layout is read
        // here because the drawn positions still sit at the stock while settle offsets are held.
        // A multi-card draw onto one pile (Klondike draw 3 onto the waste) is not a row.
        var row: Set<Int32> = []
        if spawns.count >= 2 {
            var afterPile: [Int: Int] = [:]
            var afterX: [Int: CGFloat] = [:]
            for card in after.cards {
                afterPile[card.cardID] = card.pile
                afterX[card.cardID] = card.rect.midX
            }
            for seed in spawns.values {
                let group = spawns.filter { hypot($0.value.origin.x - seed.origin.x, $0.value.origin.y - seed.origin.y) <= 4 }.map(\.key)
                guard group.count >= 2 else { continue }
                var batch = Set(group)
                for card in after.cards {
                    let id = Int32(card.cardID)
                    guard !batch.contains(id), spawns[id] == nil, let old = beforeRects[card.cardID] else { continue }
                    if hypot(seed.origin.x - Float(old.midX), seed.origin.y - Float(old.midY)) <= 24 {
                        batch.insert(id)
                    }
                }
                let piles = Set(batch.compactMap { afterPile[Int($0)] })
                let xs = batch.compactMap { afterX[Int($0)] }.sorted()
                let spread = zip(xs, xs.dropFirst()).contains { $1 - $0 > 8 }
                if piles.count >= 2 && spread && batch.count > row.count {
                    row = batch
                }
            }
        }
        return (offsets, spawns, row)
    }

    private func scheduleFlightSettle() {
        guard !settleOffsets.isEmpty || !spawnTransitions.isEmpty else { return }
        let generation = settleGeneration
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(32))
            guard let self, generation == self.settleGeneration else { return }
            withAnimation(TableMotion.flight) {
                guard generation == self.settleGeneration else { return }
                self.settleOffsets = [:]
                self.spawnTransitions = [:]
                self.stockRowDeal = []
            }
        }
    }

    private struct WasteDraw {
        var cards: [Card]
        var stockRect: CGRect
        var wasteRect: CGRect
        var cover: CardFrame?
        /// Landing spot of each drawn card, in draw order. Draw 3 fans them across the waste slots.
        var destinations: [Int: CGRect] = [:]
    }

    /// A stock click that turns cards onto the waste. Recycling the waste is a different move.
    private func wasteDraw(before: GameState, after: GameState, layoutBefore: TableGeometry) -> WasteDraw? {
        guard let talon = game.layout.talon.first, let waste = game.layout.waste.first else { return nil }
        guard before.piles.indices.contains(talon), before.piles.indices.contains(waste) else { return nil }
        guard after.piles.indices.contains(talon), after.piles.indices.contains(waste) else { return nil }
        let beforeWaste = before.piles[waste].cards
        let afterWaste = after.piles[waste].cards
        guard afterWaste.count > beforeWaste.count else { return nil }
        guard after.piles[talon].cards.count < before.piles[talon].cards.count else { return nil }
        let dealt = Array(afterWaste.suffix(afterWaste.count - beforeWaste.count))
        guard !dealt.isEmpty else { return nil }
        let stockRect = layoutBefore.slots.first { $0.pile == talon }?.rect
            ?? layoutBefore.cards.first { $0.pile == talon }?.rect
        let wasteRect = layoutBefore.slots.first { $0.pile == waste }?.rect
            ?? layoutBefore.cards.first { $0.pile == waste }?.rect
        guard let stockRect, let wasteRect else { return nil }
        return WasteDraw(
            cards: dealt,
            stockRect: stockRect,
            wasteRect: wasteRect,
            cover: layoutBefore.cards.first { $0.pile == waste }
        )
    }

    /// The deal is already on the waste. Every drawn card waits face-down on the stock; on its turn it
    /// leaves the stock and the motion engine flies it to the waste while it flips in 3D mid-air.
    /// Draw-three staggers the three departures so they peel off one after another and overlap in flight.
    private func startStockDeal(_ draw: WasteDraw) {
        clearStockDeal()
        // The waste after the draw: each drawn card lands on its own fan slot, and the card that was
        // showing before slides back under slot 0.
        var draw = draw
        let landed = layout()
        for card in draw.cards {
            if let frame = landed.cards.first(where: { $0.cardID == card.id }) {
                draw.destinations[card.id] = frame.rect
            }
        }
        if var cover = draw.cover, let slot = landed.slots.first(where: { $0.pile == cover.pile }) {
            cover.rect = slot.rect
            draw.cover = cover
        }
        stockDealGeneration += 1
        let generation = stockDealGeneration
        stockDealIDs = Set(draw.cards.map(\.id))
        stockDealCover = draw.cover
        for card in draw.cards {
            settleOffsets[card.id] = nil
        }
        // Seed every dealt card synchronously, face-down on the stock, so the motion engine knows each
        // one at the stock before it departs and Metal never sees a gap. The first drawn card (the old
        // stock top) sits above the others while they wait.
        let count = draw.cards.count
        stockDeal = draw.cards.enumerated().map { offset, card in
            StockDealCard(
                cardID: card.id,
                card: card,
                rect: draw.stockRect,
                z: Double(count - offset) * 0.01,
                showingFace: false,
                flipScale: 1
            )
        }
        let pace = max(0.01, stockFlightPace)
        let stagger = Self.stockDrawStagger * pace
        let flight = TableMotion.flightDuration * pace
        stockDealTask = Task { @MainActor [weak self] in
            guard let self else { return }
            // Let the engine record the face-down cards resting on the stock for a frame.
            try? await Task.sleep(for: .milliseconds(max(8, Int(16 * pace))))
            for (offset, card) in draw.cards.enumerated() {
                guard generation == self.stockDealGeneration else { return }
                if offset > 0 {
                    try? await Task.sleep(for: .seconds(stagger))
                    guard generation == self.stockDealGeneration else { return }
                }
                // Depart: the face and the destination change together, so the flight and the 3D flip
                // start on the same frame. Later cards land on top of earlier ones.
                var depart = Transaction()
                depart.disablesAnimations = true
                withTransaction(depart) {
                    self.updateStockDeal(card.id) {
                        $0.showingFace = true
                        $0.rect = draw.destinations[card.id] ?? draw.wasteRect
                        $0.z = Double(offset + 1)
                    }
                }
            }
            try? await Task.sleep(for: .seconds(flight + 0.10 * pace))
            guard generation == self.stockDealGeneration else { return }
            self.stockDeal = []
            self.stockDealIDs = []
            self.stockDealCover = nil
            self.stockDealTask = nil
            self.completeDeferredVictoryIfReady()
        }
    }

    /// Delay between consecutive departures of one multi-card stock draw (Draw 3).
    static let stockDrawStagger: TimeInterval = 0.055

    private func updateStockDeal(_ cardID: Int, _ mutate: (inout StockDealCard) -> Void) {
        guard let index = stockDeal.firstIndex(where: { $0.cardID == cardID }) else { return }
        mutate(&stockDeal[index])
    }

    private func clearStockDeal() {
        stockDealGeneration += 1
        stockDealTask?.cancel()
        stockDealTask = nil
        stockDeal = []
        stockDealIDs = []
        stockDealCover = nil
    }

    /// Drops a card that is in the air. A covered-card linger stays, so undo can keep the card underneath.
    func clearFlight() {
        settleGeneration += 1
        raiseTask?.cancel()
        raiseTask = nil
        landingTask?.cancel()
        landingTask = nil
        if drag != nil { drag = nil }
        if !flightPinnedForDrag.isEmpty { flightPinnedForDrag = [] }
        if !settleOffsets.isEmpty { settleOffsets = [:] }
        if !spawnTransitions.isEmpty { spawnTransitions = [:] }
        if !stockRowDeal.isEmpty { stockRowDeal = [] }
        if !raisedUntil.isEmpty { raisedUntil = [:] }
        if !landingUntil.isEmpty { landingUntil = [:] }
    }

    private func clearLinger() {
        lingerTask?.cancel()
        lingerTask = nil
        lingeringCards = []
    }

    /// Puts the completed suit back on its column for drawing. The deal itself has already housed it.
    private func startSuitGather(_ removals: [SuitGatherPlan.Removal], visuals: [Int: CGPoint]?) {
        clearSuitGather()
        var frames: [CardFrame] = []
        for removal in removals {
            frames.append(contentsOf: gatherFrames(for: removal))
        }
        suitGather = frames
        _ = visuals
    }

    private func gatherFrames(for removal: SuitGatherPlan.Removal) -> [CardFrame] {
        var preview = game
        let housed = Set(removal.cards.map(\.id))
        preview.state.piles[removal.foundation].cards.removeAll { housed.contains($0.id) }
        preview.state.piles[removal.column].cards.append(contentsOf: removal.cards)
        let laid = TableGeometry.fitted(game: preview, area: tableArea, basisHeight: layoutAnchor.basisHeight, spacing: profile.cardSpacing, compressTallColumns: profile.tallColumnBehavior == .shrinkToFit)
        return laid.cards.filter { housed.contains($0.cardID) }.sorted { $0.index < $1.index }
    }

    /// After the drop settles on the column, all 13 cards fly smoothly from their spread tableau
    /// positions directly into the destination foundation pile (never snapping onto the King or
    /// top of the column first).
    private func scheduleSuitGather(afterSettle: Bool, generation: Int) {
        suitGatherGeneration += 1
        let gatherGeneration = suitGatherGeneration
        suitGatherTask?.cancel()
        let pace = max(0.01, suitGatherPace)
        suitGatherTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if afterSettle {
                try? await Task.sleep(for: .milliseconds(Int(32 * pace)))
                guard gatherGeneration == self.suitGatherGeneration, !self.suitGather.isEmpty else { return }
                withAnimation(TableMotion.settle) {
                    guard gatherGeneration == self.suitGatherGeneration else { return }
                    self.settleOffsets = [:]
                }
                try? await Task.sleep(for: .seconds(TableMotion.settleDuration * pace))
            } else {
                try? await Task.sleep(for: .milliseconds(Int(32 * pace)))
            }
            guard gatherGeneration == self.suitGatherGeneration, !self.suitGather.isEmpty else { return }
            self.flyGatheredAceHome()
            try? await Task.sleep(for: .seconds(TableMotion.flightDuration * pace))
            guard gatherGeneration == self.suitGatherGeneration else { return }
            self.suitGather = []
            self.suitGatherTask = nil
            self.completeDeferredVictoryIfReady()
        }
        _ = generation
    }

    /// The gathered pile flies as one stack. The Ace stays on top and stands for the suit.
    /// King through 2 stay under the Ace so they do not vanish when the foundation draws only the Ace.
    private func flyGatheredAceHome() {
        let housed = layout()
        let grouped = Dictionary(grouping: suitGather, by: \.pile)
        var next: [CardFrame] = []
        withAnimation(TableMotion.flight) {
            for (_, cards) in grouped {
                guard let ace = cards.max(by: { $0.index < $1.index }),
                      let home = housed.cards.first(where: { $0.cardID == ace.cardID }) else {
                    next.append(contentsOf: cards)
                    continue
                }
                for var card in cards {
                    card.rect = home.rect
                    card.pile = home.pile
                    card.z = home.z + Double(card.index) * 0.01
                    next.append(card)
                }
            }
            suitGather = next.sorted { $0.z < $1.z }
        }
    }

    private func clearSuitGather() {
        suitGatherGeneration += 1
        suitGatherTask?.cancel()
        suitGatherTask = nil
        suitGather = []
    }

    /// Keeps a card that the next card is about to cover. The assignment shares the move's transaction,
    /// so the table does not draw a frame where that card is already gone.
    private func absorbOverlap(before cards: [CardFrame], now: Date = Date()) {
        let next = CardMotionBoard.update(
            lingering: lingeringCards,
            previous: cards,
            current: layout().cards,
            now: now,
            hold: raiseDuration
        )
        if next != lingeringCards {
            lingeringCards = next
        }
        armLingerSweep()
    }

    private func armLingerSweep() {
        lingerTask?.cancel()
        guard let soonest = lingeringCards.map(\.until).min() else {
            lingerTask = nil
            return
        }
        let delay = max(0.02, soonest.timeIntervalSinceNow)
        lingerTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            self.sweepLingering()
        }
    }

    /// Removes a covered card only after the card on top has arrived. The removal is not a fade.
    func sweepLingering(at now: Date = Date()) {
        let next = lingeringCards.filter { $0.until > now }
        guard next.count != lingeringCards.count else {
            if next.isEmpty == false { armLingerSweep() }
            return
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            lingeringCards = next
        }
        if lingeringCards.isEmpty {
            lingerTask?.cancel()
            lingerTask = nil
        } else {
            armLingerSweep()
        }
    }

    private func movedCardIDs(from before: TableGeometry, beforeState: GameState, to after: TableGeometry) -> Set<Int> {
        var beforeRects: [Int: CGRect] = [:]
        for card in before.cards {
            beforeRects[card.cardID] = card.rect
        }
        var beforePiles: [Int: Int] = [:]
        for (pileIndex, pile) in beforeState.piles.enumerated() {
            for card in pile.cards {
                beforePiles[card.id] = pileIndex
            }
        }
        var ids = Set<Int>()
        for card in after.cards {
            if let old = beforeRects[card.cardID] {
                if abs(old.midX - card.rect.midX) > 0.5 || abs(old.midY - card.rect.midY) > 0.5 {
                    ids.insert(card.cardID)
                }
            } else if beforePiles[card.cardID] != card.pile {
                // Only raise cards that actually changed pile while buried; newly uncovered
                // stationary cards on the stock, waste, or foundation must stay in the base layer.
                ids.insert(card.cardID)
            }
        }
        return ids
    }

    private func raise(_ ids: Set<Int>) {
        guard !ids.isEmpty else { return }
        let until = Date().addingTimeInterval(raiseDuration)
        // The outline stays for the whole raise window. Overlap starts the flight a frame
        // later, so a mark that ends at the flight duration can leave before the card arrives.
        let landed = Date().addingTimeInterval(raiseDuration)
        for id in ids {
            raisedUntil[id] = until
            landingUntil[id] = landed
        }
        armRaiseSweep()
        armLandingSweep()
    }

    private func armLandingSweep() {
        landingTask?.cancel()
        guard let soonest = landingUntil.values.min() else { return }
        let delay = max(0.02, soonest.timeIntervalSinceNow)
        landingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            self.sweepLandings()
        }
    }

    /// Drops landing marks whose flight has finished, so a foundation outline can leave with the card.
    func sweepLandings(at now: Date = Date()) {
        guard landingUntil.contains(where: { $0.value <= now }) else { return }
        landingUntil = landingUntil.filter { $0.value > now }
        if landingUntil.isEmpty {
            landingTask?.cancel()
            landingTask = nil
        } else {
            armLandingSweep()
        }
    }

    private func armRaiseSweep() {
        raiseTask?.cancel()
        guard let soonest = raisedUntil.values.min() else { return }
        let delay = max(0.02, soonest.timeIntervalSinceNow)
        raiseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            self.sweepRaises()
        }
    }

    /// Drops flight raises whose timer has elapsed. Cards pinned by a drag stay up until the drag ends.
    func sweepRaises(at now: Date = Date()) {
        guard raisedUntil.contains(where: { $0.value <= now }) else { return }
        for (id, until) in raisedUntil where until <= now {
            settleOffsets.removeValue(forKey: id)
        }
        raisedUntil = raisedUntil.filter { $0.value > now }
        if raisedUntil.isEmpty {
            raiseTask?.cancel()
            raiseTask = nil
        } else {
            armRaiseSweep()
        }
    }

    /// The clip the last sound request started. Tests read it.
    var lastStartedSoundClip: PlayedClip? { sounds.lastStartedClip }
    func clearLastStartedSoundClipForTesting() { sounds.clearLastStartedClipForTesting() }
    /// The exact duration of the last deal audio clip scheduled. Tests read it.
    var lastDealAudioDuration: TimeInterval? { sounds.lastDealAudioDuration }

    /// The clip recorded for the move at an undo depth, which Undo plays backwards. Tests read it.
    func recordedSoundClip(atDepth depth: Int) -> PlayedClip? { moveSoundClips[depth] }

    /// Clip played for the move at each undo depth (1 = first move). Undo plays it backwards.
    private var moveSoundClips: [Int: PlayedClip] = [:]

    /// A card the player dragged and dropped on the table plays the drop ("Encaixar carta") slap.
    /// A transfer the app makes by itself (double-click, click-to-move, VoiceOver) plays the
    /// move ("Mover carta") slide. Removals keep their drop sounds either way.
    private func noteMove(_ move: Move, placedByDrag: Bool = false) {
        let name: String
        switch move.action {
        case .stockDeal:
            name = move.label == "Turn the waste" ? "turnwaste" : "dealwaste"
        case .pairRemove:
            name = "droppair"
        case .singleRemove:
            name = "drop"
        case .transfer, .accordion:
            name = placedByDrag ? "drop" : "move"
        }
        let depth = game.history.undoCount
        // A new move drops the redo branch, and with it the clips recorded past this depth.
        moveSoundClips = moveSoundClips.filter { $0.key < depth }
        if let clip = play(name) {
            moveSoundClips[depth] = clip
        }
    }

    @discardableResult
    private func play(_ name: String) -> PlayedClip? {
        guard !isReplaying || isAutoCompleting else { return nil }
        return sounds.play(name)
    }

    private func playUndoSound(undoneDepth: Int) {
        guard !isReplaying else { return }
        guard profile.soundSettings.reversedUndoEnabled else {
            sounds.play("undo")
            return
        }
        sounds.playReversed(moveSoundClips[undoneDepth])
    }

    private func playRedoSound(depth: Int) {
        guard !isReplaying else { return }
        guard profile.soundSettings.reversedUndoEnabled else {
            sounds.play("redo")
            return
        }
        sounds.playForward(moveSoundClips[depth])
    }

    /// The initial deal animation reports departures and landings as cards fly. It plays no
    /// sound of its own: a new game plays only the "Nova partida" (deal01) clip, which already
    /// covers the whole deal. Landing drops every 110 ms used to cut that clip off and rattle.
    fileprivate func playDealMotionCues(_ cues: [CardMotionSoundCue]) {
        _ = cues
    }

    /// Tests send the cues the deal animation would report.
    func receiveDealMotionCuesForTesting(_ cues: [CardMotionSoundCue]) {
        playDealMotionCues(cues)
    }

    private func handleClick(_ hit: TableHit?) {
        guard !isReplaying, !game.state.won else { return }
        guard let hit else {
            selection = nil
            return
        }
        if isPlainStock(hit) {
            dealStock()
            return
        }
        if let current = selection, isPyramidStock(hit), current.pile == PyramidGame.talonIndex, accessibilityMove(from: current, to: hit) == nil {
            dealStock()
            return
        }
        if let current = selection, let move = accessibilityMove(from: current, to: hit) {
            _ = accessibilityApply(move)
            return
        }
        if let next = accessibilitySelection(for: hit) {
            let moves = matchingMoves(next)
            if moves.allSatisfy(isSingleRemove), let move = moves.first {
                _ = accessibilityApply(move)
                return
            }
            selection = (next == selection) ? nil : next
            return
        }
        if isTalon(hit) {
            dealStock()
            return
        }
        selection = nil
    }

    func accessibilityPreferredDoubleClick(_ hit: TableHit) -> Move? {
        let mode = profile.doubleClickAssist
        guard mode != .off else { return nil }
        guard pilesContain(hit.pile) else { return nil }
        let pile = game.state.piles[hit.pile]
        if pile.kind == .talon {
            if mode == .foundationsOnly { return nil }
            if case .card(let frame) = hit {
                let candidate = CardSelection(pile: frame.pile, index: frame.index, count: frame.count)
                let moves = matchingMoves(candidate)
                if moves.count == 1 { return moves[0] }
                if !moves.isEmpty { return nil }
            }
            return Move(action: .stockDeal, label: "Deal")
        }
        guard case .card(let frame) = hit else { return nil }
        // A card the rules will not let the player lift (a Draw 3 waste fan card under the top)
        // never plays on a double click, even when the pile's top card could move.
        guard game.canPickUp(pile: frame.pile, at: frame.index) else { return nil }
        if frame.index == pile.cards.count - 1, let foundation = game.quickFoundationMove(from: frame.pile) {
            return foundation
        }
        let candidate = CardSelection(pile: frame.pile, index: frame.index, count: frame.count)
        let moves = matchingMoves(candidate)
        if mode == .foundationsOnly {
            let foundations = moves.filter { move in
                guard case .transfer(_, let to, _) = move.action else { return false }
                return game.layout.foundations.contains(to)
            }
            return foundations.max { $0.hintScore < $1.hintScore }
        }
        if let remove = moves.first(where: isSingleRemove) {
            return remove
        }
        let waste = moves.filter { move in
            guard case .transfer(_, let to, _) = move.action else { return false }
            return game.layout.waste.contains(to)
        }
        if waste.count == 1 { return waste[0] }
        let joins = moves.filter { if case .accordion = $0.action { return true } else { return false } }
        if let best = joins.max(by: { $0.hintScore < $1.hintScore }) {
            return best
        }
        if moves.count == 1 { return moves[0] }
        let foundations = moves.filter { move in
            guard case .transfer(_, let to, _) = move.action else { return false }
            return game.layout.foundations.contains(to)
        }
        return foundations.max { $0.hintScore < $1.hintScore }
    }

    func accessibilitySelection(for hit: TableHit) -> CardSelection? {
        guard case .card(let frame) = hit else { return nil }
        // Only a card the rules let the player lift can be selected: in a Draw 3 waste fan the
        // cards under the top one are visible for planning but never playable.
        guard game.canPickUp(pile: frame.pile, at: frame.index) else { return nil }
        let candidate = CardSelection(pile: frame.pile, index: frame.index, count: frame.count)
        return matchingMoves(candidate).isEmpty ? nil : candidate
    }

    private func matchingMoves(_ selection: CardSelection) -> [Move] {
        legalMoves.filter { move in
            switch move.action {
            case .transfer(let from, _, let count):
                return from == selection.pile && count == selection.count
            case .pairRemove(let first, let second):
                return selection.count == 1 && (first == selection.pile || second == selection.pile)
            case .singleRemove(let pile):
                guard pilesContain(pile) else { return false }
                let top = game.state.piles[pile].cards.count - 1
                return pile == selection.pile && selection.index == top
            case .accordion(let from, _):
                return selection.pile == AccordionGame.rowIndex && from == selection.index
            case .stockDeal:
                return false
            }
        }
    }

    func accessibilityMove(from selection: CardSelection, to hit: TableHit) -> Move? {
        let destination = hit.pile
        for move in matchingMoves(selection) {
            switch move.action {
            case .transfer(_, let to, _):
                if to == destination && destination != selection.pile { return move }
            case .pairRemove(let first, let second):
                let other = first == selection.pile ? second : first
                if other == destination && other != selection.pile { return move }
            case .singleRemove:
                if destination != selection.pile && pilesContain(destination) && game.state.piles[destination].kind == .foundation {
                    return move
                }
            case .accordion(let from, let to):
                if case .card(let frame) = hit,
                   frame.pile == AccordionGame.rowIndex,
                   frame.index == to,
                   from == selection.index {
                    return move
                }
            case .stockDeal:
                break
            }
        }
        return nil
    }

    private func isSingleRemove(_ move: Move) -> Bool {
        if case .singleRemove = move.action { return true }
        return false
    }

    private func isPlainStock(_ hit: TableHit) -> Bool {
        isTalon(hit) && game.metadata.id != "pyramid"
    }

    private func isPyramidStock(_ hit: TableHit) -> Bool {
        game.metadata.id == "pyramid" && isTalon(hit)
    }

    private func isTalon(_ hit: TableHit) -> Bool {
        guard pilesContain(hit.pile) else { return false }
        return game.state.piles[hit.pile].kind == .talon
    }

    private func isTop(pile: Int, index: Int?) -> Bool {
        guard pilesContain(pile) else { return false }
        guard let index else { return true }
        return index == game.state.piles[pile].cards.count - 1
    }

    private func pilesContain(_ index: Int) -> Bool {
        game.state.piles.indices.contains(index)
    }

    private func reloadMoves() {
        legalMovesDirty = true
    }

    private func clearHint() {
        hintMove = nil
        resetHintCycle()
        statusNote = nil
        statusGeneration += 1
        statusTask?.cancel()
        statusTask = nil
    }

    fileprivate func cancelReplay() {
        cancelAutomaticAutoComplete()
        let wasReplaying = isReplaying
        replayTask?.cancel()
        replayTask = nil
        isReplaying = false
        isAutoCompleting = false
        if wasReplaying {
            reloadMoves()
        }
    }

    /// Loads the per-game archive, migrating the single current and parked deals of earlier builds.
    /// The deal on the table is the newest copy of its own game, so it wins over the archive.
    private func loadGameSessions(current: SavedSession?, currentWon: Bool) {
        if let loaded = try? store.loadGameSessions() {
            savedSessionsByGameID = loaded
        } else {
            savedSessionsByGameID = store.migratedGameSessions()
        }
        let id = game.metadata.id
        if currentWon {
            savedSessionsByGameID.removeValue(forKey: id)
        } else if let current, current.gameID == id, !current.state.won {
            savedSessionsByGameID[id] = current
        }
        try? store.saveGameSessions(savedSessionsByGameID)
    }

    /// Stores the current deal under its game id, unless it is already won.
    private func rememberCurrentGameSession() {
        let id = game.metadata.id
        if game.state.won {
            savedSessionsByGameID.removeValue(forKey: id)
        } else {
            var session = currentSession()
            session.resultRecorded = resultRecorded
            savedSessionsByGameID[id] = session
        }
    }

    /// First deal number at or after start that has not been won in this game.
    /// Bounded: when every candidate checked was already won, the original number is kept.
    func unwonDealNumber(startingAt start: Int, for gameID: String) -> Int {
        let won = profile.wonDeals(for: gameID)
        guard !won.isEmpty else { return start }
        var candidate = start
        for _ in 0..<512 {
            if !won.contains(candidate) { return candidate }
            guard let next = DealNumberLimits.adding(candidate, 1) else { break }
            candidate = next
        }
        return start
    }

    private func currentSession() -> SavedSession {
        SavedSession(game: game, elapsedSeconds: elapsed, resultRecorded: resultRecorded, undoCount: undoCount)
    }

    /// Erases everything the app saved on this Mac and returns the running app to a fresh install:
    /// profile (statistics, favorites, removal records, preferences, theme, installation identifier),
    /// saved deals, the player's table image, locally found solvable deals, and the app's preferences.
    /// A new random installation identifier is created. Cannot be undone.
    func eraseLocalData() {
        // Stop background work that could write old state back after the files are gone.
        persistDebounceTask?.cancel()
        persistDebounceTask = nil
        persistGeneration &+= 1
        persistenceGate.advance(to: persistGeneration)
        persistenceQueue.sync {}
        cancelAutomaticAutoComplete()
        suppressAutomaticAutoComplete = false
        cancelReplay()
        cancelSolverSearch()
        stopSolvableSearch()
        clickTask?.cancel()
        clickTask = nil

        solverDealDatabase.close()
        try? store.eraseAllLocalData(fileManager: .default)
        solverDealCount = 0
        lastSolverDealImport = nil
        solverDealMessage = nil
        LegacyThemeDefaults.removeStoredTheme(from: defaults)
        defaults.removeObject(forKey: DiagnosticsService.enabledDefaultsKey)
        defaults.removeObject(forKey: WhatsNewRelease.defaultsKey)
        // Tests run against their own folder and must not touch the real app's diagnostic logs.
        if usesAppSupportFolder {
            DiagnosticsService.shared.setEnabled(false)
            DiagnosticsService.shared.clearLogs()
        }

        customBackgroundLoadTask?.cancel()
        customBackgroundLoadTask = nil
        customBackgroundLoadingKey = nil
        customBackgroundCache = nil
        customBackgroundVersion &+= 1

        var fresh = PlayerProfile()
        fresh.cardsetID = Self.defaultCardsetForFreshInstall(
            fresh.cardsetID, classicDeckURL: classicDeckURL, friscoDeckURL: friscoDeckURL
        )
        fresh.lastFeltID = Self.felt(in: fresh.tableID)?.rawValue ?? FeltTheme.itanhaem.rawValue
        if (try? store.saveProfile(fresh)) != nil, let reloaded = try? store.loadProfile() {
            profile = reloaded
        } else {
            profile = fresh
        }
        FrameTelemetry.shared.setCollecting(profile.showFPSHUD)
        theme = Self.felt(in: profile.tableID) ?? .itanhaem
        sounds.enabled = profile.soundEnabled
        sounds.select(pack: profile.soundSet)
        sounds.settings = profile.soundSettings
        sounds.stopPlayback()

        parkedSession = nil
        savedSessionsByGameID = [:]
        searchText = ""
        favoritesOnly = false
        selection = nil
        drag = nil
        pendingHit = nil
        statusNote = nil
        showStats = false
        confirmDealAction = false
        pendingDealConfirmation = nil
        dealSerial += 1
        dealAnimationEnabled = true
        moveSoundClips = [:]
        specialVictoryForCurrentDeal = false
        victoryCelebrationVisible = false
        victoryCelebrationPending = false
        victoryCelebratedForCurrentDeal = false
        let id = "klondike"
        game = Self.make(id: id, dealNumber: profile.dealNumber(for: id))
        elapsed = 0
        resultRecorded = false
        undoCount = 0
        clearMotion()
        clearHint()
        dealField = String(game.state.dealNumber)
        rulesTarget = game.metadata.id
        sidebarPage = .games
        localSolvableDeals = [:]
        reloadMoves()
        noteLayoutAnchor()
        loadSolvableDeals()
        scheduleAutomaticSolver()
    }

    /// Same deck choice a fresh install makes when the default deck is not bundled.
    private static func defaultCardsetForFreshInstall(
        _ cardsetID: String,
        classicDeckURL: URL?,
        friscoDeckURL: URL?
    ) -> String {
        var id = cardsetID
        if id == AppearanceID.builtinCardset {
            id = friscoDeckURL != nil ? AppearanceID.friscoClassic : AppearanceID.classicCardset
        }
        if id == AppearanceID.classicCardset, classicDeckURL == nil, friscoDeckURL != nil {
            id = AppearanceID.friscoClassic
        }
        return id
    }

    /// Synchronous flush for deal transitions, shutdown, and tests.
    /// Serialized through `persistenceQueue` with a monotonic generation counter so a previously
    /// queued async snapshot can never overwrite this newer write.
    func persist() {
        persistDebounceTask?.cancel()
        persistDebounceTask = nil
        persistGeneration &+= 1
        let generation = persistGeneration
        persistenceGate.advance(to: generation)
        var session = currentSession()
        session.resultRecorded = resultRecorded
        let sessionSnapshot = session
        rememberCurrentGameSession()
        let sessionsSnapshot = savedSessionsByGameID
        let profileSnapshot = profile
        let store = store
        let gate = persistenceGate
        persistenceQueue.sync {
            guard gate.isCurrent(generation) else { return }
            try? store.saveSession(sessionSnapshot)
            try? store.saveGameSessions(sessionsSnapshot)
            _ = try? store.saveProfile(profileSnapshot)
        }
    }

    /// Debounced background persistence so rapid undo/redo bursts and auto-complete never block
    /// the main thread with full-history JSON serialization and atomic disk writes.
    func schedulePersist(delay: Duration = .milliseconds(350)) {
        persistDebounceTask?.cancel()
        persistDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            self.persistDebounceTask = nil
            self.persistGeneration &+= 1
            let generation = self.persistGeneration
            self.persistenceGate.advance(to: generation)
            var session = self.currentSession()
            session.resultRecorded = self.resultRecorded
            let sessionSnapshot = session
            self.rememberCurrentGameSession()
            let sessionsSnapshot = self.savedSessionsByGameID
            let profileSnapshot = self.profile
            let store = self.store
            let gate = self.persistenceGate
            self.persistenceQueue.async {
                guard gate.isCurrent(generation) else { return }
                try? store.saveSession(sessionSnapshot)
                try? store.saveGameSessions(sessionsSnapshot)
                _ = try? store.saveProfile(profileSnapshot)
            }
        }
    }

    private func startClock() {
        clock?.cancel()
        lastClockMediaTime = nil
        clock = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                self.tickClock()
            }
        }
    }

    private func tickClock() {
        let now = CACurrentMediaTime()
        let active = NSApp?.isActive == true
        let key = gameWindow?.isKeyWindow == true
        guard PlayClock.advances(
            won: game.state.won,
            replaying: isReplaying,
            appActive: active,
            gameWindowIsKey: key
        ) else {
            lastClockMediaTime = nil
            return
        }
        let dt: Double
        if let last = lastClockMediaTime {
            // Use real monotonic wall delta (clamped to <= 2.5s so Mac sleep cannot inflate play time).
            dt = min(max(now - last, 0), 2.5)
        } else {
            dt = 1.0
        }
        lastClockMediaTime = now
        advanceClock(appActive: active, gameWindowIsKey: key, delta: dt)
    }

    /// Adds elapsed time when the deal is still being played in the active game window.
    func advanceClock(appActive: Bool? = nil, gameWindowIsKey: Bool? = nil, delta: Double = 1) {
        let active = appActive ?? (NSApp?.isActive == true)
        let key = gameWindowIsKey ?? (gameWindow?.isKeyWindow == true)
        guard PlayClock.advances(
            won: game.state.won,
            replaying: isReplaying,
            appActive: active,
            gameWindowIsKey: key
        ) else { return }
        elapsed += delta
        clockPersistTicks += 1
        // Persist periodically without cancelling a shorter in-flight move persistence or self-cancelling every 1s.
        if clockPersistTicks >= 5, persistDebounceTask == nil {
            clockPersistTicks = 0
            schedulePersist(delay: .seconds(1))
        }
    }
}

/// Tracks the latest scheduled persistence generation so older queued async snapshots are skipped.
private final class PersistenceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var latest: UInt64 = 0

    func advance(to generation: UInt64) {
        lock.lock()
        if generation > latest {
            latest = generation
        }
        lock.unlock()
    }

    func isCurrent(_ generation: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return generation == latest
    }
}
