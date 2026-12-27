# Release pipeline

## App build

`scripts/build-app.sh` builds the Release app with `xcodebuild`, scheme `GlassSolitaire`, arm64, signing disabled during the compile. It then signs explicitly.

- If `CODESIGN_IDENTITY` is unset or `-`, the app is signed ad hoc.
- If `CODESIGN_IDENTITY` is a Developer ID Application identity, the app and nested code are signed with the Hardened Runtime (`--options runtime`) and a secure timestamp.
- Sandbox entitlements come from `Resources/GlassSolitaire.entitlements`.
- If `NOTARY_KEYCHAIN_PROFILE` is also set, the script submits with `notarytool`, waits, and staples the ticket. The profile name is an environment value, never stored in the repo.

## DMG

`scripts/build-dmg.sh` builds the disk image with the app beside an Applications shortcut. It can sign the image with `CODESIGN_IDENTITY` and notarize it with `NOTARY_PROFILE` or `NOTARY_KEYCHAIN_PROFILE`.

### Volume icon

Since v1.1.2 the mounted volume uses a custom icon: the app icon on a light disk-image shape with a green `.dmg` badge at the bottom.

- `scripts/make-dmg-volume-icon.swift` draws the 1024 px master with Core Graphics and Core Text from the app icon PNG, scales it to 16, 32, 64, 128, 256, 512, and 1024 px, and packs `.icns` with `iconutil`. Usage: `make-dmg-volume-icon <app-icon.png> <output.icns> [preview-directory]`.
- `scripts/build-dmg.sh` sets `DEVELOPER_DIR` to `/Applications/Xcode.app/Contents/Developer` when it is unset. After the Finder layout (Finder deletes `.VolumeIcon.icns` if it is written earlier), it extracts the largest PNG from the bundled `AppIcon.icns` with `iconutil`, compiles and runs the generator, and writes `/Volumes/<volume>/.VolumeIcon.icns`.
- It sets the custom-icon bit with `xcrun SetFile -a C` on the mounted volume root, and marks the icon file invisible with `SetFile -a V`. Without `SetFile`, `NSWorkspace.setIcon` is the fallback.
- It then reads `com.apple.FinderInfo` with `xattr -px` and checks `kHasCustomIcon` (`0x0400`) in the Finder flags. If the bit is missing, the build fails.
- The image is detached and converted to compressed UDZO.

To check a finished `.dmg`, attach it read-only with `-nobrowse -mountpoint <dir>`, confirm `<dir>/.VolumeIcon.icns` exists, read `xattr -px com.apple.FinderInfo <dir>`, then detach.

## Update check (DMG only)

`Sources/GlassSolitaireEngine/Persistence/ReleaseUpdate.swift` holds the pure rules: `ReleaseVersion` (parses `v1.2.3` or `1.2.3`), `ReleaseUpdatePolicy.evaluate`, and `AppDistribution`. `Sources/GlassSolitaireApp/ReleaseUpdateChecker.swift` does the request and the UI.

- On launch, `applicationDidFinishLaunching` starts a background `GET` to `https://api.github.com/repos/notfutureself/glass-solitaire/releases/latest` with `Accept: application/vnd.github+json` and `User-Agent: GlassSolitaire/<version>`. Automatic failures are silent. The check is skipped inside the test host unless a test injects a fetcher.
- Drafts, pre-releases, and tags with a pre-release suffix are ignored. A notice appears only when the remote version is newer than `CFBundleShortVersionString`, automatic checks are on, and the version is not `skippedUpdateVersion`.
- The notice is a non-modal banner at the top of the game window with **Download** / **Baixar** (opens the release page, only if it is an `https://github.com/notfutureself/glass-solitaire/` URL), **Skip This Version** / **Ignorar esta versão**, and **Later** / **Depois**.
- **Check for Updates…** / **Verificar atualizações…** is in the Glass Solitaire application menu (`CommandGroup(after: .appInfo)`). It ignores the automatic toggle and the skipped version, and reports an available update, up to date, or could not reach GitHub. The result is a compact centered sheet (app icon, title, message, and Done, or Download and Later), not a left-aligned alert.
- Settings > Appearance has an **Updates** section with **Check for updates automatically**, on by default.
- DMG-only guard: `AppDistribution.detect` returns `.macAppStore` when the app is compiled with `APP_STORE`, when Info.plist has `GlassSolitaireDistribution` = `mac-app-store`, or when `Contents/_MASReceipt/receipt` exists. Store builds skip every check and omit the menu item and the Settings section. In addition, `ReleaseUpdateChecker.liveFetch` is compiled out under `APP_STORE` (it throws `URLError.unsupportedURL` without opening a session), so the `Release-MAS` binary contains no `URLSession` reference. The direct-download `Release` configuration sets `GlassSolitaireDistribution` to `direct-download`.

## Mac App Store build (v2.0)

