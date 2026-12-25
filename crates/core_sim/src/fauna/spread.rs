//! Qui vit où : des aires d'une à quatre provinces d'un seul tenant (règles 17, 18, 23 et 38).
//!
//! Quatre couches couvrent chacune toutes les provinces : deux d'espèces plus faibles que le
//! joueur, une de son niveau, une plus forte. Chaque province a ainsi son compte. Sur la glace, une
//! île ou presque rien de terre, seules la première et la dernière. Dans une couche, chaque province
//! change d'aire au hasard, jusqu'à ce que toutes les contraintes tiennent (recuit simulé, en entiers).

use super::{
    shuffle, Province, BEARS_HEAT, BEARS_HEIGHT, BEARS_WATER, COLUMNS, FAR_DANGER_PC, ICE_BELOW,
    LEAST_LAND, MOST_DANGER_PC, MOST_PROVINCES, MOST_SPECIES, PROVINCES, RESERVED,
};
use crate::Rng;

const LAYERS: usize = 4;
/// Couche des espèces du niveau du joueur, et des plus fortes.
const EQUAL: usize = 2;
const ABOVE: usize = 3;
/// Déplacements par essai, et essais avant d'accepter une carte imparfaite.
const TURNS: u32 = 25_000;
const TRIES: u32 = 8;
/// Chance de départ d'accepter un pas en arrière, en pour mille ; elle baisse jusqu'à 0.
const HEAT_PM: u32 = 10;
/// Prix d'une paire de voisines mal assorties, face à une espèce de trop.
const PAIR_PRICE: i32 = 3;

/// L'aire d'une espèce et son écart de départ.
#[derive(Clone, Copy, Debug)]
pub(super) struct Spot {
    pub layer: usize,
    pub range: u32,
    pub start: i32,
}

fn has(range: u32, p: usize) -> bool {
    (range >> p) & 1 == 1
}

/// Provinces d'un ensemble, dans l'ordre.
pub(super) fn each(range: u32) -> impl Iterator<Item = usize> {
    let mut left = range;
    std::iter::from_fn(move || {
        let p = left.trailing_zeros() as usize;
        left &= left.wrapping_sub(1);
        (p < PROVINCES).then_some(p)
    })
}

fn set_of(fits: impl Fn(usize) -> bool) -> u32 {
    (0..PROVINCES)
        .filter(|p| fits(*p))
        .fold(0, |set, p| set | (1 << p))
}

/// Combien d'espèces demande chaque province de terre (règle 17). Celles qui ne sont dans aucun des
/// deux ensembles, la glace et presque rien de terre, se contentent de deux.
pub(super) struct Tables {
    /// Quatre au moins ; toujours la province où l'on naît, et les carrefours ([`crossroads`]).
    pub full: u32,
    /// Une île, coupée de toutes ses voisines : deux, et une troisième s'il reste des places.
    isles: u32,
}

impl Tables {
    pub(super) fn of(provinces: &[Province; PROVINCES], birth: usize) -> Self {
        let rich = |p: usize| {
            p != birth && provinces[p].land >= LEAST_LAND && provinces[p].temperature >= ICE_BELOW
        };
        let joined = |p: usize| (0..PROVINCES).any(|q| linked(provinces, p, q));
        Self {
            full: set_of(|p| p == birth || (rich(p) && joined(p)) || crossroads(provinces, p)),
            isles: set_of(|p| rich(p) && !joined(p)),
        }
    }
}

/// Pas d'une province à l'autre ; l'est rejoint l'ouest.
fn steps(a: usize, b: usize) -> usize {
    let across = (a % COLUMNS).abs_diff(b % COLUMNS);
    across.min(COLUMNS - across) + (a / COLUMNS).abs_diff(b / COLUMNS)
}

/// On va de l'une à l'autre à pied : elles se touchent, et pas seulement par la mer.
fn linked(provinces: &[Province; PROVINCES], a: usize, b: usize) -> bool {
    let eastward = |a: usize, b: usize| {
        a / COLUMNS == b / COLUMNS && (a + 1) % COLUMNS == b % COLUMNS && provinces[a].by_land[0]
    };
    let southward = |a: usize, b: usize| a + COLUMNS == b && provinces[a].by_land[1];
    let land = provinces[a].land > 0 && provinces[b].land > 0;
    land && (eastward(a, b) || eastward(b, a) || southward(a, b) || southward(b, a))
}

/// Une même espèce supporte les deux provinces.
fn alike(a: &Province, b: &Province) -> bool {
    (a.temperature - b.temperature).abs() <= BEARS_HEAT
        && (a.water - b.water).abs() <= BEARS_WATER
        && (a.altitude - b.altitude).abs() <= BEARS_HEIGHT
}

