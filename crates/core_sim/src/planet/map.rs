//! La carte du monde, calculée une fois par graine et lue partout.

use super::basins::Basins;
use super::biome::{biomes, census, Biome};
use super::births::{Births, Lands, Terrain, LAKE_RANK, VENTS_RANK};
use super::climate::{shift, surface_light, weather, Weather};
use super::flow::{flood, Flow};
use super::grid::{around, blur, layered, CELLS, CELL_MM, COLUMNS, ROWS};
use super::height::Ground;
use super::mend::{light_vents, mendable, open_rift, wake_arcs};
use super::places::{cell_at, center_of};
use super::relief::{breach, continents, finish, rock, sculpt, Continents, Relief, Rough};
use super::tectonics::{crust, Crust};
use super::trails::{distance_to_trails, open_trails, Trail};
use super::view::{heading, open_banks, open_lanes, Outlook, Subject};
use super::walls::{Wall, Walls};
use super::water::{dig_lakes, fields, reserved, runoff, settle_waters, Fields, DRY, RIVER_FLOW};
use super::{DEPTH_MM, PLANET_VERSION, WIDTH_MM};
use crate::sites::SITE_KEYS;
use crate::{Rng, Vec2};

/// Ce qu'on trouve à la surface d'une case.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Water {
    Land,
    /// Mer. Une altitude positive y veut dire banquise : on marche sur la glace.
    Sea,
    Lake,
    River,
}

/// Climat d'un point ; tout est de 0 à 100.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Climate {
    /// °C = 0,8 × valeur − 20.
    pub temperature: i32,
    pub water: i32,
    pub light: i32,
    /// Altitude du monde condensé : 0 au niveau de la mer et dessous, 100 à 700 m.
    pub altitude: i32,
    pub biome: Biome,
}

/// Un carré de 8 064 m de côté. Les moyennes ne portent que sur les terres.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Province {
    /// Part de terre, de 0 à 100 ; 0 seulement s'il n'y en a pas du tout.
    pub land: i32,
    pub biome: Biome,
    pub temperature: i32,
    pub water: i32,
    pub light: i32,
    pub altitude: i32,
    /// Passe-t-on à pied chez la voisine de l'est, puis du sud ? Sous 30°, nages de 200 m au plus,
    /// sans sortir des deux provinces, entre les plus grands morceaux de terre de chacune.
    pub by_land: [bool; 2],
}

pub(super) const PROVINCE_COLUMNS: usize = 8;
pub(super) const PROVINCE_CELLS: usize = COLUMNS / PROVINCE_COLUMNS;
/// Altitude qui vaut 100 dans [`Climate::altitude`].
const HIGHEST_MM: i32 = 700_000;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WorldMap {
    seed: u64,
    draws: u32,
    births: [usize; 10],
    views: [(Subject, usize); 10],
    altitude: Vec<i32>,
    biome: Vec<Biome>,
    water: Vec<Water>,
    lake: Vec<i32>,
    receiver: Vec<u32>,
    discharge: Vec<i32>,
    weather: Weather,
    fields: Fields,
    trails: Vec<Trail>,
    walls: Walls,
    basins: Basins,
    provinces: [Province; 32],
}

/// Le tirage d'une étape propre à une planète tirée.
fn draw_stream(seed: u64, draw: u32, stage: u64) -> Rng {
    stream(seed, u64::from(draw) << 8 | stage)
}

/// Chaque étape a son tirage : en changer une ne décale pas les autres.
fn stream(seed: u64, stage: u64) -> Rng {
    let mixed = Rng::new(seed ^ 0x504C_414E_4554_0000).next_u64();
    Rng::new(mixed ^ stage.wrapping_mul(0x9E37_79B9_7F4A_7C15))
}

/// Étape des plages et du fond de la mer, la même au brouillon et à la carte finie.
const BEACH: u64 = 9;
/// Tirages au plus avant de prendre le moins mauvais.
const DRAWS: u32 = 16;
/// Profondeur du lac nommé, en son point le plus creux.
const NAMED_DEPTH: i32 = 8_000;
/// Fois où l'on déplace les lieux trahis par le relief fini, avant de refuser la planète.
const MOVES: usize = 6;
/// Tirages menés en même temps.
const HANDS: usize = 4;
/// Bornes d'une planète : part de terre (millièmes), cases à passer d'île en île entre les caps d'une
/// liaison et de toutes.
const LAND: (i32, i32) = (262, 338);
const CROSSING: usize = 42;
const CROSSINGS: usize = 130;
/// Part des terres (millièmes) que le climat doit donner à chaque biome, au moins et au plus. Le
/// marais, le littoral et le volcan viennent après, du relief.
const SHARES: [(Biome, i32, i32); 9] = [
    (Biome::Ice, 45, 235),
    (Biome::Tundra, 40, 240),
    (Biome::Taiga, 42, 240),
    (Biome::TemperateForest, 55, 260),
    (Biome::Rainforest, 48, 260),
    (Biome::Grassland, 45, 250),
    (Biome::Maquis, 42, 240),
    (Biome::Savanna, 45, 250),
    (Biome::Desert, 40, 240),
];
/// Chaleur (dixièmes de °C) et eau (millièmes) propres à une planète, de part et d'autre de zéro.
const WARMER: i32 = 25;
const WETTER: i32 = 75;

