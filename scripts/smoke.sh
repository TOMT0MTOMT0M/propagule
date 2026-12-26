#!/usr/bin/env bash
# Scène de fumée Godot. Un code de sortie 0 de Godot ne prouve rien :
# on exige « SMOKE: PASS » dans le log et aucune ligne d'erreur.
set -u
cd "$(dirname "$0")/.."
# Godot 4.8 (ADR 0004). GODOT4_BIN global sert a un autre projet reste en 4.7.2 : on ne le lit pas ici.
GODOT4_BIN="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
SCENE="${1:-res://scenes/smoke.tscn}"
LOG="out/smoke.log"
mkdir -p out godot/addons/propagule/bin

# Le jeu tourne avec le pont en release (la debug rend la peau et le motif bien plus lents).
# PROPAGULE_BRIDGE_PROFILE=debug pour l'ancien comportement.
PROFILE="${PROPAGULE_BRIDGE_PROFILE:-release}"
. scripts/rust-token.sh # une place Rust le temps de la compilation seulement
RUST_VERDICT=SMOKE rust_token_take "$(basename "$PWD") : smoke.sh"
if [ "$PROFILE" = "release" ]; then
  cargo build --release -p godot_bridge -q || { echo "SMOKE: FAIL (cargo build)"; exit 1; }
else
  cargo build -p godot_bridge -q || { echo "SMOKE: FAIL (cargo build)"; exit 1; }
fi
rust_token_release
if [ -f target/$PROFILE/godot_bridge.dll ]; then
  LIB=godot_bridge.dll
elif [ -f target/$PROFILE/libgodot_bridge.so ]; then
  LIB=libgodot_bridge.so
else
  echo "SMOKE: FAIL (bibliothèque du pont introuvable)"; exit 1
fi
# Sous Windows, un Godot encore ouvert verrouille la DLL : la copie échoue et on testerait l'ancien pont.
if ! cmp -s "target/$PROFILE/$LIB" "godot/addons/propagule/bin/$LIB"; then
  cp "target/$PROFILE/$LIB" godot/addons/propagule/bin/ 2>/dev/null
  if ! cmp -s "target/$PROFILE/$LIB" "godot/addons/propagule/bin/$LIB"; then
    echo "SMOKE: FAIL (copie du pont impossible : ferme les fenêtres Godot ouvertes)"; exit 1
  fi
fi

timeout 120 "$GODOT4_BIN" --headless --path godot --import >"out/import.log" 2>&1
timeout 60 "$GODOT4_BIN" --headless --path godot --quit-after 600 "$SCENE" >"$LOG" 2>&1
CODE=$?

# L'éditeur, en se fermant après l'import, liste parfois ce qu'il n'a pas rendu (ronde 2171fa8, 23/12) :
# bruit du moteur, pas du jeu. Écarté dans le journal d'import seulement.
EDITOR_EXIT="^ERROR: (BUG: Unreferenced static string|[0-9]+ RID allocations of type .* were leaked at exit|Pages in use exist at exit)"
FOUND="$(grep -E "SCRIPT ERROR|SHADER ERROR|^ERROR:|Parse Error" "$LOG"; grep -E "SCRIPT ERROR|SHADER ERROR|^ERROR:|Parse Error" out/import.log | grep -Ev "$EDITOR_EXIT")"
if [ -n "$FOUND" ]; then
  echo "SMOKE: FAIL (erreur dans le log)"
  echo "$FOUND" | head -n 20
  exit 1
fi
if [ "$CODE" -eq 124 ]; then echo "SMOKE: FAIL (délai dépassé)"; exit 1; fi
if ! grep -q "^SMOKE: PASS" "$LOG"; then
  echo "SMOKE: FAIL (ligne SMOKE: PASS absente, code $CODE)"
  tail -n 20 "$LOG"
  exit 1
fi
echo "SMOKE: PASS"
