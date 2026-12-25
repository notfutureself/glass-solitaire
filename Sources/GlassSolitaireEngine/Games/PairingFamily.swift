import Foundation

/// Giza. The Pyramid of 28 cards, plus eight reserves of three. No stock.
public struct GizaGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "giza",
        name: "Giza",
        category: "Pairing type",
        difficulty: .medium,
        rulesSummary: "Twenty-eight cards form a pyramid and eight reserves hold three cards each. A card is free when nothing covers it. Remove a King alone, or two free cards whose ranks sum to 13. There is no stock. Clear every card.",
        decks: 1
    )

    public var metadata: GameMetadata { Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public var presentsStock: Bool { false }
    public var presentsWaste: Bool { false }

    public init(dealNumber: Int = 1) {
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(
            talon: [PyramidGame.talonIndex],
            waste: [PyramidGame.wasteIndex],
            foundations: [PyramidGame.foundationIndex],
            reserves: Array(31..<39),
            special: Array(PyramidGame.pyramidStart..<(PyramidGame.pyramidStart + PyramidGame.pyramidCount))
        )
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = PairingDeal.shuffled(seed: seed)
        var piles = PairingDeal.pyramidShell(reserves: 8)
        for reserve in layout.reserves {
            for _ in 0..<3 {
                piles[reserve].cards.append(PairingDeal.take(&deck, faceUp: true))
            }
        }
        for pile in layout.special {
            piles[pile].cards = [PairingDeal.take(&deck, faceUp: true)]
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool { false }
    public mutating func performStockDeal() {}

    public func proposedMoves() -> [Move] {
        PairingDeal.pyramidMoves(free: freePiles(), state: state)
    }

    public mutating func performProposed(_ move: Move) {
        PairingDeal.performPyramid(move, state: &state, foundation: PyramidGame.foundationIndex)
        recomputeScore()
    }

    public func canPickUp(pile: Int, at index: Int) -> Bool {
        PairingDeal.canPickPyramidOrReserve(pile: pile, index: index, state: state, reserves: layout.reserves)
    }

    public func isWonState() -> Bool {
        state.piles[PyramidGame.foundationIndex].cards.count == 52
    }

    private func freePiles() -> [Int] {
        var piles: [Int] = []
        for pile in layout.special where PairingDeal.pyramidFree(pile, state: state) {
            piles.append(pile)
        }
        for pile in layout.reserves where state.piles[pile].top != nil {
            piles.append(pile)
        }
        return piles
    }

    private mutating func recomputeScore() {
        state.score = state.piles[PyramidGame.foundationIndex].cards.count
    }
}

/// Apophis. A pyramid, three reserve piles dealt from the stock, and two redeals of those reserves.
public struct ApophisGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "apophis",
        name: "Apophis",
        category: "Pairing type",
        difficulty: .medium,
        rulesSummary: "Twenty-eight cards form a pyramid. Three reserve piles each start with one card, and the stock deals one more card onto every reserve. Remove a free King, or two free cards that sum to 13. The stock card itself does not pair. When the stock is empty the reserves may be gathered twice more, for three passes. Clear every card.",
        decks: 1
    )

    public var metadata: GameMetadata { Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public var presentsWaste: Bool { false }

    public init(dealNumber: Int = 1) {
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(
            talon: [PyramidGame.talonIndex],
            waste: [PyramidGame.wasteIndex],
            foundations: [PyramidGame.foundationIndex],
            reserves: [31, 32, 33],
            special: Array(PyramidGame.pyramidStart..<(PyramidGame.pyramidStart + PyramidGame.pyramidCount))
        )
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = PairingDeal.shuffled(seed: seed)
        var piles = PairingDeal.pyramidShell(reserves: 3)
        for pile in layout.special {
            piles[pile].cards = [PairingDeal.take(&deck, faceUp: true)]
        }
        piles[PyramidGame.talonIndex].cards = deck
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 3)
        dealOntoReserves()
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        let talon = state.piles[PyramidGame.talonIndex].cards
        if !talon.isEmpty { return true }
        let holding = layout.reserves.contains { !state.piles[$0].cards.isEmpty }
        return holding && state.round < state.maxRounds
    }

    public mutating func performStockDeal() {
        if state.piles[PyramidGame.talonIndex].cards.isEmpty {
            var gathered: [Card] = []
            var pending = true
            while pending {
                pending = false
                for reserve in layout.reserves {
                    guard var card = state.piles[reserve].cards.popLast() else { continue }
                    card.faceUp = false
                    gathered.append(card)
                    pending = true
                }
            }
            state.piles[PyramidGame.talonIndex].cards = gathered
            state.round = DealNumberLimits.incremented(state.round)
        }
        dealOntoReserves()
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves = PairingDeal.pyramidMoves(free: freePiles(), state: state)
        if canDealStock() {
            let recycling = state.piles[PyramidGame.talonIndex].cards.isEmpty
            moves.append(Move(
                action: .stockDeal,
                label: recycling ? "Turn the waste" : "Deal from the stock",
                hintScore: 40
            ))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        default:
            PairingDeal.performPyramid(move, state: &state, foundation: PyramidGame.foundationIndex)
            recomputeScore()
        }
    }

    public func canPickUp(pile: Int, at index: Int) -> Bool {
        PairingDeal.canPickPyramidOrReserve(pile: pile, index: index, state: state, reserves: layout.reserves)
    }

    public func isWonState() -> Bool {
        state.piles[PyramidGame.foundationIndex].cards.count == 52
    }

    private func freePiles() -> [Int] {
        var piles: [Int] = []
        for pile in layout.special where PairingDeal.pyramidFree(pile, state: state) {
            piles.append(pile)
        }
        for pile in layout.reserves where state.piles[pile].top != nil {
            piles.append(pile)
        }
        return piles
    }

    private mutating func dealOntoReserves() {
        for reserve in layout.reserves {
            guard !state.piles[PyramidGame.talonIndex].cards.isEmpty else { return }
            state.piles[reserve].cards.append(PairingDeal.take(&state.piles[PyramidGame.talonIndex].cards, faceUp: true))
        }
    }

    private mutating func recomputeScore() {
        state.score = state.piles[PyramidGame.foundationIndex].cards.count
    }
}

