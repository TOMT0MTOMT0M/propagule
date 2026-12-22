# Code et assets tiers

Une ligne par emprunt, ajoutée au moment de l'emprunt. Les en-têtes de licence d'origine restent dans les fichiers repris.

| Nom | URL | Licence | Commit ou version | Fichiers repris | Où dans PROPAGULE |
|---|---|---|---|---|---|
| fast-surface-nets | https://github.com/bonsairobo/fast-surface-nets-rs | MIT OR Apache-2.0 | crate 0.2.1 (commit 2216ac27) | aucun, dépendance Cargo | `crates/creature_mesh` (extraction de surface) |
| SplitMix64 (Sebastiano Vigna) | https://prng.di.unimi.it/splitmix64.c | domaine public (CC0) | sans version | algorithme réécrit en Rust | `crates/creature_core/src/random.rs` |
| SplitMix64 (Sebastiano Vigna) | https://prng.di.unimi.it/splitmix64.c | domaine public (CC0) | sans version | algorithme réécrit en Rust | `crates/core_sim/src/rng.rs`, `crates/transport/src/udp.rs` (perte simulée) |
| SplitMix64 (Sebastiano Vigna) | https://prng.di.unimi.it/splitmix64.c | domaine public (CC0) | sans version | algorithme réécrit en Rust | `crates/eco_sim/src/rng.rs` |
| ETOPO1, relief mondial 1 minute d'arc (NOAA NCEI, Amante et Eakins 2009) | https://www.ncei.noaa.gov/access/metadata/landing-page/bin/iso?id=gov.noaa.ngdc.mgg.dem:316 | domaine public aux États-Unis (« Not subject to copyright protection within the United States »), usage libre | version « Ice Surface », extraite par https://coastwatch.pfeg.noaa.gov/erddap/griddap/etopo180 (un point sur trois) | aucun, donnée rééchantillonnée | `godot/globe/data/height.res`, `masks.res` |
| Blue Marble Next Generation, topographie, juillet 2004 (NASA Earth Observatory) | https://science.nasa.gov/earth/earth-observatory/blue-marble-next-generation/base-topography/ | images NASA, en général sans droit d'auteur aux États-Unis, crédit NASA (https://www.nasa.gov/nasa-brand-center/images-and-media/) | `world.topo.200407.3x5400x2700.jpg` | aucun, image retraitée | `godot/globe/data/color.res` |
| GodotOceanWaves (Ethan Truong) | https://github.com/2Retr0/GodotOceanWaves | MIT | commit a171446 | `wave_generator.gd`, `wave_cascade_parameters.gd`, `render_context.gd`, six noyaux de calcul (la FFT dérive d'OTFFT, Takuya Okahisa, MIT) | `godot/opening/ocean/` (houle de l'ouverture, adaptée à Godot 4.7) |
| Blue Marble, relief ombré et bathymétrie (NASA) | https://gibs.earthdata.nasa.gov (couche `BlueMarble_ShadedRelief_Bathymetry`) | imagerie NASA, libre de droits aux États-Unis sauf mention contraire, crédit « NASA EOSDIS GIBS » | téléchargée le 22/12/2026, 4096 × 2048 | image, retravaillée (terres seules, distance à la côte) | `godot/opening/data/earth.res` |
| Aerial Beach 01, Aerial Rocks 02, Coast Sand Rocks 02 (Poly Haven) | https://polyhaven.com/textures | CC0 | 1K, téléchargées le 22/12/2026 | trois textures de couleur | `godot/opening/data/sand.res`, `rock.res`, `moss.res` |
