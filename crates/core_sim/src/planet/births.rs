//! Les dix lieux de naissance, posés par règle (spec 017, règle 15).
//!
//! Chaque lieu a ses exigences, dures, et ses préférences. On relève d'abord toutes les cases qui
//! tiennent les exigences d'un lieu, puis on cherche dix cases bien réparties. Si un lieu n'a aucune
//! place, `mend.rs` tente de lui donner son volcan ou son fossé ; sinon la planète est refusée
//! (`map.rs`). La carte de secours seule relâche une exigence, celle qui manque : [`Lands::loosen`].

use super::biome::{from_climate, Biome};
use super::climate::Weather;
use super::cones::foot;
use super::flow::Flow;
use super::grid::{disc, distance_to, gap, CELLS, CELL_MM, COLUMNS, DIAGONAL_MM, ROWS};
use super::height::Ground;
use super::relief::Continents;
use super::shore::groups;
use super::view::{best, beyond, line, shifted, Eyes, Glimpse, Subject};
use super::water::{deltas, NAMED_RADIUS};
use super::{center_of, Water, WorldMap};
use creature_core::cell::angle::{cos, sin, UNIT};

/// Rang des Cheminées.
pub const VENTS_RANK: usize = 3;
/// Rang du Lac à Deux Eaux dans [`crate::sites::SITE_KEYS`].
pub const LAKE_RANK: usize = 8;
/// Rang de l'Anneau Muet.
pub const RING_RANK: usize = 9;

/// Les cases des dix lieux, dans l'ordre de [`crate::sites::SITE_KEYS`], et l'axe du lac nommé.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Births {
    pub cells: [usize; 10],
    pub lake: Vec<usize>,
    /// Centre du lac rond de l'Anneau Muet.
    pub crater: usize,
    /// Le sujet de chaque lieu, et la case où il est.
    pub views: [(Subject, usize); 10],
}

/// Ce qu'un lieu exige en plus du climat, de la côte et du biome. Longueurs en cases de 48 m.
#[derive(Clone, Copy, Debug)]
enum Need {
    /// Glacier ou calotte à moins de tant de cases.
    IceWithin(i32),
    /// Volcan entre tant et tant de cases.
    Volcano(i32, i32),
    /// Au pied du cône d'un volcan, sur son socle.
    OnVolcano,
    /// Fond de fossé assez long, à côté, pour y tenir le lac nommé.
    RiftLake,
    /// Mer entourée de terres : part (%) des directions fermées à moins de 3 km.
    Closed(i32),
    /// Au fond d'une baie, pas sur un cap : part (%) de terre à moins de 16 cases.
    Bay(i32),
    /// Pays bas : les trois quarts des terres, à moins de 8 cases, sous tant de mètres.
    Low(i32),
    /// Vieux bouclier : ni volcan à moins de tant de cases, ni montagne autour.
    Shield(i32),
    /// Mer profonde devant la côte : un fond d'autant de mètres à moins de tant de cases.
    DeepSea(i32, i32),
    /// Mer peu profonde devant la côte : aucun fond de plus de tant de mètres à moins de 9 cases.
    ShoalSea(i32),
    /// Embouchure d'un cours d'eau d'un tel débit à moins de tant de cases.
    Mouth(i32, i32),
    /// Dans un delta.
    Delta,
    /// Roche au moins aussi dure.
    Rock(i32),
    /// Vraies collines : dénivelé (m) à moins de 10 cases, et un lieu à flanc, pas au fond.
    Hills(i32, i32),
    /// En creux : pays alentour plus haut d'autant de mètres.
    Hollow(i32),
}

/// Un lieu : température (dixièmes de °C), eau (millièmes), distance à la côte (cases), biomes qu'on
/// y trouve, exigences, puis la température et l'eau préférées.
struct Rule {
    warmth: (i32, i32),
    water: (i32, i32),
    coast: (i32, i32),
    biomes: &'static [Biome],
    needs: &'static [Need],
    /// Ce qu'on doit voir en y naissant.
    view: Subject,
    ideal: (i32, i32),
}

