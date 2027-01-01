//! Relevé de l'allure des bêtes : ce que le jeu fait naître aujourd'hui, espèce par espèce, en chiffres.
//!
//! `cargo run --release -p godot_bridge --example allure -- <dossier> [mondes] [joueur] [lieu]`
//! - `mondes` : `1-24` (défaut) ou `7` ; la graine est celle d'une partie (`--seed`) ;
//! - `joueur` : `heritier` (défaut : le corps que laisse la cellule de départ), `eventail`, `dalle`,
//!   `echasses` ou `chapelet` ; le jeu ouvert sur le monde sans cellule prend la dalle ;
//! - `lieu` : un lieu de naissance ; sans lui, les dix passent à tour de rôle.
//!
//! Écrit `especes.csv` (une ligne par espèce) et `resume.md`, identiques à l'octet d'un passage à l'autre,
//! `vitesses.csv` (patte, allures, pointe et saut des quatre corps de départ puis de chaque espèce), identique lui
//! aussi, puis `temps.csv`, qui ne l'est pas. Le corps vient du chemin du jeu ([`draw`]) ; le générateur ne sait
//! rien de ce relevé. Tout ce qu'il faut pour photographier une bête est sur sa ligne : monde, lieu,
//! numéro, ou bien graine du corps, traits et climat à donner à `FaunaSim.species`.

mod draw;
mod measure;
mod summary;

use core_sim::fauna::{births, Diet, Temperament};
use core_sim::planet::WorldMap;
use creature_core::cell::presets;
use creature_core::{Capabilities, Recipe};
use creature_mesh::families;
use creature_mesh::species::{Reference, Species, TRIES};
use draw::Order;
use measure::{broken, Bounds, Broken, Measures, RATIOS};
use std::error::Error;
use std::fmt::Write;
use std::path::Path;
use std::time::Instant;

/// Une espèce du monde et le corps que le jeu lui donne.
pub struct Row {
    pub world: u64,
    pub site: &'static str,
    pub number: u32,
    pub diet: Diet,
    pub temperament: Temperament,
    pub range: u32,
    pub order: Order,
    /// `None` : aucune des [`TRIES`] graines ne tient, l'espèce n'a pas de corps dans le jeu.
    pub found: Option<Found>,
}

pub struct Found {
    /// Graines sautées avant ce corps.
    pub skipped: u32,
    pub made: Species,
    pub m: Measures,
    /// Bornes que ce corps ne tient pas : note 2 telle qu'écrite, puis là où elle vaut, puis sans ce qui tient au gabarit.
    pub broken: [Vec<Broken>; 3],
    /// Si l'on refusait ce corps : graines de plus jusqu'au premier qui tient ces bornes. `None` : aucun
    /// avant la dernière graine.
    pub more: [Option<u32>; 3],
}

const BOUNDS: [Bounds; 3] = [Bounds::Note, Bounds::Fitted, Bounds::Redrawn];

