import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite struct SidebarSnapshotTests {
    private func makeModel(_ name: String) -> AppModel {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-snapshot-\(name)-\(UUID().uuidString)", isDirectory: true)
        return AppModel(storeDirectory: dir)
    }

    /// The sidebar as the old computed properties produced it.
    private func expected(_ model: AppModel) -> (games: [String], categories: [String]) {
        let pool = GameCatalog.allMetadata.filter { !(model.favoritesOnly && !model.profile.isFavorite($0.id)) }
        let games: [GameMetadata]
        if model.isSearching {
            let language = model.catalogLanguage
            let entries = pool.map { GameSearchEntry.catalog($0, language: language) }
            let byID = Dictionary(pool.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            games = GameSearchEngine.rankedIDs(model.searchText, in: entries, locale: language.locale).compactMap { byID[$0] }
        } else {
            games = pool
        }
        var categories: [String] = []
        for meta in games where !categories.contains(meta.category) { categories.append(meta.category) }
        return (games.map(\.id), categories)
    }

    private func checkConsistency(_ model: AppModel, _ label: String) {
        let want = expected(model)
        #expect(model.visibleGames.map(\.id) == want.games, "\(label): games")
        #expect(model.visibleCategories == want.categories, "\(label): categories")
        for category in model.visibleCategories {
            let inCategory = want.games.filter { id in GameCatalog.allMetadata.first { $0.id == id }?.category == category }
            #expect(model.games(in: category).map(\.id) == inCategory, "\(label): \(category)")
        }
        #expect(model.games(in: "no such category").isEmpty)
        // Grouped rows together list every visible game exactly once.
        #expect(model.visibleCategories.flatMap { model.games(in: $0) }.count == model.visibleGames.count)
    }

    @Test func snapshotStaysConsistentAcrossSearchFavoritesAndLanguage() {
        let model = makeModel("consistency")
        model.setLanguage(.ptBR)
        checkConsistency(model, "initial")
        for query in ["k", "kl", "aranha", "paciencia", "a", "zzqx", "", "  ", "40 ladroes"] {
            model.searchText = query
            checkConsistency(model, "query \(query)")
        }
        model.searchText = "aranha"
        model.toggleFavorite("spider-4")
        model.favoritesOnly = true
        checkConsistency(model, "favorites only")
        model.toggleFavorite("spider-1")
        checkConsistency(model, "favorite added")
        model.toggleFavorite("spider-4")
        checkConsistency(model, "favorite removed")
        model.favoritesOnly = false
        checkConsistency(model, "favorites off")
        model.setLanguage(.en)
        checkConsistency(model, "english")
        model.searchText = "patience"
        checkConsistency(model, "english patience")
        #expect(model.visibleGames.contains { $0.id == "klondike" })
        model.setLanguage(.ptBR)
        model.searchText = "aranha"
        checkConsistency(model, "back to pt-BR")
        #expect(model.visibleGames.contains { $0.id == "spider-4" })
    }

    @Test func repeatedSidebarReadsDoNotSearchAgain() {
        let model = makeModel("reads")
        model.setLanguage(.ptBR)
        model.searchText = "a"
        let before = model.sidebarSnapshotBuildCount
        // One sidebar pass: isEmpty, categories, and games(in:) once per category.
        _ = model.visibleGames.isEmpty
        for category in model.visibleCategories {
            _ = model.games(in: category)
        }
        _ = model.visibleGames
        #expect(model.sidebarSnapshotBuildCount - before <= 1)
        let built = model.sidebarSnapshotBuildCount
        for _ in 0..<10 {
            _ = model.visibleGames
            _ = model.visibleCategories
        }
        #expect(model.sidebarSnapshotBuildCount == built)
    }

    @Test func resultsStayGroupedByCategoryWhileSearching() {
        let model = makeModel("grouped")
        model.setLanguage(.ptBR)
        model.searchText = "aranha"
        #expect(model.visibleCategories.count >= 1)
        for category in model.visibleCategories {
            #expect(model.games(in: category).allSatisfy { $0.category == category })
        }
    }
}
