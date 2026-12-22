# Definition of Done

Every feature, fix and refactor meets this.

## Code

- Behaviour lives in `MediaCatalogueKit`, with unit tests written first. Views and
  `AppModel` stay thin.
- No third-party dependencies, and no new warnings.
- The user's media files are never copied, moved, changed or deleted.
- Views use the design tokens and Lucide icons (`Alfie/DesignSystem/`): no literal
  colours, fonts or sizes, and no SF Symbols.
- Configurable shortcuts go through `KeyBindings`, never a hard-coded `.keyboardShortcut`.
- Anything that can be dragged onto the queue can also be added without dragging.
- UI text says "add" to the queue, never "drop".
- UI-test runs never read or write the user's preferences or catalogue.
- An existing catalogue still opens: see [Catalogue data](architecture/data.md).

## Tests

- Kit changes cover the normal case and the edges: empty, duplicate, missing file,
  repeated call.
- A bug fix comes with a test that fails without it.
- A change the user can see has an end-to-end test. How: [Testing](development/testing.md).
- The full UI suite passes before the change is done.
- A failure is never ignored. Rerun that test alone; if it fails again, it is real.
- Whatever tests can't cover (performance, looks, real full screen) is checked by hand and
  named in the summary.

## Docs

Updated in the same commit, following [Writing here](README.md#writing-here). What users
should know goes in the [README](../README.md) and [CHANGELOG](../CHANGELOG.md).

## Commits

- [Conventional Commits](https://www.conventionalcommits.org): `type(scope): summary`,
  lower case, imperative, at most 72 characters, saying what changes for the user.
- Types: `feat`, `fix`, `perf`, `refactor`, `test`, `docs`, `build`, `chore`.
- Scopes: `library`, `shell`, `queue`, `tags`, `player`, `settings`, `ui`, `kit`, `app`;
  none for repository-wide changes.
- The summary line only: no body and no co-author or other trailers.
- One increment per commit, with its tests and docs. Every commit builds and passes.
- Never commit build output, local settings or secrets.
