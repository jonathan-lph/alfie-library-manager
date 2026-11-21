# Media Catalogue — builder handoff

Read [architecture.md](architecture.md) and [ux-spec.md](ux-spec.md) first. This file
says what exists, what state it is in, and what is left to build.

## Repository layout

| Path | What it is |
|---|---|
| `MediaCatalogueKit/` | Swift package: domain model and all behaviour, with unit tests |
| `MediaCatalogue/` | App target sources (SwiftUI) |
| `MediaCatalogueUITests/` | XCUITest target (placeholder only) |
| `MediaCatalogue.xcodeproj/` | Hand-written project, file-system-synchronised groups, shared scheme `MediaCatalogue` |
| `Config/MediaCatalogue.entitlements` | Sandbox, user-selected read-only files, app-scoped bookmarks |
| `docs/` | Design documents |

## Current state — read this before touching anything

**1. `MediaCatalogueKit` is green but behind the design.**
`cd MediaCatalogueKit && swift test` → 69 tests pass. It has tag categories,
per-category tag uniqueness, thumbnails captured at import, file-name search, and
`SidebarItem` as `home`, `tags`, `playlists`, `tag(id)`. It does **not** yet have the
queue model, tag merge, key bindings, seek-by-interval, or `SidebarItem.queue` (WP2).
One existing rule is now wrong: `CatalogueStore.add(_:to:)` allows the same item
twice in a playlist, and the test `playlistKeepsInsertionOrderAndAllowsRepeats`
asserts it. Both must change to "skips items already present".

**2. The app target does NOT compile against the current kit.**
The views in `MediaCatalogue/` were written and verified against an earlier kit
(sidebar with Library/Tags/Playlists sections, table-only home, inspector). Known
breakages:

- `SidebarItem.all / .audio / .video / .playlist(id)` no longer exist.
- `Tag.color` is read-only (colour lives on `TagCategory`);
  `CatalogueStore.setColor(_:for:)` takes a category.
- `CatalogueStore.createTag(named:)` takes `in: TagCategory?`, not a colour.

Reusable as they are, or nearly: `PlayerBar`, `VideoSurface`, `MediaTableView` (list
mode), `PlaylistDetailView` (basis for the Queue page), `NamePromptSheet`, `TagChips`,
`AppearanceMode` and settings, the import paths in `ContentView`. `InspectorView` is
superseded by the tag panel. The hard-coded shortcuts in `AppCommands` (⌘P for
play/pause and so on) are superseded by the configurable bindings.

**3. The Xcode project has never been built.** `xcodebuild` on the authoring machine
fails to load its plug-ins until `sudo xcodebuild -runFirstLaunch` is run (needs an
admin password). So `project.pbxproj` and the scheme are unverified, and no XCUITest
has ever run. Fix that first; expect to correct the project file.

**4. What was verified on the earlier UI** (through a temporary SwiftPM harness, app
signed with the sandbox entitlements): import and seeding, table view, sidebar
multi-tag selection with Any/All, toolbar Play with real `AVPlayer` progress, the
name sheet, inspector with multi-selection, light and dark appearance. Not verified:
double-click on a table row, context menus, drag reordering, video playback,
drag-and-drop import, the file importer.

**5. `MediaCatalogueUITests/MediaCatalogueUITests.swift`** is a hierarchy-dump probe,
not a test suite. Replace it.

## Work packages

Do them in order; each ends with the listed check. Behaviour goes into the kit with
unit tests *before* the views that use it.

### WP1 — Toolchain and project
- Run `sudo xcodebuild -runFirstLaunch` (human step).
- Make `xcodebuild -scheme MediaCatalogue build` reach compilation; fix
  `project.pbxproj` as needed.
- **Done when:** `xcodebuild test` runs the kit's unit tests from the scheme.

### WP2 — Kit: queue, play-now, tag merge, key bindings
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

### WP3 — App model and sidebar (ux-spec "Sidebar")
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

### WP4 — Home grid and tag panel (ux-spec "Home", "Tag panel")
- `MediaGridView` (`LazyVGrid`): thumbnail from `MediaItem.thumbnail` or placeholder,
  thumbnail click = play now, caption click = select, ⌘/⇧-click extends, pills with
  "+N", badges for playing and queued, draggable.
- `TagPanel`: filter field, per-category wrapping toggle chips with on/off/mixed
  (applied first), ＋ per category, then metadata as a two-column label/value grid.
  Replaces `InspectorView`.
- Grid/List toolbar switch; list mode selects on click and plays on double-click.
- **Done when:** grid and list show the same items for any search and tag filter, and
  a chip toggled with three items selected changes all three.

### WP5 — Queue, Tags and Playlists pages
- Queue page: reorder, remove, jump, Save as Playlist…, Clear, empty state; accepts
  dragged tags and media. Player bar: queue button with count; accepts the same.
- Tags page: category management, multi-select pills, bulk Move / Merge / Delete,
  pills draggable.
- Playlists page: saved playlists only; Add to Queue, Rename, Delete.
- **Done when:** a queue built from two tags and one single item can be reordered,
  played through, saved, cleared, and refilled from the saved playlist.

### WP6 — Keyboard (ux-spec "Keyboard")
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

### WP7 — E2E tests (XCUITest)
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