/// Trois voisines supportent son climat, mais aucune celui des deux autres : il faut une espèce à
/// partager avec chacune, donc plus de deux, même sur la glace.
fn crossroads(provinces: &[Province; PROVINCES], p: usize) -> bool {
    let near: Vec<usize> = (0..PROVINCES)
        .filter(|q| linked(provinces, p, *q) && alike(&provinces[p], &provinces[*q]))
        .collect();
    let apart = |a: usize, b: usize| !alike(&provinces[a], &provinces[b]);
    (near.iter().enumerate()).any(|(i, a)| {
        let far: Vec<usize> = near[i + 1..]
            .iter()
            .copied()
            .filter(|b| apart(*a, *b))
            .collect();
        far.iter().any(|b| far.iter().any(|c| apart(*b, *c)))
    })
}

struct Map {
    /// Provinces de chaque couche.
    layers: [u32; LAYERS],
    /// Voisines de chaque province, celles où l'on va à pied.
    near: [u32; PROVINCES],
    /// Provinces qu'une même espèce supporte avec celle-ci.
    alike: [u32; PROVINCES],
}

impl Map {
    fn of(provinces: &[Province; PROVINCES], full: u32) -> Self {
        let land = set_of(|p| provinces[p].land > 0);
        Self {
            layers: [land, full, full, land],
            near: std::array::from_fn(|a| set_of(|b| linked(provinces, a, b))),
            alike: std::array::from_fn(|a| set_of(|b| alike(&provinces[a], &provinces[b]))),
        }
    }

    /// D'un seul tenant.
    fn joined(&self, range: u32) -> bool {
        let mut reached = each(range).next().map_or(0, |p| 1 << p);
        loop {
            let next = each(reached).fold(reached, |set, p| set | (self.near[p] & range));
            if next == reached {
                return reached == range;
            }
            reached = next;
        }
    }
}

/// Pour chaque couche et chaque province, l'aire dont elle fait partie (0 : aucune).
type Areas = [[u32; PROVINCES]; LAYERS];

/// Prix des paires que forme une province avec ses voisines : une espèce partagée au moins si le
/// climat le permet, deux de différence au moins.
fn price(map: &Map, areas: &Areas, p: usize) -> i32 {
    let mut total = 0;
    for q in each(map.near[p]) {
        let (mut shared, mut apart) = (0, 0);
        for area in areas {
            if has(area[p], q) {
                shared += 1;
            } else {
                apart += i32::from(area[p] != 0) + i32::from(area[q] != 0);
            }
        }
        let cut_off = shared == 0 && has(map.alike[p], q);
        total += PAIR_PRICE * (i32::from(cut_off) + i32::from(apart < 2));
    }
    total
}

fn set_area(area: &mut [u32; PROVINCES], range: u32) {
    each(range).for_each(|p| area[p] = range);
}

/// Les aires de toutes les espèces, battues ; faux si une contrainte n'a pas pu tenir.
pub(super) fn draw(
    rng: &mut Rng,
    provinces: &[Province; PROVINCES],
    birth: usize,
) -> (Vec<Spot>, bool) {
    let tables = Tables::of(provinces, birth);
    let map = Map::of(provinces, tables.full);
    // Le meilleur de quelques essais ; un archipel n'a rien à battre.
    let tries = if map.near == [0; PROVINCES] { 1 } else { TRIES };
    let (mut areas, mut fault) = settle(rng, &map);
    for _ in 1..tries {
        if fault == (0, 0) {
            break;
        }
        let again = settle(rng, &map);
        if again.1 < fault {
            (areas, fault) = again;
        }
    }

    let mut spots = Vec::new();
    for (layer, area) in areas.iter().enumerate() {
        // Une aire se lit une fois, à sa première province.
        let first = |p: &usize| area[*p].trailing_zeros() as usize == *p;
        spots.extend(
            each(map.layers[layer])
                .filter(first)
                .map(|p| (layer, area[p])),
        );
    }
    shuffle(rng, &mut spots);
    while spots.len() > MOST_SPECIES {
        // Trop de terres isolées : on retire d'abord les espèces du niveau du joueur,
        // puis les faibles en double, des plus petites aires aux plus grandes.
        let spare = (0..spots.len())
            .filter(|i| !has(spots[*i].1, birth))
            .min_by_key(|i| {
                let (layer, range) = spots[*i];
                ([2, 1, 0, 3][layer], range.count_ones())
            });
        let Some(spare) = spare else { break };
        spots.remove(spare);
    }
    fill(rng, &map, &tables, &mut spots);
    shuffle(rng, &mut spots);

    let spots = spots
        .into_iter()
        .map(|(layer, range)| {
            let away = each(range).map(|p| steps(p, birth) as u32).min();
            let danger = (away.unwrap_or(0).saturating_sub(1) * FAR_DANGER_PC).min(MOST_DANGER_PC);
            let start = match layer {
                ABOVE => 1 + i32::from(rng.below(100) < danger),
                EQUAL => 0,
                _ => rng.range(-2, -1),
            };
            Spot {
                layer,
                range,
                start,
            }
        })
        .collect();
    (spots, fault.0 == 0)
}

