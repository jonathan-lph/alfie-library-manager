# Developing Alfie

Alfie is SwiftUI, SwiftData and AVFoundation with no third-party dependencies. How it is
built is in [architecture.md](architecture.md), how it behaves in [ux-spec.md](ux-spec.md),
and what every change must meet in the [Definition of Done](definition-of-done.md).

- `Alfie/`: the app (views, app model, player).
- `MediaCatalogueKit/`: a Swift package with the model, catalogue store, queue and
  query logic, plus its unit tests.
- `AlfieUITests/`: end-to-end XCUITests ([testing notes](testing.md)).
- `scripts/package.sh`: builds the disk image for a release.
- `icon.png`: the source artwork for the app icon.
- `docs/proposals/`: [planned work](proposals/README.md) not yet finished.

## Building and running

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

## Tests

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

## Fonts and icons

The app's font is Inter (v4.1), bundled as one variable font file,
`Alfie/DesignSystem/Fonts/InterVariable.ttf`. It is under the SIL Open Font License, which
allows both shipping it in the app and keeping it in this repository; the licence is in
[Alfie/Acknowledgements/inter.txt](../Alfie/Acknowledgements/inter.txt), copied unchanged from the release.

The app bundles the Lucide icons it uses as SVGs in `Alfie/Assets.xcassets/Icons/`
(`lucide-<name>`). To add an icon, copy its SVG from the `lucide-static` package, replace
`currentColor` with `#000000`, give it an imageset like its neighbours, and add a case to
`Icon`. Debug builds list every token and icon under Debug ▸ Design Gallery.

Lucide (v1.88.0) is under the ISC License; the icons it took from Feather are also
under the MIT License. Both notices are in [Alfie/Acknowledgements/lucide.txt](../Alfie/Acknowledgements/lucide.txt),
copied unchanged from the package.

Both notices ship in the app and show in Alfie ▸ About Alfie. If you bundle anything else
from a third party, add its notice to `Alfie/Acknowledgements/` and to `AboutPanel`.

## App icon

`Alfie/Assets.xcassets/AppIcon.appiconset` is generated from `icon.png`: the
artwork is drawn on a cream rounded-square tile that follows Apple's macOS icon grid.
If you change `icon.png`, regenerate the PNG sizes in that folder (16 to 1024 px).

## Releasing

Alfie is ad-hoc signed (`CODE_SIGN_IDENTITY = "-"`, no team), so releases need no
developer account, but macOS asks each user to allow the app the first time.

1. Set `MARKETING_VERSION`, raise `CURRENT_PROJECT_VERSION` by one (both in the project's
   build settings), and add the version to [CHANGELOG.md](../CHANGELOG.md).
2. Run the full test suite.
3. Build the disk image. The script checks the signature, sandbox, both architectures and
   the bundled notices, and writes `build/Alfie-<version>.dmg` with its SHA-256:

   ```bash
   scripts/package.sh
   ```

4. Open the disk image and try the app.
5. Push a tag for the version (`v1.0.0`). `.github/workflows/release.yml` builds the disk
   image again and attaches it to a **draft** release on GitHub, to check and publish by
   hand.

A new version keeps the user's library and its links to their files, although its ad-hoc
signature differs: they belong to the bundle ID, `dev.alfie.Alfie`. Don't change it.

### Signing with a developer account

With a paid Apple Developer account, the app can be signed with a Developer ID and
notarised. macOS then opens it without the extra step.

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
