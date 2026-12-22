# Code et assets tiers

Une ligne par emprunt, ajoutée au moment de l'emprunt. Les en-têtes de licence d'origine restent dans les fichiers repris.

| Nom | URL | Licence | Commit ou version | Fichiers repris | Où dans PROPAGULE |
|---|---|---|---|---|---|
| fast-surface-nets | https://github.com/bonsairobo/fast-surface-nets-rs | MIT OR Apache-2.0 | crate 0.2.1 (commit 2216ac27) | aucun, dépendance Cargo | `crates/creature_mesh` (extraction de surface) |
| SplitMix64 (Sebastiano Vigna) | https://prng.di.unimi.it/splitmix64.c | domaine public (CC0) | sans version | algorithme réécrit en Rust | `crates/creature_core/src/random.rs` |
| SplitMix64 (Sebastiano Vigna) | https://prng.di.unimi.it/splitmix64.c | domaine public (CC0) | sans version | algorithme réécrit en Rust | `crates/core_sim/src/rng.rs`, `crates/transport/src/udp.rs` (perte simulée) |
| SplitMix64 (Sebastiano Vigna) | https://prng.di.unimi.it/splitmix64.c | domaine public (CC0) | sans version | algorithme réécrit en Rust | `crates/eco_sim/src/rng.rs` |
