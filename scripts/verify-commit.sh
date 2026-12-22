#!/usr/bin/env bash
# Vérifie l'ÉTAT COMMITÉ (HEAD), pas l'arbre de travail partagé : un fichier à moitié écrit
# par une autre direction ne fait plus échouer la vérification, et « vérifié » veut dire
# « ce qui est commité passe ».
# Principe : un second dossier de travail git dans out/verif/tree (ignoré par git), remis sur
# HEAD à chaque passage, avec son propre dossier de compilation et sa propre copie du pont :
# la DLL du jeu n'est ni lue ni touchée, les fenêtres Godot ouvertes ne gênent pas.
# Usage : bash scripts/verify-commit.sh [révision, HEAD par défaut]
# Rend la ligne de scripts/verify.sh (VERIFY: PASS, FAIL ou UNVERIFIED), précédée du commit.
set -u
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
REV="${1:-HEAD}"
SHA="$(git rev-parse --short "$REV")" || { echo "VERIFY: FAIL (révision inconnue : $REV)"; exit 1; }
TREE="$ROOT/out/verif/tree"
LOCK="$ROOT/out/verif/lock"
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
mkdir -p "$ROOT/out/verif"

# Une seule vérification à la fois : les suivantes attendent (40 minutes au plus).
waited=0
until mkdir "$LOCK" 2>/dev/null; do
  if [ "$waited" -eq 0 ]; then echo "verify-commit: une autre vérification tourne, j'attends"; fi
  sleep 10; waited=$((waited + 10))
  if [ "$waited" -ge 2400 ]; then
    echo "VERIFY: UNVERIFIED (verrou out/verif/lock tenu depuis 40 minutes : le supprimer si aucune vérification ne tourne)"
    exit 2
  fi
done
trap 'rmdir "$LOCK" 2>/dev/null' EXIT

if [ ! -e "$TREE/.git" ]; then
  git worktree prune
  git worktree add --detach "$TREE" "$SHA" >/dev/null 2>&1 ||
    { echo "VERIFY: FAIL (création du dossier de vérification impossible)"; exit 1; }
else
  git -C "$TREE" checkout --detach --force "$SHA" >/dev/null 2>&1 ||
    { echo "VERIFY: FAIL (mise à jour du dossier de vérification impossible)"; exit 1; }
  # Retire les fichiers disparus du dépôt ; garde les caches ignorés (target, .godot) et les .uid.
  git -C "$TREE" clean -fdq -e '*.uid'
fi

echo "verify-commit: commit $SHA ($(git log -1 --format=%s "$SHA"))"
cd "$TREE" || exit 1
# Premier passage : l'import complet du projet dépasse le délai de la fumée.
if [ ! -d godot/.godot ]; then
  echo "verify-commit: premier import du projet (une fois)"
  timeout 900 "$GODOT" --headless --path godot --import >/dev/null 2>&1
fi
unset CARGO_TARGET_DIR
# Le journal reste dans out/verif/ ; un PASS laisse pass-<commit>.txt, que
# scripts/install-bridge.sh exige avant de poser la DLL dans le jeu.
bash scripts/verify.sh 2>&1 | tee "$ROOT/out/verif/log-$SHA.txt"
CODE=${PIPESTATUS[0]}
if [ "$CODE" -eq 0 ] && grep -q '^VERIFY: PASS' "$ROOT/out/verif/log-$SHA.txt"; then
  cp "$ROOT/out/verif/log-$SHA.txt" "$ROOT/out/verif/pass-$SHA.txt"
fi
echo "verify-commit: commit $SHA, code $CODE"
exit $CODE
