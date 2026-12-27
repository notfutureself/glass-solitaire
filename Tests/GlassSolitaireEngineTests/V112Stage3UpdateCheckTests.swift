import Foundation
import Testing
@testable import GlassSolitaireEngine

private func releaseJSON(tag: String, draft: Bool = false, prerelease: Bool = false, url: String = "https://github.com/notfutureself/glass-solitaire/releases/tag/v1.2.0") -> Data {
    let object: [String: Any] = ["tag_name": tag, "draft": draft, "prerelease": prerelease, "html_url": url]
    return try! JSONSerialization.data(withJSONObject: object)
}

private func outcome(
    tag: String = "v1.2.0",
    status: Int? = 200,
    draft: Bool = false,
    prerelease: Bool = false,
    current: String = "1.1.2",
    skipped: String? = nil,
    automatic: Bool = true,
    manual: Bool = false,
    allowed: Bool = true,
    data: Data? = nil
) -> UpdateCheckOutcome {
    ReleaseUpdatePolicy.evaluate(
        statusCode: status,
        data: data ?? releaseJSON(tag: tag, draft: draft, prerelease: prerelease),
        currentVersion: current,
        skippedVersion: skipped,
        automaticChecksEnabled: automatic,
        manual: manual,
        distributionAllowsChecks: allowed
    )
}

@Suite("v1.1.2 Stage 3 release update check rules")
struct V112Stage3UpdateCheckTests {
    @Test("Semver tags parse with or without a leading v")
    func parsesSemver() throws {
        #expect(ReleaseVersion("v1.2.3")?.components == [1, 2, 3])
        #expect(ReleaseVersion("1.2.3")?.components == [1, 2, 3])
        #expect(ReleaseVersion(" 1.2.3 ")?.description == "1.2.3")
        #expect(ReleaseVersion("1.2.0") == ReleaseVersion("1.2"))
        #expect(ReleaseVersion("1.2.3+build.7")?.description == "1.2.3")
        for bad in ["", "v", "latest", "1..2", "1.2.x", "1.2.3.4.5", "-1.0", "1.2.3-"] {
            #expect(ReleaseVersion(bad) == nil, "\(bad) should not parse")
        }
    }

    @Test("Versions compare numerically, not as text")
    func comparesSemver() throws {
        let v119 = try #require(ReleaseVersion("1.1.9"))
        let v1110 = try #require(ReleaseVersion("1.1.10"))
        let v120 = try #require(ReleaseVersion("v1.2.0"))
        let v200 = try #require(ReleaseVersion("2.0"))
        #expect(v119 < v1110)
        #expect(v1110 < v120)
        #expect(v120 < v200)
        #expect(!(v120 < v120))
        let beta = try #require(ReleaseVersion("1.2.0-beta.1"))
        #expect(beta < v120)
        #expect(beta.isPreRelease)
    }

    @Test("A newer stable release triggers the notice")
    func newerReleaseNotices() {
        guard case .updateAvailable(let release, let notice) = outcome(tag: "v1.2.0") else {
            Issue.record("expected an available update")
            return
        }
        #expect(release.version == "1.2.0")
        #expect(notice)
        #expect(release.pageURL.absoluteString == "https://github.com/notfutureself/glass-solitaire/releases/tag/v1.2.0")
        #expect(outcome(tag: "1.1.3") != .upToDate)
    }

    @Test("The same or an older release is up to date")
    func sameOrOlderIsUpToDate() {
        #expect(outcome(tag: "v1.1.2") == .upToDate)
        #expect(outcome(tag: "v1.1.1") == .upToDate)
        #expect(outcome(tag: "v1.0.0", manual: true) == .upToDate)
    }

    @Test("Draft and pre-release releases are ignored")
    func ignoresDraftsAndPrereleases() {
        #expect(outcome(tag: "v1.2.0", draft: true) == .upToDate)
        #expect(outcome(tag: "v1.2.0", prerelease: true) == .upToDate)
        #expect(outcome(tag: "v1.2.0-beta.2") == .upToDate)
        #expect(outcome(tag: "v1.2.0", prerelease: true, manual: true) == .upToDate)
    }

