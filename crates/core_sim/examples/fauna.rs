//! Montre deux faunes, tirées de deux graines, pour trois provinces d'une carte inventée.
//!
//! `cargo run -p core_sim --example fauna -- [graine] [autre graine]` écrit `out/faune.md`.

use core_sim::deal::Watch;
use core_sim::fauna::{
    gap_at, mass_g, react, Diet, Fauna, Province, Reaction, Scene, Species, Temperament, PROVINCES,
};
use std::fmt::Write;
use std::path::Path;

/// `.` la mer ; un chiffre ou une lettre, le biome (0 à 9, A, B).
const MAP: [&str; 4] = ["00..112.", "23.55211", ".68..743", ".8....9."];
/// Température, eau, lumière, altitude de chaque biome, inventées pour l'exemple.
const BIOMES: [(&str, [i32; 4]); 12] = [
    ("banquise et glacier", [8, 30, 40, 30]),
    ("toundra", [22, 45, 45, 25]),
    ("taïga", [30, 55, 45, 30]),
    ("forêt tempérée", [42, 62, 55, 25]),
    ("forêt humide", [68, 90, 60, 20]),
    ("prairie et steppe", [42, 42, 65, 30]),
    ("maquis", [52, 35, 75, 35]),
    ("savane", [66, 45, 80, 25]),
    ("désert", [72, 10, 95, 25]),
    ("marais et mangrove", [62, 88, 60, 5]),
    ("littoral", [50, 60, 65, 5]),
    ("terre volcanique", [45, 40, 55, 70]),
];
/// Naissance, province chaude et sèche, province froide.
const PLACES: [(usize, &str); 3] = [
    (9, "Là où l'on naît"),
    (18, "Au chaud et au sec"),
    (14, "Au froid"),
];
/// Crans du joueur, et sa masse à chacun, en grammes : 18 kg est celle du corps joué aujourd'hui,
/// les deux autres sont inventées.
const RUNGS: [(u32, u64); 3] = [(0, 18_000), (3, 27_000), (8, 45_000)];

fn main() {
    let mut seeds = std::env::args().skip(1);
    let mut next = |default: u64| match seeds.next() {
        Some(text) => text.parse().expect("une graine est un nombre entier"),
        None => default,
    };
    let games = [next(1), next(2)].map(|seed| {
        Fauna::draw(seed, &provinces(), PLACES[0].0).expect("on naît sur la terre ferme")
    });
    let text = report(&games).expect("écrire dans un texte ne peut pas échouer");
    println!("{text}");
    let folder = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../out");
    std::fs::create_dir_all(&folder).expect("créer le dossier out");
    std::fs::write(folder.join("faune.md"), text).expect("écrire out/faune.md");
}

fn provinces() -> [Province; PROVINCES] {
    std::array::from_fn(|p| {
        let sign = char::from(MAP[p / 8].as_bytes()[p % 8]);
        let Some(biome) = sign.to_digit(12) else {
            return Province::default();
        };
        let [temperature, water, light, altitude] = BIOMES[biome as usize].1;
        Province {
            land: 70,
            temperature,
            water,
            light,
            altitude,
            biome: biome as u8,
        }
    })
}

fn report(games: &[Fauna; 2]) -> Result<String, std::fmt::Error> {
    let mut out = String::new();
    let map = provinces();
    let [one, two] = games.each_ref().map(|game| game.seed);
    writeln!(out, "# Qui vit là ? Deux parties, deux faunes\n")?;
    writeln!(
        out,
        "La carte est inventée pour l'exemple : ce n'est pas encore celle du jeu. Les trois \
         provinces sont les mêmes dans les deux parties ; seule la graine change ({one} et {two}). \
         Rien n'est écrit à la main pour un lieu : la graine et le climat décident de tout.\n"
    )?;
    writeln!(
        out,
        "- **Cran** : le joueur en gagne un toutes les trois couvées. Il pèse ici 18 kg au cran 0, \
         27 kg au cran 3, 45 kg au cran 8 (les deux derniers poids sont inventés).\n\
         - **Aux crans** : la force de l'espèce face au joueur, puis ce qu'elle fait s'il s'approche \
         à 10 m, en plein jour, sans l'attaquer : en marchant / en courant. Elle entend une course \
         à 25 m, une marche à 8 m seulement.\n\
         - **Masse** : au cran 0.\n\
         - **\\*** : avance toujours au même pas que le joueur. Trois espèces du lieu de naissance, \
         tirées au sort.\n"
    )?;
    for (place, title) in PLACES {
        let province = &map[place];
        writeln!(
            out,
            "## {title} : {}\n\n{} °C en moyenne, eau {} sur 100.\n",
            BIOMES[usize::from(province.biome)].0,
            province.temperature * 8 / 10 - 20,
            province.water,
        )?;
        glance(&mut out, games, place)?;
        for game in games {
            writeln!(out, "\n**Partie {}, en détail**\n", game.seed)?;
            details(&mut out, game, place)?;
        }
        writeln!(out)?;
    }
    Ok(out)
}

