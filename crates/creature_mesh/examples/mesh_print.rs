//! Empreinte des peaux, au bit près : à lancer avant et après un changement, sur la même machine,
//! puis à comparer.
//!
//! `cargo run --release -p creature_mesh --example mesh_print -- <fichier>`
//!
//! `… -- <fichier> niveaux` : à la place, triangles et écarts de chaque niveau de détail :
//! corps du joueur et une espèce sur quatre, cuits, motif entier. Le fichier s'écrit à mesure.
//!
//! Les corps du joueur et les vingt espèces de deux mondes, en aperçu et cuits. Une ligne par
//! corps : sens, positions, normales, poids, indices, robe, visage, pièces, os. Pas de constante dans
//! un test : deux machines peuvent donner des flottants différents (`lib.rs`).

use creature_core::{Capabilities, Recipe};
use creature_mesh::glam::Vec3;
use creature_mesh::species::{draw, Reference};
use creature_mesh::{build, dress, families, samples, Dressed, Pattern, Quality};
use std::error::Error;
use std::fmt::Write;
use std::time::{Duration, Instant};

const WORLDS: [u64; 2] = [2_312, 7_841];
const SPECIES: u32 = 20;
/// Le motif entier pour les corps du joueur, écourté pour les espèces : le même code y passe.
const FULL: usize = 3_000;
const SHORT: usize = 301;

/// FNV-1a sur 64 bits.
struct Print(u64);

impl Print {
    fn new() -> Self {
        Self(0xcbf2_9ce4_8422_2325)
    }

    fn word(&mut self, word: u32) {
        for byte in word.to_le_bytes() {
            self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x0100_0000_01b3);
        }
    }

    fn reals(values: impl IntoIterator<Item = f32>) -> u64 {
        let mut print = Self::new();
        values.into_iter().for_each(|v| print.word(v.to_bits()));
        print.0
    }

    fn text(text: &str) -> u64 {
        let mut print = Self::new();
        text.bytes().for_each(|b| print.word(u32::from(b)));
        print.0
    }

    fn points<'a>(points: impl IntoIterator<Item = &'a Vec3>) -> u64 {
        Self::reals(points.into_iter().flat_map(|p| p.to_array()))
    }
}

fn told(skin: &Dressed) -> String {
    let mesh = &skin.mesh;
    let mut weights = Print::new();
    for w in &mesh.weights {
        w.bones.iter().for_each(|b| weights.word(u32::from(*b)));
        w.weights.iter().for_each(|k| weights.word(k.to_bits()));
    }
    let mut indices = Print::new();
    mesh.indices.iter().for_each(|i| indices.word(*i));
    let coat =
        (skin.coat.iter()).flat_map(|c| [c.pattern, c.dorsal, c.thin, c.curve, c.breath, c.swell]);
    let face = (skin.eyes.iter())
        .flat_map(|e| [e.center, e.out, e.up, e.forward])
        .flat_map(|p| p.to_array())
        .chain(skin.eyes.iter().map(|e| e.radius))
        .chain(skin.mouth)
        .chain(skin.nostril);
    let mut eyes = Print::new();
    skin.eyes.iter().for_each(|e| eyes.word(e.bone as u32));
    // Le repos des os, en entier : `Debug` écrit chaque flottant sans perte.
    let rest = (mesh.skeleton.bones.iter()).map(|b| (b.parent, b.rest_global, b.rest_local));
    let bones = Print::text(&format!(
        "{:?} {:?} {:?}",
        rest.collect::<Vec<_>>(),
        mesh.skeleton,
        mesh.layout
    ));
    format!(
        "v{} t{} pos {:016x} nor {:016x} poids {:016x} ind {:016x} robe {:016x} face {:016x} \
         oeil {:016x} tete {} corne {:?} pieces {:016x} os {bones:016x}",
        mesh.positions.len(),
        mesh.triangle_count(),
        Print::points(&mesh.positions),
        Print::points(&mesh.normals),
        weights.0,
        indices.0,
        Print::reals(coat),
        Print::reals(face),
        eyes.0,
        skin.head,
        mesh.horn,
        Print::text(&format!("{:?}", mesh.parts)),
    )
}

