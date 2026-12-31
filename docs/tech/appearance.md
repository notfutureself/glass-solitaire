# Appearance: decks, tables, and spacing

Appearance choices are stored in `profile.json` (`cardsetID`, `tableID`, `cardSpacing`, `friscoGlow`, `friscoCustomGlowHex`, `friscoRayTracing`, `customTableBackground`). They can be changed in Settings > Appearance and in the Game menu. How the cards are drawn is in [metal-rendering.md](metal-rendering.md).

## Decks

`AppearanceID` (`Sources/GlassSolitaireEngine/Assets/AssetLibrary.swift`) names the cardsets:

| Cardset | Id | Files |
| --- | --- | --- |
| Frisco — Classic (default) | `frisco.classic` | `Resources/FriscoDeck` |
| Frisco — Monochrome | `frisco.monochrome` | `Resources/FriscoDeck` |
| Frisco — Etched | `frisco.etched` | `Resources/FriscoDeck` |
| Cathédrale | `cathedrale` | Procedural (`CathedraleDeck.swift`, `CathedraleCourtArt.swift`) |
| Classic | `classic` | `Resources/ClassicDeck` |

`AppearanceID.defaultCardset` is `frisco.classic`. `FriscoVariation` (`Assets/FriscoDeck.swift`) lists the three Frisco variations. Legacy cardset ids from earlier builds are mapped once by `AppearanceID.migrateLegacyCardsetID(_:)`. `CardsetPicker` (`TableView.swift`) lists the Classic deck, the Frisco variations, and any other cardsets `AssetLibrary` discovers.

`CardArt` (`AssetSession.swift`) loads and caches card images. `AppModel.faceImage(for:)`, `backImage()`, and `tileImage()` serve the table.

## Frisco Internal Light and Ray Tracing

`FriscoGlowColor`: Golden Gate, The Bay, Fog City (default), and Custom. Custom uses `friscoCustomGlowHex`, chosen with a `ColorPicker` or typed as a hex code. Older stored names are mapped when decoding.

`friscoRayTracing` turns Metal Ray Tracing on for Frisco decks when the GPU supports it (`supportsMetalRayTracing`). It is off by default.

`FriscoDeckOptions` (Settings) and `FriscoMenuOptions` (Game menu) show these controls while a Frisco or Cathédrale deck is selected (`AppearanceID.isLiquidGlassCardset(_:)`). Switching into Cathédrale sets Internal Light to Fog City and the table to Universe by default (keeping both freely changeable) and gives its cards and empty slots a crisp square stained-glass silhouette.

The Cathédrale Rose Window card back uses a midnight indigo-slate field (`backFieldMidnight`) and deeper dusk border panes (`backBorderGlass`, `backBorderCorner`), so face-down cards are clearly darker than face-up cards. In `CardTableShaders.metal`, the outer stained-glass border of the side currently shown as the back (texture slice 52, including mid-flip) is drawn at `kCathedraleFaceDownBorderGlow` = 0.50 of the face-up border, in both the Classic and Ray Tracing paths.

## Tables

`FeltTheme` (`Theme.swift`): Lawn, Resonance, Waves, Forbidden Fruit, Obsidian, Itanhaém, Universe (deep black starry cosmos with subtle indigo-violet nebula depth, `patternKind == 7` in `CardTableShaders.metal`, working in both Classic and Ray Tracing modes), Sky, and Sea Sky. `AppearanceID.defaultTable` is `felt.itanhaem`. Table ids are `felt.<name>` for collections and `tile.<path>` for tiles discovered by `AssetLibrary`.

A custom table background can be a HEIC or JPEG photo (`chooseCustomTableBackground()`). It is copied into the app's Application Support folder as `custom-table-background.heic`, `.jpg`, or `.jpeg` (`GameStore.customBackgroundFileNames`). Erase Local Data removes it.

`TablePicker` (Settings) and `TableMenuPicker` (Game menu) list the collections, tiles, and the custom image, with Choose and Remove commands for the custom image.

Older builds saved the felt in `UserDefaults`. `LegacyThemeDefaults` copies that choice into the profile once, then removes the old keys.

## Card spacing

`CardSpacing`: Compact (fan factor 0.7), Normal (1), Relaxed (1.35). It scales the face-up and face-down fan offsets in columns.

**Tall Columns** / **Colunas altas** is a separate setting in Settings > Appearance and the Game menu: **Shrink to Fit** / **Encolher para caber** (default) or **Fixed Spacing, Scroll Table** / **Espaçamento fixo e rolar a mesa**. See [gameplay.md](gameplay.md).

## Tests

`Tests/GlassSolitaireAppTests/FriscoDeckTests.swift`, `FriscoMarginTests.swift`, `FriscoRayTracingSettingsTests.swift`, `MetallicBackgroundTests.swift`, `PlayAssistAndUniverseTests.swift`, `HintCycleAndSpacingTests.swift`, `AssetLibraryTests.swift`, `CathedraleDeckTests.swift` (engine).

### Sky background and Cathédrale two-color indices
- `FeltTheme.sky` (`MetallicPatternKind.sky = 8`, localized as **Sky** / **Céu**) renders a procedural high-altitude sky in `renderSkyBackground` (`CardTableShaders.metal`): a bright, saturated clear blue lifted from the Han Blue 20-0152 TPM anchor (zenith #1E76D6, mid #3A96E8, horizon #96CCF4, each mixed with Han Blue at 0.10/0.22/0.30), a subtle upper-left sun glow, volumetric cumulus (`skyCumulusDensity`: flat-bottom envelope, billowing round tops, domain-warped fbm lobes, lit tops and cool shaded undersides) and a thin curved grass-only horizon at the bottom (no earth band). The vignette is disabled for Sky so the corners stay luminous.
- `FeltTheme.seaSky` (`MetallicPatternKind.seaSky = 9`, localized as **Sea Sky** / **Mar e céu**) renders an open sky over a glass-still sea in `renderSeaSkyBackground`. The water mirrors the cumulus clouds with a strong Fresnel-weighted reflection and a faint horizon seam. There is no land or grass. Sky stays in the picker. The vignette and the metallic card sheen are off, matching Sky. `AppearanceID.defaultTable` remains `felt.itanhaem`.
- `CathedraleDeck` in `.traditional` mode uses strict two-color red and black inks and suit pips (with a pale-ivory rim on the pips of all four suits), reserving cobalt/slate/copper/coral/gold hues for stained-glass background panes and borders. Diamonds glass uses a copper/coral mix of reference color 20-0058 TPM Copper Skillet (#B95118) and 20-0056 TPM Coralessence (#F3705F) to set it apart from the ruby of hearts; diamond pips and indices stay red.
