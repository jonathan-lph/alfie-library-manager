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
- `UITEST_SCENARIO=broken` adds Broken, a video that cannot be opened, linked directly
  because import refuses such files.
- `UITEST_STORE=new` keeps the catalogue on disk instead, and `UITEST_STORE=keep` opens
  the one the last launch left: `launch(scenario:store:)`, for what must survive quitting.
- `UITEST_SCENARIO=empty` seeds nothing, for the empty states (`launchEmpty()`).

For checking performance by hand, `UITEST_SCENARIO=large` replaces the media above with
`SampleCatalogue`: 150 videos with thumbnails but no files, each with 3–5 tags from
Genre, Actor and Mood. Set `UITEST_ITEM_COUNT` for another size (the UX spec's target
is 1,000). Set `UITEST_TAG_COUNTS` to a comma-separated list of sizes, such as `400,100`,
for generated categories of those sizes (Actor, Keyword, Place, Studio) in place of the
three above. No automated test uses it.

`UITEST_QUEUE=all` starts with every item queued in title order, for looking at the Queue
panel by hand (the background computer-use tools cannot hover, so cannot add to the
queue). No automated test uses it.

When a scenario needs more data, extend the seed and its doc comment rather than
building the data through the UI.

## Scenarios

Each is a `testNN_whatItShows` method whose doc comment states it, in the class for its
area: `LibraryUITests`, `NavigationUITests`, `TaggingUITests`, `QueueUITests` or
`PlayerUITests`. All of them
inherit launching and the query helpers from `AlfieUITestCase`. Number new scenarios
after the last one, whichever class they go in; a variant of an existing one gets a
letter. Wait on a condition (`waitFor`, `waitUntil`, `waitUntilStill`) rather than a
fixed sleep. To check that something did *not* happen, use `expectNoChange`.

1. The Library lists the four seeded items; the header's switch goes Grid ↔ List and
   keeps the count.
2. Typing "fo" suggests the Focus tag and the files Bravo and Charlie, and the Library
   keeps all four items. The tag opens its tag page; choosing Charlie with ↓ and Return
   shows the Library with Charlie selected and its details open; Return with nothing
   highlighted does nothing; no match says so; Esc closes the dropdown; ⌘F focuses the
   field.
3. Create the first category with the empty Tags page's Create Category button and add Jazz and Blues
   with its tag-plus field (the field stays for the next name; "jazz" is refused with a
   message); the details panel's field for that category suggests Jazz.
4. Select Delta: add Chill and Focus from Mood's field (Return picks the first row);
   both chips and the card's subtitle show them.
