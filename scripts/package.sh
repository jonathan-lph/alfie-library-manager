#!/bin/bash
# Builds the Release app for Apple silicon and Intel and puts it in build/Alfie-<version>.dmg, with its SHA-256
# beside it. The app is ad-hoc signed: no developer account is needed, and macOS asks the user to allow it once.
set -euo pipefail
cd "$(dirname "$0")/.."

out=build
app="$out/release/Build/Products/Release/Alfie.app"
rm -rf "$out/release" "$out/dmg"
mkdir -p "$out/dmg"

echo "Building…"
xcodebuild -project Alfie.xcodeproj -scheme Alfie -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$out/release" build > "$out/package.log" 2>&1 \
  || { grep -E "error:|\*\* " "$out/package.log" >&2; echo "See $out/package.log" >&2; exit 1; }

echo "Checking…"
fail() { echo "error: $1" >&2; exit 1; }
codesign --verify --deep --strict "$app"
archs=$(lipo -archs "$app/Contents/MacOS/Alfie")
[[ $archs == *arm64* && $archs == *x86_64* ]] || fail "expected both architectures, got: $archs"
entitlements=$(codesign -d --entitlements - --xml "$app" 2>/dev/null)
[[ $entitlements == *com.apple.security.app-sandbox* ]] || fail "the app is not sandboxed"
[[ $entitlements != *get-task-allow* ]] || fail "the app allows debugging: this is not a release build"
for file in InterVariable.ttf inter.txt lucide.txt; do
  [[ -f "$app/Contents/Resources/$file" ]] || fail "$file is not in the app"
done

version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
dmg="$out/Alfie-$version.dmg"
ditto "$app" "$out/dmg/Alfie.app"
ln -s /Applications "$out/dmg/Applications"
rm -f "$dmg" "$dmg.sha256"
hdiutil create -quiet -volname Alfie -srcfolder "$out/dmg" -format UDZO "$dmg"
rm -rf "$out/dmg"
(cd "$out" && shasum -a 256 "Alfie-$version.dmg" > "Alfie-$version.dmg.sha256")

echo "Made $dmg ($(du -h "$dmg" | cut -f1 | tr -d ' '), $archs)"
cat "$dmg.sha256"
