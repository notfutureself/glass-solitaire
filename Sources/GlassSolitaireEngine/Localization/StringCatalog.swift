import Foundation

struct LocalizedLine: Sendable {
    var key: String
    var en: String
    var ptBR: String
}

/// Every interface string, in English and Brazilian Portuguese.
enum InterfaceCopy {
    static let lines: [LocalizedLine] = [
        LocalizedLine(key: "app.title", en: "Glass Solitaire", ptBR: "Glass Solitaire"),
        LocalizedLine(key: "browser.allGames", en: "All games", ptBR: "Todos os jogos"),
        LocalizedLine(key: "browser.favorites", en: "Favorites", ptBR: "Favoritos"),
        LocalizedLine(key: "browser.noFavorites", en: "No favorites", ptBR: "Nenhum favorito"),
        LocalizedLine(key: "browser.noFavoritesDetail", en: "Star a game to keep it here.", ptBR: "Marque um jogo com estrela para guardá-lo aqui."),
        LocalizedLine(key: "browser.noMatches", en: "No matches", ptBR: "Nenhum resultado"),
        LocalizedLine(key: "browser.noMatchesDetail", en: "Try another name.", ptBR: "Tente outro nome."),
        LocalizedLine(key: "browser.search", en: "Search games", ptBR: "Buscar jogos"),
        LocalizedLine(key: "favorite.add", en: "Add favorite", ptBR: "Adicionar favorito"),
        LocalizedLine(key: "favorite.remove", en: "Remove favorite", ptBR: "Remover favorito"),
        LocalizedLine(key: "menu.play", en: "Play", ptBR: "Jogar"),
        LocalizedLine(key: "menu.rules", en: "Rules", ptBR: "Regras"),
        LocalizedLine(key: "menu.addFavorite", en: "Add Favorite", ptBR: "Adicionar favorito"),
        LocalizedLine(key: "menu.removeFavorite", en: "Remove Favorite", ptBR: "Remover favorito"),
        LocalizedLine(key: "menu.game", en: "Game", ptBR: "Jogo"),
        LocalizedLine(key: "menu.dealFromStock", en: "Deal from Stock", ptBR: "Comprar do monte"),
        LocalizedLine(key: "menu.find", en: "Find Game", ptBR: "Buscar jogo"),
        LocalizedLine(key: "menu.dealNumber", en: "Deal Number", ptBR: "Número da distribuição"),
        LocalizedLine(key: "sidebar.games", en: "Games", ptBR: "Jogos"),
        LocalizedLine(key: "sidebar.current", en: "Current Game", ptBR: "Jogo atual"),
        LocalizedLine(key: "sidebar.settings", en: "Settings", ptBR: "Ajustes"),
        LocalizedLine(key: "solver.actions", en: "Actions", ptBR: "Ações"),
        LocalizedLine(key: "solver.section", en: "Solver", ptBR: "Solucionador"),
        LocalizedLine(key: "solver.thisDeal", en: "This deal", ptBR: "Esta distribuição"),
        LocalizedLine(key: "sidebar.dealGroup", en: "Deal", ptBR: "Distribuição"),
        LocalizedLine(key: "sidebar.playGroup", en: "Play", ptBR: "Jogo"),
        LocalizedLine(key: "sidebar.infoGroup", en: "Game info", ptBR: "Informações"),
        LocalizedLine(key: "settings.appearance", en: "Appearance", ptBR: "Aparência"),
        LocalizedLine(key: "settings.play", en: "Play", ptBR: "Jogo"),
        LocalizedLine(key: "solver.warning", en: "This can take a while, and it may be slow.", ptBR: "Isso pode demorar e ser lento."),
        LocalizedLine(key: "solver.caveat", en: "Winnable means someone who can see every card, including face-down cards, can win.", ptBR: "Dá para ganhar quando alguém que vê todas as cartas, inclusive as viradas, consegue vencer."),
        LocalizedLine(key: "solver.check", en: "Check This Deal", ptBR: "Verificar esta distribuição"),
        LocalizedLine(key: "solver.mine", en: "Keep Mining", ptBR: "Deixar minerando"),
        LocalizedLine(key: "solver.mineHelp", en: "Search longer after a limit stopped the last check. You can cancel it.", ptBR: "Buscar por mais tempo depois que um limite parou a última verificação. Você pode cancelar."),
        LocalizedLine(key: "solver.mineNote", en: "The last check hit a limit, so it could not determine a result. Keep Mining searches longer and still stops at its own limit.", ptBR: "A última verificação bateu num limite, então não conseguiu determinar o resultado. Deixar minerando busca por mais tempo e ainda para no próprio limite."),
        LocalizedLine(key: "solver.cancel", en: "Cancel", ptBR: "Cancelar"),
        LocalizedLine(key: "solver.running", en: "Searching… %d positions", ptBR: "Buscando… %d posições"),
        LocalizedLine(key: "solver.winnable", en: "Winnable", ptBR: "Dá para ganhar"),
        LocalizedLine(key: "solver.unwinnable", en: "No solution from here", ptBR: "Não há solução a partir daqui"),
        LocalizedLine(key: "solver.undetermined", en: "Could not determine", ptBR: "Não consegui determinar"),
        LocalizedLine(key: "solver.automatic", en: "Automatic", ptBR: "Automático"),
        LocalizedLine(key: "solver.automaticMenu", en: "Automatic Solver", ptBR: "Solucionador automático"),
        LocalizedLine(key: "solver.automaticHelp", en: "Check in the background while you play", ptBR: "Verificar em segundo plano enquanto você joga"),
        LocalizedLine(key: "solver.asHint", en: "Use Solver as Hint", ptBR: "Usar o solucionador como dica"),
        LocalizedLine(key: "solver.asHintHelp", en: "The hint you click follows the solution found for this position", ptBR: "A dica que você pede segue a solução encontrada para esta posição"),
        LocalizedLine(key: "solver.strategy", en: "Search Method", ptBR: "Método de busca"),
        LocalizedLine(key: "solver.strategy.automatic", en: "Automatic", ptBR: "Automático"),
        LocalizedLine(key: "solver.strategy.exact", en: "Exact", ptBR: "Exata"),
        LocalizedLine(key: "solver.strategy.heuristic", en: "Heuristic", ptBR: "Heurística"),
        LocalizedLine(key: "solver.strategy.note.automatic", en: "Automatic uses the heuristic search for Spider (4 suits) and the exact search for the other games.", ptBR: "O automático usa a busca heurística no Spider (4 naipes) e a busca exata nos outros jogos."),
        LocalizedLine(key: "solver.strategy.note.exact", en: "The exact search tries every path within its limits and can prove that a position has no solution. On games with many choices, such as Spider (4 suits), it can run out of time.", ptBR: "A busca exata tenta todos os caminhos dentro dos seus limites e consegue provar que uma posição não tem solução. Em jogos com muitas escolhas, como o Spider (4 naipes), ela pode esgotar o tempo."),
        LocalizedLine(key: "solver.strategy.note.heuristic", en: "The heuristic search follows the positions that look closest to a win. It is much faster on wide games, such as Spider (4 suits), but it can miss a win that needs a move that looks worse at first. If it finds no win, that does not prove there is none.", ptBR: "A busca heurística segue as posições que parecem mais perto da vitória. Ela é bem mais rápida em jogos amplos, como o Spider (4 naipes), mas pode deixar passar uma vitória que exige uma jogada que parece pior no começo. Se ela não acha vitória, isso não prova que não existe."),
        LocalizedLine(key: "solver.unavailable", en: "Automatic solver mode is not available for this game. You can still check by hand.", ptBR: "O modo automático do solucionador não está disponível para este jogo. A verificação manual continua disponível."),
        LocalizedLine(key: "solvable.newDeal", en: "New Solvable Deal", ptBR: "Nova distribuição solucionável"),
        LocalizedLine(key: "solvable.started", en: "This deal started solvable.", ptBR: "Esta distribuição começou solucionável."),
        LocalizedLine(key: "solvable.search", en: "Find Solvable Deals", ptBR: "Buscar distribuições solucionáveis"),
        LocalizedLine(key: "solvable.find", en: "Find Solvable Deals", ptBR: "Buscar distribuições solucionáveis"),
        LocalizedLine(key: "solvable.minutes", en: "Minutes", ptBR: "Minutos"),
        LocalizedLine(key: "solvable.start", en: "Start search", ptBR: "Começar busca"),
        LocalizedLine(key: "solvable.stop", en: "Stop search", ptBR: "Parar busca"),
        LocalizedLine(key: "solvable.searching", en: "Searching deal %1$d… %2$d known", ptBR: "Buscando a distribuição %1$d… %2$d solucionáveis conhecidas"),
        LocalizedLine(key: "solvable.stopped", en: "Search stopped. %d known solvable deals.", ptBR: "Busca parada. %d distribuições solucionáveis conhecidas."),
        LocalizedLine(key: "solvable.local", en: "Finds stay on this Mac. Nothing is uploaded.", ptBR: "O que for encontrado fica neste Mac. Nada é enviado."),
        LocalizedLine(key: "solvable.count", en: "%d known solvable deals", ptBR: "%d distribuições solucionáveis conhecidas"),
        LocalizedLine(key: "solver.interrupt.title", en: "Cancel the solver?", ptBR: "Cancelar o solucionador?"),
        LocalizedLine(key: "solver.interrupt.message", en: "The solver is still running. Continuing will cancel it.", ptBR: "O solucionador ainda está em execução. Continuar vai cancelá-lo."),
        LocalizedLine(key: "solver.interrupt.confirm", en: "Continue", ptBR: "Continuar"),
        LocalizedLine(key: "solver.interrupt.cancel", en: "Go back", ptBR: "Voltar"),
        LocalizedLine(
            key: "solver.pathLost.undetermined.title",
            en: "Left the Solution Path",
            ptBR: "Saiu do caminho de solução"
        ),
        LocalizedLine(
            key: "solver.pathLost.undetermined.message",
            en: "You moved off the solution path and the solver could not determine whether this deal is still winnable.",
            ptBR: "Você saiu do caminho de solução e não foi possível prever se esta distribuição ainda é ganhável."
        ),
        LocalizedLine(
            key: "solver.pathLost.unwinnable.title",
            en: "No Longer Winnable",
            ptBR: "Jogo sem solução"
        ),
        LocalizedLine(
            key: "solver.pathLost.unwinnable.message",
            en: "You moved off the solution path and the current position is no longer winnable.",
            ptBR: "Você saiu do caminho de solução e a posição atual não é mais ganhável."
        ),
        LocalizedLine(
            key: "solver.pathLost.rewind",
            en: "Return to Last Predictable Move",
            ptBR: "Voltar ao momento anterior"
        ),
        LocalizedLine(
            key: "solver.pathLost.keepPlaying",
            en: "Keep Playing",
            ptBR: "Continuar assim"
        ),
        LocalizedLine(
            key: "solver.pathLost.ok",
            en: "OK",
            ptBR: "OK"
        ),
        LocalizedLine(key: "menu.newDealImmediate", en: "New Deal Immediately", ptBR: "Nova distribuição imediata"),
        LocalizedLine(key: "deal.confirm.newDeal.title", en: "Start a new deal?", ptBR: "Começar uma nova distribuição?"),
        LocalizedLine(key: "deal.confirm.newSolvableDeal.title", en: "Start a new solvable deal?", ptBR: "Começar uma nova distribuição solucionável?"),
        LocalizedLine(key: "deal.confirm.restartDeal.title", en: "Restart this deal?", ptBR: "Recomeçar esta distribuição?"),
        LocalizedLine(key: "deal.confirm.randomGame.title", en: "Start a random game?", ptBR: "Começar um jogo aleatório?"),
        LocalizedLine(key: "deal.confirm.newDeal.message", en: "Your current game is in progress. Press ⌃⌘N anytime to start a new deal without asking.", ptBR: "Sua partida atual está em andamento. Aperte ⌃⌘N a qualquer momento para começar uma nova distribuição sem perguntar."),
        LocalizedLine(key: "deal.confirm.newSolvableDeal.message", en: "Your current game is in progress. Starting a new solvable deal replaces it.", ptBR: "Sua partida atual está em andamento. Começar uma nova distribuição solucionável vai substituí-la."),
        LocalizedLine(key: "deal.confirm.restartDeal.message", en: "Your current game is in progress. Restarting deals this same game again from the beginning.", ptBR: "Sua partida atual está em andamento. Recomeçar distribui este mesmo jogo de novo, desde o início."),
        LocalizedLine(key: "deal.confirm.randomGame.message", en: "Your current game is in progress. Starting a random game replaces it with another game.", ptBR: "Sua partida atual está em andamento. Ao começar um jogo aleatório, ele substitui a partida atual."),
        LocalizedLine(key: "deal.confirm.dealNumber.title", en: "Go to deal %@?", ptBR: "Ir para a distribuição %@?"),
        LocalizedLine(key: "deal.confirm.dealNumber.message", en: "Your current game is in progress. Going to another deal number ends this deal.", ptBR: "Sua partida atual está em andamento. Ir para outro número de distribuição encerra esta partida."),
        LocalizedLine(key: "deal.confirm.dealNumber.confirm", en: "Go to Deal", ptBR: "Ir para a distribuição"),
        LocalizedLine(key: "deal.confirm.returnToPrevious.title", en: "Back to %@?", ptBR: "Voltar para %@?"),
        LocalizedLine(key: "deal.confirm.returnToPrevious.message", en: "Your current game is in progress. Going back ends this deal and restores the previous game.", ptBR: "Sua partida atual está em andamento. Voltar encerra esta partida e restaura o jogo anterior."),
        LocalizedLine(key: "deal.confirm.returnToPrevious.confirm", en: "Go Back", ptBR: "Voltar"),
        LocalizedLine(key: "deal.confirm.newDeal.confirm", en: "New Deal", ptBR: "Nova distribuição"),
        LocalizedLine(key: "deal.confirm.newSolvableDeal.confirm", en: "New Solvable Deal", ptBR: "Nova distribuição solucionável"),
        LocalizedLine(key: "deal.confirm.restartDeal.confirm", en: "Restart", ptBR: "Recomeçar"),
        LocalizedLine(key: "deal.confirm.randomGame.confirm", en: "Random Game", ptBR: "Jogo aleatório"),
        LocalizedLine(key: "deal.confirm.cancel", en: "Cancel", ptBR: "Cancelar"),
        LocalizedLine(key: "menu.stopSolver", en: "Stop Solver", ptBR: "Parar solucionador"),
        LocalizedLine(key: "about.menu", en: "About Glass Solitaire", ptBR: "Sobre o Glass Solitaire"),
        LocalizedLine(key: "about.original.heading", en: "Solitaire heritage & inspiration", ptBR: "Herança e inspiração"),
        LocalizedLine(key: "about.original.intro", en: "Glass Solitaire is an original Swift and Metal solitaire app for macOS, inspired by the solitaire catalog and rule heritage of PySolFC.", ptBR: "Glass Solitaire é um aplicativo original de paciência em Swift e Metal para macOS, inspirado no catálogo e na herança de regras do PySolFC."),
        LocalizedLine(key: "about.credits", en: "Solver credits", ptBR: "Créditos do solucionador"),
        LocalizedLine(key: "about.gpl", en: "Glass Solitaire is open-source software under the GNU Affero General Public License, version 3 (AGPLv3), with Mac App Store distribution rights reserved by the copyright holder.", ptBR: "Glass Solitaire é software de código aberto sob a Licença Pública Geral Affero GNU, versão 3 (AGPLv3), com direitos de distribuição na Mac App Store reservados ao titular dos direitos autorais."),
        LocalizedLine(key: "about.note", en: "The solver in this app was written from scratch. The work below suggested a search over positions, a table of positions already seen, and a limit on how long to search. No code was copied from those programs.", ptBR: "O solucionador deste aplicativo foi escrito do zero. Os trabalhos abaixo sugeriram uma busca pelas posições, uma tabela das posições já vistas e um limite de tempo. Nenhum código foi copiado desses programas."),
        LocalizedLine(key: "about.jair", en: "Charles Blake and Ian P. Gent, “The Winnability of Klondike Solitaire and Many Other Patience Games”, JAIR vol. 85 (2026), the Solvitaire solver.", ptBR: "Charles Blake e Ian P. Gent, “The Winnability of Klondike Solitaire and Many Other Patience Games”, JAIR vol. 85 (2026), o solucionador Solvitaire."),
        LocalizedLine(key: "about.dealbreaker", en: "Dealbreaker, a solver that describes each game as data, with Yukon and Russian presets.", ptBR: "Dealbreaker, um solucionador em que cada jogo é descrito como dados, com predefinições de Yukon e Russian."),
        LocalizedLine(key: "about.fcsolve", en: "Shlomi Fish, Freecell Solver (fc-solve) and Black Hole Solver.", ptBR: "Shlomi Fish, Freecell Solver (fc-solve) e Black Hole Solver."),
        LocalizedLine(key: "about.woods", en: "Don Woods’ FreeCell solvers.", ptBR: "Os solucionadores de FreeCell de Don Woods."),
        LocalizedLine(key: "about.complexity", en: "Luc Longpré and Pierre McKenzie, “The complexity of Solitaire”, Theoretical Computer Science (2009).", ptBR: "Luc Longpré e Pierre McKenzie, “The complexity of Solitaire”, Theoretical Computer Science (2009)."),
        LocalizedLine(key: "about.cards", en: "Classic and Frisco playing card artwork is derived from vector playing cards by Byron Knoll (https://code.google.com/archive/p/vector-playing-cards/), released into the Public Domain (CC0 1.0). The King of Hearts and Jack of Clubs on the app icon also use Byron Knoll’s artwork. The Liquid Glass bevels, the Frisco card back, and the icon’s Itanhaém background are original artwork.", ptBR: "A arte dos baralhos Clássico e Frisco é derivada das cartas vetoriais de Byron Knoll (https://code.google.com/archive/p/vector-playing-cards/), em domínio público (CC0 1.0). O rei de copas e o valete de paus do ícone do aplicativo também usam a arte de Byron Knoll. Os chanfros em vidro líquido, o verso do baralho Frisco e o fundo Itanhaém do ícone são arte original."),
        LocalizedLine(key: "about.graphics", en: "The Metal shaders use published graphics techniques: the rounded-box signed distance function by Inigo Quilez, the Gaussian rounded-rectangle shadows by Evan Wallace (CC0), blurred rounded rectangles by Raph Levien, triangular-PDF dithering by Mikkel Gjoel and others, and the Dual Kawase blur by Masaki Kawase (GDC 2003).", ptBR: "Os shaders Metal usam técnicas gráficas publicadas: a função de distância com sinal de caixa arredondada de Inigo Quilez, as sombras gaussianas de retângulos arredondados de Evan Wallace (CC0), os retângulos arredondados desfocados de Raph Levien, o dithering com PDF triangular de Mikkel Gjoel e outros e o desfoque Dual Kawase de Masaki Kawase (GDC 2003)."),
        LocalizedLine(key: "about.sqlite", en: "Solver-deal export and import use SQLite, the public-domain database library included with macOS (https://www.sqlite.org/copyright.html).", ptBR: "A exportação e a importação das distribuições do solucionador usam o SQLite, a biblioteca de banco de dados de domínio público incluída no macOS (https://www.sqlite.org/copyright.html)."),
        LocalizedLine(key: "about.sounds", en: "The Deck card sounds are by Signature Sounds (https://signaturesounds.org), from the Playing Card Sound Effects pack, released under CC0. The Casino card sounds use Kenney's Casino Audio pack by Kenney Vleugels (https://kenney.nl/assets/casino-audio), released into the Public Domain (CC0). The win sounds are \"Win Jingle\" by FlabbyWalls (https://opengameart.org/content/win-jingle), \"Classic fanfare lick\" by MedicineStorm (https://opengameart.org/content/classic-fanfare-lick), and \"Music Jingles\" by Kenney Vleugels (https://kenney.nl/assets/music-jingles), all CC0.", ptBR: "Os sons de cartas do Baralho são da Signature Sounds (https://signaturesounds.org), do pacote Playing Card Sound Effects, em CC0. Os sons de cartas do Cassino usam o pacote Casino Audio de Kenney Vleugels (https://kenney.nl/assets/casino-audio), em domínio público (CC0). Os sons de vitória são \"Win Jingle\" de FlabbyWalls (https://opengameart.org/content/win-jingle), \"Classic fanfare lick\" de MedicineStorm (https://opengameart.org/content/classic-fanfare-lick) e \"Music Jingles\" de Kenney Vleugels (https://kenney.nl/assets/music-jingles), todos em CC0."),
        LocalizedLine(key: "about.privacy", en: "Privacy Policy", ptBR: "Política de Privacidade"),
        LocalizedLine(key: "tip.title", en: "Support Development", ptBR: "Apoiar o desenvolvimento"),
        LocalizedLine(key: "tip.body", en: "If you enjoy Glass Solitaire, you can leave an optional tip. Tips are completely optional and unlock nothing: all 220 games and every feature stay free.", ptBR: "Se você gosta do Glass Solitaire, pode deixar uma gorjeta opcional. Gorjetas são totalmente opcionais e não desbloqueiam nada: todos os 220 jogos e todos os recursos continuam gratuitos."),
        LocalizedLine(key: "tip.loading", en: "Loading tip options…", ptBR: "Carregando as opções de gorjeta…"),
        LocalizedLine(key: "tip.unavailable", en: "Tip options are unavailable right now. Check your internet connection and try again.", ptBR: "As opções de gorjeta não estão disponíveis agora. Confira sua conexão com a internet e tente de novo."),
        LocalizedLine(key: "tip.retry", en: "Try Again", ptBR: "Tentar de novo"),
        LocalizedLine(key: "tip.thanks", en: "Thank you for supporting Glass Solitaire!", ptBR: "Obrigado por apoiar o Glass Solitaire!"),
        LocalizedLine(key: "tip.pending", en: "Your tip is waiting for approval. Thank you!", ptBR: "Sua gorjeta está aguardando aprovação. Obrigado!"),
        LocalizedLine(key: "tip.failed", en: "The tip could not be completed. You were not charged.", ptBR: "Não foi possível concluir a gorjeta. Nada foi cobrado."),
        LocalizedLine(key: "about.tab.credits", en: "Credits", ptBR: "Créditos"),
        LocalizedLine(key: "about.tab.privacy", en: "Privacy", ptBR: "Privacidade"),
        LocalizedLine(key: "about.tab.algorithms", en: "Algorithms", ptBR: "Algoritmos"),
        LocalizedLine(key: "about.tab.support", en: "Support", ptBR: "Apoiar"),
        LocalizedLine(key: "about.privacy.local", en: "Glass Solitaire keeps everything on this Mac. There is no analytics, no telemetry, no accounts, and no tracking.", ptBR: "O Glass Solitaire mantém tudo neste Mac. Não há análise de uso, telemetria, contas nem rastreamento."),
        LocalizedLine(key: "about.privacy.diagnostics", en: "Diagnostic logging is off by default and stays on this Mac unless you export a report yourself.", ptBR: "O registro de diagnóstico vem desligado por padrão e fica neste Mac, a menos que você mesmo exporte um relatório."),
        LocalizedLine(key: "about.privacy.tips", en: "Optional tips in the Support tab are processed directly by Apple through StoreKit.", ptBR: "As gorjetas opcionais da aba Apoiar são processadas diretamente pela Apple pelo StoreKit."),
        LocalizedLine(key: "about.privacy.read", en: "Read full Privacy Policy", ptBR: "Ler Política de Privacidade completa"),
        LocalizedLine(key: "about.version", en: "Version %@", ptBR: "Versão %@"),
        LocalizedLine(key: "about.algo.intro", en: "Two searches look for deals that can be won. They answer the same question in different ways: one walks every path it can, the other follows the positions that look closest to a win.", ptBR: "Duas buscas procuram distribuições que dá para ganhar. Elas respondem à mesma pergunta de jeitos diferentes: uma percorre todos os caminhos que consegue, a outra segue as posições que parecem mais perto da vitória."),
        LocalizedLine(key: "about.algo.solver.heading", en: "The solver in this app", ptBR: "O solucionador deste aplicativo"),
        LocalizedLine(key: "about.algo.solver.p1", en: "It is a depth-first search. From a position it plays one legal move and goes on from there, deeper and deeper, until it wins or runs out of moves. Then it steps back and tries the next move. At each position the moves are tried best hint first.", ptBR: "É uma busca em profundidade. A partir de uma posição, ela faz uma jogada permitida e segue dali, cada vez mais fundo, até ganhar ou ficar sem jogadas. Depois volta um passo e tenta a jogada seguinte. Em cada posição, as jogadas são tentadas começando pela melhor dica."),
        LocalizedLine(key: "about.algo.solver.p2", en: "In Spider, a move that completes a full suit from king down to ace is played straight away, and the other moves from that position are skipped, because a win is still reachable after it.", ptBR: "No Spider, uma jogada que completa um naipe inteiro, do rei ao ás, é feita na hora, e as outras jogadas daquela posição ficam de fora, porque ainda dá para chegar à vitória depois dela."),
        LocalizedLine(key: "about.algo.solver.p3", en: "Every position it visits is remembered, so the same layout is never searched twice. Columns that are interchangeable under the rules are put in a fixed order first, so the same columns in a different order count as one position.", ptBR: "Cada posição visitada fica guardada, então o mesmo layout nunca é buscado duas vezes. Colunas que as regras tratam como intercambiáveis são postas antes numa ordem fixa, então as mesmas colunas em outra ordem contam como uma posição só."),
        LocalizedLine(key: "about.algo.solver.p4", en: "Before the full search, a short pass tries only the two best moves at each position. It can find a win quickly, and it can prove a loss when no position offered more than two moves.", ptBR: "Antes da busca completa, uma passada curta tenta só as duas melhores jogadas de cada posição. Ela pode achar uma vitória rápido e pode provar uma derrota quando nenhuma posição ofereceu mais de duas jogadas."),
        LocalizedLine(key: "about.algo.solver.p5", en: "The search has limits on positions, time, and memory. If it reaches a win, the deal is winnable. If it tries everything without a limit stopping it, there is no win from there. If a limit stops it first, the answer is only “Could not determine”. When the app collects solvable deals, it keeps a deal only when the solver proves a win, and a deal it could not decide is left out, not called impossible.", ptBR: "A busca tem limites de posições, tempo e memória. Se ela chega a uma vitória, a distribuição tem solução. Se tenta tudo sem que um limite a interrompa, não há vitória a partir dali. Se um limite a interrompe antes, a resposta é só “Não consegui determinar”. Quando o aplicativo junta distribuições solucionáveis, ele guarda uma distribuição só quando o solucionador prova uma vitória, e uma distribuição que ele não conseguiu decidir fica de fora, sem ser chamada de impossível."),
        LocalizedLine(key: "about.algo.heuristic.heading", en: "The heuristic search", ptBR: "A busca heurística"),
        LocalizedLine(key: "about.algo.heuristic.p1", en: "This search is built into the app. Choose Heuristic, or leave Automatic, in the Solver tab of the sidebar. It works for any game, and it is the search Automatic picks for Spider (4 suits).", ptBR: "Esta busca faz parte do aplicativo. Escolha Heurística, ou deixe em Automático, na aba Solucionador da barra lateral. Ela funciona em qualquer jogo e é a busca que o Automático escolhe para o Spider (4 naipes)."),
        LocalizedLine(key: "about.algo.heuristic.p2", en: "Instead of going deep down one path, it gives every position it reaches a score of how far it looks from a win. The score goes down when there are fewer face-down cards, more runs of the same suit in order, fewer breaks between neighboring face-up cards, more cards already taken off the table as complete suits, fewer cards left in the stock, and more empty columns.", ptBR: "Em vez de descer fundo por um caminho, ela dá a cada posição alcançada uma pontuação de quão longe ela parece estar da vitória. A pontuação melhora quando há menos cartas viradas para baixo, mais sequências do mesmo naipe em ordem, menos quebras entre cartas vizinhas viradas para cima, mais cartas já retiradas da mesa como naipes completos, menos cartas restantes no monte e mais colunas vazias."),
        LocalizedLine(key: "about.algo.heuristic.p3", en: "It always continues from the open position with the best score, and prefers the shallower one when scores tie. It keeps at most 4,000 open positions and drops the worst ones when there are more.", ptBR: "Ela sempre continua pela posição aberta com a melhor pontuação e, em caso de empate, prefere a menos profunda. Guarda no máximo 4.000 posições abertas e descarta as piores quando há mais."),
        LocalizedLine(key: "about.algo.heuristic.beam", en: "Because the worst positions are dropped, the search is incomplete: it can miss a win that needs a move that looks worse at first.", ptBR: "Como as piores posições são descartadas, a busca é incompleta: ela pode deixar passar uma vitória que exige uma jogada que parece pior no começo."),
        LocalizedLine(key: "about.algo.heuristic.bestfirst", en: "It uses the same limits on positions, time, and memory as the exact search.", ptBR: "Ela usa os mesmos limites de posições, tempo e memória da busca exata."),
        LocalizedLine(key: "about.algo.heuristic.p4", en: "Like the exact search, it remembers positions it has seen, with interchangeable columns sorted so they count as one position. Every win it reports is replayed from the start with the engine’s own rules. If it finds no win, the answer is “Could not determine”; it never says a position has no solution.", ptBR: "Como a busca exata, ela guarda as posições já vistas, com as colunas intercambiáveis ordenadas para contarem como uma posição só. Cada vitória informada é rejogada desde o início com as regras do próprio motor. Se não acha vitória, a resposta é “Não consegui determinar”; ela nunca diz que uma posição não tem solução."),
        LocalizedLine(key: "about.algo.heuristic.credit", en: "The idea of a guided search in phases, with weighted best-first and beam search, came from the Spider solver in pull request 250 of oXyFlow.Solitaire, by beoArcha. The search was written from scratch, and no code was copied from that project.", ptBR: "A ideia de uma busca guiada em fases, com best-first ponderado e busca em feixe, veio do solucionador de Spider do pull request 250 do oXyFlow.Solitaire, de beoArcha. A busca foi escrita do zero, e nenhum código foi copiado desse projeto."),
        LocalizedLine(key: "about.algo.future", en: "The Solver tab of the sidebar lets you choose Automatic, Exact, or Heuristic for any game. Automatic uses the heuristic search for Spider (4 suits) and the exact search for the other games. Deals the solver proves winnable are saved in a local database, which Settings > Data can export and import.", ptBR: "A aba Solucionador da barra lateral deixa escolher Automático, Exata ou Heurística para qualquer jogo. O Automático usa a busca heurística no Spider (4 naipes) e a busca exata nos outros jogos. As distribuições que o solucionador prova terem solução ficam guardadas num banco de dados local, que Ajustes > Dados pode exportar e importar."),
        LocalizedLine(key: "about.ai", en: "This native app was built with Gael (Grok Bot). A person reviewed the work before each change was published. The code can still contain mistakes.", ptBR: "Este aplicativo nativo foi construído com Gael (Grok Bot). Uma pessoa revisou o trabalho antes de cada mudança ser publicada. O código ainda pode conter erros."),
        LocalizedLine(key: "sidebar.show", en: "Show Sidebar", ptBR: "Mostrar barra lateral"),
        LocalizedLine(key: "sidebar.hide", en: "Hide Sidebar", ptBR: "Ocultar barra lateral"),
        LocalizedLine(key: "rules.sameDeal", en: "A deal number always deals the same cards in this app.", ptBR: "Um número de distribuição sempre reparte as mesmas cartas neste aplicativo."),
        LocalizedLine(key: "stats.title", en: "Statistics", ptBR: "Estatísticas"),
        LocalizedLine(key: "stats.game", en: "Game", ptBR: "Jogo"),
        LocalizedLine(key: "stats.played", en: "Played", ptBR: "Partidas"),
        LocalizedLine(key: "stats.won", en: "Won", ptBR: "Vitórias"),
        LocalizedLine(key: "stats.winRate", en: "Win rate", ptBR: "Aproveitamento"),
        LocalizedLine(key: "stats.bestTime", en: "Best time", ptBR: "Melhor tempo"),
        LocalizedLine(key: "stats.fewestMoves", en: "Fewest moves", ptBR: "Menos jogadas"),
        LocalizedLine(key: "stats.streak", en: "Streak", ptBR: "Sequência"),
        LocalizedLine(key: "stats.bestStreak", en: "Best streak", ptBR: "Melhor sequência"),
        LocalizedLine(key: "stats.done", en: "Done", ptBR: "OK"),
        LocalizedLine(key: "toolbar.surprise", en: "Surprise Me", ptBR: "Jogo aleatório"),
        LocalizedLine(key: "toolbar.surpriseHelp", en: "Play a random game", ptBR: "Jogar um jogo aleatório"),
        LocalizedLine(key: "toolbar.back", en: "Back", ptBR: "Voltar"),
        LocalizedLine(key: "toolbar.backHelp", en: "Back to %@", ptBR: "Voltar para %@"),
        LocalizedLine(key: "toolbar.newDeal", en: "New Deal", ptBR: "Nova distribuição"),
        LocalizedLine(key: "toolbar.restartDeal", en: "Restart Deal", ptBR: "Recomeçar distribuição"),
        LocalizedLine(key: "toolbar.deal", en: "Deal", ptBR: "Distribuição"),
        LocalizedLine(key: "deal.previous", en: "Previous Deal", ptBR: "Distribuição anterior"),
        LocalizedLine(key: "deal.next", en: "Next Deal", ptBR: "Próxima distribuição"),
        LocalizedLine(key: "toolbar.move.one", en: "%d move", ptBR: "%d jogada"),
        LocalizedLine(key: "toolbar.move.many", en: "%d moves", ptBR: "%d jogadas"),
        LocalizedLine(key: "toolbar.pass", en: "Pass %d", ptBR: "Passagem %d"),
        LocalizedLine(key: "toolbar.score", en: "Score %d", ptBR: "Pontos %d"),
        LocalizedLine(key: "toolbar.undo", en: "Undo", ptBR: "Desfazer"),
        LocalizedLine(key: "toolbar.redo", en: "Redo", ptBR: "Refazer"),
        LocalizedLine(key: "toolbar.hint", en: "Hint", ptBR: "Dica"),
        LocalizedLine(key: "toolbar.autoComplete", en: "Auto-Complete", ptBR: "Conclusão automática"),
        LocalizedLine(key: "toolbar.rules", en: "Rules", ptBR: "Regras"),
        LocalizedLine(key: "toolbar.statistics", en: "Statistics", ptBR: "Estatísticas"),
        LocalizedLine(key: "toolbar.felt", en: "Felt", ptBR: "Feltro"),
        LocalizedLine(key: "toolbar.tableColor", en: "Table color", ptBR: "Cor da mesa"),
        LocalizedLine(key: "felt.lawn", en: "Lawn", ptBR: "Gramado"),
        LocalizedLine(key: "felt.resonance", en: "Resonance", ptBR: "Ressonância"),
        LocalizedLine(key: "felt.waves", en: "Waves", ptBR: "Ondas"),
        LocalizedLine(key: "felt.forbiddenFruit", en: "Forbidden Fruit", ptBR: "Fruto Proibido"),
        LocalizedLine(key: "felt.obsidian", en: "Obsidian", ptBR: "Obsidiana"),
        LocalizedLine(key: "felt.itanhaem", en: "Itanhaém", ptBR: "Itanhaém"),
        LocalizedLine(key: "felt.universe", en: "Universe", ptBR: "Universo"),
        LocalizedLine(key: "felt.sky", en: "Sky", ptBR: "Céu"),
        LocalizedLine(key: "felt.seaSky", en: "Sea Sky", ptBR: "Mar e céu"),
        LocalizedLine(key: "toolbar.cardset", en: "Deck", ptBR: "Baralho"),
        LocalizedLine(key: "toolbar.table", en: "Table", ptBR: "Mesa"),
        LocalizedLine(key: "toolbar.sound", en: "Sound", ptBR: "Som"),
        LocalizedLine(key: "settings.classicCards", en: "Classic", ptBR: "Clássico"),
        LocalizedLine(key: "settings.friscoClassic", en: "Frisco — Classic", ptBR: "Frisco — Clássico"),
        LocalizedLine(key: "settings.friscoMonochrome", en: "Frisco — Monochrome", ptBR: "Frisco — Monocromático"),
        LocalizedLine(key: "settings.friscoEtched", en: "Frisco — Etched", ptBR: "Frisco — Gravado"),
        LocalizedLine(key: "settings.cathedrale", en: "Cathédrale", ptBR: "Cathédrale"),
        LocalizedLine(key: "settings.friscoGlow", en: "Internal Light", ptBR: "Luz interna"),
        LocalizedLine(key: "settings.friscoGlow.goldenGate", en: "Golden Gate", ptBR: "Golden Gate"),
        LocalizedLine(key: "settings.friscoGlow.theBay", en: "The Bay", ptBR: "The Bay"),
        LocalizedLine(key: "settings.friscoGlow.fogCity", en: "Fog City", ptBR: "Fog City"),
        LocalizedLine(key: "settings.friscoGlow.custom", en: "Custom", ptBR: "Personalizada"),
        LocalizedLine(key: "settings.friscoCustomGlow", en: "Custom color", ptBR: "Cor personalizada"),
        LocalizedLine(key: "settings.friscoCustomGlowHex", en: "Hex code", ptBR: "Código Hex"),
        LocalizedLine(key: "settings.friscoRayTracing", en: "Ray Tracing (Metal)", ptBR: "Ray Tracing (Metal)"),
        LocalizedLine(key: "menu.fpsHUD", en: "FPS HUD", ptBR: "Contador de FPS"),
        LocalizedLine(key: "settings.performance", en: "Performance", ptBR: "Desempenho"),
        LocalizedLine(key: "settings.fpsHUD", en: "Show FPS HUD", ptBR: "Mostrar contador de FPS"),
        LocalizedLine(key: "settings.fpsHUDHelp", en: "Shows the real presented frame rate and GPU time per frame in a corner of the table (⌥⌘F). When the table is at rest, it reads Idle. Off by default.", ptBR: "Mostra a taxa real de quadros apresentados e o tempo de GPU por quadro num canto da mesa (⌥⌘F). Quando a mesa está parada, mostra Em repouso. Desligado por padrão."),
        LocalizedLine(key: "hud.fps.idle", en: "Idle", ptBR: "Em repouso"),
        LocalizedLine(key: "hud.fps.accessibility.label", en: "FPS HUD", ptBR: "Contador de FPS"),
        LocalizedLine(key: "hud.fps.accessibility.fps", en: "%d frames per second", ptBR: "%d quadros por segundo"),
        LocalizedLine(key: "hud.fps.accessibility.gpu", en: "GPU %@ ms", ptBR: "GPU %@ ms"),
        LocalizedLine(key: "hud.fps.accessibility.rt", en: "Ray Tracing on", ptBR: "Ray Tracing ligado"),
        LocalizedLine(key: "settings.friscoRayTracingHelp", en: "Adds real-time glass reflections, caustics, and soft shadows between cards on Apple Silicon.", ptBR: "Adiciona reflexos de vidro em tempo real, cáusticas e sombras suaves entre as cartas no Apple Silicon."),
        LocalizedLine(key: "settings.feltThemes", en: "Metallic collections", ptBR: "Coleções metalizadas"),
        LocalizedLine(key: "settings.tiles", en: "Table tiles", ptBR: "Ladrilhos da mesa"),
        LocalizedLine(key: "settings.chooseTableImage", en: "Choose Image from Mac…", ptBR: "Escolher imagem do Mac…"),
        LocalizedLine(key: "settings.chooseTableImagePrompt", en: "Choose", ptBR: "Escolher"),
        LocalizedLine(key: "settings.chooseTableImageMessage", en: "Choose a HEIC or JPEG image to use as the table background.", ptBR: "Escolha uma imagem HEIC ou JPEG para usar como fundo da mesa."),
        LocalizedLine(key: "settings.customTableImageErrorTitle", en: "Could Not Use Image", ptBR: "Não foi possível usar a imagem"),
        LocalizedLine(key: "settings.customTableImageErrorMessage", en: "Choose a valid HEIC or JPEG image up to 50 MB.", ptBR: "Escolha uma imagem HEIC ou JPEG válida de até 50 MB."),
        LocalizedLine(key: "settings.removeTableImage", en: "Remove Image", ptBR: "Remover imagem"),
        LocalizedLine(key: "settings.customTableImage", en: "Image from Mac", ptBR: "Imagem do Mac"),
        LocalizedLine(key: "settings.chooseCustomColor", en: "Choose Custom Color…", ptBR: "Escolher cor personalizada…"),
        LocalizedLine(key: "settings.soundOn", en: "Sound on", ptBR: "Som ligado"),
        LocalizedLine(key: "settings.soundOff", en: "Sound off", ptBR: "Som desligado"),
        LocalizedLine(key: "settings.soundSet", en: "Card Sounds", ptBR: "Sons das cartas"),
        LocalizedLine(key: "settings.soundSetHelp", en: "Deck plays recorded playing cards. Casino plays the Kenney clips.", ptBR: "Baralho reproduz gravações de cartas de baralho. Cassino reproduz os sons do pacote de Kenney."),
        LocalizedLine(key: "settings.cardSpacing", en: "Card Spacing", ptBR: "Espaçamento das cartas"),
        LocalizedLine(key: "settings.cardSpacingHelp", en: "How much of each card shows in a cascade. Compact fits long columns; relaxed shows more of each card.", ptBR: "Quanto de cada carta aparece numa coluna. Compacto é ideal para colunas longas; amplo mostra mais de cada carta."),
        LocalizedLine(key: "settings.tallColumns", en: "Tall Columns", ptBR: "Colunas altas"),
        LocalizedLine(key: "settings.tallColumnsShrink", en: "Shrink to Fit", ptBR: "Encolher para caber"),
        LocalizedLine(key: "settings.tallColumnsScroll", en: "Fixed Spacing, Scroll Table", ptBR: "Espaçamento fixo e rolar a mesa"),
        LocalizedLine(key: "settings.tallColumnsHelp", en: "Choose what happens when a column grows taller than the table. Shrink to Fit brings the cards closer together. Fixed Spacing, Scroll Table keeps the chosen spacing and lets you scroll the table.", ptBR: "Escolha o que acontece quando uma coluna fica mais alta que a mesa. Encolher para caber aproxima as cartas. Espaçamento fixo e rolar a mesa mantém o espaçamento escolhido e permite rolar a mesa."),
        LocalizedLine(key: "settings.spacingCompact", en: "Compact", ptBR: "Compacto"),
        LocalizedLine(key: "settings.spacingNormal", en: "Normal", ptBR: "Padrão"),
        LocalizedLine(key: "settings.spacingRelaxed", en: "Relaxed", ptBR: "Amplo"),
        LocalizedLine(key: "settings.soundClassic", en: "Classic", ptBR: "Clássico"),
        LocalizedLine(key: "settings.soundDeck", en: "Deck", ptBR: "Baralho"),
        LocalizedLine(key: "settings.openWindow", en: "Settings… (⌘,)", ptBR: "Ajustes… (⌘,)"),
        LocalizedLine(key: "update.menu", en: "Check for Updates…", ptBR: "Verificar atualizações…"),
        LocalizedLine(key: "update.notice.title", en: "Glass Solitaire %@ is available", ptBR: "O Glass Solitaire %@ está disponível"),
        LocalizedLine(key: "update.download", en: "Download", ptBR: "Baixar"),
        LocalizedLine(key: "update.skip", en: "Skip This Version", ptBR: "Ignorar esta versão"),
        LocalizedLine(key: "update.later", en: "Later", ptBR: "Depois"),
        LocalizedLine(key: "update.available.title", en: "Glass Solitaire %@ is available", ptBR: "O Glass Solitaire %@ está disponível"),
        LocalizedLine(key: "update.available.message", en: "Download the new version from the GitHub Releases page.", ptBR: "Baixe a nova versão na página de versões do GitHub."),
        LocalizedLine(key: "update.upToDate.title", en: "You’re up to date", ptBR: "Você está com a versão mais recente"),
        LocalizedLine(key: "update.upToDate.message", en: "Glass Solitaire %@ is the latest version.", ptBR: "O Glass Solitaire %@ é a versão mais recente."),
        LocalizedLine(key: "update.failed.title", en: "Couldn’t check for updates", ptBR: "Não foi possível verificar atualizações"),
        LocalizedLine(key: "update.failed.message", en: "Glass Solitaire could not reach GitHub. Check your internet connection and try again later.", ptBR: "O Glass Solitaire não conseguiu acessar o GitHub. Verifique sua conexão com a internet e tente de novo mais tarde."),
        LocalizedLine(key: "update.settings.section", en: "Updates", ptBR: "Atualizações"),
        LocalizedLine(key: "update.settings.automatic", en: "Check for updates automatically", ptBR: "Verificar atualizações automaticamente"),
        LocalizedLine(key: "update.settings.help", en: "Looks for a newer version on GitHub Releases when Glass Solitaire opens. A new version shows a small notice; nothing is downloaded or installed automatically.", ptBR: "Procura uma versão mais nova nas versões do GitHub quando o Glass Solitaire abre. Uma versão nova mostra um pequeno aviso; nada é baixado ou instalado automaticamente."),
        LocalizedLine(key: "whatsNew.menu", en: "What's New in Glass Solitaire", ptBR: "Novidades do Glass Solitaire"),
        LocalizedLine(key: "whatsNew.title", en: "What's New in Glass Solitaire", ptBR: "Novidades do Glass Solitaire"),
        LocalizedLine(key: "whatsNew.tab.features", en: "Features", ptBR: "Novidades"),
        LocalizedLine(key: "whatsNew.tab.fixes", en: "Fixes", ptBR: "Correções"),
        LocalizedLine(key: "whatsNew.columnchoice.title", en: "Choose how tall columns behave", ptBR: "Escolha o comportamento das colunas altas"),
        LocalizedLine(key: "whatsNew.columnchoice.body", en: "In Tall Columns, choose Shrink to Fit (default) or Fixed Spacing, Scroll Table.", ptBR: "Em Colunas altas, escolha Encolher para caber (padrão) ou Espaçamento fixo e rolar a mesa."),
        LocalizedLine(key: "whatsNew.flyingcards.title", en: "Flying cards stay above the columns", ptBR: "Cartas em movimento ficam acima das colunas"),
        LocalizedLine(key: "whatsNew.flyingcards.body", en: "A card flying to another pile, such as a double-clicked card going to a foundation, now stays above the columns while they adjust their spacing.", ptBR: "Uma carta que voa para outra pilha, como ao dar um clique duplo para mandá-la à fundação, agora fica acima das colunas enquanto elas ajustam o espaçamento."),
        LocalizedLine(key: "whatsNew.seasky.title", en: "A new Sea Sky background", ptBR: "Um novo fundo Mar e céu"),
        LocalizedLine(key: "whatsNew.seasky.body", en: "Sea Sky shows an open sky over a glass-still sea that reflects the clouds, with no land. Sky stays in the table picker.", ptBR: "Mar e céu mostra um céu aberto sobre um mar parado que reflete as nuvens, sem terra. O Céu continua no seletor de mesa."),
        LocalizedLine(key: "whatsNew.solverauto.title", en: "Automatic solver on every game", ptBR: "Solucionador automático em todos os jogos"),
        LocalizedLine(key: "whatsNew.solverauto.body", en: "Timed Automatic is available for all 220 games. It stays off until you turn it on.", ptBR: "O Automático com tempo está disponível nos 220 jogos. Ele fica desligado até você ligá-lo."),
        LocalizedLine(key: "whatsNew.keepmining.title", en: "Keep Mining after a limit", ptBR: "Deixar minerando depois de um limite"),
        LocalizedLine(key: "whatsNew.keepmining.body", en: "When a check stops at a limit of positions, time, or memory, Keep Mining searches the same position longer. It never guesses.", ptBR: "Quando uma verificação para num limite de posições, tempo ou memória, Deixar minerando busca a mesma posição por mais tempo. O solucionador nunca chuta."),
        LocalizedLine(key: "whatsNew.sky.title", en: "A new Sky background", ptBR: "Um novo fundo Céu"),
        LocalizedLine(key: "whatsNew.sky.body", en: "A bright, clear blue sky with soft volumetric clouds and a thin green horizon along the bottom edge, available as a table background.", ptBR: "Um céu azul claro e luminoso, com nuvens volumétricas suaves e um horizonte verde fininho na borda de baixo, disponível como fundo da mesa."),
        LocalizedLine(key: "whatsNew.solverhint.title", en: "Solver hints that follow the solution", ptBR: "Dicas do solucionador que acompanham a solução"),
        LocalizedLine(key: "whatsNew.solverhint.body", en: "Turning on Use Solver as Hint also turns on Automatic, and deals from the solvable pool start with solver hints on. If you leave the solution path, both turn off and a centered message offers to return to the last move the solver could still predict.", ptBR: "Ativar Usar o solucionador como dica também ativa o Automático, e as distribuições do conjunto de jogos com solução já começam com as dicas do solucionador ativadas. Se você sair do caminho de solução, os dois são desativados e uma mensagem centralizada oferece voltar ao último momento que o solucionador ainda conseguia prever."),
        LocalizedLine(key: "whatsNew.cathedraleinks.title", en: "Clearer suits on the Cathédrale deck", ptBR: "Naipes mais legíveis no baralho Cathédrale"),
        LocalizedLine(key: "whatsNew.cathedraleinks.body", en: "Clubs and spades use black ink and hearts and diamonds use red ink, each with a pale outline, while blue, gold, and copper tones stay in the stained-glass details.", ptBR: "Paus e espadas usam tinta preta, e copas e ouros usam tinta vermelha, todos com um contorno claro, enquanto os tons de azul, dourado e cobre ficam nos detalhes do vitral."),
        LocalizedLine(key: "whatsNew.tallcolumns.title", en: "Tall columns fit the window", ptBR: "Colunas altas cabem na janela"),
        LocalizedLine(key: "whatsNew.tallcolumns.body", en: "By default, very tall columns bring their cards closer together to fit the window, and dragging a card near the edge scrolls the table when needed.", ptBR: "Por padrão, as cartas de colunas muito altas ficam mais próximas para caber na janela, e arrastar uma carta perto da borda rola a mesa quando necessário."),
        LocalizedLine(key: "whatsNew.playclock.title", en: "A play clock that keeps counting", ptBR: "Um relógio de jogo que continua contando"),
        LocalizedLine(key: "whatsNew.playclock.body", en: "Clicking a card when you return from another app now activates the game window, so the play clock no longer stays paused while you play.", ptBR: "Clicar em uma carta ao voltar de outro app agora ativa a janela do jogo, então o relógio não fica mais pausado enquanto você joga."),
        LocalizedLine(key: "whatsNew.cascade.title", en: "A smoother Spider victory cascade", ptBR: "Uma cascata de vitória do Spider mais fluida"),
        LocalizedLine(key: "whatsNew.cascade.body", en: "The Spider victory animation stays smooth with Ray Tracing on, instead of dropping to a very low frame rate.", ptBR: "A animação de vitória do Spider continua fluida com o Ray Tracing ativado, em vez de cair para uma taxa de quadros muito baixa."),
        LocalizedLine(key: "whatsNew.cathedrale.title", en: "Cathédrale stained-glass deck", ptBR: "Baralho Cathédrale em vitral"),
        LocalizedLine(key: "whatsNew.cathedrale.body", en: "A new procedural Gothic stained-glass deck with a 12-petal Rose Window back, square stained-glass silhouette, and a translucent border reacting to Internal Light in Classic and Ray Tracing modes.", ptBR: "Um novo baralho gótico em vitral 100% procedural, com verso em Rosácea de 12 pétalas, cantos quadrados e borda translúcida que reage à Luz interna nos modos Clássico e Ray Tracing."),
        LocalizedLine(key: "whatsNew.glass.title", en: "Frisco Liquid Glass cards", ptBR: "Cartas Frisco em Liquid Glass"),
        LocalizedLine(key: "whatsNew.glass.body", en: "Translucent Frisco cards with real-time lighting, and optional Metal Ray Tracing for richer shadows on the table.", ptBR: "Cartas Frisco translúcidas com iluminação em tempo real e Metal Ray Tracing opcional para sombras mais ricas na mesa."),
        LocalizedLine(key: "whatsNew.games.title", en: "220 solitaire games and a built-in solver", ptBR: "220 jogos de paciência e um solucionador integrado"),
        LocalizedLine(key: "whatsNew.games.body", en: "Play classics such as Klondike, Spider, FreeCell, and Russian Solitaire, and let the solver check whether a deal can be won.", ptBR: "Jogue clássicos como Klondike, Spider, FreeCell e Paciência Russa, e deixe o solucionador verificar se uma distribuição tem solução."),
        LocalizedLine(key: "whatsNew.tables.title", en: "Metallic tables and your own photos", ptBR: "Mesas metálicas e as suas próprias fotos"),
        LocalizedLine(key: "whatsNew.tables.body", en: "Choose a metallic table such as Itanhaém, or use any photo from your Mac as the table background.", ptBR: "Escolha uma mesa metálica como Itanhaém ou use qualquer foto do seu Mac como fundo da mesa."),
        LocalizedLine(key: "whatsNew.private.title", en: "Private and offline", ptBR: "Privado e offline"),
        LocalizedLine(key: "whatsNew.private.body", en: "The game stays on this Mac, with no account and no tracking.", ptBR: "O jogo fica neste Mac, sem conta e sem rastreamento."),
        LocalizedLine(key: "whatsNew.native.title", en: "A native Mac experience", ptBR: "Uma experiência nativa de Mac"),
        LocalizedLine(key: "whatsNew.native.body", en: "Full Screen, the menu bar, and keyboard shortcuts work the way you expect on macOS, in English and Brazilian Portuguese.", ptBR: "Tela cheia, barra de menus e atalhos de teclado funcionam como você espera no macOS, em inglês e português do Brasil."),
        LocalizedLine(key: "whatsNew.sidebar.title", en: "Sidebar and board move together", ptBR: "Barra lateral e mesa se movem juntas"),
        LocalizedLine(key: "whatsNew.sidebar.body", en: "When you show or hide the sidebar, the whole board, including the foundations, slides smoothly to its new place.", ptBR: "Ao mostrar ou ocultar a barra lateral, a mesa inteira, incluindo as fundações, desliza suavemente até o novo lugar."),
        LocalizedLine(key: "whatsNew.motion.title", en: "Smoother card motion", ptBR: "Movimento das cartas mais suave"),
        LocalizedLine(key: "whatsNew.motion.body", en: "Dragged columns follow the pointer fluidly, and cards keep their proper order when they land on a pile.", ptBR: "Colunas arrastadas seguem o ponteiro com fluidez, e as cartas mantêm a ordem certa ao pousar em uma pilha."),
        LocalizedLine(key: "whatsNew.reflow.title", en: "Foundations stay aligned with the board", ptBR: "Fundações alinhadas com a mesa"),
        LocalizedLine(key: "whatsNew.reflow.body", en: "Showing or hiding the sidebar no longer leaves the foundation slots behind or flashes a horizontal scrollbar.", ptBR: "Mostrar ou ocultar a barra lateral não deixa mais os espaços das fundações para trás nem pisca uma barra de rolagem horizontal."),
        LocalizedLine(key: "whatsNew.drag.title", en: "Reliable dragging in Russian Solitaire", ptBR: "Arraste confiável na Paciência Russa"),
        LocalizedLine(key: "whatsNew.drag.body", en: "Dragging a selected card right after clicking it now starts the drag, and tall stacks stay together instead of fanning out.", ptBR: "Arrastar uma carta selecionada logo depois de clicar nela agora inicia o arraste, e pilhas altas ficam juntas em vez de se abrirem em leque."),
        LocalizedLine(key: "whatsNew.layering.title", en: "Cards keep their order when landing", ptBR: "Cartas mantêm a ordem ao pousar"),
        LocalizedLine(key: "whatsNew.layering.body", en: "A card moving onto a pile no longer flashes behind the cards already there.", ptBR: "Uma carta que vai para uma pilha não pisca mais atrás das cartas que já estão lá."),
        LocalizedLine(key: "whatsNew.voiceover.title", en: "VoiceOver reads only the visible About tab", ptBR: "O VoiceOver lê só a aba visível do Sobre"),
        LocalizedLine(key: "whatsNew.voiceover.body", en: "Inactive tabs in About are no longer reachable by VoiceOver.", ptBR: "As abas inativas do Sobre não ficam mais acessíveis pelo VoiceOver."),
        LocalizedLine(key: "whatsNew.store.title", en: "Now on the Mac App Store", ptBR: "Agora na Mac App Store"),
        LocalizedLine(key: "whatsNew.store.body", en: "This edition comes from the Mac App Store. Updates arrive through the App Store, so it has no GitHub update check.", ptBR: "Esta edição vem da Mac App Store. As atualizações chegam pela App Store, então ela não verifica atualizações no GitHub."),
        LocalizedLine(key: "whatsNew.abouttabs.title", en: "Privacy and Support tabs in About", ptBR: "Abas Privacidade e Apoiar no Sobre"),
        LocalizedLine(key: "whatsNew.abouttabs.body", en: "About now has Credits, Privacy, Algorithms, and Support. Privacy explains that the game stays on this Mac and links to the full Privacy Policy. Support offers optional tips through the App Store, and tips unlock nothing.", ptBR: "O Sobre agora tem Créditos, Privacidade, Algoritmos e Apoiar. A Privacidade explica que o jogo fica neste Mac e leva à Política de Privacidade completa. O Apoiar oferece gorjetas opcionais pela App Store, e as gorjetas não desbloqueiam nada."),
        LocalizedLine(key: "whatsNew.privacytab.title", en: "A Privacy tab in About", ptBR: "Uma aba Privacidade no Sobre"),
        LocalizedLine(key: "whatsNew.privacytab.body", en: "About now has Credits, Privacy, and Algorithms. Privacy explains that the game stays on this Mac, with no telemetry, and links to the full Privacy Policy.", ptBR: "O Sobre agora tem Créditos, Privacidade e Algoritmos. A Privacidade explica que o jogo fica neste Mac, sem telemetria, e leva à Política de Privacidade completa."),
        LocalizedLine(key: "whatsNew.draw3.title", en: "A waste counter that follows the cards", ptBR: "Um contador do descarte que acompanha as cartas"),
        LocalizedLine(key: "whatsNew.draw3.body", en: "In Klondike (Draw 3) and Canfield, the waste counter no longer jumps ahead during the opening deal. It appears and grows only as the cards land on the waste.", ptBR: "No Klondike (3 Cartas) e no Canfield, o contador do descarte não se adianta mais durante a distribuição inicial. Ele aparece e cresce só conforme as cartas pousam no descarte."),
        LocalizedLine(key: "whatsNew.look.title", en: "A steady title bar after focus changes", ptBR: "Barra de título estável ao mudar o foco"),
        LocalizedLine(key: "whatsNew.look.body", en: "The translucent strip no longer stays at the top of the window after the window loses or regains focus.", ptBR: "A faixa translúcida não fica mais no topo da janela depois que ela perde ou recupera o foco."),
        LocalizedLine(key: "whatsNew.shortcuts.title", en: "Crisper card edges", ptBR: "Bordas das cartas mais nítidas"),
        LocalizedLine(key: "whatsNew.shortcuts.body", en: "Thin lines on the Frisco court cards, such as the frames, the sword, and hair, are smoothed instead of looking stair-stepped.", ptBR: "As linhas finas das cartas da corte Frisco, como as molduras, a espada e os cabelos, ficam suavizadas em vez de serrilhadas."),
        LocalizedLine(key: "whatsNew.fpshud.title", en: "Choose how the solver searches", ptBR: "Escolha como o solucionador busca"),
        LocalizedLine(key: "whatsNew.fpshud.body", en: "The Solver tab offers Automatic, Exact, and Heuristic. Automatic uses the heuristic search for Spider with 4 suits and the exact search for the other games.", ptBR: "A aba Solucionador oferece Automático, Exata e Heurística. O Automático usa a busca heurística no Spider de 4 naipes e a busca exata nos outros jogos."),
        LocalizedLine(key: "whatsNew.storage.title", en: "Share solved deals", ptBR: "Compartilhe distribuições resolvidas"),
        LocalizedLine(key: "whatsNew.storage.body", en: "Settings > Data exports the deals a solver proved winnable as a SQLite file, and imports one from someone else, merging without duplicates.", ptBR: "Ajustes > Dados exporta as distribuições que um solucionador provou ter solução como um arquivo SQLite e importa o de outra pessoa, juntando sem duplicatas."),
        LocalizedLine(key: "whatsNew.polish.title", en: "Update notices for the .dmg", ptBR: "Avisos de atualização para o .dmg"),
        LocalizedLine(key: "whatsNew.polish.body", en: "Direct-download builds check GitHub Releases at launch and show a quiet notice when a newer version is out. Check for Updates… is in the Glass Solitaire menu.", ptBR: "As versões baixadas direto verificam as versões no GitHub ao abrir e mostram um aviso discreto quando há uma versão mais nova. Verificar atualizações… fica no menu Glass Solitaire."),
        LocalizedLine(key: "whatsNew.volume.title", en: "A .dmg disk icon", ptBR: "Um ícone de disco .dmg"),
        LocalizedLine(key: "whatsNew.volume.body", en: "The mounted disk image shows the Glass Solitaire icon with a .dmg label, so it is easy to tell apart in the Finder.", ptBR: "A imagem de disco montada mostra o ícone do Glass Solitaire com a etiqueta .dmg, para ficar fácil de reconhecer no Finder."),
        LocalizedLine(key: "whatsNew.openHelp", en: "Open Help", ptBR: "Abrir Ajuda"),
        LocalizedLine(key: "whatsNew.continue", en: "Continue", ptBR: "Continuar"),
        LocalizedLine(key: "settings.general", en: "General", ptBR: "Geral"),
        LocalizedLine(key: "sound.enabled", en: "Enable Sound", ptBR: "Som ativado"),
        LocalizedLine(key: "sound.masterVolume", en: "Master Volume", ptBR: "Volume geral"),
        LocalizedLine(key: "sound.pack", en: "Sound Pack", ptBR: "Pacote de sons"),
        LocalizedLine(key: "sound.reversedUndo", en: "Reversed Undo Sound", ptBR: "Desfazer com som invertido"),
        LocalizedLine(key: "sound.reversedUndoHelp", en: "Undo plays the undone move's sound backwards. Redo plays it forward.", ptBR: "O Desfazer toca de trás para frente o som da jogada desfeita. O Refazer toca normal."),
        LocalizedLine(key: "sound.perEvent", en: "Per Event", ptBR: "Por evento"),
        LocalizedLine(key: "sound.expanded", en: "expanded", ptBR: "expandido"),
        LocalizedLine(key: "sound.collapsed", en: "collapsed", ptBR: "recolhido"),
        LocalizedLine(key: "sound.resetDefaults", en: "Reset to Defaults", ptBR: "Restaurar padrões"),
        LocalizedLine(key: "sound.random", en: "Random", ptBR: "Aleatório"),
        LocalizedLine(key: "sound.preview", en: "Play preview", ptBR: "Tocar prévia"),
        LocalizedLine(key: "sound.clip", en: "Sound", ptBR: "Som"),
        LocalizedLine(key: "sound.volume", en: "Volume", ptBR: "Volume"),
        LocalizedLine(key: "sound.event.deal01", en: "New Deal", ptBR: "Nova distribuição"),
        LocalizedLine(key: "sound.event.dealwaste", en: "Deal from Stock", ptBR: "Comprar do monte"),
        LocalizedLine(key: "sound.event.turnwaste", en: "Turn Waste", ptBR: "Virar descarte"),
        LocalizedLine(key: "sound.event.move", en: "Move Card", ptBR: "Mover carta"),
        LocalizedLine(key: "sound.event.drop", en: "Place Card", ptBR: "Encaixar carta"),
        LocalizedLine(key: "sound.event.victory", en: "Victory", ptBR: "Vitória"),
        LocalizedLine(key: "sound.event.specialVictory", en: "Special Victory", ptBR: "Vitória especial"),
        LocalizedLine(key: "sound.clip.deal01-1-card-deal", en: "Card Deal 1", ptBR: "Distribuir cartas 1"),
        LocalizedLine(key: "sound.clip.dealwaste-5-draw-from-stock", en: "Deal from Stock", ptBR: "Comprar do monte"),
        LocalizedLine(key: "sound.clip.deal01-3-dealing-long", en: "Long Dealing", ptBR: "Distribuição longa"),
        LocalizedLine(key: "sound.clip.deal01-4-full-deal", en: "Full Deal", ptBR: "Distribuição completa"),
        LocalizedLine(key: "sound.clip.dealwaste-1-card-deal", en: "Card Deal 1", ptBR: "Comprar carta 1"),
        LocalizedLine(key: "sound.clip.dealwaste-2-card-deal", en: "Card Deal 2", ptBR: "Comprar carta 2"),
        LocalizedLine(key: "sound.clip.dealwaste-3-card-tap", en: "Card Tap 1", ptBR: "Toque de carta 1"),
        LocalizedLine(key: "sound.clip.dealwaste-4-card-tap", en: "Card Tap 2", ptBR: "Toque de carta 2"),
        LocalizedLine(key: "sound.clip.turnwaste-1-card-tap", en: "Card Tap 1", ptBR: "Toque de carta 1"),
        LocalizedLine(key: "sound.clip.turnwaste-2-card-tap", en: "Card Tap 2", ptBR: "Toque de carta 2"),
        LocalizedLine(key: "sound.clip.turnwaste-3-card-tap", en: "Card Tap 3", ptBR: "Toque de carta 3"),
        LocalizedLine(key: "sound.clip.turnwaste-4-card-tap", en: "Card Tap 4", ptBR: "Toque de carta 4"),
        LocalizedLine(key: "sound.clip.move-1-card-slide", en: "Card Slide 1", ptBR: "Deslizar carta 1"),
        LocalizedLine(key: "sound.clip.move-2-card-slide", en: "Card Slide 2", ptBR: "Deslizar carta 2"),
        LocalizedLine(key: "sound.clip.drop-1-card-slap", en: "Card Slap 1", ptBR: "Estalo de carta 1"),
        LocalizedLine(key: "sound.clip.drop-2-card-slap", en: "Card Slap 2", ptBR: "Estalo de carta 2"),
        LocalizedLine(key: "sound.clip.drop-3-card-slap", en: "Card Slap 3", ptBR: "Estalo de carta 3"),
        LocalizedLine(key: "sound.clip.cards-pack-take-out-1", en: "Pack Take Out 1", ptBR: "Tirar do maço 1"),
        LocalizedLine(key: "sound.clip.cards-pack-take-out-2", en: "Pack Take Out 2", ptBR: "Tirar do maço 2"),
        LocalizedLine(key: "sound.clip.card-fan-1", en: "Card Fan", ptBR: "Leque de cartas"),
        LocalizedLine(key: "sound.clip.card-slide-1", en: "Card Slide 1", ptBR: "Deslizar carta 1"),
        LocalizedLine(key: "sound.clip.card-slide-2", en: "Card Slide 2", ptBR: "Deslizar carta 2"),
        LocalizedLine(key: "sound.clip.card-slide-3", en: "Card Slide 3", ptBR: "Deslizar carta 3"),
        LocalizedLine(key: "sound.clip.card-slide-4", en: "Card Slide 4", ptBR: "Deslizar carta 4"),
        LocalizedLine(key: "sound.clip.card-slide-5", en: "Card Slide 5", ptBR: "Deslizar carta 5"),
        LocalizedLine(key: "sound.clip.card-slide-6", en: "Card Slide 6", ptBR: "Deslizar carta 6"),
        LocalizedLine(key: "sound.clip.card-slide-7", en: "Card Slide 7", ptBR: "Deslizar carta 7"),
        LocalizedLine(key: "sound.clip.card-slide-8", en: "Card Slide 8", ptBR: "Deslizar carta 8"),
        LocalizedLine(key: "sound.clip.card-place-1", en: "Card Place 1", ptBR: "Pousar carta 1"),
        LocalizedLine(key: "sound.clip.card-place-2", en: "Card Place 2", ptBR: "Pousar carta 2"),
        LocalizedLine(key: "sound.clip.card-place-3", en: "Card Place 3", ptBR: "Pousar carta 3"),
        LocalizedLine(key: "sound.clip.card-place-4", en: "Card Place 4", ptBR: "Pousar carta 4"),
        LocalizedLine(key: "sound.clip.01-piano-vitoria", en: "Piano", ptBR: "Piano"),
        LocalizedLine(key: "sound.clip.02-vibrafone-vitoria", en: "Vibraphone", ptBR: "Vibrafone"),
        LocalizedLine(key: "sound.clip.03-fanfarra-classica", en: "Classic Fanfare", ptBR: "Fanfarra clássica"),
        LocalizedLine(key: "sound.clip.04-pizzicato-subindo", en: "Rising Pizzicato", ptBR: "Pizzicato subindo"),
        LocalizedLine(key: "sound.clip.05-cordas-dedilhadas-vitoria", en: "Plucked Strings", ptBR: "Cordas dedilhadas"),
        LocalizedLine(key: "sound.clip.06-steeldrum-subindo", en: "Rising Steel Drum", ptBR: "Steel drum subindo"),
        LocalizedLine(key: "settings.soundCasino", en: "Casino", ptBR: "Cassino"),
        LocalizedLine(key: "settings.automaticHints", en: "Automatic Hints", ptBR: "Dicas automáticas"),
        LocalizedLine(key: "settings.automaticHintsOn", en: "Automatic hints on", ptBR: "Dicas automáticas ligadas"),
        LocalizedLine(key: "settings.automaticHintsOff", en: "Automatic hints off", ptBR: "Dicas automáticas desligadas"),
        LocalizedLine(key: "settings.automaticHintsHelp", en: "Outline a legal place while a card is selected", ptBR: "Marcar um destino válido enquanto uma carta está selecionada"),
        LocalizedLine(key: "settings.doubleClick", en: "Double-Click", ptBR: "Clique duplo"),
        LocalizedLine(key: "settings.doubleClick.anyValidMove", en: "Any valid move", ptBR: "Qualquer jogada válida"),
        LocalizedLine(key: "settings.doubleClick.foundationsOnly", en: "Foundations only", ptBR: "Somente fundações"),
        LocalizedLine(key: "settings.doubleClick.off", en: "Off", ptBR: "Desativado"),
        LocalizedLine(key: "settings.doubleClickHelp", en: "Choose where double-clicking a card sends it.", ptBR: "Escolha para onde um clique duplo envia a carta."),
        LocalizedLine(key: "settings.automaticAutoComplete", en: "Automatic Auto-Complete", ptBR: "Conclusão automática ao jogar"),
        LocalizedLine(key: "settings.automaticAutoCompleteHelp", en: "Automatically move safe cards to foundations as they become available.", ptBR: "Move cartas seguras para as fundações automaticamente assim que ficarem disponíveis."),
        LocalizedLine(key: "menu.showGame", en: "Show Game", ptBR: "Mostrar o jogo"),
        LocalizedLine(key: "win.title", en: "Won", ptBR: "Vitória"),
        LocalizedLine(key: "win.detail", en: "%1$@ · %2$@", ptBR: "%1$@ · %2$@"),
        LocalizedLine(key: "status.solverHintSearching", en: "The solver is still looking for the next move on the solution path.", ptBR: "O solucionador ainda está procurando a próxima jogada do caminho da solução."),
        LocalizedLine(key: "status.solverHintNoRoute", en: "The solver has no next move on the solution path for this position yet. It is checking again.", ptBR: "O solucionador ainda não tem a próxima jogada do caminho da solução para esta posição. Ele está verificando de novo."),
        LocalizedLine(key: "status.noMoves", en: "No moves.", ptBR: "Não há jogadas."),
        LocalizedLine(key: "status.nothingToFinish", en: "Nothing to finish automatically.", ptBR: "Nada para concluir automaticamente."),
        LocalizedLine(key: "status.dealFromStock", en: "Deal from the stock.", ptBR: "Compre do monte."),
        LocalizedLine(key: "card.faceDown", en: "Face-down card", ptBR: "Carta virada"),
        LocalizedLine(key: "a11y.action.autoMove", en: "Auto-move", ptBR: "Mover automaticamente"),
        LocalizedLine(key: "a11y.action.select", en: "Select", ptBR: "Selecionar"),
        LocalizedLine(key: "a11y.action.deselect", en: "Deselect", ptBR: "Desmarcar"),
        LocalizedLine(key: "a11y.action.dropHere", en: "Drop here", ptBR: "Soltar aqui"),
        LocalizedLine(key: "a11y.selected", en: "Selected", ptBR: "Selecionada"),
        LocalizedLine(key: "a11y.empty", en: "empty", ptBR: "vazia"),
        LocalizedLine(key: "a11y.cardCount", en: "%d cards", ptBR: "%d cartas"),
        LocalizedLine(key: "a11y.pilePosition", en: "card %1$d of %2$d", ptBR: "carta %1$d de %2$d"),
        LocalizedLine(key: "a11y.dropTarget", en: "Place for the selected card", ptBR: "Destino da carta selecionada"),
        LocalizedLine(key: "a11y.blocked", en: "That move is not allowed.", ptBR: "Essa jogada não é permitida."),
        LocalizedLine(key: "a11y.noSelection", en: "No card is selected.", ptBR: "Nenhuma carta está selecionada."),
        LocalizedLine(key: "card.name", en: "%1$@ of %2$@", ptBR: "%1$@ de %2$@"),
        LocalizedLine(key: "language.menu", en: "Language", ptBR: "Idioma"),
        LocalizedLine(key: "language.system", en: "System Default", ptBR: "Padrão do sistema"),
        LocalizedLine(key: "language.english", en: "English", ptBR: "Inglês"),
        LocalizedLine(key: "language.portuguese", en: "Português do Brasil", ptBR: "Português do Brasil"),
        LocalizedLine(key: "hint.dealStock", en: "Deal from the stock", ptBR: "Comprar do monte"),
        LocalizedLine(key: "hint.turnWaste", en: "Turn the waste", ptBR: "Virar o descarte"),
        LocalizedLine(key: "hint.dealCard", en: "Deal a card", ptBR: "Comprar uma carta"),
        LocalizedLine(key: "hint.dealRow", en: "Deal a row", ptBR: "Distribuir uma fileira"),
        LocalizedLine(key: "hint.moveOnto", en: "Move %1$@ onto %2$@", ptBR: "Mover %1$@ sobre %2$@"),
        LocalizedLine(key: "hint.moveTo", en: "Move %1$@ to %2$@", ptBR: "Mover %1$@ para %2$@"),
        LocalizedLine(key: "hint.moveCountOnto", en: "Move %1$@ (%2$d cards) onto %3$@", ptBR: "Mover %1$@ (%2$d cartas) sobre %3$@"),
        LocalizedLine(key: "hint.moveCountTo", en: "Move %1$@ (%2$d cards) to %3$@", ptBR: "Mover %1$@ (%2$d cartas) para %3$@"),
        LocalizedLine(key: "hint.playOnto", en: "Play %1$@ onto %2$@", ptBR: "Jogar %1$@ sobre %2$@"),
        LocalizedLine(key: "hint.discard", en: "Discard %1$@", ptBR: "Descartar %1$@"),
        LocalizedLine(key: "hint.removeKing", en: "Remove the King of %1$@", ptBR: "Remover o Rei de %1$@"),
        LocalizedLine(key: "hint.pair", en: "Pair %1$@ with %2$@", ptBR: "Formar par de %1$@ com %2$@"),
        LocalizedLine(key: "pile.stock", en: "Stock", ptBR: "Monte"),
        LocalizedLine(key: "pile.waste", en: "Waste", ptBR: "Descarte"),
        LocalizedLine(key: "pile.discard", en: "Discard", ptBR: "Descarte"),
        LocalizedLine(key: "pile.reserve", en: "Reserve", ptBR: "Reserva"),
        LocalizedLine(key: "pile.row", en: "Row", ptBR: "Fileira"),
        LocalizedLine(key: "pile.column", en: "Column %d", ptBR: "Coluna %d"),
        LocalizedLine(key: "pile.freeCell", en: "Free Cell %d", ptBR: "Célula livre %d"),
        LocalizedLine(key: "pile.foundation", en: "Foundation %d", ptBR: "Fundação %d"),
        LocalizedLine(key: "pile.foundationSuit", en: "Foundation %1$@", ptBR: "Fundação de %1$@"),
        LocalizedLine(key: "pile.pyramid", en: "Pyramid %d", ptBR: "Pirâmide %d"),
        LocalizedLine(key: "pile.peak", en: "Peak %d", ptBR: "Pico %d"),
        LocalizedLine(key: "history.title", en: "Move History", ptBR: "Histórico de jogadas"),
        LocalizedLine(key: "history.button", en: "Move History", ptBR: "Histórico de jogadas"),
        LocalizedLine(key: "history.buttonHelp", en: "Show the moves of this deal, without the undone ones, and copy or export them", ptBR: "Mostrar as jogadas desta distribuição, sem as desfeitas, e copiar ou exportar"),
        LocalizedLine(key: "history.game", en: "Game", ptBR: "Jogo"),
        LocalizedLine(key: "history.seed", en: "Seed", ptBR: "Semente"),
        LocalizedLine(key: "history.distribution", en: "Distribution", ptBR: "Distribuição"),
        LocalizedLine(key: "history.distribution.knownSolvable", en: "Known solvable", ptBR: "Solucionável conhecida"),
        LocalizedLine(key: "history.distribution.other", en: "Regular deal", ptBR: "Distribuição comum"),
        LocalizedLine(key: "history.status", en: "Status", ptBR: "Situação"),
        LocalizedLine(key: "history.status.inProgress", en: "In progress", ptBR: "Em andamento"),
        LocalizedLine(key: "history.status.won", en: "Won", ptBR: "Vitória"),
        LocalizedLine(key: "history.time", en: "Time", ptBR: "Tempo"),
        LocalizedLine(key: "history.netMoves", en: "Net moves", ptBR: "Jogadas líquidas"),
        LocalizedLine(key: "history.undos", en: "Undos", ptBR: "Desfazimentos"),
        LocalizedLine(key: "history.empty", en: "No moves yet. Copy and export still include the game, seed, distribution, and initial layout.", ptBR: "Nenhuma jogada ainda. Copiar e exportar já levam o jogo, a semente, a distribuição e o layout inicial."),
        LocalizedLine(key: "history.copy", en: "Copy", ptBR: "Copiar"),
        LocalizedLine(key: "history.copied", en: "Copied!", ptBR: "Copiado!"),
        LocalizedLine(key: "history.export", en: "Export…", ptBR: "Exportar…"),
        LocalizedLine(key: "history.exportJSON", en: "JSON (for AI and replay)", ptBR: "JSON (para IA e replay)"),
        LocalizedLine(key: "history.exportCSV", en: "CSV (for spreadsheets)", ptBR: "CSV (para planilhas)"),
        LocalizedLine(key: "history.exportFailed", en: "The file could not be saved.", ptBR: "Não foi possível salvar o arquivo."),
        LocalizedLine(key: "history.done", en: "Done", ptBR: "OK"),
        LocalizedLine(key: "history.listLabel", en: "Moves", ptBR: "Jogadas"),
        LocalizedLine(key: "history.revealed.one", en: "revealed %@", ptBR: "virou %@"),
        LocalizedLine(key: "history.revealed.many", en: "revealed %@", ptBR: "virou %@"),
        LocalizedLine(key: "history.completedSuit.one", en: "completed suit", ptBR: "completou naipe"),
        LocalizedLine(key: "history.completedSuit.many", en: "completed %d suits", ptBR: "completou %d naipes"),
        LocalizedLine(key: "history.wonNote", en: "won", ptBR: "venceu"),
        LocalizedLine(key: "history.dealStock", en: "Dealt from stock", ptBR: "Distribuiu do monte"),
        LocalizedLine(key: "history.dealRow", en: "Dealt a row", ptBR: "Distribuiu uma fileira"),
        LocalizedLine(key: "history.dealCard", en: "Dealt a card", ptBR: "Distribuiu uma carta"),
        LocalizedLine(key: "history.turnWaste", en: "Turned the waste", ptBR: "Virou o descarte"),
        LocalizedLine(key: "history.redeal", en: "Redealt", ptBR: "Redistribuiu"),
        LocalizedLine(key: "history.pairRemove", en: "Removed pair %@", ptBR: "Removeu par %@"),
        LocalizedLine(key: "history.singleRemove", en: "Removed %@", ptBR: "Removeu %@"),
        LocalizedLine(key: "history.accordion", en: "%@ (position %d) onto %@ (position %d)", ptBR: "%@ (posição %d) sobre %@ (posição %d)"),
        LocalizedLine(key: "history.pile.foundation", en: "Foundation", ptBR: "Fundação"),
        LocalizedLine(key: "history.pile.redeal", en: "Redeal", ptBR: "Redistribuir"),
        LocalizedLine(key: "history.pile.aces", en: "Aces", ptBR: "Ases"),
        LocalizedLine(key: "history.pile.pile", en: "Pile %d", ptBR: "Pilha %d"),
        LocalizedLine(key: "history.pile.place", en: "Place %d", ptBR: "Lugar %d"),
        LocalizedLine(key: "history.pile.cell", en: "Cell %d", ptBR: "Casa %d"),
        LocalizedLine(key: "history.pile.card", en: "Card %d", ptBR: "Carta %d"),
        LocalizedLine(key: "history.pile.row", en: "Row %d", ptBR: "Fileira %d"),
        LocalizedLine(key: "history.pile.reserve", en: "Reserve %d", ptBR: "Reserva %d"),
        LocalizedLine(key: "history.pile.kings", en: "Kings", ptBR: "Reis"),
        LocalizedLine(key: "history.pile.sultan", en: "Sultan", ptBR: "Sultão"),
        LocalizedLine(key: "history.pile.clock", en: "Clock %d", ptBR: "Relógio %d"),
        LocalizedLine(key: "history.csv.move", en: "move", ptBR: "jogada"),
        LocalizedLine(key: "history.csv.game", en: "game", ptBR: "jogo"),
        LocalizedLine(key: "history.csv.seed", en: "seed", ptBR: "semente"),
        // CSV headers are intentionally ASCII-only for spreadsheet compatibility.
        LocalizedLine(key: "history.csv.distribution", en: "distribution", ptBR: "distribuicao"),
        LocalizedLine(key: "history.csv.action", en: "action", ptBR: "acao"),
        LocalizedLine(key: "history.csv.cards", en: "cards", ptBR: "cartas"),
        LocalizedLine(key: "history.csv.fromPile", en: "from_pile", ptBR: "pilha_origem"),
        LocalizedLine(key: "history.csv.toPile", en: "to_pile", ptBR: "pilha_destino"),
        LocalizedLine(key: "history.csv.revealedCard", en: "revealed_card", ptBR: "carta_virada"),
        LocalizedLine(key: "history.csv.description", en: "description", ptBR: "descricao"),
        LocalizedLine(key: "suit.clubs", en: "Clubs", ptBR: "Paus"),
        LocalizedLine(key: "suit.diamonds", en: "Diamonds", ptBR: "Ouros"),
        LocalizedLine(key: "suit.hearts", en: "Hearts", ptBR: "Copas"),
        LocalizedLine(key: "suit.spades", en: "Spades", ptBR: "Espadas"),
        LocalizedLine(key: "rank.ace", en: "Ace", ptBR: "Ás"),
        LocalizedLine(key: "rank.jack", en: "Jack", ptBR: "Valete"),
        LocalizedLine(key: "rank.queen", en: "Queen", ptBR: "Dama"),
        LocalizedLine(key: "rank.king", en: "King", ptBR: "Rei"),
        LocalizedLine(key: "settings.diagnostics", en: "Diagnostics", ptBR: "Diagnóstico"),
        LocalizedLine(key: "diagnostics.exportMenu", en: "Export Diagnostics…", ptBR: "Exportar diagnóstico…"),
        LocalizedLine(key: "diagnostics.toggle.title", en: "Local Diagnostic Logging", ptBR: "Registro local de diagnóstico"),
        LocalizedLine(key: "diagnostics.toggle.caption", en: "Off by default. When enabled, saves technical diagnostics (chip, macOS version, window state, Metal performance, and hangs) strictly on this Mac. Nothing is ever sent over the network unless you export and share a report yourself.", ptBR: "Desativado por padrão. Quando ativado, salva diagnósticos técnicos (chip, versão do macOS, estado da janela, desempenho do Metal e travamentos) estritamente neste Mac. Nada é enviado pela rede, a menos que você exporte e compartilhe um relatório por conta própria."),
        LocalizedLine(key: "diagnostics.storage.section", en: "Storage & Privacy", ptBR: "Armazenamento e privacidade"),
        LocalizedLine(key: "diagnostics.storage.folder", en: "Logs Folder", ptBR: "Pasta de logs"),
        LocalizedLine(key: "diagnostics.storage.retention", en: "Bounded to about 2 MB with automatic rotation. Home paths are redacted as ~.", ptBR: "Limitado a cerca de 2 MB com rotação automática. O caminho da sua pasta pessoal é ocultado como ~."),
        LocalizedLine(key: "diagnostics.actions.export", en: "Export Diagnostics…", ptBR: "Exportar diagnóstico…"),
        LocalizedLine(key: "diagnostics.actions.reveal", en: "Reveal Logs Folder", ptBR: "Mostrar pasta de logs"),
        LocalizedLine(key: "diagnostics.actions.clear", en: "Clear Logs", ptBR: "Limpar logs"),
        LocalizedLine(key: "diagnostics.export.title", en: "Export Diagnostics", ptBR: "Exportar diagnóstico"),
        LocalizedLine(key: "alert.ok", en: "OK", ptBR: "OK"),
        LocalizedLine(key: "diagnostics.export.failed", en: "Could not save the diagnostics report.", ptBR: "Não foi possível salvar o relatório de diagnóstico."),
        LocalizedLine(key: "diagnostics.offAlert.title", en: "Diagnostic Logging Is Off", ptBR: "O registro de diagnóstico está desativado"),
        LocalizedLine(key: "diagnostics.offAlert.message", en: "Continuous diagnostic logging is turned off by default to respect your privacy. You can export the current technical snapshot now, or open Settings to turn local logging on first.", ptBR: "O registro contínuo de diagnóstico vem desativado por padrão para respeitar sua privacidade. Você pode exportar agora apenas o resumo técnico atual ou abrir os Ajustes para ativar o registro local primeiro."),
        LocalizedLine(key: "diagnostics.offAlert.exportSnapshot", en: "Export Snapshot Only", ptBR: "Exportar só o resumo"),
        LocalizedLine(key: "diagnostics.offAlert.openSettings", en: "Open Settings…", ptBR: "Abrir Ajustes…"),
        LocalizedLine(key: "diagnostics.offAlert.cancel", en: "Cancel", ptBR: "Cancelar"),
        LocalizedLine(key: "settings.data.section", en: "Data", ptBR: "Dados"),
        LocalizedLine(key: "settings.data.solverDeals.section", en: "Solver Deals", ptBR: "Distribuições do solucionador"),
        LocalizedLine(key: "settings.data.solverDeals.caption", en: "Deals the solver proved winnable are saved in a local database. Export them to share with another Mac, or import a file to merge it here without duplicates.", ptBR: "As distribuições que o solucionador provou terem solução ficam guardadas num banco de dados local. Exporte para compartilhar com outro Mac, ou importe um arquivo para juntar aqui sem duplicatas."),
        LocalizedLine(key: "settings.data.solverDeals.saved", en: "Saved solvable deals", ptBR: "Distribuições solucionáveis guardadas"),
        LocalizedLine(key: "settings.data.solverDeals.count", en: "%d", ptBR: "%d"),
        LocalizedLine(key: "settings.data.solverDeals.export", en: "Export Solver Deals…", ptBR: "Exportar distribuições do solucionador…"),
        LocalizedLine(key: "settings.data.solverDeals.import", en: "Import & Reconcile Solver Deals…", ptBR: "Importar e reconciliar distribuições do solucionador…"),
        LocalizedLine(key: "settings.data.solverDeals.lastImport", en: "Last import: %d added, %d updated, %d unchanged, %d saved in all.", ptBR: "Última importação: %d adicionadas, %d atualizadas, %d sem mudança, %d guardadas no total."),
        LocalizedLine(key: "settings.data.solverDeals.exportFailed", en: "The solver deals could not be exported.", ptBR: "Não foi possível exportar as distribuições do solucionador."),
        LocalizedLine(key: "settings.data.solverDeals.invalid", en: "This file is not a readable SQLite database.", ptBR: "Este arquivo não é um banco de dados SQLite legível."),
        LocalizedLine(key: "settings.data.solverDeals.notSolverDeals", en: "This file is not a Glass Solitaire solver deals export.", ptBR: "Este arquivo não é uma exportação de distribuições do solucionador do Glass Solitaire."),
        LocalizedLine(key: "settings.data.solverDeals.newerSchema", en: "This file was made by a newer version of Glass Solitaire.", ptBR: "Este arquivo foi feito por uma versão mais nova do Glass Solitaire."),
        LocalizedLine(key: "settings.eraseLocalData", en: "Erase Local Data…", ptBR: "Apagar dados locais…"),
        LocalizedLine(key: "settings.eraseLocalData.caption", en: "Removes saved games, statistics, favorites, preferences, and local configuration from this Mac.", ptBR: "Remove deste Mac os jogos salvos, as estatísticas, os favoritos, as preferências e a configuração local."),
        LocalizedLine(key: "settings.eraseLocalData.title", en: "Erase local data?", ptBR: "Apagar dados locais?"),
        LocalizedLine(key: "settings.eraseLocalData.message", en: "This removes saved games, statistics, favorites, preferences, and local configuration from this Mac and returns Glass Solitaire to its original settings. This action cannot be undone.", ptBR: "Isso remove deste Mac os jogos salvos, as estatísticas, os favoritos, as preferências e a configuração local e devolve o Glass Solitaire aos ajustes originais. Esta ação não pode ser desfeita."),
        LocalizedLine(key: "settings.eraseLocalData.confirm", en: "Erase Local Data", ptBR: "Apagar dados locais"),
        LocalizedLine(key: "settings.eraseLocalData.cancel", en: "Cancel", ptBR: "Cancelar")
    ]
}

