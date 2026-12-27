#!/usr/bin/env bash
# Les amis dans le jeu (spec 038, étape M4), sans fenêtre : le vrai Godot, le vrai pont, de vrais processus, en UDP
# sur 127.0.0.1. (a) Godot héberge avec `open_friends.gd` ; l'ami robot entre, marche, réapparaît une fois et part.
# (b) Godot est l'invité de `party_host` ; il voyage, part, revient, perd l'hôte, et rien ne s'écrit dans ses parties.
# (c) Personne ne répond : l'invité rend la main avec une phrase, puis rouvre sa propre partie, intacte.
# Usage : bash scripts/net-amis-godot.sh [--no-build] [--unguarded]
#   --no-build : exemples et pont déjà construits, on ne reprend pas la file Rust ; refusé si une source a changé depuis
#   --unguarded : l'invité garde son vrai livre ; le verdict doit être FAIL (la preuve sait échouer)
# À lancer d'une copie de travail : il y pose le pont qu'il compile. Dans l'arbre du jeu, il refuse.
# Rend « NET-AMIS-GODOT: PASS (...) » ou « NET-AMIS-GODOT: FAIL (...) ». Journaux : out/net-amis-godot/.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

OUT=out/net-amis-godot
BIN="${CARGO_TARGET_DIR:-target}/release"
PLUGIN=godot/addons/propagule/bin
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
BODY=godot/tools/film/especes/01.recipe
WALK=40   # secondes de marche du robot ; il réapparaît à la moitié
LIFE=200  # party_host s'arrête de lui-même après ce délai
LIMIT=140 # et chaque Godot après celui-là
# La version des espèces entre dans l'empreinte du pays : le robot et l'hôte d'essai la reçoivent du code,
# sinon ils sont refusés (`other_world`) le jour où elle monte.
SPECIES="$(sed -n 's/^pub const SPECIES_VERSION: u32 = \([0-9]*\);.*/\1/p' crates/creature_mesh/src/species.rs)"
[ -n "$SPECIES" ] || { echo "NET-AMIS-GODOT: FAIL (SPECIES_VERSION introuvable dans creature_mesh)"; exit 1; }
BUILD=1
EXTRA=()
GAME=""
OTHER=""

verdict_fail() {
    echo "NET-AMIS-GODOT: FAIL ($1)"
    exit 1
}

# Nos programmes seulement, enfants compris : le lanceur léger tient Godot.
end_one() {
    local win
    [ -n "$1" ] && kill -0 "$1" 2>/dev/null || return 0
    win="$(cat "/proc/$1/winpid" 2>/dev/null)"
    [ -n "$win" ] && taskkill //T //F //PID "$win" >/dev/null 2>&1
    kill -9 "$1" 2>/dev/null
    wait "$1" 2>/dev/null
}
cleanup() {
    end_one "$GAME"
    end_one "$OTHER"
    leger_token_release
}

within() { # au plus $1 dixièmes de seconde, tant que Godot vit
    local left=$1
    shift
    until "$@"; do
        [ "$left" -gt 0 ] && kill -0 "$GAME" 2>/dev/null || { "$@"; return; }
        left=$((left - 1))
        sleep 0.1
    done
}
says() { grep -aEq "^$2" "$OUT/$1.log" 2>/dev/null; }

