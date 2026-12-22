# Alfie

A native macOS app for cataloguing your audio and video files. Files are linked by
reference and never copied or moved. You organise them with tags grouped into
categories (Genre, Actor, Mood…), build a play queue from tags or single items, and play
everything in the built-in player, with full-screen video.

- SwiftUI, SwiftData and AVFoundation; macOS 14 or later.
- `Alfie/`: the app (views, app model, player).
- `MediaCatalogueKit/`: a Swift package with the model, catalogue store, queue and
  query logic, plus its unit tests.
- `AlfieUITests/`: end-to-end XCUITests.
- `Alfie/Acknowledgements/`: notices for the bundled font and icons, shown in About Alfie.
- `icon.png`: the source artwork for the app icon (see "App icon" below).
- `docs/`: [architecture](docs/architecture.md), [UX spec](docs/ux-spec.md),
  [testing notes](docs/testing.md), the [Definition of Done](docs/definition-of-done.md)
  (tests, docs and commit conventions every change follows) and
  [proposals](docs/proposals/README.md) (planned work not yet finished).

## Development

You need Xcode 26 or later (the macOS 26 SDK; the app still runs on macOS 14).

Open the project and run the **Alfie** scheme (⌘R):

```bash
open Alfie.xcodeproj
```

To build from the command line:

```bash
xcodebuild -project Alfie.xcodeproj -scheme Alfie -destination 'platform=macOS,arch=arm64' -derivedDataPath dd build
```

To launch that build with sample data, run it in UI-test mode. This generates a few
media files, and `UITEST_SCENARIO=tagged` also adds sample tags. It never touches your
real catalogue or settings.

```bash
open -n dd/Build/Products/Debug/Alfie.app --env UITEST_SCENARIO=tagged --args -ui-testing
```

To check how the Library performs at size, `UITEST_SCENARIO=large` seeds 150 tagged items
without media files instead (`UITEST_ITEM_COUNT` sets another number):

```bash
open -n dd/Build/Products/Debug/Alfie.app --env UITEST_SCENARIO=large --env UITEST_ITEM_COUNT=1000 --args -ui-testing
```

### Tests

Run the model's unit tests:

```bash
swift test --package-path MediaCatalogueKit
```

Run the full suite, unit tests plus end-to-end UI tests. It takes several minutes and
drives the mouse and keyboard, so leave the Mac alone while it runs.

```bash
xcodebuild -project Alfie.xcodeproj -scheme Alfie -destination 'platform=macOS,arch=arm64' -derivedDataPath dd test
```

On GitHub, `.github/workflows/check.yml` runs the unit tests and an app build on
every push (macOS 26 runner). The UI tests are not run there.

The kit is referenced in the project as a folder as well as a local package, so the
scheme can run its test target. Build output goes to `dd/` (ignored by git, and safe to
delete).

The project, scheme and app target are all called Alfie, and the bundle ID is
`dev.alfie.Alfie`. Only the internal Swift package keeps the name `MediaCatalogueKit`.

### Fonts and icons

The app's font is Inter (v4.1), bundled as one variable font file,
`Alfie/DesignSystem/Fonts/InterVariable.ttf`. It is under the SIL Open Font License, which
allows both shipping it in the app and keeping it in this repository; the licence is in
[Alfie/Acknowledgements/inter.txt](Alfie/Acknowledgements/inter.txt), copied unchanged from the release.

The app bundles the Lucide icons it uses as SVGs in `Alfie/Assets.xcassets/Icons/`
(`lucide-<name>`). To add an icon, copy its SVG from the `lucide-static` package, replace
`currentColor` with `#000000`, give it an imageset like its neighbours, and add a case to
`Icon`. Debug builds list every token and icon under Debug ▸ Design Gallery.

Lucide (v1.88.0) is under the ISC License; the icons it took from Feather are also
under the MIT License. Both notices are in [Alfie/Acknowledgements/lucide.txt](Alfie/Acknowledgements/lucide.txt),
copied unchanged from the package.

### App icon

`Alfie/Assets.xcassets/AppIcon.appiconset` is generated from `icon.png`: the
artwork is drawn on a cream rounded-square tile that follows Apple's macOS icon grid.
If you change `icon.png`, regenerate the PNG sizes in that folder (16 to 1024 px).

## Sharing to your own Macs

You don't need a paid developer account to run Alfie on your other Macs. Each needs
macOS 14 or later, and the build runs on both Apple silicon and Intel.

1. Build a Release copy:

   ```bash
   xcodebuild -project Alfie.xcodeproj -scheme Alfie -configuration Release -destination 'generic/platform=macOS' -derivedDataPath dd build
   ```

2. Zip it:

   ```bash
   ditto -c -k --keepParent dd/Build/Products/Release/Alfie.app ~/Desktop/Alfie.zip
   ```

3. Send the zip over AirDrop, a USB drive or a shared folder.
4. On the other Mac, unzip it and drag **Alfie.app** into Applications.
5. The first time you open it, macOS blocks it because it isn't from an identified
   developer. Either try to open it once and then click **Open Anyway** in System
   Settings ▸ Privacy & Security, or remove the download flag:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Alfie.app
   ```

To update, rebuild, send the new zip, replace the app, and allow it again.

Each Mac keeps its own catalogue: tags, playlists and the queue start empty, and the
media files themselves aren't copied, so import them on that Mac. If the other Mac has
Xcode 26, you can also clone the repo there and build it, which avoids the block.

## Building for distribution

The project is ad-hoc signed (`CODE_SIGN_IDENTITY = "-"`, no team), which is enough to
run it on the machine that built it. A copy built that way will be blocked by
Gatekeeper on other Macs.

To share it outside the Mac App Store, sign it with a Developer ID and notarise it.
This needs a paid Apple Developer account.

1. In the target's Signing & Capabilities, set your team and turn on **Hardened
   Runtime** (it is off today: `ENABLE_HARDENED_RUNTIME = NO`). The app sandbox
   entitlements in `Config/Alfie.entitlements` stay as they are. The first time,
   check that playback and finding moved files (bookmarks) still work.
2. Archive a Release build:

   ```bash
   xcodebuild -project Alfie.xcodeproj -scheme Alfie -configuration Release -destination 'generic/platform=macOS' -archivePath build/Alfie.xcarchive archive
   ```

3. Export it for Developer ID distribution. In Xcode: Window ▸ Organizer ▸ Distribute
   App ▸ Direct Distribution. Organizer uploads the app for notarisation and staples
   the ticket.
4. Zip the exported `.app` (or put it in a `.dmg`) and share that:

   ```bash
   ditto -c -k --keepParent build/export/Alfie.app build/Alfie.zip
   ```

For the Mac App Store, choose App Store Connect in step 3 instead. The app is already
sandboxed.

Bump `MARKETING_VERSION` (currently 0.1.0) and the build number before each release.