/// Un lieu par ligne, dans l'ordre de [`crate::sites::SITE_KEYS`].
#[rustfmt::skip]
const RULES: [Rule; 10] = [
    // low_streets : ville noyée, côte abritée, douce et humide, près d'une grande embouchure.
    Rule { view: Subject::Sea, warmth: (152, 210), water: (530, 1_000), coast: (2, 7), ideal: (180, 660),
        biomes: &[Biome::TemperateForest, Biome::Coast], needs: &[Need::Closed(62), Need::Bay(70), Need::Low(18), Need::Volcano(20, 2_000), Need::Mouth(1_500, 14)] },
    // meltwater_pool : là où un glacier ou une calotte fond.
    Rule { view: Subject::Ice, warmth: (-125, 0), water: (200, 1_000), coast: (6, 400), ideal: (-20, 500),
        biomes: &[Biome::Tundra, Biome::Ice], needs: &[Need::IceWithin(6)] },
    // red_pit : collines sèches de roche dure, à plus d'un kilomètre de la mer.
    Rule { view: Subject::Slope, warmth: (142, 192), water: (225, 500), coast: (22, 400), ideal: (170, 350),
        biomes: &[Biome::Maquis, Biome::Grassland], needs: &[Need::Rock(600), Need::Hills(70, 250)] },
    // chimneys : côte volcanique froide, au bord d'une eau profonde.
    Rule { view: Subject::Volcano, warmth: (-60, 80), water: (0, 1_000), coast: (3, 7), ideal: (20, 600),
        biomes: &[Biome::Volcanic], needs: &[Need::OnVolcano, Need::DeepSea(40, 25)] },
    // brine : terre polaire sèche et glacée, en creux, près de la côte.
    Rule { view: Subject::Ice, warmth: (-260, -112), water: (0, 450), coast: (4, 14), ideal: (-145, 250),
        biomes: &[Biome::Ice], needs: &[Need::Hollow(5)] },
    // sunken_marsh : delta affaissé, chaud et humide.
    Rule { view: Subject::Mouth, warmth: (220, 282), water: (560, 1_000), coast: (3, 9), ideal: (250, 760),
        biomes: &[Biome::Marsh], needs: &[Need::Delta] },
    // white_lagoon : côte désertique et chaude, eau peu profonde.
    Rule { view: Subject::Sea, warmth: (222, 320), water: (0, 195), coast: (3, 6), ideal: (260, 90),
        biomes: &[Biome::Desert, Biome::Coast], needs: &[Need::ShoalSea(8)] },
    // iridescent_slick : rive basse et aride d'une mer intérieure ou d'un golfe fermé.
    Rule { view: Subject::Sea, warmth: (120, 180), water: (0, 290), coast: (3, 6), ideal: (150, 190),
        biomes: &[Biome::Desert, Biome::Grassland, Biome::Coast], needs: &[Need::Closed(72), Need::Low(25)] },
    // two_water_lake : grand lac d'un fossé, chaud et humide, près d'un volcan.
    Rule { view: Subject::Lake, warmth: (198, 275), water: (490, 1_000), coast: (12, 400), ideal: (240, 700),
        biomes: &[Biome::Rainforest, Biome::TemperateForest, Biome::Savanna],
        needs: &[Need::RiftLake, Need::Volcano(10, 24)] },
    // silent_ring : intérieur froid et isolé, vieux bouclier.
    Rule { view: Subject::Lake, warmth: (52, 90), water: (0, 1_000), coast: (40, 400), ideal: (70, 450),
        biomes: &[Biome::TemperateForest, Biome::Grassland], needs: &[Need::Shield(40)] },
];

/// Écart entre deux lieux : 3 km, et 5 km autour de l'Anneau Muet.
const APART: i32 = 63;
const ALONE: i32 = 105;
/// Pas de grappe : trois lieux au plus dans un tel rayon (6 km), celui du centre compris.
const CLUSTER: i32 = 125;
/// Places gardées par lieu, et leur écart.
const PLACES: usize = 40;
const SPACED: i32 = 12;

/// Ce qu'on sait d'une planète avant son relief.
pub struct Lands<'a> {
    world: &'a Continents,
    weather: &'a Weather,
    ice: Vec<i32>,
    fire: Vec<i32>,
    rift: Vec<i32>,
    /// Mers sans issue vers l'océan.
    inland: Vec<bool>,
    /// Exigences relâchées de chaque lieu, un bit chacune : [`WARMTH`] et suivants.
    loose: [u16; 10],
}

/// Bits d'une exigence relâchée ; celles de [`Rule::needs`] suivent, dans leur ordre.
const WARMTH: u16 = 1;
const WATER: u16 = 2;
const COAST: u16 = 4;
const BIOMES: u16 = 8;
const VIEW: u16 = 16;
const FIRST_NEED: u32 = 5;

/// D'un lieu à son sujet, au plus, en cases : 150 m environ, moins la moitié d'une case.
const NEAR: i32 = 4;
/// Ce dont un versant domine le lieu, et un cône : assez pour fermer l'horizon.
const RISE_MM: i32 = 15_000;
const CONE_MM: i32 = 25_000;
/// Débit d'une grande embouchure.
const GREAT_FLOW: i32 = 4_000;
/// Lac rond de l'Anneau Muet : distance du lieu à son centre (cases).
const CRATER_AWAY: i32 = 6;
/// Jusqu'où l'on doit voir le sujet, en mètres : l'eau et la glace, puis ce qui se dresse.
const SIGHT: i32 = 185;
const FAR_SIGHT: i32 = 235;
/// Cases du sujet essayées au plus.
const GLANCES: usize = 12;

/// Le relief et les eaux, bruts ou finis.
pub struct Terrain<'a> {
    pub height: &'a [i32],
    pub hard: &'a [i32],
    mouths: Vec<(usize, i32)>,
    deltas: Vec<(usize, i32)>,
    /// Avant les lieux, on exige un peu plus : poser un lieu change un peu le sol et les eaux.
    draft: bool,
}

impl<'a> Terrain<'a> {
    pub fn deltas(&self) -> &[(usize, i32)] {
        &self.deltas
    }

