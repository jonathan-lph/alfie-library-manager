# 0003 Design revamp

**Status: In progress** (planned 2026-12-07; all assumptions confirmed the same day.
M0 to M13 done. M14 onwards not started)

Rebuild the app's interface to match the design in
[docs/design/Alfie.pdf](../design/Alfie.pdf). This file is the handoff: what the design
shows, every decision taken, the details confirmed afterwards, and the milestones in
build order. Read [definition-of-done.md](../definition-of-done.md) first; M0 changes
two of its rules.

## 1. What the design contains

Fifteen frames. "fu" below means frame units: the page frames are 800 × 450 fu.

| PDF page | Frame | Used by |
|---|---|---|
| 1 | Icon buttons: three sizes, idle and hover/active | M2 |
| 2 | Top bar: traffic lights, search field, suggestions dropdown | M3, M5 |
| 3 | Player bar: paused with shuffle on; playing with queue open | M4 |
| 4 | Media card: hovered (play, add to queue) and idle | M2, M6 |
| 5 | Media list row: hovered, selected, idle video, idle audio | M2, M7 |
| 6 | Queue row: hovered (play, two actions) and idle | M2, M11 |
| 7 | Nav rail: Library active, Tags active | M3 |
| 8 | Library, grid, grouped by Publisher, card menu, detail panel open | M6, M8 |
| 9 | Library, grid, ungrouped, no panel, no player bar | M6 |
| 10 | Tag row: hovered (count, name, add to queue, more) | M2, M10 |
| 11 | Search suggestion rows: tag (hovered), files with tag summary | M2, M5 |
| 12 | Library, list, grouped, row menu, detail panel open | M7, M8 |
| 13 | Tag page "Actor X": back arrow, list, chip menu in the panel | M9, M8 |
| 14 | Video playing in the content area, Queue panel open | M11 |
| 15 | Tags page: category columns, tag menu, category menu, Create category | M10 |

Not in the design: Playlists page, Settings, import, empty states, multi-selection,
drag-and-drop, toasts, light appearance, focus and disabled states.

## 2. Decisions (confirmed by Jonathan, 2026-12-07)

| # | Topic | Decision |
|---|---|---|
| D1 | Appearance | Dark only for this revamp. The appearance setting is hidden, not deleted. A light theme is a later milestone (M15). Tokens are named by role so a second theme only adds values. |
| D2 | Typeface | PP Mori, bundled with the app. |
| D3 | Icons | Lucide only. No SF Symbols anywhere in the app's own UI. |
| D4 | Undesigned areas | Settings, import, empty states, multi-selection and bulk tagging, and drag-and-drop keep today's behaviour and are rebuilt with the new components. Each has a milestone. |
| D5 | Sidebar | Icon rail only. The tag sections, the Queue link and its count badge go. Multi-tag narrowing of Home is removed. A tag is reached from the Tags page or search and opens a single-tag page. |
| D6 | Queue | A right-hand panel opened from the player bar's queue button, not a page. |
| D7 | Video | Plays inline in the content area with the Queue panel beside it. The player bar's full-screen button enters macOS full screen. Play no longer enters full screen by itself. The Queue panel is independent of the video: see D20, which supersedes "with the Queue panel beside it". |
| D8 | Featured category | Several categories can be featured. Featured categories' tags make up the grey subtitle under every title ("Actor X, Actor Y, Actor Z, +3"), and featured categories come first in the detail panel and on the Tags page. |
| D9 | Category colours | Removed from the UI. Chips are grey. The stored colour stays in the model, unused, so no migration. |
| D10 | Detail-panel preview | A static thumbnail (poster frame or artwork). It does not play. |
| D11 | Search | In the window's top bar on every page. Suggests tags and files while typing. A tag opens its tag page. A file shows the Library with that item selected and the detail panel open. Return with nothing highlighted does nothing. The Library is no longer filtered live. |
| D12 | Import | File ▸ Import (⌘O) and dragging files onto the window. The empty Library shows an Import button. No toolbar button. |
| D13 | Status messages | The status bar goes. Messages ("Added 14, 3 already in queue") and import progress with Stop appear as a toast above the player bar. |
| D14 | Playlists | **All playlist function is deferred**: the rail item, the Playlists page, "Add to playlist" in every menu, "Save as Playlist…", and dragging onto playlists. Kit code and stored playlists stay untouched. Tracked as M14 (pinned). |
| D15 | Clear queue | A Clear button directly beside the "Queue" title in the panel. |
| D16 | List columns | As designed: Title (with subtitle), Added At, Duration. The Sort button offers Title, Added At, Duration and Date Created, each ascending or descending. |
| D17 | Subtitle tags | Each tag name in a subtitle is a link that opens that tag's page. "+N" expands the subtitle in place to show every tag. Not drawn in the design. |
| D18 | Right panel width | The right panel (detail or Queue) can be resized by dragging its leading edge. Not drawn in the design. |
| D19 | Hover preview | Hovering over a grid thumbnail of a video shows a preview made of N still frames taken every X seconds, where X is the video's length divided by N. N is 30 for now. The preview plays through by itself while the pointer is over the thumbnail; it does not follow the pointer. Not drawn in the design. |

## 3. Details confirmed (Jonathan, 2026-12-07)

These began as assumptions and were gone through one by one. The wording below is the
confirmed version, including every correction. The A-numbers are kept because the
milestones refer to them.

