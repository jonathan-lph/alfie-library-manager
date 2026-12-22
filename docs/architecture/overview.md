# Architecture overview

Alfie is a sandboxed, offline app for one user. There is no server, account or network
access.

```mermaid
flowchart LR
    app["Alfie<br/>SwiftUI and AppKit"] --> kit["MediaCatalogueKit<br/>all behaviour, no UI"]
    kit --> store[("Catalogue<br/>SwiftData")]
    kit --> files["The user's files<br/>read only"]
    kit --> av["AVFoundation"]
```

- **The app target is thin.** Behaviour lives in the `MediaCatalogueKit` package, so it is
  tested with `swift test`, without launching a UI. `AppModel` connects the two and holds
  the UI's state.
- **The catalogue holds links, not media.** A security-scoped bookmark per item survives
  relaunch under the sandbox and follows a file renamed or moved on the same volume.
- **The queue is data, not player state.** The player holds only a cursor into it, so the
  queue can be edited while it plays and outlives the app.
- **Components don't know the model.** Views in `Alfie/Components/` take plain values and
  closures, so the Design Gallery (Debug menu) can show every one with sample data.
- **What touches the system sits behind a protocol**: the player engine, file access,
  metadata and bookmarks. Unit tests replace them with fakes.
