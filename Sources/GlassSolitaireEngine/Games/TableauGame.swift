import Foundation

/// Klondike, FreeCell, Spider, Yukon, Baker's Dozen, Forty Thieves, and Canfield.
public struct TableauGame: SolitaireGame {
    public let variant: TableauVariant
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int

    /// Built once. `variant.spec` allocates nothing large, but `makeLayout()` builds
    /// a labeled pile for every slot, and the solver used to ask for that on every move check.
    private let spec: TableauSpec
    public let layout: LayoutMap
    private let solverSources: [Int]
    private let solverDestinations: [Int]
    private let symmetryGroups: [[Int]]

    public init(variant: TableauVariant, dealNumber: Int = 1) {
        self.variant = variant
        let spec = variant.spec
        self.spec = spec
        let layout = spec.makeLayout().layout
        self.layout = layout
        self.solverSources = layout.tableau + layout.waste + layout.freeCells + layout.reserves + layout.foundations
        self.solverDestinations = layout.tableau + layout.freeCells + layout.foundations
        self.symmetryGroups = [layout.tableau, layout.freeCells, layout.foundations].filter { $0.count > 1 }
        self.state = .empty
        self.history = UndoRedoStack()
        self.nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var metadata: GameMetadata { variant.metadata }
    public var presentsStock: Bool { spec.hasStock }
    public var presentsWaste: Bool { spec.hasWaste }
    public var wasteDrawCount: Int { spec.hasWaste ? max(spec.drawCount, 1) : 1 }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        let spec = spec
        var deck = spec.makeDeck()
        var rng = SeededRNG(seed: seed)
        rng.shuffle(&deck)
        var (piles, map) = spec.makeLayout()

        func draw(faceUp: Bool) -> Card {
            precondition(!deck.isEmpty, "Deal ran out of cards")
            var card = deck.removeLast()
            card.faceUp = faceUp
            return card
        }

        var openingBase: Rank?
        switch spec.foundationBase {
        case .ace, .nextStockCard:
            break
        case .dealt(let rank):
            TableauDealing.placeBases(rank, deck: &deck, piles: &piles, foundations: map.foundations)
            openingBase = rank
        case .required(let rank):
            openingBase = rank
        }
        if spec.dealtAces > 0 {
            TableauDealing.liftAces(spec.dealtAces, deck: &deck, piles: &piles, foundations: map.foundations)
        }
        switch spec.deal {
        case .klondike, .klondikeFaceUp:
            let buriedFaceUp = spec.deal == .klondikeFaceUp
            // Face-down cards are dealt to the longer columns first, matching PySol's reverse row deal.
            for length in 1..<spec.columns {
                for column in stride(from: spec.columns - 1, through: length, by: -1) {
                    piles[map.tableau[column]].cards.append(draw(faceUp: buriedFaceUp))
                }
            }
            for column in stride(from: spec.columns - 1, through: 0, by: -1) {
                piles[map.tableau[column]].cards.append(draw(faceUp: true))
            }
        case .fixedRows(let faceDown):
            for _ in 0..<faceDown {
                for column in map.tableau {
                    piles[column].cards.append(draw(faceUp: false))
                }
            }
            for column in map.tableau {
                piles[column].cards.append(draw(faceUp: true))
            }
        case .freecell:
            let total = deck.count
            for index in 0..<total {
                piles[map.tableau[index % spec.columns]].cards.append(draw(faceUp: true))
            }
        case .rowsThenCells(let rows, let cellIndexes):
            for _ in 0..<rows {
                for column in map.tableau {
                    piles[column].cards.append(draw(faceUp: true))
                }
            }
            for index in cellIndexes {
                piles[map.freeCells[index]].cards.append(draw(faceUp: true))
            }
        case .penguin:
            let rank = deck[deck.count - 1].rank
            var rest: [Card] = []
            var bases: [Card] = []
            for card in deck where card.rank == rank {
                bases.append(card)
            }
            for card in deck where card.rank != rank {
                rest.append(card)
            }
            deck = rest + bases
            openingBase = rank
            for _ in 0..<3 {
                var card = deck.removeLast()
                card.faceUp = true
                if let slot = map.foundations.first(where: { piles[$0].suit == card.suit }) {
                    piles[slot].cards.append(card)
                }
            }
            for _ in 0..<spec.columns {
                for column in map.tableau {
                    piles[column].cards.append(draw(faceUp: true))
                }
            }
        case .openRows(let rows):
            for _ in 0..<rows {
                for column in map.tableau {
                    piles[column].cards.append(draw(faceUp: true))
                }
            }
        case .simpleSimon:
            for limit in [9, 8, 7, 6, 5, 4, 3] {
                for column in 0..<limit {
                    piles[map.tableau[column]].cards.append(draw(faceUp: true))
                }
            }
            for column in map.tableau {
                piles[column].cards.append(draw(faceUp: true))
            }
        case .scorpion:
            for limit in [4, 4, 4, 0, 0, 0] {
                for column in 0..<limit {
                    piles[map.tableau[column]].cards.append(draw(faceUp: false))
                }
                for column in limit..<spec.columns {
                    piles[map.tableau[column]].cards.append(draw(faceUp: true))
                }
            }
            for column in map.tableau {
                piles[column].cards.append(draw(faceUp: true))
            }
        case .yukon:
            for column in 1..<spec.columns {
                for _ in 0..<column {
                    piles[map.tableau[column]].cards.append(draw(faceUp: false))
                }
            }
            for _ in 0..<4 {
                for column in 1..<spec.columns {
                    piles[map.tableau[column]].cards.append(draw(faceUp: true))
                }
            }
            for column in 0..<spec.columns {
                piles[map.tableau[column]].cards.append(draw(faceUp: true))
            }
        case .script(let steps):
            TableauDealing.play(
                steps,
                columnCount: spec.columns,
                deck: &deck,
                piles: &piles,
                tableau: map.tableau,
                reserves: map.reserves,
                freeCells: map.freeCells
            )
        case .spider:
            for _ in 0..<4 {
                for column in map.tableau {
                    piles[column].cards.append(draw(faceUp: false))
                }
            }
            for column in [0, 3, 6, 9] {
                piles[map.tableau[column]].cards.append(draw(faceUp: false))
            }
            for column in map.tableau {
                piles[column].cards.append(draw(faceUp: true))
            }
        case .fortyThieves:
            for _ in 0..<4 {
                for column in map.tableau {
                    piles[column].cards.append(draw(faceUp: true))
                }
            }
        case .bakersDozen:
            for _ in 0..<4 {
                for column in map.tableau {
                    piles[column].cards.append(draw(faceUp: true))
                }
            }
            TableauDealing.buryKings(in: &piles, columns: map.tableau)
        case .citadel:
            TableauDealing.playCitadel(
                deck: &deck,
                piles: &piles,
                tableau: map.tableau,
                foundations: map.foundations,
                base: openingBase,
                wrap: spec.wrap
            )
        case .canfield:
            var baseRank = openingBase
            if baseRank == nil {
                let base = draw(faceUp: true)
                if let slot = map.foundations.first(where: { piles[$0].cards.isEmpty && piles[$0].suit == base.suit }) {
                    piles[slot].cards.append(base)
                }
                baseRank = base.rank
            }
            let reserveCount = spec.reserveCards == 0 ? 13 : spec.reserveCards
            for _ in 0..<reserveCount {
                piles[map.reserves[0]].cards.append(draw(faceUp: spec.reserveFaceUp))
            }
            if !spec.reserveFaceUp, let reserveTop = piles[map.reserves[0]].cards.indices.last {
                piles[map.reserves[0]].cards[reserveTop].faceUp = true
            }
            for column in map.tableau {
                piles[column].cards.append(draw(faceUp: true))
            }
            state = GameState(
                piles: piles,
                seed: seed,
                dealNumber: number,
                round: 1,
                maxRounds: spec.maxRounds,
                baseRank: baseRank
            )
            // The opening waste is dealt below, after `state` exists.
            TableauDealing.park(deck, into: &state, talon: map.talon.first)
            dealOpeningWaste()
            recomputeScore()
            return
        }

        if spec.buryKings {
            TableauDealing.buryKings(in: &piles, columns: map.tableau)
        }

        state = GameState(
            piles: piles,
            seed: seed,
            dealNumber: number,
            round: 1,
            maxRounds: spec.maxRounds,
            baseRank: openingBase
        )
        TableauDealing.park(deck, into: &state, talon: map.talon.first)
        if spec.stock == .waste && spec.hasWaste && spec.drawCount > 0 {
            dealOpeningWaste()
        }
        if spec.foundationBase == .nextStockCard {
            placeNextStockBase()
        }
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        guard spec.hasStock, let talon = layout.talon.first else { return false }
        switch spec.stock {
        case .none:
            return false
        case .spider:
            guard state.piles[talon].cards.count >= spec.columns else { return false }
            return layout.tableau.allSatisfy { !state.piles[$0].isEmpty }
        case .dealRow:
            return !state.piles[talon].cards.isEmpty
        case .waste:
            if !state.piles[talon].cards.isEmpty {
                return true
            }
            guard spec.hasWaste, let waste = layout.waste.first else { return false }
            guard !state.piles[waste].cards.isEmpty else { return false }
            return state.maxRounds < 0 || state.round < state.maxRounds
        case .fanRedeal, .cruelRedeal:
            guard state.maxRounds < 0 || state.round < state.maxRounds else { return false }
            guard state.piles[talon].cards.isEmpty else { return false }
            return layout.tableau.contains { !state.piles[$0].cards.isEmpty }
        }
    }

