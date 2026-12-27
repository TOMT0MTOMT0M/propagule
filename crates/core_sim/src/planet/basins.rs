//! Les vasques : l'eau douce qui reste dans le lit d'une rivière à sec. On ne boit que là où l'on
//! voit de l'eau ; en attendant que les rivières coulent, elle est là.
//!
//! Le tracé des rivières est coupé en tronçons, au chargement. La vasque d'un tronçon n'est cherchée
//! qu'au premier point lu près d'elle, sur le sol d'avant toute vasque : le résultat ne dépend donc
//! ni de l'ordre des lectures, ni du morceau qui la demande. Le sol est creusé, jamais remblayé.

use super::grid::{around, disc, foot, CELLS, CELL_MM, COLUMNS, INNER, ROWS};
use super::height::{Ground, Relief, Zone};
use super::lakes::Lakes;
use super::map::{Water, WorldMap};
use super::places::{cell_at, center_of};
use super::walls::{Reads, WallKind, Q};
use super::{DEPTH_MM, WIDTH_MM};
use crate::{Rng, Vec2};
use creature_core::cell::angle::{cos, sin};
use std::collections::BTreeSet;
use std::sync::OnceLock;

/// Longueur d'un tronçon : visée, et au moins. Au plus 120 m.
const STRETCH_MM: i64 = 80_000;
const SHORTEST_MM: i64 = 60_000;
/// Places essayées autour du milieu d'un tronçon : leur pas, en long puis en travers du tracé, et
/// jusqu'où. D'abord quelques-unes ; si aucune ne tient l'eau, deux cents, plus serrées.
const FIRST: Grid = Grid {
    step: [10_000, 9_000],
    count: [1, 5],
    tries: 6,
};
const CLOSER: Grid = Grid {
    step: [6_000, 5_000],
    count: [7, 9],
    tries: 24,
};
/// Au plus loin du milieu, donc du tracé, décalage tiré compris.
const ASIDE_MM: i64 = 48_000;
const JITTER_MM: u32 = 2_400;
/// Rayon moyen (mm), au moins et au plus, et celui qu'on essaie quand la place est étroite.
const MEAN_MM: (i64, i64) = (3_500, 4_300);
const NARROW_MM: i64 = 3_500;
/// Longueur sur largeur de l'ovale, en millièmes, avant les lobes.
const LONG_PM: (i64, i64) = (1_450, 1_850);
/// Part des ondes à trois, cinq et sept lobes, au moins et au plus, en 2^14. Elles s'ajoutent toutes à
/// la pointe, à l'aval, et la pincent : une rive creusée par une crue, pas un ovale. La plus fine
/// fait des anses de 1,5 à 3 m, quatre à huit pas du sol proche (0,375 m).
const LOBES: [(i64, i64); 3] = [(1_475, 2_290), (1_150, 1_800), (820, 1_475)];
/// De combien la pointe s'écarte de l'aval, et chaque onde de la pointe, au plus (tour : 65 536).
const POINT_TURN: u32 = 7_300;
const WAVE_TURN: u32 = 4_600;
/// Pente de la rive, sous l'eau et au-dessus, en millièmes : douce, et du côté où le sol monte. On la
/// gravit sans peine (`slope::path::FREE_PM` vaut 577).
const GENTLE_PM: i64 = 170;
const STEEP_PM: i64 = 380;
/// L'eau reste sous le point le plus bas du pourtour d'autant, relu jusqu'à `RIM_MM` de l'eau.
const SPARE_MM: i64 = 80;
const RIM_MM: i64 = 1_000;
/// Pas des points du sol proche, tel qu'il est dessiné (`Ring::Fine`).
const DRAWN_MM: i64 = super::height::Ring::Fine.step_mm();
/// Ce qu'on entaille au plus à l'amont.
const TRENCH_MM: i64 = 1_000;
/// Profondeur au milieu : un dixième du rayon, entre ces bornes.
const DEEP_MM: (i64, i64) = (350, 480);
/// La berge monte à sa pente, puis rejoint le sol entre ces distances à l'eau.
const BANK_MM: (i64, i64) = (4_000, 6_500);
/// Bord mouillé : on y boit encore.
const WET_MM: i64 = 400;
/// L'eau se tient au moins d'autant au-dessus de la mer et des lacs voisins : son fond aussi.
const SEA_SPARE_MM: i64 = 500;
/// Autour d'une naissance : 25 m, plus la portée d'une vasque.
const HOME_MM: i64 = 40_000;
/// Une naissance plus loin que cela de toute eau douce reçoit une mare.
const THIRST_MM: i64 = 500_000;
/// Où la chercher autour de la naissance : au moins, au plus, et au plus s'il n'y a rien.
const POND_MM: [i64; 3] = [60_000, 300_000, 490_000];
const POND_STEP: i64 = 14_000;
/// Sous cette montée (mm) d'un pas à l'autre, le sens du versant se calcule plus finement.
const NEARLY_FLAT_MM: i64 = 64;
/// Un creux se juge à cette distance de son milieu.
const HOLLOW_MM: i64 = 24_000;
/// Du tracé d'un escarpement : son écart et sa face.
const SCARP_MM: i64 = 50_000;
/// D'un chemin garanti, tracé de centre de case en centre de case : la berge n'y arrive pas. 24 m, et
/// de quoi couvrir l'arrondi de [`foot`].
const TRAIL_MM: i64 = 24_010;
/// Aucune eau de vasque plus loin de son milieu : `radius_mm` reste dessous.
pub const WIDEST_MM: i32 = 8_000;
const _: () = assert!(widest(MEAN_MM.1) < WIDEST_MM as i64);

/// Des places à essayer, et combien des plus plates sont relues en détail.
struct Grid {
    step: [i64; 2],
    count: [i64; 2],
    tries: usize,
}

/// Une vasque d'eau douce. Son milieu est toujours dans l'eau.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Basin {
    pub at: Vec2,
    pub level_mm: i32,
    /// Du milieu au bord de l'eau le plus lointain, à 2 mm près : il est relevé sur 256 directions. À
    /// cette distance ou moins, il y a de l'eau là où le sol est sous `level_mm`, et nulle part
    /// ailleurs.
    pub radius_mm: i32,
    /// Au bord de l'eau, du côté en pente douce : là où l'on descend boire.
    pub bank: Vec2,
}

/// Une naissance sans eau douce à 500 m, et ce qu'on a fait pour elle.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Pond {
    /// Son rang dans `WorldMap::birthplaces`.
    pub birth: usize,
    /// Sa mare. `None` : le sol n'en porte aucune à 490 m à la ronde.
    pub basin: Option<Basin>,
    /// Il a fallu chercher aussi entre les premières places.
    pub late: bool,
}

