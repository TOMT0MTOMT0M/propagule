//! Les trois petits d'une portée se distinguent-ils ? Une étude, aucune règle de jeu.
//!
//! `cargo run --release -p creature_mesh --example litter_board -- <dossier> [obj]` : le tableau à
//! l'écran, `litters.tsv` (une ligne par portée), puis `species.json` et les recettes que lit
//! `godot/locomotion/litter_shot.tscn`. Avec `obj`, chaque corps de la planche y est aussi en OBJ,
//! voiles et yeux compris, pour un rendu sans fenêtre.
//!
//! `… -- <dossier> lignees` : à la place, vingt-quatre lignées de dix générations par joueur, au hasard
//! puis toujours le plus petit, et le temps d'une portée. Le tableau va dans `lineages.md`.

#[path = "../tests/lineage/mod.rs"]
mod lineage;

use creature_core::{encode, Capabilities, Recipe, RecipeError, SplitMix64};
use creature_mesh::brood::{
    bounds, hatch, litter, proportions, seen, side_mm, silhouette, Change, Feature, Habits,
    Hatchling, Measure, Refusal, Rules, Trait, GAIN_PM, LEAST_GAIN_PM, LITTER, TRAITS,
};
use creature_mesh::fauna::Silhouette;
use creature_mesh::shape::shaped;
use creature_mesh::{build, dress, veil, Flesh, Pattern, Quality, Shape, Size};
use lineage::FAMILIES;
use std::error::Error;
use std::f32::consts::{PI, TAU};
use std::fmt::Write;
use std::path::Path;
use std::time::Instant;

const SEEDS: u64 = 6;
/// Les deux portées de la planche.
const SHOWN: [u64; 2] = [1, 2];