    public mutating func performStockDeal() {
        switch spec.stock {
        case .spider, .dealRow:
            dealSpiderRow()
        case .waste:
            cycleWaste()
        case .fanRedeal:
            redealFans()
        case .cruelRedeal:
            redealCruel()
        case .none:
            break
        }
        removeCompletedSuits()
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        collectMoves(labeled: true, destinations: solverDestinations, minimumScore: nil)
    }

    /// A legal move of rank R to a suit foundation is committed only when both
    /// opposite-color foundations already hold rank R-1 (aces and twos always).
    /// Nothing still in play needs that card as a parent on an alternate-color
    /// descending run. That is Klondike (group `.run`) and FreeCell. Same-suit builds
    /// are excluded: the next rank of that suit may still need this card. Wrapping
    /// builds are excluded for the same reason. Yukon is excluded too: grabbing a
    /// card takes the stack above it, and deal 2 is a short win the shortcut missed.
    private var commitsSafeFoundations: Bool {
        guard spec.build == .alternate,
              spec.direction == .down,
              !spec.wrap,
              spec.foundationBuild == .suit,
              spec.foundationBase == .ace,
              !spec.spiderRemove
        else { return false }
        switch spec.group {
        case .run, .freeCell:
            return true
        case .yukon, .sameSuitRun, .canfield, .cellRun, .single, .simon:
            return false
        }
    }