/// Les naissances qui n'avaient pas d'eau douce, et leur mare. Celles sans mare n'ont rien à boire :
/// `tests/basins.rs` l'interdit.
pub fn ponds(map: &WorldMap) -> &[Pond] {
    &map.basins().ponds
}

/// La vasque sous ce point, s'il est dans l'eau ou sur son bord mouillé.
pub fn basin_at(ground: &Ground<WorldMap>, at: Vec2) -> Option<Basin> {
    let basins = ground.map().basins();
    let here = [i64::from(at.x), i64::from(at.y)];
    let near = basins.close(cell_at(at)).iter();
    let mut pools = near.filter_map(|&k| basins.pool(ground, k as usize));
    pools
        .find(|pool| {
            let Reach { far, edge, .. } = pool.reach(here);
            far <= edge + (WET_MM << Q)
        })
        .map(Pool::basin)
}

/// Le niveau de l'eau douce ici, le plus haut du lac et de la vasque : il y a de l'eau là où le sol est
/// dessous. `None` : ni l'un ni l'autre. Un lac croupi répond comme un autre : ce que vaut son eau se
/// lit dans `wild::water::Springs`. Coût et préparation : voir [`Lakes::level_mm`].
pub fn fresh_level_mm(ground: &Ground<WorldMap>, lakes: &Lakes, at: Vec2) -> Option<i32> {
    let lake = lakes.level_mm(ground, at.x.into(), at.y.into());
    lake.max(basin_at(ground, at).map(|basin| basin.level_mm))
}

/// Combien de tronçons a ce monde, et combien gardent une vasque ; les mares n'y sont pas. Cherche
/// toutes les vasques du monde : pour les essais.
pub fn served(ground: &Ground<WorldMap>) -> [usize; 2] {
    let basins = ground.map().basins();
    let ponds = basins.ponds.iter().filter(|pond| pond.basin.is_some());
    let count = basins.stretches.len() - ponds.count();
    let kept = (0..count).filter(|&rank| basins.pool(ground, rank).is_some());
    [count, kept.count()]
}

/// Celles à `limit` mm au plus, de la plus proche à la plus lointaine.
///
/// Un tronçon jamais lu prend une à deux millisecondes : hors du sol déjà chargé, lire depuis un
/// autre fil que le principal.
pub fn basins_near(ground: &Ground<WorldMap>, at: Vec2, limit: i32) -> Vec<Basin> {
    let basins = ground.map().basins();
    let here = [i64::from(at.x), i64::from(at.y)];
    let span = limit / CELL_MM + 3;
    let (column, row) = (at.x / CELL_MM, at.y / CELL_MM);
    let mut ranks: Vec<u32> = Vec::new();
    for j in (row - span).max(0)..=(row + span).min(ROWS as i32 - 1) {
        for i in (column - span..=column + span).take(COLUMNS) {
            let i = i.rem_euclid(COLUMNS as i32) as usize;
            ranks.extend(basins.close(j as usize * COLUMNS + i));
        }
    }
    ranks.sort_unstable();
    ranks.dedup();
    let mut found: Vec<(i64, u32, Basin)> = ranks
        .into_iter()
        .filter_map(|k| {
            let pool = basins.pool(ground, k as usize)?;
            let far = length(apart(pool.at, here));
            (far <= i64::from(limit)).then(|| (far, k, pool.basin()))
        })
        .collect();
    found.sort_unstable_by_key(|&(far, k, _)| (far, k));
    found.into_iter().map(|(_, _, basin)| basin).collect()
}

/// De `b` à `a`, par le plus court : l'est rejoint l'ouest.
fn apart(a: [i64; 2], b: [i64; 2]) -> [i64; 2] {
    let turn = i64::from(WIDTH_MM);
    [
        (a[0] - b[0] + turn / 2).rem_euclid(turn) - turn / 2,
        a[1] - b[1],
    ]
}

fn length([x, y]: [i64; 2]) -> i64 {
    (x * x + y * y).isqrt()
}

/// Un bout de rivière qui porte une vasque, si le sol le permet.
#[derive(Clone, Debug, PartialEq, Eq)]
struct Stretch {
    middle: [i64; 2],
    /// Direction du tracé, en 2^12.
    way: [i64; 2],
    seed: u64,
    /// L'eau se tient au-dessus : lacs voisins et mer.
    floor: i64,
    /// Cases de lac et de mer à sa portée.
    wet: Vec<usize>,
    /// Tronçons de rang plus petit dont la vasque pourrait toucher celle-ci.
    before: Vec<u32>,
}

/// Une vasque et son dessin.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Pool {
    at: [i64; 2],
    level: i64,
    mean: i64,
    deep: i64,
    /// Du milieu au bord le plus lointain.
    wide: i64,
    /// Demi-longueur et demi-largeur de l'ovale ; sa longueur est vers l'aval, `axis`, en 2^14.
    oval: [i64; 2],
    axis: [i64; 2],
    /// Vers la rive raide, en 2^14.
    steep: [i64; 2],
    /// Cosinus et sinus des ondes à trois, cinq et sept lobes, en 2^14.
    lobes: [[i64; 2]; 3],
}

/// Les vasques d'un monde : les tronçons, et pour chaque case ceux dont la vasque peut la toucher.
#[derive(Clone, Debug, Default)]
pub struct Basins {
    stretches: Vec<Stretch>,
    /// La vasque que chaque tronçon demande, puis celle qu'il garde.
    asked: Vec<OnceLock<Option<Pool>>>,
    kept: Vec<OnceLock<Option<Pool>>>,
    /// Où l'on naît vraiment.
    homes: Vec<[i64; 2]>,
    ponds: Vec<Pond>,
    /// Chemins garantis et cases dégagées des naissances : de case en case, dans les deux sens, triés.
    paths: Vec<(u32, u32)>,
    /// `near[first[cell]..first[cell + 1]]` : rangs dans `stretches`.
    first: Vec<u32>,
    near: Vec<u32>,
}

/// Ce qui est déjà calculé n'y change rien.
impl PartialEq for Basins {
    fn eq(&self, other: &Self) -> bool {
        self.stretches == other.stretches && self.homes == other.homes
    }
}

impl Eq for Basins {}

