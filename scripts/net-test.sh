#!/usr/bin/env bash
# Test réseau : solo par canal mémoire, UDP local avec latence et perte simulées,
# 12 robots, entrées hostiles, puis mesure de charge en release.
# Affiche `NET: PASS` et sort en 0 seulement si tout est passé.
# NET_SECONDS : durée de chaque mesure de charge (3 s par défaut).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

fail() {
    echo "NET: FAIL ($1)"
    exit 1
}

log=$(mktemp) || fail "mktemp"
trap 'rm -f "$log"' EXIT

cargo test -p core_sim -p protocol -p transport -p server 2>&1 | tee "$log" ||
    fail "tests"

# Un test renommé, ignoré ou filtré ne doit pas passer pour un succès.
for name in \
    same_seed_same_hash_after_10_000_steps \
    solo_memory_client_sees_the_server_state \
    udp_two_clients_converge_with_150ms_and_2_percent_loss \
    udp_twelve_bots_stay_in_sync_within_budget \
    hostile_packets_never_crash_the_server; do
    grep -q "^test $name \.\.\. ok" "$log" || fail "$name did not run"
done

cargo run --quiet --release -p server --example load_bots -- "${NET_SECONDS:-3}" ||
    fail "load"

echo "NET: PASS"
