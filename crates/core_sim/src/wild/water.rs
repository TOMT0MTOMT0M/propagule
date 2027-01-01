//! L'eau à boire du monde ouvert (spec 026, règles 7 et 8) : lacs, vasques et mer.
//!
//! On ne boit que là où l'on voit de l'eau (décision 155) : le sol, sous la bouche, est plus bas que
//! la nappe dessinée ([`fresh_level_mm`]), de plus d'un film ([`FILM_MM`]). Le tracé d'une rivière ne
//! donne rien.

use super::Water;
use crate::herds::apart;
use crate::planet::grid::{disc, CELL_MM, COLUMNS};
use crate::planet::height::Ground;
use crate::planet::lakes::{Lake, Lakes, PITCH_MM};
use crate::planet::{
    basin_at, basins_near, cell_at, fresh_level_mm, Basin, Water as Cover, WorldMap, WIDEST_MM,
    WIDTH_MM,
};
use crate::Vec2;
use std::cell::RefCell;
use std::cmp::Reverse;
use std::collections::BinaryHeap;
use std::ops::Range;
use std::sync::Arc;

/// Jusque-là, un film d'eau : rien à boire. Le geste de l'écran s'en sert aussi (`WildSim.film`).
pub const FILM_MM: i32 = 20;
/// Les vasques proches se gardent en mémoire tant que le corps reste dans un carré de ce côté.
const SQUARE_MM: i32 = 32_000;
/// Premier palier de la recherche d'eau ; le suivant va deux fois plus loin, et d'autant plus au plus.
const FIRST_MM: i32 = 250_000;
const FARTHER_MM: i32 = 500_000;
/// Au-delà de cette portée, la bouche cherche aussi l'eau d'un lac à mi-chemin.
const LONG_MOUTH_MM: i32 = 3_000;
/// Écart entre deux points où la bouche cherche l'eau d'une vasque.
const PROBE_MM: i32 = 300;
/// Le repère vise un bord de lac où il y a au moins tant d'eau, et au plus tant : tout corps y a pied.
const SHALLOW_MM: i32 = 50;
const FOOTING_MM: i32 = 150;
/// Sous tant d'eau, personne n'a dormi : on ne dort pas à la nage, et le gîte est à 2,6 m au plus du
/// corps. Un lac peu profond ou un bord de mer passent donc pour bons.
const SUNK_MM: i32 = 4_000;
/// Du milieu d'un lac, la rive se cherche dans tant de directions au plus.
const WAYS: i32 = 128;
/// La recherche va par petits bouts, pour ne jamais tenir longtemps le fil qui la fait : tant de cercles
/// autour d'un nageur, ou les vasques d'un carreau de ce côté. Aucun des deux ne change la réponse.
const RINGS: i32 = 8;
const TILE_MM: i32 = 128_000;

/// Les eaux d'une planète. À lire une fois, au chargement ; tout le reste ne dépend que du sol et de la
/// place demandée.
#[derive(Clone, Debug)]
pub struct Springs {
    lakes: Arc<Lakes>,
    /// Lacs d'où ne sort aucune rivière : l'eau y dort, elle est croupie.
    foul: Vec<usize>,
    /// Les vasques du dernier carré lu : une mémoire, qui ne change aucune réponse.
    close: RefCell<Option<Close>>,
}

#[derive(Clone, Debug)]
struct Close {
    square: [i32; 2],
    reach: i32,
    basins: Vec<Basin>,
}

/// Une place, et sa distance à vol d'oiseau (mm).
type Found = (i32, Vec2);

/// Une recherche en cours ([`Springs::seek`]).
#[derive(Clone, Debug)]
pub struct Seek {
    at: Vec2,
    limit: i32,
    /// La berge de n'importe quelle eau, et non de quoi boire.
    any: bool,
    /// Jusqu'où va ce palier.
    reach: i32,
    /// Premier carreau dont les vasques n'ont pas été lues, en cercles carrés autour du départ.
    tile: i32,
    stage: Stage,
}

#[derive(Clone, Copy, Debug)]
enum Stage {
    Start,
    /// Des cercles autour d'un nageur, à partir de celui-ci.
    Ashore(i32),
    Lakes,
    /// Les vasques, plus près que la rive de lac déjà trouvée.
    Basins(Option<Found>),
}

