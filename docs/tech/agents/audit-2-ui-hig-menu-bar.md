# Audit 2/4: UI / HIG & Full macOS Universal Menu Bar Audit

Role: review the interface against Apple's Human Interface Guidelines and inspect the whole macOS menu bar. This audit runs after Audit 1/4.

Read [AGENTS.md](../../../AGENTS.md), [interface.md](../interface.md), [window-chrome.md](../window-chrome.md), and [accessibility.md](../accessibility.md).

## Scope

- Game window: chrome, traffic lights, sidebar, table, bottom-left controls, status pill, FPS HUD, win card, banners.
- Sidebar: Games and Current Game pages, search, favorites filter, Actions and Solver sections, buttons, sheets, and popovers.
- Sheets and windows: Statistics, What's New, About, Find Solvable Deals, update result, confirmations, Help, Settings and its four tabs.
- The full macOS universal menu bar.
- Accessibility: VoiceOver labels and actions, keyboard access, Reduce Motion.

## Menu bar inspection

Inspect every menu built by `GameCommands` (`Sources/GlassSolitaireApp/GlassSolitaireApp.swift`) and `MenuCommands.swift`:

1. Every top-level menu: Glass Solitaire, File, Edit, View, Game, Window, Help, and the system menus.
2. Every `CommandMenu`, `CommandGroup`, menu item, submenu, picker, and toggle.
3. Every keyboard shortcut: correct key and modifiers, no conflicts, written with Apple symbols (`⌘`, `⇧`, `⌥`, `⌃`, `␣`) in Help.
4. Disabled states in each relevant condition: replaying, won, empty undo or redo, deal number limits, solver running, feature unavailable.
5. Labels and checkmarks: toggles show their state, pickers show the current choice, no blank or gray rows.
6. Items that depend on distribution, such as update checks in direct-download builds.

The menu table in [interface.md](../interface.md) is the reference. Update it when the menu changes.

## Steps

1. Read Apple's HIG pages for the controls involved. Append `.md` to documentation URLs for Markdown.
2. Walk the scope above in code, and in a Release build when a human can check the screen.
3. Inspect the menu bar as listed.
4. Check What's New, About, and Help for symbols and layout that match the current release.
5. Fix issues with native controls. Add regression tests for fixed issues.
6. Run targeted tests headless. Update PageIndex docs and run `swift scripts/validate-docs.swift`.
7. Commit locally if anything changed.

## Checklist

- [ ] Native controls and Liquid Glass styles used where Apple recommends them.
- [ ] Whole menu bar inspected, including submenus, shortcuts, disabled states, and labels.
- [ ] No shortcut conflicts.
- [ ] Sheets and dialogs are laid out consistently.
- [ ] VoiceOver labels and actions, keyboard access, and Reduce Motion still work.
- [ ] Fixes covered by tests.

## Report

Return: areas inspected, issues found, fixes, tests added, test result, commit, and notes for the next audit. Then hand off to [Audit 3/4](audit-3-textual-terminology.md).
