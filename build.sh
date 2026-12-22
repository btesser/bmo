#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="${BMO_BUILD_DIR:-$HOME/Library/Caches/BMOFace/SwiftPM}"
swift build --scratch-path "$build" -c release
bin="$(swift build --scratch-path "$build" -c release --show-bin-path)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/Agents BMO.app"
icons="$work/Face.iconset"
mkdir -p "$icons" "$app/Contents/"{MacOS,Resources}
"$bin/RenderDemo" icon "$work/icon.png"
for side in 16 32 128 256 512; do
    sips -z "$side" "$side" "$work/icon.png" --out "$icons/icon_${side}x${side}.png" >/dev/null
    sips -z "$((side*2))" "$((side*2))" "$work/icon.png" --out "$icons/icon_${side}x${side}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/Face.icns"
cp Resources/Info.plist "$app/Contents/"
if [[ -f Resources/Noire.wav ]]; then cp Resources/Noire.wav "$app/Contents/Resources/"; fi
cp Resources/assistant.py "$app/Contents/Resources/"
mkdir -p "$app/Contents/Resources/Waiting"
for clip in Resources/Waiting/*.wav; do if [[ -f "$clip" ]]; then cp "$clip" "$app/Contents/Resources/Waiting/"; fi; done
cp "$bin/FaceApp" "$app/Contents/MacOS/"
codesign --force --sign - "$app"
COPYFILE_DISABLE=1 cp -R "$app" .
codesign --verify --strict "Agents BMO.app"
echo "$PWD/Agents BMO.app"
