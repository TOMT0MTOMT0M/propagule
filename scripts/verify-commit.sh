#!/usr/bin/env bash
# Vérifie l'ÉTAT COMMITÉ (HEAD), pas l'arbre de travail partagé : un fichier à moitié écrit
# par une autre direction ne fait plus échouer la vérification, et « vérifié » veut dire
# « ce qui est commité passe ».
# Principe : un second dossier de travail git dans out/verif/tree (ignoré par git), remis sur
# HEAD à chaque passage, avec son propre dossier de compilation et sa propre copie du pont :
# la DLL du jeu n'est ni lue ni touchée, les fenêtres Godot ouvertes ne gênent pas.
# Usage : bash scripts/verify-commit.sh [révision, HEAD par défaut]
# Rend la ligne de scripts/verify.sh (VERIFY: PASS, FAIL ou UNVERIFIED), précédée du commit.
# Après verify.sh : le jeu sans affichage (scripts/headless-check.sh), puis, si le lot touche
# ce que le monde ouvert ou la rive exécute ou dessine, l'un puis l'autre en petite fenêtre
# (scripts/world-check.sh, scripts/shore-check.sh).
#
# Pas de file inutile : un commit déjà passé, ou ancêtre d'un commit passé, est couvert et
# rend PASS tout de suite ; un commit déjà en échec rend son échec sans rejouer
# (VERIFY_FORCE=1 pour rejouer quand même). Pendant l'attente du verrou, on sort dès qu'une
# autre vérification a couvert ce commit. Sans révision donnée, on vérifie le HEAD du
# moment où le verrou est obtenu, pas celui du lancement.
set -u
# Tout le script est dans main() : bash le lit donc en entier avant d'exécuter la première
# ligne. Sans cela, le modifier pendant qu'une vérification tourne la fait dérailler (23/12/2026,
# 2 h 07 : un PASS perdu, un FAIL faux, un verrou orphelin).
main() {
cd "$(dirname "$0")/.."
# Tom joue (out/studio/TOM-JOUE dans l'arbre principal) : rien ne part, même sans affichage (26/12/2026).
if [ -e "$(cd "$(git rev-parse --git-common-dir)/.." && pwd)/out/studio/TOM-JOUE" ]; then
  echo "VERIFY: FAIL (pas lancé : Tom joue)"; exit 75
fi
ROOT="$(pwd)"
REV="${1:-HEAD}"
SHA="$(git rev-parse --short "$REV")" || { echo "VERIFY: FAIL (révision inconnue : $REV)"; exit 1; }
TREE="$ROOT/out/verif/tree"
LOCK="$ROOT/out/verif/lock"
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
mkdir -p "$ROOT/out/verif"

# Rend le commit passé qui couvre $1 (lui-même ou un descendant), sinon rien.
covered_by() {
  local f p tips
  # Un seul appel git pour le cas courant (non couvert) : l'attente passe ici toutes les 10 s.
  tips="$(ls "$ROOT"/out/verif | sed -n 's/^pass-\(.*\)\.txt$/\1/p')"
  [ -n "$tips" ] || return 1
  [ -z "$(git rev-list -1 "$1" --not $tips 2>/dev/null || echo unknown)" ] || return 1
  for f in $(ls -t "$ROOT"/out/verif/pass-*.txt); do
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
# File : chaque vérification s'y inscrit (out/verif/queue/<pid> = commit). Si une vérification
# d'un commit PLUS RÉCENT, qui contient celui-ci, tourne ou attend déjà, celle-ci sort : le
# verdict de l'autre vaudra pour les deux. Ce n'est PAS un PASS : « VERIFY: PENDING », code 3.
# La ronde (VERIFY_ALONE=1) ne s'efface jamais.
QUEUE="$ROOT/out/verif/queue"; mkdir -p "$QUEUE"
echo "$SHA" > "$QUEUE/$$"
trap 'rm -f "$QUEUE/$$"' EXIT
merged() {
  local f pid other
  [ "${VERIFY_ALONE:-0}" = 1 ] && return 0
  for f in "$QUEUE"/*; do
    [ -e "$f" ] || continue
    pid="$(basename "$f")"; [ "$pid" = "$$" ] && continue
    if ! kill -0 "$pid" 2>/dev/null; then rm -f "$f"; continue; fi
    other="$(cat "$f" 2>/dev/null)"; [ -n "$other" ] || continue
    # Même commit demandé deux fois : la plus ancienne inscription le garde.
    if [ "$other" = "$SHA" ] && [ ! "$f" -ot "$QUEUE/$$" ]; then continue; fi
    if git merge-base --is-ancestor "$SHA" "$other" 2>/dev/null; then
      echo "verify-commit: $SHA couvert par $other, déjà en file ou en cours. Verdict : relancer plus tard scripts/verify-commit.sh $SHA (réponse immédiate dès qu'un PASS le couvre)"
      echo "VERIFY: PENDING (couvert par $other)"
      exit 3
    fi
  done
  return 0
}
merged
# Une seule vérification à la fois : les suivantes attendent (40 minutes au plus).
waited=0
until mkdir "$LOCK" 2>/dev/null; do
  # Verrou orphelin : son porteur (pid noté dans lock/pid) n'existe plus, ou il a plus d'une heure.
  owner="$(cat "$LOCK/pid" 2>/dev/null)"
  if { [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; } ||
    [ -n "$(find "$LOCK" -maxdepth 0 -mmin +60 2>/dev/null)" ]; then
    echo "verify-commit: verrou orphelin (porteur ${owner:-inconnu}), repris"
    rm -rf "$LOCK"; continue
  fi
  if [ $((waited % 60)) -eq 0 ]; then
    since="$(stat -c %Y "$LOCK" 2>/dev/null || date +%s)"; [ -s "$LOCK/since" ] && since="$(cat "$LOCK/since")"
    echo "verify-commit: j'attends depuis $waited s ; vérification en cours : $(cat "$LOCK/owner" 2>/dev/null || echo inconnue), depuis $((($(date +%s) - since) / 60)) min"
  fi
  sleep 10; waited=$((waited + 10))
  settled
  merged
  if [ "$waited" -ge 2400 ]; then
    echo "VERIFY: UNVERIFIED (verrou out/verif/lock tenu depuis 40 minutes : le supprimer si aucune vérification ne tourne)"
    exit 2
  fi
done
echo $$ > "$LOCK/pid"
trap 'rm -rf "$LOCK"; rm -f "$QUEUE/$$"' EXIT
if [ $# -eq 0 ]; then SHA="$(git rev-parse --short HEAD)"; echo "$SHA" > "$QUEUE/$$"; fi
echo "$SHA" > "$LOCK/owner"; date +%s > "$LOCK/since"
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
VERIFY_HEADLESS=1 bash scripts/verify.sh 2>&1 | tee "$ROOT/out/verif/log-$SHA.txt"
CODE=${PIPESTATUS[0]}
# Échelle de preuve (docs/technique/echelle-de-preuve.md), après verify.sh :
#  - barreau 2, toujours : le jeu sans affichage, du menu à la porte du monde ouvert
#    (scripts/headless-check.sh, aucune fenêtre) ;
#  - barreau 3, seulement si les commits entrés depuis le dernier PASS touchent ce que le monde
#    ouvert ou la rive exécute ou dessine (tout godot/ sauf audio, ui, editor, props ; tout
#    crates/) : 12 s de monde ouvert (scripts/world-check.sh), puis 20 s de rive au pilote
#    (scripts/shore-check.sh), en 480x270. Ni l'un ni l'autre ne tourne sans affichage. VERIFY_SHORE=1 la force, VERIFY_SHORE=0 la saute.
extra() { # nom, commande...
  local name="$1"; shift
  echo "== $name" | tee -a "$ROOT/out/verif/log-$SHA.txt"
  if ! "$@" 2>&1 | tee -a "$ROOT/out/verif/log-$SHA.txt" | grep -q 'CHECK: PASS'; then
    # Refusé (Tom joue) : pas de PASS, mais aucun commit n'est mis en cause (`blame`).
    local why="$*" code=1
    if tail -n 3 "$ROOT/out/verif/log-$SHA.txt" | grep -q 'CHECK: REFUSED'; then why="$*, pas joué : Tom joue"; code=75; fi
    echo "VERIFY: FAIL ($why)" | tee -a "$ROOT/out/verif/log-$SHA.txt"
    sed -i 's/^VERIFY: PASS$/verify.sh: PASS (avant les contrôles en jeu)/' "$ROOT/out/verif/log-$SHA.txt"
    CODE=$code
  else
    grep 'CHECK: PASS' "$ROOT/out/verif/log-$SHA.txt" | tail -n 1
  fi
}
# Déjà joué par verify.sh, de front avec les tests ; un commit d'avant le 23/12 le joue ici.
if [ "$CODE" -eq 0 ] && [ -f scripts/headless-check.sh ] &&
  ! grep -q '^HEADLESS-CHECK: PASS' "$ROOT/out/verif/log-$SHA.txt"; then
  extra "jeu sans affichage (menu → porte du monde ouvert)" bash scripts/headless-check.sh
fi
if [ "$CODE" -eq 0 ] && [ -f scripts/shore-check.sh ]; then
  SHORE="${VERIFY_SHORE:-auto}"
  if [ "$SHORE" = auto ]; then
    SHORE=1
    LAST="$(cat "$ROOT/out/verif/last-pass" 2>/dev/null)"
    if [ -n "$LAST" ] && git merge-base --is-ancestor "$LAST" "$SHA" 2>/dev/null &&
      ! git diff --name-only "$LAST" "$SHA" | grep -Ev '\.(uid|import|md)$' |
        grep -E '^crates/|^godot/' | grep -Evq '^godot/(audio|ui|editor|props)/'; then
      SHORE=0
      echo "== monde ouvert et rive : sautés (rien de ce qu'ils exécutent ou dessinent n'a changé depuis $LAST)" | tee -a "$ROOT/out/verif/log-$SHA.txt"
    fi
  fi
  [ "$SHORE" = 1 ] && [ -f scripts/world-check.sh ] &&
    extra "monde ouvert (480x270)" bash scripts/world-check.sh
  [ "$SHORE" = 1 ] && [ "$CODE" -eq 0 ] && extra "rive (pilote automatique, 480x270)" bash scripts/shore-check.sh
fi
if [ "$CODE" -eq 0 ] && grep -q '^VERIFY: PASS' "$ROOT/out/verif/log-$SHA.txt" &&
  ! grep -q '^VERIFY: FAIL' "$ROOT/out/verif/log-$SHA.txt"; then
  cp "$ROOT/out/verif/log-$SHA.txt" "$ROOT/out/verif/pass-$SHA.txt"
  # La DLL de ce commit est mise de côté tant que le verrou est tenu : la vérification suivante
  # recompilera dans le même dossier. scripts/install-bridge.sh et ronde.sh la prennent là.
  if cp -f "$TREE/target/release/godot_bridge.dll" "$ROOT/out/verif/dll-$SHA.dll.tmp" 2>/dev/null; then
    mv -f "$ROOT/out/verif/dll-$SHA.dll.tmp" "$ROOT/out/verif/dll-$SHA.dll"
    ls -t "$ROOT"/out/verif/dll-*.dll | tail -n +6 | while read -r old; do rm -f "$old"; done
  fi
  echo "$SHA" > "$ROOT/out/verif/last-pass"
elif [ "$CODE" -eq 1 ]; then
  cd "$ROOT" && blame "$SHA"
fi
echo "verify-commit: commit $SHA, code $CODE"
exit $CODE
}
main "$@"
