//! Décision 117 : ce qui est trop raide ne se monte pas, ni en courant, ni en sautant, ni en
//! zigzag ; le reste du monde se marche comme avant.

use core_sim::slope::pace::{pace, Drive};
use core_sim::slope::path::{first_block, Field, FREE_PM, LIMIT_PM, PERCH_PM};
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
    /// Hauteur de l'eau.
    water: Option<f32>,
    /// Ce que le corps dit de sa nage : porté (le pont d'aujourd'hui), ou à flot, pieds compris.
    afloat: bool,
    /// La pointe du corps, quand ce n'est pas l'allure voulue.
    sprint: Option<f32>,
    falls: u32,
    stumble: f32,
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
            water: None,
            afloat: false,
            sprint: None,
            falls: 0,
            stumble: 0.0,
        }
    }

    fn swims(&self) -> bool {
        let deep = |level| level - self.floor() > 0.62 * self.leg;
        !self.flying && self.water.is_some_and(deep)
    }

    fn floor(&self) -> f32 {
        (self.ground)(self.at[0], self.at[1])
    }

    /// Saut de tant de mètres d'apex.
    fn jump(&mut self, apex: f32) {
        if !self.flying && !self.swims() && (!self.ruled || self.footing.can_jump()) {
            (self.flying, self.rise) = (true, (2.0 * GRAVITY * apex).sqrt());
        }
    }

    /// `wish` : cap voulu (0 = +z, `EAST` = +x) et allure, qui est aussi la pointe du corps.
    fn advance(&mut self, wish: f32, top: f32, dt: f32) {
        let floor = self.floor();
        let swims = self.swims();
        self.stumble -= dt;
        let top = if swims || self.stumble > 0.0 {
            0.2 * top
        } else {
            top
        };
        let spacing = self.footing.spacing(self.leg, self.speed, dt);
        let [x, z] = self.at;
        let relief = Relief::sample(spacing, |dx, dz| (self.ground)(x + dx, z + dz));
        if !self.flying {
            let error = (wish - self.heading + PI).rem_euclid(TAU) - PI;
            let goal = top * (1.15 - error.abs() / 1.7).clamp(0.12, 1.0);
            let limit = GRIP / self.speed.max(0.5);
            if self.paced && !swims {
                let heading = [self.heading.sin(), self.heading.cos()];
                let p = pace(&Drive {
                    speed: self.speed,
                    wish: goal,
                    brake: error.abs() > 1.0,
                    top,
                    sprint: self.sprint.unwrap_or(top),
                    power: 3_000.0,
                    mass: 80.0,
                    grade: relief.grade(heading, self.leg),
                    wobble: self.wobble,
                    delta: dt,
                });
                (self.speed, self.wobble) = (p.speed, p.wobble);
                if p.fall {
                    (self.falls, self.stumble) = (self.falls + 1, 0.8);
                }
            } else {
                self.speed += (goal - self.speed).clamp(-GRIP * dt, GRIP * dt);
            }
            self.heading += (error * 2.6).clamp(-limit, limit) * dt;
        }
        let mut by = [self.heading.sin(), self.heading.cos()].map(|v| v * self.speed * dt);
        if self.ruled {
            let medium = if self.carried || swims && !self.afloat {
                Medium::Carried
            } else if swims {
                Medium::Afloat { feet: self.height }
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
            let float = self.water.map_or(floor, |w| w - 0.5 * self.leg);
            let low = floor.max(float);
            if self.height <= low {
                self.height = low;
                self.flying = self.rise >= 0.0;
            }
        } else {
            let float = self.water.filter(|_| swims).map(|w| w - 0.5 * self.leg);
            (self.height, self.rise) = (float.map_or(floor, |y| y.max(floor)), 0.0);
        }
    }

    /// Avance pendant tant de secondes. Aucun pas n'est un bond : ni en travers, ni en hauteur.
    fn run(&mut self, wish: f32, top: f32, seconds: f32, dt: f32) {
        for _ in 0..(seconds / dt) as usize {
            let (at, height) = (self.at, self.height);
            self.advance(wish, top, dt);
            let gone = (self.at[0] - at[0]).hypot(self.at[1] - at[1]);
            assert!(gone < 20.0 * dt, "bond de {gone} m en {at:?}, dt {dt}");
            let rise = self.height - height;
            assert!(
                rise < 12.0 * dt + 0.2 * self.leg,
                "monte de {rise} m en {at:?}, dt {dt}"
            );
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
    let (rough, humps) = (bumpy(43.0, 1.0, 1.0, true), bumpy(41.0, 2.0, 0.5, true));
    let grounds: [Ground; 7] = [&wall, &corner, &at_limit, &over, &foot, &rough, &humps];
    for (case, dt) in (0..28).flat_map(|c| RATES.map(|dt| (c, dt))) {
        let relief = case % 7;
        let mut body = Body::new(grounds[relief], [-5.0, -5.0], 0.5);
        body.paced = case / 7 % 2 == 0;
        // En biais, un corps longe les bosses et ondule avec elles : ce n'est pas trembler.
        let wish = if relief < 5 {
            [EAST, 0.8][case / 14]
        } else {
            EAST
        };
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
    assert_eq!(pm(TUNING.perch), PERCH_PM);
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

/// Un chemin accepté se marche presque toujours : le corps n'est ni emporté, ni arrêté. Le reste est
/// une limite connue, sur des bosses proches de 40°.
#[test]
fn an_accepted_path_is_walked() {
    let (mut open, mut shut, mut late, mut swept) = (0, 0, 0, 0);
    for case in 0..240 {
        let pick = |n: usize, by: usize| case / by % n;
        let degrees = [20.0, 30.0, 36.0, 39.0, 44.0][pick(5, 1)];
        let (wave, lean) = [(1.0, 0.4), (3.0, 0.3), (8.0, 0.4), (1.5, 0.9)][pick(4, 5)];
        let ground = bumpy(degrees, wave, lean, true);
        let way = [EAST, 0.0, 0.8, -0.8][pick(4, 20)];
        let from = [15.0 + pick(3, 80) as f32 * 0.7, 3.3];
        let to = [from[0] + 12.0 * way.sin(), from[1] + 12.0 * way.cos()];
        let mm = |p: [f32; 2]| p.map(|v| (v * 1_000.0) as i64);
        let height = |x: i64, z: i64| (ground(x as f32 / 1e3, z as f32 / 1e3) * 1e3) as i64;
        if first_block(height, &[mm(from), mm(to)]).is_some() {
            shut += 1;
            continue;
        }
        open += 1;
        let mut body = Body::new(&ground, from, 1.0);
        body.heading = way;
        let mut slid = false;
        let gap = |at: [f32; 2]| [to[0] - at[0], to[1] - at[1]];
        for _ in 0..(60.0 / RATES[1]) as usize {
            let [x, z] = gap(body.at);
            if x.hypot(z) > 0.5 {
                body.advance(x.atan2(z), 3.0, RATES[1]);
                slid |= !body.footing.can_jump();
            }
        }
        let left = gap(body.at);
        swept += usize::from(slid);
        late += usize::from(left[0].hypot(left[1]) > 1.0);
    }
    println!("sur {open} chemins : {late} arrêtés, {swept} emportés");
    assert!(
        swept == 0 && late * 10 < open,
        "{late} et {swept} sur {open}"
    );
    assert!(open > 40 && shut > 40, "{open} ouverts, {shut} fermés");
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

/// Un versant de `degrees` en moyenne, après 0 : des rides en travers, ou des bosses en damier.
/// `wave` : longueur d'onde en mètres ; `lean` : ce que les bosses ajoutent à la pente (tangente).
fn bumpy(degrees: f32, wave: f32, lean: f32, dots: bool) -> impl Fn(f32, f32) -> f32 {
    let (tan, k) = (degrees.to_radians().tan(), TAU / wave);
    move |x, z| {
        let across = if dots { (k * z).cos() } else { 1.0 };
        let bump = lean / k * (k * x).sin() * across;
        tan * x.max(0.0) + bump * (x / wave).clamp(0.0, 1.0)
    }
}

/// Hauteur gagnée au mieux en `seconds` par un corps lancé vers +x. `swing` : écart de cap du
/// zigzag, au hasard si négatif ; `apex` : hauteur des sauts, tentés sans arrêt.
fn gained(ground: Ground, leg: f32, swing: f32, apex: f32, seconds: f32, dt: f32) -> f32 {
    let mut body = Body::new(ground, [-8.0, 0.3], leg);
    let mut top = 0.0f32;
    for i in 0..(seconds / dt) as usize {
        let time = i as f32 * dt;
        let turn = if swing < 0.0 {
            1.4 * (swing * 7.3 * (time / 0.6).floor()).sin()
        } else if (time / 1.3) as i32 % 2 == 0 {
            swing
        } else {
            -swing
        };
        if apex > 0.0 && body.at[0] > -2.0 {
            body.jump(apex);
        }
        body.advance(EAST + turn, 9.0, dt);
        if !body.flying {
            top = top.max(body.floor());
        }
    }
    top
}

/// Un ressaut plus petit que le corps ne le retient pas sur un versant raide ; un vrai replat, si.
#[test]
fn a_bump_does_not_hold_but_a_shelf_does() {
    let leg = 0.5;
    for dt in RATES {
        // Le cas vu en jeu : 44° de moyenne, moins de 40° par endroits.
        for (degrees, wave, lean) in [(44.0, 1.0, 0.3), (44.0, 0.5, 0.5), (50.0, 0.7, 0.8)] {
            let ground = bumpy(degrees, wave, lean, true);
            for start in 0..12 {
                let mut body = Body::new(&ground, [12.0 + 0.09 * start as f32, 0.1], leg);
                let from = body.floor();
                body.run(EAST, 0.0, 6.0, dt);
                let lost = from - body.floor();
                assert!(
                    lost > 1.0,
                    "{degrees}° tient, {lost} m perdus, départ {start}, dt {dt}"
                );
            }
        }
        // Un versant de 55° coupé d'une marche de tant de pattes, un peu penchée.
        for (wide, holds) in [(0.5, false), (3.0, true)] {
            let wide = wide * leg;
            let ground = |x: f32, _: f32| {
                1.43 * (x.min(0.0) + (x - wide).max(0.0)) + 0.2 * x.clamp(0.0, wide)
            };
            let mut body = Body::new(&ground, [0.5 * wide, 0.0], leg);
            body.run(EAST, 0.0, 5.0, dt);
            let held = body.at[0] >= 0.0;
            assert_eq!(held, holds, "marche de {wide} m, dt {dt} : {:?}", body.at);
            assert!(!holds || body.footing.can_jump());
        }
    }
}

/// Où que la glissade s'arrête, le corps a un appui : il n'est jamais retenu sans pouvoir sauter.
#[test]
fn a_slide_never_ends_in_a_trap() {
    for (wave, lean) in [(0.4, 1.5), (0.8, 2.5), (1.5, 1.5), (3.0, 2.5)] {
        for (start, dt) in (0..16).flat_map(|s| RATES[..2].iter().map(move |dt| (s, *dt))) {
            let ground = bumpy(46.0, wave, lean, start % 2 == 0);
            let mut body = Body::new(&ground, [9.0 + 0.21 * start as f32, 0.0], 0.5);
            body.run(EAST, 0.0, 12.0, dt);
            let from = body.at;
            body.run(EAST, 0.0, 1.0, dt);
            let still = (body.at[0] - from[0]).hypot(body.at[1] - from[1]) < 0.01;
            let free = body.footing.can_jump();
            assert!(!still || free, "{wave} {lean} : pris en {from:?}, dt {dt}");
        }
    }
}

/// Bosselé ou non, un versant de plus de 40° ne se grimpe pas de ressaut en ressaut.
#[test]
fn bumps_are_not_a_ladder() {
    let leg = 0.5;
    for (degrees, wave, lean) in [
        (43.0, 1.0, 1.0),
        (43.0, 2.0, 0.6),
        (45.0, 1.5, 0.6),
        (50.0, 1.0, 1.0),
    ] {
        let ground = bumpy(degrees, wave * leg, lean, true);
        for dt in &RATES[..2] {
            let [walk, jump] = best_climb(&ground, leg, 20.0, *dt);
            assert!(
                walk < leg && jump < 3.0 * leg,
                "{degrees}° {wave} : {walk} {jump} m, dt {dt}"
            );
        }
    }
    // De larges terrasses, dont chaque contremarche se saute, restent un chemin.
    for dt in RATES {
        assert!(terraced(1.0, 2.0, dt) > 8.0, "dt {dt}");
    }
}

/// Hauteur gagnée en 40 s sur des terrasses, au mieux de neuf pilotes : le corps recule pour
/// prendre son élan (`back` secondes), puis saute de 2 m à `near` mètres de la contremarche.
fn terraced(rise: f32, tread: f32, dt: f32) -> f32 {
    let stairs = |x: f32, _: f32| rise * (x / tread).floor().max(0.0);
    let mut best = 0.0f32;
    for (near, pause) in [0.5, 0.8, 1.2]
        .into_iter()
        .flat_map(|n| [0.2, 0.4, 0.7].map(|p| (n, p)))
    {
        let mut body = Body::new(&stairs, [-6.0, 0.0], 0.5);
        let mut back = 0.0f32;
        for _ in 0..(40.0 / dt) as usize {
            back -= dt;
            if !body.flying && back <= 0.0 && stairs(body.at[0] + near, 0.0) > body.floor() {
                if body.speed > 1.5 {
                    body.jump(2.0);
                } else if back < -0.8 {
                    back = pause;
                }
            }
            body.advance(if back > 0.0 { -EAST } else { EAST }, 6.0, dt);
            if !body.flying {
                best = best.max(body.floor());
            }
        }
    }
    best
}

#[test]
#[ignore = "mesure"]
fn terraces() {
    for rise in [0.25f32, 0.5, 1.0, 1.5] {
        for tread in [0.375f32, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0] {
            let mean = (rise / tread).atan().to_degrees();
            println!(
                "{rise} x {tread} ({mean:.0}°) : {:?}",
                RATES.map(|dt| terraced(rise, tread, dt))
            );
        }
    }
}

#[test]
fn a_run_up_does_not_carry_up_a_steep_slope() {
    let leg = 0.5;
    for (degrees, lean) in [45.0, 50.0, 60.0]
        .into_iter()
        .flat_map(|d| [(d, 0.0), (d, 0.6)])
    {
        let ground = bumpy(degrees, 1.0, lean, true);
        for dt in RATES {
            let mut body = Body::new(&ground, [-25.0, 0.0], leg);
            let mut top = 0.0f32;
            for _ in 0..(6.0 / dt) as usize {
                body.advance(EAST, 9.0, dt);
                top = top.max(body.floor());
            }
            assert!(top < leg, "{degrees}° bosses {lean} : {top} m, dt {dt}");
            body.run(EAST, 0.0, 6.0, dt);
            let end = body.floor();
            let near = if dt < 0.05 { 0.3 } else { 1.0 };
            assert!(
                end < near * leg && body.footing.can_jump(),
                "resté à {end} m, dt {dt}"
            );
        }
    }
}

#[test]
fn jumping_at_a_wall_gains_nothing() {
    let wall = |x: f32, _: f32| if x > 0.0 { 6.0 } else { 0.0 };
    let steep = hill(65.0);
    let grounds: [(Ground, f32); 2] = [(&wall, 0.0), (&steep, TUNING.hop * 0.5)];
    for (ground, gain) in grounds {
        for (dt, wish) in RATES
            .into_iter()
            .flat_map(|dt| [EAST, 0.9].map(|w| (dt, w)))
        {
            for again in [false, true] {
                let mut body = Body::new(ground, [-8.0, 0.0], 0.5);
                let (mut feet, mut jumped) = (0.0f32, false);
                for _ in 0..(12.0 / dt) as usize {
                    if body.at[0] > -1.0 && (again || !jumped) {
                        body.jump(1.5);
                        jumped = true;
                    }
                    body.advance(wish, 8.0, dt);
                    feet = feet.max(body.height);
                    assert!(body.floor() <= gain + 0.05, "{} m, dt {dt}", body.floor());
                }
                assert!(
                    jumped && feet < 1.5 + gain + 0.05,
                    "pieds à {feet} m, dt {dt}"
                );
            }
        }
    }
}

/// Un plateau, une descente de 25 m de long, un plat.
fn descent(degrees: f32) -> impl Fn(f32, f32) -> f32 {
    let tan = degrees.to_radians().tan();
    move |x, _| -tan * x.clamp(0.0, 25.0)
}

#[test]
fn a_steep_descent_trips_or_sweeps_away() {
    for dt in RATES {
        for degrees in [36.0, 39.0] {
            let ground = descent(degrees);
            let falls = [9.0, 2.5].map(|speed| {
                let mut body = Body::new(&ground, [-10.0, 0.0], 0.5);
                body.sprint = Some(9.0);
                body.run(EAST, speed, 20.0, dt);
                assert!(
                    body.at[0] > 25.0,
                    "{degrees}° à {speed} m/s : {:?}",
                    body.at
                );
                body.falls
            });
            assert!(
                falls[0] > 0 && falls[1] == 0,
                "{degrees}° : {falls:?}, dt {dt}"
            );
        }
        for degrees in [45.0, 55.0] {
            let ground = descent(degrees);
            let mut body = Body::new(&ground, [-3.0, 0.0], 0.5);
            body.run(EAST, 2.5, 2.5, dt);
            assert!(
                body.footing.slide[0] > 0.5,
                "{degrees}° ne glisse pas, dt {dt}"
            );
            // Commande lâchée, la glissade continue seule jusqu'en bas.
            body.run(EAST, 0.0, 20.0, dt);
            assert!(
                body.shock > 2.0 && body.shock < 14.0,
                "choc {} dt {dt}",
                body.shock
            );
            assert!(
                body.at[0] > 24.9 && body.at[0] < 40.0,
                "{:?} dt {dt}",
                body.at
            );
            assert!(body.speed == 0.0 && body.footing.slide == [0.0; 2]);
        }
    }
}

#[test]
fn water_takes_the_slide_and_gives_no_way_up() {
    // Un versant plonge dans un bassin de 4 m de fond ; en face, une berge.
    let basin = |from: f32, bank: f32| {
        let tan = [from, bank].map(|d| d.to_radians().tan());
        move |x: f32, _: f32| (-tan[0] * x).max(tan[1] * (x - 20.0)).clamp(-4.0, 12.0)
    };
    for (dt, afloat) in RATES
        .into_iter()
        .flat_map(|dt| [false, true].map(|a| (dt, a)))
    {
        // En courant dans une pente douce, en glissant dans une raide.
        for (from, wish) in [(25.0, 9.0), (50.0, 0.0)] {
            for bank in [20.0, 50.0, 70.0] {
                let ground = basin(from, bank);
                let mut body = Body::new(&ground, [-8.0, 0.0], 0.5);
                (body.water, body.afloat) = (Some(0.0), afloat);
                let mut wet = 0;
                while !body.swims() && wet < (20.0 / dt) as usize {
                    body.run(EAST, wish, dt, dt);
                    wet += 1;
                }
                let what = format!("{from}° vers {bank}°, dt {dt}, à flot {afloat}");
                assert!(
                    body.swims() && body.shock == 0.0,
                    "{what} : choc {}",
                    body.shock
                );
                body.run(EAST, 9.0, 1.5, dt);
                let slide = body.footing.slide;
                assert!(
                    body.speed < 2.0 && slide == [0.0; 2],
                    "{what} : {}",
                    body.speed
                );
                for _ in 0..(30.0 / dt) as usize {
                    body.jump(1.0);
                    body.run(EAST, 9.0, dt, dt);
                }
                if bank < 30.0 {
                    assert!(body.floor() > 5.0, "{what} : ne sort pas, {:?}", body.at);
                } else {
                    assert!(body.floor() < 0.3, "{what} : grimpe à {}", body.floor());
                }
                assert_eq!(body.shock, 0.0, "{what}");
            }
        }
    }
    // Un quai : à flot, les pieds sous le bord, on ne se retrouve pas dessus.
    let quay = |x: f32, _: f32| if x > 0.0 { 3.0 } else { -4.0 };
    for dt in RATES {
        let mut body = Body::new(&quay, [-6.0, 0.0], 0.5);
        (body.water, body.afloat, body.height) = (Some(0.0), true, -0.25);
        body.run(EAST, 9.0, 10.0, dt);
        assert!(body.swims() && body.at[0] > -1.5, "{:?}, dt {dt}", body.at);
    }
}

/// Le mieux de plusieurs pilotes : à pied, puis en sautant. Droit, deux zigzags, deux au hasard.
fn best_climb(ground: Ground, leg: f32, seconds: f32, dt: f32) -> [f32; 2] {
    [[0.0, 0.0], [0.8, 2.0]].map(|jumps| {
        let mut best = 0.0f32;
        for apex in jumps {
            for swing in [0.0, 0.7, 1.2, -1.0, -2.0] {
                best = best.max(gained(ground, leg, swing, apex, seconds, dt));
            }
        }
        best
    })
}

#[test]
#[ignore = "mesure : cargo test --release -p core_sim --test slope sweep -- --ignored --nocapture"]
fn sweep() {
    std::thread::scope(|scope| {
        let hands: Vec<_> = [43.0f32, 45.0, 50.0, 55.0]
            .into_iter()
            .map(|degrees| {
                scope.spawn(move || {
                    let mut lines = vec![];
                    for wave in [0.5f32, 1.0, 2.0, 3.0, 4.0, 6.0, 10.0] {
                        let mut row = format!("{degrees}° {wave:>4}p");
                        for lean in [0.15f32, 0.3, 0.6, 1.0, 1.5] {
                            let mut best = [[0.0f32; 2]; 3];
                            for (dots, leg) in [(false, 0.5), (true, 0.5), (true, 1.0)] {
                                let ground = bumpy(degrees, wave * leg, lean, dots);
                                for (r, best) in best.iter_mut().enumerate() {
                                    let got = best_climb(&ground, leg, 25.0, RATES[r]);
                                    *best = [0, 1].map(|i| best[i].max(got[i] / leg));
                                }
                            }
                            row += &format!(" | {lean:.2}");
                            for [walk, jump] in best {
                                row += &format!(" {walk:>4.1}/{jump:<4.1}");
                            }
                        }
                        lines.push(row);
                    }
                    lines
                })
            })
            .collect();
        println!("en pattes, à pied/en sautant, à 60, 30 et 10 pas par seconde");
        for hand in hands {
            for line in hand.join().unwrap() {
                println!("{line}");
            }
        }
    });
}
