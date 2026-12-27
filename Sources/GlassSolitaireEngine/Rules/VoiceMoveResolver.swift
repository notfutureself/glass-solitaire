import Foundation

/// A card as a player names it: "seven of hearts", "sete de copas", "7♥", "red seven".
public struct VoiceCardDescriptor: Equatable, Sendable {
    public var rank: Rank?
    public var suit: Suit?
    /// True for red, false for black, nil when no color was said.
    public var isRed: Bool?

    public init(rank: Rank? = nil, suit: Suit? = nil, isRed: Bool? = nil) {
        self.rank = rank
        self.suit = suit
        self.isRed = isRed
    }

    public func matches(_ card: Card) -> Bool {
        if let rank, card.rank != rank { return false }
        if let suit, card.suit != suit { return false }
        if let isRed, card.suit.isRed != isRed { return false }
        return rank != nil || suit != nil || isRed != nil
    }
}

/// A pile as a player names it: "column 3", "coluna 3", "foundation", "fundação de copas", "free cell 2".
public struct VoicePileDescriptor: Equatable, Sendable {
    public enum Role: Equatable, Sendable {
        case column
        case foundation
        case freeCell
        case reserve
        case waste
        case stock
    }

    public var role: Role
    /// 1-based number as shown in the pile title ("Column 3"), when one was said.
    public var number: Int?
    public var suit: Suit?

    public init(role: Role, number: Int? = nil, suit: Suit? = nil) {
        self.role = role
        self.number = number
        self.suit = suit
    }
}

/// What resolving a spoken or typed command produced.
public enum VoiceMoveResolution: Equatable, Sendable {
    /// Exactly one legal move matches. It is always one of the engine's legal moves.
    case move(Move)
    /// Several legal moves match; the caller asks which one.
    case ambiguous([Move])
    /// The player asked for a hint without asking to play it.
    case showHint
    /// The command was understood, but no legal move matches it now.
    case noLegalMove
    /// The named card is on the table but face down.
    case faceDown(VoiceCardDescriptor)
    /// The deal is already won.
    case won
    /// The words could not be read as a command.
    case notUnderstood
}

/// Glass Solitaire voice play: turns an English or Brazilian Portuguese command into one legal move.
///
/// The resolver never invents a move. It reads the cards and piles named in the command, then keeps
/// only the moves the engine already lists as legal for the current position.
public enum VoiceMoveResolver {
    public static func resolve(_ command: String, in game: PlayableGame) -> VoiceMoveResolution {
        let tokens = tokenize(command)
        guard !tokens.isEmpty else { return .notUnderstood }
        if game.state.won { return .won }

        let legal = game.proposedMoves().filter { game.isLegal($0) }

        if isHintRequest(tokens) {
            if isPlayHintRequest(tokens) {
                guard let hint = game.hint(), game.isLegal(hint) else { return .noLegalMove }
                return .move(hint)
            }
            return .showHint
        }

        let parsed = parse(tokens)

        let onlyStockPiles = parsed.piles.allSatisfy { $0.role == .stock }
        let asksForStock = parsed.wantsStock || parsed.piles.contains { $0.role == .stock }
        if asksForStock, parsed.cards.isEmpty, onlyStockPiles, parsed.positions.isEmpty {
            let stock = legal.filter { $0.action == .stockDeal }
            return stock.first.map { .move($0) } ?? .noLegalMove
        }

        guard !parsed.cards.isEmpty || !parsed.piles.isEmpty || parsed.wantsRemoval || parsed.wantsPair else {
            return .notUnderstood
        }

        var candidates = legal.filter { move in
            matches(move, parsed: parsed, game: game)
        }

        // Same source and destination with different stack sizes: dragging a card moves the whole
        // face-up stack that starts there, so keep the largest count unless the player said "only".
        candidates = collapseStackSizes(candidates, singleOnly: parsed.singleCardOnly)

        if candidates.count == 1 { return .move(candidates[0]) }
        if candidates.count > 1 { return .ambiguous(candidates) }

        if let card = parsed.cards.first, isFaceDown(card, in: game.state) {
            return .faceDown(card)
        }
        return .noLegalMove
    }

