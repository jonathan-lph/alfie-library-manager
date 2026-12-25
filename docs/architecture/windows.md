# Windows, menus and keys

Where SwiftUI wasn't enough and AppKit does the work.

- **Title bar.** It is hidden, and `WindowChrome` makes it as tall as the top bar. AppKit
  lays it out afresh after each resize and full-screen change, so this is applied again
  every time.
- **⌘-click and ⇧-click.** SwiftUI taps never see them. `ModifierClickRouter` watches the
  events and finds the item from its frame. A view can leave and come back without SwiftUI
  reporting its frame again, so the frame is kept meanwhile.
- **Menus** are the app's own, each level in its own window. Right-click menus register an
  area rather than cover it, so nothing lies over the content. The area's menu has to be
  renewed as the view redraws: one row can come to show another item.
- **The tag dropdown** is a separate window that never becomes key, so typing stays in the
  field and nothing in the main window covers it.
- **Shortcuts** go through `ShortcutRouter`, which decides by
  [who has focus](../product/queue-and-player.md#which-keys-the-player-takes). Space and the
  arrows are written in menu titles instead of being key equivalents: AppKit would fire
  those before a text field saw the key. For the same reason ⌘ with an arrow is handed
  straight to the text being edited.
- **In macOS full screen the title bar is a window of its own**, so keys are accepted from
  any of the app's windows.
- **The page under the playing screen stays drawn**, hidden, to keep its scroll position.
  Whatever watches events rather than being a SwiftUI control has to leave it alone itself:
  `isPageCovered` for clicks and keys, `isCovered` for menus.
