# Alfie — Architecture (C4)

A native macOS app that catalogues audio and video files **by reference** (files stay
where they are), lets the user tag them with categorised tags, build an ad-hoc play queue from tags
and single items (optionally saved as a playlist), and play it with a built-in player.

The diagrams follow the [C4 model](https://c4model.com): Context → Containers →
Components → Code. They are written in Mermaid and render on GitHub and in most
Markdown viewers.

Companion documents:

- [ux-spec.md](ux-spec.md) — screens, interactions, and the UX decisions behind them.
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
        Container(ui, "Alfie.app", "Swift 6, SwiftUI, AppKit", "Sandboxed app process. Native window: sidebar, home grid/list, Queue, Tags and Playlists pages, tag panel, player bar, settings.")
        Container(kit, "MediaCatalogueKit", "Swift package, linked in-process", "Domain model and all behaviour: catalogue, tag categories, tagging, the queue, playlists, import, thumbnails, playback. No UI code.")
        ContainerDb(db, "Catalogue store", "SwiftData on SQLite", "Media records (title, kind, duration, bookmark, thumbnail), tag categories, tags, the queue, saved playlists. Lives in the app's sandbox container.")
        ContainerDb(prefs, "Preferences", "UserDefaults", "Appearance override (hidden; the app is dark only), home view mode (grid / list), home list sort, tags shown per item, keyboard bindings, skip interval.")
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
  read of each one loads a file; `ThumbnailCache` (`Thumbnail.swift`) keeps the
  decoded images so that happens once per thumbnail.
- **The queue is data, not player state.** It is a persisted, ordered list in the
  store; the player only holds a cursor into it. That is what lets it survive
  relaunch, be edited while playing, and be saved as a playlist by copying.

## Level 3 — Components

```mermaid
C4Component
    title Components — Alfie.app + MediaCatalogueKit

    Container_Boundary(ui, "Alfie.app (SwiftUI)") {
        Component(appmodel, "AppModel", "@Observable", "Composition root. Owns UI state: sidebar selection, search, view mode, media selection, open playlist and category, status and errors.")
        Component(names, "NamePromptModel", "@Observable", "The name sheet (new or renamed category, tag, playlist; saving the queue) and the offer of an existing tag when a new tag's name is taken.")
        Component(video, "VideoScreenController", "@Observable", "The full-window video screen and macOS full screen: entered by the user, left on Esc or when playback moves to audio.")
        Component(sidebar, "SidebarView", "SwiftUI", "Quick links (Home, Queue, Tags, Playlists) and one section per tag category. Tags and media can be dragged onto Queue to add them.")
        Component(home, "HomeView", "SwiftUI", "Search plus grid (MediaGridView) or list (MediaTableView) of media.")
        Component(panel, "TagPanel", "SwiftUI", "Opens on selection. Toggle chips per category edit the tags of all selected media; metadata in a two-column grid.")
        Component(pages, "QueuePage / TagsPage / PlaylistsPage", "SwiftUI", "Edit the queue; manage categories and bulk-edit tags; browse saved playlists.")
        Component(chrome, "PlayerBar, VideoSurface", "SwiftUI + AVKit", "Transport, queue button, video output. Holds player focus; accepts dragged tags and media.")
        Component(keys, "ShortcutRouter + KeyboardSettings", "AppKit event monitor + SwiftUI", "Maps key presses to actions using the bindings. Keys without ⌘ act only while the player has focus. Settings pane records and validates shortcuts.")
    }

    Container_Boundary(kit, "MediaCatalogueKit") {
        Component(store, "CatalogueStore", "Swift", "All catalogue mutations: media, categories, tags (incl. merge), tag assignment, saved playlists.")
        Component(queuesvc, "QueueService", "Swift", "The one persistent queue: enqueue media or a tag's media (deduplicated), insert, remove, reorder, clear, save as playlist.")
        Component(bindings, "KeyBindings", "Pure Swift", "Actions, key chords, defaults, conflict rules, Codable for persistence.")
        Component(query, "CatalogueQuery + TagFilter", "Pure Swift", "Which items are visible: search over title, file name and tag names; narrowed to media with all selected tags.")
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

    Rel(sidebar, appmodel, "Selects quick link or tags; adds to queue")
    Rel(home, appmodel, "Binds to")
    Rel(panel, appmodel, "Binds to")
    Rel(pages, appmodel, "Binds to")
    Rel(chrome, appmodel, "Binds to")
    Rel(keys, bindings, "Looks up action for a key chord")
    Rel(keys, appmodel, "Performs action")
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
dark value for now), `TextStyle` and `FontFace` (PP Mori, registered for the process at
launch from the bundled `.otf` files), `Spacing`, `Radius`, `IconSize`,
`IconButtonSize`, `Metrics` (fixed sizes of the window's regions and components), `Elevation`,
`Motion`, `Icon` (Lucide names, backed by template SVGs in `Assets.xcassets/Icons`)
and `InteractionState` with `StateColors`, which resolve idle, hover, pressed,
selected, focused and disabled the same way for every component. Debug builds check at
launch that every font face and icon asset loads, and have a Debug ▸ Design Gallery
window that shows every token and every component in every state.

**Components.** `Alfie/Components/` holds the building blocks of the redesigned screens.
They take plain values and closures (titles, `SubtitleTag`s, images, `MenuItem`s), never
SwiftData models, so pages pass in what they read and the gallery can show them with
sample data. `IconButton`, `PillButton`, `IconToggleGroup`, `TagChip`, `SearchField`,
`MediaCard`, `MediaListRow` with `ColumnHeader`, `QueueRow`, `TagRow`, `SuggestionRow`,
`ThumbnailView`, `TagSubtitle`, `PageHeader`, `SectionHeading`, `ProgressLine`,
`VolumeSlider`, `Toast` and `EmptyState`. Buttons resolve their look through
`InteractiveButtonStyle`, which hands them an `InteractionState`; the
`forcedInteractionState` environment value overrides it for the gallery.

Menus are custom (A4 in proposal 0003). `MenuItem` describes an entry (action, submenu or
separator); `MenuPanel` draws a menu and handles ↑ ↓ Return Space → ← Esc; `MenuPresenter`
shows each menu level in its own borderless, key `MenuWindow` and closes them all on a
choice, Esc, a click outside, or when another window becomes key. Submenus line up with
their row from the fixed row heights. `MenuButton` opens a menu below itself; the
`customContextMenu` modifier registers its view with `ContextMenuRegistry`, whose one
event monitor opens the smallest registered region's menu on right-click or
Control-click, so no view is laid over the content.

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
    TagCategory "0..1" o-- "*" Tag : groups
    Playlist "1" *-- "*" PlaylistEntry : ordered entries
    PlaylistEntry "*" --> "1" MediaItem : refers to
```

Model rules (all enforced in `CatalogueStore`, all unit-tested):

- A tag belongs to at most one category; a tag with none is *uncategorised*.
- Tag names are unique **within a category**, so "Clint Eastwood" can be both a
  Producer and an Actor.
- Colour belongs to the category; its tags inherit it. Uncategorised tags are grey.
- Deleting a category keeps its tags (they become uncategorised). Deleting a tag or a
  playlist never deletes media. Deleting media removes the record only, never the file.
- A playlist holds ordered *entries*. Exactly one playlist has `isQueue = true`: it is
  created on first launch, cannot be renamed or deleted, and is hidden from the
  Playlists page.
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
  Starting an item resumes at its marker; an item that plays to its end is reset to the start; the
  marker is forgotten when the entry leaves the queue. When the last item ends, the current item is
  cleared, so Play starts again from the top. Saved playlists carry no markers.

The schema is versioned. `CatalogueContainer` opens the store through
`CatalogueMigrationPlan`, which starts at `CatalogueSchemaV1`: the five models as they
were when versioning began, the same as the stores written before it. Optional or
defaulted additions need no new version. Anything else needs one, plus a migration stage.

## Key flows

**Import.** User picks or drops files/folders → `MediaImporter` expands folders, keeps
audio/video by uniform type, skips paths already catalogued, reads title, duration and
creation date, takes embedded artwork or a video poster frame as the thumbnail, creates a bookmark →
`CatalogueStore.addItem`. Items imported before the creation date was recorded are read
once, in the background at launch (`MediaImporter.backfillDateCreated`).

**Browse and search.** Home shows all media as a grid or a list. The search field
filters by title, file name and tag name (`CatalogueQuery`). Selecting tags in the
sidebar narrows Home to media with all of them (`TagFilter`).

The list never reads the SwiftData models while drawing. `ContentView` filters once per
redraw and builds a `MediaRow` per visible item (`MediaRow.rows`, sorted by the kept
`HomeSort`). Each row holds plain values: title, kind, duration, dates, tag chips as name
and colour, and whether the item is queued or current. The table's cells read only
these, and since rows are `Equatable`, an unchanged one is not redrawn. The table body
doesn't read the selection: a drag reads it when it starts (`MediaRow.dragIDs`), and a
separate view opens the tag panel when it changes. The tag limit is read once for the
table, not once per row.

**Tag in bulk.** Clicking a caption (or a row) selects media and opens `TagPanel`.
Toggling a chip calls `CatalogueStore.setTag` for every selected item.

**Build a queue.** Adding a tag (*Add to Queue*, or dragging it onto Queue) →
`QueueService.enqueue(tag:)`; adding media, or *Add All to Queue* →
`QueueService.enqueue(items:)`. Both
skip items already queued and report how many were added.

```mermaid
sequenceDiagram
    actor U as User
    participant S as SidebarView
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

**Play now.** Thumbnail click or double-click → `PlaybackController.playNow(item)`:
jump to the item if queued, else `QueueService.insert(item, after: current)` and jump. With nothing
loaded, the item is appended to the end of the queue. Either way it starts at its resume marker.
The rest of the queue is untouched. Nothing replaces the queue; only *Clear* empties it.

**Save a playlist.** Queue page → *Save as Playlist…* → `QueueService.saveAsPlaylist`.
A saved playlist returns to the queue through *Add to Queue*.

**Keyboard.** A key press reaches `ShortcutRouter` (a local key-down monitor), which
asks `KeyBindings` for the action. A chord with ⌘ or ⌃ is performed wherever focus is.
A chord without (Space, ← / → by default) is performed only if `AppModel.playerHasFocus`
is true and an item is loaded; otherwise the event is passed through untouched, so
arrows and Space keep their normal meaning in the grid, sidebar and text fields.
Player focus is set when playback is started or the player is clicked, and cleared
when any other view takes focus. While a video is on screen the player always has the keys,
from any of the app's windows (in macOS full screen the toolbar is a window of its own),
except while text is being edited. Menus read the same bindings, so they always display
the current shortcut.

## Testing strategy

| Level | Tooling | Covers |
|---|---|---|
| Unit | Swift Testing, `swift test --package-path MediaCatalogueKit` | Tag filter, query, store (incl. categories, merge), queue service, play-order cursor, importer, thumbnails, playback controller, key bindings, selection rules |
| E2E | XCUITest, `AlfieUITests` | Real app, real `AVPlayer`: browse grid/list, search, bulk-tag in the panel, build a queue from tags and items, play now, save a playlist, transport, keyboard shortcuts |

In E2E runs the app is launched with `-ui-testing`: it uses an in-memory store and
imports generated media (`SilentWAV`, `TestVideo`) through the real import pipeline,
so runs are isolated and never touch the user's catalogue. The E2E scenarios are
listed in [testing.md](testing.md).