    pub fn read(
        world: &Continents,
        height: &'a [i32],
        hard: &'a [i32],
        flow: &Flow,
        discharge: &[i32],
    ) -> Terrain<'a> {
        let mouth = |&cell: &usize| {
            world.land[cell] && !world.land[flow.receiver[cell] as usize] && discharge[cell] > 800
        };
        Terrain {
            height,
            hard,
            mouths: super::grid::INNER
                .filter(mouth)
                .map(|cell| (cell, discharge[cell]))
                .collect(),
            deltas: deltas(world, flow, discharge, height),
            draft: false,
        }
    }

    /// Les mêmes embouchures, lues sur les tableaux de la carte finie.
    pub fn moved<'b>(self) -> impl FnOnce(&'b [i32], &'b [i32]) -> Terrain<'b> {
        let (mouths, deltas, draft) = (self.mouths, self.deltas, self.draft);
        move |height, hard| Terrain {
            height,
            hard,
            mouths,
            deltas,
            draft,
        }
    }

    pub fn draft(self) -> Terrain<'a> {
        Terrain {
            draft: true,
            ..self
        }
    }
}

/// De combien `value` sort de ses bornes.
fn out((low, high): (i32, i32), value: i32) -> i32 {
    (low - value).max(value - high).max(0)
}

impl<'a> Lands<'a> {
    /// Ce que [`Lands::loosen`] relâche aux Cheminées quand seul le volcan manque.
    #[cfg(test)]
    pub const VOLCANO_ONLY: u16 = 1 << FIRST_NEED | BIOMES | VIEW;

