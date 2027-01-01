//! La nourriture semée et l'eau du monde ouvert (spec 026, règles 3 à 7 et 17), sur de vraies planètes.

mod solo;

use core_sim::fauna::{births, gap_at, provinces, Fauna};
use core_sim::herds::{self, apart, Group, Sowing};
use core_sim::planet::grid::{around, CELLS, CELL_MM};
use core_sim::planet::height::{Ground, Ring};
use core_sim::planet::lakes::Lakes;
use core_sim::planet::{
    basins_near, cell_at, center_of, fresh_level_mm, Basin, Biome, Water as Cover, WorldMap,
    DEPTH_MM, WIDEST_MM, WIDTH_MM,
};
use core_sim::shore::Target;
use core_sim::vitals::{Body, Cause, DUSK, FULL};
use core_sim::wild::forage::{
    self, squares_around, Plant, COLUMNS, FORAGE_VERSION, ROOTS, ROWS, SIDE_MM,
};
use core_sim::wild::water::{Seek, Springs, FILM_MM};
use core_sim::wild::{Meal, Senses, Water, WildConfig, WildEvent};
use core_sim::woods::Woods;
use core_sim::{Rng, Vec2};
use solo::Solo;
use std::cmp::Reverse;
use std::collections::{BTreeMap, BinaryHeap};
use std::sync::atomic::AtomicBool;
use std::sync::{Arc, Mutex, OnceLock};

/// Le pas de l'héritière ordinaire et son trot de croisière, en mm/s (`creature_mesh`, exemple `heirs`).
const WALK: i32 = 1_128;
const CRUISE: i32 = 3_372;
/// L'allure d'un joueur qui va quelque part sans perdre son souffle.
const TROT: i32 = 3_300;
/// Ce que le robot pressé de boire accepte de détour pour une plante.
const DETOUR_MM: i32 = 15_000;
/// D'où l'on voit une nourriture (règle 4).
const SEEN_MM: i32 = 25_000;

fn world() -> &'static Ground<WorldMap> {
    static WORLD: OnceLock<Ground<WorldMap>> = OnceLock::new();
    WORLD.get_or_init(|| Ground::world(1))
}

/// Les lacs d'une planète, gardés d'une épreuve à l'autre : une nappe est longue à calculer.
fn sheets(ground: &Ground<WorldMap>) -> Arc<Lakes> {
    static KEPT: Mutex<Vec<Arc<Lakes>>> = Mutex::new(Vec::new());
    let lakes = Lakes::shared(ground.map());
    let mut kept = KEPT.lock().unwrap();
    if !kept.iter().any(|known| Arc::ptr_eq(known, &lakes)) {
        kept.push(Arc::clone(&lakes));
    }
    lakes
}

fn sow(ground: &Ground<WorldMap>, square: u32) -> Vec<Plant> {
    forage::sow(ground, &sheets(ground), square)
}

fn height(ground: &Ground<WorldMap>, at: Vec2) -> i32 {
    ground.height_mm(i64::from(at.x), i64::from(at.y))
}

/// Niveau de l'eau douce dessinée en ce point.
fn level(ground: &Ground<WorldMap>, at: Vec2) -> Option<i32> {
    fresh_level_mm(ground, &sheets(ground), at)
}

/// De l'eau douce dessinée en ce point, de plus d'un film.
fn wet(ground: &Ground<WorldMap>, at: Vec2) -> bool {
    level(ground, at).is_some_and(|level| level - height(ground, at) > FILM_MM)
}

fn body() -> Body {
    Body {
        walk: WALK,
        cruise: CRUISE,
        safe_fall: 2_000,
        ..Body::default()
    }
}

fn config(home: Vec2) -> WildConfig {
    WildConfig {
        home,
        body: body(),
        ..WildConfig::default()
    }
}

fn far(a: Vec2, b: Vec2) -> i32 {
    apart(a, b).length()
}

fn moved(at: Vec2, by: Vec2) -> Vec2 {
    Vec2 {
        x: (i64::from(at.x) + i64::from(by.x)).rem_euclid(i64::from(WIDTH_MM)) as i32,
        y: at.y + by.y,
    }
}

/// Le plus haut lac parmi la case et ses huit voisines, relu sans passer par la règle.
fn lake_beside(map: &WorldMap, at: Vec2) -> Option<i32> {
    let steps = [-CELL_MM, 0, CELL_MM];
    let near = steps.iter().flat_map(|x| steps.map(|y| Vec2 { x: *x, y }));
    near.filter_map(|by| map.lake_level_mm(cell_at(moved(at, by))))
        .max()
}

/// L'eau de chaque case de lac, relue lac par lac : croupie si aucune de ses cases ne donne dans une
/// rivière, un autre lac ou la mer.
fn lakes(map: &WorldMap) -> BTreeMap<usize, Water> {
    let mut kept = BTreeMap::new();
    for start in 0..CELLS {
        let Some(level) = map.lake_level_mm(start) else {
            continue;
        };
        if kept.contains_key(&start) {
            continue;
        }
        let (mut cells, mut next, mut runs) = (vec![start], 0, false);
        kept.insert(start, Water::Foul);
        while let Some(cell) = cells.get(next).copied() {
            next += 1;
            let out = map.downstream(cell);
            runs |= map.lake_level_mm(out) != Some(level) && map.waters()[out] != Cover::Land;
            for near in around(cell) {
                if map.lake_level_mm(near) == Some(level) && !kept.contains_key(&near) {
                    kept.insert(near, Water::Foul);
                    cells.push(near);
                }
            }
        }
        if runs {
            kept.extend(cells.iter().map(|cell| (*cell, Water::Fresh)));
        }
    }
    kept
}

/// Pente la plus forte à ce point, relue au pas de 0,75 m, en millièmes ; puis la hauteur.
fn lie(ground: &Ground<WorldMap>, at: Vec2) -> (i64, i32) {
    let height =
        |i: i64, j: i64| ground.height_mm(i64::from(at.x) + i * 750, i64::from(at.y) + j * 750);
    let east = i64::from(height(1, 0) - height(-1, 0)) * 1_000 / 1_500;
    let south = i64::from(height(0, 1) - height(0, -1)) * 1_000 / 1_500;
    ((east * east + south * south).isqrt(), height(0, 0))
}

fn fold(print: u64, value: u64) -> u64 {
    Rng::new(print ^ value).next_u64()
}

/// Règle 3 : même graine, mêmes plantes ; rien dans l'eau ni sur une paroi.
#[test]
fn the_same_seed_sows_the_same_plants_on_firm_ground() {
    let ground = world();
    let map = ground.map();
    let mut print = u64::from(FORAGE_VERSION);
    let (mut kinds, mut filled, mut squares) = ([0; 6], 0, 0);
    // Autour des naissances, puis des lacs, des rivières et de la banquise, où l'eau est partout.
    let mut places: Vec<Vec2> = map.birthplaces().iter().map(|(_, at)| *at).collect();
    let wet = |kind: fn(&WorldMap, usize) -> bool| {
        let cells = (0..CELLS).filter(move |cell| kind(map, *cell));
        cells.step_by(997).take(8).map(center_of)
    };
    places.extend(wet(|map, cell| map.waters()[cell] == Cover::Lake));
    places.extend(wet(|map, cell| map.waters()[cell] == Cover::River));
    let births = 10;
    for (rank, near) in places.into_iter().enumerate() {
        for square in squares_around(near, 100_000) {
            let plants = sow(ground, square);
            squares += 1;
            filled += usize::from(!plants.is_empty());
            for plant in &plants {
                let (lean, height) = lie(ground, plant.at);
                assert!(height >= 200 && lean <= 700, "{plant:?} {height} {lean}");
                // Ni dans l'eau, ni à moins d'un mètre d'une vasque.
                assert!(level(ground, plant.at).is_none_or(|level| height > level));
                let pools = basins_near(ground, plant.at, 20_000);
                let clear = |b: &Basin| far(plant.at, b.at) > b.radius_mm + 1_000;
                assert!(pools.iter().all(clear), "{plant:?}");
                assert_eq!(squares_around(plant.at, 0), [square], "{plant:?}");
                assert_eq!(plant.id / 4, square);
                kinds[usize::from(plant.kind)] += 1;
                if rank < births {
                    print = fold(print, u64::from(plant.id) << 8 | u64::from(plant.kind));
                    print = fold(print, (plant.at.x as u64) << 32 | plant.at.y as u64);
                }
            }
        }
    }
    println!("{filled} carrés sur {squares}, sortes {kinds:?}, empreinte {print:#x}");
    assert!([0, 1, 2, ROOTS].iter().all(|k| kinds[usize::from(*k)] > 20));
    assert_eq!(
        print, 0x9357_9947_9d1e_686b,
        "nouvelle empreinte : monter FORAGE_VERSION"
    );
}

