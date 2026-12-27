//! Le semis des groupes : fonction pure de (graine, carte, carré), tout en entiers. Le monde est
//! découpé en carrés de [`SIDE_MM`] ; chacun porte un groupe au plus, posé vers son milieu, dont
//! l'espèce est tirée parmi celles de la province qui supportent le climat du point.

use std::sync::{Arc, OnceLock};

use crate::fauna::{
    province_at, Diet, Fauna, Species, Temperament, BEARS_HEAT, BEARS_HEIGHT, BEARS_WATER,
};
use crate::planet::height::Ground;
use crate::planet::lakes::Lakes;
use crate::planet::{cell_at, fresh_level_mm, Biome, Climate, Water, WorldMap, DEPTH_MM, WIDTH_MM};
use crate::slope::path::FREE_PM;
use crate::wild::water::basin_within;
use crate::{Rng, Vec2};

/// À incrémenter dès que le semis change : l'empreinte figée des tests change avec lui.
pub const HERDS_VERSION: u32 = 3;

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
/// Hauteur au-dessus de l'eau d'un lac, au moins.
const SHORE_MM: i32 = 300;
/// Ce qu'une bête posée laisse entre elle et l'eau d'une vasque.
const RIM_MM: i32 = 1_500;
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
/// À moins de 1 km, un groupe porte aussi ses remplaçants ([`Group::instead`]) : règle 23.
const SHELTERED_MM: i32 = 1_000_000;
/// La compagne forte y garde un groupe sur tant au plus, aucun sous cette distance.
const STRONG_ONE_IN: usize = 6;
const STRONG_FROM_MM: i32 = 200_000;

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
    /// Près de la naissance seulement : qui tiendrait ce carré à sa place, le premier choix d'abord,
    /// tant que cette espèce y est trop forte pour le joueur (règle 23). [`super::Herds`] tranche.
    /// Parfois vide, sur un sol trop étroit : le carré l'est alors aussi.
    pub instead: Vec<Group>,
    /// À moins de 1 km de la naissance.
    pub sheltered: bool,
    /// Vrai pour les rares groupes de la compagne forte (+1, règle 21) qui restent près de la
    /// naissance dès le premier jour : on doit pouvoir la croiser.
    pub stays: bool,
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
    /// Carrés près de la naissance où la compagne forte reste ([`Group::stays`]).
    strong: Vec<u32>,
    /// Les lacs du monde semé, pris au premier semis.
    lakes: OnceLock<Arc<Lakes>>,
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
            strong: Vec::new(),
            lakes: OnceLock::new(),
        }
    }

    /// Le même semis, avec un cercle de 30 m sans bête autour de la naissance du joueur, et des
    /// remplaçants à moins de 1 km. Sans cet appel, la règle 23 ne protège rien.
    ///
    /// Sème une fois tout ce kilomètre pour y compter la compagne forte, donc plusieurs dizaines de
    /// millisecondes : à faire au chargement. Un tirage par carré dit quels groupes elle garde.
    pub fn around_birth(mut self, ground: &Ground<WorldMap>, at: Vec2) -> Self {
        self.birth = Some(at);
        self.strong.clear();
        // Les bêtes d'un groupe débordent un peu de leur carré.
        let near: Vec<Group> = (squares_around(at, SHELTERED_MM + EDGE_MM).iter())
            .filter_map(|(_, square)| self.sow(ground, *square))
            .filter(|group| (STRONG_FROM_MM..SHELTERED_MM).contains(&closest(group, at)))
            .collect();
        let mut strong: Vec<(u64, u32)> = (near.iter())
            .filter(|group| {
                let species = &self.fauna.species[group.species as usize];
                species.paced && species.start == 1
            })
            .map(|group| (Rng::new(!group.seed).next_u64(), group.id))
            .collect();
        strong.sort_unstable();
        strong.truncate((near.len() / STRONG_ONE_IN).max(1));
        self.strong = strong.into_iter().map(|(_, square)| square).collect();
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
        let lakes = self.lakes.get_or_init(|| Lakes::shared(map));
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
                || !firm(ground, lakes, at)
            {
                return None;
            }
            let species = self.settler(map, at, &mut Rng::new(pick))?;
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
            let mut settle = |species: &Species| {
                let (least, most) = numbers(species.diet);
                let count = Rng::new(crowd).range(least as i32, most as i32) as usize;
                while places.len() < count {
                    let Some(at) = slots.find(|at| firm(ground, lakes, *at)) else {
                        break;
                    };
                    places.push(at);
                }
                let places = &places[..count.min(places.len())];
                (places.len() >= least as usize).then(|| Group {
                    id: square,
                    species: species.number,
                    seed,
                    at,
                    places: places.to_vec(),
                    instead: Vec::new(),
                    sheltered: false,
                    stays: false,
                })
            };
            let mut group = settle(species)?;
            if (self.birth).is_some_and(|birth| closest(&group, birth) < SHELTERED_MM) {
                group.sheltered = true;
                group.stays = self.strong.contains(&square);
                let others = self.others(map, at, species, &mut Rng::new(!pick));
                group.instead = others.into_iter().filter_map(settle).collect();
            }
            Some(group)
        })
    }

    /// Une espèce de la province qui supporte aussi le climat du point ; à défaut, la moins mal
    /// adaptée : un coin aride d'une province humide n'est pas vide.
    fn settler(&self, map: &WorldMap, at: Vec2, rng: &mut Rng) -> Option<&Species> {
        let here = map.climate_at(at);
        let living = || self.fauna.living_in(province_at(at));
        let able: Vec<&Species> = living().filter(|s| bears(s, &here)).collect();
        if able.is_empty() {
            return living().min_by_key(|s| misfit(s, &here));
        }
        Some(able[drawn(&able, rng)])
    }

    /// Les autres, dans l'ordre où elles prendraient sa place : celles que le climat du point admet,
    /// tirées comme la première ; puis le reste de la province ; enfin celles de la province de
    /// naissance, qui compte toujours une espèce que le joueur ne craint pas (règle 21).
    fn others(&self, map: &WorldMap, at: Vec2, first: &Species, rng: &mut Rng) -> Vec<&Species> {
        let here = map.climate_at(at);
        let province = province_at(at);
        let (mut able, mut rest): (Vec<&Species>, Vec<&Species>) = (self.fauna.species.iter())
            .filter(|s| s.lives_in(province) || s.lives_in(self.fauna.birth))
            .filter(|s| s.number != first.number)
            .partition(|s| s.lives_in(province) && bears(s, &here));
        let mut others = Vec::new();
        while !able.is_empty() {
            others.push(able.remove(drawn(&able, rng)));
        }
        rest.sort_by_key(|s| (!s.lives_in(province), misfit(s, &here)));
        others.extend(rest);
        others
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

    /// L'espèce au-dessus du joueur dans cette province, au départ de la partie, et qui l'attaque
    /// (chasseuse ou territoriale), pour les preuves : la compagne forte de la naissance d'abord
    /// (règle 21), puis +1 avant +2, chasseuse avant territoriale.
    pub fn strong(&self, province: usize) -> Option<u32> {
        (self.fauna.living_in(province))
            .filter(|s| s.start > 0)
            .filter(|s| {
                matches!(
                    s.temperament,
                    Temperament::Hunting | Temperament::Territorial
                )
            })
            .min_by_key(|s| {
                let hunts = s.temperament == Temperament::Hunting;
                (!s.paced, s.start, !hunts, s.number)
            })
            .map(|s| s.number)
    }

    /// Le groupe de cette espèce le plus proche, à `rings` carrés à la ronde : pour les preuves. Lit
    /// le semis nu : la règle 23 peut l'écarter les premiers jours.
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

/// Distance de ce point à la bête la plus proche du groupe.
fn closest(group: &Group, to: Vec2) -> i32 {
    let far = group.places.iter().map(|at| super::apart(to, *at).length());
    far.min().unwrap_or(i32::MAX)
}

/// L'espèce supporte-t-elle le climat de ce point ?
fn bears(s: &Species, here: &Climate) -> bool {
    (here.temperature - s.home.temperature).abs() <= BEARS_HEAT
        && (here.water - s.home.water).abs() <= BEARS_WATER
        && (here.altitude - s.home.altitude).abs() <= BEARS_HEIGHT
}

/// Du mieux au moins bien adapté à ce climat.
fn misfit(s: &Species, here: &Climate) -> (i32, u32) {
    let heat = (here.temperature - s.home.temperature).abs() * BEARS_WATER;
    let water = (here.water - s.home.water).abs() * BEARS_HEAT;
    (heat.max(water), s.number)
}

/// Rang tiré selon la part de chaque régime. `able` n'est pas vide.
fn drawn(able: &[&Species], rng: &mut Rng) -> usize {
    let mut roll = rng.below(able.iter().map(|s| share(s.diet)).sum());
    let found = able.iter().position(|s| {
        let part = share(s.diet);
        let found = roll < part;
        roll = roll.wrapping_sub(part);
        found
    });
    found.unwrap_or_default()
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

/// La terre ferme, hors de la mer, des lacs, des vasques et des cases de rivière de la carte, sur une
/// pente où l'on se tient.
fn firm(ground: &Ground<WorldMap>, lakes: &Lakes, at: Vec2) -> bool {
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
    if fresh_level_mm(ground, lakes, at).is_some_and(|level| here < level + SHORE_MM)
        || basin_within(ground, at, RIM_MM)
    {
        return false;
    }
    let east = gentle(height(-1, 0), height(1, 0));
    let south = gentle(height(0, -1), height(0, 1));
    east * east + south * south <= LEAN_PM * LEAN_PM
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::planet::basins_near;

    /// Aucune bête ne se sème dans une vasque ni à moins de `RIM_MM` de son cercle ; plus loin, si.
    #[test]
    fn no_beast_is_sown_in_a_basin() {
        let ground = Ground::world(1);
        let lakes = Lakes::shared(ground.map());
        let births = ground.map().birthplaces();
        let near = births.iter().take(5);
        let pools = near.flat_map(|(_, at)| basins_near(&ground, *at, 300_000).into_iter().take(4));
        // `aside` : hors des cases de rivière, seule la vasque peut refuser la place.
        let (mut inside, mut aside, mut beyond) = (0, 0, 0);
        for basin in pools {
            let turns = (0..16u16).map(|k| k * 4_096);
            for by in turns.flat_map(|turn| {
                let far = (0..=40).map(move |k| Vec2 { x: k * 2_000, y: 0 });
                far.map(move |by| by.rotated(turn))
            }) {
                let at = wrapped(
                    i64::from(basin.at.x) + i64::from(by.x),
                    i64::from(basin.at.y) + i64::from(by.y),
                );
                let firm = firm(&ground, &lakes, at);
                if by.length() <= basin.radius_mm + RIM_MM {
                    assert!(!firm, "{basin:?}, {by:?}");
                    inside += 1;
                    aside += u32::from(ground.map().waters()[cell_at(at)] == Water::Land);
                } else {
                    beyond += u32::from(firm);
                }
            }
        }
        println!(
            "{inside} places refusées, dont {aside} hors des rivières, {beyond} admises autour"
        );
        assert!(aside > 20 && beyond > 50, "{inside} {aside} {beyond}");
    }
}
