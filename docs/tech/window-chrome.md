# Window chrome

Source: `Sources/GlassSolitaireApp/WindowChrome.swift`.

## Policy

The game window has no toolbar and no title-bar strip, in windowed and full-screen modes. The traffic lights stay. The sidebar toggle and the live game status are the Liquid Glass controls at the bottom-left of the table (`TableBottomLeadingControls`, `SidebarToggleButton`, `TableStatusPill` in `FPSHUDOverlay.swift`). View > Show/Hide Sidebar still works.

`GameWindowChrome.apply(to:)` is the single place that restores the invariants:

- `toolbar = nil` (not SwiftUI `toolbar(.hidden)`, which also hides the traffic lights)
- `titleVisibility = .hidden`
- `titlebarAppearsTransparent = true`
- `titlebarSeparatorStyle = .none`, including split-view items
- style mask keeps titled, closable, miniaturizable, resizable, and full-size content
- traffic lights stay visible at alpha 1

## Traffic lights

Finder on current macOS puts the close button 18 pt from the left and 18 pt from the top, with 23 pt between buttons. Without a toolbar the window falls back to the compact inset. `placeTrafficLights(in:)` moves the native buttons to `trafficLightInset = 18` and `trafficLightSpacing = 23`.

AppKit lays the buttons out again on resize, sidebar changes, and activation. `watchTrafficLights(in:)` observes frame changes of the buttons and their container and calls `reassertChrome(_:)`.

## Title-bar background

In windowed mode, `hideWindowedTitlebarBackground(in:)` hides `NSTitlebarBackgroundView` and the backdrop views inside it, which otherwise paint a full-width translucent strip. Full screen is left alone: its revealed title bar lives in a child window, cleared by `clearFullScreenTitlebar(of:)`.

`setTableTopScrollPocketHidden` hides the table's top `NSScrollPocket` in windowed mode.

## Focus

macOS redraws the title bar when the window loses or regains focus, and that redraw can show the translucent strip again. Before v1.1.2 the chrome observed `didBecomeKey` and applied itself once, immediately, which could run before AppKit finished the redraw. `didResignKey`, `didBecomeMain`, and `didResignMain` were not observed. Leaving full screen already reapplied after 0.15 s, 0.5 s, and 0.9 s, which is why that path cleared the strip.

`GameWindowChrome.attach(to:)` now observes:

- `NSWindow.didBecomeKeyNotification`
- `NSWindow.didResignKeyNotification`
- `NSWindow.didBecomeMainNotification`
- `NSWindow.didResignMainNotification`

Those names are `GameWindowChrome.focusNotifications`. Each one calls `scheduleFocusReapply(to:)`:

1. Apply immediately.
2. Apply again on the next main-queue turn.
3. Apply again after 0.05 s, 0.15 s, and 0.35 s (`focusReapplyDelays`).

A generation counter on the window cancels passes left over from an earlier focus change, so a quick lose-and-regain does not let an old pass win. Each pass goes through `apply(to:)`, so the transparent title bar, the hidden separator, the hidden title-bar background, and the Finder inset stay in force in both active and inactive states.

Resize and full-screen notifications still apply immediately. Leaving full screen still schedules its own 0.15 s, 0.5 s, and 0.9 s passes.

## Tests

`Tests/GlassSolitaireAppTests/V112FocusChromeTests.swift` attaches chrome to a window that is never ordered front, posts each focus notification, simulates AppKit putting the title-bar strip back, and checks that the later passes restore the transparent chrome and the Finder inset.
