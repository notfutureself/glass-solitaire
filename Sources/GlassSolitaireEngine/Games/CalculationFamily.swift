import Foundation

/// Shared deck helpers for the classic one-deck and two-deck patience games.
enum ClassicCards {
    static func shuffled(copies: Int = 1, seed: UInt64) -> [Card] {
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

    static func bury(_ cards: [Card]) -> [Card] {
        cards.map { card in
            var dealt = card
            dealt.faceUp = false
            return dealt
        }
    }

    static func pull(_ deck: inout [Card], match: (Card) -> Bool) -> Card? {
        guard let index = deck.firstIndex(where: match) else { return nil }
        return deck.remove(at: index)
    }

    static func faceUp(_ card: Card) -> Card {
        var dealt = card
        dealt.faceUp = true
        return dealt
    }
}

/// Calculation, Hopscotch, Imaginary Thirteen, Numerica (Sir Tommy), Lady Betty, and Numerica with two decks.
/// The tableau piles accept a single waste card and do not build on each other.
public struct HoldingPileGame: SolitaireGame {
    public enum Kind: Sendable {
        case calculation
        case hopscotch
        case imaginaryThirteen
        case numerica
        case ladyBetty
        case numericaTwo

        var decks: Int {
            switch self {
            case .imaginaryThirteen, .numericaTwo: 2
            default: 1
            }
        }

        var foundationCount: Int { decks * 4 }

        var rowCount: Int {
            switch self {
            case .ladyBetty, .numericaTwo: 6
            default: 4
            }
        }

        var interval: Bool {
            switch self {
            case .calculation, .hopscotch, .imaginaryThirteen: true
            default: false
            }
        }

        var clubsBases: Bool { self == .hopscotch }
        var suitFoundations: Bool { self == .ladyBetty }

        var id: String {
            switch self {
            case .calculation: "calculation"
            case .hopscotch: "hopscotch"
            case .imaginaryThirteen: "imaginary-thirteen"
            case .numerica: "numerica"
            case .ladyBetty: "lady-betty"
            case .numericaTwo: "numerica-2"
            }
        }

        var category: String { interval ? "Calculation type" : "Numerica type" }
    }

    public static func metadata(for kind: Kind) -> GameMetadata {
        switch kind {
        case .calculation:
            GameMetadata(
                id: kind.id,
                name: "Calculation",
                category: kind.category,
                difficulty: .hard,
                rulesSummary: "Foundations start with an Ace, a Two, a Three, and a Four. They build up by any suit, one, two, three, and four ranks at a time, wrapping from King back into the sequence. Four holding piles take one waste card each and do not build. The waste holds one card. No redeal.",
                decks: 1
            )
        case .hopscotch:
            GameMetadata(
                id: kind.id,
                name: "Hopscotch",
                category: kind.category,
                difficulty: .hard,
                rulesSummary: "Calculation, except the Ace, Two, Three, and Four of Clubs start the foundations. Build up by any suit in steps of one, two, three, and four. Four holding piles take one waste card. The waste holds one card. No redeal.",
                decks: 1
            )
        case .imaginaryThirteen:
            GameMetadata(
                id: kind.id,
                name: "Imaginary Thirteen",
                category: kind.category,
                difficulty: .hard,
                rulesSummary: "Two decks. Eight foundations start with an Ace through an Eight and build up by any suit in steps of one through eight, wrapping through the King. Four holding piles take one waste card. The waste holds one card. No redeal.",
                decks: 2
            )
        case .numerica:
            GameMetadata(
                id: kind.id,
                name: "Numerica",
                category: kind.category,
                difficulty: .hard,
                rulesSummary: "Sir Tommy. Four foundations build up from the Ace by any suit, with no wrapping. Four holding piles take one waste card and do not build. The waste holds one card. No redeal. Build every card onto the foundations.",
                decks: 1
            )
        case .ladyBetty:
            GameMetadata(
                id: kind.id,
                name: "Lady Betty",
                category: kind.category,
                difficulty: .medium,
                rulesSummary: "Numerica with six holding piles. Foundations build up in suit from the Ace. A holding pile takes one waste card and does not build. The waste holds one card. No redeal.",
                decks: 1
            )
        case .numericaTwo:
            GameMetadata(
                id: kind.id,
                name: "Numerica (2 Decks)",
                category: kind.category,
                difficulty: .hard,
                rulesSummary: "Two decks. Eight foundations build up from the Ace by any suit. Six holding piles take one waste card and do not build. The waste holds one card. No redeal.",
                decks: 2
            )
        }
    }

    public var metadata: GameMetadata { Self.metadata(for: kind) }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public let kind: Kind

    public static let talonIndex = 0
    public static let wasteIndex = 1

