#!/usr/bin/env bash
# Jeton des fenêtres lourdes (1080p, bancs, parcours complet) : UNE seule à la fois sur la
# machine. À inclure (`. scripts/window-token.sh`), puis `window_token_take <qui>` : attend son
# tour, prend le jeton, le rend tout seul à la sortie du script (même en erreur).
# Jeton : dossier out/studio/window.lock de l'arbre principal, commun à tous les arbres git.
# Le porteur le rafraîchit toutes les 30 s ; un jeton non rafraîchi depuis 5 min (script tué,
# machine redémarrée) est périmé et repris. Les fenêtres légères (480x270, sans affichage)
# ne le prennent pas.
window_token_take() {
  local main waited=0
  main="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
  WINDOW_TOKEN="$main/out/studio/window.lock"
  mkdir -p "$main/out/studio"
  until mkdir "$WINDOW_TOKEN" 2>/dev/null; do
    if [ -n "$(find "$WINDOW_TOKEN" -maxdepth 0 -mmin +5 2>/dev/null)" ]; then
      echo "jeton: périmé ($(cat "$WINDOW_TOKEN/owner" 2>/dev/null)), repris" >&2
      rm -rf "$WINDOW_TOKEN"
      continue
    fi
    [ "$waited" -eq 0 ] && echo "jeton: une fenêtre lourde tourne ($(cat "$WINDOW_TOKEN/owner" 2>/dev/null)), j'attends" >&2
    sleep 5; waited=$((waited + 5))
  done
  echo "${1:-?} $(date +%H:%M:%S)" > "$WINDOW_TOKEN/owner"
  ( while sleep 30; do touch "$WINDOW_TOKEN" 2>/dev/null || exit; done ) &
  WINDOW_TOKEN_BEAT=$!
  trap 'kill "$WINDOW_TOKEN_BEAT" 2>/dev/null; rm -rf "$WINDOW_TOKEN"' EXIT
}
