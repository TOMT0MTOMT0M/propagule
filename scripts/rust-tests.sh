#!/usr/bin/env bash
# Tous les tests Rust du dépôt, une seule fois chacun, plusieurs programmes de test de front.
# `cargo test` les joue l'un après l'autre alors que quelques longs tests font presque toute
# la durée. Ici : une compilation, puis les programmes par RUST_TESTS_JOBS (4), chacun avec
# RUST_TEST_THREADS (4) fils, donc seize fils au plus. Ceux du réseau (server, transport :
# délais réels) passent ensuite, seuls ; les exemples de la documentation en dernier.
# Rend « RUST-TESTS: PASS (n tests, n programmes, n s) » ou « RUST-TESTS: FAIL ».
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
# Tom joue (out/studio/TOM-JOUE dans l'arbre principal) : rien ne part, même sans affichage (26/12/2026).
if [ -e "$(cd "$(git rev-parse --git-common-dir)/.." && pwd)/out/studio/TOM-JOUE" ]; then
  echo "RUST-TESTS: REFUSED (Tom joue, rien lancé)"; exit 75
fi
DIR="$(mktemp -d)"
trap 'rm -rf "$DIR"' EXIT
export DIR RUST_TEST_THREADS="${RUST_TEST_THREADS:-4}"
# Une place Rust pour toute la suite, programmes de test compris (seize fils sans aucun cargo).
. scripts/rust-token.sh
trap 'rust_token_release; rm -rf "$DIR"' EXIT
RUST_VERDICT=RUST-TESTS rust_token_take "$(basename "$PWD") : rust-tests.sh"
begin=$SECONDS

cargo test --workspace --no-run --message-format=json >"$DIR/build.json" 2>"$DIR/build.err" ||
  { cat "$DIR/build.err"; echo "RUST-TESTS: FAIL (compilation)"; exit 1; }
# Une ligne par programme : dossier de la crate (cargo y lance ses tests), tabulation, programme.
grep '"reason":"compiler-artifact"' "$DIR/build.json" | grep '"test":true' | tr -d '\r' |
  sed -n 's/.*"manifest_path":"\([^"]*[^"\\/]\)[\\/]*Cargo\.toml".*"executable":"\([^"]*\)".*/\1\t\2/p' |
  sed 's#\\\\#/#g' >"$DIR/all"
[ -s "$DIR/all" ] || { echo "RUST-TESTS: FAIL (aucun programme de test trouvé)"; exit 1; }
built=$((SECONDS - begin))

run_one() {
  local folder="${1%%$'\t'*}" program="${1#*$'\t'}" name start=$SECONDS code
  name="$(basename "$folder")/$(basename "$program" .exe)"
  (cd "$folder" && "$program") >"$DIR/${name//\//-}.log" 2>&1
  code=$?
  echo "$name : code $code, $((SECONDS - start)) s"
  [ "$code" -eq 0 ] || { cat "$DIR/${name//\//-}.log"; echo "$name" >>"$DIR/failed"; }
}
export -f run_one
grep -Ev '/crates/(server|transport)'$'\t' "$DIR/all" | tr '\n' '\0' |
  xargs -0 -P "${RUST_TESTS_JOBS:-4}" -I{} bash -c 'run_one "$1"' _ {}
grep -E '/crates/(server|transport)'$'\t' "$DIR/all" | tr '\n' '\0' |
  xargs -0 -P 1 -I{} bash -c 'run_one "$1"' _ {}
cargo test --workspace --doc -q >"$DIR/doc.txt" 2>&1 || { cat "$DIR/doc.txt"; echo doc >>"$DIR/failed"; }

[ ! -s "$DIR/failed" ] || { echo "RUST-TESTS: FAIL ($(tr '\n' ' ' <"$DIR/failed"))"; exit 1; }
# Chaque programme trouvé doit avoir rendu son verdict.
ran="$(cat "$DIR"/*.log | grep -c '^test result: ok')"
[ "$ran" -eq "$(wc -l <"$DIR/all")" ] || { echo "RUST-TESTS: FAIL ($ran verdicts pour $(wc -l <"$DIR/all") programmes)"; exit 1; }
# Un test renommé, ignoré ou filtré ne doit pas passer pour un succès.
for name in \
  same_seed_same_hash_after_10_000_steps \
  solo_memory_client_sees_the_server_state \
  udp_two_clients_converge_with_150ms_and_2_percent_loss \
  udp_twelve_bots_stay_in_sync_within_budget \
  hostile_packets_never_crash_the_server; do
  # Pas de « cat | grep -q » : grep ferme le tuyau dès qu'il a trouvé, et pipefail en fait un échec.
  grep -hq "^test .*$name \.\.\. ok" "$DIR"/*.log || { echo "RUST-TESTS: FAIL ($name n'a pas tourné)"; exit 1; }
done
echo "RUST-TESTS: PASS ($(cat "$DIR"/*.log | grep -c '^test .* \.\.\. ok') tests, $ran programmes, $((SECONDS - begin)) s dont $built de compilation)"