    pub fn read(world: &'a Continents, weather: &'a Weather) -> Lands<'a> {
        let mut seeds = [vec![false; CELLS], vec![false; CELLS], vec![false; CELLS]];
        world.volcanoes.iter().for_each(|v| seeds[0][v.0] = true);
        world
            .rifts
            .iter()
            .flatten()
            .for_each(|&c| seeds[1][c] = true);
        for sea in groups(|cell| !world.land[cell]) {
            if sea
                .iter()
                .all(|&cell| (2..ROWS - 2).contains(&(cell / COLUMNS)))
            {
                sea.iter().for_each(|&cell| seeds[2][cell] = true);
            }
        }
        let [fire, rift, inland] = seeds;
        Lands {
            world,
            weather,
            ice: distance_to(|cell| {
                world.land[cell]
                    && from_climate(weather.temperature[cell], weather.water[cell]) == Biome::Ice
            }),
            fire: distance_to(|cell| fire[cell]),
            rift: distance_to(|cell| rift[cell]),
            inland,
            loose: [0; 10],
        }
    }

    /// Lieux sans aucune place, relief non compté.
    pub fn missing(&self) -> Vec<usize> {
        let none = |&rank: &usize| !(0..CELLS).any(|cell| self.fits(rank, None, cell));
        (0..10).filter(none).collect()
    }

    /// La case tient-elle toutes les exigences du lieu ? Sans relief, celles qui en dépendent
    /// passent.
    pub fn fits(&self, rank: usize, ground: Option<&Terrain>, cell: usize) -> bool {
        let rule = &RULES[rank];
        let loose = |bit: u16| self.loose[rank] & bit != 0;
        let far = self.world.reach[cell] / CELL_MM;
        self.world.main[cell]
            && (40..ROWS - 40).contains(&(cell / COLUMNS))
            && far >= 3
            && (loose(COAST) || out(rule.coast, far) == 0)
            && (loose(WARMTH) || out(rule.warmth, self.weather.temperature[cell]) == 0)
            && (loose(WATER) || out(rule.water, self.weather.water[cell]) == 0)
            && (loose(BIOMES) || self.expects(rule, cell))
            && self.needs(rank).all(|need| self.holds(need, ground, cell))
            && (rank != LAKE_RANK || self.lake_of(cell).is_some())
            && (loose(VIEW) || self.aim(rank, ground, cell).is_some())
    }

    /// Une place pour les Cheminées, s'il y avait un volcan.
    pub fn could_vent(&self, cell: usize) -> bool {
        let rule = &RULES[VENTS_RANK];
        self.world.main[cell]
            && (40..ROWS - 40).contains(&(cell / COLUMNS))
            && out(rule.coast, self.world.reach[cell] / CELL_MM) == 0
            && out(rule.warmth, self.weather.temperature[cell]) == 0
            && self
                .needs(VENTS_RANK)
                .all(|need| matches!(need, Need::OnVolcano) || self.holds(need, None, cell))
    }

    /// Les exigences d'un lieu, sans celles qu'on a relâchées.
    fn needs(&self, rank: usize) -> impl Iterator<Item = Need> + '_ {
        let kept =
            move |&(k, _): &(usize, &Need)| self.loose[rank] >> (FIRST_NEED + k as u32) & 1 == 0;
        let needs = RULES[rank].needs.iter().enumerate();
        needs.filter(kept).map(|(_, &need)| need)
    }

    /// Relâche une seule exigence de plus d'un lieu sans place : la première qui lui en donne une,
    /// ou, si aucune ne suffit, toutes l'une après l'autre. Rend faux s'il n'y a rien à relâcher.
    pub fn loosen(
        &mut self,
        rank: usize,
        ground: Option<&Terrain>,
        banned: &[(usize, usize)],
    ) -> bool {
        let needs = RULES[rank].needs.iter().enumerate().map(|(k, need)| {
            // Le biome de ces lieux vient de l'exigence elle-même.
            let own = matches!(need, Need::OnVolcano | Need::Delta);
            1 << (FIRST_NEED + k as u32) | if own { BIOMES | VIEW } else { 0 }
        });
        let before = self.loose[rank];
        // Le sujet d'abord : le reste de la règle tient alors.
        let bits: Vec<u16> = [VIEW]
            .into_iter()
            .chain(needs)
            .chain([WATER | BIOMES, WARMTH | BIOMES, COAST])
            .filter(|bit| before & bit != *bit)
            .collect();
        let mut all = before;
        for bit in &bits {
            self.loose[rank] = before | bit;
            if self.has_place(rank, ground, banned) {
                return true;
            }
        }
        for bit in &bits {
            all |= bit;
            self.loose[rank] = all;
            if self.has_place(rank, ground, banned) {
                return true;
            }
        }
        !bits.is_empty()
    }

    /// Les exigences relâchées de chaque lieu ; zéro quand sa règle tient.
    pub fn loosened(&self) -> [u16; 10] {
        self.loose
    }

    fn has_place(&self, rank: usize, ground: Option<&Terrain>, banned: &[(usize, usize)]) -> bool {
        (0..CELLS).any(|cell| self.fits(rank, ground, cell) && !tried(banned, rank, cell))
    }

    /// Le climat donne-t-il un biome du lieu ? Le marais, le littoral et le volcan viennent du
    /// relief : on les vérifie une fois la carte finie.
    fn expects(&self, rule: &Rule, cell: usize) -> bool {
        let plain = from_climate(self.weather.temperature[cell], self.weather.water[cell]);
        let special = [Biome::Marsh, Biome::Volcanic].contains(&rule.biomes[0]);
        special || rule.biomes.contains(&plain) && self.fire[cell] > 1_000
    }

    fn holds(&self, need: Need, ground: Option<&Terrain>, cell: usize) -> bool {
        let world = self.world;
        let sea = |far: i32| disc(cell, far).filter(|&(near, _)| !world.land[near]);
        let raw = |test: &dyn Fn(&Terrain) -> bool| ground.is_none_or(test);
        let bed = |near: usize| ground.map_or(world.bed[near], |ground| ground.height[near]);
        match need {
            Need::IceWithin(most) => self.ice[cell] <= most * 100,
            Need::Volcano(least, most) => (least * 100..=most * 100).contains(&self.fire[cell]),
            Need::OnVolcano => world
                .volcanoes
                .iter()
                .any(|&(center, wide)| on_apron(cell, center, wide)),
            Need::RiftLake => (700..=1_100).contains(&self.rift[cell]),
            Need::Closed(least) => self.closure(cell) >= least,
            Need::Bay(least) => {
                let (mut dry, mut all) = (0, 0);
                for (near, _) in disc(cell, 16) {
                    dry += i32::from(world.land[near]);
                    all += 1;
                }
                dry * 100 >= all * least
            }
            Need::Low(most) => raw(&|ground| {
                // `level_places` abaisse le pays des lieux qui le veulent bas.
                let most = if ground.draft { most * 3 / 2 } else { most };
                let (mut low, mut all) = (0, 0);
                for (near, _) in disc(cell, 8).filter(|&(near, _)| world.land[near]) {
                    low += i32::from(ground.height[near] <= most * 1_000);
                    all += 1;
                }
                low * 4 >= all * 3
            }),
            Need::Shield(least) => {
                // Le pays d'un volcan déborde jusqu'à 1,75 fois son rayon : il reste à 30 cases.
                let off = |&(at, wide): &(usize, i32)| gap(cell, at) * 4 > 120 + wide * 7;
                self.fire[cell] >= least * 100
                    && world.volcanoes.iter().all(off)
                    && disc(cell, 14).all(|(near, _)| world.real[near] < 1_000)
            }
            Need::DeepSea(least, far) => sea(far).any(|(near, _)| bed(near) <= -least * 1_000),
            Need::ShoalSea(most) => sea(9).all(|(near, _)| bed(near) >= -most * 1_000),
            Need::Mouth(flow, most) => raw(&|ground| {
                let flow = if ground.draft { flow * 3 / 2 } else { flow };
                let near = |&(mouth, much): &(usize, i32)| much >= flow && gap(cell, mouth) <= most;
                ground.mouths.iter().any(near)
            }),
            Need::Delta => raw(&|ground| {
                let part = if ground.draft { 7 } else { 10 };
                let near = |&(mouth, wide): &(usize, i32)| gap(cell, mouth) * 10 <= wide * part;
                ground.deltas.iter().any(near)
            }),
            Need::Rock(least) => raw(&|ground| ground.hard[cell] >= least),
            Need::Hills(least, most) => raw(&|ground| {
                let (mut low, mut high) = (i32::MAX, 0);
                for (near, _) in disc(cell, 10) {
                    low = low.min(ground.height[near]);
                    high = high.max(ground.height[near]);
                }
                let above = ground.height[cell] - low;
                (least * 1_000..=most * 1_000).contains(&(high - low)) && above >= 10_000
            }),
            Need::Hollow(least) => raw(&|ground| {
                let (mut sum, mut count) = (0, 0);
                for (near, far) in disc(cell, 14) {
                    if far > 36 && world.land[near] {
                        sum += ground.height[near] / 100;
                        count += 1;
                    }
                }
                let here = ground.height[cell] / 100;
                let least = if ground.draft { least + 5 } else { least };
                count > 0 && sum / count - here >= least * 10
            }),
        }
    }

    /// Part (%) des directions où, depuis la mer la plus proche, une terre ferme l'horizon à moins
    /// de 3 km. Une côte droite en ferme la moitié.
    fn closure(&self, cell: usize) -> i32 {
        const RAYS: i32 = 48;
        let land = &self.world.land;
        let shore = disc(cell, 9).filter(|&(near, _)| !land[near]);
        let Some((_, start)) = shore.map(|(near, far)| (far, near)).min() else {
            return 0;
        };
        if self.inland[start] {
            return 100;
        }
        // Un peu au large, pour que la rive elle-même ne cache pas tout.
        let (dx, dy) = (
            super::grid::column_gap(cell % COLUMNS, start % COLUMNS),
            (start / COLUMNS) as i32 - (cell / COLUMNS) as i32,
        );
        let (x, y) = (
            (cell % COLUMNS) as i32 + dx * 2,
            (cell / COLUMNS) as i32 + dy * 2,
        );
        let blocked = |ray: &i32| {
            let angle = (ray * 65_536 / RAYS) as u16;
            (2..=62).any(|step| {
                let (east, south) = (cos(angle) * step / UNIT, sin(angle) * step / UNIT);
                let row = (y + south).clamp(0, ROWS as i32 - 1) as usize;
                let column = (x + east).rem_euclid(COLUMNS as i32) as usize;
                land[row * COLUMNS + column]
            })
        };
        (0..RAYS).filter(blocked).count() as i32 * 100 / RAYS
    }

    /// L'axe du lac nommé à côté d'un lieu : un tronçon de fossé, ou, si l'exigence est relâchée,
    /// un simple bassin.
    fn lake_of(&self, cell: usize) -> Option<Vec<usize>> {
        if self
            .needs(LAKE_RANK)
            .any(|need| matches!(need, Need::RiftLake))
        {
            return self.lake_beside(cell);
        }
        let first = cell + NAMED_RADIUS as usize + 4 - 12 * COLUMNS;
        let line: Vec<usize> = (0..24).map(|k| first + k * COLUMNS).collect();
        self.lake_near(cell, bend(&line, cell))
    }

    /// Le lac nommé amené au plus près du lieu, avec un bras vers lui : on en voit l'eau en naissant.
    fn lake_near(&self, cell: usize, axis: Vec<usize>) -> Option<Vec<usize>> {
        let near = *axis.iter().min_by_key(|&&at| (gap(cell, at), at))?;
        let way = line(near, cell);
        let stop = |least: i32| way.iter().copied().rfind(|&at| gap(cell, at) >= least);
        let (whole, arm) = (stop(NAMED_RADIUS + 3)?, stop(NAMED_RADIUS + 1)?);
        let dx = super::grid::column_gap(near % COLUMNS, whole % COLUMNS);
        let dy = (whole / COLUMNS) as i32 - (near / COLUMNS) as i32;
        let mut lake: Vec<usize> = axis.iter().map(|&at| shifted(at, dx, dy)).collect();
        let clear = lake.iter().all(|&at| self.clear_of(cell, at));
        lake.push(arm);
        clear.then_some(lake)
    }

    /// Une case du lac nommé : à terre, loin de la mer et du lieu.
    fn clear_of(&self, cell: usize, at: usize) -> bool {
        self.world.land[at]
            && self.world.reach[at] > (NAMED_RADIUS + 5) * CELL_MM
            && gap(cell, at) > NAMED_RADIUS + 2
    }

    /// Le tronçon de fossé qui portera le lac nommé, à côté d'un lieu.
    fn lake_beside(&self, cell: usize) -> Option<Vec<usize>> {
        const HALF: usize = 12;
        let world = self.world;
        let nearest = world
            .rifts
            .iter()
            .flat_map(|line| (0..line.len()).map(move |k| (gap(cell, line[k]), k, line)))
            .min_by_key(|&(far, k, _)| (far, k))?;
        let (_, k, line) = nearest;
        let part = &line[k.saturating_sub(HALF)..(k + HALF).min(line.len())];
        if part.len() < 18 {
            return None;
        }
        self.lake_near(cell, bend(part, cell))
    }

    /// Où creuser le lac rond de l'Anneau Muet : la direction la plus plate.
    fn crater_of(&self, cell: usize, ground: Option<&Terrain>) -> Option<usize> {
        let flat = |&at: &usize| {
            let heights = disc(at, 5).map(|(near, _)| ground.map_or(0, |g| g.height[near]));
            let (low, high) = heights.fold((i32::MAX, 0), |(l, h), v| (l.min(v), h.max(v)));
            (high - low, at)
        };
        let dry = |&at: &usize| self.world.reach[at] > (CRATER_AWAY + 3) * CELL_MM;
        (0..8u16)
            .map(|turn| beyond(cell, turn * 8_192, CRATER_AWAY * 100))
            .filter(dry)
            .min_by_key(flat)
    }

    /// Le sujet d'un lieu à portée, avant que les lieux soient posés. Sans relief, ce qui en dépend
    /// passe.
    fn aim(&self, rank: usize, ground: Option<&Terrain>, cell: usize) -> Option<usize> {
        let world = self.world;
        let nearest = |_: usize, away: i32| away;
        let height = |at: usize| ground.map_or(0, |ground| ground.height[at]);
        match RULES[rank].view {
            Subject::Sea => best(cell, NEAR, |at| !world.land[at], nearest),
            Subject::Ice => {
                let icy = |at: usize| world.land[at] && self.ice[at] == 0;
                best(cell, NEAR - 1, icy, |at, _| -height(at))
            }
            Subject::Slope => {
                let Some(ground) = ground else {
                    return Some(cell);
                };
                let least = ground.height[cell] + RISE_MM * 3 / 2;
                let over = |at: usize| world.land[at] && ground.height[at] >= least;
                best(cell, NEAR, over, |at, _| -ground.height[at])
            }
            Subject::Volcano => {
                let high = |top: usize| {
                    let rim = disc(top, 1).map(|(at, _)| height(at)).max();
                    ground.is_none() || rim.unwrap_or(0) >= height(cell) + CONE_MM * 11 / 10
                };
                // Contre la mer ou trop petit, un volcan n'a pas de cône qui se voie.
                let tall = |v: &&(usize, i32)| v.1 >= 5 && world.reach[v.0] > 4 * CELL_MM;
                let near = world.volcanoes.iter().filter(tall);
                let mut near = near.filter(|v| on_apron(cell, v.0, v.1));
                near.find(|v| high(v.0)).map(|v| v.0)
            }
            Subject::Mouth => {
                let Some(ground) = ground else {
                    return Some(cell);
                };
                let great = |m: &&(usize, i32)| m.1 >= GREAT_FLOW && gap(cell, m.0) <= NEAR;
                let mouths = ground.mouths.iter().filter(great).map(|m| m.0);
                mouths.min_by_key(|&at| (gap(cell, at), at))
            }
            Subject::Lake if rank == RING_RANK => self.crater_of(cell, ground),
            Subject::Lake => self.lake_of(cell).and_then(|lake| lake.last().copied()),
        }
    }

    /// Le sujet qu'on voit d'un lieu, sur le sol fini.
    pub fn seen(
        &self,
        rank: usize,
        births: &Births,
        ground: &Terrain,
        finished: &Ground<&WorldMap>,
    ) -> Option<usize> {
        let (cell, map, land) = (births.cells[rank], finished.relief(), &self.world.land);
        let eyes = Eyes::at(finished, cell);
        let (height, biome) = (map.altitudes_mm(), map.biomes());
        // Les cases du sujet à portée, les meilleures d'abord ; la première que l'on voit.
        let pick = |far: i32, own: &dyn Fn(usize) -> bool, key: &dyn Fn(usize, i32) -> i32| {
            let near = disc(cell, far).filter(|&(at, _)| at != cell && own(at));
            let mut all: Vec<_> = near.map(|(at, away)| (key(at, away), at)).collect();
            all.sort_unstable();
            all.truncate(GLANCES);
            all.into_iter().map(|(_, at)| at)
        };
        let nearest = |_: usize, away: i32| away;
        let highest = |at: usize, _: i32| -height[at];
        let view = RULES[rank].view;
        match view {
            Subject::Sea | Subject::Lake => {
                let kind = if view == Subject::Sea {
                    Water::Sea
                } else {
                    Water::Lake
                };
                let wet = |at: usize| map.waters()[at] == kind;
                let shows = |at: &usize| {
                    let water = |g: &Glimpse| g.water && wet(g.cell);
                    eyes.first(*at, SIGHT, water).is_some()
                };
                pick(NEAR + 1, &wet, &nearest).find(shows)
            }
            Subject::Ice => {
                let icy = |at: usize| land[at] && biome[at] == Biome::Ice;
                let shows = |at: &usize| eyes.first(*at, SIGHT, |g| icy(g.cell)).is_some();
                pick(NEAR, &icy, &highest).find(shows)
            }
            Subject::Slope => {
                let face = |at: usize| land[at] && height[at] >= height[cell] + RISE_MM;
                let over = |g: &Glimpse| g.above_mm >= RISE_MM;
                let shows = |at: &usize| eyes.first(*at, FAR_SIGHT, over).is_some();
                pick(NEAR, &face, &highest).find(shows)
            }
            Subject::Volcano => {
                let rim = |g: &Glimpse| g.above_mm >= CONE_MM && biome[g.cell] == Biome::Volcanic;
                let top = births.views[rank].1;
                eyes.first(top, FAR_SIGHT, rim).map(|_| top)
            }
            Subject::Mouth => {
                let great = |m: &(usize, i32)| m.1 >= GREAT_FLOW;
                let mouths: Vec<usize> = ground
                    .mouths
                    .iter()
                    .filter(|m| great(m))
                    .map(|m| m.0)
                    .collect();
                let shows = |at: &usize| {
                    let place = center_of(*at);
                    let beside = |g: &Glimpse| {
                        let dx = super::grid::unroll(i64::from(place.x - g.at.x));
                        let dy = i64::from(place.y - g.at.y);
                        dx * dx + dy * dy < i64::from(DIAGONAL_MM).pow(2)
                    };
                    eyes.first(*at, FAR_SIGHT, beside).is_some()
                };
                pick(NEAR + 1, &|at| mouths.contains(&at), &nearest).find(shows)
            }
        }
    }

    /// Écart aux préférences : plus bas, mieux c'est.
    pub fn taste(&self, rank: usize, cell: usize) -> i32 {
        let rule = &RULES[rank];
        let warmth = (self.weather.temperature[cell] - rule.ideal.0).abs();
        let water = (self.weather.water[cell] - rule.ideal.1).abs();
        let inland = if rank == RING_RANK {
            (120 - self.world.reach[cell] / CELL_MM).max(0) / 2
        } else {
            0
        };
        warmth + water / 6 + inland
    }

    /// Les meilleures places d'un lieu, espacées. `banned` : places déjà essayées.
    fn places(
        &self,
        rank: usize,
        ground: &Terrain,
        banned: &[(usize, usize)],
    ) -> Vec<(i32, usize)> {
        let mut all: Vec<(i32, usize)> = (0..CELLS)
            .filter(|&cell| self.fits(rank, Some(ground), cell) && !tried(banned, rank, cell))
            .map(|cell| (self.taste(rank, cell), cell))
            .collect();
        all.sort_unstable();
        let mut kept: Vec<(i32, usize)> = Vec::new();
        for (taste, cell) in all {
            if kept.len() == PLACES {
                break;
            }
            if kept.iter().all(|&(_, other)| gap(cell, other) >= SPACED) {
                kept.push((taste, cell));
            }
        }
        kept
    }

    /// Dix places qui tiennent ensemble, ou les lieux qui n'en ont pas.
    pub fn choose(
        &self,
        ground: &Terrain,
        banned: &[(usize, usize)],
    ) -> Result<Births, Vec<usize>> {
        let places: Vec<_> = (0..10).map(|r| self.places(r, ground, banned)).collect();
        let empty: Vec<usize> = (0..10).filter(|&r| places[r].is_empty()).collect();
        if !empty.is_empty() {
            return Err(empty);
        }
        // Le plus difficile à placer d'abord.
        let mut order: Vec<usize> = (0..10).collect();
        order.sort_by_key(|&rank| (places[rank].len(), rank));
        let mut chosen = Vec::new();
        let mut budget = 60_000;
        if !self.seat(&order, &places, &mut chosen, &mut budget) {
            return Err(Vec::new());
        }
        let mut cells = [0; 10];
        chosen.iter().for_each(|&(rank, cell)| cells[rank] = cell);
        let lake = self.lake_of(cells[LAKE_RANK]).unwrap_or_default();
        Ok(self.seated(cells, lake, Some(ground)))
    }

    /// Pose le lieu suivant, et revient en arrière quand les autres n'ont plus de place.
    fn seat(
        &self,
        order: &[usize],
        places: &[Vec<(i32, usize)>],
        chosen: &mut Vec<(usize, usize)>,
        budget: &mut i32,
    ) -> bool {
        let Some((&rank, rest)) = order.split_first() else {
            let first = self.world.piece[chosen[0].1];
            return chosen.iter().any(|c| self.world.piece[c.1] != first);
        };
        let mut ranked: Vec<(i32, usize)> = places[rank]
            .iter()
            .filter(|&&(_, cell)| roomy(chosen, rank, cell))
            .map(|&(taste, cell)| {
                let near = chosen.iter().map(|c| gap(c.1, cell)).min().unwrap_or(200);
                (taste + (200 - near).max(0) / 2, cell)
            })
            .collect();
        ranked.sort_unstable();
        for (_, cell) in ranked {
            *budget -= 1;
            if *budget < 0 {
                return false;
            }
            chosen.push((rank, cell));
            if self.seat(rest, places, chosen, budget) {
                return true;
            }
            chosen.pop();
        }
        false
    }

    /// Le lieu qui a le moins de places : on le relâche quand dix places ne vont pas ensemble.
    pub fn rarest(&self, ground: &Terrain, banned: &[(usize, usize)]) -> usize {
        let count = |&rank: &usize| self.places(rank, ground, banned).len();
        (0..10).min_by_key(count).unwrap_or(LAKE_RANK)
    }

    /// Dernier recours, quand même la carte de secours échoue : le climat le plus proche.
    pub fn choose_anyway(&self) -> Births {
        let mut chosen: Vec<(usize, usize)> = Vec::new();
        for (rank, rule) in RULES.iter().enumerate() {
            let fault = |cell: usize| {
                out(rule.coast, self.world.reach[cell] / CELL_MM) * 30
                    + out(rule.warmth, self.weather.temperature[cell]) * 2
                    + out(rule.water, self.weather.water[cell])
            };
            let best = (40 * COLUMNS..CELLS - 40 * COLUMNS)
                .step_by(3)
                .filter(|&cell| self.world.main[cell] && self.world.reach[cell] > 3 * CELL_MM)
                .filter(|&cell| chosen.iter().all(|c| gap(c.1, cell) >= APART))
                .min_by_key(|&cell| (fault(cell), cell));
            chosen.push((rank, best.unwrap_or(CELLS / 2)));
        }
        let cells: [usize; 10] = std::array::from_fn(|rank| chosen[rank].1);
        let aside = cells[LAKE_RANK] + 8;
        let lake = self.lake_beside(cells[LAKE_RANK]).unwrap_or(vec![aside]);
        self.seated(cells, lake, None)
    }

    /// Les lieux choisis, avec le sujet de chacun. À défaut, la mer la plus proche ou le lieu même.
    fn seated(&self, cells: [usize; 10], lake: Vec<usize>, ground: Option<&Terrain>) -> Births {
        let views = std::array::from_fn(|rank| {
            let cell = cells[rank];
            let sea = || best(cell, 12, |at| !self.world.land[at], |_, away| away);
            let at = self.aim(rank, ground, cell).or_else(sea);
            (RULES[rank].view, at.unwrap_or(cell))
        });
        let crater = views[RING_RANK].1;
        Births {
            cells,
            lake,
            crater,
            views,
        }
    }

    /// Les lieux dont le relief, les eaux ou le biome finis ne tiennent pas la règle.
    pub fn broken(
        &self,
        births: &Births,
        ground: &Terrain,
        biome: &[Biome],
        seen: &[Option<usize>; 10],
    ) -> Vec<usize> {
        (0..10)
            .filter(|&rank| {
                let (rule, cell) = (&RULES[rank], births.cells[rank]);
                // La glace du climat et celle de la carte diffèrent au bord.
                let ice = |far| {
                    let found = |(near, _)| biome[near] == Biome::Ice && self.world.land[near];
                    disc(cell, far).any(found)
                };
                let melts = self.needs(rank).all(|need| match need {
                    Need::IceWithin(far) => ice(far),
                    _ => true,
                });
                !melts
                    || self.loose[rank] & VIEW == 0 && seen[rank].is_none()
                    || self.loose[rank] & BIOMES == 0 && !rule.biomes.contains(&biome[cell])
                    || !self.needs(rank).all(|n| self.holds(n, Some(ground), cell))
            })
            .collect()
    }
}

