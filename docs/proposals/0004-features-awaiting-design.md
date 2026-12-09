# 0004 Features awaiting design

**Status: Pinned** (opened 2026-12-09, when the design revamp closed).
Each feature below waits for a design in Figma (`docs/design/Alfie.pdf` has none of
them). Comes back when a design for one of them exists; take that feature on its own.

The revamp's decisions are in [ux-spec.md](../ux-spec.md) ("Decisions taken").

## Playlists

**Now:** no playlist UI at all: no rail item, no Playlists page, no "Add to playlist" in
any menu, no "Save as Playlist…", no dragging onto playlists. The kit keeps everything:
`Playlist` and `PlaylistEntry` (`Models.swift`), `QueueService.saveAsPlaylist(named:)`,
and stored playlists stay untouched in users' catalogues. UI tests 11 and 21
(playlists) were retired with the UI.

**Needs:** a design for the Playlists page and a playlist's page; where "Save as
Playlist…" lives (Queue panel header? its menu?); whether "Add to playlist ▸" joins the
card, row and tag menus; what dragging onto a playlist does.

**Done when:** the designed pages and commands are built from the existing components,
the UX spec's "Playlists" section describes them, and playlist UI tests are back.

## Light theme

**Now:** dark only. `Theme` roles are named by what they are for (`text`, `surface`,
…) and each is built with `role(_:dark:)`, a dynamic `NSColor`, so a second palette
only adds a `light:` value per role. The appearance setting (`AppearanceMode`) is kept
but hidden: the app applies `.dark` at launch, and Settings has no Appearance row.

**Needs:** a designed light palette (a value for every role in `Theme.swift`), and how
the PDF's dark-only screens map to it (thumbnail placeholders, overlays, the toast).

**Done when:** every role has a light value, the Appearance setting (System, Light,
Dark) shows in Settings ▸ General, and the component gallery reads in both.

## Settings as a page

**Now:** Settings is the standard separate window (⌘,) with General and Keyboard tabs,
restyled with the tokens. Owner's direction (2026-12-08): Settings becomes a page
in the main window, like the Tags page, reached from the rail or ⌘,.

**Needs:** a design for the page: where it sits in the rail, how General and Keyboard
are laid out as one page or sub-pages, and whether ⌘, opens it or a window.

**Done when:** ⌘, and the rail open the Settings page, the window is gone, tests 19
and 26 drive the page, and the UX spec's "Settings" section is updated.