/// Pourquoi une planète tirée est refusée. Les lieux sont des rangs de [`SITE_KEYS`].
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Refusal {
    /// Rang du tirage, dès 1.
    pub draw: u32,
    /// Terres ou liaisons hors des bornes ; climat sans place pour un biome.
    pub strain: i32,
    pub climate: i32,
    /// Lieux sans aucune case, avant le relief, puis sur le relief.
    pub missing: Vec<usize>,
    pub placeless: Vec<usize>,
    /// Chaque lieu a des places, mais pas dix qui aillent ensemble.
    pub crowded: bool,
    /// Lieux que le relief fini a trahis, à chaque essai.
    pub betrayed: Vec<usize>,
    /// Biomes qui n'ont pas leur part des terres finies.
    pub biomes: Vec<Biome>,
    /// Lieux dont on a posé le volcan ou le fossé.
    pub mended: Vec<usize>,
}

impl Refusal {
    /// Rien de prévisible ne manque : le relief vaut d'être calculé.
    fn sound(&self) -> bool {
        self.strain == 0 && self.climate == 0 && self.missing.is_empty()
    }

    /// Les lieux d'abord : la carte de secours en relâche le moins possible.
    fn weight(&self) -> (usize, i32) {
        let lacking = self.missing.len() + self.placeless.len();
        let shaky = usize::from(self.crowded || !self.betrayed.is_empty());
        (lacking * 2 + shaky, self.strain + self.climate)
    }
}

/// Continents et climat retenus.
struct Planet {
    world: Continents,
    weather: Weather,
    draws: u32,
}

impl Planet {
    /// Plusieurs planètes à la fois, pour le temps, dans l'ordre des tirages.
    fn draw_some(seed: u64, first: u32) -> Vec<(Refusal, Planet)> {
        std::thread::scope(|scope| {
            let hands: Vec<_> = (first..DRAWS.min(first + HANDS as u32))
                .map(|draw| scope.spawn(move || Planet::try_once(seed, draw)))
                .collect();
            hands
                .into_iter()
                .map(|hand| hand.join().expect("a draw"))
                .collect()
        })
    }

    /// Une planète, et ce qui lui manque pour tenir ses bornes.
    fn try_once(seed: u64, draw: u32) -> (Refusal, Planet) {
        let (mut why, mut planet) = Planet::raw(seed, draw);
        let sound = why.strain == 0 && why.climate == 0;
        if sound && mendable(&why.missing) {
            let ranks = why.missing.clone();
            planet.mend(seed, &ranks, &mut why);
        }
        (why, planet)
    }

    /// La planète telle que tirée, sans rien y poser.
    fn raw(seed: u64, draw: u32) -> (Refusal, Planet) {
        let draws = |stage| draw_stream(seed, draw + 1, stage);
        let lots = &mut [draws(1), draws(2), draws(3)];
        let mut world = continents(lots, &mut stream(seed, BEACH));
        wake_arcs(&mut world, &mut draws(6));
        let mut weather = weather(&world, &mut draws(4));
        let climate = temper(&world, &mut weather);
        let why = Refusal {
            draw: draw + 1,
            strain: strain(&world),
            climate,
            missing: Lands::read(&world, &weather).missing(),
            ..Refusal::default()
        };
        let draws = draw + 1;
        let planet = Planet {
            world,
            weather,
            draws,
        };
        (why, planet)
    }

    /// Pose le fossé ou les volcans qui manquent à ces lieux, puis relit la planète.
    fn mend(&mut self, seed: u64, ranks: &[usize], why: &mut Refusal) {
        let rng = &mut draw_stream(seed, self.draws, 5);
        if ranks.contains(&LAKE_RANK) && open_rift(&mut self.world, &self.weather, rng) {
            self.weather = weather(&self.world, &mut draw_stream(seed, self.draws, 4));
            why.climate = temper(&self.world, &mut self.weather);
        }
        if ranks.contains(&VENTS_RANK) {
            light_vents(&mut self.world, &self.weather, rng);
        }
        why.mended = ranks.to_vec();
        why.missing = Lands::read(&self.world, &self.weather).missing();
    }
}

