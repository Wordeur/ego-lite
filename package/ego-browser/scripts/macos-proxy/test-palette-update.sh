#!/bin/bash
# Test an upgrade without launching an app or changing the host's permissions.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/mock home"
export PATH="$tmp/mock:$PATH"
mkdir -p "$HOME" "$tmp/mock" "$tmp/palette/prebuilt"
cp palette/{build.sh,Info.plist,index.html,palette.js,palette.css,spaces.mjs} "$tmp/palette"
bin="$tmp/palette/prebuilt/EgoPalette-$(uname -m)"
cat > "$bin" <<'SCRIPT'
#!/bin/bash
[[ "$1" == --stop ]] || exit 1
echo stop >> "$HOME/stops"
SCRIPT
cat > "$tmp/mock/codesign" <<'SCRIPT'
#!/bin/bash
set -eu
if [[ "$1" = --force ]]; then echo "$3" >> "$HOME/identities"; fi
SCRIPT
cat > "$tmp/mock/ps" <<'SCRIPT'
#!/bin/bash
if [[ -f "$HOME/pending" ]]; then
  echo "$HOME/.local/share/ego-proxy/Ego Palette.app/Contents/MacOS/EgoPalette 909"
  rm "$HOME/pending"
  touch "$HOME/waited"
fi
SCRIPT
chmod +x "$tmp/mock/"*
unset EGO_PALETTE_SIGN_IDENTITY
bash "$tmp/palette/build.sh"
bash "$tmp/palette/build.sh"
[[ ! -e "$HOME/stops" ]]
[[ "$(head -1 "$HOME/identities")" == "-" ]]
echo '/* updated */' >> "$tmp/palette/palette.css"
touch "$HOME/pending"
EGO_PALETTE_SIGN_IDENTITY="Test Identity" bash "$tmp/palette/build.sh"
[[ "$(cat "$HOME/stops")" == stop && -e "$HOME/waited" ]]
[[ "$(tail -1 "$HOME/identities")" == "Test Identity" ]]
cmp "$tmp/palette/palette.css" "$HOME/.local/share/ego-proxy/Ego Palette.app/Contents/Resources/palette.css"