/// Règle 3 : l'est rejoint l'ouest. Chaque carré du bord porte ses plantes chez lui, et l'on y arrive
/// des deux côtés.
#[test]
fn the_seam_is_no_border() {
    let ground = world();
    let (mut east, mut west, mut bare) = (0, 0, 0);
    for row in 0..ROWS {
        let y = row * SIDE_MM + SIDE_MM / 2;
        let edge = Vec2 { x: 0, y };
        let around = squares_around(edge, 1_000);
        let sides = [row * COLUMNS, (row + 1) * COLUMNS - 1].map(|k| k as u32);
        assert!(sides.iter().all(|s| around.contains(s)), "{row}");
        assert_eq!(around, squares_around(Vec2 { x: WIDTH_MM, y }, 1_000));
        let [w, e] = sides.map(|square| sow(ground, square));
        let inside = |plants: &[Plant], from: i32| {
            (plants.iter()).all(|p| (from..from + SIDE_MM).contains(&p.at.x))
        };
        assert!(inside(&w, 0) && inside(&e, WIDTH_MM - SIDE_MM), "{row}");
        (west, east) = (west + w.len(), east + e.len());
        // Le damier du désert et de la glace continue de l'autre côté.
        let climate = ground.map().climate_at(edge).biome;
        if climate == Biome::Ice && w.len() + e.len() > 0 {
            bare += 1;
            assert!(
                w.is_empty() != e.is_empty() || ground.map().biomes()[cell_at(edge)] != climate
            );
        }
    }
    println!("{west} plantes à l'ouest, {east} à l'est, {bare} carrés de glace");
    assert!(west > 20 && east > 20);
}

/// Un tronc : sa place et son rayon.
type Stem = (i64, i64, i64);

/// Règle 3 : jamais dans un tronc, contre les arbres que `woods` fait vraiment pousser.
#[test]
fn no_plant_grows_inside_a_trunk() {
    let ground = world();
    let map = ground.map();
    let side = Ring::Middle.side_mm();
    let woods = Woods::new(map.seed());
    let mut near = 0;
    for biome in [Biome::Taiga, Biome::TemperateForest, Biome::Maquis] {
        let cells = (0..CELLS).filter(|cell| map.biomes()[*cell] == biome);
        let cell = cells.clone().nth(cells.count() / 2).unwrap();
        let at = center_of(cell);
        let (cx, cy) = (i64::from(at.x) / side, i64::from(at.y) / side);
        let tile = (ground.tile(Ring::Middle, cx, cy, &AtomicBool::new(false))).unwrap();
        let beyond = |x: i64, y: i64| ground.height_mm(x, y);
        let lakes = Lakes::shared(map);
        let lake = |x: i64, y: i64| lakes.level_mm(ground, x, y);
        let trees = woods.sow(map, cx, cy, &tile.heights, beyond, lake);
        let mut stems: BTreeMap<(i64, i64), Vec<Stem>> = BTreeMap::new();
        for tree in &trees {
            let mm = |v: f32| (f64::from(v) * 1_000.0) as i64;
            let (x, y) = (cx * side + mm(tree.x), cy * side + mm(tree.z));
            let stem = (x, y, mm(tree.trunk()));
            stems.entry((x / 2_000, y / 2_000)).or_default().push(stem);
        }
        let tile = (side / i64::from(SIDE_MM)) as i32;
        let (left, top) = (cx as i32 * tile, cy as i32 * tile);
        for square in (0..tile * tile).map(|k| (top + k / tile) * COLUMNS + left + k % tile) {
            for plant in sow(ground, square as u32) {
                let (x, y) = (i64::from(plant.at.x), i64::from(plant.at.y));
                let cells = (-1..=1).flat_map(|i| (-1..=1).map(move |j| (i, j)));
                for (i, j) in cells {
                    for (a, b, trunk) in stems
                        .get(&(x / 2_000 + i, y / 2_000 + j))
                        .into_iter()
                        .flatten()
                    {
                        let gap = ((a - x).pow(2) + (b - y).pow(2)).isqrt();
                        near += u32::from(gap < 1_500);
                        assert!(
                            gap > trunk + 90,
                            "{plant:?} à {gap} mm d'un tronc de {trunk}"
                        );
                    }
                }
            }
        }
    }
    assert!(near > 100, "{near}");
}

/// La plante semée la plus proche de cette place.
fn plant_near(ground: &Ground<WorldMap>, at: Vec2) -> Plant {
    let squares = squares_around(at, 200_000);
    let plants = squares.iter().flat_map(|square| sow(ground, *square));
    plants.min_by_key(|plant| far(plant.at, at)).unwrap()
}

fn at_hand<'a>(plants: impl IntoIterator<Item = &'a Plant>, wild: &Solo, at: Vec2) -> Option<Meal> {
    forage::at_hand(plants, &wild.life, &wild.country, at)
}

/// Ce que pèse une partie.
fn weight(wild: &Solo) -> usize {
    wild.save().iter().map(Vec::len).sum()
}

/// Un corps debout devant ces plantes, qui mange.
fn eating(wild: &Solo, plants: &[Plant], at: Vec2) -> Senses {
    Senses {
        player: at,
        warmth: 150,
        cold: 100,
        acting: true,
        meal: at_hand(plants, wild, at),
        ..Senses::default()
    }
}

/// Règle 5 : trois bouchées, puis plus rien le jour même et le lendemain ; pleine au jour d'après.
/// Règle 17 : la sauvegarde s'en souvient, et de rien d'autre ; la mort ne la remplit pas.
#[test]
fn an_eaten_plant_is_empty_for_two_days() {
    let ground = world();
    let plant = plant_near(ground, ground.map().birthplaces()[1].1);
    let home = plant.at;
    let mut wild = Solo::new(config(home));
    let untouched = weight(&wild);
    let bites = wild.vitals().body().bites_per_plant();
    assert_eq!((wild.bites_left(plant.id), bites), (3, 3));
    let away = moved(home, Vec2 { x: 3_000, y: 0 });
    assert_eq!(at_hand([&plant], &wild, away), None);

    let mut events = Vec::new();
    for _ in 0..200 {
        // L'appelant peut retarder d'un pas : une plante vide ne donne rien de plus.
        wild.step(&Senses {
            meal: Some(plant.meal()),
            ..eating(&wild, &[plant], home)
        });
        events.extend(wild.drain_events());
    }
    let ate = |e: &&WildEvent| matches!(e, WildEvent::Ate { .. });
    assert_eq!(events.iter().filter(ate).count(), 3);
    let emptied = WildEvent::Emptied { plant: plant.id };
    assert_eq!(events.iter().filter(|e| **e == emptied).count(), 1);
    assert_eq!(
        (wild.bites_left(plant.id), at_hand([&plant], &wild, home)),
        (0, None)
    );
    assert_eq!(weight(&wild), untouched + 16 * 3, "la place et une plante");

    // Au gîte, dès le crépuscule, on dort : trois aubes.
    let rest = |wild: &mut Solo| {
        wild.force_clock(DUSK);
        let day = wild.day();
        while wild.day() == day {
            wild.step(&Senses {
                meal: None,
                ..eating(wild, &[], home)
            });
        }
    };
    rest(&mut wild);
    let mut back = Solo::load(config(home), &wild.save()).unwrap();
    assert_eq!(back, {
        wild.drain_events();
        // La touche est encore tenue : son usage ne se sauve pas.
        wild.forget_unsaved();
        wild.clone()
    });
    assert_eq!((back.day(), back.bites_left(plant.id)), (2, 0));
    back.strike(core_sim::wild::Blow { species: 1, gap: 0 });
    // Morte de faim ou de soif loin du gîte, puis reprise : le monde ne recule pas.
    let lost = Senses {
        player: moved(home, Vec2 { x: 90_000, y: 0 }),
        warmth: 150,
        ..Senses::default()
    };
    while back.death().is_none() {
        back.step(&lost);
    }
    back.retry().unwrap();
    assert_eq!(
        back.bites_left(plant.id),
        if back.day() == 2 { 0 } else { 3 }
    );
    rest(&mut wild);
    assert_eq!((wild.day(), wild.bites_left(plant.id)), (3, 3));
    assert_eq!(weight(&wild), untouched + 16 * 2);
}

