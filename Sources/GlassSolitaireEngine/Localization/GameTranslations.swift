import Foundation

struct GameTranslation: Sendable {
    var name: String
    var rules: String
}

/// Brazilian Portuguese names and rules. English display text stays on `GameMetadata`.
enum GameTranslations {
    static let games: [String: GameTranslation] = {
        var map: [String: GameTranslation] = [
        "klondike": GameTranslation(
            name: "Klondike paciência",
            rules: "Distribua sete colunas, com uma carta a mais em cada uma. Monte em ordem decrescente, alternando as cores. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás. Compre uma carta do monte. O descarte pode ser virado sem limite."
        ),
        "klondike-draw3": GameTranslation(
            name: "Klondike paciência (Comprar 3)",
            rules: "A mesma distribuição do Klondike, mas o monte vira três cartas de cada vez. Só a carta de cima do descarte entra em jogo. O descarte pode ser virado sem limite."
        ),
        "freecell": GameTranslation(
            name: "FreeCell",
            rules: "Todas as cartas são distribuídas viradas para cima em oito colunas. Quatro células livres guardam uma carta cada. Monte em ordem decrescente, alternando as cores. Mova uma sequência quando as células livres e as colunas vazias puderem recebê-la. As fundações sobem por naipe, a partir do Ás. Qualquer carta pode ocupar uma coluna vazia."
        ),
        "spider-1": GameTranslation(
            name: "Paciência Spider (1 naipe)",
            rules: "Dois baralhos de Espadas e dez colunas. Monte em ordem decrescente, de qualquer naipe. Só uma sequência do mesmo naipe pode ser movida. Uma sequência de Rei a Ás do mesmo naipe sai da mesa. Distribua uma nova fileira quando nenhuma coluna estiver vazia."
        ),
        "spider-2": GameTranslation(
            name: "Paciência Spider (2 naipes)",
            rules: "Spider jogado com Copas e Espadas. Monte em ordem decrescente. Mova apenas uma sequência do mesmo naipe. Naipes completos, de Rei a Ás, são removidos. Distribua uma fileira somente quando todas as colunas tiverem carta."
        ),
        "spider-4": GameTranslation(
            name: "Paciência Spider (4 naipes)",
            rules: "Spider clássico com dois baralhos completos. Monte em ordem decrescente e mova apenas sequências do mesmo naipe. Oito naipes completos vencem o jogo. O monte distribui uma carta para cada coluna."
        ),
        "yukon": GameTranslation(
            name: "Paciência Yukon",
            rules: "Sete colunas. A carta virada que você pega leva todas as cartas acima dela, mesmo fora de sequência. A carta pega precisa montar em ordem decrescente, alternando as cores. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás. Não há monte."
        ),
        "bakers-dozen": GameTranslation(
            name: "Dúzia do Padeiro",
            rules: "Treze colunas de quatro cartas viradas para cima. Os Reis vão para baixo das outras cartas da coluna. Monte em ordem decrescente, uma carta de cada vez. Colunas vazias continuam vazias. As fundações sobem por naipe, a partir do Ás."
        ),
        "forty-thieves": GameTranslation(
            name: "40 Ladrões",
            rules: "Dois baralhos e dez colunas de quatro cartas viradas para cima. Monte em ordem decrescente por naipe, uma carta de cada vez. Qualquer carta pode ocupar uma coluna vazia. Oito fundações sobem por naipe, a partir do Ás. Compre uma carta. Sem nova distribuição."
        ),
        "canfield": GameTranslation(
            name: "Canfield",
            rules: "A primeira carta define a base das fundações. Treze cartas formam a reserva. Quatro cartas do tabuleiro montam em ordem decrescente, alternando as cores, e o Ás continua no Rei. Mova uma carta, ou a coluna inteira quando ela for uma sequência correta. Colunas vazias são preenchidas pela reserva. Compre três cartas, com novas distribuições ilimitadas."
        ),
        "pyramid": GameTranslation(
            name: "Pirâmide",
            rules: "Vinte e oito cartas formam uma pirâmide. Uma carta fica livre quando nada a cobre. Remova um Rei sozinho, ou duas cartas livres cujos valores somem 13, inclusive o descarte e a carta virada do monte. Compre o monte uma carta de cada vez. O descarte pode ser virado mais duas vezes, em três passagens no total. Retire todas as cartas."
        ),
        "golf": GameTranslation(
            name: "Golf",
            rules: "Sete colunas de cinco cartas, todas viradas para cima. Só a carta de cima de uma coluna joga, e apenas sobre o descarte, um valor acima ou abaixo, de qualquer naipe. O Rei não encontra o Ás. Compre uma carta. Sem nova distribuição. Esvazie as colunas."
        ),
        "tripeaks": GameTranslation(
            name: "Três Picos",
            rules: "Três picos ficam sobre uma fileira de dez cartas. Uma carta joga quando as duas cartas que a cobrem saíram. Ela precisa ser um valor acima ou abaixo do descarte, de qualquer naipe, e o Rei encontra o Ás. Cartas descobertas viram para cima. Compre uma carta. Sem nova distribuição. Esvazie os picos."
        ),
        "aces-up": GameTranslation(
            name: "Ases para cima",
            rules: "Distribua quatro cartas. Descarte uma carta de cima quando outra carta de cima do mesmo naipe for maior. Os Ases são altos e não podem ser descartados. Mova uma carta de cima para uma coluna vazia. Distribua uma nova fileira de quatro. Termine com um Ás em cada coluna."
        ),
        "accordion": GameTranslation(
            name: "Acordeão",
            rules: "Distribua três cartas e depois uma de cada vez no fim da fileira. Mova uma carta uma ou três posições para a esquerda sobre uma carta do mesmo naipe ou do mesmo valor. A carta coberta sai e o espaço se fecha. Termine com uma única carta."
        ),
        "half-klondike": GameTranslation(
            name: "Meio Klondike",
            rules: "Klondike em quatro colunas. Monte em ordem decrescente, alternando as cores. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás. Compre uma carta. O descarte pode ser virado sem limite."
        ),
        "vegas-klondike": GameTranslation(
            name: "Klondike Las Vegas",
            rules: "Klondike com uma única passagem pelo monte. A pontuação começa negativa, no tamanho do baralho, e paga 5 por cada carta colocada numa fundação. Monte em ordem decrescente, alternando as cores. Colunas vazias recebem um Rei. Sem nova distribuição."
        ),
        "casino-klondike": GameTranslation(
            name: "Klondike Cassino",
            rules: "A pontuação de Las Vegas, com duas novas distribuições, três passagens no total. Monte em ordem decrescente, alternando as cores. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás. Compre uma carta."
        ),
        "trigon": GameTranslation(
            name: "Trígono",
            rules: "A distribuição triangular do Klondike. Monte em ordem decrescente por naipe e mova uma sequência do mesmo naipe. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás. Compre uma carta. O descarte pode ser virado sem limite."
        ),
        "thumb-and-pouch": GameTranslation(
            name: "Polegar e Bolsa",
            rules: "A distribuição triangular do Klondike. Monte em ordem decrescente em qualquer outro naipe, nunca no mesmo. Qualquer carta pode ocupar uma coluna vazia. As fundações sobem por naipe, a partir do Ás. Compre uma carta. Sem nova distribuição."
        ),
        "chinaman": GameTranslation(
            name: "Chinês",
            rules: "Polegar e Bolsa na mesma distribuição, mas o monte vira três cartas e as colunas vazias recebem um Rei. O descarte pode ser virado mais uma vez, em duas passagens no total."
        ),
        "whitehead": GameTranslation(
            name: "Whitehead",
            rules: "As sete colunas são distribuídas viradas para cima. Monte em ordem decrescente por cor. Só uma sequência do mesmo naipe pode ser movida. Qualquer carta pode ocupar uma coluna vazia. As fundações sobem por naipe, a partir do Ás. Compre uma carta. Sem nova distribuição."
        ),
        "smokey": GameTranslation(
            name: "Smokey",
            rules: "Whitehead, mas as colunas vazias recebem um Rei e o descarte pode ser virado mais duas vezes, em três passagens no total."
        ),
        "eastcliff": GameTranslation(
            name: "Penhasco do Leste",
            rules: "Sete colunas de três cartas, a última virada para cima. Monte em ordem decrescente, alternando as cores. Qualquer carta pode ocupar uma coluna vazia. As fundações sobem por naipe, a partir do Ás. Compre uma carta. Sem nova distribuição."
        ),
        "easthaven": GameTranslation(
            name: "Porto do Leste",
            rules: "Penhasco do Leste sem descarte. O monte distribui uma carta virada para cima em cada coluna, inclusive numa coluna vazia. Monte em ordem decrescente, alternando as cores. Qualquer carta pode ocupar uma coluna vazia. Sem nova distribuição."
        ),
        "westcliff": GameTranslation(
            name: "Penhasco do Oeste",
            rules: "Dez colunas de três cartas, a última virada para cima. Monte em ordem decrescente, alternando as cores. Qualquer carta pode ocupar uma coluna vazia. As fundações sobem por naipe, a partir do Ás, e uma carta colocada ali permanece. Compre uma carta. Sem nova distribuição."
        ),
        "westhaven": GameTranslation(
            name: "Porto do Oeste",
            rules: "Penhasco do Oeste sem descarte. O monte distribui uma carta virada para cima em cada coluna. As fundações sobem por naipe, a partir do Ás, e uma carta colocada ali permanece. Sem nova distribuição."
        ),
        "gypsy": GameTranslation(
            name: "Cigana",
            rules: "Dois baralhos e oito colunas de três cartas, a última virada para cima. Monte em ordem decrescente, alternando as cores. Qualquer carta pode ocupar uma coluna vazia. Oito fundações sobem por naipe, a partir do Ás. O monte distribui uma carta virada para cima em cada coluna. Sem nova distribuição."
        ),
        "relaxed-freecell": GameTranslation(
            name: "FreeCell Relaxado",
            rules: "A mesma distribuição do FreeCell. Monte em ordem decrescente, alternando as cores, e mova uma sequência inteira sem limite de células. Quatro células livres guardam uma carta cada. Qualquer carta pode ocupar uma coluna vazia. As fundações sobem por naipe, a partir do Ás."
        ),
        "bakers-game": GameTranslation(
            name: "Jogo do Padeiro",
            rules: "A mesma distribuição do FreeCell. Monte em ordem decrescente por naipe, e mova uma sequência só quando as células livres e as colunas vazias puderem recebê-la. Qualquer carta pode ocupar uma coluna vazia. As fundações sobem por naipe, a partir do Ás."
        ),
        "king-only-bakers-game": GameTranslation(
            name: "Jogo do Padeiro Só com Reis",
            rules: "Jogo do Padeiro, mas uma coluna vazia recebe apenas um Rei. Uma sequência pode ter só uma carta a mais que o número de células livres vazias. Colunas vazias não aumentam esse limite."
        ),
        "forecell": GameTranslation(
            name: "ForeCell",
            rules: "Oito colunas de seis cartas viradas para cima, e as quatro células livres começam ocupadas. Monte em ordem decrescente, alternando as cores. Colunas vazias recebem um Rei. Uma sequência pode ter só uma carta a mais que o número de células livres vazias."
        ),
        "eight-off": GameTranslation(
            name: "Oito Livres",
            rules: "Oito colunas de seis cartas viradas para cima. Oito células livres, quatro delas ocupadas no início. Monte em ordem decrescente por naipe. Colunas vazias recebem um Rei. Uma sequência pode ter só uma carta a mais que o número de células livres vazias."
        ),
        "seahaven-towers": GameTranslation(
            name: "Torres de Seahaven",
            rules: "Dez colunas de cinco cartas viradas para cima. Quatro células livres, e as duas do meio começam com uma carta. Monte em ordem decrescente por naipe. Colunas vazias recebem um Rei. Uma sequência pode ter só uma carta a mais que o número de células livres vazias."
        ),
        "penguin": GameTranslation(
            name: "Pinguim",
            rules: "As quatro cartas de um valor formam a base. Três abrem as fundações e a quarta entra no tabuleiro. Sete colunas de sete cartas viradas para cima e sete células livres vazias. Monte em ordem decrescente por naipe, e o Ás encontra o Rei. Uma coluna vazia recebe o valor logo abaixo da base. As fundações sobem por naipe a partir da base, e uma carta colocada ali permanece."
        ),
        "spiderette": GameTranslation(
            name: "Aranita",
            rules: "Um baralho em um triângulo de sete colunas, a última carta de cada coluna virada para cima. Monte em ordem decrescente, de qualquer naipe. Só uma sequência do mesmo naipe pode ser movida. Uma sequência de Rei a Ás de um naipe sai da mesa. Distribua uma nova fileira quando nenhuma coluna estiver vazia."
        ),
        "will-o-the-wisp": GameTranslation(
            name: "Fogo-fátuo",
            rules: "Sete colunas de três cartas, a última virada para cima. Monte em ordem decrescente, de qualquer naipe. Só uma sequência do mesmo naipe pode ser movida. Uma sequência de Rei a Ás de um naipe sai da mesa. Distribua uma nova fileira quando nenhuma coluna estiver vazia."
        ),
        "simple-simon": GameTranslation(
            name: "Simão Simples",
            rules: "Um baralho, tudo virado para cima: três colunas de oito, depois de sete até uma. Sem monte. Monte em ordem decrescente, de qualquer naipe. Uma sequência só pode trocar de naipe tantas vezes quantas as colunas vazias permitem, e a coluna vazia de destino não conta. Uma sequência de Rei a Ás de um naipe sai da mesa."
        ),
        "mrs-mop": GameTranslation(
            name: "Dona Mop",
            rules: "Dois baralhos distribuídos virados para cima em treze colunas de oito. Sem monte. Monte em ordem decrescente, de qualquer naipe. Só uma sequência do mesmo naipe pode ser movida. Uma sequência de Rei a Ás de um naipe sai da mesa. Qualquer carta pode ocupar uma coluna vazia."
        ),
        "scorpion": GameTranslation(
            name: "Escorpião",
            rules: "As quatro primeiras colunas têm três cartas viradas para baixo. Cada coluna fica com quatro cartas viradas para cima, e três cartas permanecem no monte. Monte em ordem decrescente por naipe. Mover uma carta virada leva todas as cartas acima dela. Colunas vazias recebem um Rei. Uma sequência de Rei a Ás de um naipe sai da mesa. O monte distribui uma carta virada para cima em cada coluna que alcançar."
        ),
        "wasp": GameTranslation(
            name: "Vespa",
            rules: "Escorpião, mas qualquer carta pode ocupar uma coluna vazia. Monte em ordem decrescente por naipe, e mover uma carta virada leva todas as cartas acima dela. Uma sequência de Rei a Ás de um naipe sai da mesa."
        ),
        "relaxed-spider": GameTranslation(
            name: "Spider Relaxado",
            rules: "Spider com quatro naipes. O monte distribui uma carta virada para cima em cada coluna que alcançar, inclusive numa coluna vazia, e pode distribuir uma fileira curta quando o monte for menor que o tabuleiro."
        ),
        "russian-solitaire": GameTranslation(
            name: "Paciência Russa",
            rules: "A mesma distribuição do Yukon. Monte em ordem decrescente por naipe. A carta virada que você pega leva todas as cartas acima dela. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás, e uma carta colocada ali permanece. Não há monte."
        ),
        "moosehide": GameTranslation(
            name: "Pele de Alce",
            rules: "A mesma distribuição do Yukon. Monte em ordem decrescente em qualquer naipe, menos o mesmo. A carta pega leva todas as cartas viradas acima dela. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás, e uma carta colocada ali permanece. Não há monte."
        ),
        "odessa": GameTranslation(
            name: "Odessa",
            rules: "Paciência Russa numa distribuição diferente: três fileiras viradas para baixo, duas viradas para cima, duas cartas a mais nas cinco colunas do meio e depois uma carta virada em cada coluna. Monte em ordem decrescente por naipe. Colunas vazias recebem um Rei. Não há monte."
        ),
        "alaska": GameTranslation(
            name: "Alasca",
            rules: "Paciência Russa que monta para cima ou para baixo por naipe, sem passar do Ás nem do Rei. A carta pega leva todas as cartas viradas acima dela. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás, e uma carta colocada ali permanece. Não há monte."
        ),
        "roslin": GameTranslation(
            name: "Roslin",
            rules: "Yukon que monta para cima ou para baixo, alternando as cores, sem dar a volta. A carta pega leva todas as cartas viradas acima dela. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás, e uma carta colocada ali permanece. Não há monte."
        ),
        "australian-patience": GameTranslation(
            name: "Paciência Australiana",
            rules: "Quatro cartas viradas para cima em cada uma de sete colunas. Monte em ordem decrescente por naipe, e a carta pega leva todas as cartas viradas acima dela. Colunas vazias recebem um Rei. As fundações sobem por naipe, a partir do Ás. Compre uma carta. Sem nova distribuição."
        ),
        "outback-patience": GameTranslation(
            name: "Paciência do Outback",
            rules: "Dois baralhos e oito colunas de sete cartas viradas para cima. Monte em ordem decrescente por naipe, e a carta pega leva todas as cartas viradas acima dela. Colunas vazias recebem um Rei. Oito fundações sobem por naipe, a partir do Ás. Compre uma carta. Sem nova distribuição."
        ),
        "tasmanian-patience": GameTranslation(
            name: "Paciência da Tasmânia",
            rules: "Paciência Australiana, mas o monte vira três cartas e o descarte pode ser virado sem limite. Monte em ordem decrescente por naipe. Colunas vazias recebem um Rei."
        ),
        "canberra": GameTranslation(
            name: "Canberra",
            rules: "Paciência Australiana com uma nova distribuição, duas passagens no total. Monte em ordem decrescente por naipe. Colunas vazias recebem um Rei. Compre uma carta."
        ),
        "raw-prawn": GameTranslation(
            name: "Camarão Cru",
            rules: "Paciência Australiana, mas qualquer carta pode ocupar uma coluna vazia. Monte em ordem decrescente por naipe. Compre uma carta. Sem nova distribuição."
        ),
        "bim-bom": GameTranslation(
            name: "Bim Bom",
            rules: "Dois baralhos e oito colunas de cinco cartas viradas para cima. Monte em ordem decrescente por naipe, e a carta pega leva todas as cartas viradas acima dela. Qualquer carta pode ocupar uma coluna vazia. Oito fundações sobem por naipe, a partir do Ás. Compre uma carta. Sem nova distribuição."
        ),
        "geoffrey": GameTranslation(
            name: "Geoffrey",
            rules: "Oito colunas. As quatro primeiras têm sete cartas viradas para cima. As quatro últimas têm quatro cartas viradas para baixo sob duas cartas viradas para cima. Monte em ordem decrescente por naipe. A carta pega leva todas as cartas viradas acima dela. Colunas vazias recebem um Rei. Não há monte."
        ),
        "queensland": GameTranslation(
            name: "Queensland",
            rules: "Um triângulo Yukon de cartas viradas para baixo, quatro fileiras viradas para cima e as três últimas cartas nas primeiras colunas. Monte em ordem decrescente por naipe. Qualquer carta pode ocupar uma coluna vazia. As fundações sobem por naipe, a partir do Ás, e uma carta colocada ali permanece. Não há monte."
        ),
        "brisbane": GameTranslation(
            name: "Brisbane",
            rules: "A distribuição de Queensland. Monte em ordem decrescente por valor, de qualquer naipe. A carta pega leva todas as cartas viradas acima dela. Qualquer carta pode ocupar uma coluna vazia. Não há monte."
        ),
        "yukon-cells": GameTranslation(
            name: "Células Yukon",
            rules: "Yukon com duas células livres. Cada célula guarda uma carta. Monte em ordem decrescente, alternando as cores, e a carta pega leva todas as cartas viradas acima dela. Colunas vazias recebem um Rei. Não há monte."
        ),
        "russian-cell": GameTranslation(
            name: "Célula Russa",
            rules: "Células Yukon montadas em ordem decrescente por naipe. Duas células livres guardam uma carta cada. A carta pega leva todas as cartas viradas acima dela. Colunas vazias recebem um Rei. Não há monte."
        ),
        "double-yukon": GameTranslation(
            name: "Yukon Duplo",
            rules: "Dois baralhos e dez colunas. Monte em ordem decrescente, alternando as cores, e a carta pega leva todas as cartas viradas acima dela. Colunas vazias recebem um Rei. Oito fundações sobem por naipe, a partir do Ás, e uma carta colocada ali permanece. Não há monte."
        ),
        "double-russian-solitaire": GameTranslation(
            name: "Paciência Russa Dupla",
            rules: "Yukon Duplo montado em ordem decrescente por naipe. Colunas vazias recebem um Rei. Oito fundações. Não há monte."
        ),
        "triple-yukon": GameTranslation(
            name: "Yukon Triplo",
            rules: "Três baralhos e treze colunas. Monte em ordem decrescente, alternando as cores, no estilo Yukon. Colunas vazias recebem um Rei. Doze fundações. Não há monte."
        ),
        "triple-russian-solitaire": GameTranslation(
            name: "Paciência Russa Tripla",
            rules: "Yukon Triplo montado em ordem decrescente por naipe. Colunas vazias recebem um Rei. Doze fundações. Não há monte."
        ),
        "quadruple-yukon": GameTranslation(
            name: "Yukon Quádruplo",
            rules: "Quatro baralhos e dezesseis colunas. Monte em ordem decrescente, alternando as cores, no estilo Yukon. Colunas vazias recebem um Rei. Dezesseis fundações. Não há monte."
        ),
        "russian-spider": GameTranslation(
            name: "Spider Russo",
            rules: "A distribuição do Yukon. Monte em ordem decrescente por naipe, e mover uma carta virada leva todas as cartas acima dela. Uma sequência de Rei a Ás de um naipe sai da mesa. Colunas vazias recebem um Rei. Não há monte."
        ),
        "double-russian-spider": GameTranslation(
            name: "Spider Russo Duplo",
            rules: "Dois baralhos e dez colunas, na distribuição do Yukon Duplo. Monte em ordem decrescente por naipe, no estilo Yukon. Uma sequência de Rei a Ás de um naipe sai da mesa. Colunas vazias recebem um Rei. Oito naipes completos vencem."
        ),
        "chinese-discipline": GameTranslation(
            name: "Disciplina Chinesa",
            rules: "Sete colunas misturam cartas viradas para cima e para baixo, e três cartas ficam no monte. Monte em ordem decrescente, alternando as cores, no estilo Yukon. Colunas vazias recebem um Rei. O monte distribui uma carta virada para cima em cada coluna."
        ),
        "chinese-solitaire": GameTranslation(
            name: "Paciência Chinesa",
            rules: "Disciplina Chinesa, mas qualquer carta pode ocupar uma coluna vazia. O monte distribui uma carta virada para cima em cada coluna."
        ),
        "queenie": GameTranslation(
            name: "Queenie",
            rules: "Um triângulo virado para cima em sete colunas, com o resto do baralho no monte. Monte em ordem decrescente, alternando as cores, no estilo Yukon. Colunas vazias recebem um Rei. O monte distribui uma carta virada para cima em cada coluna."
        ),
        "rushdike": GameTranslation(
            name: "Rushdike",
            rules: "Um triângulo virado para baixo, com a última carta de cada coluna virada para cima. Monte em ordem decrescente por naipe, no estilo Yukon. Colunas vazias recebem um Rei. O monte distribui uma carta virada para cima em cada coluna."
        ),
        "russian-point": GameTranslation(
            name: "Ponto Russo",
            rules: "Um losango virado para baixo e uma fileira virada para cima, com o resto do baralho no monte. Monte em ordem decrescente por naipe, no estilo Yukon. Colunas vazias recebem um Rei. O monte distribui uma carta virada para cima em cada coluna."
        ),
        "yukon-kings": GameTranslation(
            name: "Reis de Yukon",
            rules: "A distribuição e a montagem do Yukon, sem fundações. Forme quatro colunas de treze cartas, do Rei ao Ás, alternando as cores. Colunas vazias recebem um Rei. As outras colunas podem ficar vazias."
        ),
        "kiev": GameTranslation(
            name: "Kiev",
            rules: "Três fileiras viradas para baixo e uma virada para cima. Monte em ordem decrescente por naipe, no estilo Yukon. Qualquer carta pode ocupar uma coluna vazia. Uma sequência de Rei a Ás de um naipe sai da mesa. O monte distribui uma carta virada para cima em cada coluna."
        ),
        "dnieper": GameTranslation(
            name: "Dnieper",
            rules: "Kiev, e o tabuleiro dá a volta do Ás para o Rei. Monte em ordem decrescente por naipe. Qualquer carta pode ocupar uma coluna vazia. Uma sequência de Rei a Ás de um naipe sai da mesa. O monte distribui uma fileira."
        ),
        "sevastopol": GameTranslation(
            name: "Sebastopol",
            rules: "Duas fileiras viradas para baixo, uma carta a mais virada para baixo nas colunas dois, quatro e seis, e depois uma fileira virada para cima. Monte em ordem decrescente por naipe, no estilo Yukon. Qualquer carta pode ocupar uma coluna vazia. Um naipe completo sai da mesa. O monte distribui uma fileira."
        ),
        "hawaiian": GameTranslation(
            name: "Havaiana",
            rules: "Dois baralhos. Cinquenta e quatro cartas começam na reserva e cinco cartas viradas para cima ficam em cada uma de dez colunas. Só a carta de cima da reserva entra em jogo. Monte em ordem decrescente, alternando as cores, no estilo Yukon. Qualquer carta pode ocupar uma coluna vazia. Oito fundações."
        ),
        "yukonic-plague": GameTranslation(
            name: "Peste Yukônica",
            rules: "Treze cartas na reserva, e só a de cima entra em jogo. As sete colunas misturam cartas viradas para baixo e para cima. Monte em ordem decrescente, alternando as cores, no estilo Yukon. Colunas vazias recebem um Rei. Não há monte."
        )
        ]
        for (id, translation) in FortyThievesFamily.translations {
            map[id] = translation
        }
        for (id, translation) in OpenTableauFamily.translations {
            map[id] = translation
        }
        for (id, translation) in CanfieldFamily.translations {
            map[id] = translation
        }
        for (id, translation) in PairingFamily.translations {
            map[id] = translation
        }
        for (id, translation) in HoldingPileGame.translations {
            map[id] = translation
        }
        for (id, translation) in MontanaGame.translations {
            map[id] = translation
        }
        for (id, translation) in TerraceGame.translations {
            map[id] = translation
        }
        for (id, translation) in GrandfathersClockGame.translations {
            map[id] = translation
        }
        for (id, translation) in ClockPatienceGame.translations {
            map[id] = translation
        }
        for (id, translation) in SultanGame.translations {
            map[id] = translation
        }
        for (id, translation) in OsmosisGame.translations {
            map[id] = translation
        }
        for (id, translation) in CarpetGame.translations {
            map[id] = translation
        }
        return map
    }()

