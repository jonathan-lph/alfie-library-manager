# Library performance

The target is 1,000 items. Each of these replaced something measurably slower, so measure
before undoing one.

- **Pages read `LibraryItems`, not `@Query`.** A `@Query` fetches every item again after any
  save, even one that only tagged an item.
- **Sorting and grouping happen in `body`.** Kept in `@State`, their reads wouldn't be
  tracked, and changes to an item wouldn't redraw the page.
- **The list isn't SwiftUI's `Table`**, which built a hosted view per cell and lagged. The
  grid isn't a `LazyVGrid`, which measured every row above the visible ones at each step.
- **Hover buttons and tag links exist only under the pointer.** Lazy stacks keep every row
  they have built, and once anything reads the app's accessibility (VoiceOver, window
  managers), SwiftUI walks all their buttons for each new row.
- **Cards and rows are `Equatable`**, so changing one item redraws one row.
- **The tag dropdown works out its height from the row count.** It can list a whole category
  and updates at every keystroke.

To measure, use a Release build, Instruments' Time Profiler and the
[large sample catalogue](../development/building.md#sample-data).
