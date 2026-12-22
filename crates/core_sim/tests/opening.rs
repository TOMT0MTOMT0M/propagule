//! Début de partie dans le monde normal, joué par un robot simple.

use core_sim::rules::{can_eat, PLAYER_START_TIER};
use core_sim::{Action, Cell, Vec2, World, WorldConfig, TICK_HZ, UNITS_PER_UM};

const SEEDS: std::ops::Range<u64> = 0..24;
/// La vue fait 7,4 rayons de haut, en 16:9 : demi-hauteur et demi-largeur, en dixièmes.
const HALF_VIEW: (i32, i32) = (66, 37);
/// Aucun prédateur à moins de cette distance, de membrane à membrane, au début.
const SAFE_UM: i32 = 90;
const SAFE_SECONDS: u32 = 5;

fn in_view(me: &Cell, pos: Vec2) -> bool {
    shows(me, pos, 0)
}

/// Un disque de rayon `radius` dépasse dans la vue.
fn shows(me: &Cell, pos: Vec2, radius: i32) -> bool {
    let to = me.body.pos.to(pos);
    let reach = |tenths: i32| me.body.radius * tenths / 10 + radius;
    to.x.abs() <= reach(HALF_VIEW.0) && to.y.abs() <= reach(HALF_VIEW.1)
}

fn gap(a: &Cell, b: &Cell) -> i32 {
    a.body.pos.to(b.body.pos).length() - a.body.radius - b.body.radius
}

fn dangers<'a>(world: &'a World, me: &'a Cell) -> impl Iterator<Item = &'a Cell> {
    let cells = world.cells().iter();
    cells.filter(|c| can_eat(c.body.radius, me.body.radius))
}

/// Ce que ferait un débutant : fuir le gros tout proche, sinon aller au plus près de ce qui se
/// mange dans la vue, sinon tout droit.
fn decide(world: &World, me: &Cell, last: Vec2) -> Vec2 {
    let threat = dangers(world, me)
        .filter(|c| shows(me, c.body.pos, c.body.radius) && gap(me, c) < 60 * UNITS_PER_UM)
        .min_by_key(|c| gap(me, c));
    if let Some(threat) = threat {
        return threat.body.pos.to(me.body.pos);
    }
    let prey = world.cells().iter();
    let prey = prey.filter(|c| can_eat(me.body.radius, c.body.radius));
    let meals = prey.map(|c| c.body.pos);
    let meals = meals.chain(world.food().iter().map(|f| f.pos));
    meals
        .filter(|pos| in_view(me, *pos))
        .min_by_key(|pos| me.body.pos.dist_sq(*pos))
        .map_or(last, |pos| me.body.pos.to(pos))
}

/// Une partie par graine, chacune dans son fil ; résultats dans l'ordre des graines.
fn in_parallel<T: Send>(seeds: std::ops::Range<u64>, play: impl Fn(u64) -> T + Sync) -> Vec<T> {
    std::thread::scope(|scope| {
        let play = &play;
        let games: Vec<_> = seeds.map(|s| scope.spawn(move || play(s))).collect();
        games.into_iter().map(|g| g.join().unwrap()).collect()
    })
}

#[test]
fn the_first_minute_is_alive_safe_and_makes_you_grow() {
    let minutes = in_parallel(SEEDS, |seed| {
        let mut world = World::new(seed, WorldConfig::default());
        world.join(1);
        let id = world.player(1).unwrap().cell;
        let me = world.cell(id).unwrap().clone();
        let food = world.food().iter().filter(|f| in_view(&me, f.pos)).count();
        let prey = world.cells().iter().filter(|c| in_view(&me, c.body.pos));
        let prey = prey.filter(|c| can_eat(me.body.radius, c.body.radius));
        let prey = prey.count();

        let mut wish = Vec2 { x: 127, y: 0 };
        let mut closest = i32::MAX;
        let mut grown = vec![];
        let mut died = None;
        let (mut energy, mut lowest) = (vec![], 100);
        for tick in 1..=60 * TICK_HZ {
            let Some(me) = world.cell(id) else {
                died = Some(tick / TICK_HZ);
                break;
            };
            if tick <= SAFE_SECONDS * TICK_HZ {
                let nearest = dangers(&world, me).map(|c| gap(me, c)).min();
                closest = closest.min(nearest.unwrap_or(i32::MAX) / UNITS_PER_UM);
            }
            if usize::from(me.tier - PLAYER_START_TIER) > grown.len() {
                grown.push(tick / TICK_HZ);
            }
            if tick % 6 == 1 {
                wish = decide(&world, me, wish).with_length(127);
                let (dx, dy) = (wish.x as i8, wish.y as i8);
                world.apply(1, Action::Move { dx, dy }).unwrap();
            }
            world.step();
            if let Some(me) = world.cell(id) {
                let percent = i64::from(me.energy) * 100 / i64::from(world.energy_capacity(me));
                lowest = lowest.min(percent);
                energy.push(percent);
            }
        }
        let mean = energy.iter().sum::<i64>() / energy.len() as i64;
        println!(
            "seed {seed}: {food} food, {prey} prey in view, danger at {closest} um, \
             tiers at {grown:?} s, died at {died:?}, \
             energy {mean} % (lowest {lowest} %)"
        );
        // Garanti pour toute graine.
        assert!(food >= 20 && prey >= 3 && closest >= SAFE_UM, "seed {seed}");
        let first = grown.first().copied().unwrap_or(u32::MAX);
        (20..=40).contains(&first) && died.is_none()
    });
    // Le reste dépend des rencontres : le robot réussit au moins cinq fois sur six.
    let failures = minutes.iter().filter(|good| !**good).count();
    assert!(failures * 6 <= minutes.len(), "{failures} bad minutes");
}

/// Le repas de naissance vaut aussi pour un joueur rené tout petit, sans gonfler le monde.
#[test]
fn a_tiny_newborn_also_finds_food_and_prey() {
    let config = WorldConfig {
        player_tier: 1,
        ..WorldConfig::default()
    };
    let mut world = World::new(3, config.clone());
    let cells = world.cells().len();
    world.join(1);
    let me = world.cell(world.player(1).unwrap().cell).unwrap();
    let food = world.food().iter().filter(|f| in_view(me, f.pos)).count();
    let prey = world.cells().iter().filter(|c| in_view(me, c.body.pos));
    let prey = prey.filter(|c| can_eat(me.body.radius, c.body.radius));
    assert!(food >= 20 && prey.count() >= 3);
    assert_eq!(world.food().len() as u32, config.food);
    assert_eq!(world.cells().len(), cells + 1);
}

/// Nager droit devant sans regarder reste risqué, mais la plupart du temps on y survit.
#[test]
fn swimming_blindly_is_not_an_instant_death() {
    let mut deaths = in_parallel(0..32, |seed| {
        let mut world = World::new(seed, WorldConfig::default());
        world.join(1);
        let id = world.player(1).unwrap().cell;
        world.apply(1, Action::Move { dx: 127, dy: 0 }).unwrap();
        let ticks = (0..60 * TICK_HZ).take_while(|_| {
            world.step();
            world.cell(id).is_some()
        });
        ticks.count() as u32 / TICK_HZ
    });
    deaths.sort_unstable();
    println!("blind swimmers live {deaths:?} s");
    // La moitié tient au moins 30 s.
    assert!(deaths[16] >= 30, "{deaths:?}");
}
