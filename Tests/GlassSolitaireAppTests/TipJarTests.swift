import Testing
import Foundation
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

/// v2.0: Mac App Store build configuration, privacy policy link, and the optional Tip Jar.
@Suite struct TipJarTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static func source(_ relative: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent(relative), encoding: .utf8)
    }

    @Test func tipProductIDsAreTheThreeConsumablesInDisplayOrder() {
        #expect(TipJarProducts.productIDs == [
            "io.glasssolitaire.mac.tip.small",
            "io.glasssolitaire.mac.tip.medium",
            "io.glasssolitaire.mac.tip.large"
        ])
    }

    @Test func storeKitConfigurationListsTheSameConsumablesInEnglishAndPortuguese() throws {
        let data = try Data(contentsOf: Self.repoRoot.appendingPathComponent("Resources/GlassSolitaire.storekit"))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let products = try #require(json["products"] as? [[String: Any]])
        #expect(products.compactMap { $0["productID"] as? String } == TipJarProducts.productIDs)
        for product in products {
            #expect(product["type"] as? String == "Consumable")
            let locales = Set((product["localizations"] as? [[String: Any]] ?? []).compactMap { $0["locale"] as? String })
            #expect(locales.contains("en_US") && locales.contains("pt_BR"), "\(product["productID"] ?? "") locales \(locales)")
        }
    }

    @Test func tipJarAndPrivacyStringsExistInEnglishAndPortuguese() {
        let keys = [
            "about.privacy", "about.tab.privacy", "about.tab.support",
            "about.privacy.local", "about.privacy.diagnostics", "about.privacy.tips", "about.privacy.read",
            "tip.title", "tip.body", "tip.loading", "tip.unavailable",
            "tip.retry", "tip.thanks", "tip.pending", "tip.failed"
        ]
        for key in keys {
            let en = StringCatalog.text(key, .en)
            let pt = StringCatalog.text(key, .ptBR)
            #expect(!en.isEmpty && en != key, "missing en \(key)")
            #expect(!pt.isEmpty && pt != key, "missing pt-BR \(key)")
        }
        #expect(StringCatalog.text("about.privacy", .en) == "Privacy Policy")
        #expect(StringCatalog.text("about.privacy", .ptBR) == "Política de Privacidade")
        #expect(StringCatalog.text("tip.title", .en) == "Support Development")
        #expect(StringCatalog.text("tip.title", .ptBR) == "Apoiar o desenvolvimento")
        #expect(StringCatalog.text("about.tab.credits", .en) == "Credits")
        #expect(StringCatalog.text("about.tab.credits", .ptBR) == "Créditos")
        #expect(StringCatalog.text("about.tab.privacy", .en) == "Privacy")
        #expect(StringCatalog.text("about.tab.privacy", .ptBR) == "Privacidade")
        #expect(StringCatalog.text("about.tab.algorithms", .en) == "Algorithms")
        #expect(StringCatalog.text("about.tab.algorithms", .ptBR) == "Algoritmos")
        #expect(StringCatalog.text("about.tab.support", .en) == "Support")
        #expect(StringCatalog.text("about.tab.support", .ptBR) == "Apoiar")
        #expect(StringCatalog.text("about.privacy.read", .en) == "Read full Privacy Policy")
        #expect(StringCatalog.text("about.privacy.read", .ptBR) == "Ler Política de Privacidade completa")
        #expect(StringCatalog.text("tip.body", .en).contains("unlock nothing"))
        #expect(StringCatalog.text("tip.body", .ptBR).contains("não desbloqueiam nada"))
    }

    @Test func tipJarIsCompiledOnlyWithItsOwnFlagAndNoReleaseConfigurationDefinesIt() throws {
        let store = try Self.source("Sources/GlassSolitaireApp/TipJarStore.swift")
        let view = try Self.source("Sources/GlassSolitaireApp/TipJarView.swift")
        let about = try Self.source("Sources/GlassSolitaireApp/AboutView.swift")
        let app = try Self.source("Sources/GlassSolitaireApp/GlassSolitaireApp.swift")
        #expect(store.contains("#if GLASS_SOLITAIRE_TIP_JAR\nimport StoreKit"))
        #expect(view.contains("#if GLASS_SOLITAIRE_TIP_JAR\nimport StoreKit"))
        #expect(about.contains("#if GLASS_SOLITAIRE_TIP_JAR\n                    Text(model.text(\"about.tab.support\"))"))
        #expect(about.contains("TipJarSection(model: model)"))
        #expect(app.contains("#if GLASS_SOLITAIRE_TIP_JAR\n        TipJarStore.shared.startTransactionListener()"))
        // The privacy tab and its link are in every build, and Credits no longer holds them.
        #expect(about.contains("aboutTabScroll(visible: model.aboutTab == .privacy"))
        #expect(about.contains("TipJarProducts.privacyPolicyURL"))
        #expect(!about.contains("PrivacyPolicyLink"))
        #expect(TipJarProducts.privacyPolicyURL.absoluteString == "https://github.com/notfutureself/glass-solitaire/blob/main/PRIVACY.md")
        // The Tip Jar is off unless GLASS_SOLITAIRE_TIP_JAR is defined, in every configuration.
        for text in [store, view, about, app] {
            #expect(!text.contains("#if APP_STORE\nimport StoreKit"))
        }
        #expect(!about.contains("#if APP_STORE\n                    Text(model.text(\"about.tab.support\"))"))
        #expect(!app.contains("#if APP_STORE\n        TipJarStore.shared.startTransactionListener()"))
        let project = try Self.source("GlassSolitaire.xcodeproj/project.pbxproj")
        #expect(!project.contains("GLASS_SOLITAIRE_TIP_JAR"), "no build configuration defines GLASS_SOLITAIRE_TIP_JAR")
        #if GLASS_SOLITAIRE_TIP_JAR
        Issue.record("the test build defines GLASS_SOLITAIRE_TIP_JAR, but the Tip Jar is off by default")
        #endif
        #if APP_STORE
        #expect(Bool(true))
        #endif
    }

    @Test func macAppStoreConfigurationAndMetadataAreInPlace() throws {
        let project = try Self.source("GlassSolitaire.xcodeproj/project.pbxproj")
        #expect(project.contains("name = \"Release-MAS\";"))
        #expect(project.contains("SWIFT_ACTIVE_COMPILATION_CONDITIONS = \"APP_STORE $(inherited)\";"))
        #expect(project.contains("CODE_SIGN_ENTITLEMENTS = Resources/GlassSolitaire-MAS.entitlements;"))
        #expect(project.contains("CODE_SIGN_ENTITLEMENTS = Resources/GlassSolitaire.entitlements;"))
        #expect(project.contains("GLASS_SOLITAIRE_DISTRIBUTION = \"mac-app-store\";"))
        #expect(project.components(separatedBy: "MARKETING_VERSION = 2.1.3;").count - 1 == 3)
        #expect(project.contains("PrivacyInfo.xcprivacy in Resources"))

        let mas = try Self.source("Resources/GlassSolitaire-MAS.entitlements")
        #expect(mas.contains("com.apple.security.app-sandbox"))
        #expect(mas.contains("com.apple.security.files.user-selected.read-write"))
        #expect(!mas.contains("com.apple.security.network.client"))
        let direct = try Self.source("Resources/GlassSolitaire.entitlements")
        #expect(direct.contains("com.apple.security.network.client"))

        let info = try Self.source("Resources/Info.plist")
        #expect(info.contains("<key>ITSAppUsesNonExemptEncryption</key>\n\t<false/>"))
        #expect(info.contains("<string>public.app-category.card-games</string>"))
        #expect(info.contains("$(GLASS_SOLITAIRE_DISTRIBUTION)"))

        let privacy = try Self.source("Resources/PrivacyInfo.xcprivacy")
        #expect(privacy.contains("NSPrivacyAccessedAPICategoryUserDefaults") && privacy.contains("CA92.1"))
        #expect(privacy.contains("NSPrivacyAccessedAPICategoryFileTimestamp") && privacy.contains("C617.1"))
        // Files the player picks (background image, solver-deal import) are user-granted files.
        #expect(privacy.contains("3B52.1"))
        // The Mac App Store build compiles out the GitHub update request.
        let checker = try Self.source("Sources/GlassSolitaireApp/ReleaseUpdateChecker.swift")
        #expect(checker.contains("#if APP_STORE\n        // Mac App Store builds never reach GitHub"))

        let policy = try Self.source("PRIVACY.md")
        #expect(policy.contains("Política de Privacidade"))
    }

    @Test func distributionFlagInTheInfoPlistIsHonored() {
        // The direct-download build is not the App Store unless its Info.plist says so.
        let direct = AppDistribution.detect(bundle: .main, fileExists: { _ in false })
        #if APP_STORE
        #expect(direct == .macAppStore)
        #else
        #expect(direct == .directDownload)
        #endif
    }

    @Test func aboutTabsAreCreditsPrivacyAlgorithmsAndSupportOnlyInTheMacAppStore() throws {
        let about = try Self.source("Sources/GlassSolitaireApp/AboutView.swift")
        let credits = try #require(about.range(of: "Text(model.text(\"about.tab.credits\"))"))
        let privacy = try #require(about.range(of: "Text(model.text(\"about.tab.privacy\"))"))
        let algorithms = try #require(about.range(of: "Text(model.text(\"about.tab.algorithms\"))"))
        let support = try #require(about.range(of: "Text(model.text(\"about.tab.support\"))"))
        #expect(credits.lowerBound < privacy.lowerBound)
        #expect(privacy.lowerBound < algorithms.lowerBound)
        #expect(algorithms.lowerBound < support.lowerBound)
        #expect(about.contains(".frame(width: 460)"))
        #expect(about.contains(".frame(width: 520, height: 600)"))
        let creditsBody = about.components(separatedBy: "aboutTabScroll(visible: model.aboutTab == .credits")[1]
            .components(separatedBy: "aboutTabScroll(visible: model.aboutTab == .privacy")[0]
        #expect(!creditsBody.contains("TipJarSection"))
        #expect(!creditsBody.contains("privacyPolicyURL"))
    }
}
