import Foundation
import Testing
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

/// Pre-release audit 3 for v2.1.3: README versions and Tall Columns names in both languages.
@Suite struct V213Audit3TextualTests {
    private static func source(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    /// Values that follow a prefix, kept while they consist of digits and dots.
    private static func versions(after prefix: String, in text: String) -> [String] {
        text.components(separatedBy: prefix).dropFirst().compactMap { part in
            let value = part.prefix { $0.isNumber || $0 == "." }
            var result = String(value)
            while result.hasSuffix(".") { result.removeLast() }
            return result.isEmpty ? nil : result
        }
    }

    @Test func readmeVersionsMatchTheProject() throws {
        let project = try Self.source("GlassSolitaire.xcodeproj/project.pbxproj")
        let versions = Set(Self.versions(after: "MARKETING_VERSION = ", in: project))
        #expect(versions.count == 1)
        let version = try #require(versions.first)
        #expect(WhatsNewRelease.currentID == version)

        let readme = try Self.source("README.md")
        let diskImages = Self.versions(after: "Glass-Solitaire-", in: readme)
        #expect(diskImages.count >= 2)
        for found in diskImages {
            #expect(found == version, "README names the disk image \(found)")
        }
        let named = Self.versions(after: "**Glass Solitaire ", in: readme)
        #expect(!named.isEmpty)
        for found in named {
            #expect(found == version, "README names the release \(found)")
        }
        #expect(readme.contains("## What's New in " + version))
        #expect(readme.contains("### Novidades da " + version))
        #expect(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version)

        let builds = Set(Self.versions(after: "CURRENT_PROJECT_VERSION = ", in: project))
        #expect(builds.count == 1)
        let build = try #require(builds.first)
        let diagnostics = try Self.source("Sources/GlassSolitaireApp/DiagnosticsService.swift")
        let fallback = Self.versions(after: "?? \"", in: diagnostics.components(separatedBy: "\n").first { $0.contains("CFBundleVersion") } ?? "")
        #expect(fallback == [build])
    }

    @Test func tallColumnsNamesMatchAcrossEverySurface() throws {
        let readme = try Self.source("README.md")
        let englishStart = try #require(readme.range(of: "## What's New in "))
        let split = try #require(readme.range(of: "### Novidades da "))
        let rest = readme[split.upperBound...]
        let end = rest.range(of: "\n---")?.lowerBound ?? rest.endIndex
        let sections: [(CatalogLanguage, String, [String])] = [
            (.en, String(readme[englishStart.lowerBound..<split.lowerBound]),
             ["Tall Columns", "Shrink to Fit", "Fixed Spacing, Scroll Table"]),
            (.ptBR, String(rest[..<end]),
             ["Colunas altas", "Encolher para caber", "Espaçamento fixo e rolar a mesa"])
        ]
        let keys = ["settings.tallColumns", "settings.tallColumnsShrink", "settings.tallColumnsScroll"]

        for (language, section, expected) in sections {
            let help = HelpContent.text("help.look.spacing.tall", language)
            let news = StringCatalog.text("whatsNew.columnchoice.body", language)
            let tooltip = StringCatalog.text("settings.tallColumnsHelp", language)
            for (index, key) in keys.enumerated() {
                let name = StringCatalog.text(key, language)
                #expect(name == expected[index])
                #expect(section.contains(name), "README \(language): \(name)")
                #expect(help.contains(name), "Help \(language): \(name)")
                #expect(news.contains(name), "What's New \(language): \(name)")
                if index > 0 {
                    #expect(tooltip.contains(name), "Settings tooltip \(language): \(name)")
                }
            }

            let spacing = try #require(HelpContent.sections(for: .appearance).first { $0.id == "look.spacing" })
            #expect(spacing.blocks.contains(.paragraph("help.look.spacing.tall")))
            for block in spacing.blocks {
                if case .bullets(let list) = block {
                    #expect(!list.contains("help.look.spacing.tall"))
                }
            }
        }
    }
}
