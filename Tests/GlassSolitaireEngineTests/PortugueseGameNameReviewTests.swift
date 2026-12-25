import Foundation
import Testing
@testable import GlassSolitaireEngine

/// The 43 pt-BR game names approved in the December 2026 name review, keyed by game id.
private let approvedPortugueseRenames: [(id: String, name: String)] = [
        ("klondike", "Paciência Klondike"),
        ("klondike-draw3", "Paciência Klondike (3 Cartas)"),
        ("spider-1", "Paciência Spider (1 Naipe)"),
        ("spider-2", "Paciência Spider (2 Naipes)"),
        ("spider-4", "Paciência Spider (4 Naipes)"),
        ("yukon", "Yukon"),
        ("la-belle-lucie", "La Belle Lucie"),
        ("flower-garden", "Jardim das Flores"),
        ("forty-thieves", "Quarenta Ladrões"),
        ("josephine", "Josephine"),
        ("vegas-klondike", "Paciência Klondike Vegas"),
        ("easthaven", "Easthaven"),
        ("westcliff", "Westcliff"),
        ("eight-off", "Oito Fora"),
        ("spiderette", "Spiderette"),
        ("simple-simon", "Simple Simon"),
        ("golf", "Golfe"),
        ("tripeaks", "TriPeaks"),
        ("all-in-a-row", "Todas em uma Fila"),
        ("aces-up", "Ases Solitários"),
        ("moosehide", "Moosehide"),
        ("yukon-cells", "Células de Yukon"),
        ("super-flower-garden", "Super Jardim das Flores"),
        ("vineyard", "Vinhedo"),
        ("martha", "Martha"),
        ("limited", "Limitada"),
        ("unlimited", "Ilimitada"),
        ("rank-and-file", "Infantaria de linha"),
        ("midshipman", "Guarda-Marinha"),
        ("single-rail", "Trilho Único"),
        ("quadrangle", "Quadrângulo"),
        ("acme", "Ápice"),
        ("eastcliff", "Eastcliff"),
        ("westhaven", "Westhaven"),
        ("king-only-bakers-game", "Jogo do Padeiro (Só Reis)"),
        ("mrs-mop", "Sra. Mop"),
        ("relaxed-golf", "Golfe Relaxado"),
        ("dead-king-golf", "Golfe do Rei Morto"),
        ("double-golf", "Golfe Duplo"),
        ("tripeaks-open", "TriPeaks Aberto"),
        ("numerica", "Numérica"),
        ("numerica-2", "Numérica (2 Baralhos)"),
        ("peek", "Espiadinha"),
]

private func scalarsMatch(_ lhs: String, _ rhs: String) -> Bool {
    Array(lhs.unicodeScalars) == Array(rhs.unicodeScalars)
}

private func isNFC(_ text: String) -> Bool {
    Array(text.unicodeScalars) == Array(text.precomposedStringWithCanonicalMapping.unicodeScalars)
}

@Test func theFortyThreeApprovedPortugueseGameNamesAreExactAndUnique() {
    #expect(approvedPortugueseRenames.count == 43)
    #expect(Set(approvedPortugueseRenames.map(\.id)).count == 43)
    let ids = Set(GameCatalog.allMetadata.map(\.id))
    for (id, expected) in approvedPortugueseRenames {
        #expect(ids.contains(id), "unknown game \(id)")
        let actual = StringCatalog.text("game.\(id).name", .ptBR)
        #expect(scalarsMatch(actual, expected), "\(id): got \(actual), expected \(expected)")
        #expect(isNFC(actual), "\(id) is not NFC")
        #expect(isNFC(expected))
    }
    #expect(GameCatalog.allMetadata.count == 220)
    var seen: [String: String] = [:]
    for meta in GameCatalog.allMetadata {
        let name = StringCatalog.text("game.\(meta.id).name", .ptBR)
        #expect(isNFC(name), "\(meta.id) pt-BR name is not NFC")
        if let other = seen[name] {
            Issue.record("duplicate pt-BR name \(name) for \(other) and \(meta.id)")
        }
        seen[name] = meta.id
    }
    #expect(seen.count == 220)
}