- Configuration `Release-MAS` is a copy of `Release`. The app target adds `SWIFT_ACTIVE_COMPILATION_CONDITIONS = "APP_STORE $(inherited)"`, signs with `Resources/GlassSolitaire-MAS.entitlements`, and sets `GLASS_SOLITAIRE_DISTRIBUTION = mac-app-store`. `Resources/Info.plist` writes that build setting into `GlassSolitaireDistribution`.
- `Resources/GlassSolitaire-MAS.entitlements` enables the App Sandbox and user-selected file read/write. It does not include `com.apple.security.network.client`.
- Shared `Info.plist`: `LSApplicationCategoryType` is `public.app-category.card-games`, and `ITSAppUsesNonExemptEncryption` is false. Version 2.0.0, build 7.
- `Resources/PrivacyInfo.xcprivacy` is an app resource: no tracking, no collected data, UserDefaults reason `CA92.1`, file timestamp reasons `C617.1` (files inside the app container) and `3B52.1` (files the player picks, such as a background image or a solver-deal import).
- Shared scheme `GlassSolitaire-MAS` launches, profiles, and archives `Release-MAS`, and its launch action uses `Resources/GlassSolitaire.storekit` (three consumable tips, English and pt-BR). Its test action uses `Debug`, because Release configurations are built without `-enable-testing`.
- `scripts/build-mas.sh`, with an optional output directory argument, archives `Release-MAS` and exports a signed `.pkg` with method `app-store-connect`. Signing comes from the environment: `DEVELOPMENT_TEAM`, `APP_SIGNING_IDENTITY` (default `Apple Distribution`), and `INSTALLER_SIGNING_IDENTITY` (default `3rd Party Mac Developer Installer`). Without `DEVELOPMENT_TEAM` it builds an ad-hoc Release-MAS preview app and does not export a package. The default output directory is `build-mas/`, which Git ignores.
- The privacy policy is `PRIVACY.md` at the repository root, in English with a Portuguese summary.

## Tip Jar (gated and off by default)

The StoreKit 2 Tip Jar is implemented but disabled for the free v2.0 release, in both the direct-download and the Mac App Store editions. It is compiled only when `GLASS_SOLITAIRE_TIP_JAR` is defined in `SWIFT_ACTIVE_COMPILATION_CONDITIONS`, and no build configuration defines it.

- Gated code: `TipJarStore.swift` and `TipJarView.swift` (`#if GLASS_SOLITAIRE_TIP_JAR`), the **Support** / **Apoiar** tab and the tips sentence in the Privacy tab of `AboutView.swift`, and the `TipJarStore.shared.startTransactionListener()` call at launch in `GlassSolitaireApp.swift`.
- Without the flag, `Release` and `Release-MAS` show three About tabs, **Credits | Privacy | Algorithms** / **Créditos | Privacidade | Algoritmos**, make no StoreKit product request, start no transaction listener, and do not link StoreKit. The Mac App Store flag `APP_STORE` still controls only the distribution checks (no GitHub update check, Mac App Store What's New highlights).
- `TipJarProducts.privacyPolicyURL` stays outside the flag, because the Privacy tab links to it in every build.
- `Resources/GlassSolitaire.storekit` and `TipJarTests.swift` stay in the repository. `V20Audit1TipJarStoreTests` is compiled only with `GLASS_SOLITAIRE_TIP_JAR`.
- To turn the Tip Jar on later, add `GLASS_SOLITAIRE_TIP_JAR` to the `Release-MAS` configuration of the app and test targets, and update the What's New privacy highlight and `PRIVACY.md`, which currently say the app is free with no in-app purchases. In-app purchases on the Mac App Store require the Paid Apps agreement.
- The sandbox allows outgoing connections through `com.apple.security.network.client` in `Resources/GlassSolitaire.entitlements`, used only by this check.

## Pre-release audits

The full regression suite is slow, and visual bugs often do not show up in it. Give a Release build for a human visual and UX check first. After that build is visually approved, run the full headless regression suite, then four focused audits, one after another, before signing and notarizing the release that goes out:

1. [Regression Test Coverage & Staleness Audit](agents/audit-1-regression-coverage.md): compare current features, including on-screen rendering, with the regression tests, and fix stale tests.
2. [UI / HIG & Full macOS Universal Menu Bar Audit](agents/audit-2-ui-hig-menu-bar.md): windows, sidebars, Settings, Help, About, accessibility, and every menu, submenu, shortcut, disabled state, and label.
3. [Textual & Terminology Consistency Audit (EN + pt-BR)](agents/audit-3-textual-terminology.md): catalog parity, terminology, capitalization, Help, menus, and App Intents.
4. [Licensing, Credits, Privacy & Security Audit](agents/audit-4-licensing-privacy-security.md): third-party attribution, personal data and secrets scan, sandbox entitlements, and documentation validation.

Automated tests stay headless or offscreen unless a check needs the real screen. The recommended workflow is also in [AGENTS.md](../../AGENTS.md), and the implementation guide is [agents/development.md](agents/development.md).

## Git

Release branches are local until a push is approved. Existing tags are not moved. Commits use the contributor's Git identity (preferring a GitHub noreply email for public history).
