# Alfie — Architecture (C4)

A native macOS app that catalogues audio and video files **by reference** (files stay
where they are), lets the user tag them with categorised tags, build an ad-hoc play queue from tags
and single items (optionally saved as a playlist), and play it with a built-in player.

The diagrams follow the [C4 model](https://c4model.com): Context → Containers →
Components → Code. They are written in Mermaid and render on GitHub and in most
Markdown viewers.

Companion documents:

- [ux-spec.md](ux-spec.md) — screens, interactions, and the UX decisions behind them.
- [development.md](development.md) — building, testing and releasing.
- [testing.md](testing.md) — the E2E seed, scenarios and XCUITest pitfalls.
- [proposals/](proposals/README.md) — planned work not yet finished.

## Level 1 — System context

```mermaid
C4Context
    title System context — Alfie

    Person(user, "Media owner", "Has audio and video files on their Mac and wants to organise and play them.")

    System(app, "Alfie", "Native macOS app: catalogue of linked media, categorised tags, a play queue, saved playlists, built-in player.")

    System_Ext(fs, "File system", "Local and external volumes holding the user's media files. Files are linked, never copied.")
    System_Ext(macos, "macOS media services", "AVFoundation decoding, audio/video output, system appearance (light/dark).")

    Rel(user, app, "Imports media, tags it, queues it by tag, plays it")
    Rel(app, fs, "Reads linked files through security-scoped bookmarks")
    Rel(app, macos, "Decodes and renders media; follows appearance")
```

No network, account, or server is involved: the system is a single-user, offline
desktop app.

## Level 2 — Containers

```mermaid
C4Container
    title Containers — Alfie

    Person(user, "Media owner")

    System_Boundary(sys, "Alfie") {
        Container(ui, "Alfie.app", "Swift 6, SwiftUI, AppKit", "Sandboxed app process. One window: top bar, rail, Library / tag page / Tags page, a right panel (details or Queue), player bar; settings.")
        Container(kit, "MediaCatalogueKit", "Swift package, linked in-process", "Domain model and all behaviour: catalogue, tag categories, tagging, the queue, playlists, import, thumbnails, playback. No UI code.")
        ContainerDb(db, "Catalogue store", "SwiftData on SQLite", "Media records (title, kind, duration, bookmark, thumbnail), tag categories, tags, the queue, saved playlists. Lives in the app's sandbox container.")
        ContainerDb(prefs, "Preferences", "UserDefaults", "Appearance override (hidden; the app is dark only), Library view mode (grid / list), Library list sort, tags shown per item, right panel width, keyboard bindings, skip interval.")
    }

    System_Ext(fs, "File system", "Linked media files")
    System_Ext(av, "AVFoundation", "Decoding and output")

    Rel(user, ui, "Uses", "mouse, keyboard, drag and drop")
    Rel(ui, kit, "Calls", "Swift API, main actor")
    Rel(ui, prefs, "Reads/writes")
    Rel(kit, db, "Reads/writes", "SwiftData ModelContext")
    Rel(kit, fs, "Resolves bookmarks, reads metadata and poster frames")
    Rel(kit, av, "Loads and plays media", "AVPlayer")
```

Why this split:

- **The app target is thin.** Everything with behaviour lives in `MediaCatalogueKit`,
  so it is unit-tested with `swift test` without launching a UI.
- **The store holds links, not media.** Each record keeps a security-scoped bookmark,
  which survives app restarts under the sandbox and follows files that are renamed or
  moved on the same volume. When a bookmark resolves but is stale, `BookmarkMediaLocator`
  makes it again from the resolved URL and saves it with the new path.
- **Thumbnails are captured at import** and stored with the record, so the grid never
  decodes media while scrolling. They are in external storage, though, so the first
  read of each one loads a file; `ThumbnailCache` keeps the
  decoded images so that happens once per thumbnail.
- **Hover previews are a cache, not catalogue data.** `PreviewFrames` makes a video's 30
  preview frames the first time its card is hovered, off the main thread, at thumbnail
  size, and keeps them as JPEGs in `~/Library/Caches/<bundle id>/Previews/<item id>/`
  (never beside the media). Deleting the folder only costs regenerating them. Leaving
  the card cancels the work; frames already made stay.
- **The queue is data, not player state.** It is a persisted, ordered list in the
  store; the player only holds a cursor into it. That is what lets it survive
  relaunch, be edited while playing, and be saved as a playlist by copying.

## Level 3 — Components

```mermaid
C4Component
    title Components — Alfie.app + MediaCatalogueKit

    Container_Boundary(ui, "Alfie.app (SwiftUI)") {
        Component(appmodel, "AppModel", "@Observable", "Composition root. Owns UI state: navigation history, search focus and reveal requests, view mode, media selection, the open right panel and its width, status and errors.")
        Component(names, "NamePromptModel", "@Observable", "The name sheet: a new or renamed category, a renamed tag. New tags are named inline.")
        Component(video, "FullScreenController", "@Observable", "Full screen for a video: the video and player bar alone, plus macOS full screen. Entered only from the bar's button; left on Esc, the button, or when playback moves to audio.")
        Component(shell, "AppShell + WindowChrome", "SwiftUI + AppKit", "Top bar (search; drags and zooms the window), rail, page slot, resizable right-panel slot, player bar.")
        Component(home, "ContentView", "SwiftUI", "Routes the page: the Library or a tag page (grid MediaGridView or list MediaListView, both in a LibraryScrollView) and the Tags page, with the PlayingScreen laid over the page it was opened from; picks the right panel.")
        Component(panel, "DetailPanel", "SwiftUI", "Opens on selection. Per category: applied chips and an add-tag field (TagSuggestions) that edit the tags of all selected media; metadata in a two-column grid.")
        Component(pages, "QueuePanel / TagsPage", "SwiftUI", "Edit the queue (current item, Playing next, Played; drop to place, AppModel.dropOnQueue, queueMenu); manage categories and their tags in one column per category (AppModel.categoryMenu, tagMenu).")
        Component(chrome, "PlayerBar, PlayingScreen, VideoSurface", "SwiftUI + AVKit", "Transport, queue button, video output. Holds player focus; accepts dragged tags and media.")
        Component(keys, "ShortcutRouter + KeyboardSettings", "AppKit event monitor + SwiftUI", "Maps key presses to actions using the bindings. Keys without ⌘ act only while the player has focus. Settings pane records and validates shortcuts.")
    }

    Container_Boundary(kit, "MediaCatalogueKit") {
        Component(store, "CatalogueStore", "Swift", "All catalogue mutations: media, categories, tags (incl. merge), tag assignment, saved playlists.")
        Component(queuesvc, "QueueService", "Swift", "The one persistent queue: enqueue media or a tag's media (deduplicated), insert, place at an offset, play next, remove, reorder, clear, save as playlist.")
        Component(bindings, "KeyBindings", "Pure Swift", "Actions, key chords, defaults, conflict rules, Codable for persistence.")
        Component(library, "LibraryItems", "Swift", "Every item, for the pages and search; fetched again only when a save adds or removes items.")
        Component(query, "CatalogueQuery", "Pure Swift", "Which items a page shows (one tag's, or all); SearchSuggestions: the tags and files search suggests.")
        Component(layout, "LibraryLayout + SubtitleTags", "Pure Swift", "The Library's order and groups (by one category's tags, A–Z, then 'No <category>'); which tags make a card's subtitle (featured categories', else all).")
        Component(previews, "PreviewFrames", "Swift + AVFoundation", "A video's hover-preview frames: made on first hover, cached on disk, streamed as they come, cancellable.")
        Component(nav, "NavigationHistory", "Pure Swift", "The current page (Route, the playing screen included), the page under the playing screen, the pages Back returns to; the rail item to highlight.")
        Component(importer, "MediaImporter + AVMetadataReader", "Swift", "Expands folders, detects kind, de-duplicates, reads title/duration, makes a thumbnail, creates bookmarks.")
        Component(locator, "BookmarkMediaLocator", "Swift", "Resolves a record to a readable URL and manages security-scoped access.")
        Component(playback, "PlaybackController", "@Observable", "Now playing, transport, play-now, seek by interval, error skipping. Follows the queue and drives the engine.")
        Component(cursor, "PlaybackQueue", "Pure Swift", "Play-order cursor over the queue's item IDs: next/previous, shuffle, repeat, sync after edits.")
        Component(engine, "PlayerEngine / AVPlayerEngine", "Protocol + AVFoundation", "Loads a URL, plays, seeks, reports progress and end of item.")
        Component(model, "Domain model", "SwiftData @Model", "MediaItem, TagCategory, Tag, Playlist (queue or saved), PlaylistEntry.")
    }

    ContainerDb(db, "Catalogue store", "SwiftData")
    System_Ext(fs, "File system")
    System_Ext(av, "AVFoundation")

    Rel(shell, appmodel, "Selects rail item; resizes the panel")
    Rel(home, appmodel, "Binds to")
    Rel(appmodel, nav, "Opens pages, goes back")
    Rel(panel, appmodel, "Binds to")
    Rel(pages, appmodel, "Binds to")
    Rel(chrome, appmodel, "Binds to")
    Rel(keys, bindings, "Looks up action for a key chord")
    Rel(keys, appmodel, "Performs action")
    Rel(home, library, "Reads every item")
    Rel(home, query, "Filters visible items")
    Rel(appmodel, store, "Mutates catalogue")
    Rel(appmodel, queuesvc, "Enqueues, edits, saves queue")
    Rel(appmodel, importer, "Imports URLs")
    Rel(appmodel, playback, "Play now, transport")
    Rel(importer, store, "Adds media")
    Rel(queuesvc, model, "Edits the queue playlist")
    Rel(queuesvc, playback, "Notifies of queue changes")
    Rel(store, model, "Creates/updates")
    Rel(model, db, "Persisted in")
    Rel(playback, cursor, "Advances")
    Rel(playback, locator, "Opens item")
    Rel(playback, engine, "Controls")
    Rel(locator, fs, "Resolves bookmark")
    Rel(importer, fs, "Scans, reads metadata")
    Rel(engine, av, "AVPlayer")
```

**Design system.** `Alfie/DesignSystem/` holds the tokens every redesigned view uses
instead of literal values: `Theme` (colour roles, each a dynamic `NSColor` with only a
dark value for now), `TextStyle` and `FontFace` (Inter, two weights
made from the one bundled variable font file), `Spacing`, `Radius`, `IconSize`,
`IconButtonSize`, `Metrics` (fixed sizes of the window's regions and components), `Elevation`,
`Motion`, `Icon` (Lucide names, backed by template SVGs in `Assets.xcassets/Icons`)
and `InteractionState` with `StateColors`, which resolve idle, hover, pressed,
selected, focused and disabled the same way for every component. Debug builds check at
launch that the font and every icon asset load, and have a Debug ▸ Design Gallery
window that shows every token and every component in every state.

**Components.** `Alfie/Components/` holds the building blocks of the redesigned screens.
They take plain values and closures (titles, `SubtitleTag`s, images, `MenuItem`s), never
SwiftData models, so pages pass in what they read and the gallery can show them with
sample data. `IconButton`, `PillButton`, `IconToggleGroup`, `TagChip`, `SearchField`,
`MediaCard`, `MediaListRow` with `ColumnHeader`, `QueueRow`, `TagRow`, `SuggestionRow`,
`ThumbnailView`, `TagSubtitle`, `PageHeader`, `SectionHeading`, `ProgressLine`,
`VolumeSlider`, `Toast` (shown by `ToastHost`, which replaced the status bar) and
`EmptyState`. Action buttons are `OutlineButton`s; `PillButton` is for Group and Sort. Buttons resolve their look through
`InteractiveButtonStyle`, which hands them an `InteractionState`; the
`forcedInteractionState` environment value overrides it for the gallery.

Menus are custom. `MenuItem` describes an entry (action, submenu or
separator); `MenuPanel` draws a menu and handles ↑ ↓ Return Space → ← Esc; `MenuPresenter`
shows each menu level in its own borderless, key `MenuWindow` and closes them all on a
choice, Esc, a click outside, or when another window becomes key. Submenus line up with
their row from the fixed row heights. `MenuButton` opens a menu below itself; the
`customContextMenu` modifier registers its view with `ContextMenuRegistry`, whose one
event monitor opens the smallest registered region's menu on right-click or
Control-click, so no view is laid over the content. A view that sets `tracksMenuOpen`
passes a binding down the environment; its `MenuButton`s and `customContextMenu` set it
while their menu shows (`MenuPresenter` calls back once the menu closes), so cards, rows
and headings keep their hover look with the pointer on the menu.

Seams used by the tests: `PlayerEngine`, `MediaLocator`, `MediaMetadataReading` and
`BookmarkCreating` are protocols, so `PlaybackController` and `MediaImporter` are
tested with fakes, and the store is tested against an in-memory SwiftData container.

## Level 4 — Code (domain model)

```mermaid
classDiagram
    class MediaItem {
        UUID id
        String title
        MediaKind kind
        TimeInterval duration
        Date dateAdded
        Date? dateCreated
        String path
        Data bookmark
        Data thumbnail
    }
    class TagCategory {
        UUID id
        String name
        TagColor color
        Int position
        Bool isFeatured
    }
    class Tag {
        UUID id
        String name
    }
    class Playlist {
        UUID id
        String name
        Date dateCreated
        Bool isQueue
        UUID? currentItemID
    }
    class PlaylistEntry {
        UUID id
        Int position
        TimeInterval resumePosition
    }
    MediaItem "*" -- "*" Tag : tagged with
    TagCategory "1" o-- "*" Tag : groups
    Playlist "1" *-- "*" PlaylistEntry : ordered entries
    PlaylistEntry "*" --> "1" MediaItem : refers to
```

Model rules (all enforced in `CatalogueStore`, all unit-tested):

- Every tag belongs to a category: the store creates and moves tags only into one.
  `Tag.category` stays optional in the schema because SwiftData relationships are.
- Tag names are unique **within a category**, so "Clint Eastwood" can be both a
  Producer and an Actor.
- Categories are shown featured first, each part by `position` (`TagCategory.shownOrder`);
  Move left / right swap positions with a neighbour of the same featuring. The stored
  colour is no longer shown.
- Deleting a category deletes its tags; `TagCategory.taggedItemCount` counts the
  media that loses them, for the confirmation. Deleting a tag or a playlist never
  deletes media. Deleting media removes the record only, never the file.
- A playlist holds ordered *entries*. Exactly one playlist has `isQueue = true`: it is
  created on first launch, cannot be renamed or deleted, and is never listed as a saved
  playlist.
- No playlist — the queue or a saved one — holds an item twice; adding skips items
  already present. (Repeats are deferred.)
- Enqueueing a tag copies the tag's current items (title order); it is a snapshot, not
  a live link.
- Saving the queue copies its entries into a new playlist; the two are independent
  afterwards.
- Merging tags moves every item to the surviving tag, then deletes the others.
- A failed read or save is never silent. `CatalogueStore.onError` reports it, and
  `AppModel` shows it as an alert. Every failed save is reported, but a failed read is
  reported only once until a read succeeds again. When a write depends on a read (the
  queue's existence, unique names, an already-imported path) and that read fails, the
  write is refused. `QueueService` saves through the store too.
- **Resume markers (queue only).** Each queue entry remembers where its item was stopped
  (`resumePosition`), and the queue remembers its current item (`currentItemID`); both persist.
  The position is stored on pause, on stop, when playback moves on, and as the app quits
  (`PlaybackController.rememberPosition(on:)`).
  Starting an item resumes at its marker; an item that plays to its end is reset to the start; the
  marker is forgotten when the entry leaves the queue. When the last item ends, the current item is
  cleared, so Play starts again from the top. Saved playlists carry no markers.

The schema is versioned. `CatalogueContainer` opens the store through
`CatalogueMigrationPlan`, which starts at `CatalogueSchemaV1`: the five models as they
were when versioning began, the same as the stores written before it. Optional or
defaulted additions need no new version. Anything else needs one, plus a migration stage.

## Key flows

**Import.** User picks or drops files/folders → `MediaImporter` expands folders, keeps
audio/video by uniform type, skips paths already catalogued and files AVFoundation says
it cannot play (`MediaMetadata.isPlayable`; the type alone does not tell), reads title, duration and
creation date, takes embedded artwork or a video poster frame as the thumbnail, creates a bookmark →
`CatalogueStore.addItem`. Items imported before the creation date was recorded are read
once, in the background at launch (`MediaImporter.backfillDateCreated`).

**Browse and search.** The Library shows all media as a grid or a list; a tag page shows
one tag's (`CatalogueQuery.tagID`). Both, and search, read `AppModel.library`
(`LibraryItems`), not a `@Query`: a `@Query` fetches every item again after any save,
even one that only tagged an item. `LibraryItems` holds the context's own objects, so a
changed item reaches the views that read it without a fetch, and it fetches again only
when SwiftData's `ModelContext.didSave` lists an inserted or deleted `MediaItem` (or says
everything is stale). Sections, sorting and the tag-page filter are worked out in `body`
from that list, so Observation redraws the page when a property they read changes; they
must not be kept in `@State`, where those reads would not be tracked. Search does not filter a page: `TopBarSearch` asks
`SearchSuggestions` for matching tags and files and shows them in a dropdown. A tag
opens its page (`AppModel.open`); a file calls `AppModel.revealInLibrary`, which selects
it, opens its details and posts a `RevealRequest` the grid or list scrolls to. ⌘F bumps
`AppModel.searchFocusRequest`, which focuses the field.

**Navigate.** The rail calls `AppModel.select`, which starts `NavigationHistory` afresh
on that page; Show Tagged calls `AppModel.open(.tag(id))`, which stacks the tag page so
Back (the page's arrow, ⌘[) returns. The playing screen is `Route.playing`, opened the
same way (there is one: opening it again returns to it); `NavigationHistory.page` is the
page under it, which `ContentView` keeps drawn, hidden, so it keeps its scroll position.
Leaving `.playing` pauses a video and ends full screen. A change of `page` clears the
selection and closes the details panel; the Queue panel stays. The right panel is one
`AppModel.rightPanel` value, so opening one panel replaces another; its width is one
remembered value once the user resizes it (until then 35% of the window,
`RightPanelWidth.initial`), fitted to the window by `RightPanelWidth.clamped`.

**Window chrome.** The window hides its title bar. `WindowChrome` makes the title bar as
tall as the top bar so the window's buttons sit centred in it, and applies that again
after each resize and full-screen change, since AppKit lays the title bar out afresh.
SwiftUI content takes the top bar's clicks, so `WindowDragArea`, behind the bar, moves
the window and handles a double-click as the system's title-bar setting says.

The grid and the list take the same `LibrarySection`s (`LibraryLayout.sections`: the
kept `LibrarySort`, grouped by the kept category on the Library) and draw them in a
`ScrollView` with lazy stacks, so only the cards or rows on screen are built. The list is
`MediaListRow`s under a `ColumnHeader` (one per group when grouped); its order comes from
the Sort pill, not the header. Both sit in a `LibraryScrollView`, which holds what they share
and hands them a `LibraryNavigator` to select and scroll with: click, ⌘- and ⇧-click
(through `ModifierClickRouter`, an event monitor that hit-tests each item's SwiftUI frame,
since SwiftUI taps never see modified clicks), the arrow keys, Esc and Delete on a view
behind the content (`libraryKeys`), and the card and row menu (`AppModel.libraryMenu`). A drag
reads the selection when it starts (`AppModel.dragIDs`). SwiftUI's `Table` was dropped
here: it built a hosted view per cell and made the list lag at 1,000 items.

Lazy stacks keep every card or row they have built, and once anything reads the app's
accessibility (VoiceOver, window managers, many utilities), SwiftUI walks every button
built so far each time it adds one. Each button also tracks the pointer. So cards, list
rows, queue rows and Tags-page rows draw their tag names and "+N" as plain text and leave
out their hover buttons, ⋯ included, until the pointer is over them
(`TagSubtitle.isInteractive`). The ungrouped grid is rows of cards in the `LazyVStack`, `columnCount` to a
row, not a `LazyVGrid`, which measured every row above the visible ones on each step.
`MediaListRow` and `MediaCard` are `Equatable` on what they show (not their closures) and
used with `.equatable()`, so a change to one item redraws its row and not every row
built so far. `LibraryLayout.sorted` reads each sort value once. Sorting tags by name
reads each name once too. The details panel's tag dropdown can list every tag of a category
and updates on each keystroke and each row the pointer crosses, so its rows are lazy, its
height is worked out from the row count rather than measured, and its window moves only
when its frame changes. The tags are listed only for the field in use, not for every
category each time the panel draws.
Measure with the large seed (see testing.md) and Instruments' Time Profiler on a
Release build.

**Tag in bulk.** Clicking a caption (or a row) selects media and opens `DetailPanel`.
A category's add-tag field lists `TagSuggestions.suggestions` (the category's tags not
on every selected item) and, when `TagSuggestions.offersCreate` says the name is new, a
"create" row that calls `CatalogueStore.createTag(named:in:tagging:)`. Picking a tag, an
outlined chip, or a chip's × calls `CatalogueStore.setTag` for every selected item. The
dropdown is a `FloatingDropdown`: a borderless child panel above the window that never
becomes key (so typing stays in the field), placed like the menus
(`MenuPresenter.place`), so nothing in the window covers or clips it. The tag menu is
`AppModel.tagMenu`; a deletion of a tag in use or a merge waits in
`AppModel.confirmation` for the user's yes, as does removing media from the library.

**Manage tags.** `TagsPage` lays out one column per category (`TagCategory.shownOrder`),
its tags ordered by the kept `TagSort` (amount or name, ascending or descending). The column heading's tag-plus
opens an inline field that calls `CatalogueStore.createTag(named:in:)`; its menu is
`AppModel.categoryMenu` (featuring, Move left / right, rename, delete). Deleting a
category with tags waits in `AppModel.confirmation` as `.deleteCategory`; deleting
leaves any tag page of its tags first. Dragging a tag row onto another column calls
`CatalogueStore.move(_:to:)`.

**Build a queue.** Adding a tag (*Add to Queue*, or dragging it onto the player bar) →
`QueueService.enqueue(tag:)`; adding media, or *Add All to Queue* →
`QueueService.enqueue(items:)`. Both
skip items already queued and report how many were added.

```mermaid
sequenceDiagram
    actor U as User
    participant S as TagsPage
    participant Q as QueueService
    participant DB as Catalogue store
    participant P as PlaybackController
    U->>S: add tag "Jazz" to Queue
    S->>Q: enqueue(tag: Jazz)
    Q->>DB: append entries for items not yet queued
    Q-->>P: queueDidChange(itemIDs)
    P->>P: sync cursor, keep current item
    Q-->>S: added 14, skipped 3
```

**Play now.** A Library Play button, a list row's double-click or Play now →
`AppModel.play(fromPage:)` → `PlaybackController.play(_:startingAt:)` with the item, or with the
multi-selection in the page's order. That calls `QueueService.replace(with:)`, which keeps the
entries of items staying queued (so their resume markers) and removes the rest. The controller
ignores the queue's change notification while it does this and sets its cursor with
`PlaybackQueue.replace(ids:startAt:)` itself; following the edit would briefly load the old
queue's next item. Play on a Queue panel row is `jump(to:)`, which keeps the queue.

**Shuffle** lives in `PlaybackQueue`: `original` is the queue's order and `order` the play
order. Unshuffled they are equal. Shuffled, `order` is a second list that `sync(ids:)` edits
only by dropping removed items and appending added ones; `move(_:before:)` reorders it alone.
`PlaybackController.playNext` and `place(_:before:)` edit the queue's order while unshuffled
and the play order while shuffled, so the Queue panel, which lists `playOrder` while shuffled,
reorders whichever one it shows. Unshuffling sets `order = original`. The shuffled order is not
saved.

**Playlists** have no UI for now ([proposal 0004](proposals/0004-features-awaiting-design.md)). `QueueService.saveAsPlaylist`
and the stored playlists stay in the kit.

**Keyboard.** A key press reaches `ShortcutRouter` (a local key-down monitor), which
asks `KeyBindings` for the action. A chord with ⌘ or ⌃ is performed wherever focus is.
A chord without (Space, ← / → by default) is performed only if `AppModel.playerHasFocus`
is true and an item is loaded; otherwise the event is passed through untouched, so
arrows and Space keep their normal meaning in the grid, the panels and text fields.
Player focus is set when playback is started or the player is clicked, and cleared
when any other view takes focus; opening the playing screen sets it. While a video is
full screen the player always has the keys, from any of the app's windows (in macOS full
screen the title bar is a window of its own), except while text is being edited. Menus read the same bindings, so they always display
the current shortcut.

## Testing strategy

| Level | Tooling | Covers |
|---|---|---|
| Unit | Swift Testing, `swift test --package-path MediaCatalogueKit` | Query, navigation history, store (incl. categories, merge), queue service, play-order cursor, importer, thumbnails, playback controller, key bindings |
| E2E | XCUITest, `AlfieUITests` | Real app, real `AVPlayer`: browse grid/list, search, bulk-tag in the panel, build a queue from tags and items, play now, navigation and the right panel, transport, keyboard shortcuts |

In E2E runs the app is launched with `-ui-testing`: it uses an in-memory store
(or one on disk, for relaunch scenarios) and imports generated media (`SilentWAV`, `TestVideo`) through the real import pipeline,
so runs are isolated and never touch the user's catalogue. The E2E scenarios are
listed in [testing.md](testing.md).
