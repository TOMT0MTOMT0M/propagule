//! Le semis des groupes : fonction pure de (graine, carte, carré), tout en entiers. Le monde est
//! découpé en carrés de [`SIDE_MM`] ; chacun porte un groupe au plus, posé vers son milieu, dont
//! l'espèce est tirée parmi celles de la province qui supportent le climat du point.

use crate::fauna::{
    province_at, Diet, Fauna, Species, Temperament, BEARS_HEAT, BEARS_HEIGHT, BEARS_WATER,
};
use crate::planet::height::Ground;
use crate::planet::{cell_at, Biome, Water, WorldMap, DEPTH_MM, WIDTH_MM};
use crate::slope::path::FREE_PM;
use crate::{Rng, Vec2};

/// À incrémenter dès que le semis change : l'empreinte figée des tests change avec lui.
pub const HERDS_VERSION: u32 = 1;

/// Côté d'un carré. Il divise les deux côtés du monde, un nombre pair de fois. Justifié par la
/// mesure de la règle 19 (`docs/systemes/troupeaux.md`).
pub const SIDE_MM: i32 = 128_000;
pub const COLUMNS: i32 = WIDTH_MM / SIDE_MM;
pub const ROWS: i32 = DEPTH_MM / SIDE_MM;
/// Bêtes d'un groupe, au plus ; le numéro d'une bête est celui du groupe × 8 + son rang.
pub const MOST: u32 = 8;

/// Aucun groupe plus près du bord de son carré : entre deux rangées, une ligne droite passe à 88 m
/// au plus de l'une ou de l'autre. En montagne, après [`CENTRAL`] essais, tout le carré sert.
const MARGIN_MM: i32 = 40_000;
const EDGE_MM: i32 = 8_000;
/// Places essayées dans un carré, puis places de bêtes essayées autour du milieu d'un groupe.
const CENTRAL: u32 = 12;
const TRIES: u32 = 36;
const SLOTS: u32 = 20;
/// Hauteur au-dessus de la mer, au moins : la même marge que les arbres.
const DRY_MM: i32 = 1_200;
/// Portée de la mesure de pente (la patte de 1 m de `slope`), puis pente la plus forte, 27°.
const REACH_MM: i64 = 750;
const LEAN_PM: i64 = 510;
const _: () = assert!(LEAN_PM < FREE_PM);
/// Écart entre deux bêtes d'un groupe : la spirale donne environ 1,8 fois ce pas.
const SPREAD_MM: i64 = 2_400;
/// Angle d'or, un tour valant 65 536.
const GOLDEN: u32 = 25_033;
/// Rien ne vit aussi près de la naissance du joueur.
const BIRTH_MM: i32 = 30_000;

/// Poids d'un régime dans le tirage : la chair est plus rare que l'herbe.
fn share(diet: Diet) -> u32 {
    match diet {
        Diet::Grazer => 36,
        Diet::SmallPrey => 26,
        Diet::Omnivore => 16,
        Diet::Scavenger => 12,
        Diet::Hunter => 10,
    }
}

/// Effectif : le moins, puis le plus.
fn numbers(diet: Diet) -> (u32, u32) {
    match diet {
        Diet::Grazer | Diet::SmallPrey => (3, MOST),
        Diet::Omnivore | Diet::Scavenger => (2, 4),
        Diet::Hunter => (1, 3),
    }
}

/// Un groupe, tel que la graine le pose.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Group {
    /// Le numéro de son carré : stable d'un chargement à l'autre.
    pub id: u32,
    /// Rang dans `Fauna::species`.
    pub species: u32,
    pub seed: u64,
    pub at: Vec2,
    /// Une place par bête.
    pub places: Vec<Vec2>,
}

impl Group {
    /// Numéro de la bête de ce rang, puis sa graine (taille, clarté, cicatrices : règle 6).
    pub fn beast(&self, rank: usize) -> (u32, u64) {
        let mut rng = Rng::new(self.seed ^ (rank as u64 + 1).wrapping_mul(0x9E37_79B9_7F4A_7C15));
        (self.id * MOST + rank as u32, rng.next_u64())
    }
}

