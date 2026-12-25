# Testing

**Unit tests**, any time:

```bash
swift test --package-path MediaCatalogueKit
```

**One UI test**, while working:

```bash
xcodebuild -project Alfie.xcodeproj -scheme Alfie -destination 'platform=macOS,arch=arm64' -derivedDataPath dd test -only-testing:AlfieUITests/TaggingUITests/test22_existingNameOffersTheExistingTag
```

**Everything.** This takes about 20 minutes and uses the mouse and keyboard, so leave the
Mac alone:

```bash
xcodebuild -project Alfie.xcodeproj -scheme Alfie -destination 'platform=macOS,arch=arm64' -derivedDataPath dd test
```

GitHub runs the unit tests and a build on each push. The UI suite stays on a real Mac: it
needs a signed runner, and may raise permission dialogs that nobody can answer on GitHub's
machines.

GitHub builds with Xcode 26, whose compiler rejects some main-actor code that newer ones
accept. So code that builds here can fail there: wait for its check before tagging a release.

## Writing tests

- Name a test after the rule it checks. UI tests are `testNN_whatItShows`, numbered after the
  highest in any class.
- Unit tests use the fakes and `TestCatalogue` in `Support.swift`, and generated media where
  real AVFoundation is needed.
- UI tests start from the seeded catalogue. When one needs more data, extend the seed rather
  than building it through the UI.
- Wait for a condition, never a fixed time.
- Add to the queue with the buttons. Drag only where dragging is what's tested: it is the
  flakiest part of XCUITest.
- Identifiers are kebab case, `area-thing` or `area-thing-<title>`.

## XCUITest traps

- **Hover first.** Hover buttons don't exist until the pointer is over their item.
- **Menus and the tag dropdown are separate windows.** Search from `app` or with
  `anywhere(_:)`, not from the main window.
- **Off-screen cards** still report `isHittable`. `hoverButton` scrolls them into view.
- **Dragging** needs `click(forDuration:thenDragTo:)`; `press(…)` never starts a drag. The
  panel's edge needs the slow form, with a velocity and a hold.
- **The progress line and volume bar** fail with `adjust(toNormalizedSliderPosition:)`. Click
  a point on them.
- **An identifier on a container** is copied to its children. Search inside its parent.
- **Static text** is in `value`, not `label`.
- **A page hidden under another** stays in the tree unless its container also ignores its
  children.
- **Saved settings** in the `ui-testing` suite outlive a run. Reset new ones in
  `AlfieApp.init`.
- **After stopping a run**, quit the leftover Alfie, or the next run fails at launch.
