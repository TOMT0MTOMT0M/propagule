//! Décision 117 : ce qui est trop raide ne se monte pas, ni en courant, ni en sautant, ni en
//! zigzag ; le reste du monde se marche comme avant.

use core_sim::slope::pace::{pace, Drive};
use core_sim::slope::path::{first_block, Field, FREE_PM, LIMIT_PM};
use core_sim::slope::{Footing, Medium, Relief, Step, TUNING};
use std::f32::consts::{FRAC_PI_2 as EAST, PI, TAU};

const GRAVITY: f32 = 9.81;
const GRIP: f32 = 0.7 * GRAVITY;
const RATES: [f32; 3] = [1.0 / 60.0, 1.0 / 30.0, 0.1];

type Ground<'a> = &'a dyn Fn(f32, f32) -> f32;

/// Un corps d'essai qui imite `Walker` : cap, élan, saut balistique, sol lu avant le pas.
struct Body<'a> {
    ground: Ground<'a>,
    /// La barrière corrige le déplacement.
    ruled: bool,
    /// L'élan suit la pente ; sinon, l'ancienne loi de `Walker`, plus brutale.
    paced: bool,
    carried: bool,
    footing: Footing,
    at: [f32; 2],
    heading: f32,
    speed: f32,
    height: f32,
    rise: f32,
    flying: bool,
    leg: f32,
    wobble: f32,
    kept: f32,
    shock: f32,
}

impl<'a> Body<'a> {
    fn new(ground: Ground<'a>, at: [f32; 2], leg: f32) -> Self {
        Self {
            ground,
            ruled: true,
            paced: true,
            carried: false,
            footing: Footing::default(),
            at,
            heading: EAST,
            speed: 0.0,
            height: ground(at[0], at[1]),
            rise: 0.0,
            flying: false,
            leg,
            wobble: 0.0,
            kept: 1.0,
            shock: 0.0,
        }
    }

    fn floor(&self) -> f32 {
        (self.ground)(self.at[0], self.at[1])
    }

    /// Saut de tant de mètres d'apex.
    fn jump(&mut self, apex: f32) {
        if !self.flying && (!self.ruled || self.footing.can_jump()) {
            (self.flying, self.rise) = (true, (2.0 * GRAVITY * apex).sqrt());
        }
    }

    /// `wish` : cap voulu (0 = +z, `EAST` = +x) et allure, qui est aussi la pointe du corps.
    fn advance(&mut self, wish: f32, top: f32, dt: f32) {
        let floor = self.floor();
        let spacing = self.footing.spacing(self.leg, self.speed, dt);
        let [x, z] = self.at;
        let relief = Relief::sample(spacing, |dx, dz| (self.ground)(x + dx, z + dz));
        if !self.flying {
            let error = (wish - self.heading + PI).rem_euclid(TAU) - PI;
            let goal = top * (1.15 - error.abs() / 1.7).clamp(0.12, 1.0);
            let limit = GRIP / self.speed.max(0.5);
            if self.paced {
                let heading = [self.heading.sin(), self.heading.cos()];
                let p = pace(&Drive {
                    speed: self.speed,
                    wish: goal,
                    brake: error.abs() > 1.0,
                    top,
                    sprint: top,
                    power: 3_000.0,
                    mass: 80.0,
                    grade: relief.grade(heading, self.leg),
                    wobble: self.wobble,
                    delta: dt,
                });
                (self.speed, self.wobble) = (p.speed, p.wobble);
            } else {
                self.speed += (goal - self.speed).clamp(-GRIP * dt, GRIP * dt);
            }
            self.heading += (error * 2.6).clamp(-limit, limit) * dt;
        }
        let mut by = [self.heading.sin(), self.heading.cos()].map(|v| v * self.speed * dt);
        if self.ruled {
            let medium = if self.carried {
                Medium::Carried
            } else if self.flying {
                let feet = self.height + ((self.rise - GRAVITY * dt) * dt).min(0.0);
                Medium::Air { feet }
            } else {
                Medium::Ground
            };
            let step = Step {
                by,
                speed: self.speed,
                leg: self.leg,
                medium,
                delta: dt,
            };
            let stride = self.footing.tread(&relief, &step);
            (by, self.speed, self.kept) = (stride.by, stride.speed, stride.kept);
            self.shock = self.shock.max(stride.shock);
        }
        self.at = [self.at[0] + by[0], self.at[1] + by[1]];
        if !self.flying {
            let drop = self.height - floor;
            self.flying = self.speed > 0.5 && drop > self.speed * dt * 1.5 + 0.55 * self.leg;
        }
        if self.flying {
            self.rise -= GRAVITY * dt;
            self.height += self.rise * dt;
            if self.height <= floor {
                self.height = floor;
                self.flying = self.rise >= 0.0;
            }
        } else {
            (self.height, self.rise) = (floor, 0.0);
        }
    }
}

