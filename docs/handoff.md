# Alfie — builder handoff

Read [architecture.md](architecture.md) and [ux-spec.md](ux-spec.md) first, and follow
[definition-of-done.md](definition-of-done.md) for every change. This file
says what exists, what state it is in, and what is left to build.

## Repository layout

| Path | What it is |
|---|---|
| `MediaCatalogueKit/` | Swift package: domain model and all behaviour, with unit tests |
| `Alfie/` | App target sources (SwiftUI) |
| `AlfieUITests/` | XCUITest target (placeholder only) |
| `Alfie.xcodeproj/` | Hand-written project, file-system-synchronised groups, shared scheme `Alfie` |
| `Config/Alfie.entitlements` | Sandbox, user-selected read-only files, app-scoped bookmarks |
| `docs/` | Design documents |

## Current state

All seven work packages below are built. Summary of where things stand and what to know:

- **Kit:** `cd MediaCatalogueKit && swift test` runs 138 unit tests, all green. The queue, play-now,
  resume markers, tag merge and bulk move, category reordering, key bindings and seek-by-interval
  are in, each with tests.
- **Project:** `xcodebuild -scheme Alfie -destination 'platform=macOS,arch=arm64' test`
  runs the kit tests and the XCUITest suite. The kit package is referenced as a folder in the
  project (as well as a local package) so the scheme can run its test target.
- **E2E:** `AlfieUITests` covers scenarios 1–11 and 13–19 below, plus checks for each
  work package's "done when" (three-item chip toggle, queue reordering), and scenarios 20–27
  added since (Tags and Playlists panels, existing-tag offer, chip menu, list sort, Date
  Created, tag limit, video-screen keys). 30 tests in all.
- **Product decisions taken during the build** (see ux-spec "Decisions taken"): play-now with
  nothing loaded appends the item; every queue entry has a persisted resume marker and the queue a
  persisted current item.

Things that cost time and are easy to break again:

- **XCUITest launch arguments:** pass only flag-style arguments (`-ui-testing`). A `-key value` pair
  stops the window from opening under XCUITest. UI-test runs keep the view mode, appearance
  (`ui-testing` defaults suite) and key bindings (in memory) away from the user's preferences.
- **Queries:** look elements up inside `app.windows.firstMatch`; queries rooted at the app miss
  sheet contents. SwiftUI static text is reported in `value`, not `label`.
- **Sidebar section headers** are merged into one accessibility element, so the category ＋ is
  clicked by position (and offered to VoiceOver as a named action).
- **Grid ⌘/⇧-click:** SwiftUI tap gestures in the grid never receive modified clicks, so a local event
  monitor (`ModifierClickRouter` in `MediaGridView.swift`) handles them from the cards' frames.
  Opening the tag panel reflows the grid, so tests wait briefly after the first selection.
- **Dragging in tests:** use `click(forDuration:thenDragTo:)`; `press(forDuration:thenDragTo:)` does
  not start a drag session.
- **Identifiers on containers** are copied onto each child (the tag panel's `panel-metadata`
  grid reports every line with that identifier), so search inside a parent such as
  `tag-panel` instead.
- **Table column headers** report as not hittable; click them by coordinate.
- **Pop-up menu items:** query them inside the pop-up (`picker.menuItems["All"]`); the menu bar
  has hidden items with the same titles.
- **Settings in the `ui-testing` suite** persist between runs; reset each one in `AlfieApp.init`
  (appearance and the tag limit are).
- **Stopping a test run** can leave an app instance the next run cannot terminate; the first test
  then fails at launch. Quit Alfie (or rerun) before starting again.
- **Bare-key shortcuts in menus** (Space, ←, →) are shown in the item title, not as key equivalents:
  as key equivalents AppKit would fire them before text fields and the grid see the key.

## Work packages

Do them in order; each ends with the listed check. Behaviour goes into the kit with
unit tests *before* the views that use it.

### WP1 — Toolchain and project ✅
- Run `sudo xcodebuild -runFirstLaunch` (human step).
- Make `xcodebuild -scheme Alfie build` reach compilation; fix
  `project.pbxproj` as needed.
- **Done when:** `xcodebuild test` runs the kit's unit tests from the scheme.

### WP2 — Kit: queue, play-now, tag merge, key bindings ✅
- `Playlist.isQueue`; the store guarantees exactly one queue and hides it from
  `playlists()`. It cannot be renamed or deleted.
- `QueueService` (main actor), all returning what changed:
  - `enqueue(items:) -> (added, skipped)` — skips items already queued.
  - `enqueue(tag:)` — the tag's current items, title order, same dedupe.
  - `insert(_ item:, after:)`, `remove(entries:)`, `move(fromOffsets:toOffset:)`,
    `clear()`, `saveAsPlaylist(named:) -> Playlist`. There is no replace operation.
