#!/usr/bin/env bash
# Boucle de vérification. Rend VERIFY: PASS, FAIL ou UNVERIFIED.
set -u
cd "$(dirname "$0")/.."
UNVERIFIED=""
step() { echo "== $1"; shift; "$@" || { echo "VERIFY: FAIL ($*)"; exit 1; }; }

step "format Rust"   cargo fmt --all --check
step "lint Rust"     cargo clippy --workspace --all-targets -q -- -D warnings
step "tests Rust"    cargo test --workspace -q

if command -v gdformat >/dev/null 2>&1; then
  step "format GDScript" gdformat --check godot/scripts
  step "lint GDScript"   gdlint godot/scripts
else
  UNVERIFIED="$UNVERIFIED gdtoolkit"
fi

GODOT4_BIN="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
if [ -n "${GODOT4_BIN:-}" ]; then
  step "fumée Godot" bash scripts/smoke.sh
else
  UNVERIFIED="$UNVERIFIED godot"
fi

if [ -f scripts/net-test.sh ]; then
  step "réseau" bash scripts/net-test.sh
else
  UNVERIFIED="$UNVERIFIED reseau"
fi

if [ -n "$UNVERIFIED" ]; then echo "VERIFY: UNVERIFIED (non lancé :$UNVERIFIED)"; exit 2; fi
echo "VERIFY: PASS"