public enum StringCatalog {
    private static let english = assemble(.en)
    private static let portuguese = assemble(.ptBR)

    public static func text(_ key: String, _ language: CatalogLanguage) -> String {
        let table = language == .ptBR ? portuguese : english
        if let value = table[key], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return value
        }
        if let value = english[key], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return value
        }
        return key
    }

    /// Fills the version placeholder in an update string. Uses a plain replacement so a catalog
    /// string can never reach the player with a literal "%@" left in it.
    public static func updateText(_ key: String, _ language: CatalogLanguage, version: String) -> String {
        text(key, language).replacingOccurrences(of: "%@", with: version)
    }

    public static func format(_ key: String, _ language: CatalogLanguage, _ arguments: CVarArg...) -> String {
        let template = text(key, language)
        return String(format: template, locale: language.locale, arguments: arguments)
    }

    public static func table(_ language: CatalogLanguage) -> [String: String] {
        language == .ptBR ? portuguese : english
    }

    public static func categoryKey(for englishCategory: String) -> String {
        switch englishCategory {
        case "Klondike type": "category.klondike"
        case "FreeCell type": "category.freecell"
        case "Spider type": "category.spider"
        case "Yukon type": "category.yukon"
        case "Baker's Dozen type": "category.bakersDozen"
        case "Fan type": "category.fan"
        case "Beleaguered Castle type": "category.beleagueredCastle"
        case "Raglan type": "category.raglan"
        case "Forty Thieves type": "category.fortyThieves"
        case "Canfield type": "category.canfield"
        case "Pairing type": "category.pairing"
        case "Golf type": "category.golf"
        case "Aces Up type": "category.acesUp"
        case "Accordion type": "category.accordion"
        case "Gypsy type": "category.gypsy"
        case "Calculation type": "category.calculation"
        case "Numerica type": "category.numerica"
        case "Montana type": "category.montana"
        case "Terrace type": "category.terrace"
        case "Clock type": "category.clock"
        case "Sultan type": "category.sultan"
        case "Osmosis type": "category.osmosis"
        case "Carpet type": "category.carpet"
        default: "category.unknown.\(englishCategory)"
        }
    }

    public static func languageTitle(_ language: AppLanguage, displayedIn ui: CatalogLanguage) -> String {
        switch language {
        case .system: text("language.system", ui)
        case .en: text("language.english", ui)
        case .ptBR: text("language.portuguese", ui)
        }
    }

    private static func assemble(_ language: CatalogLanguage) -> [String: String] {
        var map: [String: String] = [:]
        for line in InterfaceCopy.lines {
            map[line.key] = language == .en ? line.en : line.ptBR
        }
        for meta in GameCatalog.allMetadata {
            let nameKey = "game.\(meta.id).name"
            let rulesKey = "game.\(meta.id).rules"
            let category = categoryKey(for: meta.category)
            if language == .en {
                map[nameKey] = meta.name
                map[rulesKey] = meta.rulesSummary
                map[category] = meta.category
            } else {
                map[nameKey] = GameTranslations.games[meta.id]?.name ?? ""
                map[rulesKey] = GameTranslations.games[meta.id]?.rules ?? ""
                map[category] = GameTranslations.categories[meta.category] ?? ""
            }
        }
        for difficulty in Difficulty.allCases {
            if language == .en {
                map[difficulty.localizationKey] = difficulty.label
            } else {
                map[difficulty.localizationKey] = GameTranslations.difficulties[difficulty] ?? ""
            }
        }
        return map
    }
}

