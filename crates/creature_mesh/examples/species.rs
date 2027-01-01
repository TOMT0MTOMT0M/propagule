//! Les vingt espèces d'un monde, face au joueur de référence (l'éventail).
//!
//! `cargo run --release -p creature_mesh --example species -- <graine> <dossier>` : le dossier
//! `species.json` + recettes que lit le banc Godot. Un troisième argument, `obj`, y ajoute les
//! corps en OBJ, voiles comprises (groupe `veil`).
//! `… -- adaptation <graine> <dossier>` : même contrat, trois espèces dans quatre milieux.
//! `… -- joueurs <graine> <dossier>` : face à chacun des quatre premiers corps, un sous-dossier et
//! une espèce de chaque niveau.
//! `… -- monde <graines> [espèces]` : retirage, espèces manquantes, distances et menace sur autant de mondes.
//! `… -- chasseurs <dossier>` : les trois chasseurs de la rive pour huit graines, en OBJ.
//! `… -- bati <nom> <graine> <dossier> [obj]` : même contrat, une bête de ce bâti, même fermé au tirage.
//! `… -- milieux <graines>` : le même plan dans chaque milieu, en moyenne.

use creature_core::{encode, Capabilities, Recipe, SplitMix64};
use creature_mesh::fauna::{hide, hunter_drawn, stands_tall, HunterKind, Presence, Silhouette};
use creature_mesh::robe::Robe;
use creature_mesh::species::{
    draw, gap, menace, species, species_of, Climate, Habitat, Reference, Species, LEAST_GAP, TRIES,
};
use creature_mesh::{build, dress, families, veil, Pattern, Quality};
use std::error::Error;
use std::f32::consts::PI;
use std::fmt::Write;
use std::path::Path;

const COUNT: u32 = 20;

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let player = families::fan_wing()?;
    let own = Reference::of(&player);
    match args[..] {
        ["monde", worlds] => survey(worlds.parse()?, COUNT, &own),
        ["monde", worlds, count] => survey(worlds.parse()?, count.parse()?, &own),
        ["chasseurs", folder] => hunters(Path::new(folder))?,
        ["milieux", seeds] => habitats(seeds.parse()?, &own),
        ["joueurs", seed, folder] => {
            let seed = seed.parse()?;
            for (name, body) in ["fan_wing", "beads", "slab", "stilts"].iter().zip([
                families::fan_wing()?,
                families::beads()?,
                families::slab()?,
                families::stilts()?,
            ]) {
                let all = draw(seed, COUNT, &Reference::of(&body));
                let first = |level: i32| all.iter().find(|s| s.level == level && s.veils == 0);
                let three: Vec<Species> = (-1..=1).filter_map(first).cloned().collect();
                deliver(seed, &three, &body, &Path::new(folder).join(name), true)?;
            }
        }
        ["bati", breed, seed, folder, ref rest @ ..] => {
            let seed: u64 = seed.parse()?;
            let made = (seed..seed + u64::from(TRIES)).find_map(|seed| {
                let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
                species_of(breed, seed, None, climate, 0, &own)
            });
            let mut made = made.ok_or_else(|| format!("aucun corps pour le bâti « {breed} »"))?;
            made.number = 1;
            let (folder, obj) = (Path::new(folder), rest.contains(&"obj"));
            deliver(seed, &[made], &player, folder, obj)?;
        }
        ["adaptation", seed, folder, ref rest @ ..] => {
            let seed = seed.parse()?;
            let all = adaptation(seed, &own);
            deliver(
                seed,
                &all,
                &player,
                Path::new(folder),
                rest.contains(&"obj"),
            )?;
        }
        [seed, folder, ref rest @ ..] => {
            let seed = seed.parse()?;
            let all = draw(seed, COUNT, &own);
            deliver(
                seed,
                &all,
                &player,
                Path::new(folder),
                rest.contains(&"obj"),
            )?;
        }
        _ => return Err("species <graine> <dossier> [obj]".into()),
    }
    Ok(())
}

/// Les pointes que `core_sim::shore` demande face au joueur de référence, en mm/s.
const SPRINTS: [(u64, u64); 3] = [(10_000, 13_000), (6_000, 8_500), (8_000, 11_000)];

fn hunters(folder: &Path) -> Result<(), Box<dyn Error>> {
    std::fs::create_dir_all(folder)?;
    let mut all = String::new();
    for seed in [7_341, 1_913, 2_312, 7_841, 5, 42, 101, 977] {
        for (kind, (min, max)) in HunterKind::ALL.into_iter().zip(SPRINTS) {
            let (body, tries) = hunter_drawn(kind, seed, min, max);
            let c = Capabilities::of(&body);
            let file = format!("{seed}-{}.obj", kind as u8);
            write_obj(&folder.join(&file), &body)?;
            let comma = if all.is_empty() { "" } else { ",\n" };
            let (base, accent) = (hide(seed).base, hide(seed).accent);
            write!(
                all,
                "{comma}{{\"file\":\"{file}\",\"seed\":{seed},\"kind\":\"{kind:?}\",\"mass_g\":{},\"sprint\":{},\"tries\":{tries},\"base\":{base:?},\"accent\":{accent:?}}}",
                c.mass_g, c.ground.sprint_mm_s,
            )?;
        }
    }
    std::fs::write(folder.join("hunters.json"), format!("[{all}]"))?;
    Ok(())
}

