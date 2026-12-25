# Glass Solitaire

**Glass Solitaire** is a native macOS solitaire application built from scratch in **Swift 6**, **SwiftUI**, and **Metal 3** for Apple Silicon, featuring **220 solitaire games**, real-time **Liquid Glass** cards, optional hardware **Metal Ray Tracing**, an on-device **winnability solver**, and full **English** and **Brazilian Portuguese (`pt-BR`)** localization.

> **Localization & App Store Note:** The application name is **Glass Solitaire** in both English and Brazilian Portuguese. For Brazilian Portuguese Mac App Store discovery, the App Store subtitle and keywords include *paciência*.

---

## Highlights

- **220 Solitaire Games:** `173` tableau variants (Klondike, Spider, FreeCell, Yukon, Forty Thieves, Canfield, Terrace, Montana, Calculation, and more) plus `47` specialty games (Golf, TriPeaks, Pyramid, Aces Up, Accordion, Clock, Pairing, and more), all with deterministic numbered deals.
- **Frisco Liquid Glass Deck (Default):**
  - **Frisco — Classic** / *Frisco — Clássico*
  - **Frisco — Monochrome** / *Frisco — Monocromático*
  - **Frisco — Etched** / *Frisco — Gravado*
  - Real-time frosted glass refraction (Dual Kawase blur), corner indices, and configurable **Internal Light** presets:
    - **Golden Gate** (`#F5DF4D`, default)
    - **The Bay** (`#87CED2`)
    - **Fog City** (`#F0EEE9`)
    - **Custom** / *Personalizada* (`ColorPicker` + `#HEX` code)
  - Optional **Ray Tracing (Metal)** for real-time glass reflections, caustics, and soft inter-card shadows (automatically enabled on GPUs that support Metal ray tracing).
- **Classic Deck:** Vector playing cards by Byron Knoll (CC0 1.0 Public Domain). The Frisco decks' faces, court artwork, and corner rank masks are derived from the same CC0 artwork.
- **Custom Table Backgrounds:** Felt colors, table tiles, or choose any **HEIC** or **JPEG** photo from your Mac.
- **CC0 Sound Engine:** Bundled *Deck* and *Casino* card sound packs, per-event customization, victory fanfares, and reversed-undo audio.
- **On-Device Winnability Solver & Hints:** Deterministic deals, cycling hints (`H`), move history with JSON export, and background solvability checks (`⌥⌘C`).
- **Apple Native Experience:** 0% idle GPU usage (renders on demand up to 120 Hz on ProMotion displays), native Liquid Glass toolbar & sidebar, full Apple HIG keyboard shortcut symbols (`⌘ ⇧ ⌥ ⌃ ␣`), and VoiceOver accessibility.

---

## Requirements

- **macOS** on Apple Silicon (Xcode with Swift 6.0+ toolchain)

## Building & Testing

Run the full test suite:

```bash
swift test --no-parallel
```

Build the standalone `.app` bundle (`Glass Solitaire.app`):

```bash
./scripts/build-app.sh
```

Optional Developer ID signing and Apple notarization are configured purely via environment variables:

```bash
CODESIGN_IDENTITY="Developer ID Application: ..." \
NOTARY_KEYCHAIN_PROFILE="your-keychain-profile" \
./scripts/build-app.sh
```

Build a drag-to-Applications `.dmg` installer:

```bash
./scripts/build-dmg.sh "Glass Solitaire.app" "Glass-Solitaire.dmg"
```


### Sandboxed Profile & Data
**Glass Solitaire 1.0.0** runs inside its own macOS App Sandbox container (`io.glasssolitaire.mac`) and starts with a fresh player profile. Backward-compatible JSON profile decoding is preserved if an existing profile is copied into the app's Application Support folder.

---

## Licensing

### Open-Source License (AGPLv3)
The source code in this repository is licensed under the **GNU Affero General Public License v3.0 (AGPLv3)** — see [`LICENSE`](LICENSE) for the full text.

### Dual-Licensing & Mac App Store Distribution
All original code and artwork in Glass Solitaire are copyright of the project author. In addition to the open-source AGPLv3 release in this repository, **dual-licensing and Mac App Store distribution rights are reserved by the copyright holder** for free distribution of **Glass Solitaire** on the Mac App Store.

### Source Code
The source code is published at [github.com/notfutureself/glass-solitaire](https://github.com/notfutureself/glass-solitaire).

### Third-Party Assets & Credits
All bundled third-party artwork and audio assets are released under **CC0 1.0 (Public Domain)**, and the app has zero external SwiftPM dependencies. See [`CREDITS.md`](CREDITS.md) and [`Resources/CREDITS.txt`](Resources/CREDITS.txt) for complete attribution, including generous credit to **PySolFC** for solitaire rule heritage and inspiration.
