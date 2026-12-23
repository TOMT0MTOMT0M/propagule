#!/usr/bin/env bash
# Boucle de vérification. Rend VERIFY: PASS, FAIL ou UNVERIFIED.
# Les tests Rust et la fumée Godot (pont en release, dossier de compilation à part) tournent
# de front. Hors de cette boucle depuis le 23/12/2026 : scripts/net-test.sh, qui rejouait les
# tests de quatre crates déjà passés ici, puis une charge à 12 clients non bloquante (le solo
# passe d'abord). À lancer à la main après un changement de protocol, server ou transport.
set -u
cd "$(dirname "$0")/.."
UNVERIFIED=""
step() {
  local start=$SECONDS name="$1"
  echo "== $name"; shift
  "$@" || { echo "VERIFY: FAIL ($*)"; exit 1; }
  echo "   ($name : $((SECONDS - start)) s)"
}

step "format Rust"   cargo fmt --all --check
step "lint Rust"     cargo clippy --workspace --all-targets -q -- -D warnings

SMOKE=""
if [ -n "${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}" ]; then
  SMOKE="$(mktemp)"
  CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-8}" bash scripts/smoke.sh >"$SMOKE" 2>&1 &
  SMOKE_PID=$!
  # Un échec des tests sort tout de suite, mais jamais en laissant la fumée derrière lui.
  trap 'wait "$SMOKE_PID" 2>/dev/null; rm -f "$SMOKE"' EXIT
else
  UNVERIFIED="$UNVERIFIED godot"
fi

step "tests Rust"    bash scripts/rust-tests.sh

if command -v gdformat >/dev/null 2>&1; then
  step "format GDScript" gdformat --check godot/scripts
  step "lint GDScript"   gdlint godot/scripts
else
  UNVERIFIED="$UNVERIFIED gdtoolkit"
fi

if [ -n "$SMOKE" ]; then
  smoke_verdict() { wait "$SMOKE_PID"; local code=$?; cat "$SMOKE"; return "$code"; }
  step "fumée Godot (attente restante)" smoke_verdict
fi

if [ -n "$UNVERIFIED" ]; then echo "VERIFY: UNVERIFIED (non lancé :$UNVERIFIED)"; exit 2; fi
echo "VERIFY: PASS"
