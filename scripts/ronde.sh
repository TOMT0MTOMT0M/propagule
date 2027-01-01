#!/usr/bin/env bash
# Ronde de dir-technique : vérifie HEAD (état commité, contrôle du monde ouvert compris), joue
# dans un arbre à part (out/ronde/tree) le parcours complet, du menu au monde ouvert, puis celui de l'ancienne
# rive jusqu'à l'aube (seule preuve de la nuit et de la portée ; RONDE_RIVE=0 le saute), et seulement si tout passe : pose la DLL dans
# le jeu et fige ce commit dans out/jouable. Une ligne par ronde dans out/studio/rondes.log.
# Le parcours joue toujours la même graine (RONDE_SEED, 2882) : la chasseuse y vient, une étape non vue veut dire quelque chose.
# Usage : bash scripts/ronde.sh [--suite]
# --suite : attend d'abord qu'un commit depuis la dernière ronde (réussie ou non) change autre chose que des
# documents, des scripts ou des outils (une ronde sur des documents rejoue le même jeu et tient une fenêtre pour rien).
set -u
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
JOURNAL="$ROOT/out/studio/rondes.log"
mkdir -p "$ROOT/out/studio"
note() { echo "$(date '+%d/%m %H:%M') $*" | tee -a "$JOURNAL"; }

if [ "${1:-}" = --suite ]; then
  DONE="$(tail -n 1 "$JOURNAL" 2>/dev/null | awk '{print $3}')"
  while [ -n "$DONE" ] && git merge-base --is-ancestor "$DONE" HEAD 2>/dev/null &&
    ! git diff --name-only "$DONE" HEAD | grep -Evq '^(docs/|scripts/|\.claude/|godot/tools/viewpoint|godot/scripts/shot)|\.(md|uid)$'; do
    sleep 20
  done
fi

SHA="$(git rev-parse --short HEAD)"
STYLE=""
# La ronde passe devant tout le studio : compilations et fenêtres. Tant qu'elle tourne (ronde.pid), les files laissent un seul
# autre cargo et deux moteurs sans fenêtre. Ses preuves de sauvegarde, en priorité basse, ont vingt minutes au lieu de dix.
echo "$$" > "$ROOT/out/studio/ronde.pid"; trap 'rm -f "$ROOT/out/studio/ronde.pid"' EXIT
HEADLESS_CHECK_SAVES_TIMEOUT=1200 WINDOW_FIRST=1 RUST_FIRST=1 VERIFY_ALONE=1 VERIFY_SOFT=1 bash scripts/verify-commit.sh "$SHA" > "$ROOT/out/studio/ronde-verif.log" 2>&1
if ! grep -q '^VERIFY: PASS' "$ROOT/out/studio/ronde-verif.log" || grep -q '^VERIFY: FAIL' "$ROOT/out/studio/ronde-verif.log"; then
  note "$SHA VERIFY FAIL : $(grep -E '^VERIFY: (FAIL|REFUSED|UNVERIFIED)|^WORLD-CHECK: FAIL|^SHORE-CHECK: FAIL|^SMOKE: FAIL' "$ROOT/out/studio/ronde-verif.log" | head -2 | tr '\n' ' ')"
  exit 1
fi
# Format et lint n'arrêtent pas la ronde (VERIFY_SOFT) : ils se corrigent le matin, sans rien cacher du reste.
STYLE="$(sed -n 's/^VERIFY: NOTED (\(.*\))$/ ; À CORRIGER : \1/p' "$ROOT/out/studio/ronde-verif.log" | head -1)"
# Le parcours se joue dans un arbre à lui (out/ronde/tree) : out/verif/tree peut être repris à
# tout moment par la vérification d'une autre direction. La DLL de ce commit est mise de côté
# tout de suite ; si l'arbre de vérification a déjà bougé, on la garde seulement si le Rust
# est le même.
RONDE="$ROOT/out/ronde"; TREE="$RONDE/tree"; DLL="$RONDE/dll-$SHA.dll"
mkdir -p "$RONDE"
# D'abord la DLL mise de côté par le PASS d'un commit au même Rust ; sinon l'arbre de vérification.
FROM=""
for f in $(ls -t out/verif/dll-*.dll 2>/dev/null); do
  p="$(basename "$f" .dll)"; p="${p#dll-}"
  if git diff --quiet "$p" "$SHA" -- crates Cargo.toml Cargo.lock 2>/dev/null; then FROM="$f"; break; fi
done
if [ -z "$FROM" ]; then
  BUILT="$(git -C out/verif/tree rev-parse --short HEAD)"
  if [ -d out/verif/lock ] || ! git diff --quiet "$BUILT" "$SHA" -- crates Cargo.toml Cargo.lock; then
    note "$SHA VERIFY PASS, parcours non joué (aucune DLL vérifiée au même Rust)"
    exit 2
  fi
  FROM=out/verif/tree/target/release/godot_bridge.dll
