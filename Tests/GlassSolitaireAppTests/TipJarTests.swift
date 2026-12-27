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
            "about.privacy", "tip.title", "tip.body", "tip.loading", "tip.unavailable",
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
        #expect(StringCatalog.text("tip.body", .en).contains("unlock nothing"))
        #expect(StringCatalog.text("tip.body", .ptBR).contains("não desbloqueiam nada"))
    }

    @Test func tipJarIsCompiledOnlyForTheMacAppStoreAndTheDirectBuildLinksNoStoreKit() throws {
        let store = try Self.source("Sources/GlassSolitaireApp/TipJarStore.swift")
        let view = try Self.source("Sources/GlassSolitaireApp/TipJarView.swift")
        let about = try Self.source("Sources/GlassSolitaireApp/AboutView.swift")
        let app = try Self.source("Sources/GlassSolitaireApp/GlassSolitaireApp.swift")
        #expect(store.contains("#if APP_STORE\nimport StoreKit"))
        #expect(view.contains("#if APP_STORE\nimport StoreKit"))
        #expect(about.contains("#if APP_STORE\n                        Divider()\n                        TipJarSection(model: model)"))
        #expect(app.contains("#if APP_STORE\n        TipJarStore.shared.startTransactionListener()"))
        // The privacy link is in every build.
        #expect(about.contains("PrivacyPolicyLink(model: model)"))
        #expect(TipJarProducts.privacyPolicyURL.absoluteString == "https://github.com/notfutureself/glass-solitaire/blob/main/PRIVACY.md")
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
        #expect(project.components(separatedBy: "MARKETING_VERSION = 2.0.0;").count - 1 == 3)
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
}