    public init(kind: Kind, dealNumber: Int = 1) {
        self.kind = kind
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        let foundations = Array(2..<(2 + kind.foundationCount))
        let rows = Array((2 + kind.foundationCount)..<(2 + kind.foundationCount + kind.rowCount))
        return LayoutMap(talon: [Self.talonIndex], waste: [Self.wasteIndex], foundations: foundations, tableau: rows)
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = ClassicCards.shuffled(copies: kind.decks, seed: seed)
        var piles = [
            Pile(id: Self.talonIndex, kind: .talon, label: "Stock"),
            Pile(id: Self.wasteIndex, kind: .waste, label: "Waste")
        ]
        for index in 0..<kind.foundationCount {
            let suit = kind.suitFoundations ? Suit(rawValue: index) : nil
            var cards: [Card] = []
            if kind.interval, let rank = Rank(rawValue: index + 1) {
                let base = ClassicCards.pull(&deck) { card in
                    card.rank == rank && (!kind.clubsBases || card.suit == .clubs)
                }
                if let base {
                    cards = [ClassicCards.faceUp(base)]
                }
            }
            piles.append(Pile(
                id: piles.count,
                kind: .foundation,
                cards: cards,
                label: "Foundation \(index + 1)",
                suit: suit
            ))
        }
        for index in 0..<kind.rowCount {
            piles.append(Pile(id: piles.count, kind: .tableau, label: "Pile \(index + 1)"))
        }
        piles[Self.wasteIndex].cards = [ClassicCards.take(&deck, faceUp: true)]
        piles[Self.talonIndex].cards = ClassicCards.bury(deck)
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        state.piles[Self.wasteIndex].cards.isEmpty && !state.piles[Self.talonIndex].cards.isEmpty
    }

    public mutating func performStockDeal() {
        guard canDealStock() else { return }
        state.piles[Self.wasteIndex].cards = [ClassicCards.take(&state.piles[Self.talonIndex].cards, faceUp: true)]
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let waste = Self.wasteIndex
        if let card = state.piles[waste].top {
            appendFoundationMoves(from: waste, card: card, into: &moves, score: 780)
            for row in layout.tableau {
                moves.append(Move(
                    action: .transfer(from: waste, to: row, count: 1),
                    label: "Hold \(card.displayName)",
                    hintScore: 180
                ))
            }
        }
        for row in layout.tableau {
            guard let card = state.piles[row].top else { continue }
            appendFoundationMoves(from: row, card: card, into: &moves, score: 720)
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
        case .transfer(let from, let to, let count):
            let moved = state.piles[from].cards.suffix(count).map(ClassicCards.faceUp)
            state.piles[from].cards.removeLast(count)
            state.piles[to].cards.append(contentsOf: moved)
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        layout.foundations.allSatisfy { state.piles[$0].cards.count == 13 }
    }

    private func appendFoundationMoves(from source: Int, card: Card, into moves: inout [Move], score: Int) {
        for foundation in layout.foundations where accepts(card, on: state.piles[foundation]) {
            moves.append(Move(
                action: .transfer(from: source, to: foundation, count: 1),
                label: "Build \(card.displayName)",
                hintScore: score
            ))
        }
    }

    private func accepts(_ card: Card, on pile: Pile) -> Bool {
        guard pile.cards.count < 13 else { return false }
        guard let top = pile.top else {
            guard card.rank == .ace else { return false }
            if kind.suitFoundations, let suit = pile.suit, card.suit != suit {
                return false
            }
            return true
        }
        if kind.interval {
            let step = (layout.foundations.firstIndex(of: pile.id) ?? 0) + 1
            let next = ((top.rank.rawValue - 1 + step) % 13) + 1
            return card.rank.rawValue == next
        }
        guard top.rank.successor(wrap: false) == card.rank else { return false }
        if kind.suitFoundations {
            return card.suit == top.suit
        }
        return true
    }

    private mutating func recomputeScore() {
        state.score = layout.foundations.reduce(0) { $0 + state.piles[$1].cards.count }
    }
}

extension HoldingPileGame {
    static var translations: [String: GameTranslation] {
        [
            "calculation": GameTranslation(
                name: "Cálculo",
                rules: "As fundações começam com um Ás, um Dois, um Três e um Quatro. Elas sobem de qualquer naipe, de um, dois, três e quatro em quatro valores, dando a volta depois do Rei. Quatro pilhas guardam uma carta do descarte e não montam entre si. O descarte tem uma carta. Sem nova distribuição."
            ),
            "hopscotch": GameTranslation(
                name: "Amarelinha",
                rules: "Cálculo, mas o Ás, o Dois, o Três e o Quatro de Paus começam as fundações. Monte de qualquer naipe, em passos de um, dois, três e quatro. Quatro pilhas guardam uma carta do descarte. O descarte tem uma carta. Sem nova distribuição."
            ),
            "imaginary-thirteen": GameTranslation(
                name: "Treze Imaginário",
                rules: "Dois baralhos. Oito fundações começam do Ás ao Oito e sobem de qualquer naipe, em passos de um a oito, dando a volta no Rei. Quatro pilhas guardam uma carta do descarte. O descarte tem uma carta. Sem nova distribuição."
            ),
            "numerica": GameTranslation(
                name: "Numerica",
                rules: "Sir Tommy. Quatro fundações sobem a partir do Ás, de qualquer naipe, sem volta. Quatro pilhas guardam uma carta do descarte e não montam entre si. O descarte tem uma carta. Sem nova distribuição. Leve todas as cartas às fundações."
            ),
            "lady-betty": GameTranslation(
                name: "Lady Betty",
                rules: "Numerica com seis pilhas. As fundações sobem por naipe, a partir do Ás. Uma pilha guarda uma carta do descarte e não monta. O descarte tem uma carta. Sem nova distribuição."
            ),
            "numerica-2": GameTranslation(
                name: "Numerica (2 Baralhos)",
                rules: "Dois baralhos. Oito fundações sobem a partir do Ás, de qualquer naipe. Seis pilhas guardam uma carta do descarte e não montam. O descarte tem uma carta. Sem nova distribuição."
            )
        ]
    }
}
