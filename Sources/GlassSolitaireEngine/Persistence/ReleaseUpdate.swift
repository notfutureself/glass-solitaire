import Foundation

/// A release version such as `1.2.3` or `v1.2.3`, compared by its numeric parts.
/// A missing part reads as 0, so `1.2` equals `1.2.0`. Build metadata (`+…`) is ignored.
/// A pre-release suffix (`-beta.1`) is kept, and a pre-release sorts before the same release.
public struct ReleaseVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let components: [Int]
    public let preRelease: [String]

    public init?(_ raw: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        if let plus = text.firstIndex(of: "+") { text = String(text[..<plus]) }
        var core = text
        var pre: [String] = []
        if let dash = text.firstIndex(of: "-") {
            core = String(text[..<dash])
            pre = text[text.index(after: dash)...].split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard !pre.isEmpty, pre.allSatisfy({ !$0.isEmpty }) else { return nil }
        }
        let parts = core.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int(part) else { return nil }
            numbers.append(value)
        }
        components = numbers
        preRelease = pre
    }

    public var isPreRelease: Bool { !preRelease.isEmpty }

    /// The version without a leading `v`, for display.
    public var description: String {
        let core = components.map(String.init).joined(separator: ".")
        return preRelease.isEmpty ? core : core + "-" + preRelease.joined(separator: ".")
    }

    private static func padded(_ a: [Int], _ count: Int) -> [Int] {
        a + Array(repeating: 0, count: max(0, count - a.count))
    }

    public static func == (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        return padded(lhs.components, count) == padded(rhs.components, count) && lhs.preRelease == rhs.preRelease
    }

    public func hash(into hasher: inout Hasher) {
        var trimmed = components
        while trimmed.count > 1, trimmed.last == 0 { trimmed.removeLast() }
        hasher.combine(trimmed)
        hasher.combine(preRelease)
    }

    public static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for index in 0..<count {
            let a = index < lhs.components.count ? lhs.components[index] : 0
            let b = index < rhs.components.count ? rhs.components[index] : 0
            if a != b { return a < b }
        }
        if lhs.preRelease.isEmpty || rhs.preRelease.isEmpty {
            return !lhs.preRelease.isEmpty && rhs.preRelease.isEmpty
        }
        for (a, b) in zip(lhs.preRelease, rhs.preRelease) where a != b {
            if let na = Int(a), let nb = Int(b) { return na < nb }
            if Int(a) != nil { return true }
            if Int(b) != nil { return false }
            return a < b
        }
        return lhs.preRelease.count < rhs.preRelease.count
    }
}

/// The fields of a GitHub release that the update check reads.
public struct GitHubReleaseInfo: Equatable, Sendable {
    public var tagName: String
    public var htmlURL: URL?
    public var draft: Bool
    public var prerelease: Bool

    public init(tagName: String, htmlURL: URL?, draft: Bool, prerelease: Bool) {
        self.tagName = tagName
        self.htmlURL = htmlURL
        self.draft = draft
        self.prerelease = prerelease
    }

    private enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case draft
        case prerelease
    }
}

extension GitHubReleaseInfo: Decodable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tagName = try container.decode(String.self, forKey: .tagName)
        let rawURL = try container.decodeIfPresent(String.self, forKey: .htmlURL)
        htmlURL = rawURL.flatMap(URL.init(string:))
        draft = (try? container.decodeIfPresent(Bool.self, forKey: .draft)) ?? false
        prerelease = (try? container.decodeIfPresent(Bool.self, forKey: .prerelease)) ?? false
    }
}

/// A newer published release.
public struct AvailableRelease: Equatable, Sendable {
    public var version: String
    public var pageURL: URL

    public init(version: String, pageURL: URL) {
        self.version = version
        self.pageURL = pageURL
    }
}

