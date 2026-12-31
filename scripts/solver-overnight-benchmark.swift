#!/usr/bin/env swift
// Times the catalog games that were not in the first measured set.
//
//   swift scripts/solver-overnight-benchmark.swift --list
//   GLASS_SOLITAIRE_BENCHMARK_DIR=<folder-outside-the-repo> \
//     swift scripts/solver-overnight-benchmark.swift
//   GLASS_SOLITAIRE_BENCHMARK_DIR=<folder-outside-the-repo> \
//     swift scripts/solver-overnight-benchmark.swift --include-manual
//
// `--list` prints the 210 remaining game ids and exits. A full run uses the automatic
// budget on deals 1 and 2. `--include-manual` also runs the 40-second manual budget
// and can take several hours. Logs stay in GLASS_SOLITAIRE_BENCHMARK_DIR, which must
// sit outside the repository. If that variable is unset, the process temporary
// directory is used. Do not commit the logs.
//
// Record, for each row: game, deal, budget, verdict, stop, nodes, seconds.
// A `timeBudget`, `nodeBudget`, or `memoryBudget` stop is undetermined, never a guess.

import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.contains("--help") || arguments.contains("-h") {
    let text = """
    Usage: swift scripts/solver-overnight-benchmark.swift [--list] [--include-manual]
    Environment: GLASS_SOLITAIRE_BENCHMARK_DIR  folder outside the repository for CSV and logs
    """
    print(text)
    exit(0)
}

func findRepositoryRoot() -> URL {
    let fileManager = FileManager.default
    var candidates: [URL] = []
    let scriptPath = CommandLine.arguments[0]
    if scriptPath.contains("/") {
        candidates.append(URL(fileURLWithPath: scriptPath).standardizedFileURL.deletingLastPathComponent().deletingLastPathComponent())
    }
    candidates.append(URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true))
    for start in candidates {
        var current = start.standardizedFileURL
        for _ in 0..<8 {
            if fileManager.fileExists(atPath: current.appendingPathComponent("docs/tech/_index.md").path) {
                return current
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path { break }
            current = parent
        }
    }
    return URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true)
}

let root = findRepositoryRoot()

if arguments.contains("--list") {
    var environment = ProcessInfo.processInfo.environment
    environment["GLASS_SOLITAIRE_BENCHMARK_LIST"] = "1"
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
    process.arguments = [
        "test",
        "--package-path", root.path,
        "--filter", "remainingBenchmarkGamesAreTheUnmeasuredCatalog"
    ]
    process.environment = environment
    process.currentDirectoryURL = root
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    process.waitUntilExit()
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    if process.terminationStatus != 0 {
        FileHandle.standardError.write(Data(output.utf8))
        exit(process.terminationStatus)
    }
    guard
        let start = output.range(of: "BEGIN_REMAINING_IDS\n"),
        let end = output.range(of: "\nEND_REMAINING_IDS")
    else {
        FileHandle.standardError.write(Data("Could not read the remaining game ids.\n".utf8))
        FileHandle.standardError.write(Data(output.utf8))
        exit(1)
    }
    let ids = output[start.upperBound..<end.lowerBound]
        .split(whereSeparator: \.isNewline)
        .map(String.init)
        .filter { !$0.isEmpty }
    guard ids.count == 210 else {
        FileHandle.standardError.write(Data("Expected 210 remaining game ids, found \(ids.count).\n".utf8))
        exit(1)
    }
    for id in ids {
        print(id)
    }
    exit(0)
}

let outputDirectory: URL = {
    if let raw = ProcessInfo.processInfo.environment["GLASS_SOLITAIRE_BENCHMARK_DIR"], !raw.isEmpty {
        return URL(fileURLWithPath: raw, isDirectory: true).standardizedFileURL
    }
    return FileManager.default.temporaryDirectory
        .appendingPathComponent("glass-solitaire-solver-benchmark", isDirectory: true)
}()

let rootPath = root.standardizedFileURL.path
if outputDirectory.path == rootPath || outputDirectory.path.hasPrefix(rootPath + "/") {
    FileHandle.standardError.write(Data("Benchmark logs must stay outside the repository.\n".utf8))
    exit(2)
}

try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

var environment = ProcessInfo.processInfo.environment
environment["GLASS_SOLITAIRE_SOLVER_BENCHMARK"] = "1"
environment["GLASS_SOLITAIRE_BENCHMARK_DIR"] = outputDirectory.path
if arguments.contains("--include-manual") {
    environment["GLASS_SOLITAIRE_SOLVER_BENCHMARK_MANUAL"] = "1"
}

let logURL = outputDirectory.appendingPathComponent("remaining-catalog.log")
FileManager.default.createFile(atPath: logURL.path, contents: nil)
guard let logHandle = try? FileHandle(forWritingTo: logURL) else {
    FileHandle.standardError.write(Data("Could not write the benchmark log.\n".utf8))
    exit(1)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
process.arguments = ["test", "--package-path", root.path, "--filter", "remainingCatalogSolveTimes"]
process.environment = environment
process.standardOutput = logHandle
process.standardError = logHandle
process.currentDirectoryURL = root
try process.run()
process.waitUntilExit()
try? logHandle.close()

if process.terminationStatus != 0 {
    FileHandle.standardError.write(Data("Benchmark failed. See the log in GLASS_SOLITAIRE_BENCHMARK_DIR.\n".utf8))
    exit(process.terminationStatus)
}

print("Wrote remaining-catalog.csv and remaining-catalog.log outside the repository.")