/// Le semis d'une partie.
#[derive(Clone, Debug)]
pub struct Sowing {
    fauna: Fauna,
    birth: Option<Vec2>,
}

/// Même endroit, dans le tour `0..WIDTH_MM`.
fn wrapped(x: i64, y: i64) -> Vec2 {
    Vec2 {
        x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
        y: y as i32,
    }
}

impl Sowing {
    pub fn new(fauna: &Fauna) -> Self {
        Self {
            fauna: fauna.clone(),
            birth: None,
        }
    }

    /// Le même semis, avec un cercle de 30 m sans bête autour de la naissance du joueur.
    pub fn around_birth(mut self, at: Vec2) -> Self {
        self.birth = Some(at);
        self
    }

    /// Le groupe d'un carré, s'il en porte un. Ne lit que la carte et le sol : l'ordre des appels ne
    /// change rien. Compter 0,4 ms, davantage en montagne ; peut
    /// se faire sur un autre fil.
    pub fn sow(&self, ground: &Ground<WorldMap>, square: u32) -> Option<Group> {
        let (column, row) = (square as i32 % COLUMNS, square as i32 / COLUMNS);
        if row >= ROWS {
            return None;
        }
        let map = ground.map();
        let corner = [column * SIDE_MM, row * SIDE_MM];
        let middle = Vec2 {
            x: corner[0] + SIDE_MM / 2,
            y: corner[1] + SIDE_MM / 2,
        };
        // Désert et glace : un carré sur deux, en damier (règle 19).
        let bare = matches!(map.climate_at(middle).biome, Biome::Desert | Biome::Ice);
        if bare && (column + row) % 2 == 1 {
            return None;
        }
        let first = Rng::new(self.fauna.seed ^ 0x4845_5244_5300_0000).next_u64();
        let mut rng = Rng::new(first ^ u64::from(square).wrapping_mul(0x9E37_79B9_7F4A_7C15));
        let seed = rng.next_u64();
        (0..TRIES).find_map(|turn| {
            let margin = if turn < CENTRAL { MARGIN_MM } else { EDGE_MM };
            let mut place = |from: i32| from + rng.range(margin, SIDE_MM - margin);
            let at = Vec2 {
                x: place(corner[0]),
                y: place(corner[1]),
            };
            let (pick, crowd, turn) = (rng.next_u64(), rng.next_u64(), rng.next_u64());
            if self
                .birth
                .is_some_and(|b| super::apart(b, at).length() < BIRTH_MM)
                || !firm(ground, at)
            {
                return None;
            }
            let species = self.settler(map, at, &mut Rng::new(pick))?;
            let (least, most) = numbers(species.diet);
            let count = Rng::new(crowd).range(least as i32, most as i32) as usize;
            let mut places = vec![at];
            let mut slots = (1..SLOTS).map(|k| {
                let far = (SPREAD_MM * SPREAD_MM * i64::from(k)).isqrt() as i32;
                let angle = (turn as u32).wrapping_add(k * GOLDEN) as u16;
                let by = Vec2 { x: far, y: 0 }.rotated(angle);
                wrapped(
                    i64::from(at.x) + i64::from(by.x),
                    i64::from(at.y) + i64::from(by.y),
                )
            });
            while places.len() < count {
                let Some(at) = slots.find(|at| firm(ground, *at)) else {
                    break;
                };
                places.push(at);
            }
            (places.len() >= least as usize).then_some(Group {
                id: square,
                species: species.number,
                seed,
                at,
                places,
            })
        })
    }