impl Basins {
    /// Les tronçons de la carte, parois posées. Aucune hauteur n'est lue, sauf aux naissances.
    pub(super) fn place(map: &WorldMap) -> Basins {
        let ground = Ground::new(map.seed(), map);
        let homes = map.birthplaces().map(|(_, near)| {
            let at = ground.landing(near);
            [i64::from(at.x), i64::from(at.y)]
        });
        let mut basins = Basins {
            stretches: stretches(map),
            homes: homes.into(),
            paths: paths(map),
            ..Basins::default()
        };
        basins.index();
        let count = basins.stretches.len();
        basins.asked = vec![OnceLock::new(); count];
        basins.kept = vec![OnceLock::new(); count];
        let foul = stagnant(map);
        for (birth, home) in basins.homes.clone().into_iter().enumerate() {
            if !basins.is_dry(&ground, &foul, home) {
                continue;
            }
            let found = basins.pond(&ground, home);
            basins.ponds.push(Pond {
                birth,
                basin: found.map(|(pool, _)| pool.basin()),
                late: found.is_none_or(|(_, late)| late),
            });
            if let Some((pool, _)) = found {
                basins.add(map, pool);
            }
        }
        basins
    }

    /// Ni lac d'eau douce, ni vasque à portée d'une naissance.
    fn is_dry(&self, ground: &Ground<&WorldMap>, foul: &BTreeSet<usize>, birth: [i64; 2]) -> bool {
        let around = |far: i64| disc(cell_of(birth), (far / i64::from(CELL_MM)) as i32 + 1);
        let near = |at: [i64; 2]| length(apart(at, birth)) <= THIRST_MM;
        let map = *ground.relief();
        let mut lakes = around(THIRST_MM).map(|(cell, _)| cell);
        let fresh = |cell: &usize| map.waters()[*cell] == Water::Lake && !foul.contains(cell);
        if lakes.any(|cell| fresh(&cell) && near(corner(cell))) {
            return false;
        }
        // La plus proche d'abord : on s'arrête à la première trouvée.
        let mut ranks: Vec<(i64, u32)> = around(THIRST_MM + ASIDE_MM)
            .flat_map(|(cell, _)| self.close(cell))
            .map(|&rank| {
                let middle = self.stretches[rank as usize].middle;
                (length(apart(middle, birth)), rank)
            })
            .collect();
        ranks.sort_unstable();
        ranks.dedup();
        !ranks.iter().any(|&(_, rank)| {
            let pool = self.pool(ground, rank as usize);
            pool.is_some_and(|pool| near(pool.at))
        })
    }

    /// Une mare pour une naissance sans eau : la même vasque, hors de tout tracé, dans le creux le
    /// plus marqué des environs. Si aucune place ne tient l'eau, on essaie entre les premières, puis le
    /// long des tracés restés sans vasque ; vrai alors.
    fn pond(&self, ground: &Ground<&WorldMap>, birth: [i64; 2]) -> Option<(Pool, bool)> {
        let map = *ground.relief();
        let mut rng = Rng::new(salt(map.seed(), cell_of(birth)));
        let (drift, pool) = draft(&mut rng);
        let out = POND_MM[2] + HOLLOW_MM;
        let [x, y] = birth;
        let mut zone = ground.zone((x - out, y - out), (x + out, y + out));
        let half = POND_MM[2] / POND_STEP;
        const BETWEEN: i64 = POND_STEP / 2;
        let tries = [
            ([0, 0], false),
            ([BETWEEN, BETWEEN], true),
            ([BETWEEN, 0], true),
            ([0, BETWEEN], true),
            ([0, 0], true),
        ];
        tries.into_iter().find_map(|(by, late)| {
            // Du creux le plus marqué au moins marqué, par couronne autour de la naissance.
            let mut hollows: [Vec<(i64, [i64; 2])>; 2] = Default::default();
            for (i, j) in (-half..=half).flat_map(|j| (-half..=half).map(move |i| (i, j))) {
                let at = [
                    x + i * POND_STEP + drift[0] + by[0],
                    y + j * POND_STEP + drift[1] + by[1],
                ];
                let far = length(apart(at, birth));
                if !(POND_MM[0]..=POND_MM[2]).contains(&far) || !self.is_open(ground, at, late) {
                    continue;
                }
                if spread(&mut zone, at) <= TRENCH_MM {
                    let rim: i64 = (0..8u16)
                        .map(|k| read(&mut zone, at, k * 8_192, HOLLOW_MM))
                        .sum();
                    let depth = rim / 8 - read(&mut zone, at, 0, 0);
                    hollows[usize::from(far > POND_MM[1])].push((-depth, at));
                }
            }
            hollows.into_iter().find_map(|mut places| {
                places.sort_unstable();
                let mut places = places.into_iter();
                places.find_map(|(_, at)| {
                    let mut rise = |quarter: u16| {
                        let [there, back] = [quarter, quarter + 0x8000]
                            .map(|angle| read(&mut zone, at, angle, POND_STEP));
                        there - back
                    };
                    let way = along_slope(rise(0), rise(0x4000));
                    let pool = pool.hold(at, way, &mut zone, floor(map, cell_of(at)))?;
                    Some((pool, late))
                })
            })
        })
    }

    /// Une place de mare : libre, hors de l'eau, et loin de tout tracé qui porte ses vasques ; `late` :
    /// loin des vasques seulement.
    fn is_open(&self, ground: &Ground<&WorldMap>, at: [i64; 2], late: bool) -> bool {
        let cell = cell_of(at);
        let clear = 2 * (ASIDE_MM + BANK_MM.1);
        let river = |&rank: &u32| {
            if late {
                let least = 2 * (i64::from(WIDEST_MM) + BANK_MM.1);
                let pool = self.pool(ground, rank as usize);
                return pool.is_some_and(|pool| length(apart(pool.at, at)) < least);
            }
            length(apart(self.stretches[rank as usize].middle, at)) < clear
        };
        matches!(ground.relief().waters()[cell], Water::Land | Water::River)
            && !disc(cell, 3).any(|(near, _)| self.close(near).iter().any(river))
            && self.is_free(ground, at)
    }

    /// Une vasque déjà trouvée, seule sur son tronçon.
    fn add(&mut self, map: &WorldMap, pool: Pool) {
        self.stretches.push(Stretch {
            way: [4_096, 0],
            ..Stretch::at(map, pool.at)
        });
        self.asked.push(OnceLock::from(Some(pool)));
        self.kept.push(OnceLock::from(Some(pool)));
        self.index();
    }

