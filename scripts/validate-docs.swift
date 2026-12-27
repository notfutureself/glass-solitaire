#!/usr/bin/env swift
// Validates the PageIndex documentation and searches its sections.
//
//   swift scripts/validate-docs.swift
//   swift scripts/validate-docs.swift --search <keyword>
//   swift scripts/validate-docs.swift --help
//
// Checks AGENTS.md and every Markdown file under docs/ for:
//   1. broken internal Markdown links, including #anchor links (GitHub heading slugs);
//   2. broken repository path references in backticks (Sources/, Tests/, scripts/, docs/, Resources/);
//   3. Markdown files under docs/tech/ that docs/tech/_index.md does not link.
//
// Exit status: 0 when there are no errors, 1 when there are errors, 2 for a usage error.
// No dependencies beyond the Swift standard library and Foundation.

import Foundation

let fileManager = FileManager.default

func findRepositoryRoot() -> URL {
    var candidates: [URL] = []
    let scriptPath = CommandLine.arguments[0]
    if scriptPath.contains("/") {
        let scriptURL = URL(fileURLWithPath: scriptPath).standardizedFileURL
        candidates.append(scriptURL.deletingLastPathComponent().deletingLastPathComponent())
    }
    candidates.append(URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true))
    for start in candidates {
        var current = start.standardizedFileURL
        for _ in 0..<8 {
            let index = current.appendingPathComponent("docs/tech/_index.md")
            if fileManager.fileExists(atPath: index.path) { return current }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path { break }
            current = parent
        }
    }
    return URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true)
}

let root = findRepositoryRoot()

func relativePath(_ url: URL) -> String {
    let rootPath = root.standardizedFileURL.path
    let path = url.standardizedFileURL.path
    if path.hasPrefix(rootPath + "/") { return String(path.dropFirst(rootPath.count + 1)) }
    return path
}

func markdownFiles() -> [URL] {
    var files: [URL] = []
    let agents = root.appendingPathComponent("AGENTS.md")
    if fileManager.fileExists(atPath: agents.path) { files.append(agents) }
    let docs = root.appendingPathComponent("docs", isDirectory: true)
    if let enumerator = fileManager.enumerator(at: docs, includingPropertiesForKeys: nil) {
        for case let url as URL in enumerator where url.pathExtension.lowercased() == "md" {
            files.append(url.standardizedFileURL)
        }
    }
    return files.sorted { relativePath($0) < relativePath($1) }
}

struct Line {
    var number: Int
    var text: String
    var inFence: Bool
}

/// Lines of a file, marking fenced code blocks.
func readLines(_ url: URL) -> [Line] {
    guard let content = try? String(contentsOf: url, encoding: .utf8) else { return [] }
    var result: [Line] = []
    var inFence = false
    var fenceMarker = ""
    for (offset, raw) in content.components(separatedBy: "\n").enumerated() {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
            let marker = String(trimmed.prefix(3))
            if !inFence {
                inFence = true
                fenceMarker = marker
            } else if marker == fenceMarker {
                inFence = false
            }
            result.append(Line(number: offset + 1, text: raw, inFence: true))
            continue
        }
        result.append(Line(number: offset + 1, text: raw, inFence: inFence))
    }
    return result
}

/// GitHub heading slug: lowercase, drop punctuation except hyphens and underscores, spaces to hyphens.
func slug(_ heading: String) -> String {
    var text = heading.trimmingCharacters(in: .whitespaces)
    while text.hasSuffix("#") { text.removeLast() }
    text = text.trimmingCharacters(in: .whitespaces)
    // Drop inline Markdown markers.
    text = text.replacingOccurrences(of: "`", with: "")
    var out = ""
    for scalar in text.lowercased().unicodeScalars {
        let c = Character(scalar)
        if c == " " {
            out.append("-")
        } else if c == "-" || c == "_" {
            out.append(c)
        } else if CharacterSet.alphanumerics.contains(scalar) {
            out.append(c)
        }
    }
    return out
}

func headingText(_ line: String) -> (level: Int, text: String)? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.hasPrefix("#") else { return nil }
    let level = trimmed.prefix(while: { $0 == "#" }).count
    guard level <= 6 else { return nil }
    let rest = trimmed.dropFirst(level)
    guard rest.isEmpty || rest.first == " " else { return nil }
    return (level, String(rest).trimmingCharacters(in: .whitespaces))
}

