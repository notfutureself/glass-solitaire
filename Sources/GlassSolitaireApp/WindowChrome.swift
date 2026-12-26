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

/// On macOS 26/27, NavigationSplitView's tracking separator leaves a sidebar-width, titlebar-height
/// NSTitlebarBackgroundView inside NSSplitView that paints an opaque white rectangle behind the
/// sidebar's Liquid Glass in fullscreen whenever the toolbar auto-hides. Hide those split-view
/// titlebar background views while in fullscreen and restore them on exit; windowed mode is untouched.
///
/// Why this stays (pre-release audit, 22/12/2026): no public AppKit or SwiftUI API addresses the
/// split view's own titlebar background. `titlebarAppearsTransparent` and `titlebarSeparatorStyle`
/// act on the window title bar, `toolbarBackgroundVisibility` / `toolbarBackground(_:for:)` and
/// `toolbarRole` act on the toolbar, and `scrollEdgeEffectStyle` acts on scroll views; none of them
/// hides a background view that NavigationSplitView puts inside its NSSplitView. Removing this
/// without a real fullscreen check on the Mac could bring the white rectangle back, so it is kept,
/// guarded to fullscreen (it returns early outside fullscreen) and run only on fullscreen,
/// resize, split-view and sidebar transitions, never once per frame.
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

/// Pure policy for native AppKit window/split-view titlebar chrome in fullscreen vs windowed mode.
/// Keeping the split view's titlebar separator and window titlebar transparent in fullscreen avoids
/// the opaque white titlebar strip over the sidebar while using public AppKit APIs.
enum FullscreenChromePolicy {
    static func titlebarSeparatorStyle(inFullScreen: Bool) -> NSTitlebarSeparatorStyle {
        inFullScreen ? .none : .automatic
    }

    static func titlebarAppearsTransparent(inFullScreen: Bool) -> Bool {
        inFullScreen
    }

    static func showsToolbarBaselineSeparator(inFullScreen: Bool) -> Bool {
        !inFullScreen
    }

    static func splitViewItemTitlebarSeparatorStyle(inFullScreen: Bool) -> NSTitlebarSeparatorStyle {
        inFullScreen ? .none : .automatic
    }
}

@MainActor
enum FullscreenSidebarTitlebar {
    private static var observersKey: UInt8 = 0
    private static var activeKey: UInt8 = 0

    static func attach(to window: NSWindow) {
        if objc_getAssociatedObject(window, &observersKey) != nil {
            sync(window: window)
            return
        }
        let center = NotificationCenter.default
        let specs: [(Notification.Name, Bool)] = [
            (NSWindow.willEnterFullScreenNotification, true),
            (NSWindow.didEnterFullScreenNotification, true),
            (NSWindow.willExitFullScreenNotification, false),
            (NSWindow.didExitFullScreenNotification, false)
        ]
        let tokens = specs.map { name, hide in
            center.addObserver(forName: name, object: window, queue: .main) { [weak window] _ in
                MainActor.assumeIsolated {
                    guard let window else { return }
                    setActive(hide, on: window)
                    apply(hidden: hide, in: window)
                }
            }
        }
        objc_setAssociatedObject(window, &observersKey, NotificationObserverBag(tokens), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        let inFullScreen = window.styleMask.contains(.fullScreen)
        setActive(inFullScreen, on: window)
        if inFullScreen {
            apply(hidden: true, in: window)
        }
    }

    static func sync(window: NSWindow) {
        let hide = isActive(on: window) || window.styleMask.contains(.fullScreen)
        if hide {
            apply(hidden: true, in: window)
        }
    }

    static func apply(hidden: Bool, in window: NSWindow) {
        // 1) Public AppKit chrome: remove titlebar and split-view tracking separators in fullscreen
        //    and keep the titlebar transparent so no opaque bar sits behind the Liquid Glass sidebar.
        window.titlebarSeparatorStyle = FullscreenChromePolicy.titlebarSeparatorStyle(inFullScreen: hidden)
        window.titlebarAppearsTransparent = FullscreenChromePolicy.titlebarAppearsTransparent(inFullScreen: hidden)
        window.toolbar?.showsBaselineSeparator = FullscreenChromePolicy.showsToolbarBaselineSeparator(inFullScreen: hidden)
        let splitStyle = FullscreenChromePolicy.splitViewItemTitlebarSeparatorStyle(inFullScreen: hidden)
        if let rootController = window.contentViewController {
            walkControllers(rootController) { controller in
                if let split = controller as? NSSplitViewController {
                    for item in split.splitViewItems {
                        if item.titlebarSeparatorStyle != splitStyle {
                            item.titlebarSeparatorStyle = splitStyle
                        }
                    }
                }
            }
        }

        // 2) Defensive macOS 26/27 guard: hide any split-view titlebar background view in fullscreen
        //    and restore it on exit so windowed mode stays completely untouched.
        guard let root = window.contentView else { return }
        walk(root) { view in
            guard String(describing: type(of: view)) == "NSTitlebarBackgroundView" else { return }
            if view.isHidden != hidden {
                view.isHidden = hidden
            }
        }
    }

    private static func walkControllers(_ controller: NSViewController, _ visit: (NSViewController) -> Void) {
        visit(controller)
        for child in controller.children {
            walkControllers(child, visit)
        }
    }

    private static func setActive(_ active: Bool, on window: NSWindow) {
        objc_setAssociatedObject(window, &activeKey, active ? NSNumber(value: true) : nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private static func isActive(on window: NSWindow) -> Bool {
        (objc_getAssociatedObject(window, &activeKey) as? NSNumber)?.boolValue == true
    }

    private static func walk(_ view: NSView, _ visit: (NSView) -> Void) {
        visit(view)
        for subview in view.subviews {
            walk(subview, visit)
        }
    }
}