/// Ce qui dépasse des bornes de terre et de liaisons ; 0 quand tout tient.
fn strain(world: &Continents) -> i32 {
    let land = world.land.iter().filter(|&&dry| dry).count() as i32 / (CELLS as i32 / 1_000);
    let longest = world.seas.iter().copied().max().unwrap_or(0);
    let whole: usize = world.seas.iter().sum();
    (LAND.0 - land).max(land - LAND.1).max(0) * 4
        + longest.saturating_sub(CROSSING) as i32
        + (whole.saturating_sub(CROSSINGS) / 2) as i32
}

/// Donne à la planète sa chaleur et son humidité propres : les plus proches de la moyenne qui
/// laissent une place à chaque climat. Rend ce qui manque encore (millièmes de terre).
fn temper(world: &Continents, weather: &mut Weather) -> i32 {
    let fault = |(warmer, wetter): (i32, i32)| -> i32 {
        let shares = census(world, weather, warmer, wetter);
        let miss = |&(biome, least, most): &(Biome, i32, i32)| {
            let share = shares[biome as usize];
            (least - share).max(share - most).max(0)
        };
        SHARES.iter().map(miss).sum()
    };
    let steps = |most: i32| (-2..=2).map(move |k| k * most / 2);
    let mut tries: Vec<(i32, i32)> = steps(WARMER)
        .flat_map(|warmer| steps(WETTER).map(move |wetter| (warmer, wetter)))
        .collect();
    tries.sort_by_key(|&(warmer, wetter)| (warmer.abs() * 3 + wetter.abs(), warmer, wetter));
    let mut best = (i32::MAX, (0, 0));
    for shift in tries {
        let miss = fault(shift);
        if miss < best.0 {
            best = (miss, shift);
        }
        if miss == 0 {
            break;
        }
    }
    shift(weather, best.1 .0, best.1 .1);
    best.0
}

/// Le relief brut d'une planète, et le sol qu'il donne sans les lieux : ses embouchures sont
/// celles de la carte finie, à peu près.
struct Site {
    rough: Rough,
    hard: Vec<i32>,
    draft: Vec<i32>,
    flow: Flow,
    discharge: Vec<i32>,
}

impl Site {
    fn read(seed: u64, planet: &Planet) -> Site {
        let world = &planet.world;
        let runoff = runoff(&planet.weather);
        let hard = rock(&mut stream(seed, 6));
        let rough = sculpt(world, &runoff, &hard, &mut stream(seed, 2));
        let draft = finish(world, None, &rough, &mut stream(seed, BEACH)).height;
        let flow = flood(&draft, &world.land);
        let discharge = flow.gather(|cell| runoff[cell]);
        Site {
            rough,
            hard,
            draft,
            flow,
            discharge,
        }
    }

    fn ground(&self, planet: &Planet) -> Terrain<'_> {
        let (height, hard) = (&self.draft, &self.hard);
        Terrain::read(&planet.world, height, hard, &self.flow, &self.discharge).draft()
    }
}

impl WorldMap {
    /// La première planète tirée qui tient ses bornes et où les dix lieux ont leur place.
    pub fn generate(seed: u64) -> WorldMap {
        WorldMap::generate_told(seed).0
    }

    /// Comme [`WorldMap::generate`], avec les planètes refusées en chemin, et les lieux dont on a
    /// posé le volcan ou le fossé sur la planète gardée.
    pub fn generate_told(seed: u64) -> (WorldMap, Vec<Refusal>, Vec<usize>) {
        let mut spare: Option<((usize, i32), Planet)> = None;
        let mut refused = Vec::new();
        for first in (0..DRAWS).step_by(HANDS) {
            for (mut why, mut planet) in Planet::draw_some(seed, first) {
                if let Some(map) = WorldMap::accept(seed, &mut planet, &mut why) {
                    return (map, refused, why.mended);
                }
                let fault = why.weight();
                refused.push(why);
                if spare.as_ref().is_none_or(|(least, _)| fault < *least) {
                    spare = Some((fault, planet));
                }
            }
        }
        let mut planet = spare.expect("at least one draw").1;
        planet.draws = DRAWS;
        (WorldMap::rescue(seed, &planet).0, refused, Vec::new())
    }

