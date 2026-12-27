//! Donne à une planète le volcan ou le fossé qui manque à un lieu de naissance (spec 017, règle 15).
//!
//! Deux lieux seulement dépendent d'un accident de la croûte : les Cheminées, d'un volcan sur une
//! côte froide, et le lac nommé, d'un fossé sous les tropiques. Plutôt que d'attendre un tirage
//! heureux, on en pose un là où la géologie l'admet : le volcan derrière une fosse, à distance d'arc,
//! le fossé au cœur calme d'un continent. Leurs règles restent celles de `births.rs`.

use super::births::{Lands, LAKE_RANK, VENTS_RANK};
use super::climate::Weather;
use super::grid::{disc, distance_to, CELLS, CELL_MM};
use super::relief::Continents;
use super::tectonics::{apart, carve, light_rift, tear, Margin};
use crate::Rng;

/// Distance (centièmes de case) d'un volcan d'arc à sa fosse.
const ARC: std::ops::RangeInclusive<i32> = 800..=4_000;
/// Volcans posés au plus, et leur écart, celui des arcs (cases).
const VENTS: usize = 3;
const VENT_GAP: i32 = 44;
/// Part volcanique des terres (millièmes) sous laquelle on rallume les arcs, et celle qu'on vise.
const LIVELY: (usize, usize) = (10, 14);
/// Arrière d'une fosse où montent les volcans (centièmes de case), et leur écart serré (cases).
const BEHIND: std::ops::RangeInclusive<i32> = 1_000..=1_900;
const ARC_GAP: i32 = 26;
/// Départs de fossé essayés, lignes comparées, et cases favorables exigées sur la meilleure.
const STARTS: usize = 4_000;
const LINES: usize = 40;
const FAIR: usize = 24;
/// Avant que ses épaules se lèvent, le pays d'un fossé est plus chaud d'environ 4 °C.
const WARM: std::ops::RangeInclusive<i32> = 240..=305;
const WET: i32 = 540;
/// Écart entre le fossé neuf et les anciens, et marge à la mer (cases).
const RIFT_GAP: i32 = 60;
const INLAND: i32 = 20;

/// Allume quelques volcans d'arc sur une côte froide au bord d'une eau profonde.
pub fn light_vents(world: &mut Continents, weather: &Weather, rng: &mut Rng) -> bool {
    let trench = distance_to(|at| matches!(world.margin[at], Margin::Over | Margin::Under));
    let lands = Lands::read(world, weather);
    // Le lieu est au pied du cône : il lui faut sa côte de là, pas du cratère.
    let vents: Vec<bool> = (0..CELLS).map(|cell| lands.could_vent(cell)).collect();
    let room = |cell: usize| {
        let foot = disc(cell, 4).filter(|&(near, far)| far >= 12 && vents[near]);
        world.reach[cell] > 4 * CELL_MM && foot.count() >= 6
    };
    let mut sites: Vec<(i32, usize)> = (0..CELLS)
        .filter(|&cell| ARC.contains(&trench[cell]) && room(cell))
        .map(|cell| (lands.taste(VENTS_RANK, cell), cell))
        .collect();
    sites.sort_unstable();
    let mut lit = 0;
    for (_, cell) in sites {
        if lit < VENTS && apart(&world.volcanoes, cell, VENT_GAP) {
            world.volcanoes.push((cell, rng.range(6, 8)));
            lit += 1;
        }
    }
    lit > 0
}

/// Rallume les arcs d'une planète trop calme pour que ses volcans fassent un biome.
pub fn wake_arcs(world: &mut Continents, rng: &mut Rng) {
    let land = world.land.iter().filter(|&&dry| dry).count();
    let covered = |volcanoes: &[(usize, i32)]| -> usize {
        let mut under = vec![false; CELLS];
        for &(center, wide) in volcanoes {
            disc(center, wide).for_each(|(near, _)| under[near] = world.land[near]);
        }
        under.iter().filter(|&&hot| hot).count() * 1_000 / land.max(1)
    };
    if covered(&world.volcanoes) >= LIVELY.0 {
        return;
    }
    let trench = distance_to(|at| matches!(world.margin[at], Margin::Over | Margin::Under));
    let behind = |&at: &usize| world.main[at] && BEHIND.contains(&trench[at]);
    let sites: Vec<usize> = (0..CELLS).filter(behind).collect();
    let mut volcanoes = world.volcanoes.clone();
    for _ in 0..if sites.is_empty() { 0 } else { STARTS } {
        let at = sites[rng.below(sites.len() as u32) as usize];
        if apart(&volcanoes, at, ARC_GAP) {
            volcanoes.push((at, rng.range(5, 8)));
            if covered(&volcanoes) >= LIVELY.1 {
                break;
            }
        }
    }
    world.volcanoes = volcanoes;
}

/// Ouvre un fossé, avec ses volcans, dans un intérieur calme, chaud et humide. Le climat est à
/// refaire ensuite : ses épaules sont plus fraîches.
pub fn open_rift(world: &mut Continents, weather: &Weather, rng: &mut Rng) -> bool {
    let old = {
        let mut old = vec![false; CELLS];
        world.rifts.iter().flatten().for_each(|&at| old[at] = true);
        distance_to(|at| old[at])
    };
    let calm = |at: usize| {
        world.calm[at] && world.main[at] && world.reach[at] > 0 && old[at] > RIFT_GAP * 100
    };
    let fair = |at: usize| {
        WARM.contains(&weather.temperature[at])
            && weather.water[at] >= WET
            && world.reach[at] > INLAND * CELL_MM
    };
    let starts: Vec<usize> = (0..CELLS).filter(|&at| calm(at) && fair(at)).collect();
    if starts.is_empty() {
        return false;
    }
    let mut best: (usize, Vec<usize>) = (0, Vec::new());
    let mut lines = 0;
    for _ in 0..STARTS {
        let start = starts[rng.below(starts.len() as u32) as usize];
        let Some(line) = tear(start, &calm, rng) else {
            continue;
        };
        // Les deux bouts se perdent : seul le milieu porte un lac.
        let middle = &line[line.len() / 6..line.len() * 5 / 6];
        let score = middle.iter().filter(|&&at| fair(at)).count();
        if score > best.0 {
            best = (score, line);
        }
        lines += 1;
        if lines == LINES {
            break;
        }
    }
    let (score, line) = best;
    if score < FAIR {
        return false;
    }
    light_rift(&line, &mut world.volcanoes, rng);
    let land = world.land.clone();
    carve(
        &mut world.real,
        std::slice::from_ref(&line),
        &|at| land[at],
        rng,
    );
    world.rifts.push(line);
    true
}

/// Ce que cette planète peut recevoir : les seuls lieux qui tiennent à un accident de la croûte.
pub fn mendable(ranks: &[usize]) -> bool {
    !ranks.is_empty() && ranks.iter().all(|r| [LAKE_RANK, VENTS_RANK].contains(r))
}
