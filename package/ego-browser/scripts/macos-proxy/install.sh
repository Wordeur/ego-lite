#!/bin/bash
# Install either the prebuilt macOS bundle or a checkout after npm run build.
set -euo pipefail
umask 077
here=$(cd "$(dirname "$0")" && pwd)
sdk="$here/sdk"
if [[ ! -f "$sdk/index.js" ]]; then sdk="$here/../../dist/out"; fi
root="$HOME/.local/share/ego-proxy"
launcher="$HOME/.local/bin/ego-proxy"
fail() { echo "ego-proxy: $*" >&2; exit 1; }

[[ $(uname -s) = Darwin ]] || fail "This installer requires macOS."
[[ -f "$sdk/index.js" && -f "$sdk/ego-browser/SKILL.macos.md" ]] || fail "Build the SDK with npm run build first."
if [[ -e "$launcher" || -L "$launcher" ]]; then
  [[ -f "$root/.installed" && ! -L "$launcher" ]] || fail "An unrelated launcher exists at $launcher."
fi

# Use the existing installation when available. Otherwise install only for
# this user and verify the downloaded app with the macOS trust policy.
if [[ ! -d "/Applications/ego lite.app" && ! -d "$HOME/Applications/ego lite.app" ]]; then
  arch=x64
  if [[ $(uname -m) = arm64 ]]; then arch=arm64; fi
  tmp=$(mktemp -d)
  trap 'hdiutil detach "$tmp/mount" -quiet || true; rm -f "$tmp/ego.dmg"; rmdir "$tmp/mount" "$tmp" 2>/dev/null || true' EXIT
  echo "Downloading ego lite for $arch..."
  curl -fsSL --proto '=https' --proto-redir '=https' "https://cdn.ego.app/setup/macos/$arch/egolite.dmg" -o "$tmp/ego.dmg"
  hdiutil attach -nobrowse -readonly -mountpoint "$tmp/mount" "$tmp/ego.dmg"
  app="$tmp/mount/ego lite.app"
  codesign --verify --strict -R='anchor apple generic and identifier "com.citrolabs.ego.lite"' "$app"
  spctl --assess --type execute "$app"
  mkdir -p "$HOME/Applications"
  ditto "$app" "$HOME/Applications/ego lite.app"
fi

mkdir -p "$root/sdk" "$root/skill" "$HOME/.local/bin"
bash "$here/palette/build.sh"
ditto "$sdk" "$root/sdk"
install -m 600 "$here/check.mjs" "$root/check.mjs"
install -m 600 "$here/SKILL.md" "$root/skill/SKILL.md"
install -m 700 "$here/ego-proxy" "$launcher"
touch "$root/.installed"
for dir in "$HOME/.agents/skills" "$HOME/.codex/skills" "$HOME/.claude/skills"; do
  mkdir -p "$dir"
  if [[ ! -e "$dir/ego-proxy" && ! -L "$dir/ego-proxy" ]]; then
    ln -s "$root/skill" "$dir/ego-proxy"
  elif [[ $(readlink "$dir/ego-proxy" || true) != "$root/skill" ]]; then
    echo "Preserved existing $dir/ego-proxy" >&2
  fi
done
echo "Installed $launcher. Start a new agent conversation to use the ego-proxy skill."
"$launcher" start
"$launcher" check