    /// La carte d'une planète, si elle tient tout. Un lieu que le relief laisse sans place peut
    /// encore recevoir son volcan ou son fossé, une fois.
    fn accept(seed: u64, planet: &mut Planet, why: &mut Refusal) -> Option<WorldMap> {
        while why.sound() {
            let map = WorldMap::settle(seed, planet, why);
            if map.is_some() || !why.mended.is_empty() || !mendable(&why.placeless) {
                return map;
            }
            let ranks = std::mem::take(&mut why.placeless);
            planet.mend(seed, &ranks, why);
        }
        None
    }

    /// La carte de secours : la moins mauvaise planète, où seul le lieu qui manque perd l'exigence
    /// qui manque. Rend aussi ce qu'on a relâché, lieu par lieu, et les lieux trahis malgré tout.
    fn rescue(seed: u64, planet: &Planet) -> (WorldMap, [u16; 10], Vec<usize>) {
        let site = Site::read(seed, planet);
        let mut lands = Lands::read(&planet.world, &planet.weather);
        for rank in lands.missing() {
            lands.loosen(rank, None, &[]);
        }
        let ground = site.ground(planet);
        let mut banned = Vec::new();
        let mut last = None;
        for _ in 0..3 * MOVES {
            let births = match lands.choose(&ground, &banned) {
                Ok(births) => births,
                Err(mut none) => {
                    if none.is_empty() {
                        none = vec![lands.rarest(&ground, &banned)];
                    }
                    for rank in none {
                        lands.loosen(rank, Some(&ground), &banned);
                    }
                    continue;
                }
            };
            let (map, broken) = WorldMap::build(seed, planet, &lands, &births, &site);
            let done = broken.is_empty();
            banned.extend(broken.iter().map(|&rank| (rank, births.cells[rank])));
            last = Some((map, broken));
            if done {
                break;
            }
        }
        let (map, broken) = last.unwrap_or_else(|| {
            let births = lands.choose_anyway();
            WorldMap::build(seed, planet, &lands, &births, &site)
        });
        (map.dressed(), lands.loosened(), broken)
    }

    /// Choisit les dix lieux sur le relief brut, finit la carte, puis relit chaque lieu : ceux que
    /// le relief fini a trahis changent de place, quelques fois au plus.
    fn settle(seed: u64, planet: &Planet, why: &mut Refusal) -> Option<WorldMap> {
        let site = Site::read(seed, planet);
        let ground = site.ground(planet);
        let lands = Lands::read(&planet.world, &planet.weather);
        let mut banned = Vec::new();
        for _ in 0..MOVES {
            let births = match lands.choose(&ground, &banned) {
                Ok(births) => births,
                Err(none) => {
                    why.crowded = none.is_empty();
                    why.placeless = none;
                    return None;
                }
            };
            let (map, broken) = WorldMap::build(seed, planet, &lands, &births, &site);
            if broken.is_empty() {
                why.biomes = map.short_biomes();
                return why.biomes.is_empty().then(|| map.dressed());
            }
            why.betrayed.extend(&broken);
            banned.extend(broken.into_iter().map(|rank| (rank, births.cells[rank])));
        }
        None
    }

    /// Chaque biome a-t-il sa part des terres, sans tout prendre (spec 017, règle 5) ?
    fn short_biomes(&self) -> Vec<Biome> {
        let mut counts = [0; 12];
        let land = (0..CELLS).filter(|&cell| self.water[cell] != Water::Sea);
        land.for_each(|cell| counts[self.biome[cell] as usize] += 1);
        let land: usize = counts.iter().sum();
        let short = |&(biome, count): &(Biome, usize)| {
            let least = if biome == Biome::Volcanic { 10 } else { 30 };
            !(land * least..=land * 250).contains(&(count * 1_000))
        };
        let shares = Biome::ALL.into_iter().zip(counts).filter(short);
        shares.map(|(biome, _)| biome).collect()
    }