/// Bat les aires jusqu'à ce que tout tienne, [`TURNS`] fois au plus. Rend aussi ce qui cloche encore :
/// d'abord les paires mal assorties et les espèces au-delà du plafond, puis celles qui prennent une
/// des places gardées ([`RESERVED`]). Les secondes valent un nouvel essai, pas un drapeau.
fn settle(rng: &mut Rng, map: &Map) -> (Areas, (i32, i32)) {
    let mut areas: Areas =
        std::array::from_fn(|l| std::array::from_fn(|p| map.layers[l] & (1 << p)));
    let slots: i32 = map.layers.iter().map(|l| l.count_ones() as i32).sum();
    // Des aires assez grandes pour laisser des places à [`fill`].
    let spare = (slots * 2 / 5).min((MOST_SPECIES - RESERVED) as i32);
    let over = |count: i32| (count - spare).max(0);
    let mut count = slots;
    // Chaque paire est comptée des deux côtés.
    let mut pairs = (0..PROVINCES).map(|p| price(map, &areas, p)).sum::<i32>() / 2;
    for turn in 0..TURNS {
        if pairs == 0 && count <= spare {
            break;
        }
        let layer = rng.below(LAYERS as u32) as usize;
        let p = rng.below(PROVINCES as u32) as usize;
        let way = rng.below(5) as usize;
        let old = areas[layer][p];
        if old == 0 {
            continue;
        }
        // Rejoindre l'aire d'une voisine, ou s'isoler.
        let target = match each(map.near[p] & map.layers[layer]).nth(way) {
            Some(q) => areas[layer][q],
            None if way == 4 => 0,
            None => continue,
        };
        let (left, new) = (old & !(1 << p), target | (1 << p));
        if new == old
            || target.count_ones() >= MOST_PROVINCES
            || target & !map.alike[p] != 0
            || !map.joined(left)
        {
            continue;
        }
        let before = price(map, &areas, p);
        set_area(&mut areas[layer], left);
        set_area(&mut areas[layer], new);
        let gained = price(map, &areas, p) - before;
        let more = i32::from(target == 0) - i32::from(left == 0);
        let worse = gained + over(count + more) - over(count);
        let chance = HEAT_PM * (TURNS - turn) / TURNS;
        if worse > 0 && rng.below(1_000) >= chance / worse as u32 {
            set_area(&mut areas[layer], target);
            set_area(&mut areas[layer], old);
            continue;
        }
        pairs += gained;
        count += more;
    }
    let most = MOST_SPECIES as i32;
    let fault = pairs + (count - most).max(0);
    (areas, (fault, (count - (most - RESERVED as i32)).max(0)))
}

/// Quand il reste des places, une espèce du niveau du joueur : une première sur chaque île, puis une
/// seconde, une province sur deux (règle 23 : une ou deux).
fn fill(rng: &mut Rng, map: &Map, tables: &Tables, spots: &mut Vec<(usize, u32)>) {
    let mut free = tables.full;
    let [mut isles, mut order] =
        [tables.isles, tables.full].map(|set| each(set).collect::<Vec<_>>());
    shuffle(rng, &mut isles);
    shuffle(rng, &mut order);
    let left = (MOST_SPECIES - RESERVED).saturating_sub(spots.len());
    spots.extend(isles.into_iter().take(left).map(|p| (EQUAL, 1 << p)));
    for p in order {
        if spots.len() >= MOST_SPECIES - RESERVED {
            return;
        }
        if rng.below(2) == 0 || !has(free, p) {
            continue;
        }
        let mut range = 1 << p;
        for _ in 0..rng.below(MOST_PROVINCES) {
            let around = each(range).fold(0, |set, q| set | map.near[q]);
            let able: Vec<usize> = each(around & free & !range)
                .filter(|q| range & !map.alike[*q] == 0)
                .collect();
            if able.is_empty() {
                break;
            }
            range |= 1 << able[rng.below(able.len() as u32) as usize];
        }
        free &= !range;
        spots.push((EQUAL, range));
    }
}
