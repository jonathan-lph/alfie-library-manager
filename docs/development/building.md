# Building

You need Xcode 26 or later; the app runs on macOS 14 and later. Open `Alfie.xcodeproj` and
run the **Alfie** scheme, or:

```bash
xcodebuild -project Alfie.xcodeproj -scheme Alfie -destination 'platform=macOS,arch=arm64' -derivedDataPath dd build
```

Build output goes to `dd/`, which git ignores.

## Sample data

UI-test mode opens the app with generated media, and never touches your own catalogue or
settings:

```bash
open -n dd/Build/Products/Debug/Alfie.app --env UITEST_SCENARIO=tagged --args -ui-testing
```

`UITEST_SCENARIO=large` gives 150 tagged items without files, for checking performance;
`UITEST_ITEM_COUNT` sets another number. The other options are described on
`AppModel.seedForUITestingIfNeeded`.
