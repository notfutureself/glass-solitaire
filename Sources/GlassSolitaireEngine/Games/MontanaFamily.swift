import Foundation

/// Montana, Spaces, Station, Blue Moon, and Red Moon. A gap takes the next card of the suit.
public struct MontanaGame: SolitaireGame {
    public enum Kind: Sendable {
        case montana
        case spaces
        case station
        case blueMoon
        case redMoon

        var step: Int { self == .blueMoon || self == .redMoon ? 14 : 13 }
        var rowCount: Int { 4 }
        var base: Rank { self == .blueMoon || self == .redMoon ? .ace : .two }
        var removesAces: Bool { self == .montana || self == .spaces || self == .station }
        var cellCount: Int { step * rowCount }

        var id: String {
            switch self {
            case .montana: "montana"
            case .spaces: "spaces"
            case .station: "station"
            case .blueMoon: "blue-moon"
            case .redMoon: "red-moon"
            }
        }
    }

    public static func metadata(for kind: Kind) -> GameMetadata {
        switch kind {
        case .montana:
            GameMetadata(
                id: kind.id,
                name: "Montana",
                category: "Montana type",
                difficulty: .medium,
                rulesSummary: "Gaps. The Aces are removed and leave four spaces in four rows of thirteen. Build Two through King in suit to the right. A space at the start of a row takes a Two. Two redeals gather every card that is out of sequence, leave the space after each sequence, and deal the rest again.",
                decks: 1
            )
        case .spaces:
            GameMetadata(
                id: kind.id,
                name: "Spaces",
                category: "Montana type",
                difficulty: .medium,
                rulesSummary: "Montana. On a redeal, the four spaces are chosen among the cards that are out of sequence instead of sitting immediately after each built run.",
                decks: 1
            )
        case .station:
            GameMetadata(
                id: kind.id,
                name: "Station",
                category: "Montana type",
                difficulty: .medium,
                rulesSummary: "Montana. On a redeal, the space in each row is the last place in that row.",
                decks: 1
            )
        case .blueMoon:
            GameMetadata(
                id: kind.id,
                name: "Blue Moon",
                category: "Montana type",
                difficulty: .medium,
                rulesSummary: "Four rows of fourteen. Each row starts with an Ace. Build up in suit toward the King. A space takes the next rank of the card on its left, or an Ace at the start of a row. Two redeals.",
                decks: 1
            )
        case .redMoon:
            GameMetadata(
                id: kind.id,
                name: "Red Moon",
                category: "Montana type",
                difficulty: .medium,
                rulesSummary: "Blue Moon. The Aces are dealt to the start of each row, and the second place of each row begins empty.",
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
        let tableau = Array(tableauStart..<(tableauStart + kind.cellCount))
        if kind.removesAces {
            return LayoutMap(talon: [0], tableau: tableau, reserves: [1])
        }
        return LayoutMap(talon: [0], tableau: tableau)
    }

    private var tableauStart: Int { kind.removesAces ? 2 : 1 }
    private var sequenceLength: Int { kind.base == .ace ? 13 : 12 }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = ClassicCards.shuffled(seed: seed)
        var piles = [Pile(id: 0, kind: .talon, label: "Redeal")]
        if kind.removesAces {
            piles.append(Pile(id: 1, kind: .reserve, label: "Aces"))
        }
        let origin = piles.count
        for index in 0..<kind.cellCount {
            piles.append(Pile(id: origin + index, kind: .tableau, label: "Place \(index + 1)"))
        }
        switch kind {
        case .montana, .spaces, .station:
            for index in 0..<52 {
                let card = ClassicCards.take(&deck, faceUp: true)
                if card.rank == .ace {
                    piles[1].cards.append(card)
                } else {
                    piles[origin + index].cards = [card]
                }
            }
        case .blueMoon:
            var cursor = 0
            while cursor < kind.cellCount {
                if cursor % kind.step != 0 {
                    piles[origin + cursor].cards = [ClassicCards.take(&deck, faceUp: true)]
                }
                cursor += 1
            }
            var aces: [(Int, Card)] = []
            for index in 0..<kind.cellCount {
                let pile = origin + index
                if piles[pile].top?.rank == .ace, let card = piles[pile].cards.popLast() {
                    aces.append((index, card))
                }
            }
            for (offset, ace) in aces.enumerated() {
                piles[origin + offset * kind.step].cards = [ace.1]
            }
        case .redMoon:
            var aces: [Card] = []
            for suit in Suit.allCases {
                if let ace = ClassicCards.pull(&deck, match: { $0.rank == .ace && $0.suit == suit }) {
                    aces.append(ClassicCards.faceUp(ace))
                }
            }
            for (row, ace) in aces.enumerated() {
                piles[origin + row * kind.step].cards = [ace]
            }
            for row in 0..<kind.rowCount {
                for column in 2..<kind.step {
                    piles[origin + row * kind.step + column].cards = [ClassicCards.take(&deck, faceUp: true)]
                }
            }
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 3)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        state.round < state.maxRounds && !gatheredPiles().isEmpty && !isWonState()
    }

    public mutating func performStockDeal() {
        guard canDealStock() else { return }
        let broken = brokenPiles()
        var cards: [Card] = []
        for pile in gatheredPiles() {
            cards.append(contentsOf: state.piles[pile].cards)
            state.piles[pile].cards = []
        }
        var rng = SeededRNG(seed: state.seed &+ UInt64(bitPattern: Int64(state.round)) &* 0x9E37_79B9_7F4A_7C15)
        let spaces = redealSpaces(in: broken, using: &rng)
        rng.shuffle(&cards)
        state.round = DealNumberLimits.incremented(state.round)
        for pile in broken where !spaces.contains(pile) {
            guard !cards.isEmpty else { break }
            state.piles[pile].cards = [ClassicCards.faceUp(cards.removeLast())]
        }
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        let cells = layout.tableau
        for source in cells {
            guard let card = state.piles[source].top else { continue }
            for destination in cells where state.piles[destination].cards.isEmpty && accepts(card, at: destination) {
                moves.append(Move(
                    action: .transfer(from: source, to: destination, count: 1),
                    label: "Move \(card.displayName)",
                    hintScore: 520
                ))
            }
        }
        if canDealStock() {
            moves.append(Move(action: .stockDeal, label: "Redeal the gaps", hintScore: 40))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .transfer(let from, let to, _):
            guard let card = state.piles[from].cards.popLast() else { return }
            state.piles[to].cards = [ClassicCards.faceUp(card)]
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        let cells = layout.tableau
        for row in 0..<kind.rowCount {
            let start = row * kind.step
            guard let suit = state.piles[cells[start]].top?.suit else { return false }
            for column in 0..<sequenceLength {
                guard let card = state.piles[cells[start + column]].top else { return false }
                let expected = Rank(rawValue: kind.base.rawValue + column)
                if card.suit != suit || card.rank != expected { return false }
            }
        }
        return true
    }

    private func accepts(_ card: Card, at pile: Int) -> Bool {
        guard let column = column(of: pile) else { return false }
        if column == 0 {
            return card.rank == kind.base
        }
        guard let left = leftPile(of: pile), let neighbor = state.piles[left].top else { return false }
        return neighbor.suit == card.suit && neighbor.rank.successor(wrap: false) == card.rank
    }

    private func column(of pile: Int) -> Int? {
        guard let offset = layout.tableau.firstIndex(of: pile) else { return nil }
        return offset % kind.step
    }

    private func leftPile(of pile: Int) -> Int? {
        guard let offset = layout.tableau.firstIndex(of: pile), offset % kind.step > 0 else { return nil }
        return layout.tableau[offset - 1]
    }

    /// Cells that are no longer part of a suit run, including the empty gap that follows a run.
    private func brokenPiles() -> [Int] {
        var broken: [Int] = []
        let cells = layout.tableau
        for row in 0..<kind.rowCount {
            let start = row * kind.step
            var inSequence = false
            var suit: Suit?
            if let card = state.piles[cells[start]].top, card.rank == kind.base {
                inSequence = true
                suit = card.suit
            }
            for column in 0..<kind.step {
                let pile = cells[start + column]
                if inSequence {
                    let expected = Rank(rawValue: kind.base.rawValue + column)
                    let card = state.piles[pile].top
                    if card?.suit != suit || card?.rank != expected {
                        inSequence = false
                    }
                }
                if !inSequence {
                    broken.append(pile)
                }
            }
        }
        return broken
    }

    private func gatheredPiles() -> [Int] {
        brokenPiles().filter { !state.piles[$0].cards.isEmpty }
    }

    private func redealSpaces(in broken: [Int], using rng: inout SeededRNG) -> Set<Int> {
        switch kind {
        case .montana, .blueMoon, .redMoon:
            return Set(firstGaps(in: broken))
        case .station:
            return Set((0..<kind.rowCount).map { layout.tableau[($0 + 1) * kind.step - 1] })
        case .spaces:
            var pool = broken
            var chosen: [Int] = []
            while chosen.count < kind.rowCount, !pool.isEmpty {
                let index = rng.nextInt(upper: pool.count)
                chosen.append(pool.remove(at: index))
            }
            return Set(chosen)
        }
    }

    private func firstGaps(in broken: [Int]) -> [Int] {
        var gaps: [Int] = []
        let cells = layout.tableau
        for row in 0..<kind.rowCount {
            let start = row * kind.step
            if let gap = (0..<kind.step).map({ cells[start + $0] }).first(where: { broken.contains($0) }) {
                gaps.append(gap)
            }
        }
        return gaps
    }

    private mutating func recomputeScore() {
        state.score = layout.tableau.reduce(0) { partial, pile in
            guard let column = column(of: pile), let card = state.piles[pile].top else { return partial }
            let expected = Rank(rawValue: kind.base.rawValue + column)
            return card.rank == expected ? partial + 1 : partial
        }
    }
}

extension MontanaGame {
    static var translations: [String: GameTranslation] {
        [
            "montana": GameTranslation(
                name: "Montana",
                rules: "Lacunas. Os Ases saem e deixam quatro espaços em quatro fileiras de treze. Monte do Dois ao Rei, por naipe, para a direita. Um espaço no começo da fileira recebe um Dois. Duas novas distribuições recolhem o que está fora de sequência, deixam o espaço logo depois de cada sequência e redistribuem o resto."
            ),
            "spaces": GameTranslation(
                name: "Espaços",
                rules: "Montana. Na nova distribuição, os quatro espaços são escolhidos entre as cartas fora de sequência, em vez de ficarem logo depois de cada sequência."
            ),
            "station": GameTranslation(
                name: "Estação",
                rules: "Montana. Na nova distribuição, o espaço de cada fileira fica no último lugar da fileira."
            ),
            "blue-moon": GameTranslation(
                name: "Lua Azul",
                rules: "Quatro fileiras de catorze. Cada fileira começa com um Ás. Monte por naipe até o Rei. Um espaço recebe o valor seguinte à carta da esquerda, ou um Ás no começo da fileira. Duas novas distribuições."
            ),
            "red-moon": GameTranslation(
                name: "Lua Vermelha",
                rules: "Lua Azul. Os Ases são distribuídos no começo de cada fileira, e o segundo lugar de cada fileira começa vazio."
            )
        ]
    }
}