extension Suit {
    public func localizedName(_ language: CatalogLanguage) -> String {
        switch self {
        case .clubs: StringCatalog.text("suit.clubs", language)
        case .diamonds: StringCatalog.text("suit.diamonds", language)
        case .hearts: StringCatalog.text("suit.hearts", language)
        case .spades: StringCatalog.text("suit.spades", language)
        }
    }
}

extension Rank {
    public func localizedName(_ language: CatalogLanguage) -> String {
        switch self {
        case .ace: StringCatalog.text("rank.ace", language)
        case .jack: StringCatalog.text("rank.jack", language)
        case .queen: StringCatalog.text("rank.queen", language)
        case .king: StringCatalog.text("rank.king", language)
        default: symbol
        }
    }
}

extension Card {
    public func named(_ language: CatalogLanguage) -> String {
        StringCatalog.format("card.name", language, rank.localizedName(language), suit.localizedName(language))
    }
}

public enum PileTitle {
    public static func localized(_ label: String, language: CatalogLanguage) -> String {
        switch label {
        case "Stock": return StringCatalog.text("pile.stock", language)
        case "Waste": return StringCatalog.text("pile.waste", language)
        case "Discard": return StringCatalog.text("pile.discard", language)
        case "Reserve": return StringCatalog.text("pile.reserve", language)
        case "Row": return StringCatalog.text("pile.row", language)
        case "Foundation": return StringCatalog.text("history.pile.foundation", language)
        case "Redeal": return StringCatalog.text("history.pile.redeal", language)
        case "Aces": return StringCatalog.text("history.pile.aces", language)
        case "Kings": return StringCatalog.text("history.pile.kings", language)
        case "Sultan": return StringCatalog.text("history.pile.sultan", language)
        default: break
        }
        if let number = integer(after: "Column ", in: label) {
            return StringCatalog.format("pile.column", language, number)
        }
        if let number = integer(after: "Free Cell ", in: label) {
            return StringCatalog.format("pile.freeCell", language, number)
        }
        if let number = integer(after: "Pyramid ", in: label) {
            return StringCatalog.format("pile.pyramid", language, number)
        }
        if let number = integer(after: "Peak ", in: label) {
            return StringCatalog.format("pile.peak", language, number)
        }
        let numbered: [(String, String)] = [
            ("Pile ", "history.pile.pile"),
            ("Place ", "history.pile.place"),
            ("Cell ", "history.pile.cell"),
            ("Card ", "history.pile.card"),
            ("Row ", "history.pile.row"),
            ("Reserve ", "history.pile.reserve"),
            ("Clock ", "history.pile.clock")
        ]
        for (prefix, key) in numbered {
            if let number = integer(after: prefix, in: label) {
                return StringCatalog.format(key, language, number)
            }
        }
        if label.hasPrefix("Foundation ") {
            let rest = String(label.dropFirst("Foundation ".count))
            if let suit = Suit.allCases.first(where: { $0.name == rest }) {
                return StringCatalog.format("pile.foundationSuit", language, suit.localizedName(language))
            }
            if let number = Int(rest) {
                return StringCatalog.format("pile.foundation", language, number)
            }
        }
        return label
    }

    private static func integer(after prefix: String, in label: String) -> Int? {
        guard label.hasPrefix(prefix) else { return nil }
        return Int(label.dropFirst(prefix.count))
    }
}