/// Une ligne par niveau, puis le pire et le milieu de chaque niveau sur tous les corps.
fn thin_out(bodies: &[(String, Recipe, usize)], file: &str) -> Result<(), Box<dyn Error>> {
    let mut out =
        String::from("corps niveau triangles repos_mm plie_mm teinte_mm cle_mm cle_bits index\n");
    let mut all: Vec<Vec<[f32; 5]>> = Vec::new();
    let (mut spent, mut built) = (Vec::new(), Vec::new());
    let own = bodies.iter().take_while(|b| b.2 == FULL).count();
    let kept: Vec<_> = (bodies.iter().enumerate())
        .filter(|(i, _)| *i < own || (i - own) % 4 == 0)
        .map(|(_, body)| body)
        .collect();
    for (name, recipe, _) in &kept {
        let start = Instant::now();
        let mesh = build(recipe, Quality::Baked)?;
        built.push(start.elapsed());
        let skin = dress(mesh, &pattern(FULL));
        let start = Instant::now();
        let skin = skin.levelled();
        spent.push(start.elapsed());
        writeln!(out, "{name} 0 {} 0 0 0 0 0 0", skin.mesh.triangle_count())?;
        for (k, level) in skin.levels.iter().enumerate() {
            let count = level.indices.len() / 3;
            let [gap, posed, tint, reach] =
                [level.gap, level.posed, level.tint, level.reach].map(|m| m * 1_000.0);
            let rank = k + 1;
            let bits = level.reach.to_bits();
            let mut print = Print::new();
            level.indices.iter().for_each(|i| print.word(*i));
            writeln!(
                out,
                "{name} {rank} {count} {gap:.2} {posed:.2} {tint:.2} {reach:.2} {bits:08x} {:016x}",
                print.0
            )?;
            if all.len() <= k {
                all.push(Vec::new());
            }
            all[k].push([count as f32, gap, posed, tint, reach]);
        }
        std::fs::write(file, &out)?;
    }
    spent.sort_unstable();
    built.sort_unstable();
    println!(
        "LEVELS: {} corps, {:?} au milieu, {:?} au pire (maillage : {:?} au milieu)",
        kept.len(),
        spent[spent.len() / 2],
        spent[spent.len() - 1],
        built[built.len() / 2]
    );
    for (k, rows) in all.iter().enumerate() {
        let told = |column: usize| {
            let mut values: Vec<f32> = rows.iter().map(|r| r[column]).collect();
            values.sort_unstable_by(f32::total_cmp);
            format!(
                "{:.1} (pire {:.1})",
                values[values.len() / 2],
                values[values.len() - 1]
            )
        };
        println!(
            "niveau {} : {} corps, triangles {}, mm : repos {}, plié {}, teinte {}, clé {}",
            k + 1,
            rows.len(),
            told(0),
            told(1),
            told(2),
            told(3),
            told(4)
        );
    }
    Ok(())
}

fn pattern(steps: usize) -> Pattern {
    Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.7,
        steps,
        seed: 9,
    }
}

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let (file, levels) = match args.as_slice() {
        [file] => (file, false),
        [file, mode] if mode == "niveaux" => (file, true),
        _ => return Err("usage: mesh_print <file> [niveaux]".into()),
    };
    let mut bodies: Vec<(String, Recipe, usize)> = Vec::new();
    let own = families::all()?.into_iter().chain(samples::all()?);
    for (i, recipe) in own.enumerate() {
        bodies.push((format!("corps-{i}"), recipe, FULL));
    }
    let player = Reference::of(&families::fan_wing()?);
    for world in WORLDS {
        for s in draw(world, SPECIES, &player) {
            bodies.push((format!("{world}-{:02}", s.number), s.recipe, SHORT));
        }
    }
    if levels {
        return thin_out(&bodies, file);
    }
    let (mut out, mut spent) = (String::new(), [Duration::ZERO; 3]);
    for (name, recipe, steps) in &bodies {
        let start = Instant::now();
        let senses = Capabilities::of(recipe).senses;
        spent[0] += start.elapsed();
        writeln!(out, "{name} sens {senses:?}")?;
        for quality in [Quality::Preview, Quality::Baked] {
            let start = Instant::now();
            let mesh = build(recipe, quality)?;
            spent[1] += start.elapsed();
            let start = Instant::now();
            let skin = dress(mesh, &pattern(*steps));
            spent[2] += start.elapsed();
            writeln!(out, "{name} {quality:?} {}", told(&skin))?;
        }
    }
    std::fs::write(file, &out)?;
    println!(
        "MESH_PRINT: {} corps, empreinte {:016x} (sens {:?}, maillages {:?}, robes {:?})",
        bodies.len(),
        Print::text(&out),
        spent[0],
        spent[1],
        spent[2]
    );
    Ok(())
}
