#!/bin/bash
# Install the two entry skills for both fresh installs and source updates.
set -euo pipefail
umask 077
here=$(cd "$(dirname "$0")" && pwd)
root="$HOME/.local/share/ego-proxy"
mkdir -p "$root/skill" "$root/ego-browser-skill"
install -m 600 "$here/SKILL.md" "$root/skill/SKILL.md"
install -m 600 "$here/ego-browser.SKILL.md" "$root/ego-browser-skill/SKILL.md"
for dir in "$HOME/.agents/skills" "$HOME/.codex/skills" "$HOME/.claude/skills"; do
  mkdir -p "$dir"
  for name in ego-browser ego-proxy; do
    target="$root/skill"
    if [[ $name = ego-browser ]]; then target="$root/ego-browser-skill"; fi
    if [[ -L "$dir/$name" && $(readlink "$dir/$name") = "$target" ]]; then continue; fi
    if [[ -e "$dir/$name" || -L "$dir/$name" ]]; then
      backup="$root/skill-backups/$(date +%Y%m%d-%H%M%S)-$$"
      mkdir -p "$backup"
      # Each host has a separate backup, including broken symlinks.
      host=$(basename "$(dirname "$dir")")
      mv "$dir/$name" "$backup/$host-$name"
      echo "Saved previous skill in $backup/$host-$name"
    fi
    ln -s "$target" "$dir/$name"
  done
done
echo "Skills installed. Reload skills or start a new conversation to use /ego-browser."
