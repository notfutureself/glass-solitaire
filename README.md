# Glass Solitaire

**Glass Solitaire** is a native macOS solitaire application built from scratch in **Swift 6**, **SwiftUI**, and **Metal 3** for Apple Silicon, featuring **220 solitaire games**, real-time **Liquid Glass** cards, optional hardware **Metal Ray Tracing**, **Siri, Shortcuts & Spotlight** integration, an on-device **winnability solver**, and full **English** and **Brazilian Portuguese (`pt-BR`)** localization.

<p align="center">
  <img src="docs/screenshots/glass-solitaire-itanhaem.png" alt="Glass Solitaire default look playing Klondike with the prismatic Frisco Liquid Glass deck and Fog City internal light on the Itanhaém metallic table" width="840" />
</p>
<p align="center">
  <em>Official default look (Ray Tracing off): Klondike with prismatic Frisco — Classic Liquid Glass cards (Fog City internal light) on the Itanhaém coastal-sunset metallic table and native Liquid Glass sidebar.</em>
</p>

<p align="center">
  <img src="docs/screenshots/glass-solitaire-klondike.png" alt="Glass Solitaire playing Klondike with the prismatic Frisco Liquid Glass deck and Golden Gate internal light on the Lawn metallic table" width="840" />
</p>
<p align="center">
  <em>Klondike with the prismatic Frisco — Classic Liquid Glass deck (Golden Gate internal light) on the Lawn metallic table.</em>
</p>

<p align="center">
  <img src="docs/screenshots/glass-solitaire-obsidian.png" alt="Glass Solitaire full-width table view with Frisco Liquid Glass cards, The Bay internal light, and the optional Pro FPS HUD on the Obsidian metallic table" width="840" />
</p>
<p align="center">
  <em>Full-width table view with The Bay internal light on the Obsidian brushed-titanium metallic table and the optional Pro FPS HUD (<code>⌥⌘F</code>) showing live frame-rate readings.</em>
</p>

> **Localization & App Store Note:** The application name is **Glass Solitaire** in both English and Brazilian Portuguese. For Brazilian Portuguese Mac App Store discovery, the App Store subtitle and keywords include *paciência*.

---

## Download

