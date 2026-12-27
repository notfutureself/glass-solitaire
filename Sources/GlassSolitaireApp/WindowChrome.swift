import AppKit
import ObjectiveC

/// What a request for the game window should do. Command-N deals only while that window is open.
enum GameWindowPolicy {
    static let quitsWhenLastWindowCloses = false
    /// One game, one window. The tab bar, the tab overview, and opening another game as a tab stay off.
    static let allowsWindowTabbing = false

    enum Request: Equatable {
        case commandN
        case dock
        case showGame
    }

    enum Action: Equatable {
        case newDeal
        case reopen
        /// The system already shows the visible window. Do not open a second one.
        case none
    }

    static func action(for request: Request, gameWindowVisible: Bool) -> Action {
        switch request {
        case .commandN:
            return gameWindowVisible ? .newDeal : .reopen
        case .dock:
            return gameWindowVisible ? .none : .reopen
        case .showGame:
            return .reopen
        }
    }
}

/// Command-N deals while the game window is on screen. With the window closed, it brings that game back.
@MainActor
enum GameWindowActions {
    static func newDealOrShow(model: AppModel) {
        switch GameWindowPolicy.action(for: .commandN, gameWindowVisible: GameWindows.hasVisibleGameWindow) {
        case .newDeal:
            model.requestNewDeal()
        case .reopen:
            GameWindows.reopen()
        case .none:
            break
        }
    }

    static func newDealImmediateOrShow(model: AppModel) {
        switch GameWindowPolicy.action(for: .commandN, gameWindowVisible: GameWindows.hasVisibleGameWindow) {
        case .newDeal:
            model.newDeal()
        case .reopen:
            GameWindows.reopen()
        case .none:
            break
        }
    }
}

/// Brings the same game window back after Command-W. The model is the app's singleton,
/// so the deal, the undo stack, and the elapsed time are still there.
@MainActor
enum GameWindows {
    static let sceneID = "game"
    static let identifier = "game"
    private static var opener: (() -> Void)?
    private static var monitor: Any?
    private static var tabbingObserver: NSObjectProtocol?
    private static var menuObserver: NSObjectProtocol?
    /// Windows this app claimed as the game window. SwiftUI can rename a window's identifier
    /// (for example "game-AppWindow-1"), so the claim itself is remembered too.
    private static let claimedWindows = NSHashTable<NSWindow>.weakObjects()

    static let tabActions: [Selector] = [
        #selector(NSWindow.toggleTabBar(_:)),
        #selector(NSWindow.toggleTabOverview(_:)),
        #selector(NSWindow.mergeAllWindows(_:)),
        #selector(NSWindow.moveTabToNewWindow(_:)),
        #selector(NSWindow.selectNextTab(_:)),
        #selector(NSWindow.selectPreviousTab(_:))
    ]

    static func register(open: @escaping () -> Void) {
        opener = open
    }

    /// Turns off automatic tabbing for the process. Call this before the first window is shown,
    /// or the View menu keeps Show Tab Bar and the tab overview.
    static func disallowTabbing() {
        NSWindow.allowsAutomaticWindowTabbing = GameWindowPolicy.allowsWindowTabbing
        guard tabbingObserver == nil else { return }
        tabbingObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { note in
            guard let window = note.object as? NSWindow else { return }
            MainActor.assumeIsolated {
                guard window.level == .normal, window.styleMask.contains(.titled) else { return }
                applyTabbing(window)
            }
        }
        guard menuObserver == nil else { return }
        menuObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { note in
            nonisolated(unsafe) let menu = note.object as? NSMenu
            MainActor.assumeIsolated {
                guard let menu else { return }
                removeTabCommands(from: menu)
                Self.collapseDuplicateSeparators(in: menu)
            }
        }
    }

    static func applyTabbing(_ window: NSWindow) {
        if window.tabbingMode != .disallowed {
            window.tabbingMode = .disallowed
        }
    }

    /// SwiftUI closes the replaced New Item group with a separator, and AppKit puts its own
    /// separator before Close, so File showed two lines between Back and Close. One stays.
    static func collapseDuplicateSeparators(in menu: NSMenu) {
        var index = menu.items.count - 1
        while index > 0 {
            if menu.items[index].isSeparatorItem, menu.items[index - 1].isSeparatorItem {
                menu.removeItem(at: index)
            }
            index -= 1
        }
        while let first = menu.items.first, first.isSeparatorItem {
            menu.removeItem(at: 0)
        }
        while let last = menu.items.last, last.isSeparatorItem {
            menu.removeItem(at: menu.items.count - 1)
        }
        for item in menu.items {
            if let submenu = item.submenu {
                collapseDuplicateSeparators(in: submenu)
            }
        }
    }