| # | Needed by | Confirmed |
|---|---|---|
| A1 | M1 | Scale: the subtitles in the grid and list are about 10 pt; everything else scales in proportion (about 1.8 pt per fu, so a frame is roughly a 1440 × 810 pt window). Exact sizes, weights, radii and colours still come from Figma; section 4 holds values sampled from the PDF. |
| A2 | M1 | PP Mori is licensed for embedding. Jonathan supplies the font files (the weights Figma uses) before M1. |
| A3 | M1 | Lucide icons are bundled as template SVGs in the asset catalogue, only those used, with the ISC notice in the README. No Swift package. |
| A4 | M2 | Menus are custom views everywhere, for ⋯ buttons and right-click alike. They must keep keyboard navigation and VoiceOver support. |
| A5 | M2 | The purple dashed outline is Figma's component border. Purple is not a design colour. |
| A6 | M3 | The top bar is always present, across the full window width, on every page and on the playing screen. |
| A7 | M3 | The detail panel and the Queue panel share one right-hand slot; opening one replaces the other. The collapse icon closes whichever is open. |
| A8 | M3 | "Home" becomes "Library" everywhere: UI text, code, test identifiers, docs. |
| A9 | M6 | Group offers None and each category. An item with several tags of the category appears in each group; items with none go in a last "No <category>" group. Sort orders the items inside each group. Groups themselves are ordered A–Z for now; a separate group sort (for example by amount) is deferred. Group and sort are remembered. |
| A10 | M6 | Card and row menu: Play now, Add to queue, Show in Finder, separator, Remove from library. ("Add to playlist" is deferred, D14.) |
| A11 | M8 | Detail panel tagging as drawn: per category, applied tags as removable chips plus a search field whose dropdown lists matching unapplied tags and a "create" row for a new name. The toggle-chip flow, filter field and "Show all N" go. |
| A12 | M8 | Several items selected: "N items selected", no preview. A tag that only some of them have is an **outlined** chip. Clicking the outlined chip adds the tag to all; clicking its cross removes it from all. |
| A13 | M8 | Metadata keeps today's two-column grid (title, file name, kind, duration, date created, date added, location with Show in Finder), with **no background** behind it. |
| A14 | M8 | The chip menu in the detail panel is the same as a tag row's on the Tags page: Show tagged, Add to queue, Rename…, Move to category ▸, separator, Delete tag. |
| A15 | M9 | The tag page has the grid/list toggle and Sort, no Group. The back arrow returns to where the user came from. The rail keeps Library highlighted. |
| A16 | M10 | Tags page: one column per category in a single row that **scrolls sideways**; featured first, then creation order; Move left / Move right reorder; Sort offers Amount and Name. The number by a category is its tag count; the number before a tag is its item count. There is **no Uncategorised column** (D21). |
| A17 | M10 | The tag-plus icon beside a category name adds a tag (inline name field). "Show tagged" opens the tag page. **"Merge into ▸" is kept** in the tag menu, after Move to category. |
| A18 | M11 | Queue row hover actions: Play next (move to just after the current item) and Remove from queue, plus Play over the thumbnail. Drag to reorder stays. The row above "Playing next" is the current item. |
| A19 | M11 | See D20: the playing screen and the Queue panel are independent. |
| A20 | M4 | The line on the player bar's top edge is the scrubber (click or drag; it thickens on hover). Rewind and fast-forward jump by the Settings skip interval. |
| A21 | M12 | Settings stays a separate window with General and Keyboard panes, restyled. "Tags shown per item" limits the subtitle. Appearance is hidden. |
| A22 | M2 | Subtitle tag links and "+N" work on cards, list rows, queue rows and the player bar, **not in search suggestions** (plain text there). Clicking a tag does not select or play the item. An expanded subtitle collapses when **focus leaves** (a click elsewhere), not when the pointer leaves. |
| A23 | M3 | The right panel resizes between 360 pt and half the window. It opens at 35% of the window; a resized width is remembered, shared by the detail and Queue panels. Double-clicking the edge resets it to 35% (changed in the M11 review). Cards keep their size; the grid changes its column count. |
| A24 | M6 | Hover preview: frames generated lazily on first hover, off the main thread, at thumbnail size, cached on disk beside the thumbnails (never in the media folder). Starts after about 0.3 s, steps at about 4 frames per second, loops, no sound, **no progress line**. Leaving shows the poster frame; the next hover starts from frame 1. Frames appear as they are generated. Hover Play and Add to queue stay on top. Grid only; audio items have none. Speed, delay and N are kit constants to tune once seen running. |

Further decisions that came out of the walkthrough:

| # | Topic | Decision |
|---|---|---|
| D20 | Playing screen | A content-area screen showing the current item: the video, or the artwork (or placeholder) for audio. It opens when the player bar's thumbnail is clicked, and by itself when Play is pressed on a **video**; playing audio leaves the user on their page. The Queue panel is separate: it opens and closes only with the player bar's queue button, on any page, and closing it never leaves the playing screen. The user leaves the playing screen with the rail or by going back; a playing video then pauses, audio keeps playing. This replaces D7's "with the Queue panel beside it". |
| D21 | Tags need a category | Every tag belongs to a category. The Uncategorised section, column and code paths are removed. Jonathan's catalogue has no uncategorised tags and there are no other users, so nothing is migrated. |
| D22 | Deleting a category | Deletes its tags too, after a confirmation that names how many tags and tagged items are affected. Media files are untouched. |
| D23 | Group order | Groups are A–Z. A group sort is deferred (see A9). |

**Open points** (small; settle when the milestone is reached):

1. ~~Exact Figma values~~: settled 2026-12-07. Figma cannot be exported (rate limit), so
   section 4's PDF-sampled values are the values. PP Mori Regular and SemiBold are
   bundled.
2. Whether "Merge into ▸" also appears in the detail panel's chip menu (A14 says the two
   menus are the same; A17 added Merge on the Tags page afterwards). Planned: yes, one
   tag menu everywhere.
