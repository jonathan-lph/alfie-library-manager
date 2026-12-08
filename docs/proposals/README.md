# Proposals

Work that has been decided on or investigated but isn't finished: one file per
problem, numbered in the order they were opened (`0001-short-name.md`). Each one says
what the problem is, what is known, the options, what has been decided, and what done
looks like, so it can be picked up without the history behind it.

Each starts with a status line:

| Status | Meaning |
|---|---|
| Open | Understood, not yet decided. |
| Accepted | The direction is agreed; work can start. |
| In progress | Partly done; the file says what is left. |
| Pinned | Put aside on purpose; the file says what would bring it back. |
| Done | Finished. Delete the file in the commit that finishes it. |

A proposal is not where lasting knowledge goes. When one is done, its decision goes in
[ux-spec.md](../ux-spec.md) ("Decisions taken") or [architecture.md](../architecture.md),
and its figures in the commit body. Then the file is deleted; git keeps it.

## Current

- [0001 Home list performance](0001-home-list-performance.md): custom list shipped; waiting on a hand check at 1,000 items.
- [0002 Continuous integration](0002-continuous-integration.md): in progress.
- [0003 Design revamp](0003-design-revamp.md): in progress; M0 to M10 done, M11 (Queue panel and playing screen) next.