Download the latest Developer ID–signed and Apple-notarized `.dmg` installer for Apple Silicon Macs from [**GitHub Releases**](https://github.com/notfutureself/glass-solitaire/releases/latest):

1. Download `Glass-Solitaire-2.1.4.dmg`.
2. Open the disk image and drag **Glass Solitaire.app** into **Applications**.
3. Launch **Glass Solitaire** from Applications.

---

## Highlights

- **220 Solitaire Games:** `173` tableau variants (Klondike, Spider, FreeCell, Yukon, Forty Thieves, Canfield, Terrace, Montana, Calculation, and more) plus `47` specialty games (Golf, TriPeaks, Pyramid, Aces Up, Accordion, Clock, Pairing, and more), all with deterministic numbered deals.
- **Frisco Liquid Glass Deck (Default):**
  - **Frisco — Classic** / *Frisco — Clássico*
  - **Frisco — Monochrome** / *Frisco — Monocromático*
  - **Frisco — Etched** / *Frisco — Gravado*
  - Real-time frosted glass refraction (Dual Kawase blur), prismatic thick-stack lighting, corner indices, and configurable **Internal Light** presets:
    - **Golden Gate** (`#F5DF4D`)
    - **The Bay** (`#87CED2`)
    - **Fog City** (`#F0EEE9`, default)
    - **Custom** / *Personalizada* (`ColorPicker` + `#HEX` code)
  - Optional **Ray Tracing (Metal)** for real-time glass reflections, caustics, and soft inter-card shadows. It is off by default, available on GPUs that support Metal ray tracing, and paced at a steady 30 fps when on.
- **Siri, App Shortcuts & Spotlight:** Open any of the 220 games directly from Spotlight or the Shortcuts app in English and Brazilian Portuguese (including natural aliases such as *“Russian Solitaire”* / *“Paciência Russa”*), and play moves by voice with Siri or the Shortcuts app.
- **Pro FPS HUD (`⌥⌘F`):** Optional, off-by-default Liquid Glass telemetry pill showing real presented frame rate, GPU frame time in milliseconds, an `RT` badge when Metal Ray Tracing is active, and `Idle` / *Em repouso* when the table is at rest.
- **Cathédrale Deck (v2.1):** 100% procedural Gothic stained-glass deck (52 faces + symmetric 12-petal Rose Window back) with a square stained-glass silhouette, translucent front and back outer stained-glass border reacting in real time to Internal Light (Classic and Ray Tracing), and *Fog City* + *Universe* as its signature default pairing.
- **Classic Deck:** Vector playing cards by Byron Knoll (CC0 1.0 Public Domain). The Frisco decks' faces, court artwork, corner rank masks, and Liquid Glass app icon card layers are derived from the same CC0 artwork.
- **Custom Table Backgrounds:** Procedural metallic table collections (*Lawn*, *Resonance*, *Waves*, *Forbidden Fruit*, *Obsidian*, *Itanhaém*, *Universe*; *Itanhaém* is the default), the procedural *Sky* (*Céu*) and *Sea Sky* (*Mar e céu*) backgrounds, table tiles, or choose any **HEIC** or **JPEG** photo from your Mac.
- **CC0 Sound Engine:** Bundled *Deck* and *Casino* card sound packs, per-event customization, victory fanfares, and reversed-undo audio.
- **On-Device Winnability Solver & Hints:** Deterministic deals, cycling hints (`H`), move history with JSON export, and background solvability checks (`⌥⌘C`).
- **Apple Native Experience:** 0% idle GPU usage (renders on demand, paced at a steady 30 fps with Ray Tracing on and 60 fps with Ray Tracing off), polished Liquid Glass app icon, a Liquid Glass window with no top bar (traffic lights and sidebar placed as in Finder), a round blue sidebar button beside the 44 pt status pill at the bottom left, full Apple HIG keyboard shortcut symbols (`⌘ ⇧ ⌥ ⌃ ␣`), and VoiceOver accessibility.

---

## What's New in 2.1.4

- **Sea Sky background:** A new table background, **Sea Sky**, shows an open sky over a glass-still sea that reflects the clouds, with no land. **Sky** stays in the picker. The default table remains Itanhaém.
- **Automatic solver on every game:** Timed Automatic is available for all 220 games. It stays off until you turn it on.
- **Keep Mining:** When a check stops at a limit of positions, time, or memory, **Keep Mining** searches the same position longer. The solver never guesses.

### Novidades da 2.1.4

- **Fundo Mar e céu:** Um novo fundo de mesa, **Mar e céu**, mostra um céu aberto sobre um mar parado que reflete as nuvens, sem terra. O **Céu** continua no seletor. A mesa padrão continua Itanhaém.
- **Solucionador automático em todos os jogos:** O Automático com tempo está disponível nos 220 jogos. Ele fica desligado até você ligá-lo.
- **Deixar minerando:** Quando uma verificação para num limite de posições, tempo ou memória, **Deixar minerando** busca a mesma posição por mais tempo. O solucionador nunca chuta.

---

## Requirements

- **macOS** on Apple Silicon (Xcode with Swift 6.0+ toolchain to build from source)

## Building & Testing

Run the full test suite via Xcode:

```bash
xcodebuild -project GlassSolitaire.xcodeproj -scheme GlassSolitaire test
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
./scripts/build-dmg.sh "Glass Solitaire.app" "Glass-Solitaire-2.1.4.dmg"
```

### Profile & Data

**Glass Solitaire 2.1.4** direct `.dmg` builds are signed with Developer ID, run with **Apple Hardened Runtime** and **macOS App Sandbox** (`io.glasssolitaire.mac`), and store their player profile under `io.glasssolitaire.mac` in Application Support. Backward-compatible JSON profile decoding is preserved if an existing profile is copied into the app's Application Support folder, and you can reset your profile, saved games, and preferences at any time via **Erase Local Data…** (*Apagar dados locais…*) on the **Data** tab of Settings (`⌘,`).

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