3. ~~Which rail item is highlighted on the playing screen~~: settled in M11. The design
   (page 14) lights Library, so the rail keeps the item of the page the playing screen
   was opened from.
4. Proposed pressed, focus and disabled states, the toast and the empty state (M1/M2
   sign-off in the gallery).

## 4. Design system baseline (M1 input)

Sampled from the PDF. Treat as starting values; replace with Figma's (A1). Sizes use the
confirmed anchor: subtitles are 10 pt.

**Colour roles (dark)**

Seven values: three greys, two text colours, black and the placeholder. The PDF render
shows about sixteen distinct values; they are merged here on purpose (Jonathan asked for a
simpler palette, 2026-12-07; the specific merges are proposed and not yet signed off), so a few surfaces differ slightly from the drawing (see below).

| Token | Value | Use |
|---|---|---|
| `base` | `#1E1C1C` | Window, top bar, rail, player bar, panels |
| `surface` | `#2B2B2B` | Hovered rows; tag chips; active pill ("Grouped by: …"); menus and the search dropdown; dividers |
| `surfaceStrong` | `#3E3E3E` | Selected row; active rail item; toggled icon button; hovered row inside a menu or dropdown; control outlines (search field, idle pill, outlined chip, Create category); progress and volume track |
| `text` | `#FFFFFF` | Titles, active icons, progress and volume fill, focus ring |
| `textMuted` | `#A5A4A4` | Subtitles, idle icons, pill labels, counts, times, column headers, placeholders |
| `black` | `#000000` | Video letterbox; text over a thumbnail; at ~35 % as the backing of buttons over thumbnails |
| `placeholder` | `#D9D9D9` | Thumbnail placeholder |

What merging changes against the drawing:

- Menus and the search dropdown are `#2B2B2B` instead of `#363636`, and their hovered
  row `#3E3E3E` instead of `#424242`. Menus keep a shadow so they still lift off `base`.
- Chips are `#2B2B2B` instead of `#303030`; dividers `#2B2B2B` instead of `#282828`;
  control outlines and tracks `#3E3E3E` instead of `#424242`.
- One muted text colour instead of two: subtitles, counts and times become `#A5A4A4`
  (drawn about `#7E7D7D`), which also reads better at 10 pt.

Rules: views use tokens only, never literals. Pressed and disabled are derived
(opacity), not new colours. If the gallery shows a merge that loses a distinction that
matters (most likely menu on hover-row), add one grey back rather than a one-off value.

**States.** Every interactive component defines: idle, hover, pressed, selected or
toggled-on, focused (keyboard), disabled. The design draws idle, hover and selected
only. M1 proposes pressed (the hover or selected colour at reduced opacity), focus (1.5 pt
`text` ring,
needed by the player-focus rule in the UX spec) and disabled (40 % opacity) for
sign-off.

**Typography (PP Mori; sizes in pt, scaled from the 10 pt subtitle)**

| Token | Size / weight | Use |
|---|---|---|
| `display` | ~40 SemiBold | Page title ("Library", "Tags", "Queue") |
| `title` | ~24 SemiBold | Detail-panel title |
| `heading` | ~20 SemiBold | Group and category headings |
| `subheading` | ~14 SemiBold | "Publisher", "Actor", "Playing next" |
| `body` | ~12 Regular | Row and card titles, pills, tag rows |
| `caption` | ~10 Regular | Subtitles, times, counts, chips, menu items, column headers |

**Other scales to define in M1:** spacing (4-pt grid), radii (about 8 thumbnails and
buttons, 6 rows and menus, 4 chips, full for pills), icon sizes (16 / 20 / 24), icon
button sizes (24 / 32 / 48, page 1), layout constants (rail ~80, top bar ~72, player
bar ~68, right panel ~580 at 1440 wide, card ~250 with 16:9 thumbnail), elevation
(menus only), motion (panel slide, hover fade).

**Lucide mapping** (identified by eye; verify each name against Figma)