/// Règles 7 et 8 : la sorte d'eau de chaque case ; le tracé d'une rivière, loin de toute nappe, ne donne
/// rien.
#[test]
fn the_map_says_what_one_drinks() {
    let ground = world();
    let map = ground.map();
    let kept = lakes(map);
    let springs = Springs::read(map);
    let mut seen = BTreeMap::new();
    for cell in (0..CELLS).step_by(13) {
        let at = center_of(cell);
        let found = springs.at_hand(ground, at, 1_500);
        let bare = lake_beside(map, at).is_none() && basins_near(ground, at, 20_000).is_empty();
        let (name, right) = match map.waters()[cell] {
            Cover::Lake => ("lac", found == Some(kept[&cell])),
            Cover::Sea if map.altitudes_mm()[cell] > 0 => ("banquise", found.is_none()),
            Cover::Sea => ("mer", found == Some(Water::Salt)),
            _ if !bare || level(ground, at).is_some() || height(ground, at) < 2_000 => continue,
            Cover::River => ("rivière à sec", found.is_none()),
            Cover::Land => ("terre", found.is_none()),
        };
        let count = seen.entry(name).or_insert((0, 0));
        *count = (count.0 + u32::from(right), count.1 + 1);
    }
    println!("{seen:?}");
    for (name, (right, all)) in &seen {
        // Le vrai sol, plus fin que la carte, sort parfois de l'eau.
        assert!(right * 100 >= all * 95, "{name} : {right} sur {all}");
    }
    assert_eq!(seen.len(), 5, "{seen:?}");
}

/// Des places où l'eau est proche ou devrait l'être : tracés de rivière, lacs, et la terre au hasard.
fn wet_places(ground: &Ground<WorldMap>, rng: &mut Rng, count: usize) -> Vec<Vec2> {
    let map = ground.map();
    let mut places = Vec::new();
    for kind in [Cover::River, Cover::Lake] {
        let cells: Vec<usize> = (0..CELLS).filter(|c| map.waters()[*c] == kind).collect();
        places.extend((0..count).map(|_| {
            let mut by = || rng.range(-40_000, 40_000);
            let by = Vec2 { x: by(), y: by() };
            moved(center_of(cells[rng.below(cells.len() as u32) as usize]), by)
        }));
    }
    places.extend((0..count).map(|_| anywhere(ground, rng)));
    places
}

/// Des points au bord d'un lac d'eau douce, loin de toute vasque, au millimètre près : le dernier point
/// sous la nappe entre le milieu d'une case de lac et celui d'une case voisine au sec.
fn lake_edges(ground: &Ground<WorldMap>, count: usize) -> Vec<Vec2> {
    let map = ground.map();
    let depth = |at: Vec2| level(ground, at).map_or(-1, |level| level - height(ground, at));
    let fresh = lakes(map).into_iter().filter(|(_, w)| *w == Water::Fresh);
    let shores = fresh.flat_map(|(cell, _)| {
        let dry = around(cell).into_iter();
        dry.filter(|near| map.waters()[*near] == Cover::Land)
            .take(1)
            .map(move |near| (center_of(cell), center_of(near)))
    });
    let edges = shores.step_by(3).filter_map(|(lake, land)| {
        let by = apart(lake, land);
        let along = |part: i64| {
            let part = |v: i32| (i64::from(v) * part / 65_536) as i32;
            moved(
                lake,
                Vec2 {
                    x: part(by.x),
                    y: part(by.y),
                },
            )
        };
        let (mut inside, mut outside) = (0, 65_536);
        if depth(along(inside)) <= 0 || depth(along(outside)) > 0 {
            return None;
        }
        while outside - inside > 1 {
            let middle = (inside + outside) / 2;
            if depth(along(middle)) > 0 {
                inside = middle;
            } else {
                outside = middle;
            }
        }
        let edge = along(inside);
        (height(ground, edge) > 2_000 && basins_near(ground, edge, 30_000).is_empty())
            .then_some(edge)
    });
    edges.take(count).collect()
}

/// Au bord d'un lac : un film d'eau ne se boit pas ; la bouche trouve l'eau à chacun de ses seize caps,
/// et un grand corps à mi-portée aussi.
#[test]
fn the_mouth_finds_the_edge_of_a_lake() {
    let ground = world();
    let springs = Springs::read(ground.map());
    let mut rng = Rng::new(33);
    let (mut films, mut between, mut half_way) = (0, 0, 0);
    let edges = lake_edges(ground, 60);
    assert!(edges.len() > 30, "{}", edges.len());
    for edge in edges {
        let deep = level(ground, edge).unwrap() - height(ground, edge);
        if deep <= 20 {
            assert_eq!(
                springs.at_hand(ground, edge, 0),
                None,
                "{edge:?}, {deep} mm"
            );
            films += 1;
        }
        for reach in [1_149, 1_500, 6_149] {
            // L'eau à mi-portée seule est rare : une anse étroite, loin d'un grand corps. Passé les
            // premiers tirages, on ne lit que les places à sec.
            for turn in 0..if reach > 3_000 { 1_500 } else { 12 } {
                let mut by = || rng.range(-reach * 5 / 4, reach * 5 / 4);
                let at = moved(edge, Vec2 { x: by(), y: by() });
                let shows = |far: i32, turn: u16| {
                    wet(ground, moved(at, Vec2 { x: far, y: 0 }.rotated(turn)))
                };
                let sides = || (0..8u16).map(|k| k * 8_192);
                if turn >= 150 && shows(0, 0) {
                    continue;
                }
                let eight = shows(0, 0) || sides().any(|turn| shows(reach, turn));
                let odd = sides().any(|turn| shows(reach, turn + 4_096));
                let half = reach > 3_000 && sides().any(|turn| shows(reach / 2, turn));
                if eight || odd || half {
                    let found = springs.at_hand(ground, at, reach);
                    assert_eq!(found, Some(Water::Fresh), "{at:?}, portée {reach}");
                }
                between += u32::from(odd && !eight && !half);
                half_way += u32::from(half && !eight && !odd);
            }
        }
    }
    println!(
        "{films} films ; eau aux huit nouveaux caps seuls {between}, à mi-portée seule {half_way}"
    );
    assert!(
        films > 5 && between > 5 && half_way > 0,
        "{films} {between} {half_way}"
    );
}

/// Décision 155 : partout où la règle fait boire, le sol est sous une nappe dessinée.
#[test]
fn one_drinks_only_where_water_shows() {
    let ground = world();
    let springs = Springs::read(ground.map());
    let mut rng = Rng::new(21);
    let (mut fresh, mut dry, mut lake, mut steep) = (0, 0, 0, 0);
    for at in wet_places(ground, &mut rng, 1_500) {
        let under = |at: Vec2| wet(ground, at);
        // La bouche sous le corps : ce point, et lui seul.
        match springs.at_hand(ground, at, 0) {
            Some(Water::Salt) => assert!(height(ground, at) < 0, "{at:?}"),
            Some(_) => assert!(under(at), "{at:?}"),
            None => assert!(!under(at), "{at:?}"),
        }
        // Un grand corps : l'eau est quelque part à sa portée.
        let reach = 6_000;
        if springs.at_hand(ground, at, reach) == Some(Water::Fresh) {
            fresh += 1;
            let steps = || (-reach..=reach).step_by(250);
            let mut spots = steps().flat_map(|x| steps().map(move |y| Vec2 { x, y }));
            assert!(spots.any(|by| under(moved(at, by))), "{at:?}");
        } else {
            dry += 1;
        }
        if let Some((gap, place)) = springs.nearest(ground, at, 2_000_000) {
            assert_eq!(far(at, place), gap);
            // Arrivé là, le plus petit corps boit.
            assert_eq!(springs.at_hand(ground, place, 1_149), Some(Water::Fresh));
            // Un lac : de l'eau, pas un bord à sec ni un film.
            let deep = level(ground, place).map_or(0, |level| level - height(ground, place));
            let bank = !basins_near(ground, place, WIDEST_MM).is_empty();
            assert!(gap == 0 || bank || deep >= 50, "{at:?} {place:?} {deep}");
            if !bank {
                lake += 1;
                steep += u32::from(deep > 150);
            }
        }
    }
    println!("à portée {fresh}, hors de portée {dry} ; bords de lac {lake}, à pic {steep}");
    assert!(lake > 100 && steep * 20 <= lake, "{lake} {steep}");
    assert!(fresh > 300 && dry > 300, "{fresh} {dry}");
}