const SAMPLE: [Habitat; 4] = [
    Habitat::Taiga,
    Habitat::Desert,
    Habitat::Rainforest,
    Habitat::Amphibious,
];

/// La graine dans ce milieu, avec le climat provisoire que la graine y tire.
fn at_home(seed: u64, habitat: Habitat, level: i32, player: &Reference) -> Option<Species> {
    let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
    species(seed, climate, level, player)
}

/// Trois graines de niveau 0 dont les troncs diffèrent, chacune dans quatre milieux.
fn adaptation(seed: u64, player: &Reference) -> Vec<Species> {
    let mut all: Vec<Species> = Vec::new();
    for seed in seed.. {
        let kin = SAMPLE.map(|h| at_home(seed, h, 0, player));
        let kin: Vec<Species> = kin.into_iter().flatten().collect();
        let new = |s: &Species| all.iter().all(|o| o.trunk != s.trunk && o.front != s.front);
        if kin.len() == SAMPLE.len() && kin[0].veils == 0 && new(&kin[0]) {
            all.extend(kin);
        }
        if all.len() == 3 * SAMPLE.len() {
            break;
        }
    }
    for (i, s) in all.iter_mut().enumerate() {
        s.number = i as u32 + 1;
    }
    all
}

fn deliver(
    seed: u64,
    all: &[Species],
    player: &Recipe,
    folder: &Path,
    obj: bool,
) -> Result<(), Box<dyn Error>> {
    std::fs::create_dir_all(folder)?;
    std::fs::write(folder.join("player.recipe"), encode(player))?;
    if obj {
        write_obj(&folder.join("player.obj"), player)?;
    }
    let own = Presence::of(player);
    let mut json = format!(
        "{{\n  \"world_seed\": {seed},\n  \"player\": {{\"recipe\": \"player.recipe\", {}, \"menace\": {}}},\n  \"species\": [\n",
        measures(player),
        menace(player)
    );
    for (i, s) in all.iter().enumerate() {
        std::fs::write(
            folder.join(format!("{:02}.recipe", s.number)),
            encode(&s.recipe),
        )?;
        if obj {
            write_obj(&folder.join(format!("{:02}.obj", s.number)), &s.recipe)?;
        }
        let comma = if i + 1 < all.len() { "," } else { "" };
        writeln!(json, "    {}{comma}", entry(s, &own)?)?;
        let near = all.iter().filter(|o| o.number != s.number);
        let near = near.map(|o| (gap(s, o), o.number)).min().unwrap_or((0, 0));
        let facts: Vec<String> = (s.facts.iter())
            .map(|f| format!("{} {}", f.key, f.value))
            .collect();
        println!(
            "{:>2} {:>2} {:<16} {:>4.1} kg, menace {:>5}, {:<8} {:<6} {:<6} {:<6} {:>2} pattes, queue {:<5}, voiles {}, {:<7} {:<5} {:?}, {} retirages, proche {} à {} ; {}",
            s.number,
            s.level,
            s.climate.habitat.name(),
            s.mass_g as f32 / 1_000.0,
            s.menace,
            s.stature.name(),
            s.quirk.name(),
            s.trunk.name(),
            s.front.name(),
            s.legs,
            s.tail.name(),
            s.veils,
            s.cover.name(),
            s.hide.motif.name(),
            s.hide.base,
            s.tries,
            near.1,
            near.0,
            facts.join(", ")
        );
    }
    json.push_str("  ]\n}\n");
    std::fs::write(folder.join("species.json"), json)?;
    Ok(())
}