    public func solverSearchMoves() -> [Move] {
        if commitsSafeFoundations {
            let safe = collectMoves(
                labeled: false,
                destinations: layout.foundations,
                minimumScore: HintEngine.safeFoundationScore
            )
            if !safe.isEmpty {
                return Self.orderedSearchMoves(safe)
            }
        }
        var moves = collectMoves(labeled: false, destinations: solverDestinations, minimumScore: nil)
        if spec.spiderRemove {
            let committed = moves.filter { move in
                guard move.hintScore >= 1_200 else { return false }
                guard case .transfer(let from, let to, _) = move.action else { return false }
                return layout.tableau.contains(from) && layout.tableau.contains(to)
            }
            if !committed.isEmpty {
                moves = committed
            }
        }
        return Self.orderedSearchMoves(moves)
    }

    private static func orderedSearchMoves(_ moves: [Move]) -> [Move] {
        var moves = moves
        moves.sort { $0.hintScore > $1.hintScore }
        var seen: Set<MoveAction> = []
        moves.removeAll { !seen.insert($0.action).inserted }
        return moves
    }

    /// `destinations` limits the piles that are tested. The solver uses that to look at
    /// foundations first. Labels are for the player; the search passes `labeled: false`.
    private func collectMoves(labeled: Bool, destinations: [Int], minimumScore: Int?) -> [Move] {
        var moves: [Move] = []
        let emptyCells = layout.freeCells.reduce(0) { $0 + (state.piles[$1].cards.isEmpty ? 1 : 0) }
        let emptyColumns = layout.tableau.reduce(0) { $0 + (state.piles[$1].cards.isEmpty ? 1 : 0) }
        for sourceID in solverSources {
            let source = state.piles[sourceID]
            for count in movableCounts(source) {
                let moving = source.cards.suffix(count)
                guard moving.count == count else { continue }
                for destinationID in destinations where destinationID != sourceID {
                    let destination = state.piles[destinationID]
                    guard accepts(
                        moving: moving,
                        from: source,
                        onto: destination,
                        emptyCells: emptyCells,
                        emptyColumns: emptyColumns
                    ) else { continue }
                    let score = hintScore(moving: moving, from: source, onto: destination, count: count)
                    if let minimumScore, score < minimumScore { continue }
                    let label = labeled ? transferLabel(moving: moving, onto: destination, count: count) : ""
                    moves.append(Move(
                        action: .transfer(from: sourceID, to: destinationID, count: count),
                        label: label,
                        hintScore: score
                    ))
                }
            }
        }
        if minimumScore == nil, canDealStock() {
            let recycling = layout.talon.first.map { state.piles[$0].cards.isEmpty } ?? false
            let label: String
            if !labeled {
                label = ""
            } else {
                switch spec.stock {
                case .fanRedeal, .cruelRedeal:
                    label = "Redeal the tableau"
                case .waste where recycling:
                    label = "Turn the waste"
                default:
                    label = "Deal from the stock"
                }
            }
            moves.append(Move(action: .stockDeal, label: label, hintScore: 40))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .transfer(let from, let to, let count):
            moveCards(from: from, to: to, count: count)
            flipTopIfNeeded(from)
            fillEmptiesFromReserve()
            fillEmptyColumnFromWaste(from)
            removeCompletedSuits()
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        let total = state.totalCardCount
        guard total > 0 else { return false }
        switch spec.win {
        case .foundations:
            let housed = layout.foundations.reduce(0) { $0 + state.piles[$1].cards.count }
            return housed == total
        case .sequences:
            var played = false
            var housed = 0
            for column in layout.tableau {
                let cards = state.piles[column].cards
                housed += cards.count
                if cards.isEmpty { continue }
                guard cards.count == 13, cards.allSatisfy(\.faceUp), isOrdered(cards) else { return false }
                played = true
            }
            return played && housed == total
        }
    }

    public mutating func autoComplete() -> [Move] {
        var performed = AutoComplete.collect {
            guard !state.won else { return nil }
            guard let move = proposedMoves().first(where: { $0.hintScore >= HintEngine.safeFoundationScore }) else {
                return nil
            }
            return apply(move) ? move : nil
        }
        if spec.spiderRemove {
            performed.append(contentsOf: finishVisibleSpider())
        }
        return performed
    }

    /// Columns, free cells, and foundations share one rule each. Swapping two
    /// piles inside a group does not change a later move. Reserves stay put:
    /// a reserve is not a column.
    public func solverSymmetryGroups() -> [[Int]] {
        symmetryGroups
    }

    /// Removing a finished King-to-Ace suit cannot take a card the rest of the
    /// deal still needs. No other shortcut is committed. Same-suit builds,
    /// including Russian Solitaire, do not use Klondike's foundation rule.
    public func solverCommittedMoves() -> [Move] {
        guard spec.spiderRemove else { return [] }
        return proposedMoves().filter { move in
            guard move.hintScore >= 1_200 else { return false }
            guard case .transfer(let from, let to, _) = move.action else { return false }
            return layout.tableau.contains(from) && layout.tableau.contains(to)
        }
    }
}

extension TableauGame {
    public func canPickUp(pile: Int, at index: Int) -> Bool {
        guard state.piles.indices.contains(pile) else { return false }
        let model = state.piles[pile]
        guard model.cards.indices.contains(index) else { return false }
        return movableCounts(model).contains(model.cards.count - index)
    }