/// What one update check concluded.
public enum UpdateCheckOutcome: Equatable, Sendable {
    /// The check is not part of this build (Mac App Store), or the automatic check is off.
    case disabled
    /// The latest published release is not newer than this build.
    case upToDate
    /// A newer release exists. `notice` is false when an automatic check finds a version the player skipped.
    case updateAvailable(AvailableRelease, notice: Bool)
    /// Offline, rate limited, an HTTP error, or a response that could not be read.
    case failed
}

/// Pure rules of the update check: decoding, filtering, and version comparison.
public enum ReleaseUpdatePolicy {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/notfutureself/glass-solitaire/releases/latest")!
    /// Used when a release has no usable page link.
    public static let releasesPageURL = URL(string: "https://github.com/notfutureself/glass-solitaire/releases/latest")!

    public static func userAgent(version: String) -> String {
        "GlassSolitaire/\(version)"
    }

    /// Only a GitHub page of this repository is opened, so a changed response cannot send the browser elsewhere.
    public static func safePageURL(_ url: URL?) -> URL {
        guard let url, url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "github.com",
              url.path.hasPrefix("/notfutureself/glass-solitaire/") else {
            return releasesPageURL
        }
        return url
    }

    /// Reads the latest-release JSON. Returns nil when it cannot be decoded.
    public static func decodeRelease(_ data: Data) -> GitHubReleaseInfo? {
        try? JSONDecoder().decode(GitHubReleaseInfo.self, from: data)
    }

    /// Decides the outcome of a finished request.
    /// - Parameters:
    ///   - statusCode: HTTP status, or nil when the request failed before a response (offline).
    ///   - manual: true for **Check for Updates…**, which ignores the automatic toggle and a skipped version.
    public static func evaluate(
        statusCode: Int?,
        data: Data?,
        currentVersion: String,
        skippedVersion: String?,
        automaticChecksEnabled: Bool,
        manual: Bool,
        distributionAllowsChecks: Bool
    ) -> UpdateCheckOutcome {
        guard distributionAllowsChecks else { return .disabled }
        if !manual && !automaticChecksEnabled { return .disabled }
        guard let statusCode, statusCode == 200, let data, let release = decodeRelease(data) else {
            return .failed
        }
        guard !release.draft, !release.prerelease,
              let remote = ReleaseVersion(release.tagName), !remote.isPreRelease,
              let current = ReleaseVersion(currentVersion) else {
            return .upToDate
        }
        guard remote > current else { return .upToDate }
        let available = AvailableRelease(version: remote.description, pageURL: safePageURL(release.htmlURL))
        if !manual, let skippedVersion, let skipped = ReleaseVersion(skippedVersion), skipped == remote {
            return .updateAvailable(available, notice: false)
        }
        return .updateAvailable(available, notice: true)
    }
}

/// Where this copy of the app came from.
public enum AppDistribution: Equatable, Sendable {
    /// Direct download, the `.dmg` from GitHub Releases.
    case directDownload
    /// Mac App Store (or TestFlight), which updates the app itself.
    case macAppStore

    /// DMG-only guard for the update check.
    ///
    /// A Mac App Store build is recognized in three ways, any one is enough:
    /// 1. Compiled with `APP_STORE` in `SWIFT_ACTIVE_COMPILATION_CONDITIONS`.
    /// 2. `GlassSolitaireDistribution` = `mac-app-store` in the app's Info.plist.
    /// 3. A Mac App Store receipt at `Contents/_MASReceipt/receipt`.
    ///
    /// The `.dmg` builds set none of these, so they check for updates.
    public static func detect(
        bundle: Bundle = .main,
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> AppDistribution {
        #if APP_STORE
        return .macAppStore
        #else
        if let flag = bundle.object(forInfoDictionaryKey: "GlassSolitaireDistribution") as? String,
           flag.lowercased() == "mac-app-store" {
            return .macAppStore
        }
        let receipt = bundle.bundleURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("_MASReceipt", isDirectory: true)
            .appendingPathComponent("receipt", isDirectory: false)
        if fileExists(receipt.path) {
            return .macAppStore
        }
        return .directDownload
        #endif
    }

    public var allowsUpdateChecks: Bool { self == .directDownload }
}