/// Durées d'un monde, en millisecondes : la carte, le tirage de la faune, ses corps, puis les corps
/// essayés en plus si l'on refusait hors des bornes.
#[derive(Clone, Copy, Default)]
struct Spent {
    map: f64,
    fauna: f64,
    bodies: f64,
    slowest: f64,
    refusals: f64,
}

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let folder = Path::new(args.first().ok_or("il manque le dossier de sortie")?);
    let word = |k: usize, usual: &'static str| args.get(k).map_or(usual, String::as_str);
    let (first, last) = match word(1, "1-24").split_once('-') {
        Some((a, b)) => (a.parse()?, b.parse()?),
        None => (word(1, "").parse()?, word(1, "").parse()?),
    };
    let player = player(word(2, "heritier"))?;
    let own = Reference::of(&player);
    let site = args.get(3).map(String::as_str);
    std::fs::create_dir_all(folder)?;

    let mut rows = Vec::new();
    let mut times =
        String::from("monde,especes,carte_ms,faune_ms,corps_ms,pire_corps_ms,refus_ms\n");
    let mut all = Vec::new();
    for world in first..=last {
        let (found, spent) = survey(world, site, &own)?;
        writeln!(
            times,
            "{world},{},{:.0},{:.1},{:.0},{:.0},{:.0}",
            found.len(),
            spent.map,
            spent.fauna,
            spent.bodies,
            spent.slowest,
            spent.refusals,
        )?;
        eprintln!(
            "monde {world} : {} espèces, {:.0} ms",
            found.len(),
            spent.bodies
        );
        rows.extend(found);
        all.push(spent);
    }
    std::fs::write(folder.join("temps.csv"), times)?;
    std::fs::write(folder.join("especes.csv"), table(&rows)?)?;
    std::fs::write(folder.join("vitesses.csv"), speeds(&rows)?)?;
    let told = summary::write(&rows, word(2, "heritier"), &own)?;
    std::fs::write(folder.join("resume.md"), told)?;

    let most = |of: fn(&Spent) -> f64| all.iter().map(of).fold(0.0, f64::max);
    let mean = |of: fn(&Spent) -> f64| all.iter().map(of).sum::<f64>() / all.len() as f64;
    println!(
        "ALLURE: {} mondes, {} espèces ; par monde, un seul fil : corps {:.0} ms en moyenne, {:.0} au pire ; \
         un corps, {:.0} ms au pire ; faune {:.1} ms ; refus {:.0} ms de plus",
        all.len(),
        rows.len(),
        mean(|s| s.bodies),
        most(|s| s.bodies),
        most(|s| s.slowest),
        mean(|s| s.fauna),
        mean(|s| s.refusals),
    );
    Ok(())
}

fn player(name: &str) -> Result<Recipe, Box<dyn Error>> {
    Ok(match name {
        "heritier" => families::heir(&presets::player())?.1,
        "eventail" => families::fan_wing()?,
        "dalle" => families::slab()?,
        "echasses" => families::stilts()?,
        "chapelet" => families::beads()?,
        _ => return Err(format!("joueur inconnu : {name}").into()),
    })
}

/// Toutes les espèces d'un monde, chacune avec son corps du jeu.
fn survey(
    world: u64,
    site: Option<&str>,
    player: &Reference,
) -> Result<(Vec<Row>, Spent), Box<dyn Error>> {
    let mut spent = Spent::default();
    let clock = Instant::now();
    let map = WorldMap::generate(world);
    spent.map = ms(clock);
    let keys = births(&map).map(|(key, _)| key);
    let turn = keys[world as usize % keys.len()];
    let site = match site {
        Some(asked) => (keys.into_iter())
            .find(|key| *key == asked)
            .ok_or_else(|| format!("lieu inconnu : {asked} ; connus : {keys:?}"))?,
        None => turn,
    };
    let clock = Instant::now();
    let fauna = draw::fauna(world, &map, site).ok_or("aucune faune ici")?;
    let robes = draw::robes(&fauna, &map, player);
    spent.fauna = ms(clock);
    let mut rows = Vec::new();
    for s in &fauna.species {
        let order = Order::of(&fauna, s, player).ok_or("milieu inconnu")?;
        let mut bodies = order.standing(player, robes[s.number as usize]);
        let clock = Instant::now();
        let first = bodies.next();
        let took = ms(clock);
        spent.bodies += took;
        spent.slowest = spent.slowest.max(took);
        let clock = Instant::now();
        let found = match first {
            None => None,
            Some((skipped, made)) => {
                let m = Measures::of(&made)?;
                let told = BOUNDS.map(|bounds| broken(&made, &m, bounds));
                let mut more = [0, 1, 2].map(|k: usize| told[k].is_empty().then_some(0));
                while more.contains(&None) {
                    let Some((turn, next)) = bodies.next() else {
                        break;
                    };
                    let m = Measures::of(&next)?;
                    for (bounds, more) in BOUNDS.into_iter().zip(&mut more) {
                        if more.is_none() && broken(&next, &m, bounds).is_empty() {
                            *more = Some(turn - skipped);
                        }
                    }
                }
                Some(Found {
                    skipped,
                    made,
                    m,
                    broken: told,
                    more,
                })
            }
        };
        spent.refusals += ms(clock);
        rows.push(Row {
            world,
            site,
            number: s.number,
            diet: s.diet,
            temperament: s.temperament,
            range: s.range,
            order,
            found,
        });
    }
    Ok((rows, spent))
}

fn ms(clock: Instant) -> f64 {
    clock.elapsed().as_secs_f64() * 1_000.0
}

