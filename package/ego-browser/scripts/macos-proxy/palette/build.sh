#!/bin/bash
# Build in a staging directory so a failed update leaves the previous app usable.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
compile() {
  xcrun clang -O2 -Wall -arch "$1" -fobjc-arc -mmacosx-version-min=13.0 \
    Palette.m Browser.m Thumbnail.m SpaceSwitch.m SpaceVision.m -framework Vision -framework ApplicationServices -framework Cocoa -framework Carbon \
    -framework WebKit -framework ScriptingBridge -framework ScreenCaptureKit \
    -framework QuartzCore -framework CoreGraphics -o "$2"
}
if [[ ${1:-} = --compile ]]; then
  compile "$2" "$3"
  exit
fi
root="$HOME/.local/share/ego-proxy"
app="$root/Ego Palette.app"
mkdir -p "$root"
stage=$(mktemp -d "$root/build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
contents="$stage/Ego Palette.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
bin="$contents/MacOS/EgoPalette"
arch=$(uname -m)
if [[ -f "prebuilt/EgoPalette-$arch" ]]; then
  install -m 700 "prebuilt/EgoPalette-$arch" "$bin"
else
  compile "$arch" "$bin"
fi
install -m 600 Info.plist "$contents/Info.plist"
for file in index.html palette.css palette.js spaces.mjs; do
  install -m 600 "$file" "$contents/Resources/$file"
done
# Use an existing signing identity only if explicitly selected. An ad hoc
# signature can require a new Accessibility grant after changing the build.
codesign --force --sign "${EGO_PALETTE_SIGN_IDENTITY:--}" "$stage/Ego Palette.app"
codesign --verify --strict "$stage/Ego Palette.app"
if [[ -d "$app" ]]; then
  [[ -x "$app/Contents/MacOS/EgoPalette" ]] || { echo "Unexpected app at $app" >&2; exit 1; }
  # Leave identical signed bundles (and their running process) in place.
  if diff -qr "$app/Contents" "$contents" >/dev/null; then
    echo "Ego Palette is already up to date."
    exit 0
  fi
  # The old executable sends an asynchronous stop notification. Don't let
  # Launch Services reuse it while installing and opening the new bundle.
  previous_running() {
    ps -axww -o command= | awk -v bin="$app/Contents/MacOS/EgoPalette" '
      $0 == bin || index($0, bin " ") == 1 { found=1 }
      END { exit !found }'
  }
  "$app/Contents/MacOS/EgoPalette" --stop
  for ((i=0; i<50; i++)); do
    if ! previous_running; then break; fi
    sleep 0.1
  done
  if previous_running; then
    echo "Quitte Ego Palette avant de relancer la mise à jour." >&2
    exit 1
  fi
  mv "$app" "$stage/previous.app"
fi
if ! mv "$stage/Ego Palette.app" "$app"; then
  if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$app"; fi
  exit 1
fi