/// Elevens and Tens. A grid of single cards, plus reserves that swallow the court cards.
public struct SumReserveGame: SolitaireGame {
    public enum Kind: Sendable {
        case elevens
        case tens

        var id: String { self == .elevens ? "elevens" : "tens" }
        var columns: Int { self == .elevens ? 9 : 13 }
        var reserveCount: Int { self == .elevens ? 3 : 4 }
        var pairSum: Int { self == .elevens ? 11 : 10 }
        var court: Set<Rank> {
            self == .elevens ? [.jack, .queen, .king] : [.ten, .jack, .queen, .king]
        }
        var sameCourtRank: Bool { self == .tens }
        var refillWhileReservesHold: Bool { self == .elevens }
    }

    public static func metadata(for kind: Kind) -> GameMetadata {
        switch kind {
        case .elevens:
            GameMetadata(
                id: "elevens",
                name: "Elevens",
                category: "Pairing type",
                difficulty: .easy,
                rulesSummary: "Nine cards. Remove two that sum to 11. Jacks, Queens, and Kings move to three reserves, one of each rank, and leave together when all three are filled. Empty spaces fill from the stock at once. Clear the deck.",
                decks: 1
            )
        case .tens:
            GameMetadata(
                id: "tens",
                name: "Tens",
                category: "Pairing type",
                difficulty: .easy,
                rulesSummary: "Thirteen cards. Remove two that sum to 10. Tens, Jacks, Queens, and Kings fill four reserves, and all four must be the same rank before they leave together. Spaces fill from the stock only when every reserve is empty. Clear the deck.",
                decks: 1
            )
        }
    }

    public var metadata: GameMetadata { Self.metadata(for: kind) }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public let kind: Kind