fi
cp -f "$FROM" "$DLL" || { note "$SHA copie de la DLL impossible"; exit 2; }
ls -t "$RONDE"/dll-*.dll | tail -n +6 | while read -r old; do rm -f "$old"; done # cinq gardées, comme out/verif
if [ ! -e "$TREE/.git" ]; then
  git worktree prune
  git worktree add --detach "$TREE" "$SHA" >/dev/null 2>&1 || { note "$SHA arbre de ronde impossible"; exit 2; }
else
  git -C "$TREE" checkout --detach --force "$SHA" >/dev/null 2>&1 || { note "$SHA arbre de ronde impossible"; exit 2; }
  git -C "$TREE" clean -fdq -e '*.uid' -e '.godot'
fi
mkdir -p "$TREE/godot/addons/propagule/bin"
cp -f "$DLL" "$TREE/godot/addons/propagule/bin/godot_bridge.dll"
[ -d "$TREE/godot/.godot" ] || cp -r "$ROOT/godot/.godot" "$TREE/godot/.godot"
timeout 900 "${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}" --headless --path "$TREE/godot" --import >/dev/null 2>&1
TOUR="$ROOT/out/studio/tour-$SHA"
# Son annonce reste entre les deux parcours : sans elle, une prise de dix minutes s'est glissée là (27/12, 3 h 29).
( cd "$TREE" && TOUR_ROUND=1 WINDOW_ROUND_KEEP="${RONDE_RIVE:-1}" TOUR_TIMEOUT=1500 bash scripts/tour.sh "$TOUR" --seed="${RONDE_SEED:-2882}" --robe="${RONDE_ROBE:-3.4.2}" ) > "$ROOT/out/studio/ronde-tour.log" 2>&1
if ! grep -q '^TOUR: PASS' "$ROOT/out/studio/ronde-tour.log"; then
  rm -f "$ROOT/out/studio/window.round"
  note "$SHA VERIFY PASS$STYLE, TOUR FAIL : $(grep -E '^TOUR:' "$ROOT/out/studio/ronde-tour.log" | tr '\n' ' ') (journal $TOUR/run.log)"
  exit 1
fi
SHORE=""
if [ "${RONDE_RIVE:-1}" = 1 ]; then
  ( cd "$TREE" && TOUR_ROUND=1 TOUR_TIMEOUT=1200 bash scripts/tour.sh "$TOUR-rive" --start=creature --seed="${RONDE_SEED:-2882}" ) > "$ROOT/out/studio/ronde-rive.log" 2>&1
  if ! grep -q '^TOUR: PASS' "$ROOT/out/studio/ronde-rive.log"; then
    note "$SHA VERIFY PASS, TOUR PASS, RIVE FAIL : $(grep -E '^TOUR:' "$ROOT/out/studio/ronde-rive.log" | tr '\n' ' ') (journal $TOUR-rive/run.log)"
    exit 1
  fi
  SHORE=" ; RIVE PASS ($(ls "$TOUR-rive" | grep -Ec '\.(png|jpg)$') captures$(sed -n 's/^TOUR: PASS, \(étapes non vues :.*\)/, \1/p' "$ROOT/out/studio/ronde-rive.log" | tail -n 1))"
fi
HAD="$(cat out/verif/installed 2>/dev/null)"
if [ -n "$HAD" ] && [ "$HAD" != "$SHA" ] && git merge-base --is-ancestor "$SHA" "$HAD" 2>/dev/null; then
  BRIDGE="BRIDGE: KEPT ($HAD est plus récent)"
else
  BRIDGE="$(bash scripts/install-bridge.sh "$DLL" 2>&1 | tail -n 1)"
  case "$BRIDGE" in *INSTALLED* | *SAME*) echo "$SHA" > out/verif/installed ;; esac
fi
FROZEN="$(FIGER_DLL="$DLL" FIGER_IMPORTED="$TREE/godot/.godot" bash scripts/figer-jouable.sh "$SHA" 2>&1 | head -n 1)"
MISSED="$(sed -n 's/^TOUR: PASS, \(étapes non vues :.*\)/, \1/p' "$ROOT/out/studio/ronde-tour.log" | tail -n 1)"
note "$SHA VERIFY PASS, TOUR PASS ($(ls "$TOUR" | grep -Ec '\.(png|jpg)$') captures$MISSED)$SHORE$STYLE ; $BRIDGE ; $FROZEN"
case "$FROZEN" in *FROZEN*) exit 0 ;; *) exit 1 ;; esac