func anchors(in url: URL) -> Set<String> {
    var set: Set<String> = []
    var counts: [String: Int] = [:]
    for line in readLines(url) where !line.inFence {
        guard let heading = headingText(line.text) else { continue }
        let base = slug(heading.text)
        let count = counts[base, default: 0]
        counts[base] = count + 1
        set.insert(count == 0 ? base : "\(base)-\(count)")
    }
    return set
}

struct Issue {
    var file: String
    var line: Int
    var kind: String
    var detail: String
}

var issues: [Issue] = []
let files = markdownFiles()

func matches(_ pattern: String, in text: String) -> [[String?]] {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let ns = text as NSString
    return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
        (0..<match.numberOfRanges).map { index in
            let range = match.range(at: index)
            return range.location == NSNotFound ? nil : ns.substring(with: range)
        }
    }
}

func isExternal(_ target: String) -> Bool {
    let lower = target.lowercased()
    return lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("mailto:")
        || lower.hasPrefix("ftp://") || target.hasPrefix("//")
}

// Links from docs/tech/_index.md to files under docs/tech/, for the index check.
var indexedTechFiles: Set<String> = []
let techIndex = root.appendingPathComponent("docs/tech/_index.md").standardizedFileURL

for file in files {
    let name = relativePath(file)
    let directory = file.deletingLastPathComponent()
    for line in readLines(file) where !line.inFence {
        // Inline code spans are not links.
        let text = line.text

        // 1. Markdown links: [label](target) and ![alt](target).
        for match in matches(#"\!?\[[^\]]*\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)"#, in: text) {
            guard let target = match[1], !isExternal(target) else { continue }
            var pathPart = target
            var anchor: String? = nil
            if let hash = target.firstIndex(of: "#") {
                pathPart = String(target[..<hash])
                anchor = String(target[target.index(after: hash)...]).removingPercentEncoding
                    ?? String(target[target.index(after: hash)...])
            }
            pathPart = pathPart.removingPercentEncoding ?? pathPart
            let destination: URL
            if pathPart.isEmpty {
                destination = file
            } else if pathPart.hasPrefix("/") {
                destination = root.appendingPathComponent(String(pathPart.dropFirst())).standardizedFileURL
            } else {
                destination = directory.appendingPathComponent(pathPart).standardizedFileURL
            }
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: destination.path, isDirectory: &isDirectory) else {
                issues.append(Issue(file: name, line: line.number, kind: "broken link", detail: target))
                continue
            }
            if let anchor, !anchor.isEmpty, !isDirectory.boolValue, destination.pathExtension.lowercased() == "md" {
                if !anchors(in: destination).contains(anchor.lowercased()) {
                    issues.append(Issue(file: name, line: line.number, kind: "broken anchor", detail: target))
                }
            }
            if file.standardizedFileURL == techIndex {
                let techRoot = root.appendingPathComponent("docs/tech", isDirectory: true).standardizedFileURL.path + "/"
                if destination.path.hasPrefix(techRoot), destination.pathExtension.lowercased() == "md" {
                    indexedTechFiles.insert(destination.path)
                }
            }
        }

        // 2. Backticked repository paths.
        for match in matches(#"`([^`]+)`"#, in: text) {
            guard var reference = match[1] else { continue }
            reference = reference.trimmingCharacters(in: .whitespaces)
            let prefixes = ["Sources/", "Tests/", "scripts/", "docs/", "Resources/"]
            guard prefixes.contains(where: { reference.hasPrefix($0) }) else { continue }
            // Skip placeholders, globs, and brace expansions.
            if reference.contains("<") || reference.contains("…") || reference.contains("...")
                || reference.contains("*") || reference.contains("{") || reference.contains("$") {
                continue
            }
            // Drop a trailing line reference such as ":12" and trailing punctuation.
            while let last = reference.last, ",.;:".contains(last) { reference.removeLast() }
            if let colon = reference.lastIndex(of: ":"),
               reference[reference.index(after: colon)...].allSatisfy({ $0.isNumber }) {
                reference = String(reference[..<colon])
            }
            let path = root.appendingPathComponent(reference).standardizedFileURL.path
            if !fileManager.fileExists(atPath: path) {
                issues.append(Issue(file: name, line: line.number, kind: "missing path", detail: reference))
            }
        }
    }
}