    /// La carte finie pour des lieux donnés, et les lieux qui n'y tiennent plus leur règle.
    fn build(
        seed: u64,
        planet: &Planet,
        lands: &Lands,
        births: &Births,
        site: &Site,
    ) -> (WorldMap, Vec<usize>) {
        let (world, weather) = (&planet.world, &planet.weather);
        let runoff = runoff(weather);
        let (rough, hard) = (&site.rough, site.hard.clone());
        let mut relief = finish(world, Some(births), rough, &mut stream(seed, BEACH));
        let closed = reserved(births);
        let trails = open_trails(
            &mut relief.height,
            &world.land,
            &hard,
            &births.cells,
            &closed,
        );
        breach(&mut relief.height, &world.land);
        for (&cell, (subject, _)) in births.cells.iter().zip(births.views) {
            // Au pied d'une pente, une butte plus haute que ses voisines grimperait sur elle.
            if ![Subject::Volcano, Subject::Slope].contains(&subject) {
                mound(&mut relief.height, cell);
            }
        }
        let lanes = open_lanes(&mut relief.height, world, &births.cells, &births.views);
        let trail_distance = distance_to_trails(&trails, &lanes, &world.land);
        let rng = &mut stream(seed, 3);
        let basins = dig_lakes(&mut relief, world, weather, births, &trail_distance, rng);
        let (cells, views) = (&births.cells, &births.views);
        open_banks(&mut relief.height, world, cells, views, &basins);
        let waters = settle_waters(&mut relief, world, &runoff, &trail_distance);
        freeze_sea(&mut relief, world, weather, &mut stream(seed, 4));
        let fields = fields(&mut relief, world, &waters, hard, trail_distance);
        let height = &relief.height;
        let ground = Terrain::read(
            world,
            height,
            &fields.hardness,
            &waters.flow,
            &waters.discharge,
        );
        let rng = &mut stream(seed, 5);
        let biome = biomes(
            world,
            weather,
            height,
            &waters,
            &fields,
            ground.deltas(),
            &births.cells,
            rng,
        );
        let water: Vec<Water> = (0..CELLS)
            .map(|cell| match cell {
                _ if !world.land[cell] => Water::Sea,
                _ if waters.lake[cell] != DRY => Water::Lake,
                _ if waters.discharge[cell] >= RIVER_FLOW => Water::River,
                _ => Water::Land,
            })
            .collect();
        let ground = ground.moved();
        let mut map = WorldMap {
            seed,
            draws: planet.draws,
            births: births.cells,
            views: births.views,
            altitude: relief.height,
            biome,
            water,
            lake: waters.lake,
            receiver: waters.flow.receiver,
            discharge: waters.discharge,
            weather: weather.clone(),
            fields,
            trails,
            walls: Walls::default(),
            basins: Basins::default(),
            provinces: [Province::EMPTY; 32],
        };
        let ground = ground(&map.altitude, &map.fields.hardness);
        let finished = Ground::new(seed, &map);
        let seen: [_; 10] =
            std::array::from_fn(|rank| lands.seen(rank, births, &ground, &finished));
        let mut broken = lands.broken(births, &ground, &map.biome, &seen);
        broken.extend((0..10).filter(|&rank| map.water[births.cells[rank]] != Water::Land));
        if map.trails.len() < 9 {
            broken.extend(0..10);
        }
        // Le lac nommé tient l'eau sur toute sa longueur.
        let wet = births
            .lake
            .iter()
            .filter(|&&cell| map.water[cell] == Water::Lake);
        let deep = |&&cell: &&usize| map.lake[cell] - map.altitude[cell] >= NAMED_DEPTH;
        if wet.clone().count() * 10 < births.lake.len() * 9 || !wet.clone().any(|c| deep(&c)) {
            broken.push(LAKE_RANK);
        }
        broken.sort_unstable();
        broken.dedup();
        for (view, at) in map.views.iter_mut().zip(seen) {
            view.1 = at.unwrap_or(view.1);
        }
        (map, broken)
    }

    /// Ce qui se lit sur la carte finie : parois et provinces.
    fn dressed(mut self) -> WorldMap {
        self.walls = Walls::place(&self, &mut stream(self.seed, 7));
        self.basins = Basins::place(&self);
        self.provinces = std::array::from_fn(|index| self.survey(index));
        let borders = self.land_borders();
        for (province, by_land) in self.provinces.iter_mut().zip(borders) {
            province.by_land = by_land;
        }
        self
    }

    pub fn seed(&self) -> u64 {
        self.seed
    }

    /// Planètes tirées avant d'en trouver une qui tienne ses bornes, elle comprise. Seize, le plus
    /// haut : peut-être aucune, voir `generate`.
    pub fn draws(&self) -> u32 {
        self.draws
    }

    /// La croûte dont cette planète est née (plaques, marges, volcans), recalculée : pour les images.
    /// Sans le fossé ni les volcans que `mend.rs` a pu ajouter.
    pub fn crust(&self) -> Crust {
        crust(&mut stream(self.seed, u64::from(self.draws) << 8 | 1))
    }

