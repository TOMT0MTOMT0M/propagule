//! « Qui vit où » : deux parties, deux planètes, deux faunes, au même lieu de naissance.
//!
//! `cargo run --release -p core_sim --example fauna -- [lieu] [graine] [graine] [fichier]` écrit
//! `out/qui-vit-ou.md`. Les lieux : `core_sim::sites::SITE_KEYS`. Une carte prend de dix à vingt
//! secondes.

use core_sim::fauna::{
    births, mass_g, provinces, react, Diet, Fauna, Province, Reaction, Scene, Species, Temperament,
    COLUMNS, PROVINCES, ROWS,
};
use core_sim::planet::grid::{CELL_MM, COLUMNS as CELLS_WIDE, ROWS as CELLS_DEEP};
use core_sim::planet::{cell_at, Water, WorldMap};
use core_sim::sites::SITE_KEYS;
use core_sim::Vec2;
use std::fmt::Write;
use std::path::{Path, PathBuf};

/// Noms des lieux, dans l'ordre de [`SITE_KEYS`], comme sur le globe du jeu.
const PLACES: [&str; 10] = [
    "Les Rues-Basses",
    "La Mare de Fonte",
    "La Fosse Rouge",
    "Les Cheminées",
    "La Saumure",
    "Le Marais Affaissé",
    "Le Lagon Blanc",
    "La Nappe Irisée",
    "Le Lac à Deux Eaux",
    "L'Anneau Muet",
];
/// Dans l'ordre de `planet::Biome`.
const BIOMES: [&str; 12] = [
    "Glace",
    "Toundra",
    "Taïga",
    "Forêt tempérée",
    "Forêt humide",
    "Prairie",
    "Maquis",
    "Savane",
    "Désert",
    "Marais",
    "Bord de mer",
    "Terre volcanique",
];
/// Masse du joueur au départ : le corps joué aujourd'hui.
const PLAYER_G: u64 = 18_000;
/// Une marche s'entend à 8 m.
const STEPS_HEARD_MM: i32 = 8_000;

/// Une partie, vue du lieu de naissance.
struct Game {
    provinces: [Province; PROVINCES],
    fauna: Fauna,
    /// Où est le lieu de naissance sur cette planète.
    place: String,
}

impl Game {
    fn new(seed: u64, key: &str) -> Self {
        let world = WorldMap::generate(seed);
        let provinces = provinces(&world);
        let (_, birth) = births(&world)
            .into_iter()
            .find(|(known, _)| *known == key)
            .expect("un lieu connu a sa province");
        let fauna = Fauna::draw(seed, &provinces, birth).expect("on naît sur la terre ferme");
        let (_, at) = world
            .birthplaces()
            .into_iter()
            .find(|(known, _)| *known == key)
            .expect("un lieu connu");
        Self {
            provinces,
            fauna,
            place: whereabouts(&world, at),
        }
    }

    /// Deux provinces voisines, d'un autre paysage si possible, puis les plus vastes.
    fn neighbours(&self) -> Vec<(usize, &'static str)> {
        let (row, column) = (self.fauna.birth / COLUMNS, self.fauna.birth % COLUMNS);
        let east = row * COLUMNS + (column + 1) % COLUMNS;
        let west = row * COLUMNS + (column + COLUMNS - 1) % COLUMNS;
        let mut around = vec![(east, "à l'est"), (west, "à l'ouest")];
        if row > 0 {
            around.push((self.fauna.birth - COLUMNS, "au nord"));
        }
        if row + 1 < ROWS {
            around.push((self.fauna.birth + COLUMNS, "au sud"));
        }
        let home = self.provinces[self.fauna.birth].biome;
        around.retain(|(p, _)| self.provinces[*p].land > 0);
        around.sort_by_key(|(p, _)| {
            let there = &self.provinces[*p];
            (there.biome == home, -there.land)
        });
        around.truncate(2);
        around
    }
}

fn main() {
    let mut words = std::env::args().skip(1);
    let key = words.next().unwrap_or_else(|| SITE_KEYS[0].to_owned());
    let rank = SITE_KEYS.iter().position(|known| *known == key);
    let place = PLACES[rank.expect("un lieu de naissance connu")];
    let mut seed = |default: u64| match words.next() {
        Some(text) => text.parse().expect("une graine est un nombre entier"),
        None => default,
    };
    let seeds = [seed(1), seed(2)];
    let file = words.next().map_or_else(
        || Path::new(env!("CARGO_MANIFEST_DIR")).join("../../out/qui-vit-ou.md"),
        PathBuf::from,
    );
    let key = key.as_str();
    let games = std::thread::scope(|scope| {
        seeds
            .map(|seed| scope.spawn(move || Game::new(seed, key)))
            .map(|thread| thread.join().expect("une carte"))
    });
    let text = report(&games, place).expect("écrire dans un texte ne peut pas échouer");
    println!("{text}");
    if let Some(folder) = file.parent() {
        std::fs::create_dir_all(folder).expect("créer le dossier");
    }
    std::fs::write(&file, text).expect("écrire la page");
}

