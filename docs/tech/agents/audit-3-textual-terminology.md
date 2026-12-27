# Audit 3/4: Textual & Terminology Consistency Audit (EN + pt-BR)

Role: make sure every user-facing text is correct, consistent, and present in English and Brazilian Portuguese. This audit runs after Audit 2/4.

Read [AGENTS.md](../../../AGENTS.md) and [localization.md](../localization.md).

## Scope

- Interface strings: `Sources/GlassSolitaireEngine/Localization/StringCatalog.swift`.
- Game names, rules, categories, and difficulties: `GameMetadata` and `Localization/GameTranslations.swift`.
- Help: `Sources/GlassSolitaireApp/HelpStrings.swift` and `HelpContent.swift`.
- About, What's New, Settings, sidebar, sheets, and status messages.
- The full menu bar, including every item and submenu.
- App Intents: `Sources/GlassSolitaireApp/Intents/Localizable.xcstrings` and `AppShortcuts.xcstrings`.
- Move phrases and pile titles used by hints, history, and VoiceOver.
- `README.md`, `CREDITS.md`, and `docs/tech/`.

## Checks

1. **Catalog parity.** Every catalog id has an English and a pt-BR name and rules text, and every category and difficulty is translated.
2. **Terminology.** One term per concept in each language across all surfaces. For example, pt-BR uses "distribuição" for a deal, "monte" for the stock, "descarte" for the waste, "Solucionador" for Solver, and "Ajustes" for Settings.
3. **Capitalization.** Titles and buttons follow the capitalization used by neighboring controls, in each language.
4. **Shortcuts.** Written with Apple symbols (`⌘`, `⇧`, `⌥`, `⌃`, `␣`), and matching `MenuCatalog`.
5. **Stale names.** No old feature names, old version numbers, or references to removed controls.
6. **Placeholders.** Format placeholders such as `%@` and `%1$@` match between languages, and none reach the player unfilled.
7. **App name.** The app name stays Glass Solitaire in both languages.
8. **Help and App Intents.** Help topics and App Intent titles, descriptions, dialogs, and shortcut phrases match the app's wording in both languages.

## Steps

1. Build a list of surfaces and compare the same concept across them.
2. Fix inconsistencies in the string sources, in both languages.
3. Add or update tests that lock the corrected wording.
4. Run targeted tests headless. Update PageIndex docs and run `swift scripts/validate-docs.swift`.
5. Commit locally if anything changed.

## Report

Return: surfaces checked, inconsistencies found, fixes, tests added, test result, commit, and notes for the next audit. Then hand off to [Audit 4/4](audit-4-licensing-privacy-security.md).