| Where | Icons |
|---|---|
| Rail | `library`, `tags` (`list-music` for Playlists, deferred) |
| Top bar and search | `search`, `tag`, `film`, `audio-lines` |
| Page header | `group`, `arrow-down-up`, `grid-2x2`, `rows-2`, `arrow-left` |
| Rows and cards | `play`, `list-plus`, `ellipsis`, `clock`, `x` |
| Player bar | `rewind`, `skip-back`, `play`, `pause`, `skip-forward`, `fast-forward`, `shuffle`, `repeat`, `repeat-1`, `volume-1` (plus `volume-2`, `volume-x`), `list-video`, `maximize`, `minimize` |
| Panels | `panel-right-close`, `list-start` (play next), `list-minus` (remove), `list-x` (clear the queue) |
| Menus | `list-plus`, `folder-open`, `trash-2`, `pencil`, `square-arrow-up` (move to category), `star`, `chevron-right`, `library` (show tagged) |
| Tags page | tag-with-plus (check Lucide's name), `book-plus` or `square-plus` (Create category), `star` filled |

## 5. Milestones

Build in this order. Each milestone is one or more commits that meet the Definition of
Done; kit behaviour and its unit tests come before the views. "Design" gives the PDF
pages. The app must build and run after every milestone, so M3 to M11 swap screens in
one at a time while old screens keep working inside the new shell.

### M0 Groundwork (docs only)

- Done: PP Mori is bundled; the section 4 values stand in for Figma's (open point 1).
- Done: the Definition of Done now says design tokens and Lucide icons only, bundled
  fonts and icons are assets, and unrebuilt screens keep system styling until their
  milestone.
- Ongoing: add the decisions in section 2 to ux-spec.md "Decisions taken" as each
  milestone lands (not all at once: the spec describes the app as it is).
- Done: the UI tests each milestone retires or rewrites. "Rewrite" keeps the scenario
  with new queries; "retire" deletes it with its feature. Tests not listed survive
  with at most identifier changes from the Home → Library rename (A8).

  | Milestone | Rewrite | Retire |
  |---|---|---|
  | M1 | | test15 (forced dark, D1): removed in M1 |
  | M3 | test01 (Library, new toggle), test13b (panel slot) | test06 (multi-tag narrowing, D5) |
  | M3 / M14 | | test11, test21 (playlists, D14) |
  | M4 | test14 (transport buttons), test17 (click the bar) | |
  | M5 | test02 (suggestions instead of live filter, D11), test18 (top-bar field) | |
  | M6 | test26 (subtitle "+N" and tag limit) | |
  | M7 | test24 (sort from the Sort pill), test25 (Date Created is a sort, not a column) | |
  | M8 | test04, test05, test05b (chips and search field, A11, A12), test22, test23 (chip menu) | |
  | M10 | test03 (category columns, no sidebar), test20 (Tags page, no sidebar) | |
  | M11 | test08, test08b, test10 (Queue panel), test07, test07b (no badge; drag a tag onto the panel or bar) | |
  | M11 | test13, test27 (playing screen, no full screen on play, D7, D20) | |
  | M13 | status-bar assertions in test07 ("already in queue" moves to the toast) | |

- Done when: the Figma values and font files are in hand. **Done 2026-12-07.**

### M1 Design system

- New folder `Alfie/DesignSystem/`: `Theme` (colour roles), `Typography`, `Spacing`,
  `Radius`, `IconSize`, `Motion`, `Icon` (enum of Lucide names backed by asset-catalogue
  SVGs), font registration at launch, forced dark appearance (D1).
- State tokens and a shared `InteractionState` so components resolve colours the same
  way.
- A component gallery (debug-only window or SwiftUI previews) that shows every token
  and, from M2, every component in every state. It is the visual acceptance for M1/M2.
- Tests: none in the kit. A unit check that every `Icon` case has an asset.
- Done when: the gallery matches the Figma styles and Jonathan signs off the proposed
  pressed, focus and disabled states.
- **Done 2026-12-07** (states signed off by Jonathan). Everything above is in
  `Alfie/DesignSystem/`. The layout enum is `Metrics` (SwiftUI owns `Layout`). The app
  has no unit-test target, so the icon check runs at launch in debug builds (with the
  font check) and the gallery reports both. Forcing dark also hid the Appearance
  picker (Settings and View menu) and removed test15 here rather than in M12. The
  design draws play, pause and the featured star solid, so `play-filled`,
  `pause-filled` and `star-filled` are filled copies of the Lucide SVGs. Not checked:
  test26 (Settings ▸ General) on its own, because the UI-test runner could not enable
  automation mode.

### M2 Unit components

In `Alfie/Components/`, each with all states and an accessibility identifier scheme:

| Component | Design | Notes |
|---|---|---|
| `IconButton` | 1 | Three sizes; plain, filled-on-hover, toggled; overlay variant for thumbnails |
| `PillButton` | 8, 15 | Idle outlined ("Group", "Sort"); active filled with value ("Grouped by: **Publisher**") |
| `IconToggleGroup` | 8, 12 | Grid/list switch |
| `TagChip` | 8 | Label + remove; outlined variant for "some of the selection" (A12) |
| `SearchField` | 2, 8 | Large (top bar) and small (in-panel) |
| `MenuPanel`, `MenuRow` | 8, 13, 15 | Icon, label, submenu chevron, separator, destructive row (A4) |
| `SuggestionRow` | 11 | Tag and file variants |
| `MediaCard` | 4 | Thumbnail, duration badge, hover Play and Add to queue, title, subtitle, ⋯ |
| `MediaRow` | 5 | Kind icon swaps to Play on hover; Added At; duration; hover actions |
| `QueueRow` | 6 | Thumbnail with hover Play; two hover actions |
| `TagRow` | 10 | Count, name, hover actions |
| `ThumbnailView` | 4, 6 | Sizes, radius, placeholder, duration badge (restyle of `Thumbnail.swift`) |
| `SectionHeading`, `ColumnHeader`, `PageHeader` | 8, 12, 13 | Title, optional back arrow, trailing controls |
| `ProgressLine`, `VolumeSlider` | 3 | Seekable line; slider |
| `TagSubtitle` | none | D17, A22: tag links, "+N" expands in place; used by every card and row |
| `Toast` | none | D13; proposed in the gallery for sign-off |
| `EmptyState` | none | Icon, sentence, optional button; proposed for sign-off |

- Done when: every component is in the gallery in every state; no page uses them yet.
- **Done 2026-12-07** (signed off by Jonathan after the review below).
  Notes:
  - The list row is `MediaListRow`: the kit already has a `MediaRow` value type. The old
    views that clashed are renamed until their screens are rebuilt (`QueueListRow`,
    `GridCard`, `SidebarTagRow`). `FlowLayout` moved to `Components/`.
  - Proposed, not drawn: a selected card sits on `surfaceStrong`; the duration badge
    over a real image is white on translucent black (black text only reads on the
    placeholder); the current queue row's title is semibold; a tag subtitle with the
    limit set to All wraps instead of truncating; the toast and the empty state.
  - Menus open in their own key window, so the main window looks inactive while one is
    open (as with popovers).
  - Checked by hand in the gallery: every state, the menu's keyboard path (↓, → into a
    submenu, Return runs the action and closes all), "+N" expanding and collapsing on
    a click elsewhere, tag links. Not checked: right-click (the tools cannot send one)
    and plain clicks on cards and rows (a click on the gallery in the background only
    activates the window). Both are covered by M6's UI tests.
  - First review (2026-12-07), all done: the large icon button carries a 28 pt glyph
    (new `IconSize.xlarge`); the progress line is 4 pt (8 under the pointer) and the
    volume bar 4 pt; the empty-state icon sits on a rounded square; clicking the ⋯ that
    opened a menu closes it; buttons inside cards and rows stay dimmed until the pointer
    is on them, in the gallery's forced states too, and the list row's Play is dimmed
    like the others; menus have no border (the window's own shadow drew a light rim,
    so the menu draws its shadow itself: x 0, y 0, blur 8, 10% black, the only shadow
    allowed). Right-click never opened a menu: the registry did not store its entries
    and the menu closed on the click that opened it; both fixed. Checked by hand: the
    ⋯ toggle, no border, right-click on the sample box and a card, row buttons dimmed
    until hovered. Plain clicks on cards are still left to M6 (the gallery's live cards
    have no selection).

