# Audit 1/4: Regression Test Coverage & Staleness Audit

Role: compare the app's current features with the regression test suite, add missing coverage, fix stale tests, and run the full headless suite. This audit runs first, after development finishes and the human visual check approves the Release build.

Read [AGENTS.md](../../../AGENTS.md), [docs/tech/_index.md](../_index.md), and [testing.md](../testing.md).

## Steps

1. **List current features.** Use the PageIndex pages, release notes, What's New (`WhatsNewView.swift`), and `git log` since the previous release.
2. **Map coverage.** For each feature, find the tests that cover it. Record features with no test, and features covered only at the logic level when the behavior is visual.
3. **Check rendering paths.** Include on-screen UI and rendering behavior: layout, z order, chrome, shaders, animations, indicators, sheets, and the menu bar. Prefer offscreen renders and headless window checks.
4. **Find stale tests.** Look for tests that expect old labels, old defaults, old file formats, old symbols, or removed behavior.
5. **Add and fix tests.** Add focused tests for uncovered features. Update stale tests to the current behavior, without weakening what they check.
6. **Run the full headless suite** and fix failures caused by the change or by stale expectations.
7. **Documentation.** Update `docs/tech/` if coverage or behavior notes changed, and run `swift scripts/validate-docs.swift`.
8. **Commit locally** if tests or docs changed.

## Checklist

- [ ] Every feature added or changed since the last release has a regression test, or a written reason why it cannot be tested automatically.
- [ ] Visual and rendering behavior has offscreen or headless coverage where possible.
- [ ] No stale tests remain.
- [ ] Full suite passes headless, with counts for engine and app tests.
- [ ] Tests do not write into the real Application Support folder or leave capture files in the repository.

## Report

Return: features reviewed, coverage gaps found, tests added or updated, stale tests fixed, full suite result with counts, commit, and anything the next audit should know. Then hand off to [Audit 2/4](audit-2-ui-hig-menu-bar.md).