    /// Les dix lieux de naissance : clé et position dans le monde, dans l'ordre de `SITE_KEYS`.
    pub fn birthplaces(&self) -> [(&'static str, Vec2); 10] {
        std::array::from_fn(|rank| (SITE_KEYS[rank], center_of(self.births[rank])))
    }

    /// Le sujet de chaque lieu de naissance et le cap pour le voir, dans l'ordre de
    /// [`WorldMap::birthplaces`].
    pub fn outlooks(&self) -> [Outlook; 10] {
        std::array::from_fn(|rank| {
            let (subject, view) = self.views[rank];
            Outlook {
                subject,
                at: center_of(view),
                heading: heading(self.births[rank], view),
            }
        })
    }

    pub(super) fn birth_cells(&self) -> &[usize; 10] {
        &self.births
    }

    /// Altitude en millimètres, 0 au niveau de la mer, négative dessous. Surface cubique de
    /// Catmull-Rom : elle passe par le centre des cases, sans cassure de pente. Sous un lac,
    /// c'est le fond ; le niveau de l'eau est dans [`WorldMap::lake_level_mm`].
    pub fn altitude_mm(&self, at: Vec2) -> i32 {
        let (left, tx) = lattice(at.x.rem_euclid(WIDTH_MM));
        let (top, ty) = lattice(at.y.clamp(0, DEPTH_MM));
        let (wx, wy) = (spline(tx), spline(ty));
        let mut sum = 0i64;
        for (j, weight_y) in wy.into_iter().enumerate() {
            let row = (top + j as i32 - 1).clamp(0, ROWS as i32 - 1) as usize * COLUMNS;
            let mut line = 0i64;
            for (i, weight_x) in wx.into_iter().enumerate() {
                let column = (left + i as i32 - 1).rem_euclid(COLUMNS as i32) as usize;
                line += weight_x * i64::from(self.altitude[row + column]);
            }
            sum += weight_y * ((line + (1 << 15)) >> 16);
        }
        ((sum + (1 << 15)) >> 16) as i32
    }

    /// Distance au chemin garanti le plus proche, en centièmes de case, lissée entre les cases.
    pub fn trail_distance_at(&self, at: Vec2) -> i32 {
        blend_at(at, &|cell| self.fields.trail_distance[cell].min(10_000))
    }

    /// Climat du point : température, eau et lumière sont lissées entre les cases ; le biome est
    /// celui de la case.
    pub fn climate_at(&self, at: Vec2) -> Climate {
        let blend = |value: &dyn Fn(usize) -> i32| blend_at(at, value);
        Climate {
            temperature: warmth(blend(&|cell| self.weather.temperature[cell])),
            water: wet(blend(&|cell| self.weather.water[cell])),
            light: blend(&|cell| self.light(cell) * 16) / 16,
            altitude: height_index(self.altitude_mm(at)),
            biome: self.biome[cell_at(at)],
        }
    }

    /// Rangées d'ouest en est, puis du nord au sud.
    pub fn provinces(&self) -> &[Province; 32] {
        &self.provinces
    }

    /// La carte entière, une valeur par case, d'ouest en est puis du nord au sud.
    pub fn altitudes_mm(&self) -> &[i32] {
        &self.altitude
    }

    pub fn biomes(&self) -> &[Biome] {
        &self.biome
    }

    pub fn waters(&self) -> &[Water] {
        &self.water
    }

    /// Champs du relief pour le sol et la végétation.
    pub fn fields(&self) -> &Fields {
        &self.fields
    }

    /// Les neuf chemins garantis entre lieux voisins, sous 20° de pente (décision 116).
    pub fn trails(&self) -> &[Trail] {
        &self.trails
    }

    /// Les parois infranchissables : escarpements et gorges (règle 13 bis). `altitude_mm` ne les
    /// porte pas ; le sol de `height.rs`, si.
    pub fn walls(&self) -> &[Wall] {
        self.walls.all()
    }

    pub(super) fn wall_lines(&self) -> &Walls {
        &self.walls
    }

    pub(super) fn basins(&self) -> &Basins {
        &self.basins
    }

    /// Niveau de l'eau d'une case de lac.
    pub fn lake_level_mm(&self, cell: usize) -> Option<i32> {
        (self.lake[cell] != DRY).then_some(self.lake[cell])
    }

    /// Case où va l'eau de cette case ; elle-même en mer.
    pub fn downstream(&self, cell: usize) -> usize {
        self.receiver[cell] as usize
    }

    /// Eau qui passe par la case, pondérée par le climat.
    pub fn discharge(&self, cell: usize) -> i32 {
        self.discharge[cell]
    }

    fn light(&self, cell: usize) -> i32 {
        surface_light(cell / COLUMNS, self.weather.water[cell])
    }

    fn survey(&self, index: usize) -> Province {
        let (left, top) = (index % PROVINCE_COLUMNS, index / PROVINCE_COLUMNS);
        let (mut votes, mut sums, mut land) = ([0i32; 12], [0i64; 4], 0i64);
        for y in top * PROVINCE_CELLS..(top + 1) * PROVINCE_CELLS {
            for x in left * PROVINCE_CELLS..(left + 1) * PROVINCE_CELLS {
                let cell = y * COLUMNS + x;
                if self.water[cell] == Water::Sea {
                    continue;
                }
                land += 1;
                votes[self.biome[cell] as usize] += 1;
                // Bornée à l'échelle, comme dans `climate_at`.
                sums[0] += i64::from(self.weather.temperature[cell].clamp(-200, 600));
                sums[1] += i64::from(self.weather.water[cell]);
                sums[2] += i64::from(self.light(cell));
                sums[3] += i64::from(self.altitude[cell].clamp(0, HIGHEST_MM));
            }
        }
        if land == 0 {
            return Province::EMPTY;
        }
        let mut best = 0;
        for (kind, &count) in votes.iter().enumerate() {
            if count > votes[best] {
                best = kind;
            }
        }
        let mean = sums.map(|sum| sum.div_euclid(land) as i32);
        let whole = (PROVINCE_CELLS * PROVINCE_CELLS) as i64;
        Province {
            land: ((land * 100 + whole - 1) / whole) as i32,
            biome: Biome::ALL[best],
            temperature: warmth(mean[0]),
            water: wet(mean[1]),
            light: mean[2],
            altitude: height_index(mean[3]),
            by_land: [false; 2],
        }
    }

    /// Empreinte FNV-1a de toute la carte : même graine, même valeur, sur toute machine.
    pub fn fingerprint(&self) -> u64 {
        let mut hash = 0xCBF2_9CE4_8422_2325u64;
        let mut add = |value: i32| {
            hash = (hash ^ u64::from(value as u32)).wrapping_mul(0x0000_0100_0000_01B3);
        };
        add(PLANET_VERSION as i32);
        self.births.iter().for_each(|&cell| add(cell as i32));
        self.views.iter().for_each(|view| add(view.1 as i32));
        for cell in 0..CELLS {
            add(self.altitude[cell]);
            add(self.biome[cell] as i32 * 8 + self.water[cell] as i32);
            add(self.lake[cell]);
            add(self.receiver[cell] as i32);
            add(self.discharge[cell]);
            add(self.weather.temperature[cell] * 2_048 + self.weather.water[cell]);
            add(self.fields.wetness[cell] * 128 + self.fields.sunlight[cell]);
            add(self.fields.river_distance[cell]);
            add(self.fields.ridge_distance[cell]);
            add(self.fields.scree_mm[cell]);
            add(self.fields.hardness[cell] * 2 + i32::from(self.fields.gorge[cell]));
        }
        for &cell in self.trails.iter().flat_map(|trail| &trail.cells) {
            add(cell as i32);
        }
        for post in self.walls.all().iter().flat_map(|wall| &wall.posts) {
            let shape = &post.shape;
            for value in post.at.iter().chain(&shape.raise).chain([&shape.lean]) {
                add(*value as i32);
            }
            add(shape.bed as i32);
            add((shape.half * 1_024 + shape.firm) as i32);
            add(shape.hold as i32);
        }
        for province in &self.provinces {
            add(i32::from(province.by_land[0]) * 2 + i32::from(province.by_land[1]));
        }
        hash
    }
}

impl Province {
    /// Province sans terre.
    const EMPTY: Province = Province {
        land: 0,
        biome: Biome::Coast,
        temperature: 0,
        water: 0,
        light: 0,
        altitude: 0,
        by_land: [false; 2],
    };
}

/// Une butte d'une case sous un lieu : le chemin qui y mène est un fond de vallon, et l'on ne naît
/// pas dans le lit d'une rivière. L'eau passe à côté.
fn mound(height: &mut [i32], cell: usize) {
    let sides = around(cell).map(|next| height[next]);
    height[cell] = height[cell].max(sides.into_iter().max().unwrap_or(0) + 800);
}

/// Banquise : la mer la plus froide porte une croûte où l'on marche, trouée, qui s'arrête avant
/// les bords du monde. Au-delà, la mer libre ferme le monde (règle 1).
fn freeze_sea(relief: &mut Relief, world: &Continents, weather: &Weather, rng: &mut Rng) {
    let floes = layered(rng, &[(96, 40), (32, 40), (12, 25), (4, 15)]);
    let frozen = |cell: usize| {
        let row = cell / COLUMNS;
        let to_edge = row.min(ROWS - 1 - row) as i32;
        let open = to_edge < (20 + floes[cell] / 130).max(8);
        !open && weather.temperature[cell] + floes[cell] * 70 / 4_096 < -172
    };
    // Une case est prise ou non ; le bord, lui, est lissé, sinon il suivrait les côtés des cases.
    let mut ice: Vec<i32> = (0..CELLS)
        .map(|cell| if frozen(cell) { 1_000 } else { -1_000 })
        .collect();
    blur(&mut ice, 2);
    for cell in (0..CELLS).filter(|&cell| !world.land[cell] && ice[cell] > -1_000) {
        let deep = relief.height[cell];
        relief.height[cell] = if ice[cell] > 0 {
            (ice[cell] * 2).min(700 + (floes[cell] + 4_096).max(0) / 10)
        } else {
            // Le pied de la banquise : à fleur d'eau au bord, puis de plus en plus raide.
            let away = i64::from(-ice[cell]);
            (i64::from(deep) * away.pow(3) / 1_000_000_000) as i32 - 1
        };
    }
}

/// Case à gauche (ou au-dessus) du point et position entre les deux centres, en 65 536es.
fn lattice(millimetres: i32) -> (i32, i64) {
    let from_center = millimetres - CELL_MM / 2;
    let rest = i64::from(from_center.rem_euclid(CELL_MM));
    (
        from_center.div_euclid(CELL_MM),
        (rest << 16) / i64::from(CELL_MM),
    )
}

/// Poids de Catmull-Rom des quatre centres, en 65 536es. Leur somme est exacte.
fn spline(t: i64) -> [i64; 4] {
    let t2 = (t * t) >> 16;
    let t3 = (t2 * t) >> 16;
    let before = (-t3 + 2 * t2 - t) / 2;
    let after = (3 * t2 - 3 * t3 + t + t2) / 2;
    let last = (t3 - t2) / 2;
    [before, (1 << 16) - before - after - last, after, last]
}

fn warmth(tenths: i32) -> i32 {
    ((tenths + 200) / 8).clamp(0, 100)
}

fn wet(thousandths: i32) -> i32 {
    (thousandths / 10).clamp(0, 100)
}

fn height_index(millimetres: i32) -> i32 {
    millimetres.clamp(0, HIGHEST_MM) / (HIGHEST_MM / 100)
}

/// Valeur d'un champ en un point, lissée entre les quatre cases voisines.
pub(super) fn blend_at(at: Vec2, value: &dyn Fn(usize) -> i32) -> i32 {
    let (left, tx) = lattice(at.x.rem_euclid(WIDTH_MM));
    let (top, ty) = lattice(at.y.clamp(0, DEPTH_MM));
    let mut sum = 0i64;
    for (j, weight_y) in [(1 << 16) - ty, ty].into_iter().enumerate() {
        let row = (top + j as i32).clamp(0, ROWS as i32 - 1) as usize * COLUMNS;
        for (i, weight_x) in [(1 << 16) - tx, tx].into_iter().enumerate() {
            let column = (left + i as i32).rem_euclid(COLUMNS as i32) as usize;
            sum += ((weight_x * weight_y) >> 16) * i64::from(value(row + column));
        }
    }
    (sum >> 16) as i32
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn spline_passes_through_centers() {
        assert_eq!(spline(0), [0, 1 << 16, 0, 0]);
        for t in (0..1 << 16).step_by(997) {
            assert_eq!(spline(t).iter().sum::<i64>(), 1 << 16);
        }
        // Une droite reste une droite.
        let line: i64 = spline(1 << 15)
            .iter()
            .zip([0, 1_000, 2_000, 3_000])
            .map(|(w, v)| w * v)
            .sum();
        assert!(((line >> 16) - 1_500).abs() <= 1);
    }

    /// Une planète sans volcan sur ses côtes froides : la carte de secours ne relâche que le volcan
    /// des Cheminées, et les neuf autres lieux tiennent leur règle sur la carte finie.
    #[test]
    #[ignore = "one map: run in release"]
    fn planet_rescue_only_drops_what_is_missing() {
        let (_, mut planet) = Planet::raw(1, 0);
        let (warmth, reach) = (&planet.weather.temperature, &planet.world.reach);
        planet
            .world
            .volcanoes
            .retain(|&(at, _)| warmth[at] > 100 || reach[at] > 25 * CELL_MM);
        let missing = Lands::read(&planet.world, &planet.weather).missing();
        assert_eq!(missing, [VENTS_RANK]);
        let (map, loosened, broken) = WorldMap::rescue(1, &planet);
        println!("loosened {loosened:?}, broken {broken:?}");
        assert!(broken.is_empty(), "{broken:?}");
        for (rank, bits) in loosened.into_iter().enumerate() {
            let volcano = rank == VENTS_RANK;
            assert_eq!(
                bits,
                if volcano { Lands::VOLCANO_ONLY } else { 0 },
                "{rank}"
            );
        }
        assert!(map
            .births
            .iter()
            .all(|&cell| map.water[cell] == Water::Land));
    }
}