impl Seek {
    /// De quoi boire : [`Springs::nearest`].
    pub fn new(at: Vec2, limit: i32) -> Self {
        Self {
            at: wrapped(i64::from(at.x), at.y),
            limit,
            any: false,
            reach: FIRST_MM.min(limit),
            tile: 0,
            stage: Stage::Start,
        }
    }

    /// Où reprendre pied : [`Springs::shore`].
    pub fn ashore(at: Vec2, limit: i32) -> Self {
        Self {
            any: true,
            ..Self::new(at, limit)
        }
    }
}

/// Le carreau de ce rang : du milieu vers le dehors, en cercles carrés.
fn tile(rank: i32) -> [i32; 2] {
    let ring = (rank.isqrt() + 1) / 2;
    if ring == 0 {
        return [0, 0];
    }
    let along = rank - (2 * ring - 1).pow(2);
    let (side, k) = (along / (2 * ring), along % (2 * ring) - ring);
    match side {
        0 => [k, -ring],
        1 => [ring, k],
        2 => [-k, ring],
        _ => [-ring, -k],
    }
}

/// Ce point est-il à `gap` mm au plus du cercle qui contient toute l'eau d'une vasque ? D'une vasque
/// allongée, l'eau peut donc être plus loin que `gap`, jamais plus près. Pour ce qui s'en écarte :
/// plantes, bêtes, gîtes.
pub fn basin_within(ground: &Ground<WorldMap>, at: Vec2, gap: i32) -> bool {
    let close = basins_near(ground, at, WIDEST_MM + gap);
    (close.iter()).any(|basin| apart(at, basin.at).length() <= basin.radius_mm + gap)
}

/// Où le repère mène pour boire à cette vasque : au bord de l'eau, côté berge douce. Le choix n'est
/// écrit qu'ici.
fn goal(basin: &Basin) -> Vec2 {
    basin.bank
}

/// Où la bouche d'un corps cherche l'eau d'une vasque dont le milieu est à `by` : le long du segment qui
/// y mène, puis tout au bout de sa portée, de part et d'autre. L'eau est d'un seul tenant : si elle
/// commence à portée, ou bien elle dépasse, et passe sous ce cercle, ou bien son milieu est à portée.
fn mouths(by: Vec2, reach: i32) -> impl Iterator<Item = Vec2> {
    let far = by.length();
    let along = move |mm: i32| {
        let part = |v: i32| (i64::from(v) * i64::from(mm) / i64::from(far.max(1))) as i32;
        Vec2 {
            x: part(by.x),
            y: part(by.y),
        }
    };
    let last = far.min(reach);
    let segment = (0..=last / PROBE_MM).map(move |k| along(last - k * PROBE_MM));
    let edge = if far > 0 {
        along(reach)
    } else {
        Vec2 { x: reach, y: 0 }
    };
    // Un demi-tour de cercle, en pas : `reach` fois 22/7.
    let steps = (i64::from(reach) * 22 / 7 / i64::from(PROBE_MM)) as i32 + 1;
    let fan = (1..=steps).flat_map(move |k| {
        let turn = (k * 32_768 / steps) as u16;
        [turn, turn.wrapping_neg()].map(|turn| edge.rotated(turn))
    });
    segment.chain(std::iter::once(Vec2::default())).chain(fan)
}

/// Où la bouche cherche l'eau d'un lac ou de la mer, dont le bord est large : sous le corps, puis à seize
/// caps au bout de sa portée ; un grand corps, à huit caps à mi-chemin aussi.
fn ring_of_mouths(reach: i32) -> impl Iterator<Item = Vec2> {
    let ring = |far: i32, count: u16| {
        (0..count)
            .map(move |k| Vec2 { x: far, y: 0 }.rotated((65_536 / u32::from(count)) as u16 * k))
    };
    let half = (reach > LONG_MOUTH_MM).then(|| ring(reach / 2, 8));
    std::iter::once(Vec2::default())
        .chain(half.into_iter().flatten())
        .chain(ring(reach, 16))
}

impl Springs {
    pub fn read(map: &WorldMap) -> Self {
        let lakes = Lakes::shared(map);
        let sleeps = |lake: &Lake| {
            !lake.cells.iter().any(|(column, row)| {
                let cell = *row as usize * COLUMNS + column.rem_euclid(COLUMNS as i64) as usize;
                let out = map.downstream(cell);
                map.lake_level_mm(out) != Some(lake.level_mm) && map.waters()[out] != Cover::Land
            })
        };
        let foul = (0..lakes.all.len()).filter(|number| sleeps(&lakes.all[*number]));
        Self {
            foul: foul.collect(),
            lakes,
            close: RefCell::new(None),
        }
    }