/// Petite et sèche, héritière, grande et ronde : des corps que la Trame rend.
fn mothers(family: usize) -> Result<[(&'static str, Recipe); 3], RecipeError> {
    let heir = lineage::heirs().swap_remove(family);
    let made = |size, flesh| {
        let shape = Shape {
            size: Some(size),
            flesh: Some(flesh),
            ..Shape::default()
        };
        shaped(&heir, &shape)
    };
    let small = made(Size::Small, Flesh::Dry)?;
    let large = made(Size::Large, Flesh::Round)?;
    Ok([("petite", small), ("héritière", heir), ("grande", large)])
}

fn lives() -> [(&'static str, Habits); 5] {
    let none = Habits::default();
    [
        ("rien", none),
        ("court", Habits { run: 9, ..none }),
        ("nage", Habits { swim: 9, ..none }),
        ("bondit", Habits { jump: 9, ..none }),
        ("vole", Habits { fly: 9, ..none }),
    ]
}

fn code(why: Refusal) -> &'static str {
    match why {
        Refusal::Nothing => "-",
        Refusal::Fragile => "os",
        Refusal::Grounded => "vol",
        Refusal::Stance => "appui",
        Refusal::Mass => "kg",
        Refusal::Floor => "lent",
        Refusal::Ceiling => "max",
        Refusal::Proportion => "part",
        Refusal::Loss => "perte",
        Refusal::Faint => "pâle",
        Refusal::Gain => "gain",
    }
}

fn share(change: &Option<Change>) -> i64 {
    change.map_or(0, |c| c.share_pm())
}

/// Ce que valent toutes les portées d'une mère.
#[derive(Default)]
struct Tally {
    /// Trois petits.
    three: u32,
    /// Trois petits au gain visé.
    strong: u32,
    /// Trois petits, et chaque paire se distingue.
    pairs: u32,
    /// Et chacun se distingue aussi de sa mère.
    all: u32,
}

impl Tally {
    fn count(&mut self, mother: &Recipe, young: &[Hatchling]) {
        let side = side_mm(Capabilities::of(mother).mass_g);
        let looks: Vec<_> = young.iter().map(|h| silhouette(&h.recipe)).collect();
        let own = silhouette(mother);
        let differ = |a, b| !seen(a, b, side).is_empty();
        let three = young.len() == LITTER;
        let strong = three && young.iter().all(|h| share(&h.gain) >= GAIN_PM);
        let mut pairs = (0..looks.len()).flat_map(|i| (0..i).map(move |k| (i, k)));
        let distinct = three && pairs.all(|(i, k)| differ(&looks[i], &looks[k]));
        self.three += u32::from(three);
        self.strong += u32::from(strong);
        self.pairs += u32::from(distinct);
        self.all += u32::from(distinct && looks.iter().all(|l| differ(&own, l)));
    }
}

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let (folder, objects) = match &args[..] {
        [folder] => (Path::new(folder), false),
        [folder, word] if word == "obj" => (Path::new(folder), true),
        [folder, word] if word == "lignees" => return lines(Path::new(folder)),
        _ => return Err("litter_board <dossier> [obj|lignees]".into()),
    };
    std::fs::create_dir_all(folder)?;
    let mut detail = String::from(
        "famille\tmère\tmère_g\tvie\tgraine\tpetits\tchaque petit : nature, crans, capacité, gain pm, pire ailleurs, pm, traits vus\n",
    );
    println!("Par nature : gain en % et crans poussés sur douze, ou ce qui l'empêche.");
    println!(
        "  - sans objet, os fragile, vol perdu, appui faussé, kg hors poids, lent, max au plafond, part hors proportions, perte ailleurs, pâle à l'œil, gain trop petit"
    );
    println!(
        "À droite, sur {} portées : trois petits, trois à {} % et plus, trois paires distinctes, et distincts aussi de la mère.",
        SEEDS * lives().len() as u64,
        GAIN_PM / 10
    );
    print!("famille   mère           g |");
    for nature in TRAITS {
        let title = format!("{nature:?}");
        print!(" {title:>8}");
    }
    println!(" | trois seuil paires tout");
    for (family, name) in FAMILIES.iter().enumerate() {
        for (size, mother) in mothers(family)? {
            let grams = Capabilities::of(&mother).mass_g;
            print!("{name:<9} {size:<9} {grams:>6} |");
            for nature in TRAITS {
                let cell = match hatch(&mother, nature, &Rules::default()) {
                    Ok(young) => format!("{}/{}", share(&young.gain) / 10, young.notch),
                    Err(why) => code(why).into(),
                };
                print!(" {cell:>8}");
            }
            let mut tally = Tally::default();
            for (life, habits) in lives() {
                for seed in 0..SEEDS {
                    let young = litter(&mother, habits, seed);
                    tally.count(&mother, &young);
                    let count = young.len();
                    write!(detail, "{name}\t{size}\t{grams}\t{life}\t{seed}\t{count}\t")?;
                    tell(&mut detail, &mother, &young)?;
                }
            }
            println!(
                " | {:>5} {:>5} {:>6} {:>4}",
                tally.three, tally.strong, tally.pairs, tally.all
            );
        }
    }
    println!("Chaque proportion des héritières, en % de son plafond.");
    for (family, name) in FAMILIES.iter().enumerate() {
        let [_, (_, heir), _] = mothers(family)?;
        let (_, most) = bounds(Capabilities::of(&heir).mass_g);
        let own = proportions(&heir);
        let told =
            Feature::ALL.map(|f| format!("{f:?} {}", own[f as usize] * 100 / most[f as usize]));
        println!("{name:<9} {}", told.join(", "));
    }
    std::fs::write(folder.join("litters.tsv"), detail)?;
    let count = deliver(folder, objects)?;
    println!("LITTER_BOARD: {count} corps dans {}", folder.display());
    Ok(())
}

fn tell(out: &mut String, mother: &Recipe, young: &[Hatchling]) -> std::fmt::Result {
    let own = silhouette(mother);
    let side = side_mm(Capabilities::of(mother).mass_g);
    for h in young {
        let changed = seen(&own, &silhouette(&h.recipe), side);
        let (gain, cost) = (share(&h.gain), share(&h.cost));
        let measure = |c: &Option<Change>| c.map_or("-".into(), |c| format!("{:?}", c.measure));
        write!(
            out,
            "{:?} {} {} {gain} {} {cost} {changed:?} ; ",
            h.nature,
            h.notch,
            measure(&h.gain),
            measure(&h.cost)
        )?;
    }
    writeln!(out)
}

