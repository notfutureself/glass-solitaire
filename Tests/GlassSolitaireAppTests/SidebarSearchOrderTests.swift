import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite struct SidebarSearchOrderTests {
    private func makeModel(_ name: String) -> AppModel {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-search-\(name)-\(UUID().uuidString)", isDirectory: true)
        return AppModel(storeDirectory: dir)
    }

    @Test func sidebarShowsAlternanciaAsTheFirstRowForAlterna() {
        let model = makeModel("alterna")
        model.setLanguage(.ptBR)
        model.searchText = "alterna"
        #expect(model.isSearching)
        #expect(model.visibleGames.first?.id == "alternation")
        // The first category header belongs to the top match, so it is the first row under it.
        #expect(model.visibleCategories.first == model.visibleGames.first?.category)
        #expect(model.visibleCategories.first.map { model.games(in: $0).first?.id } == "alternation")
        let ids = model.visibleGames.map(\.id)
        for unrelated in ["klondike", "freecell", "yukon"] {
            #expect(!ids.contains(unrelated))
        }
    }

    @Test func sidebarRanksMultiWordAndTypoQueries() {
        let model = makeModel("multi")
        model.setLanguage(.ptBR)
        model.searchText = "klondike 3"
        #expect(model.visibleGames.first?.id == "klondike-draw3")
        model.searchText = "alternacia"
        #expect(model.visibleGames.first?.id == "alternation")
        model.searchText = "ventilador teto"
        #expect(model.visibleGames.first?.id == "ceiling-fan")
    }

    @Test func emptySearchKeepsCatalogOrderAndGrouping() {
        let model = makeModel("empty")
        model.setLanguage(.ptBR)
        let all = GameCatalog.allMetadata.map(\.id)
        #expect(!model.isSearching)
        #expect(model.visibleGames.map(\.id) == all)
        model.searchText = "  "
        #expect(!model.isSearching)
        #expect(model.visibleGames.map(\.id) == all)
        var categories: [String] = []
        for meta in GameCatalog.allMetadata where !categories.contains(meta.category) {
            categories.append(meta.category)
        }
        #expect(model.visibleCategories == categories)
    }

    @Test func favoritesFilterStillAppliesWhileSearching() {
        let model = makeModel("favorites")
        model.setLanguage(.ptBR)
        model.favoritesOnly = true
        model.searchText = "alterna"
        #expect(model.visibleGames.allSatisfy { model.profile.isFavorite($0.id) })
    }
}
