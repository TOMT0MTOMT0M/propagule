#!/usr/bin/env bash
# Bancs des règles du monde ouvert SANS AFFICHAGE, l'un après l'autre (un seul moteur à la fois) : la gorgée du nageur et la
# Strate du monde ouvert. Lancés par scripts/verify.sh après headless-check.sh, donc à chaque ronde ; 45 s environ.
# Ils veulent le pont de l'arbre où ils tournent : sur un pont d'avant, ils échouent.
# Usage : bash scripts/bancs-monde.sh. Rend « BANCS-MONDE: PASS » ou « FAIL ». Journaux : out/bancs-monde-<banc>.log.
set -u
cd "$(dirname "$0")/.."
ROOT="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)"
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
mkdir -p out
OWN="$(mktemp -d)"; PID=""
trap '[ -z "$PID" ] || kill "$PID" 2>/dev/null; wait 2>/dev/null; rm -rf "$OWN"' EXIT
base="$(cd "$OWN" && pwd -W 2>/dev/null || pwd)"
# Mêmes fuites de fermeture écartées que headless-check.sh.
errors() {
  tr -d '\r' <"$1" | grep -E "SCRIPT ERROR|SHADER ERROR|^ERROR:|Parse Error" |
    grep -Ev "Not supported by this display server|RID allocations of type|resources still in use at exit|Leaked instance|were leaked at exit|were never freed|Pages in use exist at exit"
}
start=$SECONDS
# nom, script, verdict exact attendu en fin de ligne, délai (s). La Strate attend la carte du monde, 200 s au plus par attente.
while read -r name script limit verdict; do
  if [ -e "$ROOT/out/studio/TOM-JOUE" ]; then echo "BANCS-MONDE: REFUSED (Tom joue, rien lancé)"; exit 75; fi
  log="out/bancs-monde-$name.log"; rm -f "$log"
  mkdir -p "$OWN/$name" # dossier du joueur vide, à lui : la Strate refuse de toucher une vraie partie
  APPDATA="$base/$name" timeout "$limit" "$GODOT" --headless --path godot --script "$script" >"$log" 2>&1 </dev/null &
  PID=$!; wait "$PID"; code=$?; PID=""
  if [ "$code" = 124 ]; then echo "BANCS-MONDE: FAIL ($name : délai de $limit s dépassé, voir $log)"; exit 1; fi
  if [ -n "$(errors "$log")" ]; then echo "BANCS-MONDE: FAIL ($name : erreur, voir $log)"; errors "$log" | head -n 3; exit 1; fi
  # En fin de ligne : « PASS (screen only, the rule was not tried) » n'est pas une réussite.
  if ! tr -d '\r' <"$log" | grep -q "$verdict\$"; then
    echo "BANCS-MONDE: FAIL ($name, code $code, voir $log)"; grep -E "${verdict%%:*}: (FAIL|PASS)|: NO" "$log" | head -n 3; exit 1
  fi
done <<'LISTE'
nageur res://world/open_drink_proof.gd 180 DRINK: PASS
strate res://world/open_strate_proof.gd 420 OPEN STRATE: PASS
LISTE
echo "BANCS-MONDE: PASS (nageur et Strate, $((SECONDS - start)) s)"