    // MARK: - Tokens

    static func tokenize(_ raw: String) -> [String] {
        var text = raw.lowercased()
        let symbols: [(String, String)] = [
            ("♣", " clubs "), ("♦", " diamonds "), ("♥", " hearts "), ("♠", " spades "),
            ("♧", " clubs "), ("♢", " diamonds "), ("♡", " hearts "), ("♤", " spades "),
        ]
        for (symbol, word) in symbols {
            text = text.replacingOccurrences(of: symbol, with: word)
        }
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "pt_BR"))
        var cleaned = ""
        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                cleaned.unicodeScalars.append(scalar)
            } else {
                cleaned.append(" ")
            }
        }
        var tokens = cleaned.split(separator: " ").map(String.init)
        // "7h" / "7c" shorthand is not used; split glued digits and letters such as "7copas".
        tokens = tokens.flatMap { token -> [String] in
            guard token.contains(where: \.isNumber), token.contains(where: \.isLetter) else { return [token] }
            var parts: [String] = []
            var current = ""
            var currentIsNumber: Bool?
            for character in token {
                let isNumber = character.isNumber
                if let flag = currentIsNumber, flag != isNumber {
                    parts.append(current)
                    current = ""
                }
                current.append(character)
                currentIsNumber = isNumber
            }
            if !current.isEmpty { parts.append(current) }
            return parts
        }
        return tokens
    }

    static let rankWords: [String: Rank] = [
        "ace": .ace, "as": .ace,
        "jack": .jack, "valete": .jack,
        "queen": .queen, "dama": .queen, "rainha": .queen,
        "king": .king, "rei": .king,
        "two": Rank(rawValue: 2)!, "dois": Rank(rawValue: 2)!, "duas": Rank(rawValue: 2)!,
        "three": Rank(rawValue: 3)!, "tres": Rank(rawValue: 3)!,
        "four": Rank(rawValue: 4)!, "quatro": Rank(rawValue: 4)!,
        "five": Rank(rawValue: 5)!, "cinco": Rank(rawValue: 5)!,
        "six": Rank(rawValue: 6)!, "seis": Rank(rawValue: 6)!,
        "seven": Rank(rawValue: 7)!, "sete": Rank(rawValue: 7)!,
        "eight": Rank(rawValue: 8)!, "oito": Rank(rawValue: 8)!,
        "nine": Rank(rawValue: 9)!, "nove": Rank(rawValue: 9)!,
        "ten": Rank(rawValue: 10)!, "dez": Rank(rawValue: 10)!,
    ]

    static let suitWords: [String: Suit] = [
        "clubs": .clubs, "club": .clubs, "paus": .clubs,
        "diamonds": .diamonds, "diamond": .diamonds, "ouros": .diamonds, "ouro": .diamonds,
        "hearts": .hearts, "heart": .hearts, "copas": .hearts, "copa": .hearts,
        "spades": .spades, "spade": .spades, "espadas": .spades, "espada": .spades,
    ]

    static let colorWords: [String: Bool] = [
        "red": true, "vermelho": true, "vermelha": true,
        "black": false, "preto": false, "preta": false,
    ]

    static let numberWords: [String: Int] = [
        "one": 1, "um": 1, "uma": 1, "first": 1, "primeira": 1, "primeiro": 1,
        "two": 2, "dois": 2, "duas": 2, "second": 2, "segunda": 2, "segundo": 2,
        "three": 3, "tres": 3, "third": 3, "terceira": 3,
        "four": 4, "quatro": 4, "fourth": 4, "quarta": 4,
        "five": 5, "cinco": 5, "fifth": 5, "quinta": 5,
        "six": 6, "seis": 6, "sixth": 6, "sexta": 6,
        "seven": 7, "sete": 7, "seventh": 7, "setima": 7,
        "eight": 8, "oito": 8, "eighth": 8, "oitava": 8,
        "nine": 9, "nove": 9, "ninth": 9, "nona": 9,
        "ten": 10, "dez": 10, "tenth": 10, "decima": 10,
        "eleven": 11, "onze": 11, "twelve": 12, "doze": 12, "thirteen": 13, "treze": 13,
    ]

    static func number(_ token: String) -> Int? {
        if let value = Int(token) { return value }
        return numberWords[token]
    }

    static func rank(_ token: String) -> Rank? {
        if let value = Int(token), (1...13).contains(value) { return Rank(rawValue: value) }
        return rankWords[token]
    }

    // MARK: - Parsing

    enum Mention: Equatable {
        case card(VoiceCardDescriptor)
        case pile(VoicePileDescriptor)
        /// Accordion position: "card 5" / "carta 5".
        case position(Int)
    }

    struct Parsed {
        var mentions: [(mention: Mention, role: Role)] = []
        var cards: [VoiceCardDescriptor] = []
        var piles: [VoicePileDescriptor] = []
        var positions: [Int] = []
        var wantsStock = false
        var wantsPair = false
        var wantsRemoval = false
        var singleCardOnly = false

        enum Role { case source, destination }
    }

    static let destinationMarkers: Set<String> = [
        "onto", "on", "to", "into", "over", "upon",
        "sobre", "para", "pra", "pro", "ate", "em", "no", "na", "cima",
    ]
    static let sourceMarkers: Set<String> = ["from", "da", "do", "das", "dos"]

    static func isHintRequest(_ tokens: [String]) -> Bool {
        tokens.contains("hint") || tokens.contains("dica")
    }

    static func isPlayHintRequest(_ tokens: [String]) -> Bool {
        let play: Set<String> = ["play", "apply", "do", "use", "jogar", "joga", "jogue", "aplicar", "aplica", "fazer", "faz", "usar", "usa"]
        return tokens.contains { play.contains($0) }
    }

    static func parse(_ tokens: [String]) -> Parsed {
        var parsed = Parsed()
        let stockWords: Set<String> = ["draw", "comprar", "compra", "compre", "puxar", "puxa"]
        if tokens.contains(where: { stockWords.contains($0) }) { parsed.wantsStock = true }
        if tokens.contains("deal"), tokens.contains("stock") || tokens.contains("talon") { parsed.wantsStock = true }
        if tokens.contains("virar"), tokens.contains("monte") { parsed.wantsStock = true }
        if tokens.contains("proxima"), tokens.contains("carta") { parsed.wantsStock = true }
        if tokens.contains("next"), tokens.contains("card"), tokens.count <= 4 { parsed.wantsStock = true }
        if tokens.contains("pair") || tokens.contains("par") { parsed.wantsPair = true }
        let removal: Set<String> = ["remove", "discard", "remover", "remova", "descartar", "descarte", "tirar", "tira"]
        if tokens.contains(where: { removal.contains($0) }) { parsed.wantsRemoval = true }
        if tokens.contains("only") || tokens.contains("so") || tokens.contains("apenas") || tokens.contains("somente") {
            parsed.singleCardOnly = true
        }

        var index = 0
        var sawDestinationMarker = false
        var sawSourceMarker = false
        var mentionCount = 0

        func role() -> Parsed.Role {
            if sawDestinationMarker { return .destination }
            if sawSourceMarker { return .source }
            return mentionCount == 0 ? .source : .destination
        }

        while index < tokens.count {
            let token = tokens[index]

            if destinationMarkers.contains(token) {
                sawDestinationMarker = true
                sawSourceMarker = false
                index += 1
                continue
            }
            if sourceMarkers.contains(token) {
                sawSourceMarker = true
                sawDestinationMarker = false
                index += 1
                continue
            }

            // Piles.
            if let (pile, consumed) = parsePile(tokens, at: index) {
                parsed.mentions.append((.pile(pile), role()))
                parsed.piles.append(pile)
                mentionCount += 1
                sawDestinationMarker = false
                sawSourceMarker = false
                index += consumed
                continue
            }

            // Accordion positions: "card 5" / "carta 5".
            if token == "card" || token == "carta", index + 1 < tokens.count, let position = number(tokens[index + 1]),
               !(index + 2 < tokens.count && (tokens[index + 2] == "of" || tokens[index + 2] == "de")) {
                parsed.mentions.append((.position(position), role()))
                parsed.positions.append(position)
                mentionCount += 1
                sawDestinationMarker = false
                sawSourceMarker = false
                index += 2
                continue
            }

            // Cards.
            if let (card, consumed) = parseCard(tokens, at: index) {
                parsed.mentions.append((.card(card), role()))
                parsed.cards.append(card)
                mentionCount += 1
                sawDestinationMarker = false
                sawSourceMarker = false
                index += consumed
                continue
            }

            index += 1
        }
        return parsed
    }

    static func parsePile(_ tokens: [String], at index: Int) -> (VoicePileDescriptor, Int)? {
        let token = tokens[index]
        let next = index + 1 < tokens.count ? tokens[index + 1] : nil
        let after = index + 2 < tokens.count ? tokens[index + 2] : nil

        func withNumber(_ role: VoicePileDescriptor.Role, consumedBase: Int) -> (VoicePileDescriptor, Int) {
            let numberIndex = index + consumedBase
            if numberIndex < tokens.count, let value = number(tokens[numberIndex]),
               !(numberIndex + 1 < tokens.count && suitWords[tokens[numberIndex + 1]] != nil && Int(tokens[numberIndex]) == nil && false) {
                // A number word that is followed by "of <suit>" is a card, not a pile number.
                if numberIndex + 1 < tokens.count, tokens[numberIndex + 1] == "of" || tokens[numberIndex + 1] == "de",
                   numberIndex + 2 < tokens.count, suitWords[tokens[numberIndex + 2]] != nil {
                    return (VoicePileDescriptor(role: role), consumedBase)
                }
                return (VoicePileDescriptor(role: role, number: value), consumedBase + 1)
            }
            if numberIndex < tokens.count, let suit = suitWords[tokens[numberIndex]] {
                return (VoicePileDescriptor(role: role, suit: suit), consumedBase + 1)
            }
            if numberIndex + 1 < tokens.count, tokens[numberIndex] == "de" || tokens[numberIndex] == "of",
               let suit = suitWords[tokens[numberIndex + 1]] {
                return (VoicePileDescriptor(role: role, suit: suit), consumedBase + 2)
            }
            return (VoicePileDescriptor(role: role), consumedBase)
        }

        switch token {
        case "column", "columns", "coluna", "colunas", "pile", "pilha":
            return withNumber(.column, consumedBase: 1)
        case "pyramid", "piramide", "peak", "pico":
            return withNumber(.column, consumedBase: 1)
        case "foundation", "foundations", "fundacao", "fundacoes":
            return withNumber(.foundation, consumedBase: 1)
        case "freecell":
            return withNumber(.freeCell, consumedBase: 1)
        case "free" where next == "cell" || next == "cells":
            return withNumber(.freeCell, consumedBase: 2)
        case "celula" where next == "livre" || next == "livres":
            return withNumber(.freeCell, consumedBase: 2)
        case "reserve", "reserves", "reserva":
            return withNumber(.reserve, consumedBase: 1)
        case "waste", "discard", "descarte", "lixo":
            return (VoicePileDescriptor(role: .waste), 1)
        case "stock", "talon", "monte":
            return (VoicePileDescriptor(role: .stock), 1)
        default:
            _ = after
            return nil
        }
    }

    static func parseCard(_ tokens: [String], at index: Int) -> (VoiceCardDescriptor, Int)? {
        let token = tokens[index]
        let next = index + 1 < tokens.count ? tokens[index + 1] : nil
        let after = index + 2 < tokens.count ? tokens[index + 2] : nil

        // "red seven" / "sete vermelho"
        if let isRed = colorWords[token], let next, let rank = rank(next), suitWords[next] == nil {
            return (VoiceCardDescriptor(rank: rank, isRed: isRed), 2)
        }

        guard let rank = rank(token) else {
            // Bare suit after nothing? Not a card by itself.
            return nil
        }
        // A bare digit that is a pile number was consumed by parsePile. A bare rank is a card.
        if let next, next == "of" || next == "de", let after, let suit = suitWords[after] {
            return (VoiceCardDescriptor(rank: rank, suit: suit), 3)
        }
        if let next, let suit = suitWords[next] {
            return (VoiceCardDescriptor(rank: rank, suit: suit), 2)
        }
        if let next, let isRed = colorWords[next] {
            return (VoiceCardDescriptor(rank: rank, isRed: isRed), 2)
        }
        // "1" alone is more likely a pile number left over; still accept named ranks.
        if Int(token) == 1 { return nil }
        return (VoiceCardDescriptor(rank: rank), 1)
    }

    // MARK: - Matching

    static func matches(_ move: Move, parsed: Parsed, game: PlayableGame) -> Bool {
        let state = game.state
        let sources = parsed.mentions.filter { $0.role == .source }.map(\.mention)
        let destinations = parsed.mentions.filter { $0.role == .destination }.map(\.mention)

        switch move.action {
        case .stockDeal:
            return false

        case .transfer(let from, let to, let count):
            guard state.piles.indices.contains(from), state.piles.indices.contains(to) else { return false }
            let moving = state.piles[from].suffix(count)
            guard let moved = moving.first else { return false }
            if parsed.wantsPair { return false }
            if parsed.wantsRemoval, state.piles[to].kind != .waste, state.piles[to].label != "Discard" { return false }

            var sourceCards = sources.compactMap { if case .card(let c) = $0 { return c } else { return nil } }
            let sourcePiles = sources.compactMap { if case .pile(let p) = $0 { return p } else { return nil } }
            let destinationCards = destinations.compactMap { if case .card(let c) = $0 { return c } else { return nil } }
            let destinationPiles = destinations.compactMap { if case .pile(let p) = $0 { return p } else { return nil } }

            // Two cards with no marker between them ("pair" handled above): first is the moved card, second the destination card.
            if sourceCards.count > 1, destinationCards.isEmpty {
                // handled by order: mentions after the first default to destination, so this only happens
                // when a source marker precedes the second card.
            }
            _ = sourceCards

            for card in sources.compactMap({ if case .card(let c) = $0 { return c } else { return nil } }) {
                guard moved.faceUp, card.matches(moved) else { return false }
            }
            for pile in sourcePiles {
                guard pileMatches(pile, pileIndex: from, state: state) else { return false }
            }
            for card in destinationCards {
                guard let top = state.piles[to].top, card.matches(top) else { return false }
            }
            for pile in destinationPiles {
                guard pileMatches(pile, pileIndex: to, state: state) else { return false }
            }
            // A destination card was named but the destination is empty: not a match.
            if !destinationCards.isEmpty, state.piles[to].top == nil { return false }
            // Positions (accordion) do not apply to transfers.
            if parsed.mentions.contains(where: { if case .position = $0.mention { return true } else { return false } }) { return false }
            sourceCards = []
            return true

        case .pairRemove(let first, let second):
            guard let a = state.piles[safe: first]?.top, let b = state.piles[safe: second]?.top else { return false }
            let cards = parsed.cards
            guard cards.count == 2 else {
                if cards.count == 1, parsed.wantsPair || parsed.wantsRemoval {
                    return cards[0].matches(a) || cards[0].matches(b)
                }
                return false
            }
            return (cards[0].matches(a) && cards[1].matches(b)) || (cards[0].matches(b) && cards[1].matches(a))

        case .singleRemove(let pile):
            guard let card = state.piles[safe: pile]?.top else { return false }
            guard parsed.cards.count == 1 else { return false }
            // Removing is only implied when the player says remove/discard, or names just that card
            // and the only legal thing to do with it is remove it. Keep it to explicit removal or a lone card.
            if destinations.contains(where: { if case .pile = $0 { return true } else { return false } }) { return false }
            return parsed.cards[0].matches(card)

        case .accordion(let fromIndex, let toIndex):
            guard let row = state.piles.first?.cards else { return false }
            guard row.indices.contains(fromIndex), row.indices.contains(toIndex) else { return false }
            let sources = parsed.mentions.filter { $0.role == .source }.map(\.mention)
            let destinations = parsed.mentions.filter { $0.role == .destination }.map(\.mention)
            guard !sources.isEmpty || !destinations.isEmpty else { return false }
            for mention in sources {
                switch mention {
                case .card(let card): if !card.matches(row[fromIndex]) { return false }
                case .position(let position): if position != fromIndex + 1 { return false }
                case .pile: return false
                }
            }
            for mention in destinations {
                switch mention {
                case .card(let card): if !card.matches(row[toIndex]) { return false }
                case .position(let position): if position != toIndex + 1 { return false }
                case .pile: return false
                }
            }
            return true
        }
    }

    static func pileMatches(_ descriptor: VoicePileDescriptor, pileIndex: Int, state: GameState) -> Bool {
        guard state.piles.indices.contains(pileIndex) else { return false }
        let pile = state.piles[pileIndex]
        switch descriptor.role {
        case .column:
            let columns = state.piles.indices.filter { state.piles[$0].kind == .tableau }
            guard pile.kind == .tableau else { return false }
            guard let number = descriptor.number else { return true }
            if let labelNumber = trailingNumber(pile.label) { return labelNumber == number }
            guard let position = columns.firstIndex(of: pileIndex) else { return false }
            return position + 1 == number
        case .foundation:
            guard pile.kind == .foundation, pile.label != "Discard" else { return false }
            if let suit = descriptor.suit {
                if let pileSuit = pile.suit { return pileSuit == suit }
                return pile.label.hasSuffix(suit.name)
            }
            guard let number = descriptor.number else { return true }
            if let labelNumber = trailingNumber(pile.label) { return labelNumber == number }
            let foundations = state.piles.indices.filter { state.piles[$0].kind == .foundation && state.piles[$0].label != "Discard" }
            guard let position = foundations.firstIndex(of: pileIndex) else { return false }
            return position + 1 == number
        case .freeCell:
            guard pile.kind == .freeCell else { return false }
            guard let number = descriptor.number else { return true }
            if let labelNumber = trailingNumber(pile.label) { return labelNumber == number }
            let cells = state.piles.indices.filter { state.piles[$0].kind == .freeCell }
            guard let position = cells.firstIndex(of: pileIndex) else { return false }
            return position + 1 == number
        case .reserve:
            guard pile.kind == .reserve else { return false }
            guard let number = descriptor.number else { return true }
            if let labelNumber = trailingNumber(pile.label) { return labelNumber == number }
            let reserves = state.piles.indices.filter { state.piles[$0].kind == .reserve }
            guard let position = reserves.firstIndex(of: pileIndex) else { return false }
            return position + 1 == number
        case .waste:
            return pile.kind == .waste || pile.label == "Discard"
        case .stock:
            return pile.kind == .talon
        }
    }

    static func trailingNumber(_ label: String) -> Int? {
        let parts = label.split(separator: " ")
        guard let last = parts.last else { return nil }
        return Int(last)
    }

    static func collapseStackSizes(_ moves: [Move], singleOnly: Bool) -> [Move] {
        var groups: [String: [Move]] = [:]
        var order: [String] = []
        for move in moves {
            let key: String
            switch move.action {
            case .transfer(let from, let to, _):
                key = "t\(from)-\(to)"
            default:
                key = "m\(order.count)-\(move.action.hashValue)"
            }
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(move)
        }
        var result: [Move] = []
        for key in order {
            let group = groups[key] ?? []
            if group.count <= 1 {
                result.append(contentsOf: group)
                continue
            }
            let sorted = group.sorted { $0.count < $1.count }
            if let chosen = singleOnly ? sorted.first : sorted.last {
                result.append(chosen)
            }
        }
        // Drop exact duplicates.
        var unique: [Move] = []
        for move in result where !unique.contains(where: { $0.action == move.action }) {
            unique.append(move)
        }
        return unique
    }

    static func isFaceDown(_ descriptor: VoiceCardDescriptor, in state: GameState) -> Bool {
        var sawFaceDown = false
        var sawFaceUp = false
        for pile in state.piles {
            for card in pile.cards where descriptor.matches(card) {
                if card.faceUp { sawFaceUp = true } else { sawFaceDown = true }
            }
        }
        return sawFaceDown && !sawFaceUp
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
