#!/usr/bin/env bash
# Planche des textures : toujours les mêmes vues, pour comparer avant et après un lot.
# Trois lieux de jour (15 h, temps clair, « élevé ») à 2 m, 20 m et 200 m, la cellule, l'éditeur.
# Usage : bash scripts/planche-textures.sh <dossier> [--avant=<dossier>] [--seul=low_streets,cellule,editeur]
#         [--vues=m2,m20,m200] [--heure=15]
#   --seul  : une partie seulement (lieux, `cellule`, `editeur`) ; n'importe quel lieu de place.gd est admis.
#   --vues  : autres vues de godot/tools/viewpoint.gd (ruine, gite, voute, rive, bord, versant, rocher…).
#   --avant : dossier d'une planche précédente ; écrit alors `paire-<vue>.png` (avant à gauche, après à droite).
#             Référence commune du 23/12 : out/studio/planche/avant.
# À lancer depuis l'arbre de l'agent : il photographie l'arbre où se trouve le script.
# Fenêtre de 1280x720 (l'éditeur en 1080p : ses panneaux se chevauchent en plus petit). Les parties se jouent de front, une place de capture chacune : trois au plus
# sur toute la machine, selon la mémoire vidéo libre (scripts/window-token.sh).
# Rend « PLANCHE: PASS <dossier>/planche.png » ou « PLANCHE: FAIL ». Journaux : <dossier>/*.log.
set -u
cd "$(dirname "$0")/.."
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
case "${1:---}" in --*) echo "PLANCHE: usage : planche-textures.sh <dossier> [--avant=…] [--seul=…] [--vues=…] [--heure=…]"; exit 2 ;; esac
OUT="$1"; shift
BEFORE=""; ONLY="low_streets,red_pit,meltwater_pool,cellule,editeur"; VIEWS="m2,m20,m200"; HOUR=15
for a in "$@"; do
  case "$a" in
    --avant=*) BEFORE="${a#*=}" ;; --seul=*) ONLY="${a#*=}" ;; --vues=*) VIEWS="${a#*=}" ;; --heure=*) HOUR="${a#*=}" ;;
    *) echo "PLANCHE: argument inconnu : $a"; exit 2 ;;
  esac
done
mkdir -p "$OUT"; ABS="$(cd "$OUT" && pwd -W 2>/dev/null || pwd)"
[ -z "$BEFORE" ] || [ -d "$BEFORE" ] || { echo "PLANCHE: FAIL (pas de dossier $BEFORE)"; exit 1; }
MAIN="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
WINDOW_VERDICT=PLANCHE # Tom joue : le jeton arrête ce script, « PLANCHE: REFUSED », code 75
. scripts/window-token.sh
FAILS="$OUT/echecs.txt"; : > "$FAILS"
# Lance Godot avec sa place et sa sauvegarde à part ; $1 : nom du journal, puis les images attendues.
shoot() {
  local name="$1" wanted="$2" log="$OUT/$1.log" own f; shift 2
  for f in $wanted; do rm -f "$OUT/$f.png"; done
  window_photo_take "planche $name"
  own="$MAIN/out/studio/tour-appdata-photo$WINDOW_TOKEN_SLOT"
  mkdir -p "$own"
  APPDATA="$(cd "$own" && pwd -W 2>/dev/null || pwd)" timeout 170 "$GODOT" --path godot --windowed \
    --resolution 1280x720 --fixed-fps 60 "$@" >"$log" 2>&1
  window_token_release
  if grep -E "^SCRIPT ERROR|^SHADER ERROR|^ERROR:|Parse Error" "$log" |
    grep -Evq "leaked at exit|still in use at exit|Leaked instance|Pages in use exist at exit|RID allocations of type|never freed"; then
    echo "$name(erreur)" >> "$FAILS"
  fi
  for f in $wanted; do [ -s "$OUT/$f.png" ] || echo "$f(absente)" >> "$FAILS"; done
}
SHOTS=""
for part in ${ONLY//,/ }; do
  case "$part" in
    cellule)
      SHOTS="$SHOTS cellule"
      (shoot cellule cellule --script res://scripts/shot.gd -- --scene=res://scenes/cell_proof.tscn \
        "--out=$ABS/cellule.png" --size=1280x720 --frames=150 --seed=7 --demo --tier=3) & ;;
    editeur)
      SHOTS="$SHOTS editeur"
      (shoot editeur editeur --script res://scripts/shot.gd -- --scene=res://editor/trame_proof.tscn \
        "--out=$ABS/editeur.png" --size=1920x1080 --frames=1700 --case=side --nointro) & ;;
    *)
      names=""; for v in ${VIEWS//,/ }; do names="$names $part-$v"; done
      SHOTS="$SHOTS$names"
      (shoot "$part" "$names" --script res://tools/viewpoint.gd -- "--view=$VIEWS" "--dir=$ABS" \
        "--site=$part" "--hour=$HOUR" --weather=clear --quality=2 --size=1280x720) & ;;
  esac
done
wait
# Une partie arrêtée par le jeton (Tom joue) n'a pas pu noter ses images manquantes.
for f in $SHOTS; do
  [ -s "$OUT/$f.png" ] || grep -q "^$f(" "$FAILS" || echo "$f(absente)" >> "$FAILS"
done
PYTHONIOENCODING=utf-8 python - "$OUT" "$BEFORE" $SHOTS <<'PY' || echo assemblage >> "$FAILS"
import os, sys
from PIL import Image, ImageDraw
out, before, names = sys.argv[1], sys.argv[2], sys.argv[3:]
W, H, BAR = 640, 360, 22
def tile(path, label, w=W, h=H):
    cell = Image.new("RGB", (w, h + BAR), (18, 18, 18))
    if os.path.isfile(path):
        cell.paste(Image.open(path).convert("RGB").resize((w, h), Image.LANCZOS), (0, BAR))
    ImageDraw.Draw(cell).text((8, 5), label, fill=(230, 230, 230))
    return cell
def grid(cells, columns, path):
    w, h = cells[0].size
    rows = -(-len(cells) // columns)
    sheet = Image.new("RGB", (w * columns, h * rows), (18, 18, 18))
    for i, cell in enumerate(cells):
        sheet.paste(cell, (i % columns * w, i // columns * h))
    sheet.save(path)
grid([tile(f"{out}/{n}.png", n) for n in names], min(3, len(names)), f"{out}/planche.png")
if before:
    for n in names:
        # Une planche rangée est compressée (décision 162) : son avant est souvent un .jpg.
        old = next((p for p in (f"{before}/{n}.png", f"{before}/{n}.jpg") if os.path.isfile(p)), None)
        if old:
            grid([tile(old, f"{n} : avant", 1280, 720), tile(f"{out}/{n}.png", f"{n} : apres", 1280, 720)], 2, f"{out}/paire-{n}.png")
        else:
            print(f"PLANCHE: pas d'avant pour {n}")
PY
if [ -s "$FAILS" ]; then echo "PLANCHE: FAIL $(tr '\n' ' ' < "$FAILS")(journaux dans $OUT)"; exit 1; fi
rm -f "$FAILS"
echo "PLANCHE: PASS $OUT/planche.png ($(git rev-parse --short HEAD)$(git diff --quiet HEAD -- godot || echo ' + modifications'))"
