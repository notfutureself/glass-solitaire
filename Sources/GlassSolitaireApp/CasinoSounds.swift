import Foundation
import GlassSolitaireEngine

/// Kenney Casino Audio card samples, converted to WAV for AVFoundation.
/// Win and feedback clips use the bundled CC0 victory sound bank.
enum CasinoSounds {
    static let directoryName = "CasinoSounds"

    /// Event name to the WAV files that may play for it. Both packs share the CC0 win sounds.
    static let eventFiles: [String: [String]] = [
        "deal01": ["cards-pack-take-out-1.wav", "cards-pack-take-out-2.wav", "card-fan-1.wav"],
        "dealwaste": ["card-slide-1.wav", "card-slide-2.wav", "card-slide-4.wav", "card-slide-5.wav"],
        "turnwaste": ["card-fan-1.wav", "card-slide-3.wav", "card-slide-6.wav"],
        "move": ["card-slide-3.wav", "card-slide-6.wav", "card-slide-7.wav", "card-slide-8.wav"],
        "drop": ["card-place-1.wav", "card-place-2.wav", "card-place-4.wav"],
        "droppair": ["card-place-2.wav", "card-place-3.wav", "card-place-4.wav"],
        "undo": ["card-slide-2.wav", "card-slide-4.wav", "card-slide-5.wav"],
        "redo": ["card-place-2.wav", "card-place-4.wav", "card-slide-1.wav"]
    ]

    static func locate(
        bundleResources: URL? = Bundle.main.resourceURL,
        fileManager: FileManager = .default
    ) -> URL? {
        if let bundleResources,
           let bundled = accept(bundleResources.appendingPathComponent(directoryName, isDirectory: true), fileManager: fileManager) {
            return bundled
        }
        // Release builds use the bundled sounds only; the upward and source-tree searches are for development.
        guard AssetLibrary.allowsDevelopmentSearch else { return nil }
        var starts = [URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true)]
        if let executable = Bundle.main.executableURL {
            starts.append(executable.deletingLastPathComponent())
        }
        for start in starts {
            var current = start.standardizedFileURL
            for _ in 0..<8 {
                if let found = directory(near: current, fileManager: fileManager) {
                    return found
                }
                let parent = current.deletingLastPathComponent()
                if parent.path == current.path { break }
                current = parent
            }
        }
        return sourceTreeDirectory(fileManager: fileManager)
    }

    static func variations(in directory: URL, fileManager: FileManager = .default) -> [String: [URL]] {
        var found: [String: [URL]] = [:]
        for (event, names) in eventFiles {
            let urls = names.compactMap { name -> URL? in
                let url = directory.appendingPathComponent(name)
                return fileManager.fileExists(atPath: url.path) ? url : nil
            }
            if !urls.isEmpty {
                found[event] = urls
            }
        }
        return found
    }

    private static func sourceTreeDirectory(fileManager: FileManager) -> URL? {
        // Development-only fallback. Release builds leave #filePath out so the build
        // machine path never ends up in the binary.
        #if DEBUG
        var current = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            if let found = directory(near: current, fileManager: fileManager) {
                return found
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path { break }
            current = parent
        }
        return nil
        #else
        return nil
        #endif
    }

    private static func directory(near root: URL, fileManager: FileManager) -> URL? {
        let candidates = [
            root.appendingPathComponent("Resources").appendingPathComponent(directoryName, isDirectory: true),
            root.appendingPathComponent("macos-native").appendingPathComponent("Resources").appendingPathComponent(directoryName, isDirectory: true),
            root.appendingPathComponent(directoryName, isDirectory: true)
        ]
        for candidate in candidates {
            if let found = accept(candidate, fileManager: fileManager) {
                return found
            }
        }
        return nil
    }

    private static func accept(_ url: URL, fileManager: FileManager) -> URL? {
        let sample = url.appendingPathComponent("card-slide-1.wav")
        let license = url.appendingPathComponent("License.txt")
        guard fileManager.fileExists(atPath: sample.path), fileManager.fileExists(atPath: license.path) else {
            return nil
        }
        return url
    }
}