- `CatalogueStore.add(_:to:)` skips items already in the playlist (no duplicates in
  any list).
  - Publishes queue changes so the player can follow.
- `PlaybackController`: plays *the queue* instead of an arbitrary list.
  - `playNow(_ item:)` — jump if queued, else insert after current and jump.
  - `queueDidChange(ids:)` — re-sync `PlaybackQueue` keeping the current item; if the
    current item was removed, move to the following one, or stop.
  - End of queue stops playback and leaves the queue intact.
  - `seek(by seconds:)` — relative seek, clamped to the item; no-op with nothing loaded.
- `PlaybackQueue.sync(ids:)` preserving cursor, shuffle and repeat.
- `CatalogueStore.merge(_ tags:, into:)`; bulk `move(_ tags:, to:)`.
- `SidebarItem.queue` (exclusive, like the other quick links).
- `KeyBindings` (pure, `Codable`, `Sendable`):
  - `ShortcutAction` enum — the actions in ux-spec "Keyboard".
  - `KeyChord` — key plus modifiers, with a display string ("Space", "⌘→").
  - `defaults`; `action(for chord:)`; `set(_ chord:, for action:)` throwing a conflict
    error that names the other action or the reserved shortcut; `clear(action)`;
    `restoreDefaults()`.
  - Reserved chords (Esc, Delete, ⌘A, ⌘Q, ⌘W, ⌘, …) can never be assigned.
- Unit tests for each rule in architecture.md "Model rules" and each bullet above.
- **Done when:** `swift test` is green and covers: dedupe on enqueue, tag snapshot,
  play-now for queued and unqueued items, removing the playing item, save-as copies
  rather than links, queue survives a new `ModelContext`, merge keeps all media,
  no list accepts a duplicate, binding defaults, binding conflicts refused, bindings
  round-trip through `Codable`, `seek(by:)` clamps at both ends.

### WP3 — App model and sidebar (ux-spec "Sidebar") ✅
- `AppModel`: selection defaults to `[.home]`; view mode (`@AppStorage`), open
  playlist, prompts for category and `newTag(categoryID:assignTo:)`; owns
  `QueueService`.
- `SidebarView`: four quick links, Queue with count badge, accepting dragged tags
  and media; collapsible category sections with ＋; draggable tag rows; Uncategorised
  section;
  New Category button; context menus.
- Define the drag payloads once (`Transferable`): tag ID, media IDs.
- **Done when:** the app compiles again, tags can be created inside a category, and
  adding a tag to the queue changes the badge.
- Remove the Any/All toolbar switch and `AppModel.matchMode`; Home always uses
  `TagFilter(mode: .all)`. (`Mode.any` may stay in the kit; the UI does not use it.)

### WP4 — Home grid and tag panel (ux-spec "Home", "Tag panel") ✅
- `MediaGridView` (`LazyVGrid`): thumbnail from `MediaItem.thumbnail` or placeholder,
  thumbnail click = play now, caption click = select, ⌘/⇧-click extends, pills with
  "+N", badges for playing and queued, draggable.
- `TagPanel`: filter field, per-category wrapping toggle chips with on/off/mixed
  (applied first), ＋ per category, then metadata as a two-column label/value grid.
  Replaces `InspectorView`.
- Grid/List toolbar switch; list mode selects on click and plays on double-click.
- **Done when:** grid and list show the same items for any search and tag filter, and
  a chip toggled with three items selected changes all three.

### WP5 — Queue, Tags and Playlists pages ✅
- Queue page: reorder, remove, jump, Save as Playlist…, Clear, empty state; accepts
  dragged tags and media. Player bar: queue button with count; accepts the same.
- Tags page: category management, multi-select pills, bulk Move / Merge / Delete,
  pills draggable.
- Playlists page: saved playlists only; Add to Queue, Rename, Delete.
- **Done when:** a queue built from two tags and one single item can be reordered,
  played through, saved, cleared, and refilled from the saved playlist.

### WP6 — Keyboard (ux-spec "Keyboard") ✅
- `ShortcutRouter`: one local key-down monitor (`NSEvent.addLocalMonitorForEvents`).
  SwiftUI `.keyboardShortcut` alone cannot do this: bare keys such as Space must yield
  to text fields, and bindings change at run time.
  - Look the chord up in `KeyBindings`. With ⌘ or ⌃: perform it.
  - Without: perform it only if `AppModel.playerHasFocus` and an item is loaded;
    otherwise return the event untouched.
- Player focus: one focusable region covering `VideoSurface` and `PlayerBar`, with a
  visible focus ring. Set on play-now, on the play button, and on click; cleared when
  any other view becomes first responder.