    private func movableCounts(_ pile: Pile) -> [Int] {
        switch pile.kind {
        case .waste, .freeCell, .reserve:
            return pile.cards.last?.faceUp == true ? [1] : []
        case .foundation:
            guard spec.moveOffFoundation, pile.cards.last?.faceUp == true else { return [] }
            return [1]
        case .tableau:
            return tableauCounts(pile)
        case .talon:
            return []
        }
    }

    private func tableauCounts(_ pile: Pile) -> [Int] {
        let faceUp = RulePrimitives.faceUpSuffixCount(pile.cards)
        guard faceUp > 0 else { return [] }
        switch spec.group {
        case .single:
            return [1]
        case .yukon:
            return Array(1...faceUp)
        case .run, .freeCell, .cellRun, .simon:
            return runLengths(in: pile.cards, limit: faceUp, sameSuitOnly: false)
        case .sameSuitRun:
            return runLengths(in: pile.cards, limit: faceUp, sameSuitOnly: true)
        case .canfield:
            var counts = [1]
            if faceUp == pile.cards.count, faceUp > 1, isOrdered(pile.cards) {
                counts.append(faceUp)
            }
            return counts
        }
    }

    private func runLengths(in cards: [Card], limit: Int, sameSuitOnly: Bool) -> [Int] {
        var counts: [Int] = []
        for count in 1...limit {
            let suffix = cards.suffix(count)
            let ordered = sameSuitOnly
                ? RulePrimitives.isSameSuitDescending(suffix)
                : isOrdered(suffix)
            if ordered {
                counts.append(count)
            } else {
                break
            }
        }
        return counts
    }

    private func isOrdered(_ cards: some Collection<Card>) -> Bool {
        RulePrimitives.isDescendingRun(cards, suits: spec.suitMatch, wrap: spec.wrap)
    }

    /// How many same-suit pieces a descending sequence contains. Simple Simon's supermove counts these.
    private func suitGroups(_ cards: some Collection<Card>) -> Int {
        guard var suit = cards.first?.suit else { return 0 }
        var groups = 1
        for card in cards.dropFirst() {
            if card.suit != suit {
                suit = card.suit
                groups += 1
            }
        }
        return groups
    }

    private func accepts(
        moving: ArraySlice<Card>,
        from source: Pile,
        onto destination: Pile,
        emptyCells: Int,
        emptyColumns: Int
    ) -> Bool {
        guard let bottom = moving.first, moving.allSatisfy(\.faceUp) else { return false }
        switch destination.kind {
        case .foundation:
            guard moving.count == 1, !spec.spiderRemove else { return false }
            return RulePrimitives.buildsUpFoundation(
                bottom,
                onto: destination,
                base: state.baseRank,
                wrap: spec.wrap,
                match: spec.foundationBuild == .suit ? .sameSuit : .alternateColor
            )
        case .freeCell:
            return destination.cards.isEmpty && moving.count == 1
        case .tableau:
            return tableauAccepts(
                moving: moving,
                from: source,
                onto: destination,
                emptyCells: emptyCells,
                emptyColumns: emptyColumns
            )
        case .waste, .reserve, .talon:
            return false
        }
    }

