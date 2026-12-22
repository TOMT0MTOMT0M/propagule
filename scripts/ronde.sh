#!/usr/bin/env bash
# Ronde de dir-technique : vérifie HEAD (état commité, contrôle de rive compris), joue le
# parcours complet dans l'arbre de vérification, et seulement si tout passe : pose la DLL dans
# le jeu et fige ce commit dans out/jouable. Une ligne par ronde dans out/studio/rondes.log.
# Usage : bash scripts/ronde.sh
set -u
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
JOURNAL="$ROOT/out/studio/rondes.log"
mkdir -p "$ROOT/out/studio"
note() { echo "$(date '+%d/%m %H:%M') $*" | tee -a "$JOURNAL"; }

SHA="$(git rev-parse --short HEAD)"
bash scripts/verify-commit.sh "$SHA" > "$ROOT/out/studio/ronde-verif.log" 2>&1
if ! grep -q '^VERIFY: PASS' "$ROOT/out/studio/ronde-verif.log" || grep -q '^VERIFY: FAIL' "$ROOT/out/studio/ronde-verif.log"; then
  note "$SHA VERIFY FAIL : $(grep -E '^VERIFY: FAIL|^SHORE-CHECK: FAIL|^SMOKE: FAIL' "$ROOT/out/studio/ronde-verif.log" | head -2 | tr '\n' ' ')"
  exit 1
fi
# L'arbre de vérification doit encore porter ce commit (une autre vérification a pu le déplacer).
if [ "$(git -C out/verif/tree rev-parse --short HEAD)" != "$SHA" ] || [ -d out/verif/lock ]; then
  note "$SHA VERIFY PASS, parcours non joué (out/verif/tree repris par une autre vérification)"
  exit 2
fi
TOUR="$ROOT/out/studio/tour-$SHA"
( cd out/verif/tree && bash scripts/tour.sh "$TOUR" ) > "$ROOT/out/studio/ronde-tour.log" 2>&1
if ! grep -q '^TOUR: PASS' "$ROOT/out/studio/ronde-tour.log"; then
  note "$SHA VERIFY PASS, TOUR FAIL : $(grep -E '^TOUR:' "$ROOT/out/studio/ronde-tour.log" | tr '\n' ' ') (journal $TOUR/run.log)"
  exit 1
fi
BRIDGE="$(bash scripts/install-bridge.sh 2>&1 | tail -n 1)"
FROZEN="$(bash scripts/figer-jouable.sh "$SHA" 2>&1 | head -n 1)"
note "$SHA VERIFY PASS, TOUR PASS ($(ls "$TOUR" | grep -c '\.png$') captures) ; $BRIDGE ; $FROZEN"
case "$FROZEN" in *FROZEN*) exit 0 ;; *) exit 1 ;; esac