    public init(kind: Kind, dealNumber: Int = 1) {
        self.kind = kind
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(
            talon: [0],
            foundations: [1],
            tableau: Array(2..<(2 + kind.columns)),
            reserves: Array((2 + kind.columns)..<(2 + kind.columns + kind.reserveCount))
        )
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = PairingDeal.shuffled(seed: seed)
        var piles = [
            Pile(id: 0, kind: .talon, label: "Stock"),
            Pile(id: 1, kind: .foundation, label: "Discard")
        ]
        for index in 0..<kind.columns {
            piles.append(Pile(id: piles.count, kind: .tableau, cards: [PairingDeal.take(&deck, faceUp: true)], label: "Card \(index + 1)"))
        }
        for index in 0..<kind.reserveCount {
            piles.append(Pile(id: piles.count, kind: .reserve, label: "Reserve \(index + 1)"))
        }
        piles[0].cards = deck
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool { false }
    public mutating func performStockDeal() {}

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let rows = layout.tableau.filter { state.piles[$0].top != nil }
        for leftIndex in rows.indices {
            for rightIndex in rows.indices where rightIndex > leftIndex {
                let left = rows[leftIndex]
                let right = rows[rightIndex]
                guard let a = state.piles[left].top, let b = state.piles[right].top else { continue }
                guard a.rank.rawValue + b.rank.rawValue == kind.pairSum else { continue }
                moves.append(Move(
                    action: .pairRemove(first: left, second: right),
                    label: "Pair \(a.displayName) with \(b.displayName)",
                    hintScore: 640
                ))
            }
        }
        for row in rows {
            guard let card = state.piles[row].top, kind.court.contains(card.rank) else { continue }
            guard reserveAccepts(card.rank) else { continue }
            if let slot = layout.reserves.first(where: { state.piles[$0].cards.isEmpty }) {
                moves.append(Move(
                    action: .transfer(from: row, to: slot, count: 1),
                    label: "Park \(card.displayName)",
                    hintScore: 560
                ))
            }
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .pairRemove(let first, let second):
            discard(first)
            discard(second)
        case .transfer(let from, let to, _):
            guard var card = state.piles[from].cards.popLast() else { return }
            card.faceUp = true
            state.piles[to].cards = [card]
            if layout.reserves.allSatisfy({ !state.piles[$0].cards.isEmpty }) {
                for reserve in layout.reserves {
                    discard(reserve)
                }
            }
        default:
            break
        }
        refill()
        recomputeScore()
    }

    public func isWonState() -> Bool {
        state.piles[1].cards.count == 52
    }

    private func reserveAccepts(_ rank: Rank) -> Bool {
        let held = layout.reserves.compactMap { state.piles[$0].top?.rank }
        if kind.sameCourtRank {
            return held.allSatisfy { $0 == rank }
        }
        return !held.contains(rank)
    }

    private mutating func discard(_ pile: Int) {
        guard var card = state.piles[pile].cards.popLast() else { return }
        card.faceUp = true
        state.piles[1].cards.append(card)
    }

    private mutating func refill() {
        if !kind.refillWhileReservesHold && layout.reserves.contains(where: { !state.piles[$0].cards.isEmpty }) {
            return
        }
        for row in layout.tableau where state.piles[row].cards.isEmpty && !state.piles[0].cards.isEmpty {
            state.piles[row].cards = [PairingDeal.take(&state.piles[0].cards, faceUp: true)]
        }
    }

    private mutating func recomputeScore() {
        state.score = state.piles[1].cards.count
    }
}

