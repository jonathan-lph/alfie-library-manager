# Alfie — UX specification

The app follows the design in [docs/design/Alfie.pdf](design/Alfie.pdf), built with the
design system (Inter in place of the design's PP Mori, Lucide icons, the colour roles
in `Alfie/DesignSystem/`). It is dark only: the appearance setting is hidden. Only system
dialogs (the name prompt, confirmations, alerts, the file picker) keep the system's look.
Features still waiting for a design are in
[proposal 0004](proposals/0004-features-awaiting-design.md).

## The model in one paragraph

Media is organised with **tags grouped into categories**. Listening and watching is
organised around **one queue**: the list of what is playing and what comes next. It
always exists. Users build it ad hoc — add a tag to it to queue everything with that
tag, add or remove single items. Saved playlists exist in the catalogue but have no UI
for now ([proposal 0004](proposals/0004-features-awaiting-design.md)).

## Window layout

```
┌───────────────────────────────────────────────────────────────────────┐
│ ● ● ●                  🔍 Search files and tags                       │ top bar
├──────┬──────────────────────────────────────────────┬─────────────────┤
│ [▥]  │ ← Library                         [▦] [▤]    │ Right panel  [⇥]│
│ [◇]  │                                              │ details or Queue│
│ rail │  page: Library, a tag page, Tags, or playing │                 │
│      │                                              │                 │
│      │                                              │                 │
│      │           ┌ toast: last message ┐            │                 │
├──────┴──────────────────────────────────────────────┴─────────────────┤
│ Player bar                                                            │
└───────────────────────────────────────────────────────────────────────┘
```

