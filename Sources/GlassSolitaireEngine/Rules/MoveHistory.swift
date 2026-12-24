import Foundation

/// Where the current deal came from, as far as the app can tell from its deal lists.
public enum MoveHistoryDistribution: String, Codable, Sendable, Equatable {
    /// The deal number is on a known-solvable list for this game.
    case knownSolvable
    /// Any other deal number.
    case other

    public func localizedName(_ language: CatalogLanguage) -> String {
        switch self {
        case .knownSolvable: StringCatalog.text("history.distribution.knownSolvable", language)
        case .other: StringCatalog.text("history.distribution.other", language)
        }
    }
}

public enum MoveHistoryStatus: String, Codable, Sendable, Equatable {
    case inProgress
    case won

    public func localizedName(_ language: CatalogLanguage) -> String {
        switch self {
        case .inProgress: StringCatalog.text("history.status.inProgress", language)
        case .won: StringCatalog.text("history.status.won", language)
        }
    }
}

/// A pile as named in the history: its index in the pile array, its role, and its localized name.
public struct MoveHistoryPileRef: Codable, Equatable, Sendable {
    public var index: Int
    public var kind: String
    public var name: String
}

public struct MoveHistoryCardRef: Codable, Equatable, Sendable {
    /// Short code such as 7♠.
    public var card: String
    public var faceUp: Bool
}

public struct MoveHistoryPileSnapshot: Codable, Equatable, Sendable {
    public var index: Int
    public var kind: String
    public var name: String
    public var cards: [MoveHistoryCardRef]
}

public struct MoveHistoryGameRef: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
}

/// One step of the active (net) path. Undone steps are not on the undo stack, so they never appear.
public struct MoveHistoryEntry: Codable, Equatable, Sendable {
    public var index: Int
    /// Stable action name: transfer, stockDeal, redeal, pairRemove, singleRemove, accordion.
    public var action: String
    /// Short codes of the cards the player moved, removed, or dealt, bottom first.
    public var cards: [String]
    public var fromPile: MoveHistoryPileRef?
    public var toPile: MoveHistoryPileRef?
    /// Cards that were face down before this step and face up after it.
    public var revealedCards: [String]
    public var completedSuits: Int
    public var won: Bool
    /// The whole line as shown in the list, without the leading number.
    public var description: String
}

/// The move history of the current deal, localized once and rendered as text, JSON, or CSV.
public struct MoveHistoryReport: Codable, Equatable, Sendable {
    public static let schemaVersion = 1

    public var schemaVersion: Int
    public var language: String
    public var game: MoveHistoryGameRef
    /// Player-facing deal number. In this app the deal number is the shuffle seed.
    public var seed: Int
    public var dealNumber: Int
    public var distribution: MoveHistoryDistribution
    public var distributionLabel: String
    public var status: MoveHistoryStatus
    public var statusLabel: String
    public var elapsedSeconds: Int
    public var elapsed: String
    public var netMoveCount: Int
    public var undoCount: Int
    public var initialLayout: [MoveHistoryPileSnapshot]
    public var moves: [MoveHistoryEntry]
}

public enum MoveHistory {
    // MARK: Building