/// Les corps de la planche : une ligne par famille, l'héritière puis sa portée, pour chaque graine
/// de [`SHOWN`]. La mère est la même sur les deux planches.
fn deliver(folder: &Path, objects: bool) -> Result<usize, Box<dyn Error>> {
    let mut tiles = Vec::new();
    let mut place = |recipe: &Recipe,
                     boards: &[u64],
                     (row, column): (usize, usize),
                     young: Option<&Hatchling>|
     -> Result<(), Box<dyn Error>> {
        let title = format!("{}-{row}-{column}", boards[0]);
        let s = Silhouette::of(recipe);
        let grams = Capabilities::of(recipe).mass_g;
        let mut tile = format!(
            "{{\"recipe\": \"{title}.recipe\", \"boards\": {boards:?}, \"row\": {row}, \"column\": {column}, \"mass_g\": {grams}, \"length_mm\": {}, \"height_mm\": {}",
            s.length, s.height
        );
        match young {
            None => tile.push_str(", \"nature\": -1}"),
            Some(h) => write!(
                tile,
                ", \"nature\": {}, \"notch\": {}, \"measure\": {}, \"gain_pm\": {}, \"cost_measure\": {}, \"cost_pm\": {}}}",
                h.nature as i32,
                h.notch,
                h.gain.map_or(-1, |c| c.measure as i32),
                share(&h.gain),
                h.cost.map_or(-1, |c| c.measure as i32),
                share(&h.cost)
            )?,
        }
        tiles.push(tile);
        std::fs::write(folder.join(format!("{title}.recipe")), encode(recipe))?;
        if objects {
            std::fs::write(folder.join(format!("{title}.obj")), object(recipe)?)?;
        }
        Ok(())
    };
    for row in 0..FAMILIES.len() {
        let [_, (_, heir), _] = mothers(row)?;
        place(&heir, &SHOWN, (row, 0), None)?;
        for seed in SHOWN {
            let young = litter(&heir, Habits::default(), seed);
            for (k, h) in young.iter().enumerate() {
                place(&h.recipe, &[seed], (row, k + 1), Some(h))?;
            }
        }
    }
    let json = format!("{{\"tiles\": [\n  {}\n]}}\n", tiles.join(",\n  "));
    std::fs::write(folder.join("species.json"), json)?;
    Ok(tiles.len())
}

/// Ce que dix générations donnent.
struct Line {
    start_g: u64,
    end_g: u64,
    /// La proportion la plus poussée à l'arrivée, en % de sa borne.
    pushed: (i32, Feature),
    /// La pire perte, en ‰.
    loss: i64,
    /// Portées avec un petit fidèle, puis petits fidèles.
    short: u32,
    faithful: u32,
    /// Portées à deux fidèles, puis à trois.
    double: u32,
    triple: u32,
    /// Creuser à l'arrivée, en % du départ.
    dig: i64,
    /// Les générations de ces portées.
    ages: Vec<u64>,
    /// Petits sous 10 % de gain, à 25 % et plus, et petits qui changent.
    weak: u32,
    strong: u32,
    changed: u32,
    /// La tête à l'arrivée, en % de sa part du gabarit au départ.
    head: i32,
    /// Le muscle et l'os les plus hauts à l'arrivée.
    genes: (u8, u8),
    /// Ce qu'une partie au bout perd de plus d'une mère à un petit qui ne la change pas, en ‰.
    recoil: (i32, Feature, Trait),
    /// Pour chaque portée avec un fidèle, ce que chaque nature donnait.
    why: String,
}

const AGES: u64 = 10;