- **Top bar**, across the full width on every page: 50 pt tall, the search field with
  8 pt above and below (shorter than the design's 72 pt), with a divider along its
  bottom edge like the other regions. The window's own buttons are centred in it, 10 pt
  apart (wider than the system's 9), and the search field sits in the middle. It stands
  in for the title bar: dragging it moves the window and double-clicking it zooms (or
  whatever System Settings says).
- **Rail**: Library and Tags, medium icon buttons in a 56 pt rail. The current page's item is highlighted; a tag page keeps
  Library highlighted, and the playing screen keeps the item of the page it was opened
  from (the design draws it with Library lit).
- **Pages**: the Library, a tag page (one tag's media), the Tags page and the playing
  screen (see Video). A page opened
  from another (a tag page from the Tags page, a subtitle or search) has a back arrow, and View ▸ Back (⌘[)
  returns to where the user came from. The rail starts afresh, with nothing to go back
  to.
- **Right panel**: one slot, holding one panel at a time. The details panel (the
  selection's tags and metadata) belongs to the Library and tag pages, and to the playing
  screen when the player bar's thumbnail opens it; the Queue panel shows on every page. Opening one replaces the other; the collapse button at its top
  right closes it. Changing page closes the details and keeps the Queue panel. Opening
  the Queue panel clears the selection, since the details it replaces showed it.
- A panel has the pages' insets, and its title and collapse button are centred on one
  line.
- The panel slides in over the page's right edge; the page narrows in one step. It
  opens at 35% of the window. Its leading edge resizes it: drag between 360 pt and half
  the window. Once resized, that width is kept, across launches too; double-click the
  edge to return to 35%. One width for every panel.

A playing video is never shown inside a page; it fills the window (see "Video").

## Library

- **Search** (top bar, every page; design pages 2 and 11): typing shows a
  dropdown under the field. It does not narrow the page.
  - It lists up to 3 tags whose name matches, then up to 6 files whose title, file
    name or tags match, each with its tags as plain text (limited like the Library).
    Matching ignores case and accents; a match at the start comes first, and a file
    matched by its own name before one matched only through a tag.
  - Choosing a tag opens its tag page. Choosing a file shows the Library with it
    selected, scrolled to, and its details open. The field then clears.
  - ↑ and ↓ move the highlight (the pointer moves it too); Return chooses it, and does
    nothing with nothing highlighted; Esc closes the dropdown, a second Esc leaves the
    field. With no match the dropdown says so. ⌘F puts the caret in the field.
- **View mode** (the header's switch, remembered): Grid, Small Grid (grid-3x3: the same
  cards with thumbnails two thirds as wide, 166 pt) or List.
- **Import**: File ▸ Import (⌘O), dragging files onto the window, or the empty
  Library's button. Files dragged over the window dim it behind a dashed outline: "Drop
  to import", "Accepting audio, video, or folders." (the app's own drags never show it).
  While an import runs, the toast shows "Importing N of M", a progress line, and
  **Stop**. Stopping keeps what was imported so far, and the summary begins "Import
  stopped." Only one import runs at a time: starting another meanwhile says so.
  A file macOS cannot play (an MKV, say, or a damaged MP4) is not imported; the summary
  counts it as "not playable media".
- **Empty**: with nothing imported, the Library shows "Empty library", "Import audio and
  video files to start." and an Import Media… button; Group, Sort and the grid / list
  switch are hidden.

### Grid mode

Design pages 8 and 9. The page header reads "Library" with the grid / list switch;
under it two pills, **Group** and **Sort**.

Grid of fixed-width cards (200 pt), top-aligned. A narrower page (the side panel open)
shows fewer columns; cards never resize. The cards scroll under the pills with a small
gap below them.

- **Group** (remembered across launches): None, or one category. Grouped, the grid
  shows a heading per tag of that category that has items, A–Z, then "No <category>"
  for items without one. An item with two tags of the category appears under both; it
  is still one item to select. Each group is one row of cards that scrolls sideways;
  ← → move along the cards, ↑ ↓ to the same place in the group above or below. The
  pill reads "Grouped by: Mood". While the pointer is on a group's heading (grid or
  list), an **Add to queue** button (list-plus) beside its title queues the group's
  items in the order shown; VoiceOver has it as the heading's action.
- **Sort** (shared with the list, remembered): Title, Added At, Duration or Date
  Created, ascending or descending; ties fall back to title A–Z. Grouped, the sort
  applies inside each group. The pill reads "Sort" for the default (Title, A–Z) and
  "Sorted by: …" otherwise. Both pills open a menu with a tick at the right of the
  current choice.
- **Thumbnail** (16:9, rounded): video poster frame or embedded audio artwork;
  otherwise the grey placeholder. A video frame is fitted on black, so a vertical video
  shows whole with bars at the sides; artwork fills the frame. Duration badge
  bottom-right. Cards show no playing or queued badge (the design has none).
- **Hover preview** (video only): after the pointer rests on a card for about
  0.3 s, the thumbnail steps through 30 still frames, taken evenly across the video,
  at about 4 a second, looping, silently, with no progress line. Frames appear as they
  are made the first time; later hovers read them from the cache. Leaving shows the
  poster frame again, and the next hover starts from the first frame. A missing file
  shows only the poster frame. The hover buttons stay on top.
- **Click the card (thumbnail or title) → select**, which opens the details panel at
  once. ⌘/⇧-click anywhere on the card extends the selection. Esc clears it; Delete
  removes the selection from the library, after asking.
- **No double-click in the grid**: waiting for a second click would delay every
  selection, and opening the panel moves the cards under it. A card plays from its
  Play button or its menu.
- Clicking the one selected card again, or clicking empty space (the page header's
  included), clears the selection and closes the details panel.
- **Hover buttons**: a **Play** button in the middle of the thumbnail (play now, see
  "Queue") and an **Add to queue** button in its top-right corner, so a batch can be
  queued before anything plays. Only Play plays.
- **Title** (one line, truncated in the middle) with a **⋯** button while hovered, then the grey
  subtitle: the tags of the featured categories (by category order, then name);
  with no category featured, all the item's tags A–Z. Up to the limit in
  Settings ▸ General (three by default), then "+N", which expands the subtitle in place.
  The next click anywhere folds it again, after doing its own work: a tag in the
  expanded line still opens its page.
  Each tag name opens its tag page. The same rule holds on Queue panel rows and the
  player bar.
- Can be dragged onto the player bar or the Queue panel to add it.
- **Card menu** (⋯ or right-click): Play now, Add to queue, Show in Finder, then
  Remove from library, which asks first: the items' tags and places in the queue are
  lost and there is no undo, though the files are not touched. On a card in a
  multi-selection the menu acts on the whole selection: Play now replaces the queue with the selection, in the page's order, and plays the
  card it came from. The Play button of a card in a multi-selection does the same.
  While any ⋯ or right-click menu shows, the card, row or heading it came from keeps its
  hover look and buttons, and the ⋯ looks pressed, even with the pointer on the menu.

### List mode

Design pages 5 and 12. The same header, pills, groups and sort as the grid. Rows under
a column header: Title (with the subtitle, as on a card), Added At (2026-10-01) and a
clock over the duration, both right-aligned. They keep 100 and 64 pt while the title has
200 pt; a narrower list narrows them first, down to the width of "9999-99-99" and
"99:99:99". Grouped, each group has its heading and its own
header. Sorting is by the Sort pill only; the header is not clickable. Date Created is
not a column: it sorts, and shows in the details panel. It comes from the file's
metadata (for a video without a creation-date tag, the container's own creation time)
and is empty when the file has none.

- A row shows its kind (film or audio lines) at the left; hovered or selected, that
  becomes a **Play** button, and **Add to queue** and **⋯** appear at the right.
- **Click → select** at once, opening the details panel. **Double-click plays** (the
  first click has already selected; unlike the grid, nothing moves under the pointer).
  ⌘/⇧-click extends the selection; ↑ ↓ move it; Esc clears it; Delete removes the
  selection from the library, after asking. Clicking the one selected row again,
  or empty space, clears the selection and closes the panel.
- Same row menu as the card, from ⋯ or right-click; same dragging.

## Tag page

Design page 13. One tag's media: the back arrow, the tag's name (on hover, an **Add all
to queue** list-plus button beside it queues every item on the page in its order, as a
group heading's does), the view switch,
then Sort (no Group: the page is already one tag), and the same grid or list as the
Library, sharing its view mode and sort. It opens from a tag name in any subtitle, Show
tagged in a tag menu (Tags page or details panel), and a tag in the search suggestions.
Each opening stacks a page, so Back returns through them in turn; opening the tag
already shown does nothing. Deleting the tag shown leaves its page. A tag with no
media shows "Nothing is tagged “Name”", "Add this tag to media from its details panel."

## Details panel (right side)

What "select" means: **selecting media opens this panel, and the panel edits the
tags of everything selected.**

Design pages 8, 12 and 13.

- **Header**: the item's title (or "N items selected"), with the collapse button at the
  right. For one item, a still **preview** under it: the poster frame or artwork, or the
  placeholder (it does not play).
- **Tags**: one block per category, featured categories first, then the rest in
  their order. Each block is the category's name, then its **chips** (the tags the
  selection has, A–Z) and an add-tag field, "Search <category>…", in one wrapping row. The field is a fixed
  160 pt wide, as wide as its dropdown, so typing never moves it to another line.
  - A chip's **×** removes the tag from every selected item. Clicking the chip itself does
    nothing, so only the × reacts to the pointer. Right-clicking a chip opens
    the **tag menu**: Show tagged, Add to queue, Rename…, Move to category ▸,
    Merge into ▸ (another tag of the category), then Delete tag. Deleting a tag that is
    on media, and merging, ask first.
  - With several items selected, a tag only some of them have is an **outlined** chip.
    Clicking it adds the tag to all of them, so the whole chip reacts to the
    pointer; its × removes it from all.
  - **The add-tag field** opens a dropdown while it has focus: the category's tags the
    selection does not all have yet, those starting with what was typed first, then
    A–Z (all of them before anything is typed). Typing a new name puts **"create"** at
    the top, with a tag-plus icon: it makes the tag in this category and adds it. A
    name that exists in the category (ignoring case and accents) is offered as that tag
    instead, so there is never a second one. ↑ ↓ move the highlight (the first row is
    highlighted once something is typed), Return or a click adds it, and the field
    empties and keeps the focus, ready for the next. A click anywhere else (blank space,
    a chip) leaves the field. Esc closes the dropdown, then leaves the field. The
    dropdown floats above everything in the window, the player bar included, and stays
    inside the window: near its right edge it lines up with the field's right edge
    instead, and with no room below it opens above the field.
  - Changes apply immediately; there is no Save button.
- **Metadata**, below a line under the tags, as a **two-column grid** with no
  background (label left, value right):
  Title, File name, Kind, Duration, Date created (when the file has one), Date added,
  Location (with Show in Finder). With
  several items selected: Items, Total duration.
- The panel opens on the first selection and stays open (so the grid reflows once,
  not on every click). It closes when the selection is cleared (a click on empty space or
  on the selected card), with Esc, with its collapse button, or with View ▸ Hide Details
  (⌥⌘I).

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
  - **dragging** the tag (from the Tags page) or media onto the Queue panel or the
    player bar.
- No list holds an item twice. An item already in the queue is skipped, and the status
  bar reports "Added 14, 3 already in queue".
- Adding several tags gives their union.

**Playing**

- **Play now** (a Play button in the Library or on a tag page, a list row's double-click,
  or Play now in a card's menu) **replaces the queue**: it empties it and plays the item,
  which is then the whole queue. With the item in a multi-selection, the queue becomes
  the selection, in the page's order, and the item plays. Items that stay queued keep
  their resume markers.
- **Play on a Queue panel row** jumps to that item; the queue is kept.
- Clear in the Queue panel empties the queue without playing anything.
- When the last item ends, playback stops; the queue stays as it is.

**Queue panel** (design pages 6 and 14; the queue button in the player bar, or View ▸
Show Queue, ⌘U; both toggle it). Nothing else opens or closes it: playing does not, and
it stays open across pages, the playing screen included.

- Header: "Queue" with **Clear** beside it, an icon button (list-x) with no text
  that shows only while the pointer is on the header (VoiceOver: the header's action),
  and the collapse button at the right.
  The count is on the queue button's accessibility label, not in the panel.
- At the top, the items before the current one, which the queue keeps (not in the
  design), folded under "3 items played" with a small caret-down button at its right;
  the line or the caret shows them (the caret then points up) and hides them again. Then
  **Now playing** and the current item, its title semibold. Then **Playing next**: the items after it. With
  nothing current, everything is under Playing next. The panel lists the play order:
  while shuffled, the shuffled one.
- A row is a thumbnail, title and subtitle (tag links). On hover: **Play** over the
  thumbnail, then **Play next** (moves it to just after the current item; not on the
  current item) and **Remove from queue** at the right. The Play is the Library
  card's: a large button on a dimmed round backdrop. Right-click offers Play,
  Play next, Show in Finder, then Remove from queue. VoiceOver reaches the same three as
  actions on the row.
- Drag a row onto another to put it before that one; drop it below the rows to put it
  last. Media and tags dragged in from elsewhere go where they are dropped the same way.
  Reordering says nothing; adding reports in the toast.
- Empty: "Empty queue", "Add media from library to start.", centred in the panel.

**Shuffle** gives the queue a second, shuffled order, which the Queue panel shows and
playback follows. Turning it on keeps the playing item playing and puts it first, with
everything else after it in random order (so nothing is folded away as played). While shuffled:
removing an item takes it out of both orders and leaves the rest where they are; an
added item goes to the end of the shuffled order (it is shuffled in only by turning
shuffle off and on again); Play next and dragging rows reorder the shuffled order only;
a drop from elsewhere goes where it is dropped. Playing from the Library starts the new
queue at the chosen item, the rest shuffled after it. Turning shuffle off goes back to
the queue's own order, with the items added and removed meanwhile; the reordering done
while shuffled is dropped. Shuffle is not remembered across launches.

**Repeat** changes what happens at the end only.

## Video and the playing screen

The **playing screen** (page 14) shows the current item in the content area, with
the top bar, rail and player bar around it: a video on black, or for audio its artwork
(or the placeholder).

- **Play on a video** opens it. **Play on audio** leaves the user on their page. The
  player bar's thumbnail opens it for either. The queue moving on by itself never opens
  or leaves it; it follows the current item.
- It is laid over the page it was opened from, which keeps its scroll position,
  selection and details panel underneath. It has no header; a back arrow at its top left
  (on a dimmed round backdrop, over the video), the rail and View ▸ Back (⌘[) leave it.
- **Leaving it pauses a video**; audio plays on.
- The Queue panel is independent of it (see Queue panel).
- **Full screen** comes only from the player bar's full-screen button, for a video: the
  window goes into macOS full screen showing only the video with the player bar
  beneath it. Esc, the button again, or leaving macOS full screen returns to the playing
  screen, still playing. The queue button there does the same and opens the Queue panel. When playback moves to audio or stops, full screen ends by
  itself.

## Tags page

Design pages 10 and 15. For managing categories and their tags. There is no right panel
of its own; the Queue panel can still open here.

- Under the title, the **Sort pill** always shows its key: "Sorted by: Amount" or "Name".
  Its menu offers Amount, Name, then Ascending and Descending, as the Library's Sort
  does. The default is Amount, descending (most used first). Equal amounts stay A–Z.
  It is remembered.
- One **column per category**, side by side in a row that scrolls sideways:
  featured categories first, then the rest, each part in creation order. Every tag
  belongs to a category; there is no Uncategorised column. Colours are gone from
  the UI.
- A column's **heading**, all centred on one line: the name, then, while the pointer is
  on it, a **tag-plus** button and **⋯**; at the right a **star** button and the tag
  count. A featured category's star is filled and always shows; otherwise it is hollow
  and shows only while the pointer is on the heading. Clicking it toggles featuring (the
  menu's Feature category does the same).
  - **Tag-plus** opens a field under the heading, a little taller than a tag row: Return
    adds the tag and keeps the field
    for the next name; a name the category has is refused with a message under the field;
    Esc, Return on an empty field, or a click elsewhere closes it.
  - **⋯ or a right-click** on the heading opens the category menu: Rename…, Feature
    category (Unfeature category once featured), Move left, Move right, then Delete
    category. Move left and right swap with the neighbouring column and never cross
    between featured and unfeatured ones. An unfeatured category goes back to its place
    among the rest. **Delete category** deletes its tags too; with tags it asks
    first, naming how many tags and how many items lose them. Media files are untouched.
- A **tag row** (TagRow): item count, name; on hover Add to queue and ⋯. A click opens
  its tag page (a tag with no media does nothing). ⋯ or a right-click opens the tag menu,
  the same as on a chip. A row can be dragged onto another column to move it
  there, or onto the Queue panel or player bar to queue its items.
- The last column is the **Create category** tile; it asks for a name. File ▸ New
  Category… does the same. (File ▸ New Tag… is gone: tags are named in a category.)

## Playlists

Deferred ([proposal 0004](proposals/0004-features-awaiting-design.md)): no Playlists page, no Add to Playlist, no Save as
Playlist. Stored playlists are kept untouched.

## Player bar

Design page 3. Along its top edge, the progress line: click or drag to seek; it
thickens under the pointer.

- **Left:** the current item's thumbnail, title and tags. The tags are links to their
  tag pages, limited like the Library's with "+N". Clicking the thumbnail opens
  the playing screen with the playing item's details panel beside it. Those details
  follow the playing item until another selection is made or the playing screen is left;
  while a tag name is being typed they wait, so it goes to the item it was typed for.
- **Centre, centred in the window:** elapsed, previous, rewind, play / pause,
  fast-forward, next, total. Rewind and fast-forward jump by the Settings skip interval.
  Previous restarts the item when more than 3 s in.
- **Right:** shuffle and repeat (off / all / one), drawn toggled while on; the speaker,
  which mutes and unmutes and shows the level (muted, low, high); the volume bar; the
  queue button, toggled while the Queue panel is open; full screen, for a video only.
  These are small buttons, smaller than the design draws them, so the transport stands
  out (a deliberate change from page 3).

The queue button shows no count; its accessibility label carries it ("Queue, N
items"). Dragging a tag or media onto the bar adds it to the queue.

## Messages and empty states

Not in the design; drawn with the design system.

- **Toast**: the status bar is gone. Messages ("Added 14, 3 already in queue", "Merged
  into “Chill”", playback errors) show in a toast centred just above the player bar, over
  the page and panel. A message stays 5 seconds; a new one replaces it. An import's
  progress takes the toast while it runs.
- **Item count**: not drawn (the design shows none). VoiceOver reads it with the page
  title ("Library, 4 items").
- **Empty states** share one look: an icon on a surface tile, a muted title, a muted line
  saying what to do, and sometimes a button. Library, tag page, Tags page ("No
  categories", "Create a category and start adding tags.", Create Category), Queue panel
  and the playing screen ("Nothing playing") use it. A category with no tags shows "No
  tags yet" under its heading. Search with no match: "No files or tags match “text”".
- **Dropdowns** (menus and submenus, search suggestions, the add-tag dropdown) grow to
  240 pt at most; more rows scroll, and ↑ ↓ keep the highlighted row in view.
- **Buttons**: action buttons (Import Media…, Create Category, Stop, Restore Defaults)
  are outlined with rounded corners, as are Settings' choice menus. The capsule pill is
  kept for the Group and Sort controls only.

## Keyboard

Every action below has a shortcut that the user can change in **Settings ▸ Keyboard**.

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
| Show / hide Queue | ⌘U |
| Show / hide details | ⌥⌘I |
| Find (focus search) | ⌘F |
| Import media | ⌘O |

**Player focus** — the rule for keys without ⌘, as in VLC and QuickTime:

- Space and ← / → act on playback only while **the player has focus and something is
  loaded** (playing or paused). Otherwise they keep their normal meaning: arrows move
  the selection or the caret, Space types a space.
- The player is the video surface plus the player bar. It takes focus when the user
  **starts playback** (a Play button, double-click, the bar's play button) or **clicks it**.
  It loses focus when the user clicks or tabs anywhere else — the grid, the rail,
  the details panel, a text field.
- Opening the playing screen gives the player focus; a click on the video takes it there
  too, like a click on the bar.
- While a video is full screen the player always has the keys, wherever the user clicks
  or tabs (the video, the bar), except in a text field.
- Focus is visible on the player bar: a white focus ring. While a video shows (playing
  screen or full screen) it has the keys and no ring is drawn. The app's accent is white,
  never the system blue.
- Seeking clamps to the start and end of the item; it never skips to another item.
- Shortcuts with ⌘ (next, previous, volume, add to queue, …) work wherever focus is.
- Add selection to Queue adds the items in the page's order, like the card menu.

Other rules:

- Fixed, not configurable: Esc (clear selection / close), Delete (remove), ⌘[ (Back), ⌘A, ⌘Q,
  ⌘W, ⌘, and the other system-standard shortcuts.
- Menus and tooltips always show the current binding, not the default.
- A rebound shortcut follows the same rule: without ⌘ or ⌃ it needs player focus.

## Settings

A separate window (⌘,) with two tabs, General and Keyboard, with Lucide icons. Not in the
design: it uses the app's tokens (dark base, Inter, the pages' insets). Each pane is a
list of titled sections; a row has the setting's name, sometimes a muted line about it,
on the left and its control on the right, with surface dividers between rows. Choices
are an outlined, rounded box with the value and a chevron that opens the app's own menu.
Appearance is hidden while the app is dark only. Later this may become a page in the
main window, like the Tags page.

**General**

- **Library ▸ Tags shown per item**: 1, 2, 3 (default), 5 or All.

**Keyboard**

- **Shortcuts**: each action with its shortcut as a key cap. Click one to record a new
  shortcut (it turns outlined and reads "Type shortcut…"); Esc cancels; Delete clears it
  (it shows a muted "None"; the action stays available from menus). A hint sits under
  the list.
- A shortcut already used by another action, or by a fixed/system shortcut, is refused
  with a message under the list naming the conflict — never silently reassigned.
- **Playback ▸ Skip interval**: 5, 10 (default), 15 or 30 seconds, used by
  rewind/fast-forward.
- **Restore Defaults** (bottom right) resets everything on the pane.

---

## About

Alfie ▸ About Alfie is the system's About window: the version, the copyright, and the
licence notices of the bundled font and icons.

## Decisions taken

| Topic | Decision |
|---|---|
| Appearance | Dark only until a light theme is designed. The appearance setting is hidden, not deleted (a light theme waits on [proposal 0004](proposals/0004-features-awaiting-design.md)). |
| Typeface and icons | Inter (regular and semibold), bundled, in place of the design's PP Mori: its open licence allows it in the app and in a public repository; Lucide icons, bundled as template SVGs. No SF Symbols in the app's own UI. |
| Selecting | Card click (or row click) selects and opens the details panel; tagging happens there, in bulk. Only Play buttons play. |
| Tag panel layout | Tags as wrapping chips per category; metadata as a two-column grid. |
| Navigation | A rail with Library and Tags; no sidebar, no tag sections. A tag is reached from the Tags page and opens a single-tag page. |
| Right panel | One slot shared by the details and Queue panels; resizable from its leading edge, one remembered width. |
| Queue | A right-hand panel opened from the player bar, not a page. |
| Tags page | One column per category in a sideways-scrolling row, featured first; tags are added and managed in the columns. |
| Categories | Every tag has a category. Deleting a category deletes its tags. Several categories can be featured: they come first and make up the subtitles. Colours are not shown. |
| Video | Plays on the playing screen in the content area; macOS full screen only from the bar's button. Never plays in the Library (the hover preview is still frames). |
| Playback and the queue | Play now replaces the queue (with the item, or the multi-selection it is part of). Play on a Queue panel row jumps within it. |
| Building a queue | Add tags or media, by "Add to Queue" or by dragging onto Queue. An added tag is a snapshot. |
| Several tags | No narrowing by several tags; a tag page shows one tag. |
| Playlists | Deferred: no playlist UI; stored playlists are kept. |
| Library | "Home" is called the Library everywhere. |
| Duplicates | No list holds an item twice (queue and saved playlists). Repeats are deferred. |
| Persistence | The queue survives relaunch. |
| Removing media | Always asks first, from the menu and the Delete key: tags exist only in the catalogue and there is no undo. |
| Files that cannot play | Not imported. One already in the library says so when played, and playback moves on. |
| Mixed state | Dash chip; first click applies to all selected. |
| Audio / Video filters | Removed. |
| Keyboard | Configurable in Settings. Space and ← / → act only while the player has focus, as in VLC. |
| Pausing after clicking away | Accepted price of the focus rule. The keyboard's media keys (⏯ ⏭ ⏮) control playback whatever has focus, and Play / Pause can be given a ⌘ shortcut in Settings. |
| Showing player focus | A white ring on the player bar, the only place it is drawn; none on a showing video. |
| Language | English only. No localisation is planned. |
| Catalogue size | The Library stays responsive (scrolling, selecting, searching) with up to 1,000 items. Typical use is a few hundred videos. |
| Resuming | Each queued item remembers where it was stopped and resumes there; the queue remembers its current item. Both survive relaunch, also when the app is quit while playing. An item played to its end starts over next time. |
