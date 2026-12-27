import Foundation

/// One value the interface can store, whichever ruleset is in play.
/// Requirements forward to the inner game. Undo and hints come from the protocol defaults,
/// which write state and history back through these setters.
public struct PlayableGame: SolitaireGame, Sendable {
    private var game: any SolitaireGame

    public init(game: any SolitaireGame) {
        self.game = game
    }

    public var metadata: GameMetadata { game.metadata }

    public var state: GameState {
        get { game.state }
        set { game.state = newValue }
    }

    public var history: UndoRedoStack<Move> {
        get { game.history }
        set { game.history = newValue }
    }

    public var nextMoveID: Int {
        get { game.nextMoveID }
        set { game.nextMoveID = newValue }
    }

    public var layout: LayoutMap { game.layout }
    public var presentsStock: Bool { game.presentsStock }
    public var presentsWaste: Bool { game.presentsWaste }
    public var wasteDrawCount: Int { game.wasteDrawCount }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        game.dealFresh(seed: seed, number: number)
    }

    public func canDealStock() -> Bool { game.canDealStock() }

    public mutating func performStockDeal() {
        game.performStockDeal()
    }

    public func proposedMoves() -> [Move] { game.proposedMoves() }

    public func canPickUp(pile: Int, at index: Int) -> Bool {
        game.canPickUp(pile: pile, at: index)
    }

    public mutating func performProposed(_ move: Move) {
        game.performProposed(move)
    }

    public func isWonState() -> Bool { game.isWonState() }

    public mutating func normalizeAfterMove() {
        game.normalizeAfterMove()
    }

    public func solverSymmetryGroups() -> [[Int]] {
        game.solverSymmetryGroups()
    }

    public func solverCommittedMoves() -> [Move] {
        game.solverCommittedMoves()
    }

    public func solverSearchMoves() -> [Move] {
        game.solverSearchMoves()
    }

    /// Opens the concrete ruleset once, then searches that value in place.
    func openedSolverSearch(
        budget: SolverBudget,
        control: SolverControl,
        progress: (@Sendable (SolverProgress) -> Void)?
    ) -> SolverResult {
        func open<G: SolitaireGame>(_ concrete: G) -> SolverResult {
            WinnabilitySolver.searchConcrete(concrete, budget: budget, control: control, progress: progress)
        }
        return open(game)
    }

    /// Opens the concrete ruleset once, then runs the heuristic search on that value.
    func openedHeuristicSearch(
        budget: SolverBudget,
        control: SolverControl,
        progress: (@Sendable (SolverProgress) -> Void)?
    ) -> SolverResult {
        func open<G: SolitaireGame>(_ concrete: G) -> SolverResult {
            HeuristicSolver.search(concrete, budget: budget, control: control, progress: progress)
        }
        return open(game)
    }

    public mutating func autoComplete() -> [Move] {
        game.autoComplete()
    }
}

public enum GameCatalog {
    public static var specialtyMetadata: [GameMetadata] {
        [
            PyramidGame.metadata,
            PyramidGame.relaxedMetadata,
            GizaGame.metadata,
            ApophisGame.metadata,
            SumReserveGame.metadata(for: .elevens),
            SumReserveGame.metadata(for: .tens),
            FourteenGame.metadata,
            MonteCarloGame.metadata,
            GolfGame.metadata,
            GolfGame.metadata(for: .relaxed),
            GolfGame.metadata(for: .deadKing),
            GolfGame.metadata(for: .double),
            TriPeaksGame.metadata,
            TriPeaksGame.openMetadata,
            RankLineGame.metadata(for: .blackHole),
            RankLineGame.metadata(for: .allInARow),
            AcesUpGame.metadata,
            AccordionGame.metadata,
            AccordionGame.metadata(for: .relaxed),
            AccordionGame.metadata(for: .skidoo),
            AccordionGame.metadata(for: .twoDecks),
            RoyalMarriageGame.metadata,
            HoldingPileGame.metadata(for: .calculation),
            HoldingPileGame.metadata(for: .hopscotch),
            HoldingPileGame.metadata(for: .imaginaryThirteen),
            HoldingPileGame.metadata(for: .numerica),
            HoldingPileGame.metadata(for: .ladyBetty),
            HoldingPileGame.metadata(for: .numericaTwo),
            MontanaGame.metadata(for: .montana),
            MontanaGame.metadata(for: .spaces),
            MontanaGame.metadata(for: .station),
            MontanaGame.metadata(for: .blueMoon),
            MontanaGame.metadata(for: .redMoon),
            TerraceGame.metadata(for: .terrace),
            TerraceGame.metadata(for: .queenOfItaly),
            TerraceGame.metadata(for: .generalsPatience),
            TerraceGame.metadata(for: .bigTerrace),
            GrandfathersClockGame.metadata,
            ClockPatienceGame.metadata(for: .classic),
            ClockPatienceGame.metadata(for: .relaxed),
            SultanGame.metadata(for: .sultan),
            SultanGame.metadata(for: .plus),
            OsmosisGame.metadata(for: .osmium),
            OsmosisGame.metadata(for: .osmiumII),
            OsmosisGame.metadata(for: .osmosis),
            OsmosisGame.metadata(for: .peek),
            CarpetGame.metadata
        ]
    }