    fn index(&mut self) {
        let cell_mm = i64::from(CELL_MM);
        let reach = ASIDE_MM + widest(MEAN_MM.1) + BANK_MM.1;
        let mut pairs: Vec<(u32, u32)> = Vec::new();
        for (rank, stretch) in self.stretches.iter().enumerate() {
            let [x, y] = stretch.middle;
            let span =
                |at: i64| (at - reach).div_euclid(cell_mm)..=(at + reach).div_euclid(cell_mm);
            for row in span(y).filter(|row| (0..ROWS as i64).contains(row)) {
                for column in span(x) {
                    let gap =
                        |at: i64, k: i64| (k * cell_mm - at).max(at - (k + 1) * cell_mm).max(0);
                    if length([gap(x, column), gap(y, row)]) <= reach {
                        let column = column.rem_euclid(COLUMNS as i64);
                        pairs.push(((row * COLUMNS as i64 + column) as u32, rank as u32));
                    }
                }
            }
        }
        pairs.sort_unstable();
        self.first = vec![0; CELLS + 1];
        pairs
            .iter()
            .for_each(|&(cell, _)| self.first[cell as usize + 1] += 1);
        for cell in 0..CELLS {
            self.first[cell + 1] += self.first[cell];
        }
        self.near = pairs.into_iter().map(|(_, rank)| rank).collect();
        // Deux vasques ne se touchent pas : la seconde cède à toute première trop proche, même si
        // celle-ci cède elle-même sa place. Aucune ne dépend ainsi d'une chaîne d'autres.
        for rank in 0..self.stretches.len() {
            let here = self.stretches[rank].middle;
            let cells = disc(cell_of(here), 4);
            let mut before: Vec<u32> = cells
                .flat_map(|(cell, _)| self.close(cell).iter().copied())
                .filter(|&other| (other as usize) < rank)
                .filter(|&other| {
                    length(apart(self.stretches[other as usize].middle, here)) <= 2 * reach
                })
                .collect();
            before.sort_unstable();
            before.dedup();
            self.stretches[rank].before = before;
        }
    }

    fn close(&self, cell: usize) -> &[u32] {
        if self.first.is_empty() {
            return &[];
        }
        &self.near[self.first[cell] as usize..self.first[cell + 1] as usize]
    }

    /// Le sol creusé en un point, en 1/65 536 de millimètre. `x` dans le tour.
    pub(super) fn dig<R: Relief>(
        &self,
        ground: &Ground<R>,
        (x, y): (i64, i64),
        height: i64,
    ) -> i64 {
        let near = self.close(cell_of([x, y])).iter();
        near.filter_map(|&rank| self.pool(ground, rank as usize))
            .fold(height, |height, pool| pool.dig([x, y], height))
    }

    /// La vasque qu'un tronçon garde.
    fn pool<R: Relief>(&self, ground: &Ground<R>, rank: usize) -> Option<&Pool> {
        let kept = self.kept[rank].get_or_init(|| {
            let pool = self.asked(ground, rank)?;
            let before = self.stretches[rank].before.iter();
            let clear = |other: &Pool| {
                let least = pool.wide + other.wide + 2 * BANK_MM.1;
                length(apart(pool.at, other.at)) > least
            };
            before
                .filter_map(|&other| self.asked(ground, other as usize))
                .all(|other| clear(&other))
                .then_some(pool)
        });
        kept.as_ref()
    }

    /// La vasque qu'il demande, sans regarder les autres.
    fn asked<R: Relief>(&self, ground: &Ground<R>, rank: usize) -> Option<Pool> {
        *self.asked[rank].get_or_init(|| self.seek(ground, &self.stretches[rank]))
    }

    /// La place la plus plate du tronçon où l'eau tient.
    fn seek<R: Relief>(&self, ground: &Ground<R>, stretch: &Stretch) -> Option<Pool> {
        let (drift, pool) = draft(&mut Rng::new(stretch.seed));
        let [x, y] = stretch.middle;
        let out = ASIDE_MM + widest(MEAN_MM.1) + BANK_MM.1;
        let mut zone = ground.zone((x - out, y - out), (x + out, y + out));
        [FIRST, CLOSER].iter().find_map(|grid| {
            let places = self.flattest(ground, &mut zone, stretch, drift, grid);
            let mut places = places.into_iter();
            places.find_map(|at| pool.hold(at, stretch.way, &mut zone, stretch.floor))
        })
    }

    /// Les places les plus plates de cette grille, la meilleure d'abord.
    fn flattest<R: Relief>(
        &self,
        ground: &Ground<R>,
        zone: &mut Zone<R>,
        stretch: &Stretch,
        drift: [i64; 2],
        grid: &Grid,
    ) -> Vec<[i64; 2]> {
        let [wx, wy] = stretch.way;
        let [long, wide] = grid.count;
        let mut places: Vec<(i64, i64, [i64; 2])> = Vec::new();
        for (i, j) in (-wide..=wide).flat_map(|j| (-long..=long).map(move |i| (i, j))) {
            let (along, across) = (i * grid.step[0], j * grid.step[1]);
            let by = [
                (wx * along - wy * across) / 4_096 + drift[0],
                (wy * along + wx * across) / 4_096 + drift[1],
            ];
            let at = [stretch.middle[0] + by[0], stretch.middle[1] + by[1]];
            if length(by) > ASIDE_MM
                || stretch.wet.contains(&cell_of(at))
                || !self.is_free(ground, at)
            {
                continue;
            }
            let spread = spread(zone, at);
            if spread <= TRENCH_MM {
                places.push((spread, places.len() as i64, at));
            }
        }
        places.sort_unstable();
        places.truncate(grid.tries);
        places.into_iter().map(|(_, _, at)| at).collect()
    }

    /// Loin des naissances, des bords du monde et des escarpements. Les gorges ont un fond : le relief
    /// y décide seul.
    fn is_free<R: Relief>(&self, ground: &Ground<R>, at: [i64; 2]) -> bool {
        let inside = (CELL_MM.into()..i64::from(DEPTH_MM - CELL_MM)).contains(&at[1]);
        let home = |home: &[i64; 2]| length(apart(*home, at)) < HOME_MM;
        let on_scarp = || {
            let sight = ground.relief().walls().and_then(|walls| {
                let x = at[0].rem_euclid(WIDTH_MM.into());
                walls.touch(cell_of(at)).then(|| {
                    walls.sight(cell_of(at), [x << Q, at[1] << Q], &mut Reads::default())
                })?
            });
            sight.is_some_and(|sight| {
                let raised = sight.shape.raise[0] > 2_000 << Q;
                sight.kind == WallKind::Scarp && raised && sight.far.abs() < SCARP_MM << Q
            })
        };
        let on_trail = || {
            let from = |cell: usize| {
                let first = self.paths.partition_point(|pair| pair.0 < cell as u32);
                (self.paths[first..].iter()).take_while(move |pair| pair.0 == cell as u32)
            };
            let to = |cell: u32| apart(corner(cell as usize), at);
            disc(cell_of(at), 2)
                .flat_map(|(cell, _)| from(cell))
                .any(|&(a, b)| length(foot([0, 0], [to(a), to(b)]).0) < TRAIL_MM)
        };
        inside && !self.homes.iter().any(home) && !on_trail() && !on_scarp()
    }
}