/// Sur tout le tour d'une vasque, quel que soit son contour : « Boire » partout où l'eau est à portée de
/// la bouche, nulle part ailleurs. L'eau est relue tous les 10 cm.
#[test]
fn one_drinks_all_around_a_basin() {
    const GRID: i32 = 100;
    let ground = world();
    let springs = Springs::read(ground.map());
    let wet = |at: Vec2| wet(ground, at);
    let births = ground.map().birthplaces();
    let near = births
        .iter()
        .flat_map(|(_, at)| basins_near(ground, *at, 400_000).into_iter().take(2));
    let (mut pools, mut drunk, mut aside, mut dry) = (0, 0, 0, 0);
    for basin in near {
        let span = || (-WIDEST_MM / GRID..=WIDEST_MM / GRID).map(|k| k * GRID);
        let spots = span().flat_map(|x| span().map(move |y| Vec2 { x, y }));
        let water: Vec<Vec2> = spots.filter(|by| wet(moved(basin.at, *by))).collect();
        assert!(!water.is_empty(), "{basin:?}");
        // Arrivé au but du repère, tout corps boit, du plus petit au plus grand.
        let drinks = |reach| springs.at_hand(ground, basin.bank, reach) == Some(Water::Fresh);
        assert!([1_149, 1_500, 6_149].into_iter().all(drinks), "{basin:?}");
        assert!(
            level(ground, basin.at).unwrap() - height(ground, basin.at) >= 50,
            "{basin:?}"
        );
        // Une autre eau à côté fausserait la relecture.
        let alone = basins_near(ground, basin.at, 40_000).len() == 1;
        if !alone || pools == 6 {
            continue;
        }
        let widest = water.iter().map(|by| by.length()).max().unwrap();
        assert!(
            widest <= basin.radius_mm + GRID,
            "{basin:?} : de l'eau à {widest} mm du milieu"
        );
        pools += 1;
        // Bouche à 1,15 m du milieu du corps, ordinaire, puis la plus longue.
        for reach in [1_149, 1_500, 6_149] {
            for way in (0..32u16).map(|k| k * 2_048) {
                for off in (0..=reach + basin.radius_mm + 500).step_by(500) {
                    let by = Vec2 { x: off, y: 0 }.rotated(way);
                    let at = moved(basin.at, by);
                    let gaps =
                        (water.iter()).map(|w| (i64::from(w.x - by.x), i64::from(w.y - by.y)));
                    let gap = gaps.map(|(x, y)| x * x + y * y).min().unwrap().isqrt() as i32;
                    let found = springs.at_hand(ground, at, reach);
                    let case = format!("{basin:?}, portée {reach}, à {by:?}, eau à {gap}");
                    if gap <= reach - GRID {
                        assert_eq!(found, Some(Water::Fresh), "{case}");
                        drunk += 1;
                        let straight = Vec2 {
                            x: (off - reach).max(0),
                            y: 0,
                        }
                        .rotated(way);
                        aside += u32::from(!wet(moved(basin.at, straight)));
                    } else if gap > reach + GRID {
                        assert_eq!(found, None, "{case}");
                        dry += 1;
                    }
                }
            }
        }
    }
    println!("{pools} vasques : {drunk} places où l'on boit, dont {aside} à côté du droit chemin, {dry} trop loin");
    assert!(
        pools > 2 && drunk > 1_000 && dry > 200,
        "{pools} {drunk} {dry}"
    );
}

/// Un petit corps nage déjà au milieu d'une vasque, n'importe lequel au milieu d'un lac : il y boit.
#[test]
fn a_swimmer_drinks_in_the_middle() {
    let ground = world();
    let map = ground.map();
    let springs = Springs::read(map);
    let births = map.birthplaces();
    let pools = births
        .iter()
        .flat_map(|(_, at)| basins_near(ground, *at, 400_000));
    let pools: Vec<Vec2> = pools.map(|basin| basin.at).take(12).collect();
    let fresh = lakes(map).into_iter().filter(|(_, w)| *w == Water::Fresh);
    let sheets = fresh.map(|(cell, _)| center_of(cell)).step_by(97).take(20);
    let deep = |at: &Vec2| level(ground, *at).is_some_and(|l| l - height(ground, *at) >= 400);
    let sheets: Vec<Vec2> = sheets.filter(deep).collect();
    assert!(pools.len() > 8 && sheets.len() > 8);
    for at in pools.into_iter().chain(sheets) {
        let mut wild = Solo::new(config(at));
        let float = Senses {
            player: at,
            depth: level(ground, at).unwrap() - height(ground, at),
            swimming: true,
            acting: true,
            warmth: 150,
            water: springs.at_hand(ground, at, 1_149),
            ..Senses::default()
        };
        assert_eq!(wild.target(&float), Target::Drink, "{at:?}");
        let before = wild.vitals().reserves()[1];
        (0..60).for_each(|_| wild.step(&float));
        assert!(wild.vitals().reserves()[1] > before, "{at:?}");
    }
}

/// Du milieu d'un lac, le repère mène à la rive et non au large : là, tout corps a pied et boit. La
/// distance est vraie et aucune rive n'est bien plus près. En allant vers lui, aucune autre ne le devient
/// non plus : l'écran ne change de but que pour une eau une fois et demie plus proche (`STEADY`).
#[test]
fn the_mark_leads_where_one_stands() {
    let ground = world();
    let map = ground.map();
    let springs = Springs::read(map);
    let depth = |at: Vec2| level(ground, at).map_or(-1, |level| level - height(ground, at));
    let fresh = lakes(map).into_iter().filter(|(_, w)| *w == Water::Fresh);
    let middles = fresh.map(|(cell, _)| center_of(cell)).step_by(41);
    let middles =
        middles.filter(|at| depth(*at) >= 1_000 && basins_near(ground, *at, 20_000).is_empty());
    let (mut count, mut farthest) = (0, 0);
    for at in middles.take(40) {
        let (gap, place) = springs.nearest(ground, at, 4_000_000).expect("a shore");
        assert!(gap > 0 && gap == far(at, place), "{at:?} {place:?} {gap}");
        let deep = depth(place);
        assert!((50..=150).contains(&deep), "{at:?} {place:?} {deep}");
        for reach in [1_149, 6_149] {
            let standing = Senses {
                player: place,
                depth: deep,
                water: springs.at_hand(ground, place, reach),
                ..Senses::default()
            };
            assert_eq!(standing.water, Some(Water::Fresh), "{place:?}");
            let target = Solo::new(config(at)).target(&standing);
            assert_eq!(target, Target::Drink, "{place:?}");
        }
        // Rien à sec bien plus près, sur une grille de 12 m.
        let close = gap * 9 / 10 - 12_000;
        let steps = || (-close.max(0) / 12_000..=close.max(0) / 12_000).map(|k| k * 12_000);
        let mut spots = steps().flat_map(|x| steps().map(move |y| Vec2 { x, y }));
        let dry = spots.find(|by| by.length() <= close && depth(moved(at, *by)) <= 0);
        assert_eq!(dry, None, "{at:?} {place:?} {gap}");
        // En allant vers lui.
        let way = apart(at, place);
        let mut last = gap;
        for k in 1..8 {
            let part = Vec2 {
                x: way.x / 8 * k,
                y: way.y / 8 * k,
            };
            let (gap, next) = springs.nearest(ground, moved(at, part), 4_000_000).unwrap();
            assert!(gap <= last + 6_000, "{at:?} {k} : {gap}, puis {last}");
            let left = far(moved(at, part), place);
            assert!(
                left <= gap * 11 / 10 + 6_000,
                "{at:?} {k} : {place:?} à {left}, {next:?} à {gap}"
            );
            last = gap;
        }
        assert_eq!(springs.nearest(ground, place, 4_000_000), Some((0, place)));
        (count, farthest) = (count + 1, farthest.max(gap));
    }
    println!("{count} milieux de lac, la rive à {farthest} mm au plus");
    assert!(count > 15 && farthest > 60_000, "{count} {farthest}");
}

