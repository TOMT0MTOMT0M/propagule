//! Sixty real faunas, drawn by `core_sim::fauna` on twenty real planets, three birthplaces each.
//! Written by `core_sim/examples/land_faunas.rs`, which gives the command. The first line says what drew
//! them: `V <PLANET_VERSION> <FAUNA_VERSION> <player's mass in grams>`; `core_sim/tests/land_faunas.rs`
//! fails when it is out of date. `LAND_FAUNAS=<file>` reads others instead, for other players.

use eco_sim::land::{Country, Diet, Floor, Ground, Settler};

pub const DIETS: [Diet; 5] = [
    Diet::Grazer,
    Diet::SmallPrey,
    Diet::Hunter,
    Diet::Scavenger,
    Diet::Omnivore,
];

/// Species drawn where nothing can feed one whole beast, so gone from the first day: planet, seed,
/// species. A fault of the draw, listed in the limits of `docs/systemes/especes-du-monde.md`.
#[allow(dead_code)]
pub const TOO_BIG_FOR_THEIR_ISLET: [(u64, u64, u32); 1] = [(19, 19, 15)];

#[derive(Clone)]
pub struct Fauna {
    pub planet: u64,
    pub seed: u64,
    pub grounds: Vec<Ground>,
    pub settlers: Vec<Settler>,
}

#[allow(dead_code)]
impl Fauna {
    pub fn country(&self) -> Country {
        Country::found(self.seed, &self.grounds, &self.settlers).expect("a real fauna")
    }

    /// The province where the player is born: the only one with companions.
    pub fn birth(&self) -> usize {
        let kept = self.settlers.iter().fold(0, |set, s| set | s.kept);
        kept.trailing_zeros() as usize
    }

    /// Every species in every province it was drawn in.
    pub fn homes(&self) -> Vec<(u32, usize)> {
        let lives = |s: usize, p: usize| (self.settlers[s].range >> p) & 1 == 1;
        (0..self.settlers.len())
            .flat_map(|s| (0..self.grounds.len()).map(move |p| (s, p)))
            .filter(|&(s, p)| lives(s, p))
            .map(|(s, p)| (s as u32, p))
            .collect()
    }

    pub fn living_in(&self, province: usize) -> Vec<u32> {
        let homes = self.homes().into_iter();
        homes.filter(|h| h.1 == province).map(|h| h.0).collect()
    }
}

pub fn faunas() -> Vec<Fauna> {
    let text = std::env::var("LAND_FAUNAS").map_or_else(
        |_| include_str!("faunas.txt").to_owned(),
        |path| std::fs::read_to_string(path).expect("a readable file of faunas"),
    );
    let mut all: Vec<Fauna> = Vec::new();
    for line in text.lines() {
        let mut words = line.split_whitespace();
        let kind = words.next().unwrap_or_default();
        let words: Vec<&str> = words.collect();
        let int = |at: usize| words[at].parse::<i32>().expect("a number");
        let small = |at: usize| words[at].parse::<u8>().expect("a small number");
        let set = |at: usize| u32::from_str_radix(words[at], 16).expect("a set of provinces");
        match kind {
            "V" => {}
            "F" => all.push(Fauna {
                planet: int(0) as u64,
                seed: int(1) as u64,
                grounds: Vec::new(),
                settlers: Vec::new(),
            }),
            "P" => all.last_mut().expect("a fauna").grounds.push(Ground {
                land: int(0),
                temperature: int(1),
                water: int(2),
                light: int(3),
                next: set(4),
                floor: if int(5) == 1 {
                    Floor::Full
                } else {
                    Floor::Quarry
                },
            }),
            "S" => all.last_mut().expect("a fauna").settlers.push(Settler {
                diet: DIETS[usize::from(small(0))],
                size: small(1),
                speed: small(2),
                defence: small(3),
                tempo: small(4),
                flesh: small(5),
                light: small(6),
                range: set(7),
                kept: set(8),
            }),
            _ => panic!("unknown line: {line}"),
        }
    }
    all
}
