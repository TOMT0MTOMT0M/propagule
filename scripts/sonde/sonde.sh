#!/usr/bin/env bash
# Interroge le monde (relief, lacs, arbres) sans affichage, depuis un petit projet à part : le projet du jeu n'est
# pas ouvert, sa DLL n'est pas tenue. Un seul passage à la fois par arbre, 110 s au plus.
#   bash scripts/sonde/sonde.sh lieux.gd [-- --seed=1]                 où filmer : lacs, points hauts, bois
#   bash scripts/sonde/sonde.sh verif-plans.gd -- <fichier de plans>…  un trajet de caméra passe-t-il ?
#   bash scripts/sonde/sonde.sh faune.gd -- [--lieux=x,y;x,y] [--sortie=<dossier>]   espèces de la graine, groupes
#   bash scripts/sonde/sonde.sh <autre script .gd> [-- arguments]      `ClassDB.instantiate("WorldGround")` y répond
# Un chemin d'argument s'écrit T:/… ou relatif au dossier d'où l'on appelle.
# Rend la sortie du script, puis « SONDE: PASS » ou « SONDE: FAIL <raison> ». Un script n'est cru que s'il écrit sa
# ligne de fin, en dernier : « <NOM>: PASS » (LIEUX, FAUNE…) ou « V fini ». Projet et caches : out/sonde/.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
WORK="$ROOT/out/sonde"; ADDON="$ROOT/godot/addons/propagule"; PROJECT="$WORK/projet"; LOCK="$WORK/verrou"
win() { (cd "$(dirname "$1")" && echo "$(pwd -W 2>/dev/null || pwd)/$(basename "$1")"); }
[ $# -gt 0 ] || { echo "SONDE: FAIL aucun script donné (lieux.gd, verif-plans.gd, faune.gd ou un autre)"; exit 2; }
SCRIPT="$1"; shift
[ -f "$SCRIPT" ] || SCRIPT="$HERE/$SCRIPT"
[ -f "$SCRIPT" ] || { echo "SONDE: FAIL script absent : $SCRIPT"; exit 2; }
[ -f "$ADDON/bin/godot_bridge.dll" ] || { echo "SONDE: FAIL pas de pont dans $ADDON/bin (bash scripts/install-bridge.sh)"; exit 2; }
# Godot tourne dans son projet : un fichier donné en argument est rendu absolu.
ARGS=(); for a in "$@"; do [ -f "$a" ] && a="$(win "$a")"; ARGS+=("$a"); done
mkdir -p "$WORK/appdata" "$PROJECT/addons/propagule/bin"
for i in $(seq 1 90); do
  mkdir "$LOCK" 2>/dev/null && break
  [ -n "$(find "$LOCK" -maxdepth 0 -mmin +3 2>/dev/null)" ] && rmdir "$LOCK" 2>/dev/null # passage tué
  [ "$i" = 90 ] && { echo "SONDE: FAIL occupée depuis 90 s"; exit 1; }
  sleep 1
done
LOG="$WORK/sonde.log"; trap 'rmdir "$LOCK"' EXIT
cp -u "$HERE/projet/project.godot" "$PROJECT/"; cp "$ADDON/propagule.gdextension" "$PROJECT/addons/propagule/"
cmp -s "$ADDON/bin/godot_bridge.dll" "$PROJECT/addons/propagule/bin/godot_bridge.dll" \
  || cp "$ADDON/bin/godot_bridge.dll" "$PROJECT/addons/propagule/bin/" || { echo "SONDE: FAIL pont non copié"; exit 1; }
APPDATA="$(win "$WORK/appdata")"; export APPDATA
# Sans cette liste, Godot ne charge pas le pont ; un import la ferait aussi, mais il plante en sortant (26/12/2026).
mkdir -p "$PROJECT/.godot"; echo "res://addons/propagule/propagule.gdextension" > "$PROJECT/.godot/extension_list.cfg"
timeout 110 "$GODOT" --headless --path "$(win "$PROJECT")" --script "$(win "$SCRIPT")" ${ARGS[@]+"${ARGS[@]}"} 2>&1 | tee "$LOG"
CODE=${PIPESTATUS[0]}
BAD="$(grep -aE '^SCRIPT ERROR|^ERROR:|Parse Error|panicked|^[A-Z]+: FAIL|^V FAIL' "$LOG" | grep -avE 'leaked at exit|still in use at exit|Leaked instance|Pages in use exist at exit' | head -n 1)"
grep -qaE '^[A-Z]+: PASS|^V fini' "$LOG" || BAD="${BAD:-pas de ligne de fin (<NOM>: PASS ou V fini)}"
[ "$CODE" = 124 ] && BAD="arrêtée au bout de 110 s"
[ "$CODE" = 0 ] || BAD="${BAD:-rien au journal} (code $CODE)"
[ -z "$BAD" ] || { echo "SONDE: FAIL $BAD"; exit 1; }
echo "SONDE: PASS"