// 3. Markdown files under docs/tech/ missing from docs/tech/_index.md.
let techRoot = root.appendingPathComponent("docs/tech", isDirectory: true)
var unindexed = 0
if let enumerator = fileManager.enumerator(at: techRoot, includingPropertiesForKeys: nil) {
    var techFiles: [URL] = []
    for case let url as URL in enumerator where url.pathExtension.lowercased() == "md" {
        techFiles.append(url.standardizedFileURL)
    }
    for url in techFiles.sorted(by: { relativePath($0) < relativePath($1) }) where url != techIndex {
        if !indexedTechFiles.contains(url.path) {
            unindexed += 1
            issues.append(Issue(file: relativePath(url), line: 0, kind: "not indexed", detail: "not linked from docs/tech/_index.md"))
        }
    }
}

// Search mode.
struct Section {
    var file: String
    var line: Int
    var level: Int
    var heading: String
    var body: [String]
}

func sections() -> [Section] {
    var result: [Section] = []
    for file in files {
        let name = relativePath(file)
        var current: Section? = nil
        for line in readLines(file) {
            if !line.inFence, let heading = headingText(line.text) {
                if let done = current { result.append(done) }
                current = Section(file: name, line: line.number, level: heading.level, heading: heading.text, body: [])
            } else if current != nil {
                current!.body.append(line.text)
            } else if !line.text.trimmingCharacters(in: .whitespaces).isEmpty {
                current = Section(file: name, line: line.number, level: 0, heading: "(top of file)", body: [line.text])
            }
        }
        if let done = current { result.append(done) }
    }
    return result
}

func folded(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
}

func usage() {
    print("""
    Usage:
      swift scripts/validate-docs.swift                 Validate links, path references, and the PageIndex index.
      swift scripts/validate-docs.swift --search <words> List sections whose heading or text contains every word.
      swift scripts/validate-docs.swift --help           Show this help.
    """)
}

let arguments = Array(CommandLine.arguments.dropFirst())

if arguments.contains("--help") || arguments.contains("-h") {
    usage()
    exit(0)
}

if let searchIndex = arguments.firstIndex(of: "--search") {
    let words = arguments[(searchIndex + 1)...].map(folded).filter { !$0.isEmpty }
    guard !words.isEmpty else {
        usage()
        exit(2)
    }
    var hits = 0
    for section in sections() {
        let heading = folded(section.heading)
        let body = folded(section.body.joined(separator: "\n"))
        guard words.allSatisfy({ heading.contains($0) || body.contains($0) }) else { continue }
        hits += 1
        let where_ = words.allSatisfy({ heading.contains($0) }) ? "heading" : "text"
        let marks = String(repeating: "#", count: max(section.level, 1))
        print("\(section.file):\(section.line)  \(marks) \(section.heading)  [\(where_)]")
        if where_ == "text" {
            if let excerpt = section.body.first(where: { line in
                let f = folded(line)
                return words.contains(where: { f.contains($0) }) && !line.trimmingCharacters(in: .whitespaces).isEmpty
            }) {
                let trimmed = excerpt.trimmingCharacters(in: .whitespaces)
                print("    " + (trimmed.count > 140 ? String(trimmed.prefix(140)) + "…" : trimmed))
            }
        }
    }
    print("\(hits) section\(hits == 1 ? "" : "s") matched \(words.joined(separator: " "))")
    exit(0)
}

if !arguments.isEmpty {
    usage()
    exit(2)
}

print("PageIndex documentation check")
print("Repository: \(root.lastPathComponent)")
print("Markdown files checked: \(files.count)")
for issue in issues.sorted(by: { ($0.file, $0.line) < ($1.file, $1.line) }) {
    let location = issue.line > 0 ? "\(issue.file):\(issue.line)" : issue.file
    print("  \(location): \(issue.kind): \(issue.detail)")
}
let linkErrors = issues.filter { $0.kind == "broken link" || $0.kind == "broken anchor" }.count
let pathErrors = issues.filter { $0.kind == "missing path" }.count
print("Broken links: \(linkErrors)")
print("Missing path references: \(pathErrors)")
print("Unindexed docs/tech files: \(unindexed)")
print("Errors: \(issues.count)")
exit(issues.isEmpty ? 0 : 1)
