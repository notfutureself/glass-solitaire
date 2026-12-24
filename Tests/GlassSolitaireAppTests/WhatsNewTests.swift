import Foundation
import Testing
@testable import GlassSolitaireApp

@Suite struct WhatsNewTests {
    private func freshDefaults() -> (UserDefaults, String) {
        let name = "GlassSolitaire-whatsnew-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return (defaults, name)
    }

    @Test func firstLaunchShowsWhatsNewOnce() {
        let (defaults, name) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(WhatsNewRelease.shouldShowAutomatically(defaults: defaults, runningTests: false))
        WhatsNewRelease.markSeen(defaults: defaults)
        #expect(defaults.string(forKey: WhatsNewRelease.defaultsKey) == WhatsNewRelease.currentID)
        #expect(!WhatsNewRelease.shouldShowAutomatically(defaults: defaults, runningTests: false))
    }

    @Test func olderSeenVersionShowsWhatsNewAgain() {
        let (defaults, name) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("0.9.0", forKey: WhatsNewRelease.defaultsKey)
        #expect(WhatsNewRelease.shouldShowAutomatically(defaults: defaults, runningTests: false))
    }

    @Test func testsNeverShowWhatsNewAutomatically() {
        let (defaults, name) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(WhatsNewRelease.isRunningTests)
        #expect(!WhatsNewRelease.shouldShowAutomatically(defaults: defaults))
    }
}