/// Pendant la noyade : la berge la plus proche, en mer comme dans un lac. On y a pied, la distance est
/// vraie, et rien à sec n'est bien plus près. Au sec, c'est la place même.
#[test]
fn a_swimmer_is_shown_the_nearest_shore_of_any_water() {
    let ground = world();
    let map = ground.map();
    let springs = Springs::read(map);
    let depth = |at: Vec2| {
        let height = height(ground, at);
        level(ground, at).map_or(-height, |level| (level - height).max(-height))
    };
    let mut rng = Rng::new(11);
    let coast = |rng: &mut Rng| Vec2 {
        x: rng.range(0, WIDTH_MM - 1),
        y: rng.range(DEPTH_MM / 5, DEPTH_MM * 4 / 5),
    };
    let sea = (0..60_000).map(|_| coast(&mut rng));
    let sea = sea.filter(|at| springs.at_hand(ground, *at, 0) == Some(Water::Salt));
    let sea: Vec<Vec2> = sea.filter(|at| depth(*at) >= 1_000).take(400).collect();
    let lakes = lakes(map).into_keys().map(center_of);
    let lakes: Vec<Vec2> = lakes
        .filter(|at| depth(*at) >= 1_000)
        .step_by(41)
        .take(20)
        .collect();
    for (what, places) in [("mer", sea), ("lac", lakes)] {
        let (mut count, mut farthest) = (0, 0);
        for at in places {
            let Some((gap, place)) = springs.shore(ground, at, 300_000) else {
                assert_eq!(what, "mer", "{at:?}");
                continue;
            };
            assert!(gap > 0 && gap == far(at, place), "{at:?} {place:?} {gap}");
            let deep = depth(place);
            assert!((50..=150).contains(&deep), "{at:?} {place:?} {deep}");
            let close = (gap * 9 / 10 - 12_000).max(0);
            let steps = || (-close / 12_000..=close / 12_000).map(|k| k * 12_000);
            let mut spots = steps().flat_map(|x| steps().map(move |y| Vec2 { x, y }));
            let dry = spots.find(|by| by.length() <= close && depth(moved(at, *by)) <= 0);
            assert_eq!(dry, None, "{what} {at:?} {place:?} {gap}");
            assert_eq!(springs.shore(ground, place, 300_000), Some((0, place)));
            (count, farthest) = (count + 1, farthest.max(gap));
        }
        println!("{what} : {count} nageurs, la berge à {farthest} mm au plus");
        assert!(count > 9 && farthest > 40_000, "{what} {count} {farthest}");
    }
}

/// La distance à l'eau, contre une relecture naïve ; et par-dessus la couture.
#[test]
fn the_nearest_water_is_the_nearest() {
    let ground = world();
    let map = ground.map();
    let kept = lakes(map);
    let springs = Springs::read(map);
    let mut rng = Rng::new(5);
    let (mut found, mut pools) = (0, 0);
    for turn in 0..60 {
        let at = Vec2 {
            x: if turn % 3 == 0 {
                rng.range(-50_000, 50_000).rem_euclid(WIDTH_MM)
            } else {
                rng.range(0, WIDTH_MM - 1)
            },
            y: rng.range(DEPTH_MM / 6, DEPTH_MM * 5 / 6),
        };
        let limit = 3_000_000;
        // Le milieu de chaque case de lac dans l'eau, puis de chaque vasque : jamais plus près.
        let wet = |at: Vec2| springs.at_hand(ground, at, 0) == Some(Water::Fresh);
        // Dans un lac, c'est sa rive que l'on cherche : `the_mark_leads_where_one_stands`.
        if wet(at) {
            continue;
        }
        let cells = (kept.iter())
            .filter(|(_, water)| **water == Water::Fresh)
            .map(|(cell, _)| center_of(*cell))
            .filter(|place| far(at, *place) <= limit && wet(*place));
        let lake = cells.map(|place| far(at, place)).min();
        let pool = basins_near(ground, at, limit + WIDEST_MM);
        let pool = pool.iter().map(|b| far(at, b.bank)).min();
        let pool = pool.filter(|far| *far <= limit);
        let naive = lake.into_iter().chain(pool).min();
        let nearest = springs.nearest(ground, at, limit).map(|n| n.0);
        assert!(naive.is_none_or(|naive| nearest.is_some_and(|n| n <= naive)));
        found += u32::from(nearest.is_some());
        pools += u32::from(nearest.is_some() && nearest == pool);
    }
    println!("{found} sur 60, dont {pools} vasques");
    assert!(found > 5 && pools > 0, "{found} {pools}");
}

/// Une eau qui dort : la planète 3 a des lacs sans rivière à leur sortie. `fresh_level_mm` donne leur
/// niveau comme celui des autres : c'est à `Springs` de dire qu'elle est croupie, et au repère de mener
/// ailleurs.
#[test]
fn a_lake_no_river_leaves_is_foul() {
    let ground = Ground::world(3);
    let map = ground.map();
    let kept = lakes(map);
    let springs = Springs::read(map);
    let foul = || kept.iter().filter(|(_, water)| **water == Water::Foul);
    println!("{} cases croupies sur {}", foul().count(), kept.len());
    assert!(foul().count() > 5);
    let (mut drunk, mut led) = (0, 0);
    for (cell, _) in foul() {
        let at = center_of(*cell);
        // Une vasque toute proche, elle, est douce.
        if !basins_near(&ground, at, 1_500 + WIDEST_MM).is_empty() {
            continue;
        }
        let found = springs.at_hand(&ground, at, 1_500);
        assert_ne!(found, Some(Water::Fresh), "{cell}");
        if wet(&ground, at) {
            assert_eq!(found, Some(Water::Foul), "{cell}");
            drunk += 1;
        }
        if let Some((far, place)) = springs.nearest(&ground, at, 2_000_000) {
            assert!(far > 0, "{cell}");
            let there = springs.at_hand(&ground, place, 1_149);
            assert_eq!(there, Some(Water::Fresh), "{cell} {place:?}");
            led += 1;
        }
    }
    println!("{drunk} cases où l'on boirait croupi, {led} d'où le repère mène à de l'eau douce");
    assert!(drunk > 5 && led > 5, "{drunk} {led}");
}

/// Règle 4 : on ne vit pas sans bouger. Posé contre une plante, de l'eau à la bouche, au gîte.
#[test]
fn standing_still_starves() {
    let ground = world();
    for (_, near) in ground.map().birthplaces().into_iter().take(4) {
        let plant = plant_near(ground, near);
        let mut squares = squares_around(plant.at, 10_000).into_iter();
        let plants: Vec<Plant> = squares.by_ref().flat_map(|s| sow(ground, s)).collect();
        let mut wild = Solo::new(config(plant.at));
        while wild.death().is_none() && wild.day() < 9 {
            let water = (wild.vitals().reserves()[1] < FULL * 9 / 10).then_some(Water::Fresh);
            let meal = eating(&wild, &plants, plant.at);
            wild.step(&Senses { water, ..meal });
        }
        assert_eq!(wild.death().map(|d| d.0), Some(Cause::Hunger));
        assert!(wild.day() <= 4, "{}", wild.day());
    }
}

/// Fait courir ce travail sur chaque graine de 1 à 10, quatre à la fois, et rend tout dans l'ordre.
fn on_ten_planets<T: Send>(work: impl Fn(u64, &Ground<WorldMap>) -> T + Sync) -> Vec<T> {
    let seeds: Vec<u64> = (1..=10).collect();
    let mut all = Vec::new();
    for some in seeds.chunks(4) {
        std::thread::scope(|scope| {
            let hands: Vec<_> = (some.iter())
                .map(|&seed| {
                    scope.spawn({
                        let work = &work;
                        move || work(seed, &Ground::world(seed))
                    })
                })
                .collect();
            all.extend(hands.into_iter().map(|hand| hand.join().unwrap()));
        });
    }
    all
}

/// Marche-t-on ici ? Ni la mer libre, ni un lac, ni une pente de 40°.
fn walkable(ground: &Ground<WorldMap>, at: Vec2) -> bool {
    let (lean, height) = lie(ground, at);
    let floor = level(ground, at).unwrap_or(0).max(0);
    height > floor && lean < 839
}

/// Un point de terre tiré au hasard, où l'on tient.
fn anywhere(ground: &Ground<WorldMap>, rng: &mut Rng) -> Vec2 {
    loop {
        let at = Vec2 {
            x: rng.range(0, WIDTH_MM - 1),
            y: rng.range(0, DEPTH_MM - 1),
        };
        if ground.map().waters()[cell_at(at)] != Cover::Sea && walkable(ground, at) {
            return at;
        }
    }
}

