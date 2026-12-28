import AppKit
import SwiftUI
import GlassSolitaireEngine

/// One button of a centered alert.
struct CenteredAlertButton {
    enum Kind {
        /// The primary action: prominent, activated by Return.
        case `default`
        /// A secondary action.
        case normal
        /// Dismisses without acting, activated by Esc.
        case cancel
        /// A destructive action, drawn in red. Not activated by Return.
        case destructive
    }

    let title: String
    var kind: Kind = .normal
}

/// A centered message that replaces the left-aligned system `NSAlert`.
///
/// Since macOS 26 the system alert puts the icon and text on the left, which looks misaligned
/// in Glass Solitaire. This panel hosts the same centered SwiftUI layout as the
/// **Check for Updates…** result (`UpdateCheckResultSheet`): app icon, title, message, and buttons,
/// all centered.
///
/// It is presented as a native sheet on the window the action came from (game window, Settings,
/// or another visible window), with `beginSheet` / `endSheet`, so it slides in and out like the
/// About sheet. Only when no visible window exists does it fall back to a standalone panel with
/// the alert-panel animation.
@MainActor
enum CenteredAlert {
    /// True while an alert is on screen, so a second request cannot stack another sheet.
    private static var isPresenting = false

    /// Shows the alert and waits until the player picks a button.
    /// - Returns: the index of the chosen button, or the cancel button (else the last button)
    ///   when the panel is closed another way. While tests run, no window opens and the
    ///   cancel index is returned.
    @discardableResult
    static func run(title: String, message: String? = nil, buttons: [CenteredAlertButton]) -> Int {
        precondition(!buttons.isEmpty, "A centered alert needs at least one button")
        let cancelIndex = buttons.firstIndex { $0.kind == .cancel } ?? buttons.count - 1
        if WhatsNewRelease.isRunningTests {
            return cancelIndex
        }
        let session = CenteredAlertSession(cancelIndex: cancelIndex)
        let view = CenteredAlertView(title: title, message: message, buttons: buttons) { index in
            session.finish(index)
        }
        let hosting = NSHostingView(rootView: view)
        let panel = CenteredAlertPanel(
            contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = title
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)
        panel.delegate = session
        panel.onCancel = { session.finish(cancelIndex) }
        session.panel = panel
        if isPresenting {
            return cancelIndex
        }
        isPresenting = true
        defer { isPresenting = false }

        if let parent = sheetParent() {
            // Native sheet, like About: beginSheet animates in, endSheet animates out.
            // The nested modal session keeps this call synchronous for its callers and ends
            // only in the completion handler, after the exit animation has finished.
            parent.beginSheet(panel) { response in
                NSApp.stopModal(withCode: response)
            }
            let response = NSApp.runModal(for: panel)
            panel.delegate = nil
            return response.rawValue
        }

        // No visible window to attach to: standalone panel with the alert-panel animation.
        panel.animationBehavior = .alertPanel
        panel.level = .modalPanel
        panel.center()
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        let response = NSApp.runModal(for: panel)
        panel.orderOut(nil)
        panel.delegate = nil
        return response.rawValue
    }

    /// The visible window the sheet should slide out of: the key window (or its parent if it is
    /// itself a sheet), else the main window, else any visible titled window.
    static func sheetParent() -> NSWindow? {
        func host(_ window: NSWindow?) -> NSWindow? {
            guard let window else { return nil }
            let base = window.sheetParent ?? window
            guard base.isVisible, !(base is CenteredAlertPanel) else { return nil }
            // A window already showing a sheet cannot take another one right away.
            if base.attachedSheet != nil {
                return nil
            }
            return base
        }
        if let window = host(NSApp.keyWindow) { return window }
        if let window = host(NSApp.mainWindow) { return window }
        return NSApp.windows.first { $0.isVisible && $0.sheetParent == nil && !($0 is NSPanel) && host($0) != nil }
    }

}

/// Panel that maps Esc to the cancel action even when no SwiftUI button holds focus.
final class CenteredAlertPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onCancel?()
            return
        }
        super.keyDown(with: event)
    }
}

@MainActor
private final class CenteredAlertSession: NSObject, NSWindowDelegate {
    let cancelIndex: Int
    weak var panel: NSPanel?
    private var finished = false

    init(cancelIndex: Int) {
        self.cancelIndex = cancelIndex
    }

    func finish(_ index: Int) {
        guard !finished, let panel else { return }
        finished = true
        let code = NSApplication.ModalResponse(rawValue: index)
        if let parent = panel.sheetParent {
            // Let the sheet animate out; beginSheet's completion handler stops the modal session.
            parent.endSheet(panel, returnCode: code)
        } else {
            NSApp.stopModal(withCode: code)
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        finish(cancelIndex)
        return false
    }
}

/// Centered content of `CenteredAlert`, laid out like `UpdateCheckResultSheet`.
struct CenteredAlertView: View {
    let title: String
    let message: String?
    let buttons: [CenteredAlertButton]
    let choose: (Int) -> Void

    var body: some View {
        VStack(alignment: .center, spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(nsColor: .labelColor))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let message, !message.isEmpty {
                Text(message)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                    .fixedSize(horizontal: false, vertical: true)
            }
            buttonStack
                .padding(.top, 4)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(width: 300)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("centered.alert")
    }

    /// Two short buttons sit side by side, as in the update result; three or more stack vertically.
    @ViewBuilder
    private var buttonStack: some View {
        if buttons.count <= 2 {
            HStack(spacing: 10) {
                ForEach(orderedIndices, id: \.self) { index in
                    button(at: index)
                }
            }
        } else {
            VStack(spacing: 8) {
                ForEach(Array(buttons.indices), id: \.self) { index in
                    button(at: index)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: 244)
        }
    }

    /// Cancel on the left, primary on the right, matching the update result.
    private var orderedIndices: [Int] {
        let cancel = buttons.indices.filter { buttons[$0].kind == .cancel }
        let rest = buttons.indices.filter { buttons[$0].kind != .cancel }
        return buttons.count == 2 ? cancel + rest : Array(buttons.indices)
    }

    @ViewBuilder
    private func button(at index: Int) -> some View {
        let item = buttons[index]
        let base = Button { choose(index) } label: {
            if buttons.count > 2 {
                Text(item.title).frame(maxWidth: .infinity)
            } else {
                Text(item.title)
            }
        }
        switch item.kind {
        case .default:
            base
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
        case .cancel:
            base.keyboardShortcut(.cancelAction)
        case .normal:
            base
        case .destructive:
            base
                .tint(.red)
                .foregroundStyle(.red)
        }
    }
}
