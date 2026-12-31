# Credits

## Solitaire Heritage & Inspiration

**Glass Solitaire** is an original native macOS solitaire application written from scratch in Swift, SwiftUI, and Metal 3. Its catalog of 220 solitaire games and rule heritage were inspired by **PySolFC** — we gratefully acknowledge the PySolFC community and its authors for preserving and documenting hundreds of patience games over decades:

- PySolFC: https://github.com/shlomif/PySolFC
- Homepage: https://pysolfc.sourceforge.io/

Key PySol / PySolFC authors and contributors:

- Markus Franz Xaver Johannes Oberhumer (Author of PySol) — https://www.oberhumer.com/
- T. Kirk (Author of Ultrasol)
- Skomoroh (Author of PySolFC) — https://sourceforge.net/u/skomoroh/profile/
- Brian Lenihan (macOS package maintainer) — https://sourceforge.net/u/brianl/profile/
- Shlomi Fish (PySolFC maintenance, Python 3 port, test suite) — https://www.shlomifish.org/
- lufebe16 (Kivy toolkit and Android app) — https://github.com/lufebe16
- Roderik Ploszek (fixes and enhancements) — https://github.com/Programator2
- Joe R. (many new games, continued maintenance) — https://github.com/joeraz

PySolFC games contributors:

- Mark Andrews
- Galen Brooks <galen@nine.com>
- Andrew Csillag <drew@thecsillags.com>
- Michael Foord
- Matthew Hohlfeld <hohlfeld@cs.ucsd.edu>
- Nicola Larosa
- John Stoneham <obijohn99@aol.com>
- David Svoboda <svoboda@users.sourceforge.net>

PySolFC translations:

- PySolFC on Weblate — https://hosted.weblate.org/projects/pysolfc/
- Holger Schäkel <Holger@Schaekel-row.de> (de)
- Jerzy Trzeciak <artusek@wp.pl> (pl)

No code or audio/image assets from PySolFC are bundled in Glass Solitaire.

## Playing Card Artwork

### Classic Deck (`Resources/ClassicDeck`)
- Vector playing card artwork by **Byron Knoll** (https://code.google.com/archive/p/vector-playing-cards/), released into the Public Domain (**CC0 1.0**).

### Frisco Liquid Glass Deck (`Resources/FriscoDeck`)
- Foreground face layers, court artwork, and corner rank masks for **Frisco — Classic**, **Frisco — Monochrome**, and **Frisco — Etched** are derived from **Byron Knoll's** vector playing cards (https://code.google.com/archive/p/vector-playing-cards/), released into the Public Domain (**CC0 1.0**).
- The 3D Liquid Glass bevels, real-time Metal refraction/caustics shaders, and the Frisco card back (`back.png`) are original artwork created for Glass Solitaire.

### App Icon (`Resources/AppIcon.icon`)
- The King of Hearts and Jack of Clubs layers (`king.png` and `jack.png`) use **Byron Knoll's** vector playing card artwork (https://code.google.com/archive/p/vector-playing-cards/), released into the Public Domain (**CC0 1.0**), placed on original Liquid Glass card frames.
- The Itanhaém background layer (`bg-itanhaem.png`) and the Liquid Glass treatment are original artwork created for Glass Solitaire.

## Bundled Audio (All CC0 1.0)

Every bundled sound effect is released under **CC0 1.0 (Public Domain)** and itemized in `Resources/CREDITS.txt`:

- **Deck (`Resources/DeckSounds`, 17 WAVs):** Signature Sounds — *Playing Card Sound Effects* (https://signaturesounds.org/store/p/playing-card-sound-effects-free-download-cc0-wav-sample-pack-), CC0 1.0.
- **Casino (`Resources/CasinoSounds`, 15 WAVs):** Kenney Vleugels — *Casino Audio* (https://kenney.nl/assets/casino-audio), CC0 1.0 (includes `License.txt`).
- **Victory (`Resources/VictorySounds`, 6 WAVs):**
  - *Win Jingle* by FlabbyWalls (https://opengameart.org/content/win-jingle), CC0 1.0
  - *Classic fanfare lick* by MedicineStorm (https://opengameart.org/content/classic-fanfare-lick), CC0 1.0
  - *Music Jingles* by Kenney Vleugels (https://kenney.nl/assets/music-jingles), CC0 1.0

## Graphics & Shader Techniques

The Metal shaders use published graphics techniques:

- Rounded-box signed distance function: Inigo Quilez, *"2D distance functions"* — https://iquilezles.org/articles/distfunctions2d/
- Analytical Gaussian rounded-rectangle shadows: Evan Wallace, *"Fast Rounded Rectangle Shadows"* (CC0) — https://madebyevan.com/shaders/fast-rounded-rectangle-shadows/
- Blurred rounded rectangles: Raph Levien — https://raphlinus.github.io/graphics/2020/04/21/blurred-rounded-rects.html
- Triangular-PDF dithering against gradient banding: Mikkel Gjoel and others.
- Dual Kawase blur for the frosted glass backdrop: Masaki Kawase, *"Frame Buffer Postprocessing Effects in DOUBLE-S.T.E.A.L (Wreckless)"*, GDC 2003.
- Procedural Sky and Sea Sky table background color palette references: Pantone Color Finder (11-4201 TCX Cloud Dancer, 20-0152 TPM Han Blue, 20-0171 TPM Space Cadet, 20-0185 TPM Tortuga Bay) — https://www.pantone.com/color-finder. Sea Sky is original procedural artwork; it reuses the Sky palette family and does not bundle a third-party photograph.
- Cathédrale diamonds stained-glass palette references: Pantone Color Finder (20-0058 TPM Copper Skillet, 20-0056 TPM Coralessence) — https://www.pantone.com/color-finder/20-0058-tpm and https://www.pantone.com/color-finder/20-0056-tpm.

## Solver Research References

The winnability solver in `GlassSolitaireEngine` was written from scratch in Swift. Its design was informed by published solitaire solver research:

- Charles Blake and Ian P. Gent, *"The Winnability of Klondike Solitaire and Many Other Patience Games"*, JAIR vol. 85 (2026) — Solvitaire.
- Shlomi Fish, *Freecell Solver (`fc-solve`)* and *Black Hole Solver*.
- Don Woods, *FreeCell solvers*.
- Dealbreaker (data-driven solitaire solver).
- Luc Longpré and Pierre McKenzie, *"The complexity of Solitaire"*, Theoretical Computer Science (2009).
- Guided multi-phase weighted best-first & beam search inspiration from oXyFlow.Solitaire PR #250 by beoArcha (no code copied).

## System Libraries

- Solver-deal export and import use **SQLite**, the public-domain database library included with macOS (libsqlite3). SQLite is dedicated to the public domain by its authors: https://www.sqlite.org/copyright.html

## Apple Frameworks & Documentation

Built natively with Apple Swift 6, SwiftUI, AppKit, Metal 3 (including Metal Ray Tracing), AVFoundation, and CoreGraphics, following Apple Human Interface Guidelines.