    public static var allMetadata: [GameMetadata] {
        TableauVariant.allCases.map(\.metadata) + specialtyMetadata
    }

    public static func metadata(id: String) -> GameMetadata? {
        allMetadata.first { $0.id == id }
    }

    public static func make(id: String, dealNumber: Int = 1) -> PlayableGame? {
        if let variant = TableauVariant.allCases.first(where: { $0.metadata.id == id }) {
            return PlayableGame(game: TableauGame(variant: variant, dealNumber: dealNumber))
        }
        switch id {
        case PyramidGame.metadata.id:
            return PlayableGame(game: PyramidGame(dealNumber: dealNumber))
        case PyramidGame.relaxedMetadata.id:
            return PlayableGame(game: PyramidGame(clearance: .pyramidOnly, dealNumber: dealNumber))
        case GizaGame.metadata.id:
            return PlayableGame(game: GizaGame(dealNumber: dealNumber))
        case ApophisGame.metadata.id:
            return PlayableGame(game: ApophisGame(dealNumber: dealNumber))
        case SumReserveGame.metadata(for: .elevens).id:
            return PlayableGame(game: SumReserveGame(kind: .elevens, dealNumber: dealNumber))
        case SumReserveGame.metadata(for: .tens).id:
            return PlayableGame(game: SumReserveGame(kind: .tens, dealNumber: dealNumber))
        case FourteenGame.metadata.id:
            return PlayableGame(game: FourteenGame(dealNumber: dealNumber))
        case MonteCarloGame.metadata.id:
            return PlayableGame(game: MonteCarloGame(dealNumber: dealNumber))
        case GolfGame.metadata.id:
            return PlayableGame(game: GolfGame(dealNumber: dealNumber))
        case GolfGame.metadata(for: .relaxed).id:
            return PlayableGame(game: GolfGame(kind: .relaxed, dealNumber: dealNumber))
        case GolfGame.metadata(for: .deadKing).id:
            return PlayableGame(game: GolfGame(kind: .deadKing, dealNumber: dealNumber))
        case GolfGame.metadata(for: .double).id:
            return PlayableGame(game: GolfGame(kind: .double, dealNumber: dealNumber))
        case TriPeaksGame.metadata.id:
            return PlayableGame(game: TriPeaksGame(dealNumber: dealNumber))
        case TriPeaksGame.openMetadata.id:
            return PlayableGame(game: TriPeaksGame(open: true, dealNumber: dealNumber))
        case RankLineGame.metadata(for: .blackHole).id:
            return PlayableGame(game: RankLineGame(kind: .blackHole, dealNumber: dealNumber))
        case RankLineGame.metadata(for: .allInARow).id:
            return PlayableGame(game: RankLineGame(kind: .allInARow, dealNumber: dealNumber))
        case AcesUpGame.metadata.id:
            return PlayableGame(game: AcesUpGame(dealNumber: dealNumber))
        case AccordionGame.metadata.id:
            return PlayableGame(game: AccordionGame(dealNumber: dealNumber))
        case AccordionGame.metadata(for: .relaxed).id:
            return PlayableGame(game: AccordionGame(style: .relaxed, dealNumber: dealNumber))
        case AccordionGame.metadata(for: .skidoo).id:
            return PlayableGame(game: AccordionGame(style: .skidoo, dealNumber: dealNumber))
        case AccordionGame.metadata(for: .twoDecks).id:
            return PlayableGame(game: AccordionGame(style: .twoDecks, dealNumber: dealNumber))
        case RoyalMarriageGame.metadata.id:
            return PlayableGame(game: RoyalMarriageGame(dealNumber: dealNumber))
        case HoldingPileGame.metadata(for: .calculation).id:
            return PlayableGame(game: HoldingPileGame(kind: .calculation, dealNumber: dealNumber))
        case HoldingPileGame.metadata(for: .hopscotch).id:
            return PlayableGame(game: HoldingPileGame(kind: .hopscotch, dealNumber: dealNumber))
        case HoldingPileGame.metadata(for: .imaginaryThirteen).id:
            return PlayableGame(game: HoldingPileGame(kind: .imaginaryThirteen, dealNumber: dealNumber))
        case HoldingPileGame.metadata(for: .numerica).id:
            return PlayableGame(game: HoldingPileGame(kind: .numerica, dealNumber: dealNumber))
        case HoldingPileGame.metadata(for: .ladyBetty).id:
            return PlayableGame(game: HoldingPileGame(kind: .ladyBetty, dealNumber: dealNumber))
        case HoldingPileGame.metadata(for: .numericaTwo).id:
            return PlayableGame(game: HoldingPileGame(kind: .numericaTwo, dealNumber: dealNumber))
        case MontanaGame.metadata(for: .montana).id:
            return PlayableGame(game: MontanaGame(kind: .montana, dealNumber: dealNumber))
        case MontanaGame.metadata(for: .spaces).id:
            return PlayableGame(game: MontanaGame(kind: .spaces, dealNumber: dealNumber))
        case MontanaGame.metadata(for: .station).id:
            return PlayableGame(game: MontanaGame(kind: .station, dealNumber: dealNumber))
        case MontanaGame.metadata(for: .blueMoon).id:
            return PlayableGame(game: MontanaGame(kind: .blueMoon, dealNumber: dealNumber))
        case MontanaGame.metadata(for: .redMoon).id:
            return PlayableGame(game: MontanaGame(kind: .redMoon, dealNumber: dealNumber))
        case TerraceGame.metadata(for: .terrace).id:
            return PlayableGame(game: TerraceGame(kind: .terrace, dealNumber: dealNumber))
        case TerraceGame.metadata(for: .queenOfItaly).id:
            return PlayableGame(game: TerraceGame(kind: .queenOfItaly, dealNumber: dealNumber))
        case TerraceGame.metadata(for: .generalsPatience).id:
            return PlayableGame(game: TerraceGame(kind: .generalsPatience, dealNumber: dealNumber))
        case TerraceGame.metadata(for: .bigTerrace).id:
            return PlayableGame(game: TerraceGame(kind: .bigTerrace, dealNumber: dealNumber))
        case GrandfathersClockGame.metadata.id:
            return PlayableGame(game: GrandfathersClockGame(dealNumber: dealNumber))
        case ClockPatienceGame.metadata(for: .classic).id:
            return PlayableGame(game: ClockPatienceGame(kind: .classic, dealNumber: dealNumber))
        case ClockPatienceGame.metadata(for: .relaxed).id:
            return PlayableGame(game: ClockPatienceGame(kind: .relaxed, dealNumber: dealNumber))
        case SultanGame.metadata(for: .sultan).id:
            return PlayableGame(game: SultanGame(kind: .sultan, dealNumber: dealNumber))
        case SultanGame.metadata(for: .plus).id:
            return PlayableGame(game: SultanGame(kind: .plus, dealNumber: dealNumber))
        case OsmosisGame.metadata(for: .osmium).id:
            return PlayableGame(game: OsmosisGame(kind: .osmium, dealNumber: dealNumber))
        case OsmosisGame.metadata(for: .osmiumII).id:
            return PlayableGame(game: OsmosisGame(kind: .osmiumII, dealNumber: dealNumber))
        case OsmosisGame.metadata(for: .osmosis).id:
            return PlayableGame(game: OsmosisGame(kind: .osmosis, dealNumber: dealNumber))
        case OsmosisGame.metadata(for: .peek).id:
            return PlayableGame(game: OsmosisGame(kind: .peek, dealNumber: dealNumber))
        case CarpetGame.metadata.id:
            return PlayableGame(game: CarpetGame(dealNumber: dealNumber))
        default:
            return nil
        }
    }

    /// A different registered game, so Surprise Me does not reload the one already open.
    public static func surpriseID(excluding current: String, using generator: inout some RandomNumberGenerator) -> String {
        let ids = allMetadata.map(\.id)
        let others = ids.filter { $0 != current }
        let choices = others.isEmpty ? ids : others
        guard !choices.isEmpty else { return current }
        return choices[Int.random(in: 0..<choices.count, using: &generator)]
    }
}
