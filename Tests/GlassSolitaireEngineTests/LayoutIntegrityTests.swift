import Testing
@testable import GlassSolitaireEngine

/// Layout indices are the slot numbers the table draws. A switch from a wide game to a
/// narrow one used to leave the old slot numbers in place for one frame.
private func deal(_ id: String, number: Int) throws -> PlayableGame {
    try #require(GameCatalog.make(id: id, dealNumber: number))
}

private func everyGame(dealNumber: Int) throws -> [PlayableGame] {
    try GameCatalog.allMetadata.map { try deal($0.id, number: dealNumber) }
}

@Test func everyRegisteredGameKeepsLayoutIndicesInsideItsPiles() throws {
    for number in [1, 2, 19] {
        for game in try everyGame(dealNumber: number) {
            let piles = game.state.piles
            #expect(game.layout.isConsistent(pileCount: piles.count))
            #expect(game.layout.indicesOutside(pileCount: piles.count).isEmpty)
            for (index, pile) in piles.enumerated() {
                #expect(pile.id == index)
                #expect(piles.indices.contains(pile.id))
            }
            let cards = game.state.allCards
            #expect(cards.count == game.metadata.decks * 52)
            #expect(Set(cards.map(\.id)).count == cards.count)
            #expect(game.state.moveCount == 0)
            #expect(!game.state.won)
        }
    }
}

@Test func redealDoesNotChangeThePileIndexSpace() throws {
    for meta in GameCatalog.allMetadata {
        let first = try deal(meta.id, number: 1)
        let second = try deal(meta.id, number: 4)
        #expect(first.state.piles.count == second.state.piles.count)
        #expect(first.layout == second.layout)
        #expect(first.layout.referencedPiles.allSatisfy { second.state.piles.indices.contains($0) })
    }
}

@Test func switchingFromTheLargestPileCountToTheSmallestRejectsStaleSlots() throws {
    let games = try everyGame(dealNumber: 1)
    let widest = try #require(games.max { $0.state.piles.count < $1.state.piles.count })
    let narrowest = try #require(games.min { $0.state.piles.count < $1.state.piles.count })
    #expect(widest.metadata.id != narrowest.metadata.id)
    #expect(widest.state.piles.count > narrowest.state.piles.count)

    let fresh = try deal(narrowest.metadata.id, number: widest.state.dealNumber)
    #expect(fresh.layout.isConsistent(pileCount: fresh.state.piles.count))

    let staleSlots = widest.layout.referencedPiles
    let rejected = staleSlots.filter { !fresh.state.piles.indices.contains($0) }
    #expect(!rejected.isEmpty)
    #expect(rejected.allSatisfy { $0 >= fresh.state.piles.count })
    #expect(fresh.layout.referencedPiles.allSatisfy { fresh.state.piles.indices.contains($0) })
}

@Test func switchingBetweenEveryPairKeepsTheNewLayoutInsideItsPiles() throws {
    let opened = try everyGame(dealNumber: 1)
    let switched = try everyGame(dealNumber: 3)
    #expect(opened.count == GameCatalog.allMetadata.count)
    #expect(opened.count >= 2)
    for previous in opened {
        for next in switched where next.metadata.id != previous.metadata.id {
            #expect(next.layout.isConsistent(pileCount: next.state.piles.count))
            let stale = previous.layout.indicesOutside(pileCount: next.state.piles.count)
            #expect(stale.allSatisfy { !next.state.piles.indices.contains($0) })
            if previous.state.piles.count > next.state.piles.count {
                #expect(!stale.isEmpty)
            }
            #expect(next.layout.referencedPiles.allSatisfy { next.state.piles.indices.contains($0) })
        }
    }
}
