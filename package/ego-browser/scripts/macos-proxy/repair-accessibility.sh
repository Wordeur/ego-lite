#!/bin/bash
# Run separately from installation. Rebuilding an ad hoc signed app here
# could change the code identity whose Accessibility decision we are fixing.
set -euo pipefail

fail() { echo "Ego Palette — $*" >&2; exit 1; }
[[ $# = 0 || ( $# = 1 && $1 = --reset ) ]] || fail "Usage : bash repair-accessibility.sh [--reset]"
[[ $(uname -s) = Darwin ]] || fail "Ce script nécessite macOS."
[[ $(id -u) != 0 ]] || fail "Utilise ton compte habituel, sans sudo."

root="$HOME/.local/share/ego-proxy"
app="$root/Ego Palette.app"
bin="$app/Contents/MacOS/EgoPalette"
plist="$app/Contents/Info.plist"
cli="$HOME/.local/bin/ego-proxy"
[[ -x "$cli" && -x "$bin" && -f "$plist" && ! -L "$app" ]] || fail "Installation introuvable ou déplacée."
[[ $(plutil -extract CFBundleIdentifier raw -o - "$plist") = fr.wordeur.ego-palette ]] ||
  fail "Identifiant inattendu. Aucune autorisation modifiée."
codesign --verify --strict -R='identifier "fr.wordeur.ego-palette"' "$app" ||
  fail "Signature invalide. Aucune autorisation modifiée."
"$cli" version
echo "Signature vérifiée."

# Inspect only the current user's palette processes. Never print command lines.
palette_state() {
  ps -axww -o uid=,command= | awk -v user="$(id -u)" -v bin="$bin" '
    $1 == user {
      sub(/^[[:space:]]*[0-9]+[[:space:]]+/, "")
      if ($0 == bin || index($0, bin " ") == 1) count++
      else if ($0 ~ /^\/.*\/Ego Palette\.app\/Contents\/MacOS\/EgoPalette( |$)/) other++
    }
    END {
      if (other || count > 1) print "conflict"
      else if (count) print "running"
      else print "stopped"
    }'
}

state=$(palette_state)
[[ $state != conflict ]] || fail "Une autre copie d’Ego Palette tourne. Quitte les doublons avant de continuer."
[[ $state = running && ! -e "$root/palette.off" ]] ||
  fail "Ouvre d’abord la palette avec ~/.local/bin/ego-proxy palette on puis vérifie ⌘T."
echo "Une seule copie active à l’emplacement attendu."
if [[ $# = 0 ]]; then
  echo "Diagnostic terminé. Vérifie l’accès dans ⌘T → Options. Aucune autorisation modifiée."
  exit 0
fi

# Restore the previously enabled palette on interruption or reset failure.
restart_palette() {
  "$cli" palette on || echo "Relance la palette avec ~/.local/bin/ego-proxy palette on" >&2
}
trap restart_palette EXIT
"$cli" palette off
for ((i=0; i<50; i++)); do
  state=$(palette_state)
  if [[ $state = stopped ]]; then break; fi
  sleep 0.1
done
[[ $state = stopped ]] || fail "La palette est toujours active. Aucune autorisation modifiée."

# The service and bundle identifier must both remain literal and mandatory.
tccutil reset Accessibility fr.wordeur.ego-palette ||
  fail "macOS a refusé la réinitialisation ciblée. Ne réinitialise pas les autres apps."
echo "Décision Accessibilité effacée pour Ego Palette uniquement."
echo "Dans Accessibilité, clique sur + puis glisse Ego Palette depuis le Finder dans le sélecteur."
echo "Choisis Ouvrir et active Ego Palette. Tu peux aussi utiliser ⌘⇧G avec le chemin suivant."
echo "$app"
open -R "$app" || echo "Utilise ⌘⇧G dans le sélecteur de fichiers."
open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility' ||
  echo "Ouvre Réglages Système → Confidentialité et sécurité → Accessibilité."
read -r -p "Une fois l’app cochée, reviens dans ce Terminal et appuie sur Entrée. " _ ||
  fail "Autorisation à vérifier dans Réglages Système."
"$cli" palette on
trap - EXIT
for ((i=0; i<50; i++)); do
  state=$(palette_state)
  if [[ $state = running ]]; then break; fi
  sleep 0.1
done
[[ $state = running ]] || fail "Impossible de confirmer le redémarrage de la palette."
echo "Palette relancée. Dans ego-proxy, ouvre ⌘T → Options pour vérifier l’autorisation effective."