    private func tableauAccepts(
        moving: ArraySlice<Card>,
        from source: Pile,
        onto destination: Pile,
        emptyCells: Int,
        emptyColumns: Int
    ) -> Bool {
        guard let bottom = moving.first else { return false }
        if spec.maxCards > 0, destination.cards.count + moving.count > spec.maxCards {
            return false
        }
        switch spec.group {
        case .canfield where source.kind == .tableau:
            let wholePile = moving.count == source.cards.count
            if moving.count != 1 && !wholePile { return false }
            if moving.count > 1 && !isOrdered(moving) { return false }
        case .freeCell:
            guard isOrdered(moving) else { return false }
            var empties = emptyColumns
            if destination.cards.isEmpty { empties -= 1 }
            if moving.count > RulePrimitives.freeCellCapacity(freeCells: emptyCells, emptyColumns: empties) {
                return false
            }
        case .cellRun:
            guard isOrdered(moving) else { return false }
            if moving.count > emptyCells + 1 { return false }
        case .simon:
            guard isOrdered(moving) else { return false }
            var empties = emptyColumns
            if destination.cards.isEmpty { empties -= 1 }
            let room = RulePrimitives.freeCellCapacity(freeCells: 0, emptyColumns: max(empties, 0))
            if suitGroups(moving) > room { return false }
        case .sameSuitRun:
            guard RulePrimitives.isSameSuitDescending(moving) else { return false }
        case .run:
            guard isOrdered(moving) else { return false }
        case .single:
            guard moving.count == 1 else { return false }
        case .yukon, .canfield:
            break
        }
        if destination.cards.isEmpty {
            if spec.singleOnEmpty && moving.count != 1 {
                return false
            }
            if spec.autoFillReserve, let reserve = layout.reserves.first, !state.piles[reserve].cards.isEmpty {
                return false
            }
            switch spec.empty {
            case .none: return false
            case .any: return true
            case .kings: return bottom.rank == .king
            case .waste: return source.kind == .waste
            case .belowBase:
                guard let base = state.baseRank, let needed = base.predecessor(wrap: true) else { return false }
                return bottom.rank == needed
            }
        }
        guard let top = destination.top else { return false }
        return buildsOnTableau(bottom, onto: top)
    }

    /// The card that lands on the column. Yukon checks only this junction. The cards above it may be unsorted.
    private func buildsOnTableau(_ moving: Card, onto target: Card) -> Bool {
        let suits = RulePrimitives.suitsMatch(target, moving, spec.suitMatch)
        switch spec.direction {
        case .down:
            return RulePrimitives.buildsDown(moving, onto: target, suits: spec.suitMatch, wrap: spec.wrap)
        case .either:
            return suits && RulePrimitives.ranksAdjacent(target.rank, moving.rank, wrap: spec.wrap)
        }
    }

    private func hintScore(moving: ArraySlice<Card>, from source: Pile, onto destination: Pile, count: Int) -> Int {
        let reveals = source.kind == .tableau
            && count == RulePrimitives.faceUpSuffixCount(source.cards)
            && source.cards.count > count
        if spec.spiderRemove, destination.kind == .tableau, completesSuit(moving: moving, onto: destination) {
            return 1_200
        }
        if destination.kind == .foundation, let card = moving.first {
            let foundations = layout.foundations.map { state.piles[$0] }
            if RulePrimitives.isSafeFoundationMove(card, foundations: foundations, base: state.baseRank, wrap: spec.wrap) {
                return HintEngine.safeFoundationScore
            }
            return reveals ? 860 : 740
        }
        if reveals { return 840 }
        if source.kind == .waste || source.kind == .reserve { return 650 }
        if spec.group == .sameSuitRun, let top = destination.top, let bottom = moving.first, top.suit == bottom.suit {
            return 700
        }
        if destination.cards.isEmpty { return 360 }
        if source.kind == .freeCell { return 220 }
        if source.kind == .foundation { return -20 }
        if reversibleTableauShuffle(moving: moving, from: source, onto: destination, count: count) {
            return 30
        }
        return 420
    }

    private func completesSuit(moving: ArraySlice<Card>, onto destination: Pile) -> Bool {
        guard let top = destination.top, let bottom = moving.first else { return false }
        guard bottom.suit == top.suit, top.rank.predecessor(wrap: false) == bottom.rank else { return false }
        var cards = destination.cards
        cards.append(contentsOf: moving)
        guard cards.count >= 13 else { return false }
        return RulePrimitives.isCompleteSuit(Array(cards.suffix(13)))
    }

