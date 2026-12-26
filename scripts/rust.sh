#!/usr/bin/env bash
# `cargo` sous le jeton des passages Rust : `bash scripts/rust.sh test -p creature_core`, `… clippy --workspace`.
# Attend une des trois places de la machine, puis lance cargo dans le dossier courant. Rend le code de cargo.
# Ce qui ne compile rien (fmt, metadata, tree, version) passe sans attendre. Détail : scripts/rust-token.sh.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/rust-token.sh"
case "${1:-}" in
  fmt | metadata | tree | --version | -V | "") command cargo "$@"; exit $? ;;
esac
rust_token_take "${RUST_WHO:-$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")} : cargo $*"
cargo "$@"