5. ⌘-select Alpha and Charlie: Chill, on only Alpha, is an outlined chip ("on some
   selected items"); clicking it tags both. 5b. The same with three items, then the
   chip's × removes the tag from all three.
6. Retired with multi-tag narrowing.
7. "Add to Queue" on Chill (Tags page): the queue holds 2. On Focus: 3, and the toast
   reports one already in queue, then hides itself. 7b. Clear, then drag Chill onto the player bar: 2.
8. Add Delta through its context menu; the Queue panel lists four items in order.
   8b. The queue can be reordered by dragging in the Queue panel.
9. Play Charlie while Alpha plays: Charlie plays, queue still has four. Playing the
   audio leaves the Library showing and opens no panel.
10. Remove the playing item with its row's right-click menu in the Queue panel: the next
    one, Delta, plays, and moving on to a video does not open the playing screen.
11. Retired with the playlist UI.
12. Not an E2E test: queue persistence across relaunch is covered by the kit's unit
    tests.
13. Delta shows a thumbnail and no video in the Library. Playing it opens the playing
    screen (rail and top bar still there, Library lit, no Queue panel, the page hidden);
    the bar's button goes full screen and Esc comes back, still playing; the rail leaves
    and pauses the video.
    13b. Clicking a thumbnail selects the card and opens the details panel without playing;
    a click on empty space beside the panel, or in the page header, closes it; a double-click on a card does not
    play (its Play button does); a double-click on a list row does.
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
20. Tags page: Mood lists Chill, Focus, then the new, unused Calm by amount ("Sorted by:
    Amount"); by name it keeps the direction (Focus, Chill, Calm) until Ascending gives
    Calm, Chill, Focus. Calm's ⋯ menu keeps the row's buttons while the pointer is on the
    menu; Delete tag removes it without asking; dragging Focus onto a new Genre column
    moves it there.
21. Retired with the playlist UI.
22. Typing "focus" in Mood's field offers the
    existing Focus and no "create" row; Return tags Alpha with it, and the Tags page
    still has one Focus.
23. Right-clicking a chip opens the tag menu: Rename… renames the tag everywhere;
    Delete tag asks first (it is on media), then deletes it.
24. The list's sort, chosen with the Sort pill (Added At, Descending), survives leaving
    the Library.
25. Delta's embedded creation date shows in the details panel; the audio items leave it
    empty. In the list, Date Created descending gives Delta, then Alpha, Bravo, Charlie.
26. A card's subtitle shows three tags then "+N", which expands it in place; Settings ▸
    General changes the limit; in the list only Bravo's row shows "+N".
27. In full screen the keys stay with the player wherever the user clicks.
28. The rail switches between the Library and Tags; Show tagged, or a click on a tag's
    row, opens a tag page with the Library highlighted; Back returns to the Tags page;
    the rail starts afresh.
29. The details and Queue panels share the right slot; the queue button and ⌥⌘I toggle
    them; opening the Queue panel clears the selection.
30. The panel opens at 35% of the window; dragging its leading edge widens it, and it
    reopens at that width; double-clicking the edge restores 35%.
31. Dragging the top bar moves the window; double-clicking it zooms and unzooms.
32. The player bar: shuffle and repeat show their state, mute toggles, the queue button
    opens and closes the Queue panel on the Tags page, and the thumbnail opens the playing
    screen again after the rail left it.
33. Group by Mood: headings Chill, Focus, No Mood in that order, Bravo under two of
    them (a screenshot `grouped-by-mood` is kept). Sort descending reorders within a
    group; a heading's hover button (only on hover) queues its group, Chill then Focus
    (Bravo once); Group ▸ None removes the headings. A card's ⋯ (only on hover) offers its four
    actions, and clicking ⋯ does not select the card.
34. Resting the pointer on Delta's thumbnail plays its preview frames (the thumbnail's
    value turns "preview"); leaving restores the poster frame. Audio cards have none.
35. The list: Delta's ⋯ menu offers its four actions and Bravo's Add to queue queues
    it, and neither opens the details (a button's click never reaches its row); a click
    on Charlie's row opens them; hover Alpha's row, Play; grouped by Mood, each of the
    three groups has its own column header.
36. In Delta's details, typing "Dreamy" in Mood's field offers "create"; clicking it
    makes the tag and adds it (a screenshot `add-tag-dropdown` is kept); clicking the
    Chill suggestion adds Chill and the field keeps the focus; a click on the Chill chip,
    then on the panel's title, leaves the field; Dreamy's × removes it, and the tag stays
    on the Tags page.
37. With twelve Mood tags, Alpha's Mood field (pushed to a third line by four long chips)
    opens a dropdown that stays inside the window and reaches over the player bar; its
    lowest row, over the bar, can be clicked (a screenshot
    `tag-dropdown-over-player-bar` is kept).
38. A tag page opens from a card's subtitle, from a subtitle on another tag page, from the
    chip menu's Show tagged (a no-op on the tag's own page) and from search. It has Sort
    but no Group and keeps Library lit; Back walks back page by page to the Library and
    closes the details opened on the way.
39. The category menu: Genre's hollow star shows only on hover; featuring Genre puts its
    column first and fills its star, which then shows without hover (the star itself
    toggles it too), and Alpha's
    subtitle then shows only Jazz; Move right does not pass the unfeatured Mood;
    unfeatured, Move left puts it first; Rename… renames it; Delete category asks first
    ("Its 1 tag…"), then Alpha loses Jazz and keeps Chill.
40. Playing Alpha (audio) stays on the Library; the bar's thumbnail opens the playing
    screen with the artwork; the Queue panel opens and closes there without leaving it;
    ⌘[ returns to the Library with the audio still playing.
41. The Queue panel: with Alpha current, "Playing next" lists the rest; Charlie's Play
    next puts it after Alpha (the current row has no Play next); Bravo's Remove takes it
    out; Charlie's Play plays it and Alpha moves under "Played"; Clear empties the queue
    and shows the empty state.
42. With nothing imported: the Library's empty state offers Import; the Queue panel says
    it is empty; the Tags page's Create Category makes Mood, whose column says it has no
    tags.
43. The small grid shows the cards two thirds as wide; a tag page's title hover button
    queues its items; Play now from the menu of one of several selected cards queues
    them all and plays that card.
44. Remove from library asks first: Esc keeps Delta; asked again with the Delete key,
    Remove takes it off the page.
48. Details opened from the bar's thumbnail follow the playing item. A tag being typed when
    the item ends still goes to that item, then the panel moves on. Back on the Library the
    selection stays put when playback moves on.
49. Quit with ⌘Q while Alpha plays past its middle; after a relaunch Alpha is still queued
    and Play goes on from there.
50. Playing Broken, which cannot be opened, says so in the toast and stops.
51. With the Library sorted descending, ⌘↩ queues the selected Bravo and Delta in the
    page's order: Delta, Bravo.
52. Alfie ▸ About Alfie shows the notices of the bundled font and icons.

Dragging is the flakiest part of XCUITest: drive queue scenarios through "Add to
Queue", and cover dragging only where dragging is the behaviour (7b, 8b, 30, 31).

The queue's length is read from the player bar's queue button (`player-queue`, labelled
"Queue, N items"), so it can be checked with the Queue panel closed. Tags are reached on
the Tags page: `openCategory` opens a category's panel and `tagRow` finds a tag in it.

## Component identifiers

The redesigned components set their identifiers from a key (usually the item's title)
so tests can reach every part:

| Component | Identifiers |
|---|---|
| `MediaCard` | `card-<key>` (label: title and subtitle as shown), `card-thumb-<key>` (value `artwork`, `placeholder` or `preview`), `card-title-<key>`, `card-play-<key>`, `card-queue-<key>`, `card-more-<key>`, `card-subtitle-<key>` |
| `MediaListRow` | `row-<key>` (label: title and subtitle as shown), `row-play-<key>`, `row-queue-<key>`, `row-more-<key>`, `row-subtitle-<key>` |
| `QueueRow` | `queue-row-<key>` (label: title, ", playing" on the current one), `queue-play-<key>`, `queue-next-<key>`, `queue-remove-<key>` |
| Queue panel | `queue-list` (the panel), `queue-header`, `panel-title`, `queue-clear` (on the header's hover; `clearQueue()`), `panel-close`, `queue-heading-next`, `queue-heading-played`, `queue-empty` |
| Playing screen | `playing-screen`, `video-surface` (video), `playing-artwork` (audio); full screen is `video-screen` |
| `TagRow` | `tag-row-<key>`, `tag-row-queue-<key>`, `tag-row-more-<key>` |
| Tags page | `tags-page`, `tags-sort`, `tags-create-category`, `category-<name>` (a column), `category-heading-<name>` (right-click for its menu), `category-add-<name>` and `category-more-<name>` (on hover), `category-new-tag-<name>` (the field), `category-new-tag-error`, `category-star-<name>` (selected when featured) |
| `TagChip` | `<prefix>-<name>`, `<prefix>-remove-<name>` (prefix `chip` by default) |
| `TagSubtitle` | `<id>-<tag name>` per link, `<id>-more` for "+N" |
| `SuggestionRow` | `suggestion-<key>`; in the top bar `suggestion-tag-<name>` and `suggestion-file-<title>`, inside `search-suggestions`, with `search-no-results` when nothing matches. The field is `search-field`. |
| Menus | `menu-panel`, and `menu-item-<title>` per row (each row is a button) |
| `DetailPanel` | `tag-panel`, `panel-title`, `panel-preview`, `panel-close`, `panel-category-<category>`, `panel-add-<category>` (the add-tag field), `panel-suggestions` (its dropdown) with `panel-create-<name>` and `panel-suggestion-<name>`, `panel-chip-<name>` and `panel-chip-remove-<name>` (label "<name>, on some selected items" when outlined), `panel-metadata`, `panel-show-in-finder`; `confirm-button` confirms any question (removing media, deleting a tag or category, a merge) |
| Library | `library-group`, `library-sort` (the pills), `group-<title>` per group heading with `group-queue-<title>` on hover, `media-grid`, `media-list` |
| Shell | `top-bar`, `rail`, `rail-library`, `rail-tags`, `library-page`, `tag-page`, `view-grid`, `view-list`, `right-panel`, `panel-resize-handle`, `panel-close` |
| Others | `page-back`, `page-title`, `column-header`, `player-progress`, `player-volume`, `player-thumbnail`, `player-subtitle`, `player-rewind`, `player-fast-forward`, `player-total`, `player-mute`, `player-full-screen`, `toast`, `toast-message`, `toast-action`, `empty-state`, `empty-action` |

Hover-only buttons (Play, Add to queue and ⋯ on a card, a row's actions) exist only while
the pointer is over the item: hover first. A custom menu is its own window; query its
rows from `app` (`app.buttons["menu-item-Add to queue"]`), not from the card. While a
menu shows, the card or row that opened it keeps its hover buttons (33, 35 and 20 check
this with the pointer on the menu).

## Things that cost time

These are easy to break again. Add any new one you hit.

- **Custom sliders:** the progress line and volume bar report themselves as sliders,
  but `adjust(toNormalizedSliderPosition:)` fails on them ("Unable to get expected
  orientation attribute"). Click a point on them instead.
- **Window position:** the test copy shares saved settings with the user's own copy (same
  bundle id), including the window frame, which may hang off the screen. Under
  `-ui-testing` the window ignores it and opens centred at 1100 × 700 (`WindowChrome`).
- **Off-screen cards:** `isHittable` is true for a card scrolled out of sight, and the
  grid element has no hit point. `hoverButton` scrolls at the grid's centre until the
  card's thumbnail is inside the grid's frame (with a side panel open the grid can be one
  column wide).
- **Launch arguments:** pass only flag-style arguments (`-ui-testing`). A `-key value`
  pair stops the window from opening under XCUITest. Pass data through the environment
  (`UITEST_SCENARIO`).
- **Hiding a page:** a page that is an accessibility element of its own stays in the tree
  when only its container is `accessibilityHidden`; under the playing screen the
  container also ignores its children (`accessibilityElement(children: .ignore)`).
- **Item count:** there is no status bar; `waitFor(itemCount:)` reads the value of
  `page-title` ("4 items"), which is hidden while the playing screen shows.
- **Queries:** look elements up inside `app.windows.firstMatch`; queries rooted at the
  app miss sheet contents. SwiftUI static text is reported in `value`, not `label`.
- **Hover after typing:** typing hides the pointer until the mouse moves, and XCUITest's
  moves do not count, so after any typing (a sheet, a field) no hover registered and
  hover buttons never drew (test18's old flake). Under `-ui-testing` the app shows the
  pointer again after each key (`AppModel.keepPointerShownWhileTyping`).
- **Resizing by drag:** the panel's edge is a SwiftUI drag gesture, which needs the
  slow form, `click(forDuration:thenDragTo:withVelocity:thenHoldForDuration:)`;
  `press(forDuration:thenDragTo:)` did not move it.
- **Window position:** UI-test launches share the app's saved window frame with normal
  launches, so a test that moves or zooms the window puts it back.
- **Grid ⌘/⇧-click:** SwiftUI tap gestures in the grid never receive modified clicks,
  so a local event monitor (`ModifierClickRouter` in `LibrarySelection.swift`) handles
  them from the cards' frames. Opening the details panel reflows the grid, so tests wait
  briefly after the first selection.
- **Views in a window of their own** (the details panel's add-tag dropdown) are not
  inside `app.windows.firstMatch`: find them with `anywhere(_:)`, which searches the
  whole app.
- **Dragging:** use `click(forDuration:thenDragTo:)`; `press(forDuration:thenDragTo:)`
  does not start a drag session.
- **Identifiers on containers** are copied onto each child (the details panel's
  `panel-metadata` grid reports every line with that identifier), so search inside a
  parent such as `tag-panel` instead.
- **Settings in the `ui-testing` suite** persist between runs; reset each one in
  `AlfieApp.init` (the tag limit is; so is the hidden appearance key).
- **Stopping a test run** can leave an app instance the next run cannot terminate; the
  first test then fails at launch. Quit Alfie (or rerun) before starting again.
- **Bare-key shortcuts in menus** (Space, ←, →) are shown in the item title, not as key
  equivalents: as key equivalents AppKit would fire them before text fields and the
  grid see the key.