/// Le sens du versant, en 2^12 : en travers de sa montée vers l'est et vers le sud (mm). En long sur
/// lui, l'eau d'une mare tient mieux.
fn along_slope(east: i64, south: i64) -> [i64; 2] {
    match length([east, south]) {
        0 => [4_096, 0],
        // Au millimètre, la longueur serait fausse de moitié : la mare en sortirait déformée.
        far if far < NEARLY_FLAT_MM => {
            let [east, south] = [east, south].map(|part| part << 12);
            let far = length([east, south]);
            [-south * 4_096 / far, east * 4_096 / far]
        }
        far => [-south * 4_096 / far, east * 4_096 / far],
    }
}

/// Les cases des lacs d'où ne sort aucune rivière : l'eau y est croupie et rend malade
/// (`wild::water::Springs`, même règle).
fn stagnant(map: &WorldMap) -> BTreeSet<usize> {
    let (mut seen, mut foul) = (BTreeSet::new(), BTreeSet::new());
    for start in INNER {
        let Some(level) = map.lake_level_mm(start) else {
            continue;
        };
        if !seen.insert(start) {
            continue;
        }
        let (mut lake, mut next, mut runs) = (vec![start], 0, false);
        while let Some(&cell) = lake.get(next) {
            next += 1;
            let out = map.downstream(cell);
            runs |= map.lake_level_mm(out) != Some(level) && map.waters()[out] != Water::Land;
            for near in around(cell) {
                if map.lake_level_mm(near) == Some(level) && seen.insert(near) {
                    lake.push(near);
                }
            }
        }
        if !runs {
            foul.extend(lake);
        }
    }
    foul
}

/// Les pas des chemins garantis, et ceux d'une case dégagée devant une naissance à ses voisines : elle
/// compte comme un chemin (`trails::distance_to_trails`).
fn paths(map: &WorldMap) -> Vec<(u32, u32)> {
    let steps = map.trails().iter().flat_map(|trail| trail.cells.windows(2));
    let mut pairs: Vec<(u32, u32)> = steps
        .flat_map(|step| [(step[0], step[1]), (step[1], step[0])])
        .collect();
    let trails: BTreeSet<u32> = pairs.iter().map(|pair| pair.0).collect();
    let on = |cell: usize| map.fields().trail_distance[cell] == 0;
    for cell in INNER.filter(|&cell| on(cell) && !trails.contains(&(cell as u32))) {
        // Elle-même comprise.
        for (near, far) in disc(cell, 2) {
            if far <= 2 && on(near) {
                pairs.extend([(cell as u32, near as u32), (near as u32, cell as u32)]);
            }
        }
    }
    pairs.sort_unstable();
    pairs.dedup();
    pairs
}

/// Jusqu'où va l'eau, au plus, pour ce rayon moyen.
const fn widest(mean: i64) -> i64 {
    // La racine de `LONG_PM.1`, arrondie vers le haut.
    let long = mean * 1_361 / 1_000 + 1;
    long + ((long * (LOBES[0].1 + LOBES[1].1 + LOBES[2].1)) >> 14) + 10
}

fn cell_of([x, y]: [i64; 2]) -> usize {
    cell_at(Vec2 {
        x: x.rem_euclid(WIDTH_MM.into()) as i32,
        y: y.clamp(0, i64::from(DEPTH_MM) - 1) as i32,
    })
}

/// Hauteur du sol d'avant les vasques, à `far` mm d'un point dans une direction.
fn read<R: Relief>(zone: &mut Zone<R>, at: [i64; 2], angle: u16, far: i64) -> i64 {
    let x = at[0] + i64::from(cos(angle)) * far / 4_096;
    let y = at[1] + i64::from(sin(angle)) * far / 4_096;
    zone.undug_mm(x, y).into()
}

fn span(heights: impl Iterator<Item = i64>) -> (i64, i64) {
    heights.fold((i64::MAX, i64::MIN), |(low, high), h| {
        (low.min(h), high.max(h))
    })
}

/// Ce que la graine donne à une vasque : un décalage de place, une taille et des lobes.
fn draft(rng: &mut Rng) -> ([i64; 2], Pool) {
    let mut drift = || i64::from(rng.below(JITTER_MM)) - i64::from(JITTER_MM / 2);
    let drift = [drift(), drift()];
    let mut between =
        |(least, most): (i64, i64)| least + i64::from(rng.below((most - least) as u32));
    let (mean, long) = (between(MEAN_MM), (between(LONG_PM) * 1_000).isqrt());
    let sizes = LOBES.map(&mut between);
    let mut turn = |most: u32| (rng.below(2 * most) as u16).wrapping_sub(most as u16);
    let point = turn(POINT_TURN);
    let mut lobes = [[0; 2]; 3];
    for ((lobe, size), count) in lobes.iter_mut().zip(sizes).zip([3u16, 5, 7]) {
        let angle = point.wrapping_mul(count).wrapping_add(turn(WAVE_TURN));
        *lobe = [cos(angle), sin(angle)].map(|part| i64::from(part) * size / 4_096);
    }
    let pool = Pool {
        at: [0; 2],
        level: 0,
        mean,
        deep: 0,
        wide: 0,
        // La longueur, rapportée au rayon moyen, en millièmes, jusqu'à [`Pool::hold`].
        oval: [long, 0],
        axis: [0; 2],
        steep: [0; 2],
        lobes,
    };
    (drift, pool)
}

/// De combien le sol varie sous la plus petite vasque posée là.
fn spread<R: Relief>(zone: &mut Zone<R>, at: [i64; 2]) -> i64 {
    let middle = read(zone, at, 0, 0);
    let ring = (0..8u16).map(|k| read(zone, at, k * 8_192, NARROW_MM + RIM_MM));
    let (low, high) = span(ring.chain([middle]));
    high - low
}

