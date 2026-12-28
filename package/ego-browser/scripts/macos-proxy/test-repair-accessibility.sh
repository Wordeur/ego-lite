#!/bin/bash
# No macOS calls, even when running this test on a Mac.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/mock home"
export PATH="$tmp/mock:$PATH"
app="$HOME/.local/share/ego-proxy/Ego Palette.app"
mkdir -p "$tmp/mock" "$HOME/.local/bin" "$app/Contents/MacOS"
touch "$app/Contents/Info.plist" "$app/Contents/MacOS/EgoPalette" "$HOME/active"
chmod +x "$app/Contents/MacOS/EgoPalette"

cat > "$tmp/mock/stub" <<'STUB'
#!/bin/bash
set -eu
app="$HOME/.local/share/ego-proxy/Ego Palette.app"
case "${0##*/}" in
  uname) echo Darwin ;;
  id) echo 501 ;;
  plutil) echo "${IDENTIFIER:-fr.wordeur.ego-palette}" ;;
  codesign)
    [[ "$1" = --verify && "$2" = --strict && "$3" = '-R=identifier "fr.wordeur.ego-palette"' &&
       "$4" = "$app" && -z ${BAD_SIGNATURE:-} ]] ;;
  ps)
    echo "  502 /another-user/Ego Palette.app/Contents/MacOS/EgoPalette 888"
    if [[ -f "$HOME/active" ]]; then echo "  501 $app/Contents/MacOS/EgoPalette 909"; fi
    if [[ -n ${DUPLICATE:-} ]]; then echo "  501 /elsewhere/Ego Palette.app/Contents/MacOS/EgoPalette 123"; fi ;;
  ego-proxy)
    case "$*" in
      version) echo "Ego Palette 1.8" ;;
      "palette off") echo off >> "$HOME/log"; rm -f "$HOME/active" ;;
      "palette on") echo on >> "$HOME/log"; touch "$HOME/active" ;;
      *) exit 2 ;;
    esac ;;
  tccutil)
    echo "$*" >> "$HOME/log"
    [[ $# = 3 && "$*" = "reset Accessibility fr.wordeur.ego-palette" &&
       ! -f "$HOME/active" && -z ${RESET_DENIED:-} ]] ;;
  open)
    [[ "$*" = "-R $app" || "$*" = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility" ]]
    echo open >> "$HOME/log" ;;
  *) exit 3 ;;
esac
STUB
chmod +x "$tmp/mock/stub"
for name in uname id plutil codesign ps tccutil open; do
  ln -s "$tmp/mock/stub" "$tmp/mock/$name"
done
ln -s "$tmp/mock/stub" "$HOME/.local/bin/ego-proxy"
bash repair-accessibility.sh
if IDENTIFIER=invalid bash repair-accessibility.sh --reset; then exit 1; fi
if BAD_SIGNATURE=1 bash repair-accessibility.sh --reset; then exit 1; fi
if DUPLICATE=1 bash repair-accessibility.sh --reset; then exit 1; fi
if bash repair-accessibility.sh --reset unrelated; then exit 1; fi
[[ ! -e "$HOME/log" ]]
if RESET_DENIED=1 bash repair-accessibility.sh --reset; then exit 1; fi
[[ $(cat "$HOME/log") = $'off\nreset Accessibility fr.wordeur.ego-palette\non' && -f "$HOME/active" ]]
: > "$HOME/log"
if bash repair-accessibility.sh --reset < /dev/null; then exit 1; fi
[[ -f "$HOME/active" ]]
: > "$HOME/log"
bash repair-accessibility.sh --reset <<< ""
[[ $(cat "$HOME/log") = $'off\nreset Accessibility fr.wordeur.ego-palette\nopen\nopen\non' && -f "$HOME/active" ]]
echo "Accessibility repair tests passed."
