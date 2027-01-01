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
  local code=0; "$@" || code=$?
  # 75 : refusé (Tom joue, mémoire, disque). Rien n'a été jugé : ce n'est pas un échec du commit.
  [ "$code" != 75 ] || { echo "VERIFY: REFUSED ($*)"; exit 75; }
  [ "$code" = 0 ] || { echo "VERIFY: FAIL ($*)"; exit 1; }
  echo "   ($name : $((SECONDS - start)) s)"
}

# VERIFY_SOFT=1 (la ronde de nuit) : un fichier mal formaté ou un avertissement de clippy se note et n'arrête rien ; le reste est
# prouvé quand même. Un code qui ne compile pas tombe ensuite aux tests. Ligne « VERIFY: NOTED (…) », reprise par scripts/ronde.sh.
NOTED=""
style() {
  [ "${VERIFY_SOFT:-0}" = 1 ] || { step "$@"; return; }
  local start=$SECONDS name="$1" code=0; echo "== $name"; shift
  "$@" || code=$?
  [ "$code" != 75 ] || { echo "VERIFY: REFUSED ($*)"; exit 75; }
  [ "$code" = 0 ] || NOTED="$NOTED${NOTED:+, }$name"
  echo "   ($name : $((SECONDS - start)) s)"
}
style "format Rust"   cargo fmt --all --check
style "lint Rust"     bash scripts/rust.sh clippy --workspace --all-targets -q -- -D warnings
[ -z "$NOTED" ] || echo "VERIFY: NOTED ($NOTED)"

SMOKE=""
if [ -n "${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}" ]; then
  SMOKE="$(mktemp)"
  # VERIFY_HEADLESS=1 (verify-commit.sh) : le jeu sans affichage suit la fumée dans cette file,
  # pendant les tests Rust, au lieu d'attendre leur fin.
  in_game() {
    CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-8}" bash scripts/smoke.sh || return $?
    [ "${VERIFY_HEADLESS:-0}" = 1 ] || return 0
    # De front : aucun calcul sans type sur un fil (docs/technique/gdscript-et-fils.md).
    local threads="$SMOKE.fils" pid code c
    bash scripts/verif-fils.sh >"$threads" 2>&1 &
    pid=$!
    bash scripts/headless-check.sh; code=$?
    # Après, pas à côté : un moteur sans affichage de plus coûte de la mémoire promise.
    [ "$code" != 0 ] || { bash scripts/bancs-monde.sh; code=$?; }
    wait "$pid" || { c=$?; [ "$c" = 75 ] && [ "$code" != 0 ] || code=$c; } # 75 : refusé, pas un échec
    cat "$threads"; rm -f "$threads"
    return "$code"
  }
  in_game >"$SMOKE" 2>&1 &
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
  step "fumée Godot et jeu sans affichage (attente restante)" smoke_verdict
fi

if [ -n "$UNVERIFIED" ]; then echo "VERIFY: UNVERIFIED (non lancé :$UNVERIFIED)"; exit 2; fi
echo "VERIFY: PASS"
