import AppKit
import SwiftUI
import GlassSolitaireEngine

/// Which What's New release the user has already seen.
enum WhatsNewRelease {
    /// Bump when a new release should show What's New once.
    static let currentID = "2.1.3"
    static let defaultsKey = "GlassSolitaire.lastSeenWhatsNewVersion"

    /// Unit tests and UI probes must never be blocked by the automatic sheet.
    static var isRunningTests: Bool {
        let env = ProcessInfo.processInfo.environment
        if env["XCTestConfigurationFilePath"] != nil || env["XCTestBundlePath"] != nil || env["XCTestSessionIdentifier"] != nil {
            return true
        }
        return NSClassFromString("XCTestCase") != nil
    }

    static func shouldShowAutomatically(defaults: UserDefaults = .standard, runningTests: Bool = isRunningTests) -> Bool {
        guard !runningTests else { return false }
        return defaults.string(forKey: defaultsKey) != currentID
    }

    static func markSeen(defaults: UserDefaults = .standard) {
        defaults.set(currentID, forKey: defaultsKey)
    }
}

enum WhatsNewTab: Hashable {
    case features
    case fixes
}

struct WhatsNewItem: Identifiable {
    let id: String
    let symbol: String
    let tint: Color
}

/// Apple-style What's New sheet: app icon, title, a Features | Fixes tab control, feature rows, and two buttons.
struct WhatsNewSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @State private var tab: WhatsNewTab = .features

    /// Features tab: end-user highlights only. The Mac App Store edition is the first store release,
    /// so it showcases the app's best features; direct downloads show the latest player-facing highlights.
    static let featureItems: [WhatsNewItem] = {
        #if APP_STORE
        return [
            WhatsNewItem(id: "columnchoice", symbol: "slider.horizontal.3", tint: .green),
            WhatsNewItem(id: "sky", symbol: "cloud.sun", tint: .blue),
            WhatsNewItem(id: "glass", symbol: "sparkles", tint: .purple),
            WhatsNewItem(id: "private", symbol: "hand.raised", tint: .blue)
        ]
        #else
        return [
            WhatsNewItem(id: "columnchoice", symbol: "slider.horizontal.3", tint: .green),
            WhatsNewItem(id: "sky", symbol: "cloud.sun", tint: .blue),
            WhatsNewItem(id: "cathedrale", symbol: "building.columns", tint: .indigo),
            WhatsNewItem(id: "motion", symbol: "wand.and.stars", tint: .purple)
        ]
        #endif
    }()

    /// Fixes tab: corrections for players, the same in both editions.
    static let fixItems: [WhatsNewItem] = [
        WhatsNewItem(id: "flyingcards", symbol: "rectangle.stack", tint: .blue),
        WhatsNewItem(id: "tallcolumns", symbol: "arrow.up.and.down", tint: .indigo),
        WhatsNewItem(id: "playclock", symbol: "clock", tint: .orange),
        WhatsNewItem(id: "cascade", symbol: "wand.and.stars", tint: .purple)
    ]

    /// Every row the sheet can show, for tests.
    static var releaseItems: [WhatsNewItem] { featureItems + fixItems }

    /// The Glass Solitaire icon. Inside the app bundle this is the application icon; a test host has none,
    /// so fall back to the bundled icon file.
    static var appIcon: NSImage {
        if Bundle.main.bundleURL.pathExtension == "app", let icon = NSApplication.shared.applicationIconImage {
            return icon
        }
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"), let icon = NSImage(contentsOf: url) {
            return icon
        }
        return NSApplication.shared.applicationIconImage
    }

    private var items: [WhatsNewItem] {
        tab == .features ? WhatsNewSheet.featureItems : WhatsNewSheet.fixItems
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Image(nsImage: WhatsNewSheet.appIcon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 84, height: 84)
                    .accessibilityHidden(true)
                Text(model.text("whatsNew.title"))
                    .font(.largeTitle.weight(.bold))
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 26)
            .padding(.bottom, 16)

            Picker("", selection: $tab) {
                Text(model.text("whatsNew.tab.features")).tag(WhatsNewTab.features)
                Text(model.text("whatsNew.tab.fixes")).tag(WhatsNewTab.fixes)
            }
            .pickerStyle(.segmented)
            .controlSize(.large)
            .labelsHidden()
            .frame(width: 280)
            .padding(.bottom, 20)
            .accessibilityIdentifier("whatsNew.tabs")

            // Only the selected tab's rows are in the view tree, so VoiceOver never reaches the other tab.
            VStack(alignment: .leading, spacing: 15) {
                ForEach(items) { item in
                    HStack(alignment: .center, spacing: 16) {
                        Image(systemName: item.symbol)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .foregroundStyle(item.tint)
                            .frame(width: 28, height: 28, alignment: .center)
                            .frame(width: 38, height: 38, alignment: .center)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(model.text("whatsNew.\(item.id).title"))
                                .font(.headline)
                            Text(model.text("whatsNew.\(item.id).body"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 44)
            .id(tab)

            HStack {
                Button(model.text("whatsNew.openHelp")) {
                    dismiss()
                    openWindow(id: HelpWindow.sceneID)
                }
                Spacer()
                Button(model.text("whatsNew.continue")) {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 20)
        }
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
    }
}