/// Plat jusqu'à x = 0, puis un versant de `degrees`.
fn hill(degrees: f32) -> impl Fn(f32, f32) -> f32 {
    let tan = degrees.to_radians().tan();
    move |x, _| tan * x.max(0.0)
}

fn slab(degrees: f32) -> impl Fn(f32, f32) -> f32 {
    let tan = degrees.to_radians().tan();
    move |x, _| tan * x
}

#[test]
fn nothing_climbs_fifty_degrees() {
    let straight = hill(50.0);
    // Le même versant, vu en biais par la grille.
    let slanted = |x: f32, z: f32| straight(0.8 * x + 0.6 * z, 0.0);
    let grounds: [Ground; 2] = [&straight, &slanted];
    for (case, dt) in (0..216).flat_map(|c| RATES.map(|dt| (c, dt))) {
        let pick = |n: usize, by: usize| case / by % n;
        let ground = grounds[pick(2, 1)];
        let paced = pick(2, 2) == 0;
        let leg = [0.15, 0.5, 1.5][pick(3, 4)];
        let swing = [0.0, 0.7, 1.2][pick(3, 12)];
        // Sans saut, saut faible, saut fort.
        let apex = [0.0, 0.3, 3.0][pick(3, 36)];
        let mut body = Body::new(ground, [-12.0, 0.0], leg);
        body.paced = paced;
        let mut top = 0.0f32;
        for i in 0..(10.0 / dt) as usize {
            let left = (i as f32 * dt / 1.3) as i32 % 2 == 0;
            // L'élan d'abord : on ne saute qu'à portée du versant.
            if apex > 0.0 && ground(body.at[0] + 2.5, body.at[1]) > 0.0 {
                body.jump(apex);
            }
            body.advance(EAST + if left { swing } else { -swing }, 9.0, dt);
            top = top.max(body.floor());
        }
        assert!(
            top < 1.0,
            "{top} m : dt {dt} patte {leg} saut {apex} zigzag {swing} élan {paced}"
        );
    }
}

fn climbed(degrees: f32, dt: f32) -> f32 {
    let ground = slab(degrees);
    let mut body = Body::new(&ground, [0.0, 0.0], 0.5);
    for _ in 0..(10.0 / dt) as usize {
        body.advance(EAST, 8.0, dt);
    }
    body.at[0]
}

#[test]
fn thirty_five_degrees_is_slow_but_climbed() {
    for dt in RATES {
        let (gentle, hard) = (climbed(15.0, dt), climbed(35.0, dt));
        assert!(hard > 5.0 && hard < 0.7 * gentle, "{hard} {gentle} {dt}");
        assert!((hard - climbed(35.0, RATES[0])).abs() < 0.1 * hard);
    }
}

