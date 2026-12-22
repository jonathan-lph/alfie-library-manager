# Definition of Done

A change is done when everything below holds. It applies to every feature, fix and
refactor, whoever makes it.

## 1. Behaviour

- Swift 6 language mode, main-actor UI state, no third-party dependencies. Bundled
  fonts and icon files are assets, not dependencies.
- Design tokens and Lucide icons only (`Alfie/DesignSystem/`): no literal colours,
  fonts or sizes in views, and no SF Symbols in the app's own UI. Only system dialogs
  (alerts, confirmations, the name prompt, the file picker) keep the system's look.
- Never copy, move or delete the user's media files.
- Everything that can be dragged onto Queue also has "Add to Queue".
- In UI text and code, say "add" (to the queue), never "drop".
- Every shortcut goes through `KeyBindings`; no hard-coded `.keyboardShortcut` for a
  configurable action.

- Behaviour lives in `MediaCatalogueKit` with unit tests, written **before** the views that
  use it. Views and `AppModel` stay thin: they call the kit and hold UI state.
- The app builds with no new warnings:

  ```bash
  xcodebuild -project Alfie.xcodeproj -scheme Alfie -destination 'platform=macOS,arch=arm64' -derivedDataPath dd build
  ```

- User preferences (view mode, sort, settings) are left alone by UI-test runs: read and
  write them only outside `-ui-testing`, or reset them at launch in `AlfieApp.init`.
- Catalogue model changes migrate an existing store on their own: new properties are
  optional or have a default value. Any other change (a rename, a type change, a removed
  property) needs a new schema version and a migration stage (see `CatalogueSchemaV1`),
  with a test that opens a store written by the previous version.

## 2. Unit tests (`MediaCatalogueKit/Tests`)

- Every new or changed kit API has tests for the normal case and the edges that matter
  (empty, duplicate, missing file, unreachable file, repeated call).
- A bug fix comes with a test that fails without the fix.
- Style: Swift Testing (`@Suite`, `@Test`, `#expect`, `#require`), `@MainActor` suites, one
  `TestCatalogue` (in-memory store) per test. Use the fakes in `Support.swift`
  (`FakeLocator`, `FakeMetadataReader`, `NoBookmarks`, `FakeEngine`) instead of real files.
  Tests that need real AVFoundation use generated fixtures (`SilentWAV`, `TestVideo`) in
  a `TempFolder`.
- Test names say the rule: `backfillReadsUncheckedItemsOnce`, not `testBackfill2`.
- All green:

  ```bash
  swift test --package-path MediaCatalogueKit
  ```

## 3. End-to-end tests (`AlfieUITests`)

- Every user-visible behaviour, new or changed, has a scenario: a `testNN_whatItShows`
  method whose doc comment states the scenario in a sentence or two. Number new
  scenarios after the last one; a variant of an existing one gets a letter (`test13b_`).
- Tests use the seeded catalogue (`-ui-testing`: Alpha, Bravo, Charlie, Delta;
  `UITEST_SCENARIO=tagged` adds Mood: Chill, Focus). When a scenario needs data, extend
  `AppModel.seedForUITestingIfNeeded` and its doc comment rather than building it slowly
  through the UI.
- Anything a test touches has an accessibility identifier in kebab case: `area-thing`, or
  `area-thing-<title>` per item (`card-Alpha`, `panel-chip-Chill`).
- Read the pitfalls in [testing.md](testing.md) ("Things that cost time") before writing
  queries. Add any new one you hit, and add each new scenario to its list.
- While iterating, run only the new or changed tests:

  ```bash
  xcodebuild -project Alfie.xcodeproj -scheme Alfie -destination 'platform=macOS,arch=arm64' -derivedDataPath dd test -only-testing:AlfieUITests/TaggingUITests/test22_duplicateNewTagOffersTheExistingTag
  ```

- Before the change is done, the **full suite** passes (it drives the mouse and keyboard,
  so leave the Mac alone):

  ```bash
  xcodebuild -project Alfie.xcodeproj -scheme Alfie -destination 'platform=macOS,arch=arm64' -derivedDataPath dd test
  ```

- A failure is never ignored. If it looks unrelated (a leftover app instance, a timing
  blip), rerun that test on its own and say what happened. A test that fails on a rerun is
  a real failure.
- What cannot be tested automatically (performance, real macOS full screen, how something
  looks) is named in the change's summary and checked by hand.

## 4. Documentation

Updated in the same commit as the change:

- [ux-spec.md](ux-spec.md) for any user-visible behaviour (and "Decisions taken" for a
  product decision).
- [architecture.md](architecture.md) for structural changes (new types, data flow, model).
- [testing.md](testing.md) for new scenarios, seed data and pitfalls.
- [proposals/](proposals/README.md): update the status of a proposal the change works
  on, and delete the file in the commit that finishes it.
- [development.md](development.md) for new commands or setup steps, and
  [README](../README.md) and [CHANGELOG](../CHANGELOG.md) for what users should know.

## 5. Commits

- [Conventional Commits](https://www.conventionalcommits.org): `type(scope): summary`.
  - **Types:** `feat`, `fix`, `perf`, `refactor`, `test`, `docs`, `build`, `chore`.
  - **Scopes:** the area changed: `library`, `shell` (top bar, rail, panels), `queue`,
    `tags`, `player`, `settings`, `ui` (several app areas), `kit`, `app`. Omit the scope for repository-wide
    changes (`docs: …`, `build: …`).
  - **Summary:** lower case, imperative, no full stop, at most 72 characters, saying what
    changes for the user (`feat(library): remember the list sort`).
  - **Body** (optional): why, not what, wrapped at 72 characters.
- **One meaningful increment per commit:** a feature or fix together with its tests and
  doc updates. The app builds and the tests pass at every commit. Unrelated changes go in
  separate commits, even when they were made together.
- Tests for behaviour that already exists go in their own `test(kit)` or `test(ui)` commit.
- Never commit build output (`dd/`, DerivedData), local settings or secrets.

## Checklist

- [ ] Behaviour in the kit, with unit tests; the app builds with no new warnings
- [ ] E2E scenario for each user-visible change; new and changed tests pass on their own
- [ ] Full suite green (or each failure rerun and explained)
- [ ] Manual checks done for what tests cannot cover, and named in the summary
- [ ] UX spec, architecture, testing notes and README updated as needed
- [ ] Commits follow the conventions, one increment each