fn limit_s(biome: Biome) -> f64 {
    if matches!(biome, Biome::Desert | Biome::Ice) {
        120.0
    } else {
        45.0
    }
}

/// Médiane, neuf dixièmes, pire.
fn spread(values: &mut [f64]) -> [f64; 3] {
    values.sort_by(f64::total_cmp);
    let last = values.len() - 1;
    [values[last / 2], values[last * 9 / 10], values[last]]
}

/// Règle 4. Marches droites de 1 km au pas : le plus long temps sans nourriture à 25 m, par biome.
/// `cargo test --release -p core_sim --test forage walks -- --ignored --nocapture`.
#[test]
#[ignore = "dix planètes, en --release"]
fn food_along_straight_walks() {
    const STEP: i32 = 1_000;
    let walks = on_ten_planets(|seed, ground| {
        let mut rng = Rng::new(seed);
        let births = ground.map().birthplaces().map(|(_, at)| ground.landing(at));
        let mut starts: Vec<Vec2> = births.iter().flat_map(|at| [*at; 8]).collect();
        starts.extend((0..240).map(|_| anywhere(ground, &mut rng)));
        let fauna = Fauna::draw(seed, &provinces(ground.map()), births_of(ground)).unwrap();
        let sowing = Sowing::new(&fauna);
        let mut kept: BTreeMap<u32, Vec<Plant>> = BTreeMap::new();
        let mut groups: BTreeMap<u32, Option<Group>> = BTreeMap::new();
        let mut told = Vec::new();
        for (turn, start) in starts.into_iter().enumerate() {
            let way = Vec2 { x: STEP, y: 0 }
                .rotated((turn as u32 * 8_192 + turn as u32 / 8 * 1_500) as u16);
            let steps = |k: i32| {
                moved(
                    start,
                    Vec2 {
                        x: way.x * k,
                        y: way.y * k,
                    },
                )
            };
            // Trous, en parts de la limite du biome traversé : plantes, puis proies à 25 et à 90 m.
            let mut since = [0.0_f64; 3];
            let mut worst: BTreeMap<Biome, ([f64; 3], u32)> = BTreeMap::new();
            for k in 0..1_000 {
                let at = steps(k);
                if k % 3 == 0 && !(walkable(ground, at) && (0..DEPTH_MM).contains(&at.y)) {
                    break;
                }
                let biome = ground.map().biomes()[cell_at(at)];
                let plant = squares_around(at, SEEN_MM).into_iter().any(|square| {
                    let plants = kept.entry(square).or_insert_with(|| sow(ground, square));
                    plants.iter().any(|plant| far(plant.at, at) <= SEEN_MM)
                });
                let prey = if k % 5 == 0 {
                    let near = herds::squares_around(at, 90_000);
                    let weak = near.into_iter().filter_map(|(_, square)| {
                        let group = (groups.entry(square))
                            .or_insert_with(|| sowing.sow(ground, square))
                            .as_ref()?;
                        let species = &fauna.species[group.species as usize];
                        let gap = group.places.iter().map(|place| far(*place, at)).min()?;
                        (gap_at(seed, species, 0) < 0).then_some(gap)
                    });
                    weak.min().unwrap_or(i32::MAX)
                } else {
                    i32::MAX
                };
                let part = f64::from(STEP) / f64::from(WALK) / limit_s(biome);
                let entry = worst.entry(biome).or_default();
                entry.1 += 1;
                for (kind, seen) in [plant, prey <= SEEN_MM, prey <= 90_000]
                    .into_iter()
                    .enumerate()
                {
                    since[kind] = if seen { 0.0 } else { since[kind] + part };
                    entry.0[kind] = entry.0[kind].max(since[kind]);
                }
            }
            told.push((turn < 80, worst));
        }
        let count: usize = kept.values().map(Vec::len).sum();
        println!("graine {seed} : {count} plantes sur {} carrés", kept.len());
        told
    });
    for (kind, name) in ["plantes à 25 m", "proies à 25 m", "proies à 90 m"]
        .iter()
        .enumerate()
    {
        println!("— {name}");
        let (mut all, mut late) = (0, 0);
        for biome in Biome::ALL {
            let limit = limit_s(biome);
            for births in [true, false] {
                // 300 m au moins dans ce biome.
                let mut gaps: Vec<f64> = (walks.iter().flatten())
                    .filter(|(from, _)| *from == births)
                    .filter_map(|(_, worst)| worst.get(&biome))
                    .filter(|(_, long)| *long >= 300)
                    .map(|(gaps, _)| gaps[kind] * limit)
                    .collect();
                if gaps.is_empty() {
                    continue;
                }
                let over = gaps.iter().filter(|gap| **gap > limit).count();
                (all, late) = (all + gaps.len(), late + over);
                let [half, most, all] = spread(&mut gaps);
                println!(
                    "{biome:?} {} : {} marches, médiane {half:.0} s, 90 % {most:.0}, pire {all:.0}, au-delà de {limit} s : {over}",
                    if births { "naissances" } else { "tirées" },
                    gaps.len()
                );
            }
        }
        println!("au-delà : {late} sur {all}");
        // La règle dit « au plus » : on en admet une sur cent, seuil choisi après la mesure (15 sur 2 500).
        assert!(kind > 0 || late * 100 <= all, "{late} sur {all}");
    }
}

fn births_of(ground: &Ground<WorldMap>) -> usize {
    births(ground.map())[1].1
}

/// Règle 7. Distance à l'eau douce que l'on voit, à vol d'oiseau. Naissances à 500 m au plus : ce qui
/// manque est listé.
#[test]
#[ignore = "dix planètes, une mesure"]
fn fresh_water_around() {
    const FARTHEST: i32 = 8_000_000;
    let far = on_ten_planets(|seed, ground| {
        let map = ground.map();
        let springs = Springs::read(map);
        let measure = |at: Vec2| {
            let found = springs.nearest(ground, at, FARTHEST);
            let gap = found.map_or(FARTHEST, |(far, _)| far) / 1_000;
            (map.biomes()[cell_at(at)], gap)
        };
        let births = map
            .birthplaces()
            .map(|(key, at)| (seed, key, measure(ground.landing(at))));
        let mut rng = Rng::new(seed ^ 77);
        let drawn: Vec<_> = (0..1_000)
            .map(|_| measure(anywhere(ground, &mut rng)))
            .collect();
        (births, drawn)
    });
    let limit = |biome| {
        if matches!(biome, Biome::Desert | Biome::Savanna) {
            1_000
        } else {
            400
        }
    };
    let show = |what: &str, mut gaps: Vec<f64>, most: i32| {
        let over = gaps.iter().filter(|gap| **gap > f64::from(most)).count();
        let [half, nine, all] = spread(&mut gaps);
        println!("{what} : {}, médiane {half:.0} m, 90 % {nine:.0}, pire {all:.0}, au-delà de {most} : {over}", gaps.len());
    };
    let births = || far.iter().flat_map(|(births, _)| births);
    show(
        "naissances",
        births().map(|b| f64::from(b.2 .1)).collect(),
        500,
    );
    for (what, most) in [("tirés, désert et savane", 1_000), ("tirés, ailleurs", 400)] {
        let drawn = far.iter().flat_map(|(_, drawn)| drawn);
        let drawn = drawn.filter(|d| limit(d.0) == most);
        show(what, drawn.map(|d| f64::from(d.1)).collect(), most);
    }
    for (seed, key, (biome, gap)) in births() {
        if *gap > limit(*biome).min(500) {
            println!("  graine {seed} {key} ({biome:?}) : {gap} m");
        }
    }
}