    /// L'eau à portée de bouche d'un corps posé là, pour [`super::Senses::water`] : sous lui ou à
    /// `reach` mm autour de lui ([`crate::vitals::Body::mouth_reach`]) ; la douce d'abord, puis la
    /// croupie, puis la mer. Ne lit le sol que dans l'eau ou à son bord.
    pub fn at_hand(&self, ground: &Ground<WorldMap>, at: Vec2, reach: i32) -> Option<Water> {
        let at = wrapped(i64::from(at.x), at.y);
        if self.basin_at_hand(ground, at, reach) {
            return Some(Water::Fresh);
        }
        let mut best = None;
        for by in ring_of_mouths(reach) {
            match self.under(ground, moved(at, by)) {
                Some(Water::Fresh) => return Some(Water::Fresh),
                Some(water) if best != Some(Water::Foul) => best = Some(water),
                _ => {}
            }
        }
        best
    }

    /// Une vasque est petite et son bord fait des anses : huit points autour d'un corps passeraient à
    /// côté. La bouche la cherche donc de près en près ([`mouths`]), dans son vrai contour.
    fn basin_at_hand(&self, ground: &Ground<WorldMap>, at: Vec2, reach: i32) -> bool {
        let square = [at.x, at.y].map(|v| v.div_euclid(SQUARE_MM));
        let mut close = self.close.borrow_mut();
        let known = close.take();
        let known = known.filter(|c| c.square == square && c.reach == reach);
        let close = close.insert(known.unwrap_or_else(|| {
            let [x, y] = square.map(|k| k * SQUARE_MM + SQUARE_MM / 2);
            let limit = SQUARE_MM * 3 / 4 + reach + WIDEST_MM;
            Close {
                square,
                reach,
                basins: basins_near(ground, Vec2 { x, y }, limit),
            }
        }));
        close.basins.iter().any(|basin| {
            let by = apart(at, basin.at);
            by.length() <= reach + WIDEST_MM
                && mouths(by, reach)
                    .any(|by| self.under(ground, moved(at, by)) == Some(Water::Fresh))
        })
    }

    /// Ce point est-il au fond de l'eau, en pleine mer ou dans un lac, là où aucun corps n'a pied
    /// ([`SUNK_MM`]) ? Sur la banquise, non.
    pub fn drowns(&self, ground: &Ground<WorldMap>, at: Vec2) -> bool {
        let at = wrapped(i64::from(at.x), at.y);
        (self.sound(ground, at)).is_some_and(|(_, deep)| deep > SUNK_MM)
    }

    /// L'eau en ce point exact ; un film ne compte pas.
    fn under(&self, ground: &Ground<WorldMap>, at: Vec2) -> Option<Water> {
        self.sound(ground, at).map(|(water, _)| water)
    }

    /// L'eau en ce point exact, et sa profondeur (mm).
    fn sound(&self, ground: &Ground<WorldMap>, at: Vec2) -> Option<(Water, i32)> {
        let map = ground.map();
        let cell = cell_at(at);
        // Sous la banquise, l'eau ne s'atteint pas.
        let open = |near: usize| map.waters()[near] == Cover::Sea && map.altitudes_mm()[near] <= 0;
        let sea = disc(cell, 2).any(|(near, far)| far <= 2 && open(near));
        let level = fresh_level_mm(ground, &self.lakes, at);
        if level.is_none() && !sea {
            return None;
        }
        let height = ground.height_mm(i64::from(at.x), i64::from(at.y));
        let salt = -height > FILM_MM;
        if salt && open(cell) {
            return Some((Water::Salt, -height));
        }
        if let Some(level) = level.filter(|level| level - height > FILM_MM) {
            let foul = self.is_foul(ground, at, level);
            let water = if foul { Water::Foul } else { Water::Fresh };
            return Some((water, level - height));
        }
        (salt && sea).then_some((Water::Salt, -height))
    }