fn report(games: &[Game; 2], place: &str) -> Result<String, std::fmt::Error> {
    let mut out = String::new();
    writeln!(out, "# Qui vit où ?\n")?;
    writeln!(
        out,
        "**La planète est tirée au hasard, elle aussi. Les lieux de naissance changeront encore une \
         fois de place.**\n"
    )?;
    writeln!(
        out,
        "Deux parties, au même endroit : {place}. Personne n'a choisi ces bêtes : le hasard de la \
         partie et le climat décident.\n\n\
         - Au départ, nous pesons {} kg.\n\
         - Une lettre désigne une espèce. La même lettre chez la voisine : la même espèce y vit. Les lettres repartent de A à la seconde partie.\n\
         - Quand on approche : en marchant, de jour, sans l'attaquer.\n",
        PLAYER_G / 1_000
    )?;
    for (rank, game) in ["Première", "Seconde"].into_iter().zip(games) {
        writeln!(out, "## {rank} partie (graine {})\n", game.fauna.seed)?;
        writeln!(out, "{}\n", game.place)?;
        // Les espèces déjà montrées ; leur rang donne leur lettre.
        let mut shown: Vec<u32> = Vec::new();
        let home = (game.fauna.birth, "Là où l'on naît, et tout autour");
        for (province, title) in [home].into_iter().chain(game.neighbours()) {
            let title = match province {
                _ if title == home.1 => title.to_owned(),
                _ => format!("La voisine, {title}"),
            };
            writeln!(
                out,
                "**{title} : {}**\n",
                landscape(&game.provinces[province])
            )?;
            writeln!(
                out,
                "| | Masse | Mange | Caractère | Quand on approche |\n|---|---|---|---|---|"
            )?;
            let mut living: Vec<&Species> = game.fauna.living_in(province).collect();
            living.sort_by_key(|s| s.traits(s.start, PLAYER_G).size);
            for species in living {
                writeln!(out, "| {} |", row(species, &mut shown))?;
            }
            writeln!(out)?;
        }
        writeln!(out, "**Ailleurs, une bête par paysage**\n")?;
        writeln!(
            out,
            "| Paysage | | Masse | Mange | Caractère | Quand on approche |\n|---|---|---|---|---|---|"
        )?;
        for (biome, name) in (0..).zip(BIOMES) {
            let here = || game.fauna.species.iter().filter(|s| s.habitat == biome);
            let fresh = here().find(|s| !shown.contains(&s.number));
            if let Some(species) = fresh.or_else(|| here().next()) {
                writeln!(out, "| {name} | {} |", row(species, &mut shown))?;
            }
        }
        writeln!(out)?;
    }
    Ok(out)
}

/// Climat du point même, qui n'est pas la moyenne de sa province, mer et altitude.
fn whereabouts(world: &WorldMap, at: Vec2) -> String {
    let climate = world.climate_at(at);
    let half = if at.y < CELL_MM * CELLS_DEEP as i32 / 2 {
        "nord"
    } else {
        "sud"
    };
    let (row, column) = (cell_at(at) / CELLS_WIDE, cell_at(at) % CELLS_WIDE);
    let nearest = (0..world.waters().len())
        .filter(|cell| world.waters()[*cell] == Water::Sea)
        .map(|cell| {
            let across = column.abs_diff(cell % CELLS_WIDE);
            let across = across.min(CELLS_WIDE - across);
            across.pow(2) + row.abs_diff(cell / CELLS_WIDE).pow(2)
        })
        .min()
        .expect("une planète a une mer");
    let away_m = nearest.isqrt() * CELL_MM as usize / 1_000;
    let sea = if away_m < 1_000 {
        format!("au bord de la mer (à {} m)", away_m / 50 * 50)
    } else {
        format!(
            "à l'intérieur des terres (la mer est à {} km)",
            (away_m + 500) / 1_000
        )
    };
    format!(
        "Cette fois, ce lieu est dans la moitié {half} de la planète, {sea}, à {} m d'altitude. \
         Sur place : {}, {} °C.",
        world.altitude_mm(at) / 1_000,
        BIOMES[climate.biome as usize].to_lowercase(),
        climate.temperature * 8 / 10 - 20
    )
}

fn landscape(province: &Province) -> String {
    format!(
        "{}, {} °C en moyenne",
        BIOMES[usize::from(province.biome)].to_lowercase(),
        province.temperature * 8 / 10 - 20
    )
}

fn row(species: &Species, shown: &mut Vec<u32>) -> String {
    let rank = shown.iter().position(|number| *number == species.number);
    let rank = rank.unwrap_or_else(|| {
        shown.push(species.number);
        shown.len() - 1
    });
    let mass = mass_g(species.traits(species.start, PLAYER_G).size);
    format!(
        "{} | {} kg | {} | {} | {}",
        char::from(b'A' + (rank % 26) as u8),
        (mass + 500) / 1_000,
        match species.diet {
            Diet::Grazer => "de l'herbe",
            Diet::SmallPrey => "des graines (petite proie)",
            Diet::Hunter => "ce qu'elle chasse",
            Diet::Scavenger => "des bêtes mortes",
            Diet::Omnivore => "de tout",
        },
        match species.temperament {
            Temperament::Fearful => "craintive",
            Temperament::Territorial => "défend son coin",
            Temperament::Hunting => "chasseuse",
            Temperament::Sociable => "sociable",
        },
        approach(species)
    )
}

/// Ce qu'elle fait à 12 m, puis à 5 m où elle nous entend ; et la nuit, si cela change.
fn approach(species: &Species) -> String {
    let acts = |night: bool| {
        let [far, near] = [12_000, 5_000].map(|distance_mm| {
            let scene = Scene {
                distance_mm,
                heard: distance_mm <= STEPS_HEARD_MM,
                night,
                ..Scene::default()
            };
            act(react(species.temperament, species.start, 0, &scene))
        });
        if far == near {
            far.to_owned()
        } else {
            format!("{far}, puis {near}")
        }
    };
    let (day, night) = (acts(false), acts(true));
    if day == night {
        day
    } else {
        format!("{day} ; la nuit, {night}")
    }
}

fn act(reaction: Reaction) -> &'static str {
    match reaction {
        Reaction::Ignore => "nous ignore",
        Reaction::Approach => "vient voir",
        Reaction::Threaten => "menace",
        Reaction::Charge => "charge",
        Reaction::Hunt => "nous chasse",
        Reaction::Flee => "s'enfuit",
    }
}