fn descend(first: &Recipe, seed: u64, smallest: bool) -> Line {
    let grams = |body: &Recipe| Capabilities::of(body).mass_g;
    let head = |b: &Recipe| silhouette(b)[Feature::Head as usize] * 10_000 / side_mm(grams(b));
    let mut rng = SplitMix64::new(seed);
    let mut body = first.clone();
    let mut line = Line {
        start_g: grams(first),
        end_g: 0,
        pushed: (0, Feature::Legs),
        loss: 0,
        short: 0,
        faithful: 0,
        double: 0,
        triple: 0,
        dig: 0,
        ages: Vec::new(),
        weak: 0,
        strong: 0,
        changed: 0,
        head: 0,
        genes: (0, 0),
        recoil: (0, Feature::Legs, Trait::Faithful),
        why: String::new(),
    };
    for age in 0..AGES {
        let young = litter(&body, Habits::default(), seed * 100 + age);
        let (_, most) = bounds(grams(&body));
        let parts = proportions(&body);
        let same = young.iter().filter(|h| h.nature == Trait::Faithful);
        let same = same.count() as u32;
        line.faithful += same;
        line.short += u32::from(same > 0);
        line.double += u32::from(same == 2);
        line.triple += u32::from(same == 3);
        if same > 0 {
            line.ages.push(age);
            for nature in TRAITS {
                let why = match hatch(&body, nature, &Rules::default()) {
                    Ok(young) => format!("{nature:?} +{}", share(&young.gain) / 10),
                    Err(why) => format!("{nature:?} {}", code(why)),
                };
                write!(line.why, "{why}, ").ok();
            }
            write!(
                line.why,
                "gardés {:?} ; ",
                young.iter().map(|h| h.nature).collect::<Vec<_>>()
            )
            .ok();
        }
        for h in young.iter().filter(|h| h.nature != Trait::Faithful) {
            let gain = share(&h.gain);
            line.changed += 1;
            line.weak += u32::from(gain < LEAST_GAIN_PM);
            line.strong += u32::from(gain >= GAIN_PM);
            // La pire perte hors creuser : `cost` ne donne creuser que si rien d'autre ne se sent.
            let digs = h.cost.is_some_and(|c| c.measure == Measure::Dig);
            if !digs {
                line.loss = line.loss.min(share(&h.cost));
            }
            if h.nature == Trait::Slim {
                continue;
            }
            let own = proportions(&h.recipe);
            for i in 0..parts.len() {
                // La taille n'est pas une partie qu'une nature allonge : au plafond, le tronc est droit.
                let whole = [Feature::Trunk as usize, Feature::Waist as usize];
                if !whole.contains(&i) && parts[i] * 100 >= most[i] * 97 {
                    let lost = 1_000 - own[i] * 1_000 / parts[i].max(1);
                    if lost > line.recoil.0 {
                        line.recoil = (lost, Feature::ALL[i], h.nature);
                    }
                }
            }
        }
        let pick = if smallest {
            (0..LITTER)
                .min_by_key(|i| grams(&young[*i].recipe))
                .unwrap_or(0)
        } else {
            rng.range(0, LITTER as i32 - 1) as usize
        };
        body = young[pick].recipe.clone();
    }
    line.end_g = grams(&body);
    let dig = |b: &Recipe| Measure::Dig.of(&Capabilities::of(b));
    line.dig = dig(&body) * 100 / dig(first).max(1);
    let (_, most) = bounds(line.end_g);
    let parts = proportions(&body);
    let own = Feature::ALL.into_iter().filter(|f| *f != Feature::Trunk);
    let pushed = own.map(|f| (parts[f as usize] * 100 / most[f as usize], f));
    line.pushed = pushed.max().unwrap_or(line.pushed);
    line.head = head(&body) * 100 / head(first).max(1);
    for s in body.segments() {
        let bulk = s.tissue.push.bulk.max(s.tissue.pull.bulk);
        line.genes = (line.genes.0.max(bulk), line.genes.1.max(s.tissue.bone));
    }
    line
}

fn lines(folder: &Path) -> Result<(), Box<dyn Error>> {
    std::fs::create_dir_all(folder)?;
    let starts = lineage::founders();
    let mut out = String::new();
    let mut whys = String::new();
    for (player, smallest) in [("au hasard", false), ("toujours le plus petit", true)] {
        let made: Vec<Line> = std::thread::scope(|scope| {
            let run = |(seed, f)| scope.spawn(move || descend(f, seed, smallest));
            let runs: Vec<_> = (1..).zip(starts.iter().map(|f| &f.body)).map(run).collect();
            runs.into_iter().filter_map(|r| r.join().ok()).collect()
        });
        writeln!(out, "Joueur : {player}\n")?;
        writeln!(
            out,
            "| Lignée | Départ | Arrivée | Part | Proportion la plus poussée, en % de sa borne | Pire perte | Portées avec un fidèle | Tête | Muscle, os | Recul |"
        )?;
        writeln!(out, "|---|---|---|---|---|---|---|---|---|---|")?;
        let kg = |g: u64| format!("{:.1} kg", g as f64 / 1_000.0).replace('.', ",");
        for (f, l) in starts.iter().zip(&made) {
            writeln!(
                out,
                "| {} | {} | {} | {} % | {:?} {} | {} % | {} | {} % | {}, {} | {} % {:?} {:?} |",
                f.name(),
                kg(l.start_g),
                kg(l.end_g),
                l.end_g * 100 / l.start_g,
                l.pushed.1,
                l.pushed.0,
                -l.loss / 10,
                l.short,
                l.head,
                l.genes.0,
                l.genes.1,
                l.recoil.0 / 10,
                l.recoil.1,
                l.recoil.2
            )?;
        }
        for (f, l) in starts.iter().zip(&made).filter(|(_, l)| l.short > 0) {
            writeln!(whys, "{player}, {} : {}", f.name(), l.why)?;
        }
        let sum = |of: fn(&Line) -> u32| made.iter().map(of).sum::<u32>();
        let share = made
            .iter()
            .map(|l| l.end_g * 1_000 / l.start_g)
            .sum::<u64>();
        writeln!(
            out,
            "\nPoids moyen {} pour mille ; {} portées, {} avec un fidèle, {} fidèles ; {} petits qui changent, {} sous 10 %, {} à 25 % et plus.\n",
            share / made.len().max(1) as u64,
            made.len() as u64 * AGES,
            sum(|l| l.short),
            sum(|l| l.faithful),
            sum(|l| l.changed),
            sum(|l| l.weak),
            sum(|l| l.strong)
        )?;
        let late = |age: u64| made.iter().filter(|l| l.ages.contains(&age)).count();
        let late: Vec<String> = (0..AGES).map(|age| late(age).to_string()).collect();
        writeln!(
            out,
            "Portées avec un fidèle, de la première génération à la dixième, sur {} : {}.\n",
            made.len(),
            late.join(", ")
        )?;
        let mut digs: Vec<i64> = made.iter().map(|l| l.dig).collect();
        digs.sort_unstable();
        writeln!(
            out,
            "Portées à deux fidèles : {} ; à trois : {}. Creuser à l'arrivée, en part du départ : médiane {} %, au pire {} %.\n",
            sum(|l| l.double),
            sum(|l| l.triple),
            digs[digs.len() / 2],
            digs[0]
        )?;
    }
    // Une portée à la fois, sur un seul fil : l'héritière, puis une lignée au bout de ses formes.
    let time = |body: &Recipe, seed: u64| {
        let start = Instant::now();
        let young = litter(body, Habits::default(), seed);
        (start.elapsed().as_millis(), young)
    };
    let mut first: Vec<(u128, String)> = Vec::new();
    let mut later: Vec<(u128, String)> = Vec::new();
    for f in &starts {
        let mut body = f.body.clone();
        for age in 0..AGES {
            let (ms, mut young) = time(&body, age);
            if age == 0 { &mut first } else { &mut later }.push((ms, f.name()));
            body = young.swap_remove(0).recipe;
        }
    }
    for (name, mut times) in [("première portée", first), ("portées suivantes", later)] {
        times.sort_unstable();
        let (worst, whose) = &times[times.len() - 1];
        writeln!(
            out,
            "Temps, {name} : médiane {} ms, au pire {worst} ms ({whose}).",
            times[times.len() / 2].0
        )?;
    }
    std::fs::write(folder.join("lineages.md"), &out)?;
    std::fs::write(folder.join("lineages-pourquoi.txt"), &whys)?;
    println!("{out}\nLITTER_BOARD: lignées dans {}", folder.display());
    Ok(())
}