    /// Une espèce de la province qui supporte aussi le climat du point ; à défaut, la moins mal
    /// adaptée : un coin aride d'une province humide n'est pas vide.
    fn settler(&self, map: &WorldMap, at: Vec2, rng: &mut Rng) -> Option<&Species> {
        let here = map.climate_at(at);
        let bears = |s: &&Species| {
            let home = &s.home;
            (here.temperature - home.temperature).abs() <= BEARS_HEAT
                && (here.water - home.water).abs() <= BEARS_WATER
                && (here.altitude - home.altitude).abs() <= BEARS_HEIGHT
        };
        let able: Vec<&Species> = (self.fauna.living_in(province_at(at)))
            .filter(bears)
            .collect();
        if able.is_empty() {
            return (self.fauna.living_in(province_at(at))).min_by_key(|s| {
                let heat = (here.temperature - s.home.temperature).abs() * BEARS_WATER;
                let water = (here.water - s.home.water).abs() * BEARS_HEAT;
                (heat.max(water), s.number)
            });
        }
        let mut roll = rng.below(able.iter().map(|s| share(s.diet)).sum());
        able.into_iter().find(|s| {
            let part = share(s.diet);
            let found = roll < part;
            roll = roll.wrapping_sub(part);
            found
        })
    }

    /// Une espèce paisible de cette province, pour le premier pas et les preuves : craintive avant
    /// sociable, brouteuse avant le reste.
    pub fn peaceful(&self, province: usize) -> Option<u32> {
        (self.fauna.living_in(province))
            .filter(|s| matches!(s.temperament, Temperament::Fearful | Temperament::Sociable))
            .min_by_key(|s| {
                let timid = s.temperament == Temperament::Fearful;
                (s.diet != Diet::Grazer, !timid, s.number)
            })
            .map(|s| s.number)
    }

    /// Le groupe de cette espèce le plus proche, à `rings` carrés à la ronde : pour les preuves.
    pub fn nearest(
        &self,
        ground: &Ground<WorldMap>,
        species: u32,
        near: Vec2,
        rings: i32,
    ) -> Option<Group> {
        let mut squares = squares_around(near, rings * SIDE_MM);
        squares.sort_by_key(|(far, square)| (*far, *square));
        let groups = squares
            .iter()
            .filter_map(|(_, square)| self.sow(ground, *square));
        groups.into_iter().find(|group| group.species == species)
    }
}

/// Les carrés qui ont un point à moins de `radius` de `at`, avec leur distance ; l'est rejoint
/// l'ouest.
pub fn squares_around(at: Vec2, radius: i32) -> Vec<(i32, u32)> {
    let [x, y] = [at.x.rem_euclid(WIDTH_MM), at.y];
    let span = radius / SIDE_MM + 1;
    let mut squares = Vec::new();
    for row in y.div_euclid(SIDE_MM) - span..=y.div_euclid(SIDE_MM) + span {
        if !(0..ROWS).contains(&row) {
            continue;
        }
        for column in x / SIDE_MM - span..=x / SIDE_MM + span {
            let gap = |v: i32, k: i32| (k * SIDE_MM - v).max(v - (k + 1) * SIDE_MM).max(0);
            let far = Vec2 {
                x: gap(x, column),
                y: gap(y, row),
            }
            .length();
            if far <= radius {
                squares.push((far, (row * COLUMNS + column.rem_euclid(COLUMNS)) as u32));
            }
        }
    }
    squares
}

/// La terre ferme, hors de l'eau de la mer, des lacs et des rivières de la carte, sur une pente où
/// l'on se tient.
fn firm(ground: &Ground<WorldMap>, at: Vec2) -> bool {
    let map = ground.map();
    if matches!(map.waters()[cell_at(at)], Water::Lake | Water::River) {
        return false;
    }
    let (x, y) = (i64::from(at.x), i64::from(at.y));
    let height = |i: i64, j: i64| ground.height_mm(x + i * REACH_MM, y + j * REACH_MM);
    let here = height(0, 0);
    let gentle = |a: i32, b: i32| {
        // Les deux côtés comptent : ni bord d'aplomb, ni pied de paroi.
        let rise = i64::from((a - here).abs().max((b - here).abs()));
        rise * 1_000 / REACH_MM
    };
    if here < DRY_MM {
        return false;
    }
    let east = gentle(height(-1, 0), height(1, 0));
    let south = gentle(height(0, -1), height(0, 1));
    east * east + south * south <= LEAN_PM * LEAN_PM
}