#[test]
fn pushing_against_a_wall_never_trembles() {
    let wall = |x: f32, _: f32| if x > 0.0 { 6.0 } else { 0.0 };
    let corner = |x: f32, z: f32| if x > 0.0 || z > 0.0 { 6.0 } else { 0.0 };
    let (at_limit, over, foot) = (slab(40.0), slab(41.0), hill(50.0));
    let grounds: [Ground; 5] = [&wall, &corner, &at_limit, &over, &foot];
    for (case, dt) in (0..20).flat_map(|c| RATES.map(|dt| (c, dt))) {
        let relief = case % 5;
        let mut body = Body::new(grounds[relief], [-5.0, -5.0], 0.5);
        body.paced = case / 5 % 2 == 0;
        let wish = [EAST, 0.8][case / 10];
        let (mut turns, mut last, mut back) = (0, 0.0f32, 0.0f32);
        for i in 0..(8.0 / dt) as usize {
            let before = body.at[0];
            body.advance(wish, 6.0, dt);
            let moved = body.at[0] - before;
            if i as f32 * dt < 3.0 || moved.abs() < 1e-5 {
                continue;
            }
            if moved * last < 0.0 {
                turns += 1;
                back = back.max(moved.abs());
            }
            last = moved;
        }
        assert!(
            turns <= 2 && back < 0.01,
            "relief {relief} cas {case} dt {dt} : {turns} inversions, {back} m"
        );
        if relief < 2 {
            assert!(body.floor() == 0.0 && body.at[0] > -1.5, "{:?}", body.at);
        }
    }
}

#[test]
fn the_barrier_is_neutral_on_gentle_ground() {
    let ground = |x: f32, z: f32| 0.2 * x + 1.2 * (0.22 * x).sin() * (0.18 * z).cos();
    for dt in RATES {
        let mut ruled = Body::new(&ground, [0.0, 0.0], 0.5);
        let mut plain = Body::new(&ground, [0.0, 0.0], 0.5);
        plain.ruled = false;
        for i in 0..(30.0 / dt) as usize {
            let wish = (i as f32 * dt * 0.7).sin() * 3.0;
            for body in [&mut ruled, &mut plain] {
                if i % 97 == 0 {
                    body.jump(0.8);
                }
                body.advance(wish, 7.0, dt);
            }
            let bits = |b: &Body| [b.at[0], b.at[1], b.speed, b.height].map(f32::to_bits);
            assert_eq!(bits(&ruled), bits(&plain), "pas {i}, dt {dt}");
            assert_eq!(ruled.kept, 1.0);
        }
    }
}

#[test]
fn bumps_cost_little_and_contouring_nothing() {
    let time = |ground: Ground, wish: f32| {
        let mut body = Body::new(ground, [0.0, 0.0], 0.5);
        body.heading = wish;
        let mut steps = 0;
        while body.at[0].hypot(body.at[1]) < 500.0 && steps < 20_000 {
            body.advance(wish, 8.0, RATES[0]);
            steps += 1;
        }
        steps as f32
    };
    let flat = time(&|_, _| 0.0, EAST);
    // Bosses de 6° au plus.
    let bumpy = time(&|x, z| 0.7 * (0.15 * x).sin() * (0.1 * z).cos(), EAST);
    assert!((bumpy / flat - 1.0).abs() < 0.05, "{}", bumpy / flat);
    let flank = time(&slab(25.0), 0.0);
    assert!((flank / flat - 1.0).abs() < 0.01, "{}", flank / flat);
}

