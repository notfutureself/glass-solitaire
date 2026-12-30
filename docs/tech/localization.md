# Localization and terminology

Glass Solitaire ships English and Brazilian Portuguese. The app name stays **Glass Solitaire** in both languages.

## Languages

`Sources/GlassSolitaireEngine/Localization/Language.swift`:

- `AppLanguage`: `system`, `en`, `ptBR`. Stored in `profile.json` as `language`.
- `CatalogLanguage`: `en` or `ptBR`, the language actually displayed.
- `CatalogLanguage.forBundle(_:fallback:)` uses the bundle's preferred localizations, which reflect the per-app language chosen in System Settings, and falls back to the preferred languages. `matching(_:)` maps any Portuguese tag to pt-BR and anything else to English.
- `AppModel.catalogLanguage` returns the test override when one is set (`setLanguage(_:)`), otherwise `CatalogLanguage.forBundle`.

There is no in-app language picker. The interface follows the system or per-app language.

## String catalog

`Sources/GlassSolitaireEngine/Localization/StringCatalog.swift`:

- `InterfaceCopy.lines` is the list of `LocalizedLine(key:en:ptBR:)` for every interface string.
- `StringCatalog.text(_:_:)` returns the string for a key, falls back to English, then to the key itself.
- `StringCatalog.format(_:_:_:)` formats with the language locale. `updateText(_:_:version:)` fills the `%@` version placeholder.
- `StringCatalog.categoryKey(for:)` maps the English category to a `category.*` key.
- `assemble(_:)` adds `game.<id>.name`, `game.<id>.rules`, categories, and difficulties for every catalog game. English comes from `GameMetadata`; Portuguese comes from `GameTranslations` (`Localization/GameTranslations.swift`).
- `PileTitle.localized(_:language:)` translates pile labels such as "Column 3" or "Foundation 2" for hints, history, and VoiceOver.
- Suit, rank, and card names are localized through the `Suit`, `Rank`, and `Card` extensions.

`AppModel.text(_:)`, `gameTitle(_:)`, `categoryTitle(_:)`, `difficultyTitle(_:)`, and `rulesText(_:)` are the view helpers.

## Move phrases

`Localization/MovePhrases.swift` turns a `Move` into the sentence shown by Hint, VoiceOver, and App Intents. Stored move labels stay English so saved games do not change.

## App Intents strings

App Intents, Siri phrases, and Spotlight use String Catalogs in `Sources/GlassSolitaireApp/Intents/`:

- `Localizable.xcstrings`: intent titles, descriptions, parameter prompts, and dialogs, with pt-BR values.
- `AppShortcuts.xcstrings`: App Shortcut phrases, with pt-BR phrase sets.

`Resources/en.lproj/InfoPlist.strings` and `Resources/pt-BR.lproj/InfoPlist.strings` set the bundle display name.

See [app-intents.md](app-intents.md).

## Help and About

Help text is bilingual in `Sources/GlassSolitaireApp/HelpStrings.swift` (`HelpLine`). About text is in the string catalog.

## Terminology rules

- Keyboard shortcuts are written with Apple symbols (`⌘`, `⇧`, `⌥`, `⌃`, `␣`), never spelled-out modifier names, in the app, Help, and documentation.
- Keep one term per concept in each language across the sidebar, menus, Settings, Help, What's New, About, and App Intents. Examples in pt-BR: "distribuição" for a deal, "monte" for the stock, "descarte" for the waste, "Solucionador" for Solver, "Ajustes" for Settings.
- Titles use title case in English where the surrounding controls do (for example "Find Solvable Deals").
- Game names and rules must exist in both languages for every catalog id.

The textual audit checks these rules: [agents/audit-3-textual-terminology.md](agents/audit-3-textual-terminology.md).

## Tests

`Tests/GlassSolitaireEngineTests/LocalizationTests.swift`, `PortugueseGameNameReviewTests`, `TextualConsistencyStage3Tests`, `MultilingualGameSearchTests`; `Tests/GlassSolitaireAppTests/BrandAndLocalizationRegressionTests.swift`, `TextualConsistencyStage3AppTests`, `V112Audit3TextualTests`, `V213Audit3TextualTests` (README versions, version fallbacks, and Tall Columns names in both languages).
