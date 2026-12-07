# Alfie — UX specification

The app is being redesigned ([proposal 0003](proposals/0003-design-revamp.md)). It is
dark only: there is no appearance setting. Screens not yet rebuilt still use SwiftUI
system controls, SF Symbols and system colours; rebuilt ones use the design system
(PP Mori, Lucide icons, the colour roles in `Alfie/DesignSystem/`).

## The model in one paragraph

Media is organised with **tags grouped into categories**. Listening and watching is
organised around **one queue**: the list of what is playing and what comes next. It
always exists. Users build it ad hoc — add a tag to it to queue everything with that
tag, add or remove single items — and may save it as a named playlist. Saved
playlists are the exception, not the main route.

## Window layout

```
┌────────────┬────────────────────────────────────────────┬──────────────┐
│ Sidebar    │ Toolbar: title · page buttons │ 🔍 search (fixed width)    │
│            ├────────────────────────────────────────────┬──────────────┤
│ Home       │                                            │ Side panel   │
│ Queue   12 │   Detail: Home grid/list, Queue, Tags page │ (Home: tags; │
│ Tags       │   or Playlists page                        │ Tags/Playl.: │
│ Playlists  │                                            │ PRODUCER   ＋│
│            │                                            │ [tag] [tag]  │
│ PRODUCER   │                                            │ [tag][tag]   │
│  tag       ├────────────────────────────────────────────┤ ACTOR      ＋│
│ ACTOR      │ status: "12 items" · last message          │ Kind   Audio │
├────────────┴────────────────────────────────────────────┴──────────────┤
│ Player bar: ⏮ ⏯ ⏭ · title + scrubber · shuffle, repeat, volume, queue  │
└────────────────────────────────────────────────────────────────────────┘
```

The side panel belongs to the page: on Home it is the tag panel, on the Tags page the
open category's tags, on the Playlists page the open playlist's items. The Queue page
has none. The panel slides in from the right edge of the detail area, its divider
with it; the page narrows in one step and the sidebar never moves.

A playing video is never shown inside a page; it fills the window (see "Video").

## Sidebar

**Section 1 — quick links** (no header): Home, Queue, Tags, Playlists.

- **Queue** shows a count badge. Tags and media can be dragged onto it to add them
  (see "Queue").

**Section 2 — tags**, one collapsible section per tag category (e.g. Producer, Actor,
Genre), in creation order:

- Header: category name, with a chevron at the trailing edge that shows only while the
  pointer is over the header. Clicking anywhere on the header collapses or expands the
  section. The chevron's side has the same padding as the name's (allowing for the
  icon's own bounding box).
- Rows: the category's tags, alphabetical, each with its item count. Rows are text
  only (no icon) and use the small sidebar row size; the quick links keep the
  regular size. A row can be dragged onto Queue
  to add the tag.
- Header context menu: New Tag in <category>…, Rename, Colour, Delete Category.
- Tag context menu: Add to Queue, Rename, Move to Category ▸, Delete Tag.
- An **Uncategorised** section appears only while uncategorised tags exist.

Selection: a quick link is exclusive. Tags can be multi-selected (⌘-click, ⇧-click);
selecting tags shows Home **narrowed** to media that has *all* of them. There is no
Any/All switch: **selecting tags narrows, adding tags to the queue widens.** (The
selection rule is implemented and tested in `SidebarItem.normalize`.)

## Home

- **Search** (toolbar): matches title, file name and tag names; case- and
  accent-insensitive. Combines with the sidebar tag filter.
- **View mode** (toolbar segmented control, remembered): Grid or List.
- **Import** (toolbar, tray-and-arrow icon): Home only. While an import runs, the status
  bar shows a progress bar, "Importing N of M", and **Stop**. Stopping keeps what was
  imported so far, and the summary begins "Import stopped." Only one import runs at a
  time: starting another meanwhile says so in the status bar.

### Toolbar

Each page's buttons sit in one group; the search field is always its own group after
them, at a fixed width so it never collapses to an icon (`.searchable` did while the
sidebar animated). Home: view mode, Import. Queue: Save as Playlist…, Clear. Tags: New
Category. Playlists: New Playlist (text-badge-plus icon).

### Grid mode

Grid of fixed-width cards (200 pt). A narrower page (the side panel open) shows fewer
columns; cards never resize.

- **Thumbnail** (16:9, rounded): video poster frame or embedded audio artwork;
  otherwise a generic placeholder (music note for audio, film for video). A video frame
  is fitted on black, so a vertical video shows whole with bars at the sides; artwork
  fills the frame. Duration
  badge bottom-right. The playing item shows a speaker badge; queued items show a
  small queue badge.
- **Click the card (thumbnail or caption) → select**, which opens the tag panel.
  ⌘/⇧-click anywhere on the card extends the selection. Esc clears it.
- **Double-click → play now.**
- Clicking the one selected card again, or clicking empty space, clears the selection
  and closes the tag panel.
- **Hover buttons**: a **Play** button in the middle of the thumbnail (play now, see
  "Queue") and an **Add to Queue** button in its top-right corner (a checkmark once
  queued), so a batch can be queued before anything plays. Only Play plays.
- **Caption**: title (one line), then tag pills coloured by category, up to the limit
  in Settings ▸ General (three by default), and "+N" for the rest. Clicking "+N" selects the card (opening the panel).
- Can be dragged onto Queue or a saved playlist to add it.
- Context menu: Play Now, Add to Queue, Add to Playlist ▸, Show in Finder,
  Remove from Catalogue.

### List mode

Sortable table: Play / Add to Queue buttons, Title, Tags (pills, limited as in the
grid), Duration, Date Created, Date Added. The sort is remembered when leaving Home
and across launches. Date Created comes from the file's metadata (for a video without
a creation-date tag, the container's own creation time) and is empty when the file
has none. Row click selects (opens the tag panel); double-click or the row's Play button
plays. Clicking empty space clears the selection and closes the panel.
Same dragging and context menu.

## Tag panel (right side)

What "select" means: **selecting media opens this panel, and the panel edits the
tags of everything selected.**

- Header: thumbnail and title for one item; "N items selected" for several.
- **Tags**
  - Filter field at the top (filters tag names across all categories).
  - One block per category, in sidebar order, collapsible (shares the sidebar's
    collapsed state). Header: name and **＋** (new tag in that category, assigned to
    the selection immediately). If the category already has a tag of that name, an
    alert offers **Use Existing Tag**, which assigns that tag instead.
  - Tags are **toggle chips in a wrapping flow**, coloured by category: applied tags
    first, then the rest alphabetically. Chips size to their text, so short and long
    names both fit without truncation. A category with more than about 20 unapplied
    tags shows the first rows and "Show all N".
  - Chip states: **on** (every selected item has it), **off** (none), **mixed** (some
    — shown with a dash; one click sets it on all, a second removes it from all).
  - Right-clicking a chip shows the tag's menu (as in the sidebar): Add to Queue,
    Rename…, Move to Category ▸, Delete Tag.
  - Changes apply immediately; there is no Save button.
- **Metadata**, below the tags, as a **two-column grid** (label left, value right):
  Title, File name, Kind, Duration, Date created (when the file has one), Date added,
  Location (with Show in Finder). With
  several items selected: Items, Total duration.
- The panel opens on the first selection and stays open (so the grid reflows once,
  not on every click). It closes when the selection is cleared (a click on empty space or
  on the selected card), with Esc, or with View ▸ Hide Tag Panel (⌥⌘I).

## Queue

The queue is the single, always-present, ordered list of what is playing and what is
next. It is saved with the catalogue and survives relaunch.

**Adding**

"Add" always means *append to the queue*. Adding never takes anything out.

- **Add a tag** → appends every item that has that tag *now*, in title order. It is a
  snapshot, not a live link.
- **Add media** (a card, a row, a multi-selection) → appends them.
- Two ways to add, always both available:
  - **Add to Queue** on a card's hover button or row button, in the context menu and by
    shortcut;
  - **dragging** the tag or media onto the sidebar Queue row, the Queue page, or the
    player bar.
- No list holds an item twice. An item already in the queue is skipped, and the status
  bar reports "Added 14, 3 already in queue".
- Adding several tags gives their union. For media that has *both* of two tags,
  select the two tags (Home narrows), select the cards and use Add to Queue.

**Playing**

- **Play now** (a Play button, or double-click on the Queue page or in a playlist): if the item is in the queue, jump to
  it; otherwise insert it right after the current item and jump to it. The rest of the
  queue is kept.
- Nothing ever replaces the queue. The only way to discard it is the **Clear**
  button on the Queue page (to play just one tag: Clear, then add the tag).
- When the last item ends, playback stops; the queue stays as it is.

**Queue page** (quick link, or the queue button in the player bar)

- Ordered list: thumbnail, title, tags, duration. The playing row is highlighted.
- Drag to reorder; Delete or the context menu removes an item; double-click jumps.
- Toolbar: **Save as Playlist…**, **Clear**.
- Empty state explains: "Add a tag or media to start a queue."

**Shuffle and repeat** change the play order only; the queue list keeps its order.

## Video

- Any Play button (Home, a playlist, double-click on the Queue page) shows the Queue
  page. For a video it also puts the window into macOS full screen, showing only the
  video with the player bar beneath it. The bar's full-screen button does the same.
- Nothing else enters full screen: the queue moving on to a video by itself does not.
- Esc, the bar's buttons, or leaving full screen returns to the Queue page and
  **pauses** the video. The toolbar, sidebar and page are as they were.
- When playback moves to an audio item or stops, full screen ends by itself.
- A later iteration may float the controls over the video instead.

## Tags page

For managing categories and their tags.

- The page shows one **card per category**: name, tag count and a **colour dot**.
  Choosing a colour from the dot recolours every tag in the category (tags always
  take their category's colour; uncategorised tags are grey). An Uncategorised card
  appears while uncategorised tags exist. Toolbar: **New Category**.
- **Clicking a card opens the side panel** with that category's tags (click again or ✕
  to close).
  - At the top, an always-present **Add a tag** field: type a name, Return adds it and
    keeps the caret there for the next one.
  - Rows: name and item count; a **trash** button shows on hover. An unused tag is
    deleted at once; a tag on media asks first.
  - Row context menu: Show Media, Add to Queue, Rename, Move to Category ▸, Merge
    Into ▸ (another tag of the category), Delete.
  - A row can be dragged onto Queue to add the tag, or onto another category card to
    move it there.
- Card context menu: Rename, Colour, Move Up / Down, Delete Category (tags are kept,
  uncategorised).

## Playlists page

Saved playlists are rare, so they live behind one quick link.

- One **card per playlist**: name, item count, total duration, and an Add to Queue
  button.
- **Clicking a card opens the side panel** with its ordered items: drag to reorder,
  trash on hover removes, double-click plays now. Its ⋯ menu: Add to Queue, Rename,
  Delete.
- Media dragged onto a card or the panel is added to that playlist.
- Like the queue, a saved playlist holds each item once.
- A playlist is created by **Save as Playlist…** on the Queue page, or empty from here.

## Player bar

Previous, play/pause, next; title; scrubber with elapsed/total; shuffle; repeat
(off / all / one); volume; a full-screen button while a video is current; queue button
with count. Previous restarts the item when
more than 3 s in. Dragging a tag or media onto the bar adds it to the queue.

## Keyboard

Every action below has a shortcut that the user can change in **Settings ▸ General**

- **Tags shown per item on Home**: 1, 2, 3 (default), 5 or All.

**Settings ▸ Keyboard**.

| Action | Default |
|---|---|
| Play / Pause | Space |
| Rewind 10 s | ← |
| Fast-forward 10 s | → |
| Next item | ⌘→ |
| Previous item | ⌘← |
| Volume up / down | ⌘↑ / ⌘↓ |
| Mute | ⌘M is taken by Minimise; default unassigned |
| Add selection to Queue | ⌘↩ |
| Show Queue | ⌘U |
| Show / hide tag panel | ⌥⌘I |
| Find (focus search) | ⌘F |
| Import media | ⌘O |

**Player focus** — the rule for keys without ⌘, as in VLC and QuickTime:

- Space and ← / → act on playback only while **the player has focus and something is
  loaded** (playing or paused). Otherwise they keep their normal meaning: arrows move
  the selection or the caret, Space types a space.
- The player is the video surface plus the player bar. It takes focus when the user
  **starts playback** (a Play button, double-click, the bar's play button) or **clicks it**.
  It loses focus when the user clicks or tabs anywhere else — the grid, the sidebar,
  the tag panel, a text field.
- While a video is on screen the player always has the keys, wherever the user clicks
  or tabs (the video, the bar, the full-screen toolbar), except in a text field.
- Focus is visible: a focus ring on the video surface, or on the player bar when the
  item is audio.
- Seeking clamps to the start and end of the item; it never skips to another item.
- Shortcuts with ⌘ (next, previous, volume, add to queue, …) work wherever focus is.

Other rules:

- Fixed, not configurable: Esc (clear selection / close), Delete (remove), ⌘A, ⌘Q,
  ⌘W, ⌘, and the other system-standard shortcuts.
- Menus and tooltips always show the current binding, not the default.
- A rebound shortcut follows the same rule: without ⌘ or ⌃ it needs player focus.

**Settings ▸ Keyboard**

- Table of actions with their current shortcut. Click a shortcut to record a new one;
  Esc cancels; Delete clears it (the action stays available from menus).
- A shortcut already used by another action, or by a fixed/system shortcut, is refused
  with a message naming the conflict — never silently reassigned.
- **Skip interval**: 5, 10 (default), 15 or 30 seconds, used by rewind/fast-forward.
- **Restore Defaults** resets everything on the pane.

---

## Decisions taken

| Topic | Decision |
|---|---|
| Appearance | Dark only until a light theme is designed. The appearance setting is hidden, not deleted (proposal 0003, D1). |
| Typeface and icons | PP Mori, bundled; Lucide icons, bundled as template SVGs. No SF Symbols in redesigned screens (D2, D3). |
| Selecting | Card click (or row click) selects and opens the tag panel; tagging happens there, in bulk. Only Play buttons play. |
| Tag panel layout | Tags as wrapping chips per category; metadata as a two-column grid. |
| Tags quick link | Category cards; a category's tags are edited in the side panel. |
| Side panel | Inside the detail area, per page; never on the Queue page. |
| Video | Plays in macOS full screen from the Queue page; never previewed on Home. |
| Many tags per category | Collapsible sections in the sidebar and the panel. |
| Playback and the queue | Play-now inserts and jumps. There is no "replace queue"; only Clear discards it. |
| Building a queue | Add tags or media, by "Add to Queue" or by dragging onto Queue. An added tag is a snapshot. |
| Several tags selected | Home narrows to media with all of them. No Any/All switch. |
| Duplicates | No list holds an item twice (queue and saved playlists). Repeats are deferred. |
| Persistence | The queue survives relaunch. |
| Mixed state | Dash chip; first click applies to all selected. |
| Audio / Video filters | Removed. |
| Keyboard | Configurable in Settings. Space and ← / → act only while the player has focus, as in VLC. |
| Play now with nothing loaded | The item is appended to the end of the queue and played. |
| Language | English only. No localisation is planned. |
| Catalogue size | Home stays responsive (scrolling, selecting, searching) with up to 1,000 items. Typical use is a few hundred videos. |
| Resuming | Each queued item remembers where it was stopped and resumes there; the queue remembers its current item. Both survive relaunch. An item played to its end starts over next time. |

## Open points

1. **Pausing after clicking away.** With the VLC-style rule, once the user clicks a
   caption to tag something, Space no longer pauses until they click the player
   again. That is the price of arrows and Space behaving normally in the grid.
   *Suggested mitigations, both cheap:* the keyboard's media keys (⏯ ⏭ ⏮) always
   control playback regardless of focus, and a configurable ⌘-shortcut for Play/Pause
   is offered (unassigned by default).

2. **Audio has no picture to focus.** For audio the focus target is the player bar,
   which is a thin strip. The focus ring must be obvious, or users will not know why
   Space sometimes works.
