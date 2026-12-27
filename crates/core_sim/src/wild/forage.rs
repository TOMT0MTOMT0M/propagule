//! La nourriture du monde ouvert (spec 026, règles 3 à 6) : fonction pure de la graine, de la carte
//! et du sol, en entiers. Le monde est découpé en carrés de [`SIDE_MM`] ; la carte dit ce qui pousse
//! et combien, le sol ne fait que déplacer ou retirer une plante.
//!
//! Le semis ne sait rien de ce qui a été mangé : c'est le pays qui le tient ([`Eaten`]), et chaque
//! corps y compte ses bouchées ([`Wild::bites_left`]).

use super::water::basin_within;
use super::{within, Meal, Wild};
use crate::country::Country;
use crate::planet::grid::{disc, CELL_MM};
use crate::planet::height::Ground;
use crate::planet::lakes::Lakes;
use crate::planet::{cell_at, fresh_level_mm, Biome, Climate, Water, WorldMap, DEPTH_MM, WIDTH_MM};
use crate::shore::MEALS;
use crate::slope::path::PERCH_PM;
use crate::{woods, Rng, Vec2};
use std::collections::BTreeMap;

/// À incrémenter dès que le semis change : l'empreinte figée des tests change avec lui.
pub const FORAGE_VERSION: u32 = 2;

/// Côté d'un carré. Il divise les deux côtés du monde ; un nombre pair de carrés fait le tour, donc
/// le damier du désert se referme sur la couture est-ouest.
pub const SIDE_MM: i32 = 32_000;
pub const COLUMNS: i32 = WIDTH_MM / SIDE_MM;
pub const ROWS: i32 = DEPTH_MM / SIDE_MM;
const _: () = assert!(COLUMNS * SIDE_MM == WIDTH_MM && ROWS * SIDE_MM == DEPTH_MM);
const _: () = assert!(COLUMNS % 2 == 0 && SIDE_MM < CELL_MM);

/// Racines à creuser, après les sortes de la rive (0 baies, 1 pousses, 2 champignons, 3 œufs,
/// 4 charogne).
pub const ROOTS: u8 = 5;
/// Faim et soif rendues par tiers de racine : une motte de la rive.
const ROOT_MEAL: (i32, i32) = (600, 230);

/// Numéros réservés à chaque carré : celui d'une plante est le carré × 4 + son rang.
const STRIDE: u32 = 4;
/// Un numéro de plante est plus petit que cela.
pub(crate) const PLANTS: u32 = (COLUMNS * ROWS) as u32 * STRIDE;

/// Places essayées pour une plante : d'abord vers le milieu du carré, à cette distance de son bord
/// au moins, ce qui étale les plantes ; puis partout.
const CENTRAL: u32 = 8;
const TRIES: u32 = 24;
const MARGIN_MM: i32 = 5_000;
/// Hauteur au-dessus de la mer, au moins : la même marge que les arbres et les bêtes. Sur la
/// banquise, juste assez pour être sorti de l'eau. Puis au-dessus d'un lac.
const DRY_MM: i32 = 1_200;
const FLOE_MM: i32 = 200;
const BANK_MM: i32 = 300;
/// Ce qu'on laisse autour de l'eau d'une vasque.
const RIM_MM: i32 = 1_000;
/// Portée de la mesure de pente ; la plus forte admise est celle où un corps tient, 35°.
const REACH_MM: i64 = 750;
/// Entre deux plantes d'un même carré.
const APART_MM: i64 = 6_000;

/// Une plante vidée repousse à l'aube du jour qui vient tant de jours après.
const REGROWTH: u32 = 2;
/// Une plante entière. Deux corps n'y prennent pas les mêmes bouchées : on compte la part mangée.
const WHOLE: u32 = 1_000_000;

/// Ce qui a été mangé dans le pays, par qui que ce soit.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Eaten {
    /// Plantes vidées, et le jour où elles l'ont été : moins de deux jours, le reste est oublié.
    emptied: BTreeMap<u32, u32>,
    /// Part prise aujourd'hui à des plantes encore bonnes. Non sauvegardée.
    bitten: BTreeMap<u32, u32>,
}

impl Eaten {
    /// Bouchées qui restent à cette plante pour une bouche qui en prend `bites` à une plante entière :
    /// 0 si elle est vide, une au moins sinon.
    pub fn left(&self, plant: u32, bites: u8) -> u8 {
        if self.emptied.contains_key(&plant) {
            return 0;
        }
        let taken = self.bitten.get(&plant).copied().unwrap_or(0);
        let rest = WHOLE.saturating_sub(taken) * u32::from(bites);
        ((rest + WHOLE / 2) / WHOLE).max(1) as u8
    }

