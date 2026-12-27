#!/usr/bin/env bash
# L'ami robot de la spec 038 (étape M4), sans fenêtre : un hôte et un robot dans deux processus, en
# UDP sur 127.0.0.1. Le robot entre, donne son corps, marche en rond, réapparaît une fois au loin et
# part ; l'hôte a tout vu, sans une place refusée.
# Rend « NET-AMI-ROBOT: PASS (...) » ou « NET-AMI-ROBOT: FAIL <raison> ». Journaux : out/net-ami-robot/.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

LOGS=out/net-ami-robot
BIN="${CARGO_TARGET_DIR:-target}/debug/examples"
BODY=godot/tools/film/especes/01.recipe
WALK=4  # secondes de marche du robot
LIFE=60 # l'hôte s'arrête de lui-même après ce délai, quoi qu'il arrive
HOST=""
FRIEND=""

cleanup() {
    local pid
    for pid in $HOST $FRIEND; do
        # -9 : un programme Windows ne reçoit pas les autres signaux.
        kill -9 "$pid"
        wait "$pid"
    done 2>/dev/null
}
trap cleanup EXIT
trap 'exit 130' INT TERM

fail() {
    echo "NET-AMI-ROBOT: FAIL $1"
    exit 1
}

# Attend au plus $1 dixièmes de seconde que la commande qui suit réussisse.
within() {
    local left=$1
    shift
    until "$@"; do
        [ "$left" -gt 0 ] || return 1
        left=$((left - 1))
        sleep 0.1
    done
}

says() { grep -Eq "^$2" "$LOGS/$1.log"; }
gone() { ! kill -0 "$FRIEND" 2>/dev/null; }

[ $# -eq 0 ] || fail "argument inconnu : $1"
mkdir -p "$LOGS" || fail "dossier $LOGS"
for name in build host friend; do
    : >"$LOGS/$name.log" || fail "journal $name"
done

bash scripts/rust.sh build -p server --examples >"$LOGS/build.log" 2>&1
code=$?
if [ "$code" -eq 75 ]; then
    echo "NET-AMI-ROBOT: FAIL rien lancé : $(tail -n 1 "$LOGS/build.log")"
    exit 75
fi
[ "$code" -eq 0 ] || fail "compilation, voir $LOGS/build.log"

"$BIN/party_host.exe" 127.0.0.1:0 "$LIFE" </dev/null >"$LOGS/host.log" 2>&1 &
HOST=$!
within 200 says host LISTENING || fail "l'hôte n'écoute pas, voir $LOGS/host.log"
ADDRESS="$(sed -n 's/^LISTENING //p' "$LOGS/host.log" | tr -d '\r')"

"$BIN/friend.exe" "$ADDRESS" --body="$BODY" --seconds="$WALK" </dev/null >"$LOGS/friend.log" 2>&1 &
FRIEND=$!
within $((WALK * 10 + 200)) gone || fail "le robot ne se termine pas, voir $LOGS"
wait "$FRIEND" 2>/dev/null
code=$?
FRIEND=""
[ "$code" -eq 0 ] || fail "le robot rend le code $code, voir $LOGS/friend.log"
says friend 'MET player=1 ' || fail "le robot n'a pas reçu le corps de l'hôte, voir $LOGS/friend.log"

# Le départ peut se perdre : l'hôte l'apprend alors au bout de dix secondes, et ce n'est pas « Left ».
within 150 says host 'LEFT ' || fail "l'hôte n'a pas vu le départ, voir $LOGS/host.log"
says host 'LEFT player=2 reason=Left' || fail "le départ a été pris pour un silence"
bytes=$(wc -c <"$BODY" | tr -d ' ')
says host "BODY player=2 bytes=$bytes\$" || says host "BODY player=2 bytes=$bytes"$'\r' ||
    fail "l'hôte n'a pas reçu le corps du robot, voir $LOGS/host.log"
[ "$(grep -c '^REAPPEARED player=2' "$LOGS/host.log")" -eq 1 ] ||
    fail "l'hôte n'a pas vu une réapparition et une seule, voir $LOGS/host.log"
says host 'STATS jumped=0 absurd=0 rejected=0' || fail "places ou messages refusés, voir $LOGS/host.log"
says host 'WALKED player=2 places=[0-9]{2,} frames=[0-9]{2,} leaps=1 ' ||
    fail "marche mal suivie, voir $LOGS/host.log"
number() { sed -n "s/^$2.* $3=\([0-9]*\).*/\1/p" "$LOGS/$1.log" | head -n 1; }
places=$(number host 'WALKED player=2' places)
fastest=$(number host 'WALKED player=2' fastest_mm_s)
gap=$(number host 'WALKED player=2' longest_gap_ms)
slots=$(number host 'WALKED player=2' slots)
sendable=$(sed -n 's/^LEFT slots=\([0-9]*\).*/\1/p' "$LOGS/friend.log")
for value in "$places" "$fastest" "$gap" "$slots" "$sendable"; do
    [ -n "$value" ] || fail "mesure absente, voir $LOGS"
done
# Vitesse montrée : 1 500 mm/s de marche, 150 de rattrapage d'horloge (10 %), jusqu'à 283 d'arrondi
# au millimètre sur 5 ms, soit 2 000. Après un trou de places de G ms, l'ami rattrape au plus
# 1,5 x G mm en 250 ms : 6 x G mm/s de plus. Le trou compte les images lentes des deux programmes
# (slowest_frame_ms) ; un bond d'une image, lui, donnerait dix fois plus que ce plafond.
ceiling=$((2000 + 6 * gap))
[ "$fastest" -le "$ceiling" ] ||
    fail "l'ami bondit : $fastest mm/s montrés, plafond $ceiling pour un trou de $gap ms, voir $LOGS/host.log"
# Places : la moitié de ce que le plus lent des deux programmes a pu envoyer ou lire (80 en 4 s).
[ "$slots" -le "$sendable" ] || slots=$sendable
[ $((places * 2)) -ge "$slots" ] ||
    fail "$places places reçues pour $slots possibles, voir $LOGS"
walked="$(sed -n 's/^WALKED player=2 //p' "$LOGS/host.log" | tr -d '\r')"
echo "NET-AMI-ROBOT: PASS (entré, corps de $bytes octets, une réapparition, parti ; $walked)"
