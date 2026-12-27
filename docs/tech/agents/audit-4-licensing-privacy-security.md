# Audit 4/4: Licensing, Credits, Privacy & Security Audit

Role: check third-party attribution, make sure the public repository and exports contain no personal data or secrets, review sandbox entitlements and security-sensitive code, and validate the documentation. This audit runs last, before signing and notarizing.

Read [AGENTS.md](../../../AGENTS.md), [persistence.md](../persistence.md), [diagnostics.md](../diagnostics.md), and [release-pipeline.md](../release-pipeline.md).

## Licensing and credits

1. List third-party assets, code, and libraries: decks, sounds, win sounds, icon artwork, SQLite, and solver references.
2. Check that each one is credited in `CREDITS.md`, `Resources/CREDITS.txt`, and About > Credits, in English and pt-BR, even when the license does not require credit.
3. Check that license files shipped with assets are present, such as `Resources/ClassicDeck/LICENSE.txt` and `Resources/CasinoSounds/License.txt`.
4. Check that the project license in `LICENSE` and the licensing notes in `README.md` are unchanged unless the change requires it.

## Privacy

Scan the working tree, and the commits that will be pushed, for:

- Personal names and personal email addresses.
- Local home directory paths.
- Signing identities, team identifiers, certificate hashes, API key identifiers, issuer identifiers, key files, and keychain profile names.
- Private project names or internal notes that are not meant for the public repository.

Also check exported files: the SQLite solver-deal export, diagnostics reports, and move history exports must contain no personal or device data, and diagnostics must redact home paths.

## Security

- `Resources/GlassSolitaire.entitlements` grants only what the app uses: App Sandbox, outgoing network for the update check, and user-selected files.
- SQLite access uses parameterized queries, and import validates the file before merging.
- File reads are bounded, and imported or downloaded data is validated.
- The update check opens only the expected release URL.
- No secrets are stored in the repository. Signing and notarization use environment variables.

## Documentation

Run `swift scripts/validate-docs.swift` and confirm 0 errors. Check that new or changed subsystems are documented in `docs/tech/`.

## Steps

1. Run the licensing, privacy, and security checks above.
2. Fix issues, and add tests where a fix can be tested.
3. Run targeted tests headless, then confirm the full suite still passes.
4. Commit locally if anything changed.

## Report

Return: credits checked, privacy scan result with hit count, entitlements and security findings, documentation validator output, test result, commit, and whether the release is ready for signing and notarization.
