# Interface

- **Dark only.** The appearance setting is hidden, not deleted. Colours are named by role,
  so a light theme would add a value per role in `Theme`.
- **The app's accent is white**, never the system blue. System dialogs get grey instead: they
  put white text on the accent, so white hid the selected folder's name.
- **Focus is outlined only while Keyboard navigation is on** in System Settings, where Tab
  reaches every control. Otherwise the last click already says what has the keys. System
  dialogs, and the one that asks for a name, keep the system's outlines.
- **A click anywhere outside a text field leaves it.**
- **Inter and Lucide**, both bundled, because their licences allow them in the app and in a
  public repository. Only system dialogs keep the system's look.
- **A rail, not a sidebar.** It has the Library and Tags; a tag is reached from the Tags
  page, search or any title's tags. The rail starts navigation afresh, while other links
  stack pages that Back returns through.
- **One panel slot on the right**, for details or the queue. They replace each other and
  share one remembered width.
- **Settings is a separate window**, not a page.
- **Menus show the current shortcut**, not the default.
- **Messages show at the bottom left**, clear of the subtitles and the middle of the page. They
  go after 5 seconds, or at once with their cross. An import's progress stays until it ends,
  and has Stop instead.
- **English only.** No localisation is planned.