/// Fourteen. Twelve piles, and any two top cards that sum to 14 leave together.
public struct FourteenGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "fourteen",
        name: "Fourteen",
        category: "Pairing type",
        difficulty: .easy,
        rulesSummary: "Twelve piles, the first four with five cards and the rest with four, all face up. Remove any two top cards that sum to 14, including a King and an Ace. No stock. Clear every card.",
        decks: 1
    )

    public var metadata: GameMetadata { Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public var presentsStock: Bool { false }

    public init(dealNumber: Int = 1) {
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(foundations: [0], tableau: Array(1..<13))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = PairingDeal.shuffled(seed: seed)
        var piles = [Pile(id: 0, kind: .foundation, label: "Discard")]
        for index in 0..<12 {
            piles.append(Pile(id: index + 1, kind: .tableau, label: "Pile \(index + 1)"))
        }
        for _ in 0..<4 {
            for pile in 1..<13 {
                piles[pile].cards.append(PairingDeal.take(&deck, faceUp: true))
            }
        }
        for pile in 1..<5 {
            piles[pile].cards.append(PairingDeal.take(&deck, faceUp: true))
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool { false }
    public mutating func performStockDeal() {}

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let rows = layout.tableau.filter { state.piles[$0].top != nil }
        for leftIndex in rows.indices {
            for rightIndex in rows.indices where rightIndex > leftIndex {
                let left = rows[leftIndex]
                let right = rows[rightIndex]
                guard let a = state.piles[left].top, let b = state.piles[right].top else { continue }
                guard a.rank.rawValue + b.rank.rawValue == 14 else { continue }
                moves.append(Move(
                    action: .pairRemove(first: left, second: right),
                    label: "Pair \(a.displayName) with \(b.displayName)",
                    hintScore: 600
                ))
            }
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        guard case .pairRemove(let first, let second) = move.action else { return }
        for pile in [first, second] {
            guard var card = state.piles[pile].cards.popLast() else { continue }
            card.faceUp = true
            state.piles[0].cards.append(card)
        }
        recomputeScore()
    }

    public func isWonState() -> Bool {
        state.piles[0].cards.count == 52
    }

    private mutating func recomputeScore() {
        state.score = state.piles[0].cards.count
    }
}

/// Monte Carlo. A 5 by 5 grid. Touching cards of the same rank leave, then the holes close.
public struct MonteCarloGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "monte-carlo",
        name: "Monte Carlo",
        category: "Pairing type",
        difficulty: .easy,
        rulesSummary: "Twenty-five piles of two cards. Remove two touching top cards of the same rank, including diagonally. The stock closes the holes and fills the empty piles. Clear the deck.",
        decks: 1
    )

    public static let width = 5
    public var metadata: GameMetadata { Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int

    public init(dealNumber: Int = 1) {
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(talon: [0], foundations: [1], tableau: Array(2..<27))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = PairingDeal.shuffled(seed: seed)
        var piles = [
            Pile(id: 0, kind: .talon, label: "Stock"),
            Pile(id: 1, kind: .foundation, label: "Discard")
        ]
        for index in 0..<25 {
            var cards: [Card] = []
            for _ in 0..<2 {
                cards.append(PairingDeal.take(&deck, faceUp: true))
            }
            piles.append(Pile(id: index + 2, kind: .tableau, cards: cards, label: "Cell \(index + 1)"))
        }
        piles[0].cards = deck
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        var sawEmpty = false
        for pile in layout.tableau {
            if state.piles[pile].cards.isEmpty {
                sawEmpty = true
            } else if sawEmpty {
                return true
            }
        }
        return sawEmpty && !state.piles[0].cards.isEmpty
    }

    public mutating func performStockDeal() {
        var free = 0
        for pile in layout.tableau {
            if state.piles[pile].cards.isEmpty {
                free += 1
            } else if free > 0, let slot = layout.tableau.firstIndex(of: pile) {
                let destination = layout.tableau[slot - free]
                guard var card = state.piles[pile].cards.popLast() else { continue }
                card.faceUp = true
                state.piles[destination].cards.append(card)
            }
        }
        for pile in layout.tableau where state.piles[pile].cards.isEmpty && !state.piles[0].cards.isEmpty {
            state.piles[pile].cards = [PairingDeal.take(&state.piles[0].cards, faceUp: true)]
        }
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let cells = layout.tableau
        for leftIndex in cells.indices {
            for rightIndex in cells.indices where rightIndex > leftIndex {
                guard neighbors(leftIndex, rightIndex) else { continue }
                let left = cells[leftIndex]
                let right = cells[rightIndex]
                guard let a = state.piles[left].top, let b = state.piles[right].top, a.rank == b.rank else { continue }
                moves.append(Move(
                    action: .pairRemove(first: left, second: right),
                    label: "Pair \(a.displayName) with \(b.displayName)",
                    hintScore: 620
                ))
            }
        }
        if canDealStock() {
            moves.append(Move(action: .stockDeal, label: "Deal from the stock", hintScore: 40))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .pairRemove(let first, let second):
            for pile in [first, second] {
                guard var card = state.piles[pile].cards.popLast() else { continue }
                card.faceUp = true
                state.piles[1].cards.append(card)
            }
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        state.piles[1].cards.count == 52
    }

    private func neighbors(_ left: Int, _ right: Int) -> Bool {
        let rowA = left / Self.width
        let columnA = left % Self.width
        let rowB = right / Self.width
        let columnB = right % Self.width
        return abs(rowA - rowB) <= 1 && abs(columnA - columnB) <= 1
    }

    private mutating func recomputeScore() {
        state.score = state.piles[1].cards.count
    }
}

/// Black Hole starts from an Ace. All in a Row starts from any card. Both build up or down, wrapping.
public struct RankLineGame: SolitaireGame {
    public enum Kind: Sendable {
        case blackHole
        case allInARow

        var piles: Int { self == .blackHole ? 17 : 13 }
        var depth: Int { self == .blackHole ? 3 : 4 }
    }

    public static func metadata(for kind: Kind) -> GameMetadata {
        switch kind {
        case .blackHole:
            GameMetadata(
                id: "black-hole",
                name: "Black Hole",
                category: "Golf type",
                difficulty: .hard,
                rulesSummary: "An Ace starts the foundation. Seventeen piles of three face-up cards surround it. Play a top card one rank higher or lower, of any suit, and a King meets an Ace. Nothing builds on the piles. Clear every card.",
                decks: 1
            )
        case .allInARow:
            GameMetadata(
                id: "all-in-a-row",
                name: "All in a Row",
                category: "Golf type",
                difficulty: .medium,
                rulesSummary: "Thirteen piles of four face-up cards. The first card on the foundation may be any rank. After that, play a top card one rank higher or lower, of any suit, and a King meets an Ace. Clear every card.",
                decks: 1
            )
        }
    }

    public var metadata: GameMetadata { Self.metadata(for: kind) }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public let kind: Kind
    public var presentsStock: Bool { false }

    public init(kind: Kind, dealNumber: Int = 1) {
        self.kind = kind
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(foundations: [0], tableau: Array(1..<(1 + kind.piles)))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = PairingDeal.shuffled(seed: seed)
        var piles = [Pile(id: 0, kind: .foundation, label: "Foundation")]
        if kind == .blackHole, let ace = deck.firstIndex(where: { $0.suit == .diamonds && $0.rank == .ace && $0.copy == 0 }) {
            var card = deck.remove(at: ace)
            card.faceUp = true
            piles[0].cards = [card]
        }
        for index in 0..<kind.piles {
            piles.append(Pile(id: index + 1, kind: .tableau, label: "Pile \(index + 1)"))
        }
        var cursor = 0
        while !deck.isEmpty {
            piles[1 + (cursor % kind.piles)].cards.append(PairingDeal.take(&deck, faceUp: true))
            cursor += 1
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool { false }
    public mutating func performStockDeal() {}

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let foundation = state.piles[0]
        for pile in layout.tableau {
            guard let card = state.piles[pile].top else { continue }
            let legal: Bool
            if let top = foundation.top {
                legal = RulePrimitives.ranksAdjacent(card.rank, top.rank, wrap: true)
            } else {
                legal = true
            }
            guard legal else { continue }
            moves.append(Move(
                action: .transfer(from: pile, to: 0, count: 1),
                label: "Play \(card.displayName)",
                hintScore: 580 + state.piles[pile].cards.count
            ))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        guard case .transfer(let from, let to, _) = move.action else { return }
        guard var card = state.piles[from].cards.popLast() else { return }
        card.faceUp = true
        state.piles[to].cards.append(card)
        recomputeScore()
    }

    public func isWonState() -> Bool {
        state.piles[0].cards.count == 52
    }

    private mutating func recomputeScore() {
        state.score = state.piles[0].cards.count
    }
}

/// Royal Marriage. Remove a card caught between two cards of the same suit or rank.
public struct RoyalMarriageGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "royal-marriage",
        name: "Royal Marriage",
        category: "Pairing type",
        difficulty: .hard,
        rulesSummary: "The Queen of Hearts is dealt first and the King of Hearts last. Deal three cards, then one at a time. Remove a card whose two neighbors match in suit or in rank. Two adjacent cards also leave when the cards just outside them match. Finish with two cards.",
        decks: 1
    )

    public static let pileCount = 52
    public var metadata: GameMetadata { Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int

    public init(dealNumber: Int = 1) {
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(talon: [0], foundations: [1], tableau: Array(2..<(2 + Self.pileCount)))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = PairingDeal.shuffled(seed: seed)
        pinQueenAndKing(&deck)
        var piles = [
            Pile(id: 0, kind: .talon, label: "Stock"),
            Pile(id: 1, kind: .foundation, label: "Discard")
        ]
        for index in 0..<Self.pileCount {
            piles.append(Pile(id: index + 2, kind: .tableau, label: "Place \(index + 1)"))
        }
        for index in 0..<3 {
            piles[2 + index].cards = [PairingDeal.take(&deck, faceUp: true)]
        }
        piles[0].cards = deck.map { card in
            var dealt = card
            dealt.faceUp = false
            return dealt
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        !state.piles[0].cards.isEmpty && occupiedCount < Self.pileCount
    }

    public mutating func performStockDeal() {
        guard canDealStock() else { return }
        let slot = layout.tableau[occupiedCount]
        state.piles[slot].cards = [PairingDeal.take(&state.piles[0].cards, faceUp: true)]
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let count = occupiedCount
        let piles = layout.tableau
        if count >= 3 {
            for index in 1..<(count - 1) where matches(piles[index - 1], piles[index + 1]) {
                let card = state.piles[piles[index]].top!
                moves.append(Move(
                    action: .singleRemove(pile: piles[index]),
                    label: "Discard \(card.displayName)",
                    hintScore: 640
                ))
            }
        }
        if count >= 4 {
            for index in 0..<(count - 3) where matches(piles[index], piles[index + 3]) {
                let left = piles[index + 1]
                let right = piles[index + 2]
                guard let a = state.piles[left].top, let b = state.piles[right].top else { continue }
                moves.append(Move(
                    action: .pairRemove(first: left, second: right),
                    label: "Pair \(a.displayName) with \(b.displayName)",
                    hintScore: 700
                ))
            }
        }
        if canDealStock() {
            moves.append(Move(action: .stockDeal, label: "Deal a card", hintScore: 40))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .singleRemove(let pile):
            discard(pile)
            compact()
            recomputeScore()
        case .pairRemove(let first, let second):
            discard(first)
            discard(second)
            compact()
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        state.piles[1].cards.count == 50 && state.piles[0].cards.isEmpty
    }

    private var occupiedCount: Int {
        layout.tableau.filter { !state.piles[$0].cards.isEmpty }.count
    }

    private func matches(_ left: Int, _ right: Int) -> Bool {
        guard let a = state.piles[left].top, let b = state.piles[right].top else { return false }
        return a.suit == b.suit || a.rank == b.rank
    }

    private mutating func discard(_ pile: Int) {
        guard var card = state.piles[pile].cards.popLast() else { return }
        card.faceUp = true
        state.piles[1].cards.append(card)
    }

    private mutating func compact() {
        var cards: [Card] = []
        for pile in layout.tableau {
            cards.append(contentsOf: state.piles[pile].cards)
            state.piles[pile].cards = []
        }
        for (index, card) in cards.enumerated() {
            state.piles[layout.tableau[index]].cards = [card]
        }
    }

    private func pinQueenAndKing(_ deck: inout [Card]) {
        guard let queenIndex = deck.firstIndex(where: { $0.suit == .hearts && $0.rank == .queen }) else { return }
        let queen = deck.remove(at: queenIndex)
        guard let kingIndex = deck.firstIndex(where: { $0.suit == .hearts && $0.rank == .king }) else {
            deck.append(queen)
            return
        }
        let king = deck.remove(at: kingIndex)
        deck.insert(king, at: 0)
        deck.append(queen)
    }

    private mutating func recomputeScore() {
        state.score = state.piles[1].cards.count
    }
}

enum PairingDeal {
    static func shuffled(seed: UInt64, copies: Int = 1) -> [Card] {
        var deck = Deck.standard(copies: copies)
        var rng = SeededRNG(seed: seed)
        rng.shuffle(&deck)
        return deck
    }

    static func take(_ deck: inout [Card], faceUp: Bool) -> Card {
        var card = deck.removeLast()
        card.faceUp = faceUp
        return card
    }

    static func pyramidShell(reserves: Int) -> [Pile] {
        var piles = [
            Pile(id: PyramidGame.talonIndex, kind: .talon, label: "Stock"),
            Pile(id: PyramidGame.wasteIndex, kind: .waste, label: "Waste"),
            Pile(id: PyramidGame.foundationIndex, kind: .foundation, label: "Discard")
        ]
        for index in 0..<PyramidGame.pyramidCount {
            piles.append(Pile(id: PyramidGame.pyramidStart + index, kind: .tableau, label: "Pyramid \(index + 1)"))
        }
        for index in 0..<reserves {
            piles.append(Pile(id: piles.count, kind: .reserve, label: "Reserve \(index + 1)"))
        }
        return piles
    }

    static func canPickPyramidOrReserve(pile: Int, index: Int, state: GameState, reserves: [Int]) -> Bool {
        guard state.piles.indices.contains(pile) else { return false }
        let cards = state.piles[pile].cards
        guard cards.indices.contains(index), cards[index].faceUp, index == cards.count - 1 else { return false }
        if reserves.contains(pile) { return true }
        return pyramidFree(pile, state: state)
    }

    static func pyramidFree(_ pile: Int, state: GameState) -> Bool {
        guard state.piles.indices.contains(pile), state.piles[pile].top != nil else { return false }
        guard let position = PyramidGame.position(ofPile: pile) else { return false }
        if position.row >= 6 { return true }
        let belowStart = (0...position.row).reduce(0) { $0 + $1 } + position.row + 1
        let covers = [belowStart + position.column, belowStart + position.column + 1]
        return covers.allSatisfy { state.piles[PyramidGame.pyramidStart + $0].cards.isEmpty }
    }

    static func pyramidMoves(free: [Int], state: GameState) -> [Move] {
        var moves: [Move] = []
        for pile in free {
            guard let card = state.piles[pile].top, card.rank == .king else { continue }
            moves.append(Move(
                action: .singleRemove(pile: pile),
                label: "Remove the King of \(card.suit.name)",
                hintScore: HintEngine.safeFoundationScore
            ))
        }
        for leftIndex in free.indices {
            for rightIndex in free.indices where rightIndex > leftIndex {
                let left = free[leftIndex]
                let right = free[rightIndex]
                guard let a = state.piles[left].top, let b = state.piles[right].top else { continue }
                guard RulePrimitives.pyramidPairs(a.rank, b.rank) else { continue }
                moves.append(Move(
                    action: .pairRemove(first: left, second: right),
                    label: "Pair \(a.displayName) with \(b.displayName)",
                    hintScore: 560
                ))
            }
        }
        return moves
    }

    static func performPyramid(_ move: Move, state: inout GameState, foundation: Int) {
        switch move.action {
        case .singleRemove(let pile):
            moveOff(pile, state: &state, foundation: foundation)
        case .pairRemove(let first, let second):
            moveOff(first, state: &state, foundation: foundation)
            moveOff(second, state: &state, foundation: foundation)
        default:
            break
        }
    }

    private static func moveOff(_ pile: Int, state: inout GameState, foundation: Int) {
        guard var card = state.piles[pile].cards.popLast() else { return }
        card.faceUp = true
        state.piles[foundation].cards.append(card)
    }
}

enum PairingFamily {
    static let translations: [String: GameTranslation] = [
        "relaxed-pyramid": GameTranslation(
            name: "Pirâmide Relaxada",
            rules: "A distribuição da Pirâmide. Uma carta fica livre quando nada a cobre. Remova um Rei sozinho, ou duas cartas livres que somem 13, inclusive o descarte e a carta virada do monte. Compre uma carta, em três passagens. A pirâmide precisa ficar vazia. Cartas podem sobrar no monte."
        ),
        "giza": GameTranslation(
            name: "Gizé",
            rules: "Vinte e oito cartas formam uma pirâmide e oito reservas guardam três cartas cada. Uma carta fica livre quando nada a cobre. Remova um Rei sozinho, ou duas cartas livres que somem 13. Não há monte. Retire todas as cartas."
        ),
        "apophis": GameTranslation(
            name: "Apófis",
            rules: "Vinte e oito cartas formam uma pirâmide. Três reservas começam com uma carta, e o monte distribui mais uma carta em cada reserva. Remova um Rei livre, ou duas cartas livres que somem 13. A carta do monte não entra no par. Quando o monte acaba, as reservas podem ser reunidas mais duas vezes, em três passagens. Retire todas as cartas."
        ),
        "elevens": GameTranslation(
            name: "Onzes",
            rules: "Nove cartas. Remova duas que somem 11. Valetes, Damas e Reis vão para três reservas, um de cada valor, e saem juntos quando as três estão cheias. Os espaços vazios são preenchidos pelo monte na hora. Esvazie o baralho."
        ),
        "tens": GameTranslation(
            name: "Dezenas",
            rules: "Treze cartas. Remova duas que somem 10. Dez, Valete, Dama e Rei ocupam quatro reservas, e as quatro precisam ser do mesmo valor antes de saírem juntas. Os espaços só são preenchidos quando todas as reservas estão vazias. Esvazie o baralho."
        ),
        "fourteen": GameTranslation(
            name: "Catorze",
            rules: "Doze pilhas, as quatro primeiras com cinco cartas e as demais com quatro, todas viradas para cima. Remova duas cartas de cima que somem 14, inclusive um Rei e um Ás. Sem monte. Retire todas as cartas."
        ),
        "monte-carlo": GameTranslation(
            name: "Monte Carlo",
            rules: "Vinte e cinco pilhas de duas cartas. Remova duas cartas de cima que se toquem e tenham o mesmo valor, inclusive na diagonal. O monte fecha os buracos e preenche as pilhas vazias. Esvazie o baralho."
        ),
        "black-hole": GameTranslation(
            name: "Buraco Negro",
            rules: "Um Ás abre a fundação. Dezessete pilhas de três cartas viradas para cima ficam ao redor. Jogue a carta de cima um valor acima ou abaixo, de qualquer naipe, e o Rei encontra o Ás. Nada se monta nas pilhas. Retire todas as cartas."
        ),
        "all-in-a-row": GameTranslation(
            name: "Todas em uma Fila",
            rules: "Treze pilhas de quatro cartas viradas para cima. A primeira carta da fundação pode ser de qualquer valor. Depois, jogue a carta de cima um valor acima ou abaixo, de qualquer naipe, e o Rei encontra o Ás. Retire todas as cartas."
        ),
        "royal-marriage": GameTranslation(
            name: "Casamento Real",
            rules: "A Dama de Copas é a primeira carta e o Rei de Copas é a última. Distribua três cartas e depois uma de cada vez. Remova uma carta cujas vizinhas coincidam em naipe ou em valor. Duas cartas vizinhas também saem quando as cartas imediatamente de fora coincidem. Termine com duas cartas."
        ),
        "relaxed-golf": GameTranslation(
            name: "Golfe Relaxado",
            rules: "Golfe, e o Rei encontra o Ás. Sete colunas de cinco cartas viradas para cima. Jogue a carta de cima um valor acima ou abaixo sobre o descarte, de qualquer naipe. Compre uma carta. Sem nova distribuição. Esvazie as colunas."
        ),
        "dead-king-golf": GameTranslation(
            name: "Golfe do Rei Morto",
            rules: "Golfe, mas um Rei nunca joga e nada joga sobre um Rei. Sete colunas de cinco cartas viradas para cima. As outras cartas jogam um valor acima ou abaixo sobre o descarte. Compre uma carta. Sem nova distribuição. Esvazie as colunas."
        ),
        "double-golf": GameTranslation(
            name: "Golfe Duplo",
            rules: "Dois baralhos. Nove colunas de sete cartas viradas para cima. Jogue a carta de cima um valor acima ou abaixo sobre o descarte. O Rei não encontra o Ás. Compre uma carta. Sem nova distribuição. Esvazie as colunas."
        ),
        "tripeaks-open": GameTranslation(
            name: "TriPeaks Aberto",
            rules: "TriPeaks com todas as cartas viradas para cima. Três picos ficam sobre uma fileira de dez. Uma carta joga quando as duas que a cobrem saíram, um valor acima ou abaixo do descarte, e o Rei encontra o Ás. Compre uma carta. Sem nova distribuição. Esvazie os picos."
        ),
        "relaxed-accordion": GameTranslation(
            name: "Acordeão Relaxado",
            rules: "Acordeão, e uma carta pode andar uma ou três posições para a esquerda ou para a direita sobre o mesmo naipe ou o mesmo valor. A carta coberta sai e o espaço se fecha. Distribua uma carta de cada vez. Termine com uma única carta."
        ),
        "23-skidoo": GameTranslation(
            name: "23 Skidoo",
            rules: "Distribua três cartas e depois uma de cada vez. Mova uma carta duas ou três posições para a esquerda sobre o mesmo naipe ou o mesmo valor. A carta coberta sai e o espaço se fecha. Termine com duas cartas."
        ),
        "accordion-2": GameTranslation(
            name: "Acordeão (2 Baralhos)",
            rules: "Acordeão com dois baralhos. Distribua três cartas e depois uma de cada vez. Mova uma carta uma ou três posições para a esquerda sobre o mesmo naipe ou o mesmo valor. A carta coberta sai. Termine com uma única carta."
        )
    ]
}
