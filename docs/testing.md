# Alfie — testing notes

How the end-to-end tests are set up, the scenarios they cover, and the XCUITest
pitfalls that cost time. The rules every change follows (what to test, the commands,
when to run the full suite) are in [definition-of-done.md](definition-of-done.md); the
test strategy is in [architecture.md](architecture.md#testing-strategy).

## Seeded catalogue

With `-ui-testing` the app uses an in-memory store and its own defaults suite, and
`AppModel.seedForUITestingIfNeeded` imports generated media through the real import
pipeline:

- Alpha, Bravo, Charlie: `SilentWAV`, 30 s.
- Delta: `TestVideo`, 30 s, with an embedded creation date of 17 May 2020.
- `UITEST_SCENARIO=tagged` adds category Mood with Chill on Alpha and Bravo, and Focus
  on Bravo and Charlie.

For checking performance by hand, `UITEST_SCENARIO=large` replaces the media above with
`SampleCatalogue`: 150 videos with thumbnails but no files, each with 3–5 tags from
Genre, Actor and Mood. Set `UITEST_ITEM_COUNT` for another size (the UX spec's target
is 1,000). No automated test uses it.

When a scenario needs more data, extend the seed and its doc comment rather than
building the data through the UI.

## Scenarios

Each is a `testNN_whatItShows` method whose doc comment states it, in the class for its
area: `HomeUITests`, `TaggingUITests`, `QueueUITests` or `PlayerUITests`. All of them
inherit launching and the query helpers from `AlfieUITestCase`. Number new scenarios
after the last one, whichever class they go in; a variant of an existing one gets a
letter. Wait on a condition (`waitFor`, `waitUntil`, `waitUntilStill`) rather than a
fixed sleep. To check that something did *not* happen, use `expectNoChange`.

1. Home lists the four seeded items; switching Grid ↔ List keeps the count.
2. Search by title, by file name (`.wav`), and by tag name narrows the list.
3. Create a category, add a tag with its ＋; it appears in the sidebar and the panel.
4. Click Alpha's caption: the tag panel opens; toggle two chips; both pills appear.
5. ⌘-select Alpha and Charlie: a chip on only one shows mixed; clicking it tags both.
   5b. A chip toggled with three items selected changes all three.
6. Select Chill: 2 items. ⌘-click Focus as well: 1 item (Bravo). No Any/All switch
   exists.
7. "Add to Queue" on Chill: badge 2. On Focus: badge 3 and the status reports one
   already in queue. 7b. Clear, then drag Chill onto Queue: badge 2.
8. Add Delta through its context menu; Queue page lists four items in order.
   8b. The queue can be reordered by dragging on the Queue page.
9. Click Charlie's thumbnail while Alpha plays: Charlie plays, queue still has four.
10. Remove the playing item on the Queue page: the next one plays.
11. Save as Playlist "Evening", Clear (badge 0), then Add to Queue from "Evening":
    four items. Adding "Evening" again adds none.
12. Not an E2E test: queue persistence across relaunch is covered by the kit's unit
    tests.
13. Delta shows a thumbnail and the video surface appears when it plays.
    13b. Clicking a thumbnail selects the card and opens the tag panel without playing.
14. Transport: Next advances, Pause toggles, last item ends with the queue intact.
15. Retired: the app is dark only and has no appearance setting.
16. Click Alpha's thumbnail (player takes focus): Space pauses and resumes; → moves
    elapsed time forward about 10 s; ← moves it back; ← near the start stops at 0:00.
17. With Alpha playing, click Bravo's caption (focus leaves the player): Space does not
    pause, and → moves the grid selection. Click the player bar: Space pauses again.
18. With Alpha playing, type "a b" in search: the field contains "a b" and playback did
    not pause.
19. In Settings ▸ Keyboard, rebind Play / Pause to K: K toggles playback and Space no
    longer does. Assigning K to a second action is refused with a conflict message.
    Restore Defaults brings Space back.
20. Tags page: open Mood, add "Calm" (it appears in the sidebar), then trash it.
    Closing the panel leaves the cards.
21. Playlists page: a saved playlist opens its items in the side panel; trash removes
    one.
22. Creating a tag whose name exists in the category offers the existing tag;
    accepting tags the selection with it and adds no second tag.
23. Right-clicking a chip in the tag panel renames the tag everywhere, then deletes it.
24. The list's sort survives leaving Home.
25. Delta's embedded creation date shows in the list's Date Created column and the tag
    panel; the audio items leave it empty.
26. Home shows three tag chips then "+N"; Settings ▸ General changes the limit.
27. In the video screen the keys stay with the player wherever the user clicks.

Dragging is the flakiest part of XCUITest: drive queue scenarios through "Add to
Queue", and cover dragging only where dragging is the behaviour (7b, 8b).

## Component identifiers

The redesigned components set their identifiers from a key (usually the item's title)
so tests can reach every part:

| Component | Identifiers |
|---|---|
| `MediaCard` | `card-<key>`, `card-play-<key>`, `card-queue-<key>`, `card-more-<key>`, `card-subtitle-<key>` |
| `MediaListRow` | `row-<key>`, `row-play-<key>`, `row-queue-<key>`, `row-more-<key>`, `row-subtitle-<key>` |
| `QueueRow` | `queue-row-<key>`, `queue-play-<key>`, `queue-next-<key>`, `queue-remove-<key>` |
| `TagRow` | `tag-row-<key>`, `tag-row-queue-<key>`, `tag-row-more-<key>` |
| `TagChip` | `<prefix>-<name>`, `<prefix>-remove-<name>` (prefix `chip` by default) |
| `TagSubtitle` | `<id>-<tag name>` per link, `<id>-more` for "+N" |
| `SuggestionRow` | `suggestion-<key>` |
| Menus | `menu-panel`, and `menu-item-<title>` per row (each row is a button) |
| Others | `page-back`, `page-title`, `column-header`, `player-progress`, `player-volume`, `toast`, `toast-message`, `toast-action`, `empty-state`, `empty-action` |

Hover-only buttons (Play and Add to queue on a card, a row's actions) exist only while
the pointer is over the item: hover first. A custom menu is its own window; query its
rows from `app` (`app.buttons["menu-item-Add to queue"]`), not from the card.

## Things that cost time

These are easy to break again. Add any new one you hit.

- **Launch arguments:** pass only flag-style arguments (`-ui-testing`). A `-key value`
  pair stops the window from opening under XCUITest. Pass data through the environment
  (`UITEST_SCENARIO`).
- **Queries:** look elements up inside `app.windows.firstMatch`; queries rooted at the
  app miss sheet contents. SwiftUI static text is reported in `value`, not `label`.
- **Sidebar section headers** are merged into one accessibility element, so the
  category ＋ is clicked by position (and offered to VoiceOver as a named action).
- **Grid ⌘/⇧-click:** SwiftUI tap gestures in the grid never receive modified clicks,
  so a local event monitor (`ModifierClickRouter` in `MediaGridView.swift`) handles
  them from the cards' frames. Opening the tag panel reflows the grid, so tests wait
  briefly after the first selection.
- **Dragging:** use `click(forDuration:thenDragTo:)`; `press(forDuration:thenDragTo:)`
  does not start a drag session.
- **Identifiers on containers** are copied onto each child (the tag panel's
  `panel-metadata` grid reports every line with that identifier), so search inside a
  parent such as `tag-panel` instead.
- **Table column headers** report as not hittable; click them by coordinate.
- **Pop-up menu items:** query them inside the pop-up (`picker.menuItems["All"]`); the
  menu bar has hidden items with the same titles.
- **Settings in the `ui-testing` suite** persist between runs; reset each one in
  `AlfieApp.init` (the tag limit is; so is the hidden appearance key).
- **Stopping a test run** can leave an app instance the next run cannot terminate; the
  first test then fails at launch. Quit Alfie (or rerun) before starting again.
- **Bare-key shortcuts in menus** (Space, ←, →) are shown in the item title, not as key
  equivalents: as key equivalents AppKit would fire them before text fields and the
  grid see the key.