impl Pool {
    /// La même à cette place, sa longueur dans ce sens (2^12), à sa taille ou plus étroite, si l'eau
    /// y tient.
    fn hold<R: Relief>(
        &self,
        at: [i64; 2],
        way: [i64; 2],
        zone: &mut Zone<R>,
        floor: i64,
    ) -> Option<Pool> {
        let axis = way.map(|part| part * 4);
        let side = [-axis[1], axis[0]];
        // La rive raide est celle où le sol monte.
        let mut beside = |sign: i64| {
            let to = [0, 1].map(|k| at[k] + ((side[k] * sign * (NARROW_MM + RIM_MM)) >> 14));
            i64::from(zone.undug_mm(to[0], to[1]))
        };
        let steep = side.map(|part| part * if beside(1) >= beside(-1) { 1 } else { -1 });
        [self.mean, NARROW_MM].into_iter().find_map(|mean| {
            let pool = Pool {
                at,
                axis,
                steep,
                ..*self
            };
            pool.sized(mean).settled(zone, floor)
        })
    }

    /// La même à ce rayon moyen, une fois sa place et son sens choisis.
    fn sized(mut self, mean: i64) -> Pool {
        self.mean = mean;
        self.deep = (mean / 10).clamp(DEEP_MM.0, DEEP_MM.1);
        self.oval = [mean * self.oval[0] / 1_000, mean * 1_000 / self.oval[0]];
        let edges = (0..256u16).map(|k| self.shore(k * 256).1);
        self.wide = (edges.max().unwrap_or(0) >> Q) + 5;
        self
    }

    /// Un point à vingt mètres dans cette direction, et jusqu'où l'eau y va, en 1/256 de millimètre.
    fn shore(&self, angle: u16) -> ([i64; 2], i64) {
        let to = [cos(angle), sin(angle)].map(|part| i64::from(part) * 5);
        let to = [self.at[0] + to[0], self.at[1] + to[1]];
        (to, self.reach(to).edge)
    }

    fn basin(&self) -> Basin {
        let place = |[x, y]: [i64; 2]| Vec2 {
            x: x.rem_euclid(WIDTH_MM.into()) as i32,
            y: y as i32,
        };
        let gentle = [0, 1].map(|k| self.at[k] - self.steep[k]);
        let edge = self.reach(gentle).edge;
        Basin {
            at: place(self.at),
            level_mm: self.level as i32,
            radius_mm: self.wide as i32,
            bank: place([0, 1].map(|k| self.at[k] - ((self.steep[k] * edge) >> (14 + Q)))),
        }
    }

    /// Où est ce point pour la vasque.
    fn reach(&self, at: [i64; 2]) -> Reach {
        let [x, y] = apart(at, self.at);
        let far = ((x * x + y * y) << (2 * Q)).isqrt();
        if far == 0 {
            let edge = self.oval[1] << Q;
            return Reach {
                far,
                edge,
                rise: GENTLE_PM,
            };
        }
        let (u, v) = ((x << (Q + 14)) / far, (y << (Q + 14)) / far);
        let [ax, ay] = self.axis;
        // Cosinus et sinus de l'angle avec l'aval, puis de deux, trois, cinq et sept fois cet angle,
        // sans jamais le calculer.
        let one = [(u * ax + v * ay) >> 14, (v * ax - u * ay) >> 14];
        let add = |a: [i64; 2], b: [i64; 2]| {
            [
                (a[0] * b[0] - a[1] * b[1]) >> 14,
                (a[0] * b[1] + a[1] * b[0]) >> 14,
            ]
        };
        let two = add(one, one);
        let three = add(two, one);
        let five = add(three, two);
        let seven = add(five, two);
        let wave: i64 = [three, five, seven]
            .iter()
            .zip(&self.lobes)
            .map(|(turn, lobe)| turn[0] * lobe[0] + turn[1] * lobe[1])
            .sum();
        let [long, wide] = self.oval;
        let across = ((wide * one[0]).pow(2) + (long * one[1]).pow(2)).isqrt();
        let oval = ((long * wide) << (14 + Q)) / across;
        // De 0 en face à 1 du côté raide, sans cassure.
        let side = ((u * self.steep[0] + v * self.steep[1]) >> 14) + (1 << 14);
        let side = (side * side) >> 16;
        Reach {
            far,
            edge: oval + ((oval * (wave >> 14)) >> 14),
            rise: GENTLE_PM + (((STEEP_PM - GENTLE_PM) * side) >> 14),
        }
    }

    /// Le niveau de l'eau à cette place, si le pourtour la tient et que le creux reste petit.
    fn settled<R: Relief>(mut self, zone: &mut Zone<R>, floor: i64) -> Option<Pool> {
        const TURNS: u16 = 32;
        const STEP_MM: i64 = 700;
        let last = self.wide + RIM_MM;
        let middle = read(zone, self.at, 0, 0);
        let (mut low, mut deepest) = (i64::MAX, middle);
        // Tout ce qu'on lit, du milieu au bout de la berge.
        let mut seen = vec![(self.at, middle)];
        for turn in 0..TURNS {
            let angle = turn * (65_536 / u32::from(TURNS)) as u16;
            let edge = self.shore(angle).1 >> Q;
            let end = last.max(edge + BANK_MM.1);
            let beyond = (0..=(end - edge) / STEP_MM + 1).map(|k| (edge + k * STEP_MM).min(end));
            for far in [edge / 3, edge * 3 / 4].into_iter().chain(beyond) {
                let here = read(zone, self.at, angle, far);
                if far < edge {
                    deepest = deepest.min(here);
                } else if far <= last {
                    low = low.min(here);
                }
                let to = [cos(angle), sin(angle)].map(|part| i64::from(part) * far / 4_096);
                seen.push(([self.at[0] + to[0], self.at[1] + to[1]], here));
            }
            if low - SPARE_MM < floor || middle - low > TRENCH_MM {
                return None;
            }
        }
        self.level = low - SPARE_MM;
        // Ce qu'on entaille au-dessus de l'eau.
        let holds = seen.into_iter().all(|(to, here)| {
            let left = (self.dig(to, here << 16) >> 16).max(self.level);
            here - left <= TRENCH_MM - 2 * SPARE_MM
        })
            // Un creux déjà là rendrait l'eau trop profonde : on ne remblaie pas.
            && middle >= self.level - self.deep
            && deepest >= self.level - DEEP_MM.1
            && self.is_ringed(zone);
        holds.then_some(self)
    }