    private func reversibleTableauShuffle(moving: ArraySlice<Card>, from source: Pile, onto destination: Pile, count: Int) -> Bool {
        guard let bottom = moving.first else { return false }
        guard source.kind == .tableau, destination.kind == .tableau, !destination.cards.isEmpty else { return false }
        let reveals = count == RulePrimitives.faceUpSuffixCount(source.cards) && source.cards.count > count
        guard !reveals else { return false }
        let exposed = source.cards.dropLast(count)
        guard let exposedTop = exposed.last, exposedTop.faceUp else {
            return exposed.isEmpty && spec.empty == .any
        }
        return buildsOnTableau(bottom, onto: exposedTop)
            && (spec.group != .sameSuitRun || moving.allSatisfy { $0.suit == exposedTop.suit })
    }

    private func transferLabel(moving: ArraySlice<Card>, onto destination: Pile, count: Int) -> String {
        if count == 1, let card = moving.first {
            if destination.kind == .foundation {
                return "Move \(card.displayName) to \(destination.label)"
            }
            if let top = destination.top {
                return "Move \(card.displayName) onto \(top.displayName)"
            }
            return "Move \(card.displayName) to \(destination.label)"
        }
        if let top = destination.top {
            return "Move \(count) cards onto \(top.displayName)"
        }
        return "Move \(count) cards to \(destination.label)"
    }

    private mutating func moveCards(from: Int, to: Int, count: Int) {
        guard count > 0, state.piles[from].cards.count >= count else { return }
        let moved = Array(state.piles[from].cards.suffix(count))
        state.piles[from].cards.removeLast(count)
        state.piles[to].cards.append(contentsOf: moved)
    }

    private mutating func flipTopIfNeeded(_ pile: Int) {
        guard layout.tableau.contains(pile) else { return }
        guard let last = state.piles[pile].cards.indices.last else { return }
        if !state.piles[pile].cards[last].faceUp {
            state.piles[pile].cards[last].faceUp = true
        }
    }

    /// Courtyard and Congress refill the column that just became empty. The stock is not recycled to do it.
    private mutating func fillEmptyColumnFromWaste(_ column: Int) {
        guard spec.fillEmptyFromWaste, layout.tableau.contains(column), state.piles[column].cards.isEmpty else { return }
        guard let waste = layout.waste.first else { return }
        if state.piles[waste].cards.isEmpty {
            guard let talon = layout.talon.first, !state.piles[talon].cards.isEmpty else { return }
            let count = min(max(spec.drawCount, 1), state.piles[talon].cards.count)
            for _ in 0..<count {
                var card = state.piles[talon].cards.removeLast()
                card.faceUp = true
                state.piles[waste].cards.append(card)
            }
        }
        guard !state.piles[waste].cards.isEmpty else { return }
        moveCards(from: waste, to: column, count: 1)
    }

    private mutating func placeNextStockBase() {
        guard let talon = layout.talon.first, !state.piles[talon].cards.isEmpty else { return }
        var card = state.piles[talon].cards.removeLast()
        card.faceUp = true
        guard let slot = layout.foundations.first(where: { foundation in
            state.piles[foundation].cards.isEmpty
                && (state.piles[foundation].suit == nil || state.piles[foundation].suit == card.suit)
        }) else {
            card.faceUp = false
            state.piles[talon].cards.append(card)
            return
        }
        state.baseRank = card.rank
        state.piles[slot].cards.append(card)
    }

    private mutating func fillEmptiesFromReserve() {
        guard spec.autoFillReserve, let reserve = layout.reserves.first else { return }
        for column in layout.tableau where state.piles[column].cards.isEmpty && !state.piles[reserve].cards.isEmpty {
            moveCards(from: reserve, to: column, count: 1)
            if let last = state.piles[column].cards.indices.last {
                state.piles[column].cards[last].faceUp = true
            }
            if let reserveTop = state.piles[reserve].cards.indices.last, !state.piles[reserve].cards[reserveTop].faceUp {
                state.piles[reserve].cards[reserveTop].faceUp = true
            }
        }
    }

    private mutating func removeCompletedSuits() {
        guard spec.spiderRemove else { return }
        var removed = true
        while removed {
            removed = false
            for column in layout.tableau {
                let cards = state.piles[column].cards
                guard cards.count >= 13 else { continue }
                let run = Array(cards.suffix(13))
                guard RulePrimitives.isCompleteSuit(run) else { continue }
                guard let destination = layout.foundations.first(where: { state.piles[$0].cards.isEmpty }) else { continue }
                state.piles[column].cards.removeLast(13)
                state.piles[destination].cards.append(contentsOf: run)
                flipTopIfNeeded(column)
                removed = true
            }
        }
    }

