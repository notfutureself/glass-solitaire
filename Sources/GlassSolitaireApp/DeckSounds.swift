import Foundation
import GlassSolitaireEngine

/// Finds a bundled sound folder in the app bundle, or in the source tree for development builds.
enum BundledSoundFolder {
    static func locate(
        directoryName: String,
        marker: String,
        bundleResources: URL? = Bundle.main.resourceURL,
        fileManager: FileManager = .default
    ) -> URL? {
        func accept(_ url: URL) -> URL? {
            fileManager.fileExists(atPath: url.appendingPathComponent(marker).path) ? url : nil
        }
        if let bundleResources,
           let bundled = accept(bundleResources.appendingPathComponent(directoryName, isDirectory: true)) {
            return bundled
        }
        guard AssetLibrary.allowsDevelopmentSearch else { return nil }
        var starts = [URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true)]
        if let executable = Bundle.main.executableURL {
            starts.append(executable.deletingLastPathComponent())
        }
        #if DEBUG
        starts.append(URL(fileURLWithPath: #filePath).deletingLastPathComponent())
        #endif
        for start in starts {
            var current = start.standardizedFileURL
            for _ in 0..<8 {
                let candidates = [
                    current.appendingPathComponent("Resources").appendingPathComponent(directoryName, isDirectory: true),
                    current.appendingPathComponent("macos-native").appendingPathComponent("Resources").appendingPathComponent(directoryName, isDirectory: true),
                    current.appendingPathComponent(directoryName, isDirectory: true)
                ]
                for candidate in candidates {
                    if let found = accept(candidate) { return found }
                }
                let parent = current.deletingLastPathComponent()
                if parent.path == current.path { break }
                current = parent
            }
        }
        return nil
    }
}

/// Signature Sounds card recordings (CC0), the "Deck" pack.
enum DeckSounds {
    static let directoryName = "DeckSounds"

    static let eventFiles: [String: [String]] = [
        "deal01": ["deal01-1-card-deal.wav", "deal01-3-dealing-long.wav", "deal01-4-full-deal.wav"],
        "dealwaste": ["dealwaste-5-draw-from-stock.wav", "dealwaste-1-card-deal.wav", "dealwaste-2-card-deal.wav", "dealwaste-3-card-tap.wav", "dealwaste-4-card-tap.wav"],
        "turnwaste": ["turnwaste-1-card-tap.wav", "turnwaste-2-card-tap.wav", "turnwaste-3-card-tap.wav", "turnwaste-4-card-tap.wav"],
        "move": ["move-1-card-slide.wav", "move-2-card-slide.wav"],
        "drop": ["drop-1-card-slap.wav", "drop-2-card-slap.wav", "drop-3-card-slap.wav"],
        "droppair": ["drop-1-card-slap.wav", "drop-2-card-slap.wav", "drop-3-card-slap.wav"],
        // Only used when reversed undo is off.
        "undo": ["move-1-card-slide.wav", "move-2-card-slide.wav"],
        "redo": ["drop-1-card-slap.wav", "drop-2-card-slap.wav", "drop-3-card-slap.wav"]
    ]

    static func locate() -> URL? {
        BundledSoundFolder.locate(directoryName: directoryName, marker: "move-1-card-slide.wav")
    }

    static func variations(in directory: URL, fileManager: FileManager = .default) -> [String: [URL]] {
        SoundClipLists.resolve(eventFiles, in: directory, fileManager: fileManager)
    }
}

/// The six CC0 win sounds, shared by both packs.
enum VictorySoundBank {
    static let directoryName = "VictorySounds"

    static func locate() -> URL? {
        BundledSoundFolder.locate(directoryName: directoryName, marker: "06-steeldrum-subindo.wav")
    }

    static func clips(in directory: URL?, fileManager: FileManager = .default) -> [URL] {
        guard let directory else { return [] }
        return VictorySounds.all.compactMap { id in
            let url = directory.appendingPathComponent(id + ".wav")
            return fileManager.fileExists(atPath: url.path) ? url : nil
        }
    }
}

enum SoundClipLists {
    static func resolve(_ files: [String: [String]], in directory: URL, fileManager: FileManager = .default) -> [String: [URL]] {
        var found: [String: [URL]] = [:]
        for (event, names) in files {
            let urls = names.compactMap { name -> URL? in
                let url = directory.appendingPathComponent(name)
                return fileManager.fileExists(atPath: url.path) ? url : nil
            }
            if !urls.isEmpty { found[event] = urls }
        }
        return found
    }

    static func clipID(_ url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }
}