/// Le corps cuit, voiles et yeux compris, comme l'exemple `fauna`.
fn object(recipe: &Recipe) -> Result<String, Box<dyn Error>> {
    const TURNS: u32 = 16;
    let mesh = build(recipe, Quality::Baked)?;
    let sheet = veil::sheet(recipe, &mesh.skeleton);
    // Sans motif : seules comptent ici les paupières et les yeux.
    let pattern = Pattern {
        feed: 0.037,
        kill: 0.06,
        axis: 1.0,
        steps: 0,
        seed: 1,
    };
    let body = dress(mesh, &pattern);
    let mesh = &body.mesh;
    let mut points: Vec<_> = (mesh.positions.iter().chain(&sheet.positions).copied()).collect();
    let shift = mesh.positions.len() as u32;
    let veils = sheet.indices.iter().map(|i| i + shift);
    let skin: Vec<u32> = mesh.indices.iter().copied().chain(veils).collect();
    let mut globes = Vec::new();
    for eye in &body.eyes {
        let base = points.len() as u32;
        for ring in 0..=TURNS {
            for turn in 0..TURNS {
                let (high, across) = (ring as f32 / TURNS as f32 * PI).sin_cos();
                let (sin, cos) = (turn as f32 / TURNS as f32 * TAU).sin_cos();
                let around = eye.up * sin + eye.forward * cos;
                points.push(eye.center + (eye.out * across + around * high) * eye.radius);
                if ring < TURNS {
                    let at = |r: u32, t: u32| base + r * TURNS + t % TURNS;
                    let (a, b) = (at(ring, turn), at(ring, turn + 1));
                    let (c, d) = (at(ring + 1, turn), at(ring + 1, turn + 1));
                    globes.extend([a, b, c, b, d, c]);
                }
            }
        }
    }
    let mut out = String::new();
    for p in &points {
        writeln!(out, "v {} {} {}", p.x, p.y, p.z)?;
    }
    for (group, indices) in [("skin", skin), ("eyes", globes)] {
        writeln!(out, "g {group}")?;
        for t in indices.as_chunks::<3>().0 {
            writeln!(out, "f {} {} {}", t[0] + 1, t[1] + 1, t[2] + 1)?;
        }
    }
    Ok(out)
}