    /// Builds the report from the active undo stack, which holds exactly the net path:
    /// an undo pops the step onto the redo stack, and a new move drops the redo branch.
    public static func report(
        game: PlayableGame,
        undoCount: Int,
        elapsedSeconds: Double,
        knownSolvable: Bool,
        language: CatalogLanguage
    ) -> MoveHistoryReport {
        let layout = game.layout
        let path = game.history.undoStack
        let initialPiles = path.first?.checkpointBefore?.piles ?? game.state.piles
        let initial = initialPiles.enumerated().map { index, pile in
            MoveHistoryPileSnapshot(
                index: index,
                kind: pile.kind.rawValue,
                name: pileName(pile, language: language),
                cards: pile.cards.map { MoveHistoryCardRef(card: code($0), faceUp: $0.faceUp) }
            )
        }
        var entries: [MoveHistoryEntry] = []
        for (offset, move) in path.enumerated() {
            guard let before = move.checkpointBefore else { continue }
            let after = move.checkpointAfter ?? before
            entries.append(entry(
                number: offset + 1,
                move: move,
                before: before,
                after: after,
                layout: layout,
                language: language
            ))
        }
        let distribution: MoveHistoryDistribution = knownSolvable ? .knownSolvable : .other
        let status: MoveHistoryStatus = game.state.won ? .won : .inProgress
        let seconds = elapsedSeconds.isFinite ? Int(min(max(0, elapsedSeconds), 1e9).rounded(.down)) : 0
        return MoveHistoryReport(
            schemaVersion: MoveHistoryReport.schemaVersion,
            language: language.rawValue,
            game: MoveHistoryGameRef(
                id: game.metadata.id,
                name: StringCatalog.text("game.\(game.metadata.id).name", language)
            ),
            seed: game.state.dealNumber,
            dealNumber: game.state.dealNumber,
            distribution: distribution,
            distributionLabel: distribution.localizedName(language),
            status: status,
            statusLabel: status.localizedName(language),
            elapsedSeconds: seconds,
            elapsed: clock(seconds),
            netMoveCount: entries.count,
            undoCount: max(0, undoCount),
            initialLayout: initial,
            moves: entries
        )
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    static func code(_ card: Card) -> String {
        "\(card.rank.symbol)\(card.suit.symbol)"
    }

    /// Localized pile name. Uses the same names as hints, plus the labels hints never show.
    public static func pileName(_ pile: Pile, language: CatalogLanguage) -> String {
        let label = pile.label
        let known = PileTitle.localized(label, language: language)
        if known != label { return known }
        switch label {
        case "Foundation": return StringCatalog.text("history.pile.foundation", language)
        case "Redeal": return StringCatalog.text("history.pile.redeal", language)
        case "Aces": return StringCatalog.text("history.pile.aces", language)
        default: break
        }
        let numbered: [(String, String)] = [
            ("Pile ", "history.pile.pile"),
            ("Place ", "history.pile.place"),
            ("Cell ", "history.pile.cell"),
            ("Card ", "history.pile.card"),
            ("Row ", "history.pile.row"),
            ("Reserve ", "history.pile.reserve")
        ]
        for (prefix, key) in numbered where label.hasPrefix(prefix) {
            if let number = Int(label.dropFirst(prefix.count)) {
                return StringCatalog.format(key, language, number)
            }
        }
        return label
    }

    private static func ref(_ index: Int, _ piles: [Pile], language: CatalogLanguage) -> MoveHistoryPileRef? {
        guard piles.indices.contains(index) else { return nil }
        let pile = piles[index]
        return MoveHistoryPileRef(index: index, kind: pile.kind.rawValue, name: pileName(pile, language: language))
    }

    /// Card ids mapped to (pile index, position, card).
    /// Card id to pile index.
    private static func positions(_ piles: [Pile]) -> [Int: Int] {
        var map: [Int: Int] = [:]
        for (pileIndex, pile) in piles.enumerated() {
            for card in pile.cards {
                map[card.id] = pileIndex
            }
        }
        return map
    }

    private static func talonIndices(_ piles: [Pile], layout: LayoutMap) -> Set<Int> {
        var set = Set(layout.talon.filter { piles.indices.contains($0) })
        for (index, pile) in piles.enumerated() where pile.kind == .talon { set.insert(index) }
        return set
    }

    private static func entry(
        number: Int,
        move: Move,
        before: StateCheckpoint,
        after: StateCheckpoint,
        layout: LayoutMap,
        language: CatalogLanguage
    ) -> MoveHistoryEntry {
        let afterPos = positions(after.piles)
        var afterCards: [Int: Card] = [:]
        for pile in after.piles { for card in pile.cards { afterCards[card.id] = card } }
        var revealed = before.piles.flatMap(\.cards).filter { card in
            !card.faceUp && (afterCards[card.id]?.faceUp ?? false)
        }.map(code)

        // A suit is complete when a foundation newly holds a finished suit: King down to Ace
        // (Spider) or Ace up to King (Klondike-style foundations).
        var completed = 0
        for foundation in layout.foundations where after.piles.indices.contains(foundation) {
            let now = after.piles[foundation].cards
            let was = before.piles.indices.contains(foundation) ? before.piles[foundation].cards : []
            if isFinishedSuit(now) && !isFinishedSuit(was) { completed += 1 }
        }

        var action = ""
        var cards: [String] = []
        var from: MoveHistoryPileRef?
        var to: MoveHistoryPileRef?
        var head = ""

        switch move.action {
        case .transfer(let source, let destination, let count):
            action = "transfer"
            let moving = before.piles.indices.contains(source) ? before.piles[source].suffix(count) : []
            cards = moving.map(code)
            from = ref(source, before.piles, language: language)
            to = ref(destination, before.piles, language: language)
            head = "\(stackText(moving)) · \(from?.name ?? "") → \(to?.name ?? "")"
        case .stockDeal:
            let talons = talonIndices(before.piles, layout: layout)
            let talon = talons.sorted().first
            // Cards that left the stock, and cards that went back to it on a recycle.
            var dealt: [Card] = []
            var returned: [Card] = []
            var returnedFrom: Int?
            for (pileIndex, pile) in before.piles.enumerated() {
                for card in pile.cards {
                    guard let now = afterPos[card.id], now != pileIndex else { continue }
                    if talons.contains(pileIndex) {
                        dealt.append(afterCards[card.id] ?? card)
                    } else if talons.contains(now) {
                        returned.append(card)
                        if returnedFrom == nil { returnedFrom = pileIndex }
                    }
                }
            }
            let recycling = dealt.isEmpty && !returned.isEmpty
            let shuffleRedeal = dealt.isEmpty && returned.isEmpty
            action = recycling ? "redeal" : "stockDeal"
            cards = (recycling ? returned : dealt).map(code)
            if let talon { from = ref(talon, before.piles, language: language) }
            if recycling {
                if let returnedFrom { from = ref(returnedFrom, before.piles, language: language) }
                if let talon { to = ref(talon, after.piles, language: language) }
            } else if let target = dealt.first.flatMap({ afterPos[$0.id] }) {
                to = ref(target, after.piles, language: language)
            }
            let verb: String
            switch move.label {
            case "Turn the waste": verb = StringCatalog.text("history.turnWaste", language)
            case "Deal a card": verb = StringCatalog.text("history.dealCard", language)
            case "Deal a row": verb = StringCatalog.text("history.dealRow", language)
            case "Redeal", "Redeal the gaps": verb = StringCatalog.text("history.redeal", language)
            default:
                if recycling {
                    verb = StringCatalog.text("history.turnWaste", language)
                } else if shuffleRedeal {
                    verb = StringCatalog.text("history.redeal", language)
                } else {
                    verb = StringCatalog.text("history.dealStock", language)
                }
            }
            head = cards.isEmpty ? verb : "\(verb) \(cards.joined(separator: " "))"
            if let from, let to, from.index != to.index {
                head += " · \(from.name) → \(to.name)"
            }
        case .pairRemove(let first, let second):
            action = "pairRemove"
            let a = before.piles.indices.contains(first) ? before.piles[first].top : nil
            let b = before.piles.indices.contains(second) ? before.piles[second].top : nil
            cards = [a, b].compactMap { $0 }.map(code)
            from = ref(first, before.piles, language: language)
            to = ref(second, before.piles, language: language)
            head = StringCatalog.format("history.pairRemove", language, cards.joined(separator: " + "))
            if let from, let to {
                head += " · " + (from.index == to.index ? from.name : "\(from.name) + \(to.name)")
            }
        case .singleRemove(let pile):
            action = "singleRemove"
            let card = before.piles.indices.contains(pile) ? before.piles[pile].top : nil
            cards = card.map { [code($0)] } ?? []
            from = ref(pile, before.piles, language: language)
            head = StringCatalog.format("history.singleRemove", language, cards.joined(separator: " "))
            if let from { head += " · \(from.name)" }
        case .accordion(let fromIndex, let toIndex):
            action = "accordion"
            let rowIndex = layout.tableau.first ?? 0
            let row = before.piles.indices.contains(rowIndex) ? before.piles[rowIndex].cards : []
            let moving = row.indices.contains(fromIndex) ? row[fromIndex] : nil
            let covered = row.indices.contains(toIndex) ? row[toIndex] : nil
            cards = moving.map { [code($0)] } ?? []
            from = ref(rowIndex, before.piles, language: language)
            if let discard = layout.foundations.first { to = ref(discard, before.piles, language: language) }
            let left = moving.map { "\($0.rank.symbol)\($0.suit.symbol)" } ?? ""
            let right = covered.map { "\($0.rank.symbol)\($0.suit.symbol)" } ?? ""
            head = StringCatalog.format("history.accordion", language, left, fromIndex + 1, right, toIndex + 1)
        }

        // A dealt card that arrives face up is already named in the line; only mention other reveals.
        if action == "stockDeal" {
            revealed.removeAll { cards.contains($0) }
        }
        var notes: [String] = []
        if !revealed.isEmpty {
            let key = revealed.count == 1 ? "history.revealed.one" : "history.revealed.many"
            notes.append(StringCatalog.format(key, language, revealed.joined(separator: " ")))
        }
        if completed == 1 {
            notes.append(StringCatalog.text("history.completedSuit.one", language))
        } else if completed > 1 {
            notes.append(StringCatalog.format("history.completedSuit.many", language, completed))
        }
        if after.won && !before.won {
            notes.append(StringCatalog.text("history.wonNote", language))
        }
        let description = notes.isEmpty ? head : "\(head) (\(notes.joined(separator: ", ")))"
        return MoveHistoryEntry(
            index: number,
            action: action,
            cards: cards,
            fromPile: from,
            toPile: to,
            revealedCards: revealed,
            completedSuits: completed,
            won: after.won && !before.won,
            description: description
        )
    }

    static func isFinishedSuit(_ cards: [Card]) -> Bool {
        guard cards.count == 13, let first = cards.first, let last = cards.last else { return false }
        guard cards.allSatisfy({ $0.suit == first.suit }) else { return false }
        if RulePrimitives.isCompleteSuit(cards) { return true }
        guard first.rank == .ace, last.rank == .king else { return false }
        for (offset, card) in cards.enumerated() where card.rank.rawValue != Rank.ace.rawValue + offset {
            return false
        }
        return true
    }

    /// 7♠ for one card, 7♠–5♠ for a run, otherwise every card in order.
    static func stackText(_ cards: [Card]) -> String {
        guard let first = cards.first, let last = cards.last else { return "" }
        if cards.count == 1 { return code(first) }
        let run = zip(cards, cards.dropFirst()).allSatisfy { upper, lower in
            upper.suit == lower.suit && upper.rank.rawValue == lower.rank.rawValue + 1
        }
        if run { return "\(code(first))–\(code(last))" }
        return cards.map(code).joined(separator: " ")
    }

    // MARK: Rendering

    /// Clean plain text / Markdown, ready to paste into a chat or hand to an AI.
    public static func copyText(_ report: MoveHistoryReport, language: CatalogLanguage) -> String {
        func line(_ key: String, _ value: String) -> String {
            "**\(StringCatalog.text(key, language)):** \(value)"
        }
        var lines: [String] = []
        lines.append("## \(StringCatalog.text("history.title", language))")
        lines.append(line("history.game", "\(report.game.name) (\(report.game.id))"))
        lines.append(line("history.seed", String(report.dealNumber)))
        lines.append(line("history.distribution", report.distributionLabel))
        lines.append(line("history.status", report.statusLabel))
        lines.append(line("history.time", report.elapsed))
        lines.append(line("history.netMoves", String(report.netMoveCount)))
        lines.append(line("history.undos", String(report.undoCount)))
        lines.append("")
        if report.moves.isEmpty {
            lines.append(StringCatalog.text("history.empty", language))
        } else {
            for move in report.moves {
                lines.append("\(move.index). \(move.description)")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func jsonData(_ report: MoveHistoryReport) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(report)
        data.append(0x0A)
        return data
    }

    /// RFC 4180 CSV: CRLF line ends, fields with comma, quote, or line break quoted, quotes doubled.
    /// A UTF-8 BOM lets Numbers and Excel read the accents.
    public static func csvText(_ report: MoveHistoryReport, language: CatalogLanguage) -> String {
        let headerKeys = [
            "history.csv.move", "history.csv.game", "history.csv.seed", "history.csv.distribution",
            "history.csv.action", "history.csv.cards", "history.csv.fromPile", "history.csv.toPile",
            "history.csv.revealedCard", "history.csv.description"
        ]
        var rows: [[String]] = [headerKeys.map { StringCatalog.text($0, language) }]
        for move in report.moves {
            rows.append([
                String(move.index),
                report.game.id,
                String(report.dealNumber),
                report.distributionLabel,
                move.action,
                move.cards.joined(separator: " "),
                move.fromPile?.name ?? "",
                move.toPile?.name ?? "",
                move.revealedCards.joined(separator: " "),
                move.description
            ])
        }
        let body = rows.map { $0.map(csvField).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
        return "\u{FEFF}" + body
    }

    static func csvField(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") else {
            return value
        }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Default file name, such as spider-4-deal-5519-moves.json.
    public static func defaultFileName(gameID: String, dealNumber: Int, fileExtension: String) -> String {
        let safe = gameID.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "-" }
        return "\(String(safe))-deal-\(dealNumber)-moves.\(fileExtension)"
    }
}