/// Sur le socle d'un volcan : hors du cône, mais au cœur de son pays.
fn on_apron(cell: usize, center: usize, wide: i32) -> bool {
    let far = gap(cell, center);
    far * 100 >= foot(wide) - 80 && far * 10 <= wide * 8
}

/// Le pays de ce lieu doit-il être bas ?
pub fn lies_low(rank: usize) -> bool {
    let low = |need: &Need| matches!(need, Need::Low(_));
    RULES[rank].needs.iter().any(low)
}

/// Une place du lieu a-t-elle déjà été essayée par là ?
fn tried(banned: &[(usize, usize)], rank: usize, cell: usize) -> bool {
    let same = |&(other, at): &(usize, usize)| other == rank && gap(cell, at) < SPACED;
    banned.iter().any(same)
}

/// Un tronçon droit devient un arc, bombé à l'opposé d'une case : un fossé n'a pas de rives droites.
fn bend(line: &[usize], away: usize) -> Vec<usize> {
    const BULGE: i32 = 5;
    let last = line.len() - 1;
    let toward = |from: usize, to: usize| {
        let row = |cell: usize| (cell / COLUMNS) as i32;
        let dx = super::grid::column_gap(from % COLUMNS, to % COLUMNS);
        (dx, row(to) - row(from))
    };
    let (dx, dy) = toward(line[0], line[last]);
    let (ax, ay) = toward(line[last / 2], away);
    let side = if ay * dx - ax * dy > 0 { -1 } else { 1 };
    let long = (dx * dx + dy * dy).isqrt().max(1);
    let shift = |(k, &cell): (usize, &usize)| {
        let push = sin((k * 32_768 / last) as u16) * BULGE * side;
        let half = UNIT * long / 2;
        let (east, south) = (-dy * push, dx * push);
        let round = |value: i32| (value + half).div_euclid(UNIT * long);
        let column = ((cell % COLUMNS) as i32 + round(east)).rem_euclid(COLUMNS as i32);
        let row = ((cell / COLUMNS) as i32 + round(south)).clamp(0, ROWS as i32 - 1);
        row as usize * COLUMNS + column as usize
    };
    line.iter().enumerate().map(shift).collect()
}

/// Assez loin des lieux déjà posés, et sans former de grappe.
fn roomy(chosen: &[(usize, usize)], rank: usize, cell: usize) -> bool {
    let apart = |&(other, at): &(usize, usize)| {
        let alone = rank == RING_RANK || other == RING_RANK;
        gap(cell, at) >= if alone { ALONE } else { APART }
    };
    let close = |at: usize| {
        let cells = chosen.iter().map(|c| c.1).chain([cell]);
        cells.filter(|&other| gap(at, other) <= CLUSTER).count()
    };
    chosen.iter().all(apart)
        && close(cell) <= 3
        && chosen
            .iter()
            .all(|&(_, at)| gap(cell, at) > CLUSTER || close(at) <= 3)
}