    /// Une bouchée de moins, pour la même bouche. Vrai si c'était la dernière.
    pub(super) fn bite(&mut self, plant: u32, bites: u8, today: u32) -> bool {
        let last = self.left(plant, bites) <= 1;
        if last {
            self.bitten.remove(&plant);
            self.emptied.insert(plant, today);
        } else {
            *self.bitten.entry(plant).or_default() += WHOLE / u32::from(bites);
        }
        last
    }

    /// Une entamée s'est refaite pour l'aube, une vidée au bout de deux jours.
    pub(crate) fn regrow(&mut self, today: u32) {
        self.bitten.clear();
        self.emptied
            .retain(|_, eaten| today < eaten.saturating_add(REGROWTH));
    }

    pub(crate) fn emptied(&self) -> impl Iterator<Item = (u32, u32)> + '_ {
        self.emptied.iter().map(|(plant, day)| (*plant, *day))
    }

    pub(crate) fn empty(&mut self, plant: u32, day: u32) {
        self.emptied.insert(plant, day);
    }

    pub(crate) fn forget_after(&mut self, today: u32) {
        self.emptied.retain(|_, day| *day <= today);
    }
}

/// Une plante à manger, telle que la graine la pose.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Plant {
    /// Stable d'un chargement à l'autre.
    pub id: u32,
    /// Comme [`Meal::kind`] : 0 baies, 1 pousses, 2 champignons, [`ROOTS`].
    pub kind: u8,
    /// Pied de la plante, dans le tour `0..WIDTH_MM`.
    pub at: Vec2,
}

impl Plant {
    /// Ce qu'elle donne à la bouche.
    pub fn meal(&self) -> Meal {
        let (food, water) = MEALS
            .get(usize::from(self.kind))
            .map_or(ROOT_MEAL, |value| *value);
        Meal {
            kind: self.kind,
            food,
            water,
            plant: Some(self.id),
        }
    }
}

/// Ce qu'un biome porte : parts de baies, pousses, champignons et racines, puis chance d'une seconde
/// plante, en pour cent, sous un climat moyen.
fn fare(biome: Biome) -> ([u32; 4], u32) {
    match biome {
        Biome::Rainforest => ([45, 30, 20, 5], 40),
        Biome::TemperateForest => ([35, 20, 30, 15], 30),
        Biome::Taiga => ([45, 10, 35, 10], 25),
        Biome::Marsh => ([20, 50, 5, 25], 30),
        Biome::Maquis => ([45, 25, 5, 25], 20),
        Biome::Grassland => ([15, 40, 10, 35], 20),
        Biome::Savanna => ([30, 25, 0, 45], 10),
        Biome::Coast => ([25, 45, 0, 30], 20),
        Biome::Tundra => ([55, 20, 10, 15], 10),
        Biome::Volcanic => ([30, 40, 0, 30], 5),
        Biome::Desert => ([15, 15, 0, 70], 0),
        // Ce qui verdit les trous de fonte : algues et mousses, rien d'autre.
        Biome::Ice => ([0, 100, 0, 0], 0),
    }
}

/// Désert et glace : un carré sur deux porte une plante, en damier.
fn is_bare(biome: Biome) -> bool {
    matches!(biome, Biome::Desert | Biome::Ice)
}

/// Les plantes d'un carré, deux au plus. Ne lit que la carte et le sol : l'ordre des appels ne change
/// rien, et cela peut se faire sur un autre fil. `lakes` : les lacs de cette carte ([`Lakes::shared`]).
pub fn sow(ground: &Ground<WorldMap>, lakes: &Lakes, square: u32) -> Vec<Plant> {
    let (column, row) = (square as i32 % COLUMNS, square as i32 / COLUMNS);
    let mut plants: Vec<Plant> = Vec::new();
    if row >= ROWS {
        return plants;
    }
    let map = ground.map();
    let corner = [column, row].map(|k| k * SIDE_MM);
    let middle = Vec2 {
        x: corner[0] + SIDE_MM / 2,
        y: corner[1] + SIDE_MM / 2,
    };
    // En pleine mer, inutile de lire le sol.
    let cell = cell_at(middle);
    if disc(cell, 2).all(|(near, _)| is_open_sea(map, near)) {
        return plants;
    }
    let climate = map.climate_at(middle);
    if is_bare(climate.biome) && (column + row) % 2 == 1 {
        return plants;
    }
    let first = Rng::new(map.seed() ^ 0x464F_5241_4745_0000).next_u64();
    let mut rng = Rng::new(first ^ u64::from(square).wrapping_mul(0x9E37_79B9_7F4A_7C15));
    let more = fare(climate.biome).1 * (50 + climate.water.clamp(0, 100) as u32) / 100;
    let count = 1 + u32::from(rng.below(100) < more);
    for rank in 0..count {
        // Un tirage par plante : la seconde ne dépend pas des essais de la première.
        let mut rng = Rng::new(rng.next_u64());
        let taste = rng.next_u64();
        let found = (0..TRIES).find_map(|turn| {
            let margin = if rank == 0 && turn < CENTRAL {
                MARGIN_MM
            } else {
                0
            };
            let mut place = |from: i32| from + rng.range(margin, SIDE_MM - 1 - margin);
            let at = Vec2 {
                x: place(corner[0]),
                y: place(corner[1]),
            };
            let free = plants
                .iter()
                .all(|other| other.at.dist_sq(at) >= APART_MM * APART_MM);
            (free && takes(ground, lakes, at)).then_some(at)
        });
        if let Some(at) = found {
            plants.push(Plant {
                id: square * STRIDE + rank,
                kind: kind_at(&map.climate_at(at), &mut Rng::new(taste)),
                at,
            });
        }
    }
    plants
}