# Ce que le joueur garde : tout son dossier, sauf les journaux et les caches du moteur et du jeu.
kept_files() {
    (cd "$OUT/joueur" && find . -type f ! -path '*/logs/*' ! -path '*cache*' -print0 | sort -z |
        xargs -0 -r md5sum)
}
errors() {
    grep -aE 'SCRIPT ERROR|SHADER ERROR|^ERROR:|Parse Error|panicked' "$OUT/$1.log" |
        grep -avE 'RID allocations of type|resources still in use at exit|Leaked instance|leaked at exit|were never freed|Pages in use exist at exit'
}
play() { # $1 journal, puis les arguments de la preuve
    local log=$1
    shift
    python scripts/leger-lance.py "$LIMIT" "$OUT/$log.log" "$GODOT" --headless --path godot \
        --script res://world/open_friends_proof.gd -- "$@" &
    GAME=$!
}
finish() { # $1 journal : Godot doit finir seul, avec le code 0, sans erreur, sur sa ligne
    local found code
    wait "$GAME"
    code=$?
    GAME=""
    found="$(errors "$1" | head -n 1)"
    [ -z "$found" ] || verdict_fail "erreur dans $OUT/$1.log : $found"
    says "$1" 'FRIENDS PROOF: PASS' ||
        verdict_fail "$1 : $(grep -aE '^FRIENDS PROOF|^LEGER' "$OUT/$1.log" | tail -n 1), voir $OUT/$1.log"
    # Après sa ligne, il peut encore planter ou se figer en se fermant (124 : arrêté par le lanceur).
    [ "$code" -eq 0 ] || verdict_fail "$1 : Godot rend le code $code en se fermant, voir $OUT/$1.log"
}
untouched() {
    kept_files >"$OUT/apres.txt"
    cmp -s "$OUT/avant.txt" "$OUT/apres.txt" ||
        verdict_fail "une visite a écrit : $(diff "$OUT/avant.txt" "$OUT/apres.txt" | grep '^[<>]' | head -n 1)"
}
stale() { # $1 programme, $2 sa liste de sources écrite par cargo : la première source plus récente que lui
    local source
    [ -f "$2" ] || { echo "$2 absent"; return; }
    sed '1s/^[^ ]*: //; 1!d' "$2" | tr -d '\r' | tr ' ' '\n' | tr '\\' '/' | while IFS= read -r source; do
        [ -z "$source" ] && continue
        [ -f "$source" ] && [ ! "$source" -nt "$1" ] || { echo "$source"; break; }
    done
}

for arg in "$@"; do
    case "$arg" in
        --no-build) BUILD=0 ;;
        --unguarded) EXTRA=(--unguarded) ;;
        *) verdict_fail "argument inconnu : $arg" ;;
    esac
done
[ "$(git rev-parse --absolute-git-dir)" != "$(cd "$(git rev-parse --git-common-dir)" && pwd -W 2>/dev/null || pwd)" ] ||
    verdict_fail "arbre du jeu : à lancer d'une copie de travail"
mkdir -p "$OUT" "$PLUGIN" || verdict_fail "dossier $OUT"
rm -f "$OUT"/*.log "$OUT"/*.txt
rm -rf "$OUT/joueur"
mkdir -p "$OUT/joueur"

if [ "$BUILD" = 1 ]; then
    bash scripts/rust.sh build --release -p godot_bridge -p server --lib --examples >"$OUT/build.log" 2>&1
    code=$?
    [ "$code" -ne 75 ] || { echo "NET-AMIS-GODOT: REFUSED ($(tail -n 1 "$OUT/build.log"))"; exit 75; }
    [ "$code" -eq 0 ] || verdict_fail "compilation, voir $OUT/build.log"
fi
for made in godot_bridge.dll examples/friend.exe examples/party_host.exe; do
    [ -f "$BIN/$made" ] || verdict_fail "$BIN/$made absent"
    [ "$BUILD" = 1 ] || {
        newer="$(stale "$BIN/$made" "$BIN/${made%.*}.d")"
        [ -z "$newer" ] || verdict_fail "$made est plus vieux que ses sources ($newer) : relancer sans --no-build"
    }
done
cmp -s "$BIN/godot_bridge.dll" "$PLUGIN/godot_bridge.dll" || cp "$BIN/godot_bridge.dll" "$PLUGIN/" ||
    verdict_fail "pont non copié"

. scripts/leger-token.sh
trap cleanup EXIT
trap 'exit 130' INT TERM
LEGER_VERDICT=NET-AMIS-GODOT leger_token_take "producteur net-amis-godot"
APPDATA="$(cd "$OUT/joueur" && pwd -W 2>/dev/null || pwd)"
export APPDATA
# Une copie neuve n'a jamais été lue par Godot : il dresse sa liste des classes et des ressources.
if [ ! -f godot/.godot/global_script_class_cache.cfg ]; then
    python scripts/leger-lance.py 200 "$OUT/import.log" "$GODOT" --headless --path godot --import
    [ -f godot/.godot/global_script_class_cache.cfg ] || verdict_fail "import, voir $OUT/import.log"
fi

# (a) Godot héberge.
play host --role=host
within 900 says host 'PROOF: listening on [1-9]' || verdict_fail "l'hôte n'ouvre pas, voir $OUT/host.log"
port="$(sed -n 's/^PROOF: listening on \([0-9]*\).*/\1/p' "$OUT/host.log")"
"$BIN/examples/friend.exe" "127.0.0.1:$port" --body="$BODY" --radius=3000 --far=60000 --seconds="$WALK" --species="$SPECIES" \
    </dev/null >"$OUT/friend.log" 2>&1 &
