#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="$PWD/dist"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/desk81.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
app="$tmp/81 Desk.app"
res="$app/Contents/Resources"
lib=Content
mkdir -p "$tmp/DeskIcon.iconset" "$app/Contents/MacOS" "$res" "$out"
cp Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
swiftc -swift-version 5 -target arm64-apple-macos13.0 -O Sources/*.swift -o "$app/Contents/MacOS/Desk81"
swift Icon.swift "$tmp/DeskIcon.iconset"
iconutil -c icns "$tmp/DeskIcon.iconset" -o "$res/DeskIcon.icns"
mkdir "$res/Packs"
for pack in Packs/*/; do
  name=$(basename "$pack")
  mkdir "$res/Packs/$name"
  cp "$pack"pack.json "$pack"*.png "$res/Packs/$name/"
done
cp "$lib"/{news,quotes,asides}.json README.txt "$res/"
sed 's/^export function /function /' "$lib/rotation.mjs" > "$res/rotation.js"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/Desk81" --verify "$out"
"$app/Contents/MacOS/Desk81" --smoke-test
if [[ -d "$out/81 Desk.app" ]]; then mv "$out/81 Desk.app" "$tmp/previous.app"; fi
mv "$app" "$out/"
if [[ "${1:-}" = "--app" ]]; then exit; fi
mkdir "$tmp/volume"
ditto "$out/81 Desk.app" "$tmp/volume/81 Desk.app"
ln -s /Applications "$tmp/volume/Applications"
cp README.txt "$tmp/volume/使用说明.txt"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
dmg="$out/81-Desk-$version-arm64.dmg"
hdiutil create -ov -volname "81 Desk" -srcfolder "$tmp/volume" -format UDZO -fs HFS+ "$dmg"
hdiutil verify "$dmg"
ditto -c -k --norsrc --keepParent Examples/koala-left "$out/koala-left.zip"
(cd "$out" && shasum -a 256 "$(basename "$dmg")" koala-left.zip > SHA256SUMS)