    /// L'eau dont `level` est le niveau en ce point est-elle celle d'un lac croupi ? Le plus haut des
    /// niveaux l'emporte : là où deux nappes se recouvrent, c'est la sienne que l'on voit.
    fn is_foul(&self, ground: &Ground<WorldMap>, at: Vec2, level: i32) -> bool {
        let (x, y) = (i64::from(at.x), i64::from(at.y));
        let holds = |number: &usize| {
            gap(&self.lakes.all[*number], at) == 0
                && self.lakes.level_of(ground, *number, x, y) == Some(level)
        };
        self.foul.iter().any(holds)
            && basin_at(ground, at).is_none_or(|basin| basin.level_mm < level)
    }

    /// L'eau douce visible la plus proche à `limit` mm au plus : sa distance à vol d'oiseau (mm), et
    /// un point où l'on boit les pieds au fond : ce point-ci s'il est dans l'eau peu profonde, la berge
    /// douce d'une vasque, ou le bord d'un lac à un pas de sa nappe près (6 m), même du milieu de ce
    /// lac. L'eau croupie ne compte pas.
    ///
    /// Chercher une vasque neuve coûte plus d'une milliseconde : en jeu, sur un fil, bout par bout
    /// ([`Springs::seek`]).
    pub fn nearest(&self, ground: &Ground<WorldMap>, at: Vec2, limit: i32) -> Option<Found> {
        self.finish(ground, Seek::new(at, limit))
    }

    /// Où reprendre pied, à `limit` mm au plus, à 6 m près : la berge la plus proche, de quelque eau que
    /// ce soit, mer comprise. Là où l'on a déjà pied, la place même.
    pub fn shore(&self, ground: &Ground<WorldMap>, at: Vec2, limit: i32) -> Option<Found> {
        self.finish(ground, Seek::ashore(at, limit))
    }

    fn finish(&self, ground: &Ground<WorldMap>, mut seek: Seek) -> Option<Found> {
        loop {
            if let Some(found) = self.seek(ground, &mut seek) {
                return found;
            }
        }
    }

    /// Un bout de recherche : `Some` quand la réponse est là, celle de [`Springs::nearest`] ou de
    /// [`Springs::shore`]. Un lac trouvé d'abord borne les vasques qu'il reste à lire.
    pub fn seek(&self, ground: &Ground<WorldMap>, seek: &mut Seek) -> Option<Option<Found>> {
        let at = seek.at;
        match seek.stage {
            Stage::Start => {
                let deep = match self.sound(ground, at) {
                    Some((water, deep)) if seek.any || water == Water::Fresh => Some(deep),
                    _ => None,
                };
                if deep.map_or(seek.any, |deep| deep <= FOOTING_MM) {
                    return Some(Some((0, at)));
                }
                let swims = deep.is_some() && (seek.any || basin_at(ground, at).is_none());
                seek.stage = if swims {
                    Stage::Ashore(1)
                } else {
                    Stage::Lakes
                };
            }
            Stage::Ashore(ring) => {
                let last = seek.limit / PITCH_MM as i32;
                let next = ring + RINGS;
                let shore = self.ashore(ground, seek, ring..next.min(last + 1));
                if shore.is_some() || seek.any && next > last {
                    return Some(shore);
                }
                seek.stage = if next > last {
                    Stage::Lakes
                } else {
                    Stage::Ashore(next)
                };
            }
            Stage::Lakes => {
                seek.stage = Stage::Basins(self.nearest_lake(ground, at, seek.reach));
            }
            Stage::Basins(shore) => {
                let reach = shore.map_or(seek.reach, |(far, _)| far);
                // Une vasque lue le reste : on lit d'abord tout l'alentour, un carreau à la fois.
                let rings = (reach + WIDEST_MM + TILE_MM / 2) / TILE_MM;
                if seek.tile < (2 * rings + 1).pow(2) {
                    let [x, y] = tile(seek.tile).map(|k| k * TILE_MM);
                    basins_near(ground, moved(at, Vec2 { x, y }), TILE_MM / 2);
                    seek.tile += 1;
                    return None;
                }
                let found = self.nearest_basin(ground, at, reach).or(shore);
                if found.is_some() || seek.reach >= seek.limit {
                    return Some(found);
                }
                seek.reach = (seek.reach + seek.reach.min(FARTHER_MM)).min(seek.limit);
                seek.stage = Stage::Lakes;
            }
        }
        None
    }

