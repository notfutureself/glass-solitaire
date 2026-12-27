# Documentation and PageIndex

Technical documentation lives in `docs/tech/` as a PageIndex map: one index page, `docs/tech/_index.md`, links every page, and each page covers one subsystem with real file paths and symbol names. Product copy and screenshots stay in `README.md` and `docs/screenshots/`.

## Rules

- Read `docs/tech/_index.md` before editing code.
- Before every commit, review the pages the change touches and update them in the same commit when a path, symbol, or behavior changed.
- Add a new page to the table in `docs/tech/_index.md`.
- Link pages with relative Markdown links, such as `[persistence.md](persistence.md)`.
- Write repository paths in backticks from the repository root, such as `Sources/GlassSolitaireApp/AppModel.swift`.
- Keep documentation free of personal data, local paths, and credentials.
- Documentation tooling is written only in Swift or Shell, under `scripts/`.

## Agent guides

`AGENTS.md` at the repository root is the entry point for coding agents. Role guides are in `docs/tech/agents/`:

| Guide | Role |
| --- | --- |
| [agents/development.md](agents/development.md) | Implementation and feature development |
| [agents/audit-1-regression-coverage.md](agents/audit-1-regression-coverage.md) | Audit 1/4: regression test coverage and staleness |
| [agents/audit-2-ui-hig-menu-bar.md](agents/audit-2-ui-hig-menu-bar.md) | Audit 2/4: UI, HIG, and the full menu bar |
| [agents/audit-3-textual-terminology.md](agents/audit-3-textual-terminology.md) | Audit 3/4: textual and terminology consistency |
| [agents/audit-4-licensing-privacy-security.md](agents/audit-4-licensing-privacy-security.md) | Audit 4/4: licensing, credits, privacy, and security |

## Validator and search

`scripts/validate-docs.swift` is a dependency-free Swift script.

```bash
swift scripts/validate-docs.swift
swift scripts/validate-docs.swift --search solver
swift scripts/validate-docs.swift --help
```

It checks `AGENTS.md` and every Markdown file under `docs/` for:

1. Broken internal Markdown links, including `#anchor` links. Anchors follow GitHub heading slugs.
2. Broken repository path references: backticked paths that start with `Sources/`, `Tests/`, `scripts/`, `docs/`, or `Resources/`. Placeholders such as `<name>`, `…`, `*`, and `{a,b}` are skipped.
3. Markdown files under `docs/tech/` that `docs/tech/_index.md` does not link.

It exits with 0 when there are no errors and 1 otherwise.

`--search <keyword>` lists the headings in `AGENTS.md` and `docs/` whose heading, or the text under it, contains every word of the keyword, case-insensitively, with file and line. A heading match is marked `heading`; a match only in the section text is marked `text`.