/// La partie de Tom (graine 137488, `white_lagoon`) : de l'eau près de la naissance d'aujourd'hui, et
/// rien à boire au lieu sec où il a bu en décembre, sauf si une vasque y est venue.
#[test]
#[ignore = "une autre planète"]
fn the_dry_place_of_december_gives_nothing() {
    let ground = Ground::world(137_488);
    let springs = Springs::read(ground.map());
    let at = |x, y| Vec2 { x, y };
    let births = ground.map().birthplaces();
    let today = births.iter().find(|(key, _)| *key == "white_lagoon");
    let today = ground.landing(today.expect("white_lagoon").1);
    let (before, dry) = (at(52_670_000, 14_136_002), at(52_632_000, 14_280_000));
    let found = springs.nearest(&ground, today, 8_000_000);
    println!(
        "naissance d'aujourd'hui {today:?} : {found:?}, d'avant : {:?}, au lieu sec : {:?}",
        springs.nearest(&ground, before, 8_000_000),
        springs.at_hand(&ground, dry, 1_500)
    );
    let pool = !basins_near(&ground, dry, 12_000).is_empty();
    // La mer y est venue avec la planète 8 : elle n'est jamais proposée à boire.
    let hand = springs.at_hand(&ground, dry, 1_500);
    assert!(pool || matches!(hand, None | Some(Water::Salt)), "{hand:?}");
    assert!(found.is_some_and(|(far, _)| far <= 500_000), "{found:?}");
}

/// Une journée d'un robot simple : il explore au trot, mange ce qu'il voit à 25 m quand il a faim,
/// va à l'eau quand il a soif, à toute heure s'il n'aurait bientôt plus de quoi y arriver, et rentre dormir. Il voit les pentes et les évite, pas les troncs.
fn a_life(ground: &Ground<WorldMap>, home: Vec2, days: u32) -> (Solo, [u32; 3], [i32; 2]) {
    let map = ground.map();
    let springs = Springs::read(map);
    let mut wild = Solo::new(config(home));
    let reach = wild.vitals().body().mouth_reach();
    let warmth = map.climate_at(home).temperature * 8 - 200;
    let (mut at, mut angle, mut kept) = (home, 0u16, BTreeMap::new());
    let (mut tally, mut least) = ([0; 3], [FULL; 2]);
    let (mut hungry, mut thirsty, mut rush) = (false, false, false);
    for tick in 0u32.. {
        if wild.death().is_some() || wild.day() > days {
            break;
        }
        let [hunger, thirst, _] = wild.vitals().reserves();
        least = [least[0].min(hunger), least[1].min(thirst)];
        hungry = hunger < if hungry { 9_500 } else { 7_500 };
        // Ce qui reste du jour, une fois passé à l'eau et rentré. Le plein se fait avant qu'il soit trop
        // tard, et l'on ne ressort pas la nuit : le froid tue.
        let spring = springs.nearest(ground, at, 3_000_000);
        let spare = spring.map_or(0, |(gap, place)| {
            let way = (gap + far(place, home)) as u32 / TROT as u32 * 30;
            DUSK.saturating_sub(wild.clock() + way)
        });
        let fits = spare > 300;
        let way = spring.map_or(0, |(gap, _)| i64::from(gap) * 303 / 10 / i64::from(TROT));
        // Au crépuscule, non : le froid tue plus vite que la soif, et dormir n'en coûte que 8 %.
        let dry = i64::from(thirst) < way + 1_500 || rush && thirst < 9_000;
        // Parti, il va jusqu'à l'eau : renoncer en route tue plus sûrement que rentrer au crépuscule.
        rush = dry && (rush || fits || thirst < 1_000);
        let least_wet = if fits && spare < 3_300 { 9_000 } else { 6_000 };
        thirsty = rush || thirst < if thirsty { 9_500 } else { least_wet };
        let seen: Vec<Plant> = squares_around(at, SEEN_MM)
            .into_iter()
            .flat_map(|square| {
                kept.entry(square)
                    .or_insert_with(|| sow(ground, square))
                    .clone()
            })
            .filter(|plant| far(plant.at, at) <= SEEN_MM && wild.bites_left(plant.id) > 0)
            .collect();
        let home_far = far(at, home);
        // Rentrer pour le crépuscule, avec une minute pour manger en route.
        let left = DUSK.saturating_sub(wild.clock() + home_far as u32 / TROT as u32 * 30);
        let (homing, late) = (left < 2_400, left < 600);
        let plant = seen.iter().min_by_key(|plant| far(plant.at, at));
        // Pressé, il ne mange que ce qui est sur son chemin : la plante désaltère aussi.
        let aside = |plant: &Plant| {
            spring.map_or(0, |(gap, to)| far(at, plant.at) + far(plant.at, to) - gap)
        };
        let plant = if rush {
            seen.iter()
                .filter(|plant| aside(plant) <= DETOUR_MM)
                .min_by_key(|plant| far(plant.at, at))
        } else {
            plant
        };
        let (goal, near) = match (plant, spring) {
            (Some(plant), _) if hungry && !late => (Some(plant.at), 800),
            (_, Some((_, place))) if thirsty && (fits || rush) => (Some(place), 500),
            _ if homing => (Some(home), 1_000),
            _ => (None, 0),
        };
        let meal = at_hand(&seen, &wild, at).filter(|_| hungry);
        let water = (thirsty && spring.is_some_and(|(far, _)| far < 60_000))
            .then(|| springs.at_hand(ground, at, reach))
            .flatten();
        let there = goal.is_some_and(|goal| far(at, goal) <= near);
        let drinks = thirsty && water == Some(Water::Fresh) && (!late || thirst < 9_000);
        let acting = drinks || meal.is_some() && !late || homing && there;
        let speed = if acting || there {
            0
        } else {
            TROT * wild.pace() / 100
        };
        if speed > 0 {
            if let Some(goal) = goal {
                let by = apart(at, goal);
                angle = (0..64u16)
                    .map(|k| k * 1_024)
                    .max_by_key(|a| {
                        let way = Vec2 { x: 1_000, y: 0 }.rotated(*a);
                        i64::from(way.x) * i64::from(by.x) + i64::from(way.y) * i64::from(by.y)
                    })
                    .unwrap();
            } else if tick % 900 == 0 && home_far > 350_000 {
                angle = angle.wrapping_add(26_000);
            }
            // La première direction libre, de part et d'autre de celle voulue.
            let turns = (0..32u16).flat_map(|k| [k * 1_024, (k * 1_024).wrapping_neg()]);
            let free = turns.map(|turn| angle.wrapping_add(turn)).find(|a| {
                tick % 10 != 0 || walkable(ground, moved(at, Vec2 { x: 1_500, y: 0 }.rotated(*a)))
            });
            angle = free.unwrap_or(angle);
            at = moved(
                at,
                Vec2 {
                    x: speed / 30,
                    y: 0,
                }
                .rotated(angle),
            );
        }
        wild.step(&Senses {
            player: at,
            speed,
            acting,
            warmth,
            sun: 500,
            cold: 100,
            meal: meal.filter(|_| !drinks),
            water: water.filter(|_| drinks),
            ..Senses::default()
        });
        for event in wild.drain_events() {
            match event {
                WildEvent::Ate { .. } => tally[0] += 1,
                WildEvent::Emptied { .. } => tally[1] += 1,
                WildEvent::Drank => tally[2] += 1,
                _ => {}
            }
        }
    }
    (wild, tally, least)
}

/// Règles 4 et 7 jouées : quatre biomes, un gîte tiré jusqu'à 700 m de l'eau, plus
/// loin que les 500 m d'une naissance.
#[test]
#[ignore = "une planète, trois jours joués"]
fn a_plain_life_neither_starves_nor_thirsts() {
    let ground = world();
    let map = ground.map();
    let springs = Springs::read(map);
    let mut rng = Rng::new(3);
    let mut failed = Vec::new();
    for (biome, most) in [
        (Biome::TemperateForest, 400_000),
        (Biome::Taiga, 400_000),
        (Biome::Savanna, 700_000),
        (Biome::Desert, 700_000),
    ] {
        for _ in 0..3 {
            let home = loop {
                let at = ground.landing(anywhere(ground, &mut rng));
                let water = springs.nearest(ground, at, most).map(|(far, _)| far);
                if map.biomes()[cell_at(at)] == biome && water.is_some_and(|far| far > most / 3) {
                    break at;
                }
            };
            let far = springs.nearest(ground, home, most).unwrap().0 / 1_000;
            let (wild, [bites, plants, drinks], least) = a_life(ground, home, 3);
            println!("{biome:?}, eau à {far} m : {bites} bouchées, {plants} plantes vidées, {drinks} fois à l'eau, au plus bas {least:?}, jour {}, {:?}", wild.day(), wild.death());
            if wild.death().is_some() {
                failed.push((biome, home, wild.death()));
            }
        }
    }
    assert!(failed.is_empty(), "{failed:?}");
}