    /// Le but d'une vasque peut être plus près que son milieu : on lit un rayon de plus.
    fn nearest_basin(&self, ground: &Ground<WorldMap>, at: Vec2, reach: i32) -> Option<Found> {
        let mut goals: Vec<(i32, Vec2, Vec2)> = basins_near(ground, at, reach + WIDEST_MM)
            .iter()
            .map(|basin| (apart(at, goal(basin)).length(), goal(basin), basin.at))
            .filter(|(far, ..)| *far <= reach)
            .collect();
        goals.sort_by_key(|(far, ..)| *far);
        goals
            .into_iter()
            .find(|(_, _, middle)| self.under(ground, *middle) == Some(Water::Fresh))
            .map(|(far, place, _)| (far, place))
    }

    fn nearest_lake(&self, ground: &Ground<WorldMap>, at: Vec2, limit: i32) -> Option<Found> {
        let lakes = self.lakes.all.iter().enumerate();
        let mut lakes: Vec<(i64, usize)> = lakes
            .map(|(number, lake)| (gap(lake, at), number))
            .filter(|(gap, number)| *gap <= i64::from(limit) && !self.foul.contains(number))
            .collect();
        lakes.sort_unstable();
        let mut best = None;
        for (gap, number) in lakes {
            let most = best.map_or(limit, |(far, _)| far);
            if gap > i64::from(most) {
                break;
            }
            best = self.nearest_shore(ground, number, at, most).or(best);
        }
        best
    }

    /// Le bord de ce lac, vu de dehors : le plus proche sommet de sa nappe qui a assez d'eau, à `most` mm au
    /// plus, puis de là vers `at` jusqu'où l'on a pied.
    fn nearest_shore(
        &self,
        ground: &Ground<WorldMap>,
        number: usize,
        at: Vec2,
        most: i32,
    ) -> Option<Found> {
        let sheet = self.lakes.sheet(ground, number)?;
        let turn = i64::from(WIDTH_MM);
        let [x, y] = within(&self.lakes.all[number], at);
        let mut knots: BinaryHeap<Reverse<(i64, i64, i64)>> = (sheet.laid.iter().enumerate())
            .filter(|(_, laid)| **laid)
            .filter_map(|(k, _)| {
                let [i, j] = [k % sheet.wide, k / sheet.wide].map(|v| v as i64 * PITCH_MM);
                let (dx, dy) = ((i - x + turn / 2).rem_euclid(turn) - turn / 2, j - y);
                let far = dx * dx + dy * dy;
                (far <= i64::from(most).pow(2)).then_some(Reverse((far, dx, dy)))
            })
            .collect();
        while let Some(Reverse((_, dx, dy))) = knots.pop() {
            let place = wrapped(i64::from(at.x) + dx, at.y + dy as i32);
            let water = self.sound(ground, place);
            if let Some((_, deep)) = water.filter(|w| w.0 == Water::Fresh && w.1 >= SHALLOW_MM) {
                // De là, vers celui qui cherche : le bord est à moins de deux pas.
                let back = apart(place, at);
                let far = back.length();
                let place = if deep > FOOTING_MM && far > 0 {
                    let near = far.min(2 * PITCH_MM as i32);
                    let part = |v: i32| (i64::from(v) * i64::from(near) / i64::from(far)) as i32;
                    let toward = Vec2 {
                        x: part(back.x),
                        y: part(back.y),
                    };
                    (self.edge(ground, place, toward, false)).unwrap_or(place)
                } else {
                    place
                };
                return Some((apart(at, place).length(), place));
            }
        }
        None
    }

    /// Autour d'un nageur, la place la plus proche où l'on a pied, sur ces cercles de plus en plus grands :
    /// un point tous les 12 m environ jusqu'à 250 m, puis [`WAYS`] par cercle.
    fn ashore(&self, ground: &Ground<WorldMap>, seek: &Seek, rings: Range<i32>) -> Option<Found> {
        let (at, pitch) = (seek.at, PITCH_MM as i32);
        let spots = rings.flat_map(|ring| {
            let count = (3 * ring).clamp(16, WAYS);
            (0..count).map(move |k| (ring, (k * 65_536 / count) as u16))
        });
        spots
            .filter_map(|(ring, turn)| {
                let far = |ring: i32| {
                    let by = Vec2 {
                        x: ring * pitch,
                        y: 0,
                    };
                    moved(at, by.rotated(turn))
                };
                if (self.depth(ground, far(ring), seek.any)).is_some_and(|deep| deep > FOOTING_MM) {
                    return None;
                }
                let deep = far(ring - 1);
                self.edge(ground, deep, apart(deep, far(ring)), seek.any)
            })
            .map(|place| (apart(at, place).length(), place))
            .next()
    }

