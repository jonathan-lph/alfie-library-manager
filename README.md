# Media Catalogue

A native macOS app for cataloguing your audio and video files. Files are linked by
reference and never copied or moved. You organise them with tags grouped into
categories (Genre, Actor, Mood…), build a play queue from tags or single items, save
queues as playlists, and play everything in the built-in player, with full-screen video.

- SwiftUI, SwiftData and AVFoundation; macOS 14 or later.
- `MediaCatalogue/`: the app (views, app model, player).
- `MediaCatalogueKit/`: a Swift package with the model, catalogue store, queue and
  query logic, plus its unit tests.
- `MediaCatalogueUITests/`: end-to-end XCUITests.
- `docs/`: [architecture](docs/architecture.md), [UX spec](docs/ux-spec.md) and
  [handoff notes](docs/handoff.md).

## Development

You need Xcode 26 or later (the macOS 26 SDK; the app still runs on macOS 14).

Open the project and run the **MediaCatalogue** scheme (⌘R):

```bash
open MediaCatalogue.xcodeproj
```

To build from the command line:

```bash
xcodebuild -project MediaCatalogue.xcodeproj -scheme MediaCatalogue -destination 'platform=macOS,arch=arm64' -derivedDataPath dd build
```

To launch that build with sample data, run it in UI-test mode. This generates a few
media files, and `UITEST_SCENARIO=tagged` also adds sample tags. It never touches your
real catalogue or settings.

```bash
open -n dd/Build/Products/Debug/MediaCatalogue.app --env UITEST_SCENARIO=tagged --args -ui-testing
```

### Tests

Run the model's unit tests:

```bash
swift test --package-path MediaCatalogueKit
```

Run the full suite, unit tests plus end-to-end UI tests. It takes several minutes and
drives the mouse and keyboard, so leave the Mac alone while it runs.

```bash
xcodebuild -project MediaCatalogue.xcodeproj -scheme MediaCatalogue -destination 'platform=macOS,arch=arm64' -derivedDataPath dd test
```

## Building for distribution

The project is ad-hoc signed (`CODE_SIGN_IDENTITY = "-"`, no team), which is enough to
run it on the machine that built it. A copy built that way will be blocked by
Gatekeeper on other Macs.

To share it outside the Mac App Store, sign it with a Developer ID and notarise it.
This needs a paid Apple Developer account.

1. In the target's Signing & Capabilities, set your team and turn on **Hardened
   Runtime**. The app sandbox entitlements in `Config/MediaCatalogue.entitlements`
   stay as they are.
2. Archive a Release build:

   ```bash
   xcodebuild -project MediaCatalogue.xcodeproj -scheme MediaCatalogue -configuration Release -destination 'generic/platform=macOS' -archivePath build/MediaCatalogue.xcarchive archive
   ```

3. Export it for Developer ID distribution. In Xcode: Window ▸ Organizer ▸ Distribute
   App ▸ Direct Distribution. Organizer uploads the app for notarisation and staples
   the ticket.
4. Zip the exported `.app` (or put it in a `.dmg`) and share that:

   ```bash
   ditto -c -k --keepParent build/export/MediaCatalogue.app build/MediaCatalogue.zip
   ```

For the Mac App Store, choose App Store Connect in step 3 instead. The app is already
sandboxed.

Bump `MARKETING_VERSION` (currently 0.1.0) and the build number before each release.