    static let categories: [String: String] = [
        "Klondike type": "estilo Klondike",
        "FreeCell type": "estilo FreeCell",
        "Spider type": "estilo Spider",
        "Yukon type": "estilo Yukon",
        "Baker's Dozen type": "estilo Dúzia do Padeiro",
        "Fan type": "estilo Leque",
        "Beleaguered Castle type": "estilo Castelo Sitiado",
        "Raglan type": "estilo Raglan",
        "Forty Thieves type": "estilo 40 Ladrões",
        "Canfield type": "estilo Canfield",
        "Pairing type": "estilo Emparelhar",
        "Golf type": "estilo Golf",
        "Aces Up type": "estilo Ases para cima",
        "Accordion type": "estilo Acordeão",
        "Gypsy type": "estilo Cigana",
        "Calculation type": "estilo Cálculo",
        "Numerica type": "estilo Numerica",
        "Montana type": "estilo Montana",
        "Terrace type": "estilo Terraço",
        "Clock type": "estilo Relógio",
        "Sultan type": "estilo Sultão",
        "Osmosis type": "estilo Osmose",
        "Carpet type": "estilo Tapete"
    ]

    static let difficulties: [Difficulty: String] = [
        .easy: "Fácil",
        .medium: "Médio",
        .hard: "Difícil",
        .veryHard: "Muito difícil"
    ]
}