- Media keys (⏯ ⏭ ⏮) through `MPRemoteCommandCenter`, independent of focus.
- Persist bindings and skip interval in `UserDefaults`.
- Menu items show the current binding for each action.
- Settings ▸ Keyboard pane: action table, shortcut recorder (Esc cancels, Delete
  clears), conflict message, skip-interval picker, Restore Defaults.
- **Done when:** Space and arrows control playback right after starting it, revert to
  normal grid behaviour after clicking a caption, and a rebound shortcut takes effect
  without relaunch.

### WP7 — E2E tests (XCUITest) ✅
- Seed in `-ui-testing` mode (in-memory store): Alpha, Bravo, Charlie (`SilentWAV`,
  30 s) and Delta (`TestVideo`). `UITEST_SCENARIO=tagged` adds category Mood with
  Chill on Alpha and Bravo, Focus on Bravo and Charlie.
- Dragging is the flakiest part of XCUITest: drive queue scenarios through
  "Add to Queue", and cover dragging once, in scenario 7.
- Scenarios, each a separate test:
  1. Home lists the four seeded items; switching Grid ↔ List keeps the count.
  2. Search by title, by file name (`.wav`), and by tag name narrows the list.
  3. Create a category, add a tag with its ＋; it appears in the sidebar and the panel.
  4. Click Alpha's caption: the tag panel opens; toggle two chips; both pills appear.
  5. ⌘-select Alpha and Charlie: a chip on only one shows mixed; clicking it tags both.
  6. Select Chill: 2 items. ⌘-click Focus as well: 1 item (Bravo). No Any/All switch
     exists.
  7. "Add to Queue" on Chill: badge 2. On Focus: badge 3 and the status reports one
     already in queue. Then Clear and repeat by dragging Chill onto Queue: badge 2.
  8. Add Delta through its context menu; Queue page lists four items in order.
  9. Click Charlie's thumbnail while Alpha plays: Charlie plays, queue still has four.
  10. Remove the playing item on the Queue page: the next one plays.
  11. Save as Playlist "Evening", Clear (badge 0), then Add to Queue from "Evening":
      four items. Adding "Evening" again adds none.
  12. Relaunch without `-ui-testing` state reset is out of scope for E2E; queue
      persistence is covered by the kit's unit tests.
  13. Delta shows a thumbnail and the video surface appears when it plays.
  14. Transport: Next advances, Pause toggles, last item ends with the queue intact.
  15. Appearance: choosing Dark then Light from the View menu does not break layout.
  16. Click Alpha's thumbnail (player takes focus): Space pauses and Space resumes;
      → moves elapsed time forward about 10 s; ← moves it back; ← near the start stops
      at 0:00 on the same item.
  17. With Alpha playing, click Bravo's caption (focus leaves the player): Space does
      not pause, and → moves the grid selection instead of seeking. Click the player
      bar: Space pauses again.
  18. With Alpha playing, click the search field and type "a b": the field contains
      "a b" and playback did not pause.
  19. In Settings ▸ Keyboard, rebind Play / Pause to K: with the player focused, K
      toggles playback and Space no longer does. Assigning K to a second action is
      refused with a conflict message. Restore Defaults brings Space back.
- Accessibility identifiers already in reusable views: `item-count`,
  `now-playing-title`, `player-play-pause`, `player-next`, `player-previous`,
  `name-field`, `name-confirm`, `sidebar-tag-<name>`, `status-message`.
  Add: `sidebar-home|queue|tags|playlists`, `queue-count`, `category-add-<name>`,
  `card-<title>`, `thumb-<title>`, `caption-<title>`, `tag-panel`,
  `panel-chip-<name>` (value: on / off / mixed), `queue-row-<title>`, `queue-save`,
  `queue-clear`, `add-all-to-queue`, `view-mode`, `player-elapsed` (exists),
  `shortcut-<action>`, `shortcut-conflict`, `restore-defaults`, `skip-interval`.
- **Done when:** all scenarios pass twice in a row from a clean build.

## Conventions

- Behaviour goes in the kit behind tests; views stay thin.
- Swift 6 language mode, main-actor UI state, no third-party dependencies.
- System colours, materials and SF Symbols only, so both appearances work unchanged.
- Never copy, move or delete the user's media files.
- Everything that can be dragged onto Queue also has "Add to Queue".
- In UI text and code, say "add" (to the queue), never "drop".
- Every shortcut goes through `KeyBindings`; no hard-coded `.keyboardShortcut` for a
  configurable action.

## Open points for the product owner

See "Open points" in [ux-spec.md](ux-spec.md): whether to include media keys and an
optional ⌘-shortcut for Play/Pause (both specified as included), and how prominent the
player's focus ring should be for audio.