OTHER=$!
finish host
wait "$OTHER"
code=$?
OTHER=""
[ "$code" -eq 0 ] || verdict_fail "le robot rend le code $code, voir $OUT/friend.log"
says friend 'MET player=1 ' || verdict_fail "le robot n'a pas reçu le corps de l'hôte, voir $OUT/friend.log"

# (b) Godot est l'invité, dans le dossier où la partie (a) a laissé deux vies.
kept_files >"$OUT/avant.txt"
grep -q 'partie-monde.sav$' "$OUT/avant.txt" && grep -q 'partie-essai.sav.monde$' "$OUT/avant.txt" ||
    verdict_fail "aucune partie à protéger, voir $OUT/avant.txt"
"$BIN/examples/party_host.exe" 127.0.0.1:0 "$LIFE" "$SPECIES" </dev/null >"$OUT/party_host.log" 2>&1 &
OTHER=$!
GAME=$OTHER
within 200 says party_host LISTENING || verdict_fail "party_host n'écoute pas, voir $OUT/party_host.log"
address="$(sed -n 's/^LISTENING //p' "$OUT/party_host.log" | tr -d '\r')"
play guest --role=guest --address="$address" ${EXTRA[@]+"${EXTRA[@]}"}
within 1300 says guest 'PROOF: cut the host' || verdict_fail "l'invité ne va pas au bout, voir $OUT/guest.log"
end_one "$OTHER"
OTHER=""
finish guest
untouched
for guest in 2 3; do # une visite chacun, un voyage dans chacune
    [ "$(grep -c "^REAPPEARED player=$guest" "$OUT/party_host.log")" -eq 1 ] ||
        verdict_fail "le voyage du joueur $guest n'est pas une réapparition et une seule, voir $OUT/party_host.log"
done
says party_host 'STATS jumped=0 absurd=0 rejected=0' || verdict_fail "places refusées, voir $OUT/party_host.log"
says party_host 'LEFT player=2 reason=Left' || verdict_fail "le départ n'a pas été dit, voir $OUT/party_host.log"

# (c) Un second passage : à eux trois, ils dépasseraient les cinq minutes de la place sur une machine chargée.
leger_token_release
LEGER_VERDICT=NET-AMIS-GODOT leger_token_take "producteur net-amis-godot refus"
play refused --role=refused --address=127.0.0.1:9
finish refused
untouched

seen="$(sed -n 's/^PROOF: hidden \(.*\)/\1/p' "$OUT/host.log" | tr -d '\r')"
echo "NET-AMIS-GODOT: PASS (corps poussé caché $seen, une réapparition, parti ; visite : $(wc -l <"$OUT/avant.txt" | tr -d ' ') fichiers intacts, deux voyages annoncés, hôte perdu vu, partie de l'invité rouverte)"
