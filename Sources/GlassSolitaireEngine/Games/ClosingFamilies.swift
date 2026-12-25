import Foundation

/// Grandfather's Clock. Twelve foundations already show the clock cards. Eight columns build down by rank.
public struct GrandfathersClockGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "grandfathers-clock",
        name: "Grandfather's Clock",
        category: "Clock type",
        difficulty: .medium,
        rulesSummary: "The clock starts with twelve cards: Two of Spades through King of Diamonds, in suit, around the face. Eight columns of five build down by rank, of any suit. An empty column takes any card. Each clock pile builds up in suit until the next hour. No stock.",
        decks: 1
    )

    public var metadata: GameMetadata { Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public var presentsStock: Bool { false }

    private static let clockSuits: [Suit] = [.spades, .hearts, .clubs, .diamonds]

    public init(dealNumber: Int = 1) {
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(foundations: Array(8..<20), tableau: Array(0..<8))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = ClassicCards.shuffled(seed: seed)
        var piles = (0..<8).map { Pile(id: $0, kind: .tableau, label: "Column \($0 + 1)") }
        for index in 0..<12 {
            let suit = Self.clockSuits[index % 4]
            let rank = Rank(rawValue: index + 2) ?? .king
            let card = ClassicCards.pull(&deck) { $0.suit == suit && $0.rank == rank && $0.copy == 0 }
            piles.append(Pile(
                id: 8 + index,
                kind: .foundation,
                cards: card.map { [ClassicCards.faceUp($0)] } ?? [],
                label: "Clock \(index + 1)",
                suit: suit
            ))
        }
        for _ in 0..<5 {
            for column in 0..<8 where !deck.isEmpty {
                piles[column].cards.append(ClassicCards.take(&deck, faceUp: true))
            }
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool { false }
    public mutating func performStockDeal() {}

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        for source in layout.tableau {
            guard let card = state.piles[source].top else { continue }
            for foundation in layout.foundations where clockAccepts(card, pile: foundation) {
                moves.append(Move(
                    action: .transfer(from: source, to: foundation, count: 1),
                    label: "Build \(card.displayName)",
                    hintScore: 760
                ))
            }
            for row in layout.tableau where row != source && rowAccepts(card, pile: row) {
                moves.append(Move(
                    action: .transfer(from: source, to: row, count: 1),
                    label: "Play \(card.displayName)",
                    hintScore: 400
                ))
            }
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        guard case .transfer(let from, let to, _) = move.action, let card = state.piles[from].cards.popLast() else { return }
        state.piles[to].cards.append(ClassicCards.faceUp(card))
        recomputeScore()
    }

    public func isWonState() -> Bool {
        layout.tableau.allSatisfy { state.piles[$0].cards.isEmpty }
    }

    private func clockAccepts(_ card: Card, pile: Int) -> Bool {
        let foundation = state.piles[pile]
        guard foundation.cards.count < 13, let top = foundation.top else { return false }
        return card.suit == top.suit && top.rank.successor(wrap: true) == card.rank
    }

    private func rowAccepts(_ card: Card, pile: Int) -> Bool {
        guard let top = state.piles[pile].top else { return true }
        return top.rank.predecessor(wrap: false) == card.rank
    }

    private mutating func recomputeScore() {
        state.score = layout.foundations.reduce(0) { $0 + state.piles[$1].cards.count }
    }
}

/// Clock and Relaxed Clock. Turn the center card, then follow its rank around the dial.
public struct ClockPatienceGame: SolitaireGame {
    public enum Kind: Sendable {
        case classic
        case relaxed

        var draws: Int { self == .relaxed ? 1 : 0 }
        var id: String { self == .relaxed ? "relaxed-clock" : "clock" }
    }

    public static func metadata(for kind: Kind) -> GameMetadata {
        switch kind {
        case .classic:
            GameMetadata(
                id: kind.id,
                name: "Clock",
                category: "Clock type",
                difficulty: .easy,
                rulesSummary: "Thirteen piles of four face-down cards. The center pile is the Kings. Turn its top card and place that card under the pile of the same rank, then turn the new top. Finish when every card is face up.",
                decks: 1
            )
        case .relaxed:
            GameMetadata(
                id: kind.id,
                name: "Relaxed Clock",
                category: "Clock type",
                difficulty: .easy,
                rulesSummary: "Clock. When the center shows a King and the dial has stopped, you may turn one face-down pile and follow that card.",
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
        LayoutMap(tableau: Array(0..<13))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = ClassicCards.shuffled(seed: seed)
        var piles: [Pile] = []
        for index in 0..<13 {
            var cards: [Card] = []
            for _ in 0..<4 {
                cards.append(ClassicCards.take(&deck, faceUp: false))
            }
            piles.append(Pile(id: index, kind: .tableau, cards: cards, label: index == 12 ? "Kings" : "Pile \(index + 1)"))
        }
        if let top = piles[12].cards.indices.last {
            piles[12].cards[top].faceUp = true
        }
        // `round` is the pile whose top card is waiting to be followed. The pass
        // counter stays hidden because maxRounds is 1. `sequence` is the extra
        // turn granted by Relaxed Clock.
        state = GameState(
            piles: piles,
            seed: seed,
            dealNumber: number,
            round: 12,
            maxRounds: 1,
            sequence: kind.draws
        )
        recomputeScore()
    }

    public func canDealStock() -> Bool { false }
    public mutating func performStockDeal() {}

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        if let move = follow(from: state.round, extra: false) {
            moves.append(move)
        }
        if moves.isEmpty, state.sequence > 0, state.piles[12].top?.rank == .king, state.piles[12].top?.faceUp == true {
            for pile in layout.tableau {
                if let move = follow(from: pile, extra: true) {
                    moves.append(move)
                }
            }
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        guard case .transfer(let from, let to, _) = move.action else { return }
        let extra = state.piles[from].top?.faceUp == false
        guard var card = state.piles[from].cards.popLast() else { return }
        card.faceUp = true
        state.piles[to].cards.insert(card, at: 0)
        let covered = state.piles[to].top?.faceUp == false
        revealTop(to)
        if extra {
            state.sequence = max(0, state.sequence - 1)
        }
        state.round = covered ? to : -1
        recomputeScore()
    }

    public func isWonState() -> Bool {
        let cards = state.piles.flatMap(\.cards)
        return cards.count == 52 && cards.allSatisfy { $0.faceUp }
    }

    private func follow(from source: Int, extra: Bool) -> Move? {
        guard layout.tableau.contains(source), let card = state.piles[source].top else { return nil }
        if extra {
            guard !card.faceUp else { return nil }
        } else if !card.faceUp {
            return nil
        }
        let destination = card.rank.rawValue - 1
        if destination == source && !state.piles[source].cards.contains(where: { !$0.faceUp }) {
            return nil
        }
        return Move(
            action: .transfer(from: source, to: destination, count: 1),
            label: extra ? "Turn and follow \(card.displayName)" : "Follow \(card.displayName)",
            hintScore: extra ? 300 : 640
        )
    }

    private mutating func revealTop(_ pile: Int) {
        guard let top = state.piles[pile].cards.indices.last, !state.piles[pile].cards[top].faceUp else { return }
        state.piles[pile].cards[top].faceUp = true
    }

    private mutating func recomputeScore() {
        state.score = state.piles.reduce(0) { $0 + $1.cards.filter(\.faceUp).count }
    }
}

/// Sultan and Sultan +. Two decks. The King of Hearts in the center does not build.
public struct SultanGame: SolitaireGame {
    public enum Kind: Sendable {
        case sultan
        case plus

        var reserves: Int { self == .plus ? 8 : 6 }
        var id: String { self == .plus ? "sultan-plus" : "sultan" }
    }

    public static func metadata(for kind: Kind) -> GameMetadata {
        switch kind {
        case .sultan:
            GameMetadata(
                id: kind.id,
                name: "Sultan",
                category: "Sultan type",
                difficulty: .medium,
                rulesSummary: "Two decks. The Kings and the Ace of Hearts start the foundations. The King of Hearts in the center stays where it is. The other piles build up in suit and wrap from King to Ace. Six reserves hold one card. Draw one card. The waste may be turned twice.",
                decks: 2
            )
        case .plus:
            GameMetadata(
                id: kind.id,
                name: "Sultan +",
                category: "Sultan type",
                difficulty: .medium,
                rulesSummary: "Sultan with eight reserves instead of six. The center King of Hearts does not build. Draw one card. The waste may be turned twice.",
                decks: 2
            )
        }
    }

    public var metadata: GameMetadata { Self.metadata(for: kind) }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public let kind: Kind

    private static let foundationMax = [13, 13, 13, 13, 1, 13, 13, 13, 12]

    public init(kind: Kind, dealNumber: Int = 1) {
        self.kind = kind
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        let reserveStart = 11
        return LayoutMap(
            talon: [0],
            waste: [1],
            foundations: Array(2..<11),
            reserves: Array(reserveStart..<(reserveStart + kind.reserves))
        )
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = ClassicCards.shuffled(copies: 2, seed: seed)
        func king(_ suit: Suit) -> Card {
            ClassicCards.faceUp(ClassicCards.pull(&deck) { $0.rank == .king && $0.suit == suit } ?? deck.removeLast())
        }
        let heartsAce = ClassicCards.faceUp(
            ClassicCards.pull(&deck) { $0.rank == .ace && $0.suit == .hearts && $0.copy == 0 } ?? deck.removeLast()
        )
        let bases = [
            king(.clubs), king(.clubs), king(.spades), king(.spades),
            king(.hearts), king(.hearts), king(.diamonds), king(.diamonds), heartsAce
        ]
        var piles = [
            Pile(id: 0, kind: .talon, label: "Stock"),
            Pile(id: 1, kind: .waste, label: "Waste")
        ]
        for (index, card) in bases.enumerated() {
            piles.append(Pile(id: 2 + index, kind: .foundation, cards: [card], label: index == 4 ? "Sultan" : "Foundation \(index + 1)", suit: card.suit))
        }
        for index in 0..<kind.reserves {
            piles.append(Pile(
                id: piles.count,
                kind: .reserve,
                cards: [ClassicCards.take(&deck, faceUp: true)],
                label: "Reserve \(index + 1)"
            ))
        }
        piles[1].cards = [ClassicCards.take(&deck, faceUp: true)]
        piles[0].cards = ClassicCards.bury(deck)
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 3)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        StockCycling.canDraw(
            talonCount: state.piles[0].cards.count,
            wasteCount: state.piles[1].cards.count,
            round: state.round,
            maxRounds: state.maxRounds
        )
    }

    public mutating func performStockDeal() {
        StockCycling.draw(state: &state, talon: 0, waste: 1, count: 1, keepTalonTopFaceUp: false)
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let sources = layout.reserves + layout.waste
        for source in sources {
            guard let card = state.piles[source].top else { continue }
            for (offset, foundation) in layout.foundations.enumerated() where builds(card, on: foundation, limit: Self.foundationMax[offset]) {
                moves.append(Move(
                    action: .transfer(from: source, to: foundation, count: 1),
                    label: "Build \(card.displayName)",
                    hintScore: 740
                ))
            }
            for reserve in layout.reserves where reserve != source && state.piles[reserve].cards.isEmpty {
                moves.append(Move(
                    action: .transfer(from: source, to: reserve, count: 1),
                    label: "Park \(card.displayName)",
                    hintScore: source == layout.waste.first ? 220 : 30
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
        case .transfer(let from, let to, _):
            guard let card = state.piles[from].cards.popLast() else { return }
            state.piles[to].cards.append(ClassicCards.faceUp(card))
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        zip(layout.foundations, Self.foundationMax).allSatisfy { pile, limit in
            state.piles[pile].cards.count == limit
        }
    }

    private func builds(_ card: Card, on pile: Int, limit: Int) -> Bool {
        let foundation = state.piles[pile]
        guard foundation.cards.count < limit, let top = foundation.top else { return false }
        return card.suit == top.suit && top.rank.successor(wrap: true) == card.rank
    }

    private mutating func recomputeScore() {
        state.score = layout.foundations.reduce(0) { $0 + state.piles[$1].cards.count }
    }
}

/// Osmium, Osmium II, Osmosis, and Peek. Later foundations may use only ranks the previous pile has shown.
public struct OsmosisGame: SolitaireGame {
    public enum Kind: Sendable {
        case osmium
        case osmiumII
        case osmosis
        case peek

        var faceUpRows: Bool { self == .osmiumII || self == .peek }
        var chained: Bool { self == .osmosis || self == .peek }
        var draw: Int { chained ? 3 : 1 }
        var id: String {
            switch self {
            case .osmium: "osmium"
            case .osmiumII: "osmium-2"
            case .osmosis: "osmosis"
            case .peek: "peek"
            }
        }
    }

    public static func metadata(for kind: Kind) -> GameMetadata {
        switch kind {
        case .osmium:
            GameMetadata(
                id: kind.id,
                name: "Osmium",
                category: "Osmosis type",
                difficulty: .medium,
                rulesSummary: "The first card of the stock starts the foundation of its suit. Four rows of four follow, three face down and one face up. A foundation builds in suit. A shorter foundation must copy the rank of the longest foundation at that depth. Draw one card. The waste may be turned without limit.",
                decks: 1
            )
        case .osmiumII:
            GameMetadata(
                id: kind.id,
                name: "Osmium II",
                category: "Osmosis type",
                difficulty: .medium,
                rulesSummary: "Osmium with every row card face up. Foundations still copy the ranks of the longest pile. Draw one card. Unlimited redeals.",
                decks: 1
            )
        case .osmosis:
            GameMetadata(
                id: kind.id,
                name: "Osmosis",
                category: "Osmosis type",
                difficulty: .medium,
                rulesSummary: "Four rows of four, three face down. The first foundation takes the next card and then any rank of that suit. Each later foundation starts with the first rank of the foundation before it, and afterwards accepts only ranks that foundation already shows. Draw three cards. Unlimited redeals.",
                decks: 1
            )
        case .peek:
            GameMetadata(
                id: kind.id,
                name: "Peek",
                category: "Osmosis type",
                difficulty: .medium,
                rulesSummary: "Osmosis with every row card face up. Draw three cards. Unlimited redeals.",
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
        LayoutMap(talon: [0], waste: [1], foundations: Array(2..<6), tableau: Array(6..<10))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = ClassicCards.shuffled(seed: seed)
        var piles = [
            Pile(id: 0, kind: .talon, label: "Stock"),
            Pile(id: 1, kind: .waste, label: "Waste")
        ]
        for index in 0..<4 {
            let suit: Suit? = kind.chained ? nil : Suit(rawValue: index)
            piles.append(Pile(id: 2 + index, kind: .foundation, label: "Foundation \(index + 1)", suit: suit))
        }
        for index in 0..<4 {
            piles.append(Pile(id: 6 + index, kind: .tableau, label: "Row \(index + 1)"))
        }
        if !kind.chained, let base = deck.popLast() {
            let suitIndex = base.suit.rawValue
            piles[2 + suitIndex].cards = [ClassicCards.faceUp(base)]
        }
        for round in 0..<4 {
            let faceUp = kind.faceUpRows || round == 3
            for row in 6..<10 {
                piles[row].cards.append(ClassicCards.take(&deck, faceUp: faceUp))
            }
        }
        if kind.chained, !deck.isEmpty {
            piles[2].cards = [ClassicCards.take(&deck, faceUp: true)]
        }
        for _ in 0..<kind.draw where !deck.isEmpty {
            piles[1].cards.append(ClassicCards.take(&deck, faceUp: true))
        }
        piles[0].cards = ClassicCards.bury(deck)
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: -1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        StockCycling.canDraw(talonCount: state.piles[0].cards.count, wasteCount: state.piles[1].cards.count, round: state.round, maxRounds: -1)
    }

    public mutating func performStockDeal() {
        StockCycling.draw(state: &state, talon: 0, waste: 1, count: kind.draw, keepTalonTopFaceUp: false)
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let sources = layout.tableau + layout.waste
        for source in sources {
            guard let card = state.piles[source].top, card.faceUp else { continue }
            for foundation in layout.foundations where accepts(card, on: foundation) {
                moves.append(Move(
                    action: .transfer(from: source, to: foundation, count: 1),
                    label: "Build \(card.displayName)",
                    hintScore: 700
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
        case .transfer(let from, let to, _):
            guard let card = state.piles[from].cards.popLast() else { return }
            state.piles[to].cards.append(ClassicCards.faceUp(card))
            if layout.tableau.contains(from), let top = state.piles[from].cards.indices.last {
                state.piles[from].cards[top].faceUp = true
            }
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        layout.foundations.allSatisfy { state.piles[$0].cards.count == 13 }
    }

    private func accepts(_ card: Card, on pile: Int) -> Bool {
        kind.chained ? chainedAccepts(card, on: pile) : depthAccepts(card, on: pile)
    }

    private func depthAccepts(_ card: Card, on pile: Int) -> Bool {
        let foundation = state.piles[pile]
        guard foundation.cards.count < 13, let suit = foundation.suit, card.suit == suit else { return false }
        let fullest = fullestFoundation()
        if foundation.cards.count < state.piles[fullest].cards.count {
            return card.rank == state.piles[fullest].cards[foundation.cards.count].rank
        }
        return true
    }

    private func chainedAccepts(_ card: Card, on pile: Int) -> Bool {
        guard let index = layout.foundations.firstIndex(of: pile) else { return false }
        let foundation = state.piles[pile]
        guard foundation.cards.count < 13 else { return false }
        if index == 0 {
            guard let first = foundation.cards.first else { return true }
            return card.suit == first.suit
        }
        let below = state.piles[layout.foundations[index - 1]]
        guard let opening = below.cards.first else { return false }
        if foundation.cards.isEmpty {
            return card.rank == opening.rank
        }
        return card.suit == foundation.cards[0].suit && below.cards.contains { $0.rank == card.rank }
    }

    private func fullestFoundation() -> Int {
        layout.foundations.max { state.piles[$0].cards.count < state.piles[$1].cards.count } ?? layout.foundations[0]
    }

    private mutating func recomputeScore() {
        state.score = layout.foundations.reduce(0) { $0 + state.piles[$1].cards.count }
    }
}

/// Carpet. Twenty single cards, and foundations that already hold the Aces.
public struct CarpetGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "carpet",
        name: "Carpet",
        category: "Carpet type",
        difficulty: .easy,
        rulesSummary: "The Aces start the foundations. Twenty cards fill the carpet. An empty place takes one card from the waste or from another place. Foundations build up in suit. Draw one card. No redeal.",
        decks: 1
    )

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
        LayoutMap(talon: [0], waste: [1], foundations: Array(2..<6), tableau: Array(6..<26))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = ClassicCards.shuffled(seed: seed)
        var piles = [
            Pile(id: 0, kind: .talon, label: "Stock"),
            Pile(id: 1, kind: .waste, label: "Waste")
        ]
        for (index, suit) in Suit.allCases.enumerated() {
            let ace = ClassicCards.pull(&deck) { $0.rank == .ace && $0.suit == suit }
            piles.append(Pile(
                id: 2 + index,
                kind: .foundation,
                cards: ace.map { [ClassicCards.faceUp($0)] } ?? [],
                label: "Foundation \(index + 1)",
                suit: suit
            ))
        }
        for index in 0..<20 {
            piles.append(Pile(id: 6 + index, kind: .tableau, cards: [ClassicCards.take(&deck, faceUp: true)], label: "Place \(index + 1)"))
        }
        piles[1].cards = [ClassicCards.take(&deck, faceUp: true)]
        piles[0].cards = ClassicCards.bury(deck)
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        !state.piles[0].cards.isEmpty
    }

    public mutating func performStockDeal() {
        guard canDealStock() else { return }
        state.piles[1].cards.append(ClassicCards.take(&state.piles[0].cards, faceUp: true))
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let sources = layout.tableau + layout.waste
        for source in sources {
            guard let card = state.piles[source].top else { continue }
            for foundation in layout.foundations where builds(card, on: foundation) {
                moves.append(Move(
                    action: .transfer(from: source, to: foundation, count: 1),
                    label: "Build \(card.displayName)",
                    hintScore: 740
                ))
            }
            if source != layout.waste.first {
                for cell in layout.tableau where cell != source && state.piles[cell].cards.isEmpty {
                    moves.append(Move(
                        action: .transfer(from: source, to: cell, count: 1),
                        label: "Move \(card.displayName)",
                        hintScore: 180
                    ))
                }
            } else {
                for cell in layout.tableau where state.piles[cell].cards.isEmpty {
                    moves.append(Move(
                        action: .transfer(from: source, to: cell, count: 1),
                        label: "Fill with \(card.displayName)",
                        hintScore: 240
                    ))
                }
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
        case .transfer(let from, let to, _):
            guard let card = state.piles[from].cards.popLast() else { return }
            state.piles[to].cards.append(ClassicCards.faceUp(card))
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        layout.foundations.allSatisfy { state.piles[$0].cards.count == 13 }
    }

    private func builds(_ card: Card, on pile: Int) -> Bool {
        let foundation = state.piles[pile]
        guard foundation.cards.count < 13, let top = foundation.top else { return false }
        return card.suit == top.suit && top.rank.successor(wrap: false) == card.rank
    }

    private mutating func recomputeScore() {
        state.score = layout.foundations.reduce(0) { $0 + state.piles[$1].cards.count }
    }
}

extension GrandfathersClockGame {
    static var translations: [String: GameTranslation] {
        [
            "grandfathers-clock": GameTranslation(
                name: "Relógio do Avô",
                rules: "O relógio começa com doze cartas, do Dois de Espadas ao Rei de Ouros, por naipe. Oito colunas de cinco descem por valor, de qualquer naipe. Uma coluna vazia recebe qualquer carta. Cada pilha do relógio sobe por naipe até a hora seguinte. Não há monte."
            )
        ]
    }
}

extension ClockPatienceGame {
    static var translations: [String: GameTranslation] {
        [
            "clock": GameTranslation(
                name: "Relógio",
                rules: "Treze pilhas de quatro cartas viradas para baixo. A pilha do centro é a dos Reis. Vire a carta de cima e coloque-a sob a pilha do mesmo valor, depois vire a nova carta de cima. Termine quando todas as cartas estiverem viradas para cima."
            ),
            "relaxed-clock": GameTranslation(
                name: "Relógio Relaxado",
                rules: "Relógio. Quando o centro mostra um Rei e o jogo parou, você pode virar uma pilha ainda coberta e seguir essa carta."
            )
        ]
    }
}

extension SultanGame {
    static var translations: [String: GameTranslation] {
        [
            "sultan": GameTranslation(
                name: "Sultão",
                rules: "Dois baralhos. Os Reis e o Ás de Copas começam as fundações. O Rei de Copas do centro permanece no lugar. As outras pilhas sobem por naipe e o Rei continua no Ás. Seis reservas guardam uma carta. Compre uma carta. O descarte pode ser virado duas vezes."
            ),
            "sultan-plus": GameTranslation(
                name: "Sultão +",
                rules: "Sultão com oito reservas em vez de seis. O Rei de Copas do centro não monta. Compre uma carta. O descarte pode ser virado duas vezes."
            )
        ]
    }
}

extension OsmosisGame {
    static var translations: [String: GameTranslation] {
        [
            "osmium": GameTranslation(
                name: "Ósmio",
                rules: "A primeira carta do monte começa a fundação do seu naipe. Quatro fileiras de quatro vêm em seguida, três viradas para baixo e uma para cima. Uma fundação monta por naipe. Uma fundação mais curta precisa copiar o valor da fundação mais longa naquela posição. Compre uma carta. O descarte pode ser virado sem limite."
            ),
            "osmium-2": GameTranslation(
                name: "Ósmio II",
                rules: "Ósmio com todas as cartas das fileiras viradas para cima. As fundações ainda copiam os valores da pilha mais longa. Compre uma carta. Novas distribuições sem limite."
            ),
            "osmosis": GameTranslation(
                name: "Osmose",
                rules: "Quatro fileiras de quatro, três viradas para baixo. A primeira fundação recebe a carta seguinte e depois qualquer valor daquele naipe. Cada fundação seguinte começa com o primeiro valor da anterior e, depois, só aceita valores que essa fundação já mostra. Compre três cartas. Novas distribuições sem limite."
            ),
            "peek": GameTranslation(
                name: "Espiadinha",
                rules: "Osmose com todas as cartas das fileiras viradas para cima. Compre três cartas. Novas distribuições sem limite."
            )
        ]
    }
}

extension CarpetGame {
    static var translations: [String: GameTranslation] {
        [
            "carpet": GameTranslation(
                name: "Tapete",
                rules: "Os Ases começam as fundações. Vinte cartas enchem o tapete. Um lugar vazio recebe uma carta do descarte ou de outro lugar. As fundações sobem por naipe. Compre uma carta. Sem nova distribuição."
            )
        ]
    }
}
