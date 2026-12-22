#!/usr/bin/env bash
# Vérifie l'ÉTAT COMMITÉ (HEAD), pas l'arbre de travail partagé : un fichier à moitié écrit
# par une autre direction ne fait plus échouer la vérification, et « vérifié » veut dire
# « ce qui est commité passe ».
# Principe : un second dossier de travail git dans out/verif/tree (ignoré par git), remis sur
# HEAD à chaque passage, avec son propre dossier de compilation et sa propre copie du pont :
# la DLL du jeu n'est ni lue ni touchée, les fenêtres Godot ouvertes ne gênent pas.
# Usage : bash scripts/verify-commit.sh [révision, HEAD par défaut]
# Rend la ligne de scripts/verify.sh (VERIFY: PASS, FAIL ou UNVERIFIED), précédée du commit.
# Après verify.sh, un contrôle court de la rive (scripts/shore-check.sh) : son échec rend FAIL.
#
# Pas de file inutile : un commit déjà passé, ou ancêtre d'un commit passé, est couvert et
# rend PASS tout de suite ; un commit déjà en échec rend son échec sans rejouer
# (VERIFY_FORCE=1 pour rejouer quand même). Pendant l'attente du verrou, on sort dès qu'une
# autre vérification a couvert ce commit. Sans révision donnée, on vérifie le HEAD du
# moment où le verrou est obtenu, pas celui du lancement.
set -u
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
REV="${1:-HEAD}"
SHA="$(git rev-parse --short "$REV")" || { echo "VERIFY: FAIL (révision inconnue : $REV)"; exit 1; }
TREE="$ROOT/out/verif/tree"
LOCK="$ROOT/out/verif/lock"
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
mkdir -p "$ROOT/out/verif"

# Rend le commit passé qui couvre $1 (lui-même ou un descendant), sinon rien.
covered_by() {
  local f p
  for f in "$ROOT"/out/verif/pass-*.txt; do
    [ -e "$f" ] || continue
    p="$(basename "$f" .txt)"; p="${p#pass-}"
    if git merge-base --is-ancestor "$1" "$p" 2>/dev/null; then echo "$p"; return 0; fi
  done
  return 1
}

# Après un échec : le commit, les lignes d'erreur, et les commits entrés depuis le dernier PASS.
blame() {
  local log="$ROOT/out/verif/log-$1.txt" last
  echo "verify-commit: ÉCHEC sur le commit $1. Premières erreurs :"
  grep -E 'SCRIPT ERROR|SHADER ERROR|^ERROR|error(\[|:)|FAILED|panicked|^VERIFY: FAIL' "$log" 2>/dev/null | sort -u | head -8
  last="$(cat "$ROOT/out/verif/last-pass" 2>/dev/null)"
  if [ -n "$last" ] && git merge-base --is-ancestor "$last" "$1" 2>/dev/null; then
    echo "verify-commit: commits entrés depuis le dernier PASS ($last), le fautif est parmi eux :"
    git log --format='  %h %s' "$last..$1" | head -25
  fi
  echo "verify-commit: prévenir la direction du commit fautif et dir-technique ; inutile de relancer avant sa correction."
}

settled() {
  local by
  if by="$(covered_by "$SHA")"; then
    echo "verify-commit: commit $SHA couvert par le PASS du commit $by (out/verif/pass-$by.txt)"
    echo "VERIFY: PASS"
    exit 0
  fi
  if [ "${VERIFY_FORCE:-0}" != 1 ] && [ -f "$ROOT/out/verif/log-$SHA.txt" ] &&
    grep -q '^VERIFY: FAIL' "$ROOT/out/verif/log-$SHA.txt"; then
    blame "$SHA"
    echo "VERIFY: FAIL (déjà constaté sur $SHA, non rejoué)"
    exit 1
  fi
}

settled
# Une seule vérification à la fois : les suivantes attendent (40 minutes au plus).
waited=0
until mkdir "$LOCK" 2>/dev/null; do
  if [ "$waited" -eq 0 ]; then echo "verify-commit: une autre vérification tourne, j'attends son verdict"; fi
  sleep 10; waited=$((waited + 10))
  settled
  if [ "$waited" -ge 2400 ]; then
    echo "VERIFY: UNVERIFIED (verrou out/verif/lock tenu depuis 40 minutes : le supprimer si aucune vérification ne tourne)"
    exit 2
  fi
done
trap 'rmdir "$LOCK" 2>/dev/null' EXIT
if [ $# -eq 0 ]; then SHA="$(git rev-parse --short HEAD)"; fi
settled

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
# La fumée ne va pas sur la rive : quelques secondes de pilote automatique sur la rive, avec
# fenêtre, échec à la première ligne d'erreur (scripts/shore-check.sh). La fenêtre attend la
# fin d'une mesure en cours (out/studio/perf.lock). VERIFY_SHORE=0 pour s'en passer.
if [ "$CODE" -eq 0 ] && [ "${VERIFY_SHORE:-1}" = 1 ] && [ -f scripts/shore-check.sh ]; then
  held=0
  while [ -e "$ROOT/out/studio/perf.lock" ] && [ "$held" -lt 900 ]; do sleep 10; held=$((held + 10)); done
  echo "== rive (pilote automatique)" | tee -a "$ROOT/out/verif/log-$SHA.txt"
  if ! bash scripts/shore-check.sh 2>&1 | tee -a "$ROOT/out/verif/log-$SHA.txt" | grep -q '^SHORE-CHECK: PASS'; then
    echo "VERIFY: FAIL (scripts/shore-check.sh)" | tee -a "$ROOT/out/verif/log-$SHA.txt"
    sed -i 's/^VERIFY: PASS$/verify.sh: PASS (avant la rive)/' "$ROOT/out/verif/log-$SHA.txt"
    CODE=1
  else
    grep '^SHORE-CHECK' "$ROOT/out/verif/log-$SHA.txt"
  fi
fi
if [ "$CODE" -eq 0 ] && grep -q '^VERIFY: PASS' "$ROOT/out/verif/log-$SHA.txt" &&
  ! grep -q '^VERIFY: FAIL' "$ROOT/out/verif/log-$SHA.txt"; then
  cp "$ROOT/out/verif/log-$SHA.txt" "$ROOT/out/verif/pass-$SHA.txt"
  echo "$SHA" > "$ROOT/out/verif/last-pass"
elif [ "$CODE" -eq 1 ]; then
  cd "$ROOT" && blame "$SHA"
fi
echo "verify-commit: commit $SHA, code $CODE"
exit $CODE
