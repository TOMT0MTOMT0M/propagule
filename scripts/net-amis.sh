#!/usr/bin/env bash
# Test réseau en vrais processus (spec 038, règles 7 et 8) : un hôte sans affichage et deux
# invités robots, en UDP sur 127.0.0.1. Les deux entrent et jouent ; l'hôte est tué net ; chaque
# invité l'annonce en moins de 15 s et se termine seul.
# Rend « NET-AMIS: PASS (...) » ou « NET-AMIS: FAIL <raison> ». Journaux : out/net-amis/.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

LOGS=out/net-amis
BIN="${CARGO_TARGET_DIR:-target}/debug/examples"
PLAY=3       # secondes de jeu avant de tuer l'hôte
NOTICE=15000 # délai laissé aux invités pour l'annoncer, en ms
LIFE=90      # chaque processus s'arrête de lui-même après ce délai, quoi qu'il arrive
PIDS=()

cleanup() {
    local pid
    for pid in ${PIDS[@]+"${PIDS[@]}"}; do
        # -9 : un programme Windows ne reçoit pas les autres signaux.
        kill -9 "$pid"
        wait "$pid"
    done 2>/dev/null
}
trap cleanup EXIT
trap 'exit 130' INT TERM

fail() {
    echo "NET-AMIS: FAIL $1"
    exit 1
}

now() { date +%s%3N; }

# Attend au plus $1 ms que la commande qui suit réussisse.
within() {
    local end=$(($(now) + $1))
    shift
    until "$@"; do
        [ "$(now)" -lt "$end" ] || return 1
        sleep 0.1
    done
}

says() { grep -q "^$2" "$LOGS/$1.log" 2>/dev/null; }
both_say() { says guest1 "$1" && says guest2 "$1"; }
running() { kill -0 "$1" 2>/dev/null; }
guests_gone() { ! running "$GUEST1" && ! running "$GUEST2"; }

[ $# -eq 0 ] || fail "argument inconnu : $1"
mkdir -p "$LOGS" || fail "dossier $LOGS"
# Vidés d'avance : une ligne du passage précédent ne doit pas compter.
for name in build host guest1 guest2; do
    : >"$LOGS/$name.log" || fail "journal $name"
done

bash scripts/rust.sh build -p server --examples >"$LOGS/build.log" 2>&1
code=$?
if [ "$code" -eq 75 ]; then
    echo "NET-AMIS: FAIL rien lancé : $(tail -n 1 "$LOGS/build.log")"
    exit 75
fi
[ "$code" -eq 0 ] || fail "compilation, voir $LOGS/build.log"
for name in host join; do
    [ -x "$BIN/$name.exe" ] || fail "programme absent : $BIN/$name.exe"
done

# Port 0 : le système en choisit un libre, l'hôte dit lequel.
"$BIN/host.exe" 127.0.0.1:0 "$LIFE" </dev/null >"$LOGS/host.log" 2>&1 &
HOST=$!
PIDS+=("$HOST")
within 20000 says host LISTENING || fail "l'hôte n'écoute pas, voir $LOGS/host.log"
ADDRESS="$(sed -n 's/^LISTENING //p' "$LOGS/host.log" | tr -d '\r')"

"$BIN/join.exe" "$ADDRESS" "$LIFE" </dev/null >"$LOGS/guest1.log" 2>&1 &
GUEST1=$!
PIDS+=("$GUEST1")
"$BIN/join.exe" "$ADDRESS" "$LIFE" </dev/null >"$LOGS/guest2.log" 2>&1 &
GUEST2=$!
PIDS+=("$GUEST2")
within 20000 both_say JOINED || fail "un invité n'est pas entré, voir $LOGS"
sleep "$PLAY"
[ "$(grep -c '^JOINED' "$LOGS/host.log")" -eq 2 ] ||
    fail "l'hôte n'a pas vu deux arrivées, voir $LOGS/host.log"
for pid in "${PIDS[@]}"; do
    running "$pid" || fail "un processus s'est arrêté avant l'heure, voir $LOGS"
done

kill -9 "$HOST" 2>/dev/null || fail "impossible de tuer l'hôte"
killed=$(now)
wait "$HOST" 2>/dev/null
within "$NOTICE" both_say "HOST LOST" ||
    fail "un invité n'a pas annoncé la perte de l'hôte en 15 s, voir $LOGS"
notice=$(($(now) - killed))
within 2000 guests_gone || fail "un invité ne se termine pas, voir $LOGS"

for guest in "$GUEST1:guest1" "$GUEST2:guest2"; do
    name="${guest##*:}"
    wait "${guest%%:*}" 2>/dev/null
    code=$?
    [ "$code" -eq 3 ] || fail "$name rend le code $code au lieu de 3"
    grep -Eq '^PLAYED views=[1-9][0-9]* .* invalid=0' "$LOGS/$name.log" ||
        fail "$name n'a rien reçu, ou des messages illisibles, voir $LOGS"
done
PIDS=()
echo "NET-AMIS: PASS (deux invités entrés, hôte tué, annoncé par les deux en $((notice / 1000)) s)"