/// Ce que le jeu lit d'un corps pour le faire courir et sauter, unités dans l'en-tête. `rang` vide : un corps du joueur ;
/// `tenue_pointe_ms` vide : une pointe tenue sans limite.
fn speeds(rows: &[Row]) -> Result<String, Box<dyn Error>> {
    let mut out = String::from(
        "monde,rang,corps,stature,masse_g,patte_mm,marche_mm_s,croisiere_mm_s,pointe_mm_s,\
         tenue_pointe_ms,saut_mm,elan_mm\n",
    );
    let mut line = |who: &str, recipe: &Recipe| {
        let c = Capabilities::of(recipe);
        let g = &c.ground;
        let lasts = g.sprint_ms.map_or(String::new(), |ms| ms.to_string());
        writeln!(
            out,
            "{who},{},{},{},{},{},{lasts},{},{}",
            c.mass_g,
            g.leg_length_mm,
            g.walk_mm_s,
            g.cruise_mm_s,
            g.sprint_mm_s,
            c.jump.height_mm,
            c.jump.running_length_mm,
        )
    };
    for name in ["eventail", "dalle", "echasses", "chapelet"] {
        line(&format!(",,{name},joueur"), &player(name)?)?;
    }
    for row in rows {
        let Some(f) = &row.found else { continue };
        let (s, name) = (&f.made, f.made.stature.name());
        let who = format!("{},{},{},{name}", row.world, row.number, s.breed);
        line(&who, &s.recipe)?;
    }
    Ok(out)
}

/// Une ligne par espèce. Les cases vides : sans objet, ou aucun corps.
fn table(rows: &[Row]) -> Result<String, std::fmt::Error> {
    let mut out = String::from(
        "monde,lieu,rang,provinces,regime,temperament,ecart,niveau,milieu,taille,vitesse,defense,rythme,\
         chair,lumiere,graisse,fourrure,extremites,graine_demandee,graines_sautees,graine_corps,bati,\
         plan_a_sabots,stature,trait,tronc,avant,tete,matiere,pied,pattes,masse_g,masse_demandee_g",
    );
    for name in RATIOS {
        write!(out, ",{name}")?;
    }
    out.push_str(
        ",hors_note,hors_ajuste,hors_tirage,graines_de_plus_note,graines_de_plus_ajuste,\
         graines_de_plus_tirage\n",
    );
    for row in rows {
        let (t, c) = (&row.order.traits, &row.order.climate);
        let range: Vec<String> = (0..32)
            .filter(|p| (row.range >> p) & 1 == 1)
            .map(|p| p.to_string())
            .collect();
        write!(
            out,
            "{},{},{},{},{:?},{:?},{},{},{},{},{},{},{},{},{},{},{},{},{}",
            row.world,
            row.site,
            row.number,
            range.join(" "),
            row.diet,
            row.temperament,
            row.order.gap,
            row.order.gap.clamp(-1, 1),
            c.habitat.name(),
            t.size,
            t.speed,
            t.defence,
            t.tempo,
            t.flesh,
            t.light,
            c.fat,
            c.fur,
            c.limbs,
            row.order.seed,
        )?;
        let Some(f) = &row.found else {
            writeln!(out, ",{TRIES}{}", ",".repeat(13 + RATIOS.len() + 6))?;
            continue;
        };
        let s = &f.made;
        write!(
            out,
            ",{},{},{},{},{},{},{},{},{},{},{:?},{},{},{}",
            f.skipped,
            s.seed,
            s.breed,
            u8::from(f.m.hoofed_plan),
            s.stature.name(),
            s.quirk.name(),
            s.trunk.name(),
            s.front.name(),
            f.m.head,
            s.cover.name(),
            f.m.foot,
            f.m.legs,
            s.mass_g,
            t.mass_g(),
        )?;
        for value in f.m.ratios {
            out.push(',');
            if let Some(v) = value {
                write!(out, "{v:.3}")?;
            }
        }
        for list in &f.broken {
            let names: Vec<&str> = list.iter().map(|b| b.name()).collect();
            write!(out, ",{}", names.join(" "))?;
        }
        for more in f.more {
            out.push(',');
            if let Some(more) = more {
                write!(out, "{more}")?;
            }
        }
        out.push('\n');
    }
    Ok(out)
}