    private mutating func finishVisibleSpider() -> [Move] {
        guard layout.talon.first.map({ state.piles[$0].cards.isEmpty }) == true else { return [] }
        let allUp = layout.tableau.allSatisfy { pile in
            state.piles[pile].cards.allSatisfy(\.faceUp)
        }
        guard allUp else { return [] }
        return AutoComplete.collect(limit: 300) {
            guard !state.won else { return nil }
            let joins = proposedMoves().filter { move in
                guard case .transfer(let from, let to, let count) = move.action else { return false }
                guard layout.tableau.contains(from), layout.tableau.contains(to) else { return false }
                guard let top = state.piles[to].top, let moving = state.piles[from].suffix(count).first else { return false }
                guard top.suit == moving.suit, top.rank.predecessor(wrap: false) == moving.rank else { return false }
                return count == Self.topSuitRunLength(state.piles[from].cards)
            }
            guard let move = joins.max(by: { $0.count < $1.count }) else { return nil }
            return apply(move) ? move : nil
        }
    }

    private static func topSuitRunLength(_ cards: [Card]) -> Int {
        guard let top = cards.last, top.faceUp else { return 0 }
        var length = 1
        var upper = top
        var index = cards.count - 2
        while index >= 0 {
            let lower = cards[index]
            guard lower.faceUp, lower.suit == upper.suit, lower.rank.predecessor(wrap: false) == upper.rank else { break }
            length += 1
            upper = lower
            index -= 1
        }
        return length
    }

    /// La Belle Lucie gathers every tableau card, shuffles from the deal seed, and deals piles of three.
    private mutating func redealFans() {
        guard let talon = layout.talon.first else { return }
        var collected: [Card] = []
        for column in layout.tableau {
            collected.append(contentsOf: state.piles[column].cards)
            state.piles[column].cards = []
        }
        var rng = SeededRNG(seed: state.seed &+ UInt64(bitPattern: Int64(state.round)) &* 0x9E37_79B9_7F4A_7C15)
        rng.shuffle(&collected)
        let width = layout.tableau.count
        let dealing = min(collected.count, 3 * width)
        for pass in 0..<3 {
            let pilesThisPass = (dealing + pass) / 3
            for column in layout.tableau.prefix(pilesThisPass) {
                guard !collected.isEmpty else { break }
                var card = collected.removeLast()
                card.faceUp = true
                state.piles[column].cards.append(card)
            }
        }
        state.piles[talon].cards = collected.map { card in
            var down = card
            down.faceUp = false
            return down
        }
        state.round = DealNumberLimits.incremented(state.round)
    }

    /// Cruel gathers cards one at a time, repacks them by fours, and deals those packs back. It does not shuffle.
    private mutating func redealCruel() {
        guard let talon = layout.talon.first else { return }
        var holding: [Card] = []
        for column in layout.tableau {
            while !state.piles[column].cards.isEmpty {
                holding.append(state.piles[column].cards.removeLast())
            }
        }
        var packed: [Card] = []
        let remainder = holding.count % 4
        if remainder != 0 {
            packed.append(contentsOf: holding.suffix(remainder))
            holding.removeLast(remainder)
        }
        while holding.count >= 4 {
            packed.append(contentsOf: holding.suffix(4))
            holding.removeLast(4)
        }
        packed.append(contentsOf: holding)
        let columns = layout.tableau
        var remaining = packed.count
        var quota = Array(repeating: 4, count: columns.count)
        var extra = remaining - 4 * columns.count
        var index = 0
        while extra > 0 && !columns.isEmpty {
            quota[index] += 1
            index = (index + 1) % columns.count
            extra -= 1
        }
        for (offset, column) in columns.enumerated() {
            let count = min(quota[offset], remaining)
            for _ in 0..<count {
                var card = packed.removeLast()
                card.faceUp = true
                state.piles[column].cards.append(card)
            }
            remaining -= count
            if remaining == 0 { break }
        }
        state.piles[talon].cards = packed.map { card in
            var down = card
            down.faceUp = false
            return down
        }
        state.round = DealNumberLimits.incremented(state.round)
    }

    private mutating func dealSpiderRow() {
        guard let talon = layout.talon.first else { return }
        for column in layout.tableau where !state.piles[talon].cards.isEmpty {
            var card = state.piles[talon].cards.removeLast()
            card.faceUp = true
            state.piles[column].cards.append(card)
        }
    }

    private mutating func cycleWaste() {
        guard let talon = layout.talon.first, let waste = layout.waste.first else { return }
        if !state.piles[talon].cards.isEmpty {
            let count = min(spec.drawCount, state.piles[talon].cards.count)
            for _ in 0..<count {
                var card = state.piles[talon].cards.removeLast()
                card.faceUp = true
                state.piles[waste].cards.append(card)
            }
        } else {
            while !state.piles[waste].cards.isEmpty {
                var card = state.piles[waste].cards.removeLast()
                card.faceUp = false
                state.piles[talon].cards.append(card)
            }
            state.round = DealNumberLimits.incremented(state.round)
        }
    }