/// Les deux parties côte à côte, de l'espèce la plus légère à la plus lourde.
fn glance(out: &mut String, games: &[Fauna; 2], place: usize) -> std::fmt::Result {
    let [one, two] = games.each_ref().map(|game| {
        let short = |s: &Species| {
            let (diet, temper) = (diet(s.diet), temper(s.temperament));
            format!("{} kg, {diet}, {temper}, {}", kilos(s), fur(s.fur))
        };
        sorted(game, place)
            .into_iter()
            .map(short)
            .collect::<Vec<_>>()
    });
    writeln!(
        out,
        "| Partie {} | Partie {} |",
        games[0].seed, games[1].seed
    )?;
    writeln!(out, "|---|---|")?;
    for row in 0..one.len().max(two.len()) {
        let cell = |list: &[String]| list.get(row).cloned().unwrap_or_default();
        writeln!(out, "| {} | {} |", cell(&one), cell(&two))?;
    }
    Ok(())
}

fn details(out: &mut String, game: &Fauna, place: usize) -> std::fmt::Result {
    writeln!(
        out,
        "| N° | Masse | Régime | Caractère | Graisse | Fourrure | Extrémités | Active | Cran 0 | Cran 3 | Cran 8 |\n\
         |---|---|---|---|---|---|---|---|---|---|---|"
    )?;
    for s in sorted(game, place) {
        let star = if s.paced { "\\*" } else { "" };
        write!(
            out,
            "| {}{star} | {} kg | {} | {} | {} | {} | {} | {} |",
            s.number,
            kilos(s),
            diet(s.diet),
            temper(s.temperament),
            ["presque pas", "un peu", "épaisse", "très épaisse"][usize::from(s.fat)],
            fur(s.fur),
            ["très courtes", "courtes", "longues", "très longues"][usize::from(s.limbs)],
            hours(s.active),
        )?;
        for (rung, _) in RUNGS {
            let gap = gap_at(game.seed, s, rung);
            let [walk, run] = [false, true].map(|heard| {
                let scene = Scene {
                    distance_mm: 10_000,
                    heard,
                    ..Scene::default()
                };
                act(react(s.temperament, gap, 0, &scene))
            });
            write!(out, " {} : {walk} / {run} |", level(gap))?;
        }
        writeln!(out)?;
    }
    Ok(())
}

fn sorted(game: &Fauna, place: usize) -> Vec<&Species> {
    let mut list: Vec<&Species> = game.living_in(place).collect();
    list.sort_by_key(|s| s.traits(s.start, RUNGS[0].1).size);
    list
}

/// Masse au cran 0, au kilo près.
fn kilos(s: &Species) -> u64 {
    (mass_g(s.traits(s.start, RUNGS[0].1).size) + 500) / 1_000
}

fn level(gap: i32) -> &'static str {
    match gap {
        ..=-2 => "beaucoup plus faible",
        -1 => "plus faible",
        0 => "de force égale",
        1 => "plus forte",
        2.. => "beaucoup plus forte",
    }
}

fn act(reaction: Reaction) -> &'static str {
    match reaction {
        Reaction::Ignore => "ignore",
        Reaction::Approach => "approche",
        Reaction::Threaten => "menace",
        Reaction::Charge | Reaction::Hunt => "attaque",
        Reaction::Flee => "fuit",
    }
}

fn diet(diet: Diet) -> &'static str {
    match diet {
        Diet::Grazer => "broute",
        Diet::SmallPrey => "petite proie",
        Diet::Hunter => "chasse",
        Diet::Scavenger => "charogne",
        Diet::Omnivore => "mange de tout",
    }
}

fn temper(temperament: Temperament) -> &'static str {
    match temperament {
        Temperament::Fearful => "craintive",
        Temperament::Territorial => "territoriale",
        Temperament::Hunting => "chasseuse",
        Temperament::Sociable => "sociable",
    }
}

fn fur(fur: u8) -> &'static str {
    ["peau nue", "poil ras", "fourrure", "fourrure épaisse"][usize::from(fur)]
}

fn hours(active: Watch) -> &'static str {
    match active {
        Watch::Day => "le jour",
        Watch::Dusk => "au crépuscule",
        Watch::Night => "la nuit",
        Watch::Dawn => "à l'aube",
    }
}