    @Test("A skipped version silences only the automatic notice for that version")
    func skippedVersionSuppression() {
        #expect(outcome(tag: "v1.2.0", skipped: "1.2.0") == .updateAvailable(AvailableRelease(version: "1.2.0", pageURL: URL(string: "https://github.com/notfutureself/glass-solitaire/releases/tag/v1.2.0")!), notice: false))
        // A still newer release is shown again.
        if case .updateAvailable(_, let notice) = outcome(tag: "v1.3.0", skipped: "1.2.0") {
            #expect(notice)
        } else {
            Issue.record("expected 1.3.0 to be available")
        }
        // A manual check reports a skipped version.
        if case .updateAvailable(_, let notice) = outcome(tag: "v1.2.0", skipped: "v1.2.0", manual: true) {
            #expect(notice)
        } else {
            Issue.record("manual check should report the skipped version")
        }
    }

    @Test("Offline, rate limits, HTTP errors, and bad JSON fail quietly")
    func errorsFail() {
        #expect(outcome(status: nil, data: Data()) == .failed)
        #expect(outcome(status: 403) == .failed)
        #expect(outcome(status: 429) == .failed)
        #expect(outcome(status: 404) == .failed)
        #expect(outcome(status: 500) == .failed)
        #expect(outcome(data: Data("not json".utf8)) == .failed)
        #expect(outcome(status: 503, manual: true) == .failed)
    }

    @Test("The automatic toggle off disables only the automatic check")
    func automaticToggle() {
        #expect(outcome(automatic: false) == .disabled)
        #expect(outcome(automatic: false, manual: true) != .disabled)
    }

    @Test("Mac App Store builds never check")
    func macAppStoreGuard() {
        #expect(outcome(allowed: false) == .disabled)
        #expect(outcome(manual: true, allowed: false) == .disabled)
        #expect(!AppDistribution.macAppStore.allowsUpdateChecks)
        #expect(AppDistribution.directDownload.allowsUpdateChecks)
    }

    @Test("Only this repository's GitHub pages are opened")
    func safePageURL() {
        #expect(ReleaseUpdatePolicy.safePageURL(URL(string: "https://example.com/notfutureself/glass-solitaire/")) == ReleaseUpdatePolicy.releasesPageURL)
        #expect(ReleaseUpdatePolicy.safePageURL(URL(string: "http://github.com/notfutureself/glass-solitaire/releases")) == ReleaseUpdatePolicy.releasesPageURL)
        #expect(ReleaseUpdatePolicy.safePageURL(nil) == ReleaseUpdatePolicy.releasesPageURL)
        let good = URL(string: "https://github.com/notfutureself/glass-solitaire/releases/tag/v1.2.0")!
        #expect(ReleaseUpdatePolicy.safePageURL(good) == good)
    }

    @Test("The request identifies the app and asks for the GitHub JSON format")
    func userAgent() {
        #expect(ReleaseUpdatePolicy.userAgent(version: "1.1.2") == "GlassSolitaire/1.1.2")
        #expect(ReleaseUpdatePolicy.latestReleaseURL.absoluteString == "https://api.github.com/repos/notfutureself/glass-solitaire/releases/latest")
    }

    @Test("Update preferences default on and nil, survive a round trip, and read old profiles")
    func profileDefaults() throws {
        let fresh = PlayerProfile()
        #expect(fresh.automaticUpdateChecksEnabled)
        #expect(fresh.skippedUpdateVersion == nil)

        var changed = PlayerProfile()
        changed.automaticUpdateChecksEnabled = false
        changed.skippedUpdateVersion = "v1.2.0"
        let data = try JSONEncoder().encode(changed)
        let decoded = try JSONDecoder().decode(PlayerProfile.self, from: data)
        #expect(!decoded.automaticUpdateChecksEnabled)
        #expect(decoded.skippedUpdateVersion == "1.2.0")

        let old = Data(#"{"language":"en"}"#.utf8)
        let oldProfile = try JSONDecoder().decode(PlayerProfile.self, from: old)
        #expect(oldProfile.automaticUpdateChecksEnabled)
        #expect(oldProfile.skippedUpdateVersion == nil)

        let junk = Data(#"{"skippedUpdateVersion":"soon"}"#.utf8)
        #expect(try JSONDecoder().decode(PlayerProfile.self, from: junk).skippedUpdateVersion == nil)
    }
}