#[test]
fn steep_ground_slides_and_lets_go() {
    let ground = hill(50.0);
    for dt in RATES {
        let mut body = Body::new(&ground, [8.0, 0.0], 0.5);
        body.advance(EAST, 0.0, dt);
        assert!(!body.footing.can_jump());
        for _ in 0..(8.0 / dt) as usize {
            body.advance(EAST, 0.0, dt);
        }
        assert!(body.floor() < 0.2 && body.footing.slide == [0.0; 2]);
        assert!(body.shock > 2.0 && body.shock < 10.0, "{}", body.shock);
        // Au fond d'un sillon elle s'arrête et retrouve son appui.
        let furrow = |x: f32, _: f32| 1.19 * x.abs();
        let mut body = Body::new(&furrow, [6.0, 0.0], 0.5);
        for _ in 0..(8.0 / dt) as usize {
            body.advance(EAST, 0.0, dt);
        }
        assert!(body.at[0].abs() < 0.5 && body.footing.slide == [0.0; 2]);
        assert!(body.footing.can_jump());
        // Collée au pied, elle repart : en arrière, puis le long.
        for wish in [-EAST, 0.0] {
            let mut body = Body::new(&ground, [-3.0, 0.0], 0.5);
            for _ in 0..(3.0 / dt) as usize {
                body.advance(EAST, 6.0, dt);
            }
            let from = body.at;
            for _ in 0..(3.0 / dt) as usize {
                body.advance(wish, 6.0, dt);
            }
            let gone = (body.at[0] - from[0]).hypot(body.at[1] - from[1]);
            assert!(gone > 5.0, "{gone} m vers {wish} à dt {dt}");
        }
    }
}

#[test]
fn a_ledge_and_a_gap_are_jumped() {
    let ledge = |x: f32, _: f32| if x > 0.0 { 1.5 } else { 0.0 };
    let gap = |x: f32, _: f32| if x > 0.0 && x < 2.5 { -20.0 } else { 0.0 };
    let grounds: [(Ground, f32); 2] = [(&ledge, 1.5), (&gap, 0.0)];
    for (ground, height) in grounds {
        for dt in RATES {
            let mut body = Body::new(ground, [-6.0, 0.0], 0.5);
            for _ in 0..(5.0 / dt) as usize {
                if body.at[0] > -1.4 && body.at[0] < 0.0 {
                    body.jump(3.0);
                }
                body.advance(EAST, 6.0, dt);
            }
            let landed = body.at[0] > 4.0 && body.height == height;
            assert!(landed, "{:?} {} à dt {dt}", body.at, body.height);
        }
    }
}

/// Un saut plus bas que le rebord ne s'y hisse pas : le sol ne porte pas le corps.
#[test]
fn a_jump_too_low_stays_below_the_ledge() {
    let ledge = |x: f32, _: f32| if x > 0.0 { 1.5 } else { 0.0 };
    for dt in RATES {
        let mut body = Body::new(&ledge, [-6.0, 0.0], 0.5);
        for _ in 0..(6.0 / dt) as usize {
            if body.at[0] > -1.4 {
                body.jump(1.2);
            }
            body.advance(EAST, 6.0, dt);
            assert!(body.floor() == 0.0, "{:?} à dt {dt}", body.at);
        }
    }
}

#[test]
fn water_and_wings_ignore_the_slope() {
    let ground = slab(60.0);
    let mut body = Body::new(&ground, [0.0, 0.0], 0.5);
    body.paced = false;
    for _ in 0..60 {
        body.advance(EAST, 0.0, RATES[0]);
    }
    assert!(body.footing.slide != [0.0; 2]);
    body.carried = true;
    let (x, mut expected) = (body.at[0], body.at[0]);
    for _ in 0..60 {
        body.advance(EAST, 5.0, RATES[0]);
        expected += body.heading.sin() * body.speed * RATES[0];
    }
    assert!(expected > x + 1.0 && expected.to_bits() == body.at[0].to_bits());
    assert_eq!(body.footing.slide, [0.0; 2]);
}