    /// Drops Show Tab Bar, Show All Tabs, and the other tab commands. AppKit inserts them by
    /// selector, so this does not depend on the menu language.
    static func removeTabCommands(from menu: NSMenu) {
        for item in menu.items.reversed() {
            if let action = item.action, tabActions.contains(action) {
                menu.removeItem(item)
            } else if let submenu = item.submenu {
                removeTabCommands(from: submenu)
            }
        }
    }

    static func claim(_ window: NSWindow) {
        window.identifier = NSUserInterfaceItemIdentifier(identifier)
        claimedWindows.add(window)
        window.isReleasedWhenClosed = false
        disallowTabbing()
        applyTabbing(window)
    }

    static var hasVisibleGameWindow: Bool {
        NSApp.windows.contains { isGame($0) && $0.isVisible }
    }

    static func reopen() {
        // A window cannot become key until the app is active. Activate first.
        // The ignoringOtherApps variant of activate is deprecated in macOS 27; plain activate() replaces it.
        NSApp.activate()
        if let window = NSApp.windows.first(where: { isGame($0) && $0.contentView != nil }) {
            window.makeKeyAndOrderFront(nil)
            return
        }
        opener?()
    }

    /// True for ⌘? across keyboard layouts: direct ⌘?, or ⇧⌘/ on US and Brazilian layouts where
    /// Shift+/ types "?". Leaves ⌥⌘W (Close All) and unrelated shortcuts untouched.
    nonisolated static func isHelpShortcut(
        flags: NSEvent.ModifierFlags,
        characters: String?,
        charactersIgnoringModifiers: String?
    ) -> Bool {
        let relevant = flags.intersection([.command, .shift, .option, .control])
        if relevant == .command {
            return characters == "?" || charactersIgnoringModifiers == "?"
        }
        if relevant == [.command, .shift] {
            return characters == "?" || charactersIgnoringModifiers == "?" || charactersIgnoringModifiers == "/"
        }
        return false
    }

    /// Command-? opens Help across keyboard layouts (including Shift-Command-/ on US and Brazilian).
    /// Command-N deals while a window is open. With none, it reopens instead of beeping.
    /// Command-Shift-0 is Show Game and reopens even when the menu cannot take the key.
    static func installKeyMonitor() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let key = event.charactersIgnoringModifiers?.lowercased()
            let handled = MainActor.assumeIsolated { () -> Bool in
                if isHelpShortcut(
                    flags: flags,
                    characters: event.characters,
                    charactersIgnoringModifiers: event.charactersIgnoringModifiers
                ) {
                    HelpWindow.open()
                    return true
                }
                guard !hasVisibleGameWindow else { return false }
                if flags == .command, key == "n" {
                    reopen()
                    return true
                }
                if flags == [.command, .shift], key == "0" {
                    reopen()
                    return true
                }
                return false
            }
            return handled ? nil : event
        }
    }

    /// "game", or the scene id with a suffix SwiftUI adds, such as "game-AppWindow-1".
    static func isGameIdentifier(_ raw: String?) -> Bool {
        guard let raw else { return false }
        return raw == identifier || raw.hasPrefix(identifier + "-")
    }

    static func isGame(_ window: NSWindow) -> Bool {
        guard window.canBecomeKey else { return false }
        if claimedWindows.contains(window) { return true }
        if isGameIdentifier(window.identifier?.rawValue) { return true }
        // Last resort: the window that hosts the table.
        guard let content = window.contentView else { return false }
        return hostsTable(content)
    }

    private static func hostsTable(_ view: NSView) -> Bool {
        if view.identifier?.rawValue == "table.canvas" { return true }
        return view.subviews.contains { hostsTable($0) }
    }
}

/// The game window has no toolbar and no title bar strip, in windowed and fullscreen modes.
/// The traffic lights stay. The sidebar toggle and the live game status live in the
/// Liquid Glass pill at the bottom-left of the table, and View > Show/Hide Sidebar still works.
/// SwiftUI's NavigationSplitView installs a toolbar again after layout and sidebar changes,
/// so the removal is reapplied on those window events, never once per frame.