    /// Entre les rayons de [`Pool::settled`], aucun petit creux voisin ne passe sous l'eau : on y
    /// verrait une seconde nappe.
    fn is_ringed<R: Relief>(&self, zone: &mut Zone<R>) -> bool {
        const STEP_MM: i64 = 500;
        let last = self.wide + RIM_MM;
        let rays = (0..32u16).all(|turn| {
            let angle = turn * 2_048 + 1_024;
            let edge = self.shore(angle).1 >> Q;
            (0..=(last - edge) / STEP_MM)
                .all(|k| read(zone, self.at, angle, edge + k * STEP_MM) >= self.level)
        });
        // Puis chaque point du sol dessiné, un de plus que le rayon : au bout des rayons, un creux
        // étroit passerait entre deux.
        let last = self.wide + DRAWN_MM;
        let half = last / DRAWN_MM + 1;
        let [x, y] = self.at.map(|at| at.div_euclid(DRAWN_MM));
        let mut drawn = (y - half..=y + half)
            .flat_map(|j| (x - half..=x + half).map(move |i| [i * DRAWN_MM, j * DRAWN_MM]));
        rays && drawn.all(|at| {
            let Reach { far, edge, .. } = self.reach(at);
            far <= edge || far > last << Q || i64::from(zone.undug_mm(at[0], at[1])) >= self.level
        })
    }

    /// Le fond en cuvette, sa rive plus raide d'un côté, puis la berge, qui s'efface dans le sol.
    fn dig(&self, at: [i64; 2], height: i64) -> i64 {
        let [x, y] = apart(at, self.at);
        let out = self.wide + BANK_MM.1;
        if x.abs() > out || y.abs() > out {
            return height;
        }
        let Reach { far, edge, rise } = self.reach(at);
        let level = self.level << 16;
        if far <= edge {
            const ONE: i64 = 1 << 16;
            let two = ((far * far) << 16) / (edge * edge);
            // Un fond plat au bord raide, là où la rive ne l'est pas déjà.
            let flat = (rise * (edge >> Q) * ONE / (2_000 * self.deep) - ONE).clamp(0, ONE);
            let four = (two * two) >> 16;
            let part = two + (((four - two) * flat) >> 16);
            return height.min(level - self.deep * (ONE - part));
        }
        let past = far - edge;
        let bank = level + (past << (16 - Q)) * rise / 1_000;
        let (whole, gone) = (BANK_MM.0 << Q, BANK_MM.1 << Q);
        let left = ((gone - past).clamp(0, gone - whole) << 16) / (gone - whole);
        height - (((height - bank).max(0) * left) >> 16)
    }
}

/// Un point vu d'une vasque : sa distance au milieu et celle du bord de l'eau dans cette direction,
/// en 1/256 de millimètre, et la pente de la rive, en millièmes.
struct Reach {
    far: i64,
    edge: i64,
    rise: i64,
}

/// Coupe chaque rivière en tronçons. Une rivière va de sa source à la mer, à un lac, ou à une plus
/// grande : à un confluent, le bras qui a le plus d'eau continue.
fn stretches(map: &WorldMap) -> Vec<Stretch> {
    let runs = |cell: usize| map.waters()[cell] == Water::River;
    let rivers: Vec<usize> = INNER.filter(|&cell| runs(cell)).collect();
    let mut above = vec![u32::MAX; CELLS];
    for &cell in &rivers {
        let below = map.downstream(cell);
        let more =
            |other: u32| other == u32::MAX || map.discharge(cell) > map.discharge(other as usize);
        if below != cell && runs(below) && more(above[below]) {
            above[below] = cell as u32;
        }
    }
    let mut out = Vec::new();
    for &mouth in &rivers {
        let below = map.downstream(mouth);
        if below != mouth && runs(below) && above[below] == mouth as u32 {
            continue;
        }
        let mut line = vec![corner(mouth)];
        let mut cell = mouth;
        while above[cell] != u32::MAX {
            cell = above[cell] as usize;
            // `x` se déroule : pas de saut à la couture.
            let last = line[line.len() - 1];
            let by = apart(corner(cell), last);
            line.push([last[0] + by[0], last[1] + by[1]]);
        }
        line.reverse();
        cut(map, &line, &mut out);
    }
    out
}

fn corner(cell: usize) -> [i64; 2] {
    let at = center_of(cell);
    [at.x.into(), at.y.into()]
}

fn cut(map: &WorldMap, line: &[[i64; 2]], out: &mut Vec<Stretch>) {
    let steps: Vec<([i64; 2], i64)> = line
        .windows(2)
        .map(|pair| {
            let by = [pair[1][0] - pair[0][0], pair[1][1] - pair[0][1]];
            (by, length(by))
        })
        .collect();
    let whole: i64 = steps.iter().map(|step| step.1).sum();
    if whole < SHORTEST_MM {
        return;
    }
    let count = ((whole + STRETCH_MM / 2) / STRETCH_MM).max(1);
    let (mut step, mut gone) = (0, 0);
    for k in 0..count {
        let place = whole * (2 * k + 1) / (2 * count);
        while gone + steps[step].1 < place {
            gone += steps[step].1;
            step += 1;
        }
        let (by, long) = steps[step];
        let at = [0, 1].map(|axis| line[step][axis] + by[axis] * (place - gone) / long);
        let middle = [at[0].rem_euclid(WIDTH_MM.into()), at[1]];
        out.push(Stretch {
            way: by.map(|part| part * 4_096 / long),
            ..Stretch::at(map, middle)
        });
    }
}

impl Stretch {
    fn at(map: &WorldMap, middle: [i64; 2]) -> Stretch {
        let cell = cell_of(middle);
        Stretch {
            middle,
            way: [0; 2],
            seed: salt(map.seed(), cell),
            floor: floor(map, cell),
            wet: disc(cell, 2)
                .map(|(near, _)| near)
                .filter(|&near| matches!(map.waters()[near], Water::Sea | Water::Lake))
                .collect(),
            before: Vec::new(),
        }
    }
}

/// Le plus bas niveau d'une vasque ici : au-dessus de la mer, et des lacs dont la nappe peut
/// déborder jusque-là, de cinq cases au plus.
fn floor(map: &WorldMap, cell: usize) -> i64 {
    let lakes = disc(cell, 7).filter_map(|(near, _)| map.lake_level_mm(near));
    let lake = lakes
        .max()
        .map_or(0, |level| i64::from(level) + SEA_SPARE_MM);
    lake.max(SEA_SPARE_MM)
}

