import Foundation
import GlassSolitaireEngine

/// Walks deal numbers for one game and writes deals `WinnabilitySolver` proves winnable.
///
///   SolvableDealTool --game yukon --output Resources/SolvableDeals/yukon.json --seconds 240
///
/// Resume is the default: an existing file continues from `nextDeal`. `--fresh` starts over.

struct Options {
    var gameID: String?
    var output: URL?
    var seconds: Double?
    var count: Int?
    var start: Int = 1
    var fresh = false
    var maxNodes = SolvableDealSearch.generationBudget.maxNodes
    var maxSeconds = SolvableDealSearch.generationBudget.maxSeconds
    var maxTable = SolvableDealSearch.generationBudget.maxTableEntries
}

func usage() -> Never {
    let text = """
    Usage: SolvableDealTool --game <id> --output <file.json> [--seconds N] [--count N] [--start N] [--fresh]
           [--max-nodes N] [--max-seconds N] [--max-table N]
    Games: \(SolvableDealGames.ids.joined(separator: ", "))
    """
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(2)
}

func parse(_ arguments: [String]) -> Options {
    var options = Options()
    var index = 0
    while index < arguments.count {
        let flag = arguments[index]
        func value() -> String {
            index += 1
            guard index < arguments.count else { usage() }
            return arguments[index]
        }
        switch flag {
        case "--game": options.gameID = value()
        case "--output": options.output = URL(fileURLWithPath: value())
        case "--seconds": options.seconds = Double(value())
        case "--count": options.count = Int(value())
        case "--start": options.start = Int(value()) ?? 1
        case "--fresh": options.fresh = true
        case "--max-nodes": options.maxNodes = Int(value()) ?? options.maxNodes
        case "--max-seconds": options.maxSeconds = Double(value()) ?? options.maxSeconds
        case "--max-table": options.maxTable = Int(value()) ?? options.maxTable
        case "--help", "-h": usage()
        default:
            FileHandle.standardError.write(Data("Unknown argument \(flag)\n".utf8))
            usage()
        }
        index += 1
    }
    return options
}

func write(_ list: SolvableDealList, to output: URL) throws {
    let directory = output.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(list)
    try data.write(to: output, options: .atomic)
}

let options = parse(Array(CommandLine.arguments.dropFirst()))
guard let gameID = options.gameID, let output = options.output else { usage() }
guard SolvableDealGames.includes(gameID) else {
    FileHandle.standardError.write(Data("Unknown favorite game \(gameID)\n".utf8))
    exit(2)
}
guard options.seconds != nil || options.count != nil else {
    FileHandle.standardError.write(Data("Give --seconds or --count so the search stays bounded.\n".utf8))
    exit(2)
}

let directory = output.deletingLastPathComponent()
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

var existing: SolvableDealList
if options.fresh {
    existing = SolvableDealList(gameID: gameID, nextDeal: options.start)
} else if FileManager.default.fileExists(atPath: output.path),
          let data = try? Data(contentsOf: output),
          let loaded = try? JSONDecoder().decode(SolvableDealList.self, from: data),
          loaded.gameID == gameID {
    existing = loaded
} else {
    existing = SolvableDealStore.load(from: directory, gameID: gameID)
}
if existing.nextDeal < options.start {
    existing.nextDeal = options.start
}

let budget = SolverBudget(
    maxNodes: options.maxNodes,
    maxSeconds: options.maxSeconds,
    maxTableEntries: options.maxTable
)
let limits = SolvableDealSearch.Limits(
    timeLimit: options.seconds,
    targetCount: options.count,
    startDeal: options.start
)

let started = Date()
print("Searching \(gameID) from deal \(max(options.start, existing.nextDeal)), already \(existing.deals.count) proved.")
fflush(stdout)

let outcome = SolvableDealSearch.run(
    gameID: gameID,
    existing: existing,
    limits: limits,
    budget: budget,
    persist: { list in
        try? write(list, to: output)
    },
    progress: { progress in
        if progress.verdict == .winnable {
            print("  deal \(progress.dealNumber) winnable (\(progress.found) stored)")
            fflush(stdout)
        } else if progress.checked % 25 == 0 {
            print("  checked \(progress.checked), deal \(progress.dealNumber), \(progress.found) stored")
            fflush(stdout)
        }
    }
)

try write(outcome.list, to: output)

let elapsed = Date().timeIntervalSince(started)
print(
    "\(gameID): \(outcome.list.deals.count) proved, \(outcome.checked) checked, next \(outcome.list.nextDeal), \(String(format: "%.1f", elapsed))s"
)
if outcome.stoppedForTime { print("stopped for time") }
if outcome.stoppedForCount { print("stopped for count") }
if outcome.cancelled { print("cancelled") }