    /// La profondeur de l'eau douce, ou de n'importe quelle eau (`any`).
    fn depth(&self, ground: &Ground<WorldMap>, at: Vec2, any: bool) -> Option<i32> {
        let water = self.sound(ground, at);
        let water = water.filter(|(water, _)| any || *water == Water::Fresh);
        water.map(|(_, deep)| deep)
    }

    /// Entre une place où l'eau est trop profonde et celle qui est à `by` d'elle, à sec ou presque : la
    /// première où l'on a pied et assez d'eau pour boire. `None` : la berge y tombe à pic.
    fn edge(&self, ground: &Ground<WorldMap>, deep: Vec2, by: Vec2, any: bool) -> Option<Vec2> {
        let along = |part: i64| {
            let part = |v: i32| (i64::from(v) * part / 4_096) as i32;
            moved(
                deep,
                Vec2 {
                    x: part(by.x),
                    y: part(by.y),
                },
            )
        };
        let (mut wet, mut dry, mut next) = (0, 4_096, 4_096);
        while dry - wet > 1 {
            match self.depth(ground, along(next), any) {
                Some(deep) if deep > FOOTING_MM => wet = next,
                Some(deep) if deep >= SHALLOW_MM => return Some(along(next)),
                _ => dry = next,
            }
            next = (wet + dry) / 2;
        }
        None
    }
}

/// La place d'un point depuis le coin nord-ouest de l'étendue d'un lac (mm), `x` dans un tour.
fn within(lake: &Lake, at: Vec2) -> [i64; 2] {
    let corner = [lake.corner.0, lake.corner.1].map(|k| k * i64::from(CELL_MM));
    [
        (i64::from(at.x) - corner[0]).rem_euclid(i64::from(WIDTH_MM)),
        i64::from(at.y) - corner[1],
    ]
}

/// D'un point au bord de l'étendue d'un lac (mm) : jamais plus que la distance à son eau.
fn gap(lake: &Lake, at: Vec2) -> i64 {
    let [x, y] = within(lake, at);
    let [wide, tall] = [lake.size.0, lake.size.1].map(|cells| cells * i64::from(CELL_MM));
    let across = (x - wide).max(0).min(i64::from(WIDTH_MM) - x);
    let down = (y - tall).max(-y).max(0);
    (across * across + down * down).isqrt()
}

fn wrapped(x: i64, y: i32) -> Vec2 {
    Vec2 {
        x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
        y,
    }
}

