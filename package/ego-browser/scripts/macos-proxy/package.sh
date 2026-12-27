#!/bin/bash
# Run after npm run build. Optionally supply the directory of both native builds.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
rev=$(git -C "$repo" rev-parse HEAD)
name="Ego-Proxy-${rev:0:7}"
out="${1:-$here/../../dist}"
mkdir -p "$out"
out=$(cd "$out" && pwd)
stage=$(mktemp -d "$out/package.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
dir="$stage/$name"
mkdir -p "$dir/palette/prebuilt"
cp "$here"/{install.sh,Installer.command,ego-proxy,check.mjs,SKILL.md,ego-browser.SKILL.md,install-skills.sh} "$dir/"
cp "$here"/palette/{build.sh,Info.plist,index.html,palette.css,palette.js,spaces.mjs} "$dir/palette/"
for arch in arm64 x86_64; do
  bin="$dir/palette/prebuilt/EgoPalette-$arch"
  if [[ -n ${2:-} ]]; then
    cp "$2/EgoPalette-$arch" "$bin"
  else
    bash "$here/palette/build.sh" --compile "$arch" "$bin"
  fi
  file -b "$bin" | grep -Eq "^Mach-O 64-bit (executable $arch|$arch executable)"
done
cp -R "$here/../../dist/out" "$dir/sdk"
cp "$repo/LICENSE" "$repo/docs/native-bindings-api.md" "$dir/"
cp "$repo/docs/proxy-spaces.md" "$dir/LIRE-MOI.md"
echo "$rev" > "$dir/COMMIT"
(cd "$stage" && zip -qr "$name.zip" "$name")
mv "$stage/$name.zip" "$out/"
echo "$out/$name.zip"
