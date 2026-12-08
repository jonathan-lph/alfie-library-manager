# 0001 Home list performance

**Status:** Waiting on the owner's hand check (2026-12-08). Option 2 shipped as part of
proposal 0003's M7: the list is a custom `LazyVStack` of rows, `Table` is gone. Next
step: Jonathan scrolls the 1,000-item list top to bottom by hand; if it is smooth, delete
this file.

## Problem

In list mode, Home's scrolling lags, and it gets worse with more items. The UX spec's
target is that Home stays responsive (scrolling, selecting, searching) with up to
1,000 items ("Decisions taken"). Typical use today is about 300 videos. The grid is
smooth at every size tried.

## How to reproduce and measure

Launch the build in UI-test mode with the large sample catalogue: videos with
thumbnails and 3–5 tags each, but no media files.

```bash
open -n dd/Build/Products/Debug/Alfie.app --env UITEST_SCENARIO=large --args -ui-testing
```

```bash
open -n dd/Build/Products/Debug/Alfie.app --env UITEST_SCENARIO=large --env UITEST_ITEM_COUNT=1000 --args -ui-testing
```

Switch Home to List, scroll from top to bottom, then switch to Grid. Tests can't assert
smoothness, so it is checked by hand, by the owner, and preferably recorded with
Instruments' SwiftUI template.

## Measurements

| | 150 items | 1,000 items |
|---|---|---|
| Before `171e7f6` | Slight stutter the first time through; about 0.75 s from list to grid | Each scroll freezes for about 1 s by halfway down; about 20 s from list to grid, with a spinner |
| After `171e7f6` | Much the same | Much the same, slightly better |

The lag appears only the first time a row is drawn. It grows with the number of rows
drawn so far, and leaving the list costs more the more rows have been drawn.

## Done so far

- `40c3753`: the `SampleCatalogue` seed (`UITEST_SCENARIO=large`, `UITEST_ITEM_COUNT`).
- `171e7f6`: table cells read plain `MediaRow` values from the kit instead of SwiftData
  models. The table body no longer reads the selection, the tag limit is read once,
  and Home filters once per redraw. See "Browse and search" in
  [architecture.md](../architecture.md).

That removed the cost of the cells reading the models. What is left points at SwiftUI's
`Table` itself: it keeps a hosted view per cell (six columns per row) and creates them
as rows appear. That can't be tuned, only replaced.

## Options

1. **Diagnostic build first (cheap).** Build once without `.draggable` and the
   context menu on the rows. If that is smooth, the cost is in those modifiers, and
   they can be reworked while keeping `Table`.
2. **Custom list (likely).** Replace `Table` with `ScrollView` + `LazyVStack` over the
   same `MediaRow` values, as the grid already does. It allows any styling, which is on
   the roadmap anyway, and it usually scrolls well with cheap rows. Everything `Table`
   gives for free must be rebuilt, each with its E2E scenario kept green:
   - sorting by clicking a column header (scenario 24);
   - ⌘- and ⇧-click selection, which will likely need a `ModifierClickRouter` as the
     grid does;
   - arrow-key navigation;
   - the row context menu, double-click to play, and Delete;
   - dragging rows onto Queue (no automated scenario yet; check by hand);
   - the Date Created column (scenario 25) and the tag limit (scenario 26).

   Column resizing is lost unless it is built too.
3. **`NSTableView` through `NSViewRepresentable`.** It reuses cells and handles
   thousands of rows. It keeps the native look, but brings AppKit code and a second
   way of drawing rows into the app.

**To decide (owner):** whether to try option 1 first, and the design of option 2
(columns, header, selection look, what is lost). It is a product change, so the UX
spec's "Home" section is updated with it.

## Search at 1,000 items

This part waits for the list work, so the measurement isn't mixed up with the list's own
lag. `ContentView.visibleItems` filters every item in memory on each keystroke and builds
a set of tag IDs per item (`MediaItem.tagIDs`). The tag panel's chip state
(`TagAssignment.state` in `TagChips.swift`) filters the selected items once per tag.

Measure typing in search with the 1,000-item seed. Only if it is slow: filter over the
`MediaRow` values instead of the models, then debounce the search field. If it is
already responsive, record the figure and close this part.

## Result (2026-12-08)

With `UITEST_SCENARIO=large`, 1,000 items: list → grid is immediate (was about 20 s
with a spinner); jumping the scroll bar to 25, 50, 75 and 100 % drew each page at
once; search suggestions keep up while typing (search no longer filters the page,
D11, so the old filtering cost is gone). Not measured: continuous wheel scrolling
through every row, which needs a person. Everything option 2 listed was rebuilt except
column-header sorting and Date Created as a column, both dropped by design (D16), and
column resizing.

## Done when

- Scrolling the list is smooth at 150 and 1,000 items, measured as above, with before
  and after figures in the commit body.
- Typing in search stays responsive at 1,000 items.
- The design is in the UX spec and the list's data flow is in the architecture. This
  file is then deleted.