fn moved(at: Vec2, by: Vec2) -> Vec2 {
    wrapped(i64::from(at.x) + i64::from(by.x), at.y + by.y)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::planet::{center_of, DEPTH_MM};
    use crate::wild::PAST_POLE;
    use std::sync::OnceLock;

    /// La carte coûte deux minutes en debug : une seule pour tous.
    fn ground() -> &'static Ground<WorldMap> {
        static GROUND: OnceLock<Ground<WorldMap>> = OnceLock::new();
        GROUND.get_or_init(|| Ground::world(1))
    }

    /// Les carreaux de la recherche couvrent un carré plein, chacun une fois.
    #[test]
    fn the_tiles_fill_the_square() {
        for ring in 0..6 {
            let seen: std::collections::BTreeSet<_> =
                (0..(2 * ring + 1i32).pow(2)).map(tile).collect();
            let whole = (-ring..=ring).flat_map(|x| (-ring..=ring).map(move |y| [x, y]));
            assert_eq!(seen, whole.collect());
        }
    }

    /// Là où une autre nappe recouvre un lac croupi, ou dans l'étendue d'un tel lac mais hors de sa
    /// nappe, l'eau que l'on voit n'est pas la sienne : elle n'est pas croupie.
    #[test]
    fn only_the_water_of_a_foul_lake_is_foul() {
        let ground = ground();
        let mut springs = Springs::read(ground.map());
        let lakes = Arc::clone(&springs.lakes);
        let (mut foul, mut fresh) = (0, 0);
        for (number, lake) in lakes.all.iter().enumerate().take(40) {
            springs.foul = vec![number];
            for (column, row) in &lake.cells {
                let middle = |k: i64| k * i64::from(CELL_MM) + i64::from(CELL_MM / 2);
                let at = wrapped(middle(*column), middle(*row) as i32);
                if springs.under(ground, at).is_none() || basin_at(ground, at).is_some() {
                    continue;
                }
                let Some(level) = fresh_level_mm(ground, &lakes, at) else {
                    continue;
                };
                foul += u32::from(springs.is_foul(ground, at, level));
                assert!(!springs.is_foul(ground, at, level + 1), "{at:?}");
            }
            // Les vasques de son étendue sont douces.
            let [wide, tall] = [lake.size.0, lake.size.1].map(|cells| cells * i64::from(CELL_MM));
            let corner = [lake.corner.0, lake.corner.1].map(|k| k * i64::from(CELL_MM));
            let middle = wrapped(corner[0] + wide / 2, (corner[1] + tall / 2) as i32);
            for basin in basins_near(ground, middle, (wide.max(tall) as i32).min(400_000)) {
                if gap(lake, basin.at) == 0 {
                    assert_eq!(springs.under(ground, basin.at), Some(Water::Fresh));
                    fresh += 1;
                }
            }
        }
        println!("{foul} cases croupies, {fresh} vasques dans l'étendue d'un lac croupi");
        assert!(foul > 100, "{foul}");
    }

    /// Le fond de la mer et celui d'un lac profond noient un gîte ; l'eau où l'on a presque pied, les lieux
    /// de naissance et la banquise, non. L'eau se lit dans n'importe quel tour du monde, et la mer du bord
    /// se prolonge au-delà des pôles.
    #[test]
    fn a_lost_den_lies_under_deep_water() {
        let ground = ground();
        let map = ground.map();
        let springs = Springs::read(map);
        let drowns = |at| springs.drowns(ground, at);
        let sea = |k: &usize| map.waters()[*k] == Cover::Sea;
        let some = |fits: &dyn Fn(i32) -> bool| -> Vec<Vec2> {
            let cells = (0..map.waters().len()).step_by(997);
            let cells = cells.filter(|k| sea(k) && fits(map.altitudes_mm()[*k]));
            cells.map(center_of).take(20).collect()
        };
        let (deep, ice) = (some(&|high| high < -20_000), some(&|high| high > 0));
        assert!(deep.len() == 20 && ice.len() == 20);
        for at in deep {
            let east = Vec2 {
                x: at.x + WIDTH_MM,
                ..at
            };
            assert!(drowns(at) && drowns(east), "{at:?}");
        }
        for at in ice {
            assert!(!drowns(at), "{at:?}");
        }
        for (site, at) in map.birthplaces() {
            assert!(!drowns(at), "{site}");
        }

        // Les plus petits lacs : une place profonde et une peu profonde de chacun, hors des vasques.
        let mut lakes: Vec<_> = springs.lakes.all.iter().collect();
        lakes.sort_by_key(|lake| lake.cells.len());
        let (mut sunk, mut shallow) = (0, 0);
        for lake in lakes.into_iter().take(12) {
            let middle = |k: i64| k * i64::from(CELL_MM) + i64::from(CELL_MM / 2);
            let spots = (lake.cells.iter()).map(|(c, r)| wrapped(middle(*c), middle(*r) as i32));
            let depth = |at: &Vec2| lake.level_mm - ground.height_mm(at.x.into(), at.y.into());
            let spots: Vec<_> = spots.filter(|at| basin_at(ground, *at).is_none()).collect();
            let at = |depths: Range<i32>| spots.iter().find(|at| depths.contains(&depth(at)));
            if let Some(at) = at(4_200..i32::MAX) {
                assert!(drowns(*at), "{at:?}");
                sunk += 1;
            }
            if let Some(at) = at(1_000..3_000) {
                assert!(springs.under(ground, *at).is_some(), "{at:?}");
                assert!(!drowns(*at), "{at:?}");
                shallow += 1;
            }
        }
        assert!(sunk >= 3 && shallow >= 3, "{sunk} {shallow}");

        for (y, row) in [(-PAST_POLE, 0), (DEPTH_MM + PAST_POLE, DEPTH_MM - 1)] {
            for x in (0..8).map(|k| k * (WIDTH_MM / 8)) {
                let edge = cell_at(Vec2 { x, y: row });
                let open = sea(&edge) && map.altitudes_mm()[edge] < -20_000;
                assert!(open && drowns(Vec2 { x, y }), "{x} {y}");
            }
        }
    }
}