fn write_obj(path: &Path, recipe: &Recipe) -> Result<(), Box<dyn Error>> {
    let mesh = build(recipe, Quality::Baked)?;
    let sheet = veil::sheet(recipe, &mesh.skeleton);
    let mut obj = String::new();
    for p in mesh.positions.iter().chain(&sheet.positions) {
        writeln!(obj, "v {} {} {}", p.x, p.y, p.z)?;
    }
    let shift = mesh.positions.len() as u32 + 1;
    for (group, indices, first) in [("skin", &mesh.indices, 1), ("veil", &sheet.indices, shift)] {
        writeln!(obj, "g {group}")?;
        for t in indices.as_chunks::<3>().0 {
            let [a, b, c] = t.map(|i| i + first);
            writeln!(obj, "f {a} {b} {c}")?;
        }
    }
    // Les yeux, en boules : sans eux, une planche ne dit pas où est la tête.
    let bare = Pattern {
        feed: 0.035,
        kill: 0.062,
        axis: 1.0,
        steps: 0,
        seed: 1,
    };
    let mut first = shift + sheet.positions.len() as u32;
    writeln!(obj, "g eye")?;
    for eye in dress(mesh, &bare).eyes {
        for i in 0..=8 {
            for j in 0..12 {
                let (a, b) = (i as f32 * PI / 8.0, j as f32 * PI / 6.0);
                let way = [a.sin() * b.cos(), a.cos(), a.sin() * b.sin()];
                let c = eye.center.to_array();
                let [x, y, z] = std::array::from_fn(|k| c[k] + way[k] * eye.radius);
                writeln!(obj, "v {x} {y} {z}")?;
            }
        }
        for i in 0..8 {
            for j in 0..12 {
                let at = |i: u32, j: u32| first + i * 12 + j % 12;
                let (a, b, c, d) = (at(i, j), at(i, j + 1), at(i + 1, j), at(i + 1, j + 1));
                writeln!(obj, "f {a} {b} {c}\nf {b} {d} {c}")?;
            }
        }
        first += 9 * 12;
    }
    std::fs::write(path, obj)?;
    Ok(())
}

fn measures(recipe: &Recipe) -> String {
    let (mass, s) = (Capabilities::of(recipe).mass_g, Silhouette::of(recipe));
    format!(
        "\"mass_g\": {mass}, \"length_mm\": {}, \"width_mm\": {}, \"height_mm\": {}",
        s.length, s.width, s.height
    )
}

fn entry(s: &Species, player: &Presence) -> Result<String, std::fmt::Error> {
    let c = &s.climate;
    let mut out = format!(
        "{{\"number\": {}, \"seed\": {}, \"tries\": {}, \"level\": {}, \"habitat\": \"{}\", \"fat\": {}, \"fur\": {}, \"limbs\": {}, \"recipe\": \"{:02}.recipe\", {}, ",
        s.number, s.seed, s.tries, s.level, c.habitat.name(), c.fat, c.fur, c.limbs, s.number, measures(&s.recipe)
    );
    write!(
        out,
        "\"stature\": \"{}\", \"breed\": \"{}\", \"quirk\": \"{}\", \"trunk\": \"{}\", \"front\": \"{}\", \"legs\": {}, \"tail\": \"{}\", \"veils\": {}, \"cover\": \"{}\", \"stands_tall\": {}, ",
        s.stature.name(), s.breed, s.quirk.name(), s.trunk.name(), s.front.name(), s.legs, s.tail.name(), s.veils, s.cover.name(), stands_tall(s.breed)
    )?;
    // Taille qu'on voit, en % du joueur.
    write!(
        out,
        "\"height_pc\": {}, \"bulk_pc\": {}, ",
        s.presence.height_mm * 100 / player.height_mm,
        s.presence.bulk_cm2 * 100 / player.bulk_cm2
    )?;
    let (h, g) = (&s.hide, &s.grain);
    write!(
        out,
        "\"hide\": {{\"base\": {:?}, \"accent\": {:?}, \"belly\": {:?}, \"motif\": \"{}\", \"feed_ppm\": {}, \"kill_ppm\": {}, \"axis_pm\": {}, \"seed\": {}, \"relief_pm\": {}, \"down\": {}, \"grain_pm\": {}, \"depth_pm\": {}, \"gloss_pm\": {}, \"density_pm\": {}, ",
        h.base, h.accent, s.belly, h.motif.name(), h.feed_ppm, h.kill_ppm, h.axis_pm, h.seed, h.relief_pm, h.down,
        g.grain_pm, g.depth_pm, g.gloss_pm, g.density_pm
    )?;
    let r = Robe::of(s);
    let vivid = r.throat.map_or(0, |_| 1 + u32::from(h.down));
    write!(
        out,
        "\"marks\": {}, \"back_pm\": {}, \"throat\": {:?}, \"vivid\": {vivid}, \"iris\": {:?}, \"iris_pm\": {}, \"pupil_wide_pm\": {}, \"pupil_high_pm\": {}}}, ",
        r.marks.code(), r.back_pm, r.throat.unwrap_or(h.base), r.eye.iris, r.eye.iris_pm, r.eye.pupil_pm[0], r.eye.pupil_pm[1]
    )?;
    let facts: Vec<String> = (s.facts.iter())
        .map(|f| {
            format!(
                "{{\"key\": \"{}\", \"value\": {}, \"sign\": {}}}",
                f.key, f.value, f.sign
            )
        })
        .collect();
    write!(
        out,
        "\"menace\": {}, \"facts\": [{}]}}",
        s.menace,
        facts.join(", ")
    )?;
    Ok(out)
}

