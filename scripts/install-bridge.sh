#!/usr/bin/env bash
# Pose dans le jeu la DLL du pont construite sur l'état commité vérifié
# (out/verif/tree, après un `verify-commit.sh` au vert).
#
# Sous Windows, une DLL chargée par une fenêtre Godot ne peut pas être écrasée,
# mais elle peut être renommée (docs/references/pont-dll-verrou-windows.md).
# On écarte donc l'ancienne sous un autre nom, puis on copie la neuve : les
# fenêtres ouvertes gardent l'ancienne jusqu'à leur fermeture, toute fenêtre
# lancée ensuite charge la neuve.
#
# Rend BRIDGE: INSTALLED, BRIDGE: SAME (déjà à jour) ou BRIDGE: FAIL.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
src="${1:-$root/out/verif/tree/target/release/godot_bridge.dll}"
bin="$root/godot/addons/propagule/bin"
dst="$bin/godot_bridge.dll"

# Sans chemin donné : la DLL mise de côté par le dernier PASS (out/verif/dll-<commit>.dll). Elle
# ne bouge plus, une vérification peut tourner pendant la pose.
kept="$(cat "$root/out/verif/last-pass" 2>/dev/null)"
if [ $# -eq 0 ] && [ -n "$kept" ] && [ -f "$root/out/verif/dll-$kept.dll" ]; then
  src="$root/out/verif/dll-$kept.dll"
else
  kept=""
fi
if [ ! -f "$src" ]; then
  echo "BRIDGE: FAIL (no built DLL at $src; run scripts/verify-commit.sh first)"
  exit 1
fi
# Sans chemin donné : n'accepter que la DLL d'un état dont la vérification est
# passée (fichier pass-<commit>.txt) et qu'aucune vérification ne reconstruit.
if [ $# -eq 0 ]; then
  if [ -z "$kept" ] && [ -d "$root/out/verif/lock" ]; then
    echo "BRIDGE: FAIL (a verification is running in out/verif; wait for it)"
    exit 1
  fi
  sha="${kept:-$(git -C "$root/out/verif/tree" rev-parse --short HEAD 2>/dev/null)}"
  if [ ! -f "$root/out/verif/pass-$sha.txt" ]; then
    echo "BRIDGE: FAIL (no VERIFY: PASS recorded for $sha)"
    exit 1
  fi
  # Jamais de retour en arrière : une vérification lancée plus tôt sur un commit plus
  # ancien ne doit pas remplacer une DLL plus récente.
  had="$(cat "$root/out/verif/installed" 2>/dev/null)"
  if [ -n "$had" ] && [ "$had" != "$sha" ] && git -C "$root" merge-base --is-ancestor "$sha" "$had" 2>/dev/null; then
    echo "BRIDGE: FAIL ($sha is older than the installed $had; verify a newer commit)"
    exit 1
  fi
  echo "BRIDGE: source built on verified commit $sha"
fi
# Chemin donné du type dll-<commit>.dll (ronde) : même règle, jamais de retour en arrière.
if [ $# -gt 0 ]; then
  named="$(basename "$src" .dll)"
  case "$named" in dll-*)
    sha="$(git -C "$root" rev-parse --short "${named#dll-}" 2>/dev/null)"
    had="$(cat "$root/out/verif/installed" 2>/dev/null)"
    if [ -n "$sha" ] && [ -n "$had" ] && [ "$had" != "$sha" ] &&
      git -C "$root" merge-base --is-ancestor "$sha" "$had" 2>/dev/null; then
      echo "BRIDGE: KEPT ($had, already installed, is newer than $sha)"
      exit 0
    fi ;;
  esac
fi
mkdir -p "$bin"

# Anciennes DLL écartées : on enlève celles que plus aucune fenêtre ne tient.
for old in "$bin"/godot_bridge.old-*.dll; do
  [ -e "$old" ] && rm -f "$old" 2>/dev/null
done

if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
  [ -n "${sha:-}" ] && echo "$sha" > "$root/out/verif/installed"
  echo "BRIDGE: SAME"
  exit 0
fi

if [ -f "$dst" ] && ! cp -f "$src" "$dst" 2>/dev/null; then
  aside="$bin/godot_bridge.old-$(date +%H%M%S).dll"
  if ! mv "$dst" "$aside" 2>/dev/null; then
    echo "BRIDGE: FAIL (DLL locked and cannot be moved aside)"
    exit 1
  fi
  echo "BRIDGE: old DLL still loaded by an open window, moved aside as $(basename "$aside")"
fi
if ! cp -f "$src" "$dst"; then
  echo "BRIDGE: FAIL (copy failed)"
  exit 1
fi
if cmp -s "$src" "$dst"; then
  [ -n "${sha:-}" ] && echo "$sha" > "$root/out/verif/installed"
  echo "BRIDGE: INSTALLED ($(date +%H:%M:%S), $(sha256sum "$dst" | cut -c1-12))"
else
  echo "BRIDGE: FAIL (copy differs from source)"
  exit 1
fi