/// Un tirage par case : le même quelle que soit la rivière qui y passe.
fn salt(seed: u64, cell: usize) -> u64 {
    const DOMAIN: u64 = 0x5641_5351_5545_5331;
    Rng::new(seed ^ DOMAIN ^ (cell as u64) << 32).next_u64()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeMap;
    use std::time::Instant;

    /// `cargo test --release -p core_sim --lib basins -- --ignored --nocapture`.
    #[test]
    #[ignore = "une mesure, en --release"]
    fn cost_of_the_basins() {
        for seed in 1..=3 {
            let map = WorldMap::generate(seed);
            // La première lecture cherche les vasques proches des naissances ; la seconde ne mesure
            // que la pose.
            Basins::place(&map);
            let start = Instant::now();
            let basins = Basins::place(&map);
            let load = start.elapsed().as_millis();
            let count = basins.stretches.len();
            let ground = Ground::new(seed, map);
            let start = Instant::now();
            let kept = (0..count).filter(|&k| ground.map().basins().pool(&ground, k).is_some());
            let kept = kept.count();
            let each = start.elapsed().as_micros() / count.max(1) as u128;
            println!("graine {seed} : {load} ms au chargement, {kept} vasques sur {count} tronçons, {each} µs par tronçon");
            // Pourquoi un tronçon reste sans vasque : trop près d'une autre, de l'eau voisine, ou rien
            // d'assez plat.
            let (mut close, mut low, mut steep) = (0, 0, 0);
            for (k, stretch) in basins.stretches.iter().enumerate() {
                let dry = Stretch {
                    floor: i64::MIN,
                    ..stretch.clone()
                };
                match ground.map().basins() {
                    kept if kept.pool(&ground, k).is_some() => (),
                    kept if kept.asked(&ground, k).is_some() => close += 1,
                    kept if kept.seek(&ground, &dry).is_some() => low += 1,
                    _ => steep += 1,
                }
            }
            println!("  sans vasque : {close} trop près d'une autre, {low} au bord d'une eau, {steep} sans place");
            println!(
                "  le plus long tracé d'une vasque à l'autre, m : {:?}",
                bare_runs(&ground)
            );
            // Mesuré : 5 à 7 %.
            assert!(kept * 100 >= count * 90, "{kept} vasques sur {count}");
        }
    }

    /// Par biome : tronçons, tronçons sans vasque, et le plus long tracé sans vasque (m), au milieu
    /// duquel on lit le biome.
    fn bare_runs(ground: &Ground<WorldMap>) -> BTreeMap<String, (usize, usize, i64)> {
        let basins = ground.map().basins();
        let mut found: BTreeMap<String, (usize, usize, i64)> = BTreeMap::new();
        let mut run: Vec<[i64; 2]> = Vec::new();
        let close = |run: &mut Vec<[i64; 2]>, found: &mut BTreeMap<_, (usize, usize, i64)>| {
            if let Some(middle) = run.get(run.len() / 2) {
                let biome = ground.map().biomes()[cell_of(*middle)];
                let steps = run.windows(2).map(|pair| length(apart(pair[0], pair[1])));
                // Un demi-tronçon de plus à chaque bout.
                let long = (steps.sum::<i64>() + STRETCH_MM) / 1_000;
                let entry = found.entry(format!("{biome:?}")).or_default();
                entry.2 = entry.2.max(long);
            }
            run.clear();
        };
        for (k, stretch) in basins.stretches.iter().enumerate() {
            let here = stretch.middle;
            let biome = ground.map().biomes()[cell_of(here)];
            let entry = found.entry(format!("{biome:?}")).or_default();
            let bare = basins.pool(ground, k).is_none();
            entry.0 += 1;
            entry.1 += usize::from(bare);
            // Une autre rivière commence : le tronçon d'après est loin.
            let far = |last: &[i64; 2]| length(apart(here, *last)) > 125_000;
            if !bare || run.last().is_some_and(far) {
                close(&mut run, &mut found);
            }
            if bare {
                run.push(here);
            }
        }
        close(&mut run, &mut found);
        found
    }

    /// Sur un sol presque plat, le sens du versant garde sa longueur et la mare sa taille.
    #[test]
    fn a_pond_keeps_its_size_on_nearly_flat_ground() {
        for (east, south) in (-90..=90).flat_map(|e| (-90..=90).map(move |s| (e, s))) {
            let long = length(along_slope(east, south));
            assert!((4_093..=4_160).contains(&long), "{east} {south}: {long}");
        }
        // Au-delà, l'ancien calcul au bit près.
        assert_eq!(along_slope(100, -37), [37 * 4_096 / 106, 100 * 4_096 / 106]);
        for (east, south) in [(1, 1), (2, 2), (2, 3), (4, 4), (0, 0)] {
            for seed in 0..200 {
                let axis = along_slope(east, south).map(|part| part * 4);
                let pool = Pool {
                    axis,
                    steep: [-axis[1], axis[0]],
                    ..draft(&mut Rng::new(seed)).1
                };
                let wide = pool.sized(MEAN_MM.1).wide;
                assert!((4_300..WIDEST_MM.into()).contains(&wide), "{seed}: {wide}");
            }
        }
    }

    /// Ni le bord, ni la forme ne sautent d'un tour à l'autre du monde.
    #[test]
    fn a_pool_is_the_same_across_the_seam_and_only_digs() {
        let pool = Pool {
            at: [1_000, 9_000_000],
            level: 20_000,
            mean: 4_200,
            deep: 420,
            wide: 7_800,
            oval: [5_400, 3_270],
            axis: [14_189, 8_192],
            steep: [-8_192, 14_189],
            lobes: [[1_100, -1_700], [1_300, 900], [1_200, 300]],
        };
        let turn = i64::from(WIDTH_MM);
        for k in 0..4_000 {
            let at = [
                k * 37 % 24_000 - 11_000,
                9_000_000 + k * 53 % 24_000 - 12_000,
            ];
            for height in [18_000, 20_100, 20_700, 26_000].map(|mm: i64| mm << 16) {
                let here = pool.dig(at, height);
                assert!(here <= height);
                assert_eq!(here, pool.dig([at[0] + turn, at[1]], height));
            }
            let Reach { far, edge, rise } = pool.reach(at);
            assert!((1_600 << Q..pool.wide << Q).contains(&edge));
            assert!((GENTLE_PM..=STEEP_PM).contains(&rise));
            // Le sol relevé au-dessus de l'eau reste au-dessus, l'eau reste sur l'eau.
            let wet = pool.dig(at, 20_100 << 16) < 20_000 << 16;
            assert_eq!(wet, far < edge, "{at:?} {far} {edge}");
        }
        assert_eq!(pool.dig(pool.at, 30_000 << 16), (20_000 - 420) << 16);
    }
}
