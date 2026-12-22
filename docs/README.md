# Alfie's docs

What the code can't tell you: why things are as they are, what must stay true, and what
has already gone wrong.

**Before any change:** the [Definition of Done](definition-of-done.md).

| Product | Architecture | Development |
|---|---|---|
| [Library and tags](product/library-and-tags.md) | [Overview](architecture/overview.md) | [Building](development/building.md) |
| [Queue and player](product/queue-and-player.md) | [Catalogue data](architecture/data.md) | [Testing](development/testing.md) |
| [Interface](product/interface.md) | [Playback](architecture/playback.md) | [Fonts and icons](development/assets.md) |
| | [Library performance](architecture/library-performance.md) | [Releasing](development/releasing.md) |
| | [Windows, menus and keys](architecture/windows.md) | |

## Writing here

- Write a decision and its reason, a rule, or a trap. If reading the code or a test would
  answer it, leave it out: no lists of types, identifiers, sizes, menu items or test steps.
- What explains one type or function goes in its doc comment.
- One topic per file, about a page. Split a file that outgrows that.
- Plans and work lists stay out of git, in `docs/proposals/`, which is ignored. Don't link to
  them from here.
- Delete what is no longer true; git keeps it.
