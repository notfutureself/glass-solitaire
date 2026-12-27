import AppKit
import SwiftUI
import GlassSolitaireEngine

/// Which What's New release the user has already seen.
enum WhatsNewRelease {
    /// Bump when a new release should show What's New once.
    static let currentID = "2.0.0"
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

struct WhatsNewItem: Identifiable {
    let id: String
    let symbol: String
    let tint: Color
}

/// Apple-style What's New sheet: app icon, title, feature rows, and two buttons.
struct WhatsNewSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow

    private let items: [WhatsNewItem] = WhatsNewSheet.releaseItems

    /// 2.0.0 items. The Mac App Store edition adds the store and the Privacy and Support (Tip Jar) tabs;
    /// direct downloads add the Privacy tab. Both describe the Draw 3 waste counter fix.
    static let releaseItems: [WhatsNewItem] = {
        var items: [WhatsNewItem] = []
        #if APP_STORE
        items.append(WhatsNewItem(id: "store", symbol: "bag", tint: .orange))
        items.append(WhatsNewItem(id: "abouttabs", symbol: "heart", tint: .pink))
        #else
        items.append(WhatsNewItem(id: "privacytab", symbol: "hand.raised", tint: .blue))
        #endif
        items.append(WhatsNewItem(id: "draw3", symbol: "square.stack", tint: .teal))
        return items
    }()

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
            .padding(.bottom, 20)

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