/// Le calcul de chaque graine, sur tous les cœurs, dans l'ordre des graines.
fn spread<T: Send>(seeds: u64, work: impl Fn(u64) -> T + Sync) -> Vec<T> {
    let threads = std::thread::available_parallelism()
        .map_or(4, |n| n.get() as u64 / 2)
        .max(1);
    let mut all: Vec<(u64, T)> = std::thread::scope(|scope| {
        let work = &work;
        let run = |t: u64| {
            scope.spawn(move || {
                let mine = (t..seeds).step_by(threads as usize);
                mine.map(|seed| (seed, work(seed))).collect::<Vec<_>>()
            })
        };
        let running: Vec<_> = (0..threads).map(run).collect();
        let done = running.into_iter().map(|r| r.join().expect("no panic"));
        done.flatten().collect()
    });
    all.sort_by_key(|(seed, _)| *seed);
    all.into_iter().map(|(_, made)| made).collect()
}

fn survey(worlds: u64, count: u32, player: &Reference) {
    let all = spread(worlds, |world| draw(world, count, player));
    let (mut tries, mut most, mut least) = (0, 0, u32::MAX);
    let missing: usize = all.iter().map(|f| count as usize - f.len()).sum();
    let (mut menaces, mut twins, mut same) = ([(u64::MAX, 0); 3], 0, 0);
    for (w, fauna) in all.iter().enumerate() {
        for (i, s) in fauna.iter().enumerate() {
            tries += s.tries;
            most = most.max(s.tries);
            let (low, high) = &mut menaces[(s.level + 1) as usize];
            (*low, *high) = ((*low).min(s.menace), (*high).max(s.menace));
            let near = fauna[..i].iter().map(|o| gap(s, o)).min();
            least = least.min(near.unwrap_or(u32::MAX));
            // Le monde de la graine suivante.
            let next = &all[(w + 1) % all.len()];
            twins += u32::from(next.iter().any(|o| gap(s, o) < LEAST_GAP));
            same += u32::from(next.iter().any(|o| gap(s, o) < LEAST_GAP && s.same_plan(o)));
        }
    }
    let drawn = worlds * u64::from(count);
    println!(
        "{drawn} espèces : {:.2} retirages chacune, {most} au plus, {missing} manquantes, distance minimale {least}, menace par niveau {menaces:?}, joueur {}",
        f64::from(tries) / drawn as f64,
        player.menace
    );
    let pairs = || (0..all.len()).map(|w| (&all[w], &all[(w + 1) % all.len()]));
    let close =
        pairs().flat_map(|(a, b)| a.iter().flat_map(move |s| b.iter().map(move |o| gap(s, o))));
    let close = close.filter(|g| *g < LEAST_GAP).count();
    let placed = pairs()
        .flat_map(|(a, b)| a.iter().zip(b))
        .filter(|(s, o)| s.same_plan(o))
        .count();
    println!("monde voisin : {twins} espèces y ont une proche, {same} une proche de même plan ; {close} paires proches sur {} ; {placed} fois le même plan au même numéro", drawn * u64::from(count));
}

fn habitats(seeds: u64, player: &Reference) {
    let all = Habitat::LAND.into_iter().chain([Habitat::Amphibious]);
    let all: Vec<Habitat> = all.collect();
    let made = spread(seeds, |seed| {
        let level = (seed % 3) as i32 - 1;
        let kin = all.iter().map(|h| at_home(seed, *h, level, player));
        kin.collect::<Vec<_>>()
    });
    let whole: Vec<_> = made
        .iter()
        .filter(|kin| kin.iter().all(Option::is_some))
        .collect();
    println!(
        "{} graines sur {seeds} tiennent dans les 13 milieux",
        whole.len()
    );
    for (k, habitat) in all.iter().enumerate() {
        let missing = made.iter().filter(|kin| kin[k].is_none()).count();
        let kin: Vec<&Species> = whole.iter().filter_map(|kin| kin[k].as_ref()).collect();
        let mean = |of: &dyn Fn(&Species) -> u64| {
            kin.iter().map(|s| of(s)).sum::<u64>() / kin.len().max(1) as u64
        };
        println!(
            "{:<16} {missing:>3} refus, {:>5} g, tronc {:>5} cm³, extrémités {:>4} pm, nage {:>4} mm/s, pointe {:>5}",
            habitat.name(),
            mean(&|s| s.mass_g),
            mean(&|s| s.trunk_mm3() / 1_000),
            mean(&|s| s.reach_pm()),
            mean(&|s| Capabilities::of(&s.recipe).swim.surface_mm_s),
            mean(&|s| Capabilities::of(&s.recipe).ground.sprint_mm_s),
        );
    }
}