/// Removes closure-based NotificationCenter tokens automatically when its owner deallocates.
final class NotificationObserverBag: @unchecked Sendable {
    private let tokens: [NSObjectProtocol]

    init(_ tokens: [NSObjectProtocol]) {
        self.tokens = tokens
    }

    deinit {
        let center = NotificationCenter.default
        for token in tokens {
            center.removeObserver(token)
        }
    }
}

@MainActor
enum GameWindowChrome {
    private static var observersKey: UInt8 = 0
    private static var applyingKey: UInt8 = 0

    static func attach(to window: NSWindow) {
        apply(to: window)
        watchTrafficLights(in: window)
        if objc_getAssociatedObject(window, &observersKey) != nil { return }
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignKeyNotification,
            NSWindow.didBecomeMainNotification,
            NSWindow.didResignMainNotification,
            NSWindow.didResizeNotification,
            NSWindow.didEndLiveResizeNotification,
            NSWindow.willEnterFullScreenNotification,
            NSWindow.didEnterFullScreenNotification,
            NSWindow.willExitFullScreenNotification,
            NSWindow.didExitFullScreenNotification
        ]
        let tokens = names.map { name in
            center.addObserver(forName: name, object: window, queue: .main) { [weak window] _ in
                MainActor.assumeIsolated {
                    guard let window else { return }
                    // Losing or regaining key/main makes AppKit redraw the title bar after the
                    // notification, which can bring the translucent title-bar strip back.
                    // Reapply now and again on later passes, so the redraw cannot leave it stuck.
                    if focusNotifications.contains(name) {
                        scheduleFocusReapply(to: window)
                        return
                    }
                    apply(to: window)
                    // Leaving fullscreen finishes its title-bar layout after this notification.
                    if name == NSWindow.didExitFullScreenNotification {
                        for delay in [0.15, 0.5, 0.9] {
                            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak window] in
                                guard let window, !window.styleMask.contains(.fullScreen) else { return }
                                apply(to: window)
                            }
                        }
                    }
                }
            }
        }
        objc_setAssociatedObject(window, &observersKey, NotificationObserverBag(tokens), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    static func sync(window: NSWindow) {
        apply(to: window)
    }

    /// Key and main changes, in both directions. AppKit redraws the title bar around each of them.
    static let focusNotifications: Set<Notification.Name> = [
        NSWindow.didBecomeKeyNotification,
        NSWindow.didResignKeyNotification,
        NSWindow.didBecomeMainNotification,
        NSWindow.didResignMainNotification
    ]

    /// Delayed passes after a focus change, in seconds. The next run-loop pass is scheduled too.
    static let focusReapplyDelays: [TimeInterval] = [0.05, 0.15, 0.35]

    private static var focusScheduleKey: UInt8 = 0

    /// Generation of the latest focus reapply schedule for one window. A newer focus change
    /// bumps it, so passes left over from the previous change do nothing.
    private final class FocusReapplySchedule {
        var generation: UInt64 = 0
    }

    private static func scheduleFocusReapply(to window: NSWindow) {
        let schedule: FocusReapplySchedule
        if let existing = objc_getAssociatedObject(window, &focusScheduleKey) as? FocusReapplySchedule {
            schedule = existing
        } else {
            schedule = FocusReapplySchedule()
            objc_setAssociatedObject(window, &focusScheduleKey, schedule, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        schedule.generation &+= 1
        let generation = schedule.generation
        apply(to: window)
        DispatchQueue.main.async { [weak window, weak schedule] in
            guard let window, let schedule, schedule.generation == generation else { return }
            apply(to: window)
        }
        for delay in focusReapplyDelays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak window, weak schedule] in
                guard let window, let schedule, schedule.generation == generation else { return }
                apply(to: window)
            }
        }
    }

    static func apply(to window: NSWindow) {
        if (objc_getAssociatedObject(window, &applyingKey) as? NSNumber)?.boolValue == true { return }
        objc_setAssociatedObject(window, &applyingKey, NSNumber(value: true), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        defer { objc_setAssociatedObject(window, &applyingKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }

        // Drop the toolbar itself. Do not use SwiftUI toolbar(.hidden, for: .windowToolbar):
        // that hides the traffic lights together with the toolbar.
        if window.toolbar != nil {
            window.toolbar = nil
        }
        if window.titleVisibility != .hidden {
            window.titleVisibility = .hidden
        }
        if !window.titlebarAppearsTransparent {
            window.titlebarAppearsTransparent = true
        }
        if window.titlebarSeparatorStyle != .none {
            window.titlebarSeparatorStyle = .none
        }
        // Keep the native traffic lights. Removing the toolbar must not drop the titled
        // window buttons, and nothing here hides them.
        let chrome: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        if !window.styleMask.contains(chrome) {
            window.styleMask.insert(chrome)
        }
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            if let control = window.standardWindowButton(button) {
                control.isHidden = false
                control.alphaValue = 1
            }
        }
        if !window.styleMask.contains(.fullScreen) {
            placeTrafficLights(in: window)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak window] in
                guard let window, !window.styleMask.contains(.fullScreen) else { return }
                placeTrafficLights(in: window)
            }
        }
        if window.styleMask.contains(.fullScreen) {
            clearFullScreenTitlebar(of: window)
        }
        if let root = window.contentView {
            setTableTopScrollPocketHidden(!window.styleMask.contains(.fullScreen), in: root, window: window)
        }
        if !window.styleMask.contains(.fullScreen), let theme = window.contentView?.superview {
            hideWindowedTitlebarBackground(in: theme)
        }
        if let root = window.contentViewController {
            walkControllers(root) { controller in
                guard let split = controller as? NSSplitViewController else { return }
                for item in split.splitViewItems where item.titlebarSeparatorStyle != .none {
                    item.titlebarSeparatorStyle = .none
                }
            }
        }
    }

    private static var buttonObserversKey: UInt8 = 0

    /// AppKit puts the traffic lights back at the compact 8 pt inset, and shows the title again,
    /// whenever it lays the title bar out, for example while the sidebar opens or closes.
    /// Watch the buttons' frames and the title bar layout and put the inset and hidden title back.
    private static func watchTrafficLights(in window: NSWindow) {
        guard objc_getAssociatedObject(window, &buttonObserversKey) == nil else { return }
        var tokens: [NSObjectProtocol] = []
        let center = NotificationCenter.default
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            guard let button = window.standardWindowButton(type) else { continue }
            button.postsFrameChangedNotifications = true
            tokens.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: button, queue: .main) { [weak window] _ in
                MainActor.assumeIsolated {
                    guard let window else { return }
                    reassertChrome(window)
                }
            })
            if let container = button.superview {
                container.postsFrameChangedNotifications = true
                tokens.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: container, queue: .main) { [weak window] _ in
                    MainActor.assumeIsolated {
                        guard let window else { return }
                        reassertChrome(window)
                    }
                })
            }
        }
        objc_setAssociatedObject(window, &buttonObserversKey, NotificationObserverBag(tokens), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private static func reassertChrome(_ window: NSWindow) {
        // The title-bar layout that moves the traffic lights during a sidebar toggle
        // can also restore the opaque title-bar background. Reapply the full chrome,
        // including after that layout finishes.
        if !window.styleMask.contains(.fullScreen) {
            apply(to: window)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak window] in
                guard let window, !window.styleMask.contains(.fullScreen) else { return }
                apply(to: window)
            }
        }
        if window.titleVisibility != .hidden {
            window.titleVisibility = .hidden
        }
        if !window.styleMask.contains(.fullScreen) {
            placeTrafficLights(in: window)
        }
        // Closing the sidebar relays the title bar after this pass and puts the zoom button
        // back at the compact 8 pt top. Place the buttons again once that layout has finished.
        DispatchQueue.main.async { [weak window] in
            guard let window, !window.styleMask.contains(.fullScreen) else { return }
            placeTrafficLights(in: window)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak window] in
            guard let window, !window.styleMask.contains(.fullScreen) else { return }
            placeTrafficLights(in: window)
        }
    }

    /// Finder on macOS 26/27 puts the close button 18 pt from the left and 18 pt from the top
    /// of the window, with 23 pt between buttons. Without a toolbar the window falls back to the
    /// compact 28 pt title bar, which puts them 8 pt from the corner. Move the native buttons to
    /// the Finder inset; AppKit lays them out again on resize and activation, so this runs from
    /// the same window events as the rest of the chrome.
    static let trafficLightInset: CGFloat = 18
    static let trafficLightSpacing: CGFloat = 23

    private static func placeTrafficLights(in window: NSWindow) {
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
            .compactMap { window.standardWindowButton($0) }
        for (index, button) in buttons.enumerated() {
            guard let container = button.superview else { continue }
            let x = trafficLightInset + CGFloat(index) * trafficLightSpacing
            let y = container.isFlipped
                ? trafficLightInset
                : container.bounds.height - trafficLightInset - button.frame.height
            let origin = NSPoint(x: x, y: y)
            if abs(button.frame.origin.x - origin.x) > 0.5 || abs(button.frame.origin.y - origin.y) > 0.5 {
                button.setFrameOrigin(origin)
            }
        }
    }

    /// In fullscreen the title bar lives in a separate child window (NSToolbarFullScreenWindow)
    /// that slides in under the menu bar when the pointer reaches the top edge. With no toolbar
    /// it paints an opaque light strip across the whole width. Make that child window and its
    /// views clear so the table and the sidebar show through under the menu bar.
    private static func clearFullScreenTitlebar(of window: NSWindow) {
        for child in window.childWindows ?? [] {
            guard child.frame.height < 120, child.frame.width >= window.frame.width - 1 else { continue }
            if child.isOpaque { child.isOpaque = false }
            if child.backgroundColor != .clear { child.backgroundColor = .clear }
            if let content = child.contentView {
                clearBackgrounds(content)
            }
        }
    }

    /// In windowed mode the table's SwiftUI ScrollView owns an NSScrollPocket (and its
    /// BackdropView) pinned to the top 32 pt of the table. While the pointer rests on the
    /// window's top edge, that pocket fades in a blurred, gray translucent strip across the
    /// table only. `scrollEdgeEffectHidden` does not stop it, so hide those two pocket views.
    /// Fullscreen is left alone: its top edge is already clean.
    private static func setTableTopScrollPocketHidden(_ hidden: Bool, in view: NSView, window: NSWindow) {
        let name = String(describing: type(of: view))
        if name == "NSScrollPocket" || name.hasSuffix("BackdropView"),
           let scroll = hostingScrollAncestor(of: view) {
            let frame = view.convert(view.bounds, to: nil)
            // The sidebar's own scroll view sits at the left edge and is about 292 pt wide.
            // Everything else that scrolls here is the table, with or without the sidebar.
            let scrollFrame = scroll.convert(scroll.bounds, to: nil)
            let inTable = !(scrollFrame.minX < 1 && scrollFrame.width <= 300)
            let atTop = abs(frame.maxY - window.contentView!.bounds.maxY) < 1 && frame.height <= 40
            if inTable && atTop && view.isHidden != hidden {
                view.isHidden = hidden
            }
        }
        for sub in view.subviews {
            setTableTopScrollPocketHidden(hidden, in: sub, window: window)
        }
    }


    /// The pocket is usually a direct child of the hosting scroll view, but after a
    /// fullscreen exit AppKit can wrap it. Walk up so the table pocket is still found.
    private static func hostingScrollAncestor(of view: NSView) -> NSView? {
        var current = view.superview
        while let node = current {
            if String(describing: type(of: node)).contains("HostingScrollView") {
                return node
            }
            current = node.superview
        }
        return nil
    }

    /// In windowed mode the title bar background stays hidden while the title bar is transparent.
    /// After exiting fullscreen with the sidebar open, a later sidebar toggle can show
    /// NSTitlebarBackgroundView across the whole top of the window. Hide it again.
    /// Fullscreen is left alone: its revealed title bar lives in a child window.
    private static func hideWindowedTitlebarBackground(in view: NSView) {
        let name = String(describing: type(of: view))
        if name == "NSTitlebarBackgroundView", !view.isHidden {
            view.isHidden = true
        }
        if (name == "NSScrollPocket" || name.hasSuffix("BackdropView")),
           let parent = view.superview,
           String(describing: type(of: parent)).contains("TitlebarBackground"),
           !view.isHidden {
            view.isHidden = true
        }
        for sub in view.subviews {
            hideWindowedTitlebarBackground(in: sub)
        }
    }

    private static func clearBackgrounds(_ view: NSView) {
        view.wantsLayer = true
        if let layer = view.layer, layer.backgroundColor != nil {
            layer.backgroundColor = NSColor.clear.cgColor
        }
        if let effect = view as? NSVisualEffectView, !effect.isHidden {
            effect.isHidden = true
        }
        for sub in view.subviews {
            clearBackgrounds(sub)
        }
    }

    private static func walkControllers(_ controller: NSViewController, _ visit: (NSViewController) -> Void) {
        visit(controller)
        for child in controller.children {
            walkControllers(child, visit)
        }
    }
}
