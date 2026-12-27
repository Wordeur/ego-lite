#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
echo "Mise à jour d’ego-proxy et de la palette ⌘T"
if [[ -f ./sdk/index.js || -f ../../dist/out/index.js ]]; then
  echo "La vérification ouvre deux Spaces temporaires avec des proxys locaux."
  /bin/bash ./install.sh
else
  # The source archive can update the launcher and palette of an installed fork.
  root="$HOME/.local/share/ego-proxy"
  launcher="$HOME/.local/bin/ego-proxy"
  if [[ $(uname -s) != Darwin || ! -f "$root/.installed" || ! -f "$root/sdk/index.js" ||
        ! -x "$launcher" || -L "$launcher" ]]; then
    echo "Installation existante introuvable. Consulte docs/proxy-spaces.md pour une première installation." >&2
    exit 1
  fi
  /bin/bash ./palette/build.sh
  install -m 700 ./ego-proxy "$launcher"
  /bin/bash ./install-skills.sh
  "$launcher" palette on
fi
"$HOME/.local/bin/ego-proxy" version
echo "Dans l’instance ego-proxy, appuie sur ⌘T puis sur le bouton Options pour activer l’aperçu."