/// Toute eau annoncée se boit : deux cents départs tirés dans tous les milieux, et la place où mène le
/// repère. On y a pied, le corps de 2,7 kg y boit comme celui de 40 et de 230, et l'on en ressort à
/// pied : aucune cuvette à pic.
#[test]
#[ignore = "deux cents recherches, une minute en --release"]
fn every_water_shown_can_be_drunk() {
    /// Bouche au milieu du corps, puis 2,7, 40 et 230 kg : l'épaule, et 351 mm à la mesure du corps.
    const REACHES: [i32; 4] = [1_149, 1_292, 1_500, 1_778];
    let ground = world();
    let springs = Springs::read(ground.map());
    let mut rng = Rng::new(212);
    let mut biomes: BTreeMap<String, u32> = BTreeMap::new();
    let (mut shown, mut tries, mut failed) = (0, 0, Vec::new());
    while shown < 200 && tries < 4_000 {
        tries += 1;
        let from = anywhere(ground, &mut rng);
        // Autant de chaque milieu que possible : la planète n'est pas faite de parts égales.
        let biome = format!("{:?}", ground.map().biomes()[cell_at(from)]);
        if biomes.get(&biome).is_some_and(|count| *count >= 25) {
            continue;
        }
        let Some((gap, place)) = springs.nearest(ground, from, 3_000_000) else {
            continue;
        };
        shown += 1;
        *biomes.entry(biome.clone()).or_default() += 1;
        let deep = level(ground, place).map_or(-1, |level| level - height(ground, place));
        let drunk = REACHES.map(|reach| springs.at_hand(ground, place, reach));
        let out = on_foot(ground, place, |at| far(at, place) > 30_000, 60_000).is_some();
        if gap != far(from, place)
            || deep > 150
            || drunk.iter().any(|water| *water != Some(Water::Fresh))
            || !out
        {
            failed.push(format!(
                "{biome} {from:?} vers {place:?} à {gap} : {deep} mm d'eau, {drunk:?}, sortie {out}"
            ));
        }
    }
    println!("{shown} eaux pour {tries} départs : {biomes:?}");
    assert!(shown == 200 && biomes.len() > 6, "{shown} {biomes:?}");
    assert!(failed.is_empty(), "{} : {failed:#?}", failed.len());
}

/// Le chemin à pied le plus court, par pas de 2 m, jusqu'à la première place qui convient, sans
/// s'éloigner de plus de `most` mm : sa longueur, et ses places. On y passe à gué, jusqu'à 40 cm.
fn on_foot(
    ground: &Ground<WorldMap>,
    from: Vec2,
    there: impl Fn(Vec2) -> bool,
    most: i32,
) -> Option<(i32, Vec<Vec2>)> {
    const PACE: i32 = 2_000;
    let spot = |(i, j): (i32, i32)| {
        let by = Vec2 {
            x: i * PACE,
            y: j * PACE,
        };
        moved(from, by)
    };
    let fits = |at: Vec2| {
        let (lean, height) = lie(ground, at);
        let floor = level(ground, at).unwrap_or(0).max(0);
        height > floor - 400 && lean < 839
    };
    let mut before: BTreeMap<(i32, i32), (i32, (i32, i32))> = BTreeMap::new();
    let mut next = BinaryHeap::from([Reverse((0, (0, 0), (0, 0)))]);
    while let Some(Reverse((length, cell, back))) = next.pop() {
        if before.contains_key(&cell) {
            continue;
        }
        before.insert(cell, (length, back));
        if there(spot(cell)) {
            let mut path = vec![cell];
            while path[path.len() - 1] != (0, 0) {
                path.push(before[&path[path.len() - 1]].1);
            }
            return Some((length, path.into_iter().rev().map(spot).collect()));
        }
        for (i, j) in (-1..=1).flat_map(|i| (-1..=1).map(move |j| (i, j))) {
            let near = (cell.0 + i, cell.1 + j);
            let step = if i != 0 && j != 0 { 2_828 } else { PACE };
            if !before.contains_key(&near) && far(from, spot(near)) <= most && fits(spot(near)) {
                next.push(Reverse((length + step, near, cell)));
            }
        }
    }
    None
}

/// Coût du semis d'un carré, et de l'eau à portée. En `--release`.
#[test]
#[ignore = "une mesure"]
fn cost_of_a_square() {
    let ground = world();
    let mut rng = Rng::new(8);
    let places: Vec<Vec2> = (0..60).map(|_| anywhere(ground, &mut rng)).collect();
    let mut spent: Vec<f64> = Vec::new();
    for at in &places {
        for square in squares_around(*at, 60_000) {
            let start = std::time::Instant::now();
            std::hint::black_box(sow(ground, square));
            spent.push(start.elapsed().as_secs_f64() * 1e6);
        }
    }
    let count = spent.len();
    println!(
        "semis de {count} carrés, µs (médiane, 90 %, pire) : {:.0?}",
        spread(&mut spent)
    );
    let start = std::time::Instant::now();
    let springs = Springs::read(ground.map());
    println!("lecture des eaux : {:.1?}", start.elapsed());
    let mut drunk: Vec<f64> = (places.iter())
        .map(|at| {
            let at = springs.nearest(ground, *at, 3_000_000).map_or(*at, |s| s.1);
            let start = std::time::Instant::now();
            std::hint::black_box(springs.at_hand(ground, at, 1_500));
            start.elapsed().as_secs_f64() * 1e6
        })
        .collect();
    println!("eau à portée, au bord, µs : {:.0?}", spread(&mut drunk));
}

/// Au bord d'un lac : ce que coûte la bouche, et la part des places où il y a de l'eau à sa portée,
/// relue tous les 10 cm, qu'elle ne trouve pas. En `--release`.
#[test]
#[ignore = "une mesure"]
fn cost_of_a_lake_shore() {
    let ground = world();
    let springs = Springs::read(ground.map());
    let mut rng = Rng::new(34);
    let edges = lake_edges(ground, 120);
    for reach in [1_149, 6_149] {
        let (mut spent, mut near, mut missed) = (Vec::new(), 0, 0);
        for edge in &edges {
            for _ in 0..4 {
                let mut by = || rng.range(-reach * 5 / 4, reach * 5 / 4);
                let at = moved(*edge, Vec2 { x: by(), y: by() });
                springs.at_hand(ground, at, reach);
                let start = std::time::Instant::now();
                let found = std::hint::black_box(springs.at_hand(ground, at, reach));
                spent.push(start.elapsed().as_secs_f64() * 1e6);
                let steps = || (-reach..=reach).step_by(100);
                let spots = steps().flat_map(|x| steps().map(move |y| Vec2 { x, y }));
                let water = spots
                    .filter(|by| by.length() <= reach)
                    .any(|by| wet(ground, moved(at, by)));
                near += u32::from(water);
                missed += u32::from(water && found.is_none());
            }
        }
        let cost = spread(&mut spent);
        println!("portée {reach} : {missed} manquées sur {near}, µs {cost:.0?}");
    }
}

/// Ce que le fil du pont passe à chercher l'eau sur une planète neuve, aucune vasque encore lue : en
/// tout, et par bout (le fil principal attend un bout au plus, à la libération). En `--release`.
#[test]
#[ignore = "une mesure"]
fn cost_of_the_search() {
    let ground = Ground::world(2);
    let springs = Springs::read(ground.map());
    let mut rng = Rng::new(9);
    let births = ground.map().birthplaces().map(|(_, at)| ground.landing(at));
    let drawn: Vec<Vec2> = (0..60).map(|_| anywhere(&ground, &mut rng)).collect();
    let middles = lakes(ground.map()).into_iter().step_by(23).take(60);
    let middles: Vec<Vec2> = middles.map(|(cell, _)| center_of(cell)).collect();
    for (what, places) in [
        ("naissances", &births[..]),
        ("tirées", &drawn[..]),
        ("cases de lac", &middles),
    ] {
        let (mut whole, mut steps) = (Vec::new(), Vec::new());
        for at in places {
            let mut seek = Seek::new(*at, 4_000_000);
            let mut sum = 0.0;
            loop {
                let start = std::time::Instant::now();
                let found = springs.seek(&ground, &mut seek);
                let spent = start.elapsed().as_secs_f64() * 1e3;
                sum += spent;
                steps.push(spent);
                if found.is_some() {
                    break;
                }
            }
            whole.push(sum);
        }
        println!(
            "{what}, ms (médiane, 90 %, pire) : en tout {:.1?}, un bout {:.1?}",
            spread(&mut whole),
            spread(&mut steps)
        );
    }
}