fn kind_at(here: &Climate, rng: &mut Rng) -> u8 {
    let (mut shares, _) = fare(here.biome);
    // Les champignons suivent l'humidité, les autres parts non.
    shares[2] = shares[2] * here.water.clamp(0, 100) as u32 / 50;
    let mut roll = rng.below(shares.iter().sum());
    for (kind, share) in [0, 1, 2, ROOTS].into_iter().zip(shares) {
        if roll < share {
            return kind;
        }
        roll -= share;
    }
    ROOTS
}

fn is_open_sea(map: &WorldMap, cell: usize) -> bool {
    map.waters()[cell] == Water::Sea && map.altitudes_mm()[cell] <= 0
}

/// Le pied d'une plante prend-il ici ? Hors de la mer, des lacs et des vasques, sur une pente
/// où l'on tient, à l'écart de tout tronc.
fn takes(ground: &Ground<WorldMap>, lakes: &Lakes, at: Vec2) -> bool {
    let map = ground.map();
    let cell = cell_at(at);
    if !woods::is_open(map.seed(), at) || basin_within(ground, at, RIM_MM) {
        return false;
    }
    // La mer est dans la carte même sous la banquise : c'est l'altitude qui dit la glace.
    let floe = map.waters()[cell] == Water::Sea && !is_open_sea(map, cell);
    let mut dry = if floe { FLOE_MM } else { DRY_MM };
    if let Some(level) = fresh_level_mm(ground, lakes, at) {
        dry = dry.max(level + BANK_MM);
    }
    let (x, y) = (i64::from(at.x), i64::from(at.y));
    let height = |i: i64, j: i64| ground.height_mm(x + i * REACH_MM, y + j * REACH_MM);
    let here = height(0, 0);
    // Les deux côtés comptent : ni bord d'aplomb, ni pied de paroi.
    let lean = |a: i32, b: i32| {
        let rise = i64::from((a - here).abs().max((b - here).abs()));
        rise * 1_000 / REACH_MM
    };
    if here < dry {
        return false;
    }
    let east = lean(height(-1, 0), height(1, 0));
    let south = lean(height(0, -1), height(0, 1));
    east * east + south * south <= PERCH_PM * PERCH_PM
}

/// Les carrés qui ont un point à moins de `radius` de `at`, du plus proche au plus lointain ; l'est
/// rejoint l'ouest.
pub fn squares_around(at: Vec2, radius: i32) -> Vec<u32> {
    let [x, y] = [at.x.rem_euclid(WIDTH_MM), at.y];
    let (column, row) = (x / SIDE_MM, y.div_euclid(SIDE_MM));
    let span = radius / SIDE_MM + 1;
    let mut squares = Vec::new();
    for j in (row - span).max(0)..=(row + span).min(ROWS - 1) {
        for i in column - span..=column + span {
            let gap = |v: i32, k: i32| (k * SIDE_MM - v).max(v - (k + 1) * SIDE_MM).max(0);
            let far = i64::from(gap(x, i)).pow(2) + i64::from(gap(y, j)).pow(2);
            if far <= i64::from(radius).pow(2) {
                squares.push((far, (j * COLUMNS + i.rem_euclid(COLUMNS)) as u32));
            }
        }
    }
    squares.sort_unstable();
    squares.into_iter().map(|(_, square)| square).collect()
}

/// Le repas à portée de bouche parmi ces plantes, pour [`super::Senses::meal`] : la plus proche qui ne
/// soit pas vide, celles que ce corps digère d'abord.
pub fn at_hand<'a>(
    plants: impl IntoIterator<Item = &'a Plant>,
    wild: &Wild,
    country: &Country,
    at: Vec2,
) -> Option<Meal> {
    let body = wild.vitals().body();
    plants
        .into_iter()
        .filter(|plant| {
            within(at, plant.at, body.mouth_reach()) && wild.bites_left(country, plant.id) > 0
        })
        .min_by_key(|plant| {
            let far = crate::herds::apart(at, plant.at).dist_sq(Vec2::default());
            (!body.digests(plant.kind), far, plant.id)
        })
        .map(Plant::meal)
}
