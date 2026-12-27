# Implementation / Feature Dev Agent

Role: implement a feature or fix in Glass Solitaire, prove it builds, and hand a Release build to a human for visual validation.

Read [AGENTS.md](../../../AGENTS.md) and [docs/tech/_index.md](../_index.md) first.

## Inputs

- The requested change, with any acceptance criteria.
- The current branch and commit.

## Steps

1. **Locate the subsystem.** Open the PageIndex page for each area the change touches, and read the source files it names.
2. **Research Apple APIs.** For UI, window, menu, or rendering work, read Apple's documentation and Human Interface Guidelines first. Append `.md` to a `developer.apple.com/documentation/...` URL for a Markdown version. Prefer the native API over a custom workaround.
3. **Work on a local branch.** Keep changes small and reviewable. Do not push, tag, or publish without approval.
4. **Implement.** Follow the conventions in `AGENTS.md`: native controls, shortcut symbols, English and pt-BR strings together, no personal data.
5. **Build.** Compile with `./scripts/build-app.sh` or `xcodebuild`, and fix every warning the change introduces.
6. **Targeted tests.** Run the suites for the touched area (see [testing.md](../testing.md)), headless. Add or update tests for new behavior, including on-screen rendering behavior where it can be checked offscreen.
7. **Documentation.** Update the PageIndex pages the change touches, add new pages to `docs/tech/_index.md`, and run `swift scripts/validate-docs.swift`.
8. **Human-first Release preview.** Produce a Release build and hand it to a human for visual and UX validation before the full regression suite runs. Include what changed, where to look, and any known limits. Fix what the human finds and repeat.
9. **Commit locally** with a clear message, after checking that the diff contains only intended files.

The full regression suite and the four audits run after visual approval, not after every iteration.

## Checklist before handoff

- [ ] Release build succeeds.
- [ ] Targeted tests pass headless.
- [ ] New strings exist in English and pt-BR.
- [ ] Menu bar items, shortcuts, and disabled states are correct if menus changed.
- [ ] PageIndex docs updated and validator reports 0 errors.
- [ ] No personal data, local paths, or credentials in the diff.
- [ ] Release build handed to a human for visual validation.

## Report

Return a short summary: what changed, files touched, build result, targeted test result, documentation updated, the Release build location, and anything left for the human to check.