### M3 App shell and navigation

- Design: 2, 7, 8. Replace `NavigationSplitView` and the system toolbar in
  `ContentView.swift` with: custom top bar (traffic lights, search slot), nav rail
  (Library, Tags), content slot, right-panel slot (A7), player-bar slot, toast host.
- Routing in `AppModel`: Library, Tags, tag page and the playing screen (D20), with a
  back stack. Remove
  `SidebarItem` tag selection and narrowing (D5) from the app and the kit, with their
  tests.
- Delete `SidebarView.swift`; rename Home to Library (A8).
- Menu-bar commands and `KeyBindings` updated: Show Queue toggles the panel, the tag
  panel shortcut toggles the detail panel, playlist commands removed (D14).
- Resizable right panel (D18, A23): drag handle on the leading edge, limits, remembered
  width (not written during UI-test runs).
- UI tests: navigation between Library and Tags; panel slot opens and closes; dragging
  the edge changes the panel's width.
- Done when: the old pages render inside the new shell.
- **Built 2026-12-07.** Notes:
  - Kit: `CatalogueQuery` takes one `tagID` (multi-tag `TagFilter` and `SidebarItem`
    removed with their tests); `NavigationHistory` and `Route` hold the page and the
    back stack, with tests.
  - `Alfie/Shell/`: `AppShell` (top bar, rail, page, resizable right-panel slot, player
    bar), `WindowChrome` (title bar as tall as the top bar, traffic lights centred) and
    `WindowDragArea` (the top bar drags and zooms the window; SwiftUI content takes its
    clicks before the title bar does).
  - The playing-screen route is not added yet: nothing opens it until M4's thumbnail.
  - Kept until their milestone: the top bar's search is the old `NSSearchField` with
    the live filter (M5); the status bar (M13); Play opens the Queue panel and a video
    still goes full screen (M11). The old Queue page sits in the Queue panel under a
    header with Clear and the collapse button; the old panels gained the collapse
    button. The Library and tag page have a `PageHeader` with the grid / list switch;
    the Tags page has one with a "New category" pill.
  - Playlist UI removed (D14): `PlaylistsPage.swift` deleted (git history keeps it for
    M14), Add to Playlist, Save as Playlist and the playlist name prompts. The kit is
    untouched.
  - Home → Library (A8) in types, UI text, tests and docs. The stored preference keys
    keep their old names (`homeViewMode`, `homeSort`, `homeTagLimit`) so settings carry
    over.
  - View menu: Back (⌘[), Show / Hide Details (⌥⌘I), Show / Hide Queue (⌘U).
  - UI tests: retired 06, 11, 21; rewritten 01, 03, 07, 07b, 08, 08b, 09, 10, 13, 17,
    20, 22, 23, 24 (tags are reached on the Tags page; the queue length is read from
    the player bar's queue button); new 28 to 31. The full suite passed on 2026-12-07.

### M4 Player bar

- Design: 3. Rebuild `PlayerViews.swift`: progress line on the top edge, thumbnail,
  title and subtitle, elapsed, rewind, previous, play/pause, next, fast-forward, total,
  shuffle, repeat, volume, queue toggle, full screen (A20). Clicking the thumbnail
  opens the playing screen (D20); the subtitle is a `TagSubtitle` (A22).
- Kit: none expected (rewind/fast-forward exist as key actions; expose as buttons).
- Keeps: adding by dragging onto the bar, the player-focus ring.
- UI tests: buttons present and toggling; queue button opens and closes the panel on
  any page; the thumbnail opens the playing screen.
- Built 2026-12-07:
  - `PlayerBar` rebuilt from the M2 components (`ProgressLine`, `IconButton`,
    `VolumeSlider`, `ThumbnailView`, `TagSubtitle`). The transport is centred in the
    window whatever the sides hold. The speaker mutes and unmutes and shows the level.
  - The subtitle shows all the item's tags by name, limited like the Library, until
    M6 brings the featured-category rule (D8).
  - The thumbnail calls `AppModel.showPlayingScreen()`, which opens the video screen
    for a video and does nothing for audio until M11 builds the playing screen. Full
    screen still uses the video screen (D7 and D20 land in M11).
  - The queue button no longer shows the count; its accessibility label keeps it.
  - After review: the right-hand buttons are small (24 pt, 16 pt icons), smaller than
    the design, at the user's request.
  - `ProgressLine` and `VolumeSlider` report themselves as sliders to accessibility.
  - UI tests: 13 and 14 updated (`player-full-screen`, clicking `player-progress`);
    new 32. Passed: all Player tests and 07b.

### M5 Search

- Design: 2, 11. Kit first: a suggestions query in `CatalogueQuery` (tags and files
  matching text, case- and accent-insensitive, capped, tags first) with tests.
- Top-bar field with dropdown, keyboard navigation (↑ ↓ Return Esc), ⌘F focuses it.
- Choosing a result per D11. Remove the live Library filter and `NSSearchField` wrapper.
- UI tests: tag result opens the tag page; file result selects it in the Library.
- Built 2026-12-07:
  - Kit: `CatalogueQuery` keeps only `tagID`; `SearchSuggestions` matches tags and
    files (tags up to 3, files up to 6, start-of-name matches first, own-name file
    matches before tag-only ones). Tests replace the old search ones.
  - `Shell/TopBarSearch.swift`: the M2 `SearchField` with a dropdown of `SuggestionRow`s
    hanging under it (the top bar sits above the page). Pointer and arrow keys share
    one highlight. A "No matching files or tags" row when nothing matches (not drawn).
  - `AppModel.revealInLibrary` selects the file, opens its details and asks the grid
    to scroll to it. The list does not scroll to it yet (its rebuild is M7).
  - Removed: the live filter, `AppModel.searchText`, the `NSSearchField` wrapper.
  - UI tests: 02 rewritten (suggestions, both results, Return, Esc, ⌘F); 18 uses the
    new field. Passed: 02, 17, 18 and 31.

### M6 Library: grid, group and sort

- Design: 8, 9. Kit first: grouping by category (A9), the sort options (D16), and the
  subtitle rule (D8: featured categories' tags, limited, "+N"), all with tests.
- Rebuild `MediaGridView.swift` with `PageHeader`, `PillButton`s, `MediaCard`, group
  headings (groups A–Z, D23). Selection, double-click, drag source and multi-select behave as today (D4).
- Hover preview (D19, A24). Kit first: a preview-frame generator beside
  `Import/Thumbnail.swift` (frame times = length ÷ N, N = 30; disk cache; cancellation
  when the pointer leaves; missing or unreachable file), with tests using `TestVideo`.
  Then the hover behaviour in `MediaCard`. It can ship as its own commit after the grid.
- Subtitle links open the tag page once M9 exists; until then they are inert.
- Check proposal 0001 (list performance) still holds with the new cards at 1,000 items,
  and that generating previews never blocks scrolling.
- UI tests: group by a category, sort, hover actions, card menu (A10), "+N" expands the
  subtitle. Manual check: the hover preview's look and timing.
- Built 2026-12-08:
  - Kit: `TagCategory.isFeatured` (defaulted, no new schema version); `LibraryLayout`
    (sort with title tie-break; sections per tag of a category, A–Z, then "No
    <category>"; `LibraryGrouping` stored as text); `SubtitleTags` (featured
    categories' tags, else all tags A–Z, proposed until M10 adds featuring);
    `PreviewFrames` (30 frames at the middle of equal slices, JPEGs in Caches,
    streamed, cancellable, empty for a missing file). Tests for each.
  - `MediaGridView` rebuilt: sections in a `LazyVStack` of `LazyVGrid`s, Group and
    Sort pills (`MenuItem.option` ticks the choice), the A10 card menu, keys on a
    view behind the grid (so ⋯ buttons are not all ringed).
  - Review (Jonathan, 2026-12-08): no double-click in the grid (a click opens the
    details at once); cards top-aligned; a gap under the pills; the option tick on the
    right; grouped rows scroll sideways; menus open inside the window (to the left or
    above where there is no room).
  - Fixed on the way: right-click on a grid card could open another card's menu (every
    card's AppKit anchor was the size of the grid); `ContextMenuRegistry` now hit-tests
    each view's SwiftUI frame.
  - Playing and queued badges on cards are gone (not in the design).
  - Subtitle links open the tag page (the route already existed).
  - 1,000 items (`UITEST_SCENARIO=large`): the grid scrolls top to bottom without a
    stall; previews are made off the main thread and only on hover.
  - UI tests: 33 (group, sort, card menu), 34 (hover preview), 26 ("+N" expands),
    13b and the shared helpers updated for `card-thumb-` / `card-title-`.

### M7 Library: list

- Design: 5, 12. Rebuild `MediaTableView.swift` as a custom list of `MediaRow`s with a
  `ColumnHeader` (Title, Added At, clock). Sorting comes from the Sort pill, not column
  headers. Grouping as in M6.
- UI tests: row select, row Play, row menu, sort persists.
- Built 2026-12-08:
  - `MediaListView` replaces `MediaTableView` (SwiftUI `Table`): `MediaListRow`s in a
    lazy stack under `ColumnHeader`, one header per group, from the same
    `LibrarySection`s as the grid. Date Created is no longer a column (D16).
  - Selection shared with the grid in `LibrarySelection.swift` (`LibrarySelection`,
    `libraryKeys`, `ModifierClickRouter`, `AppModel.libraryMenu`). Delete removes the
    selection in the grid too, as it did in the old list.
  - A row selects on the first click and plays on a double-click, with no delay; the
    second click does not deselect.
  - Kit: `MediaRow.rows` and `LibrarySort`'s table comparator removed with their tests.
  - Search's revealed file now scrolls the list too.
  - 1,000 items: jumping through the list and list → grid are immediate (0001 had
    about 20 s); suggestions keep up while typing. Continuous scrolling is for
    Jonathan to check by hand (0001).
  - UI tests: 35 (row select, Play, Add to queue, menu, a header per group); 24, 25
    and 26 moved to the Sort pill and the row's "+N".

### M8 Detail panel

- Design: 8, 12, 13. Replace `TagPanel.swift` and `TagChips.swift`: title, static
  preview (D10), one block per category (featured first) with applied chips and an
  add-tag search field (A11), the shared tag menu (A14), metadata with no background
  (A13), multi-selection with outlined chips (A12).
- Kit: tag suggestions within a category excluding applied tags; reuse existing
  create/assign/"use existing" rules.
- UI tests: add an existing tag, create a tag, remove a chip, bulk apply.
- Built 2026-12-08:
  - `DetailPanel` replaces `TagPanel`: title and close button on one line, the still
    preview, a block per category (featured first) with chips and a "Search
    <category>…" field, a line, then the metadata grid with no background. No filter
    field, no collapsing, no "Show all N", no uncategorised block (D21).
  - Kit: `TagSuggestions` (the category's tags not on every selected item, start
    matches first, all of them when empty; `offersCreate` only for a name the category
    lacks). An existing name is offered as the tag itself, so the "Use Existing Tag"
    alert and `ExistingTagOffer` are gone.
  - The dropdown is drawn over the panel (a preference), so the scroll view does not
    clip it. Return picks the highlighted row (the first, once something is typed) and
    the field empties for the next tag.
  - Tag menu (A14) as a custom menu, `AppModel.tagMenu`, with Merge into (open point 2:
    yes). Deleting a tag on media and merging ask first (`AppModel.tagConfirmation`),
    as the Tags page did. The Tags page keeps its own menu until M10.
  - UI tests: 3, 4, 5, 5b, 22, 23 and 26 rewritten for the field and chips; 36 added
    (create, pick with the pointer, remove).

### M9 Tag page

- Design: 13. A page for one tag: back arrow, tag name, grid/list toggle, Sort, the
  Library's grid and list reused with a single-tag query (A15).
- Kit: single-tag query (may already exist as the one-tag case of narrowing; keep that
  part when M3 removes multi-tag narrowing).
- Wire the subtitle tag links (D17) to this page everywhere `TagSubtitle` is used.
- UI tests: open from the Tags page, from search and from a subtitle tag; back returns.
- Built 2026-12-08: the page had come together along the way (the route and history in
  M3, Sort without Group in M6, subtitle links in M6 and M7, Show tagged in M8), and
  matched page 13 when checked. Kit: `CatalogueQuery(tagID:)` is the single-tag query.
  M9 added test 38 (subtitle, a tag page's subtitle, Show tagged, search; Back through
  each) and the spec. Queue rows get their links when M11 brings `QueueRow` into use.

### M10 Tags page

- Design: 10, 15. Kit first: every tag requires a category (D21: remove the
  uncategorised paths and their tests); deleting a category deletes its tags and
  reports the counts for the confirmation (D22); `isFeatured` on the category (optional or defaulted, so
  the store migrates by itself), featured-first ordering, tag sort by amount or name,
  with tests. Category colour removed from the UI (D9).
- Rebuild `TagsPage.swift`: category columns in one sideways-scrolling row (A16),
  `TagRow`s, the tag menu with Merge into (A17), the category menu as drawn, Create
  category tile, featured star, delete confirmation (D22).
- UI tests: feature a category and see subtitles change; move left/right; rename;
  delete; create category; add a tag.
- Built 2026-12-08:
  - Kit: `createTag`, `move` and `tag(named:in:)` take a category, no longer optional;
    the uncategorised paths and their tests are gone (a `TestCatalogue.tag` helper puts
    tests' tags in "Misc"). `delete(_ category:)` deletes its tags;
    `TagCategory.taggedItemCount` for the confirmation; `setFeatured`;
    `TagCategory.shownOrder` (featured first, then `position`); `canMove` / `move(_:by:)`
    swap with a neighbour of the same featuring; `TagSort` (amount, ties A–Z; name).
  - `TagsPage` rebuilt: the "Sorted by" pill, a sideways-scrolling row of category
    columns (`SectionHeading` with a hover tag-plus and ⋯, a star, the count; `TagRow`s
    that open the tag page on a click, drag to another column), and the Create category
    tile. The category panel (`RightPanel.category`, `CategoryTagsPanel`), the colour
    menus, `PageCard`, `CardGrid`, `RowTrashButton`, the old `TagMenu` / `CategoryMenu`
    and File ▸ New Tag… are gone. `AppModel.categoryMenu`; `TagConfirmation`
    `.deleteCategory`. The details panel orders categories by `shownOrder` too.
  - Create category still uses the name sheet (A17 makes only the tag field inline).
  - Under `-ui-testing` the pointer is shown again after each key, so hover works after
    typing (this was test18's flake).
  - UI tests: 3 and 20 rewritten, 39 added (category menu), 22, 28, 36, 7b and the
    helpers moved to the columns.
  - Review (Jonathan, 2026-12-08): the heading is centred on one line; the star is a
    plain icon button by the count, hollow or filled, and toggles featuring; the tag
    sort has Ascending / Descending (`TagSort` is key and direction, stored as
    "amount:desc"); the new-tag field is a new `medium` search field, a tad taller
    than a tag row; every ⋯ and right-click menu keeps its card, row or heading hovered
    while it shows (`tracksMenuOpen`, `MenuPresenter`'s close callback).

### M11 Queue panel and playing screen

- Design: 6, 14. Replace `QueuePage.swift` with a Queue panel in the right slot: title
  with Clear beside it (D15), current item, "Playing next", `QueueRow`s with reorder,
  play next and remove (A18).
- Playing screen in the content area (D20): video surface, or artwork for audio. Play
  on a video navigates there; audio does not. Leaving it pauses a video. Full screen
  only from the bar's button (D7). The Queue panel toggles independently. Rework `VideoScreenController.swift` and the player-focus rules in
  `Keyboard.swift` accordingly.
- Kit: "move to next" in `QueueService` if absent, with tests.
- Manual check (cannot be automated): real macOS full screen in and out, focus ring.
- UI tests: Play on a video shows the playing screen; Play on audio stays; the bar
  thumbnail opens it; closing the Queue panel stays on it; leaving pauses the video;
  Clear; play next; remove.
- **Done 2026-12-08**, awaiting Jonathan's review.
  - `Route.playing`; `NavigationHistory.page` is the page under it, kept drawn (hidden)
    so it keeps its scroll; the rail lights that page's item (open point 3). Back is ⌘[
    only: page 14 draws no back arrow.
  - `QueuePanel.swift` replaces `QueuePage.swift` and `EntryList.swift`. Proposed, not
    drawn: a "Played" section for items before the current one, and the queue row's
    right-click menu. Drops place items before the row they land on
    (`QueueService.place`); `QueueService.playNext`.
  - `FullScreenController` replaces `VideoScreenController`: full screen is the old
    video-and-bar layout, entered only from the bar's button; leaving it returns to the
    playing screen still playing.
  - Play no longer opens the Queue panel (D20).
  - UI tests: 9, 10, 13, 27, 32 rewritten; 40 and 41 added.
  - Not checked yet: real macOS full screen and the focus ring by hand.
  - Review (Jonathan, 2026-12-08): panels take the pages' insets, with title and
    collapse button centred; the panel opens at 35% of the window and keeps a resized
    width (A23 changed: no fixed 580 pt default); Clear is a list-x icon button; the
    queue row's Play is the card's (dimmed backdrop); a hollow category star shows only
    on heading hover, a filled one always; opening the Queue panel clears the
    selection. The Queue empty state is tuned in M13 with the other empty states.
    Then: Clear shows only while the queue header is hovered; a grouped Library's
    headings get a hover Add to queue (list-plus) that queues the group.

### M12 Settings

- No design (D4, A21). Restyle the General and Keyboard panes with the tokens and
  components; hide Appearance.
- **Done 2026-12-08**, reviewed by Jonathan.
  - `SettingsViews.swift` holds the window: Lucide tab icons; panes of titled sections
    and rows (name, muted detail, control) with surface dividers; choices are an
    outlined pill opening the custom menu (`ChoiceMenu`); shortcuts are key caps,
    outlined while recording; Restore Defaults is a pill.
  - The selected tab keeps the system accent (the app sets none). The Keyboard pane
    scrolls in the default window height.
  - UI tests: `setTagLimit` picks from the custom menu; 19 and 26 pass.
  - Later (Jonathan): Settings becomes a page in the main window like the Tags page.

### M13 Import, empty states, drag-and-drop, toasts

- No design (D4, D12, D13). Import from the menu and by dragging files onto the window;
  import progress and Stop in a toast; empty states for Library, tag page, Tags, Queue
  (needs tuning: M11 review), search with no results; re-verify every drag source and target that survives
  (onto the player bar, the Queue panel, a category column).
- Remove the status bar.
- **Done 2026-12-08**, reviewed by Jonathan.
  - `ToastHost` (`Shell/Overlays.swift`) replaces the status bar: messages for 5 s,
    import progress with Stop. `AppModel.toastMessage` / `showMessage`.
  - The item count is the page title's accessibility value, not drawn.
  - `EmptyState` (icon tile, muted title and line, optional button) for the Library, tag
    page, Tags page, Queue panel and playing screen; "No tags yet" in an empty column;
    search's no-match row names the text. With no media the Library hides its controls.
  - `FileDropOverlay` while files are dragged over the window.
  - Review (Jonathan): copy as in the UX spec; muted titles; action buttons are
    `OutlineButton` (rounded corners), pills only for Group and Sort (Settings' choice
    menus and Restore Defaults changed too).
  - UI tests: 3 and 7 updated, 42 added; `UITEST_SCENARIO=empty`.
  - Not checked: the drop overlay and import toast on screen (needs a Finder drag and a
    real import).
  - Review after M13 (Jonathan, 2026-12-08): the player bar's and queue rows' subtitles
    follow the featured rule; list Added At (right-aligned) and duration narrow to their
    text's width before the title; the accent and player focus ring are white; large icon
    buttons are medium except the bar's Play, and the rail is 56 pt; the bar reads
    previous, rewind, play, fast-forward, next; a Small Grid view (grid-3x3, 166 pt
    thumbnails); a tag page's title hover button queues its items; every dropdown is
    capped at 240 pt and scrolls; Play now on a multi-selection queues it after the
    current item and plays the card it came from. UI test 43.

### M14 Playlists (pinned by D14)

- Not planned. Needs a design for the page and a decision on where "Save as
  Playlist…" lives. Until then the app shows no playlist UI; data is kept.

### M15 Light theme (later, D1)

- Needs a designed light palette. Adds a second set of token values and un-hides the
  appearance setting.

### M16 Close-out

- Delete dead views and helpers (`PlaylistsPage.swift` stays out of the build or behind
  M14's decision, `PageParts.swift`, `EntryList.swift` if unused).
- ux-spec.md and architecture.md describe the new app in full; testing.md lists the new
  scenarios; full UI suite green (ask before running it).
- Delete this file once M0 to M13 and M16 are done; M14 and M15 move to their own
  proposals.

## 6. Risks

- **Custom chrome.** Hiding the title bar and drawing the top bar means re-providing
  window dragging, double-click zoom and full-screen behaviour.
- **Custom menus (A4).** More work than `NSMenu` and easy to get wrong for keyboard and
  VoiceOver users. The alternative is system menus that do not match the design.
- **UI test churn.** Most scenarios touch the sidebar, toolbar or Queue page. Keep
  accessibility identifiers stable where the element survives (`card-<title>` etc.).
- **Scale (A1).** Section 4's sizes are estimates anchored on the 10 pt subtitle; they
  are replaced by Figma's values in M1.