    private mutating func dealOpeningWaste() {
        guard spec.hasWaste, spec.drawCount > 0, let talon = layout.talon.first, !state.piles[talon].cards.isEmpty else { return }
        cycleWaste()
    }

    private mutating func recomputeScore() {
        let housed = layout.foundations.reduce(0) { $0 + state.piles[$1].cards.count }
        switch spec.score {
        case .foundations:
            state.score = housed
        case .casino:
            state.score = -state.totalCardCount + 5 * housed
        }
    }
}

enum TableauDealing {
    /// PySol truncates a short row before it reverses the column order.
    static func play(
        _ steps: [DealStep],
        columnCount: Int,
        deck: inout [Card],
        piles: inout [Pile],
        tableau: [Int],
        reserves: [Int],
        freeCells: [Int] = []
    ) {
        func draw(faceUp: Bool) -> Card? {
            guard !deck.isEmpty else { return nil }
            var card = deck.removeLast()
            card.faceUp = faceUp
            return card
        }
        for step in steps {
            switch step.target {
            case .columns(let span):
                for _ in 0..<max(step.times, 1) {
                    var indexes = span.indexes(columnCount: columnCount)
                    if deck.count < indexes.count {
                        indexes = Array(indexes.prefix(deck.count))
                    }
                    if step.reverse {
                        indexes.reverse()
                    }
                    for column in indexes {
                        guard tableau.indices.contains(column), let card = draw(faceUp: step.faceUp) else { return }
                        piles[tableau[column]].cards.append(card)
                    }
                    if deck.isEmpty { return }
                }
            case .reserve(let index):
                guard reserves.indices.contains(index) else { continue }
                for _ in 0..<max(step.times, 1) {
                    guard let card = draw(faceUp: step.faceUp) else { return }
                    piles[reserves[index]].cards.append(card)
                }
            case .freeCell(let index):
                guard freeCells.indices.contains(index) else { continue }
                for _ in 0..<max(step.times, 1) {
                    guard let card = draw(faceUp: step.faceUp) else { return }
                    piles[freeCells[index]].cards.append(card)
                }
            }
        }
    }

    /// Pull every card of `rank` out of the deck and place one on each foundation, matching suit when the foundation has one.
    static func placeBases(_ rank: Rank, deck: inout [Card], piles: inout [Pile], foundations: [Int]) {
        var pool: [Card] = []
        var rest: [Card] = []
        for card in deck {
            if card.rank == rank {
                pool.append(card)
            } else {
                rest.append(card)
            }
        }
        for foundation in foundations {
            let suit = piles[foundation].suit
            guard let index = pool.firstIndex(where: { suit == nil || $0.suit == suit }) else { continue }
            var card = pool.remove(at: index)
            card.faceUp = true
            piles[foundation].cards.append(card)
        }
        deck = rest + pool
    }

    /// Move every King in a column under the cards that are not Kings. Relative order otherwise stays.
    static func buryKings(in piles: inout [Pile], columns: [Int]) {
        for column in columns {
            let cards = piles[column].cards
            guard cards.contains(where: { $0.rank == .king }) else { continue }
            let kings = cards.filter { $0.rank == .king }
            let others = cards.filter { $0.rank != .king }
            piles[column].cards = kings + others
        }
    }

    /// Take `count` Aces from the end of the deck and place each on the empty foundation of its suit.
    static func liftAces(_ count: Int, deck: inout [Card], piles: inout [Pile], foundations: [Int]) {
        guard count > 0 else { return }
        var pending: [Card] = []
        var index = deck.count - 1
        while pending.count < count && index >= 0 {
            if deck[index].rank == .ace {
                pending.append(deck.remove(at: index))
            }
            index -= 1
        }
        for var card in pending {
            card.faceUp = true
            if let slot = foundations.first(where: { piles[$0].cards.isEmpty && piles[$0].suit == card.suit }) {
                piles[slot].cards.append(card)
            }
        }
    }

    /// Citadel: the column cursor advances for every card, including a card that built on a foundation.
    static func playCitadel(
        deck: inout [Card],
        piles: inout [Pile],
        tableau: [Int],
        foundations: [Int],
        base: Rank?,
        wrap: Bool
    ) {
        guard !tableau.isEmpty else { return }
        var column = 0
        while !deck.isEmpty {
            var card = deck.removeLast()
            card.faceUp = true
            if let slot = foundations.first(where: {
                RulePrimitives.buildsUpFoundation(card, onto: piles[$0], base: base, wrap: wrap)
            }) {
                piles[slot].cards.append(card)
            } else {
                piles[tableau[column]].cards.append(card)
            }
            column += 1
            if column == tableau.count {
                column = 0
            }
        }
    }

    static func park(_ deck: [Card], into state: inout GameState, talon: Int?) {
        guard let talon else { return }
        state.piles[talon].cards = deck.map { card in
            var dealt = card
            dealt.faceUp = false
            return dealt
        }
    }
}