#[test]
fn beasts_walk_around_walls() {
    let pm = |degrees: f32| (degrees.to_radians().tan() * 1_000.0) as i64;
    assert_eq!((pm(TUNING.free), pm(TUNING.limit)), (FREE_PM, LIMIT_PM));
    // Une falaise de 8 m sur les colonnes 20 à 23, brèche aux rangées 50 à 53 ; un versant de 50°
    // sur les dix premières rangées.
    let build = |breach: bool| {
        let height = |i: usize| {
            let (x, z) = (i % 64, i / 64);
            let wall = (20..24).contains(&x) && !(breach && (50..54).contains(&z));
            i32::from(wall) * 8_000 + (10 - z as i32).max(0) * 1_192
        };
        Field::new(64, 1_000, (0..64 * 64).map(height).collect()).unwrap()
    };
    let (from, to) = ([5, 30], [40, 30]);
    let open = build(true);
    assert!(!open.clear(from, to) && open.clear(from, [15, 40]));
    let route = open.route(from, to);
    assert!(route.reached && route.tiles.last() == Some(&to));
    let breach = |t: &[usize; 2]| !(20..24).contains(&t[0]) || (50..54).contains(&t[1]);
    assert!(route.tiles.iter().all(breach));
    assert_eq!(route, open.route(from, to));

    let shut = build(false).route(from, to);
    assert!(!shut.reached);
    assert_eq!(shut.tiles.last(), Some(&[19, 30]));
    // Le versant de 50° ne se prend pas, même en biais.
    let north = open.route(from, [5, 0]);
    assert!(!north.reached && north.tiles.last().unwrap()[1] >= 9);
}

/// Le contrôle des chemins garantis : un mur de 3 m de haut, de x = 20 à 24 m, une brèche en z = 30 à 34 m.
#[test]
fn a_guaranteed_path_is_checked() {
    let wall = |x: i64, z: i64| {
        let open = (30_000..34_000).contains(&z);
        x / 10
            + if (20_000..24_000).contains(&x) && !open {
                3_000
            } else {
                0
            }
    };
    for line in [[[0, 0], [40_000, 0]], [[0, 5_000], [40_000, 9_000]]] {
        let [x, z] = first_block(wall, &line).expect("la paroi passe");
        assert!((x - 20_000).abs() <= 150 && (z - line[0][1]).abs() <= 2_200);
        // Dans l'autre sens, c'est l'autre face qui arrête.
        let [back, _] = first_block(wall, &[line[1], line[0]]).unwrap();
        assert!((back - 24_000).abs() <= 150, "{back}");
    }
    let breach = [[0, 0], [15_000, 32_000], [25_000, 32_000], [40_000, 0]];
    assert_eq!(first_block(wall, &breach), None);
    // Un versant : 38° passe, 42° non, même à flanc.
    let slab = |pm: i64| move |x: i64, _: i64| x * pm / 1_000;
    let lines = [[[0, 0], [30_000, 0]], [[0, 0], [2_000, 30_000]]];
    for line in &lines {
        assert_eq!(first_block(slab(781), line), None);
        assert!(first_block(slab(900), line).is_some());
    }
    assert_eq!(first_block(wall, &[]), None);
}

/// La barrière seule : `cargo test -p core_sim --test slope table -- --nocapture`.
#[test]
fn table() {
    println!("pente | montée gardée par la barrière | glissade après 2 s (m/s)");
    for degrees in [
        0.0, 15.0, 25.0, 30.0, 33.0, 35.0, 38.0, 40.0, 45.0, 50.0, 60.0,
    ] {
        let ground = slab(degrees);
        let mut climber = Body::new(&ground, [0.0, 0.0], 0.5);
        climber.paced = false;
        let mut idle = Body::new(&ground, [0.0, 0.0], 0.5);
        for _ in 0..120 {
            climber.advance(EAST, 5.0, RATES[0]);
            idle.advance(EAST, 0.0, RATES[0]);
        }
        let slide = idle.footing.slide[0].hypot(idle.footing.slide[1]);
        println!("{degrees:>4}° | {:.2} | {slide:.2}", climber.kept);
        assert!(degrees > 40.0 || slide < 1e-3);
    }
}
