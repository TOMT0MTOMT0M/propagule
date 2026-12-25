//! Les troupeaux : semis stable et bien placé sur de vraies planètes, conduite devant le joueur,
//! sur un sol qui borne les corps par la règle de pente (`slope`).

use core_sim::fauna::{births, province_at, provinces, Diet, Fauna, Temperament};
use core_sim::herds::{
    apart, squares_around, Beast, Build, Group, Herds, Load, Player, Posture, Sowing, Terrain,
    HERDS_VERSION, SIDE_MM,
};
use core_sim::planet::height::Ground;
use core_sim::planet::{cell_at, Biome, Water, WorldMap, WIDTH_MM};
use core_sim::shore::Temper;
use core_sim::slope::pace::{pace, Drive};
use core_sim::slope::{Footing, Medium, Relief, Step};
use core_sim::{Rng, Vec2};
use std::collections::BTreeMap;
use std::f32::consts::{PI, TAU};
use std::sync::OnceLock;

const DT: f32 = 1.0 / 30.0;
const WALK: i32 = 8_000;
const RUN: i32 = 25_000;
const STILL: i32 = 4_000;
const BUILD: Build = Build {
    leg: 0.6,
    sprint: 8.0,
    radius: 0.7,
};
/// Où se posent les scènes d'essai, en millimètres du monde.
const STAGE: Vec2 = Vec2 {
    x: 20_000_000,
    y: 16_000_000,
};

const STAGE_SEAM: Vec2 = Vec2 { x: 0, ..STAGE };

fn world(seed: u64) -> &'static (Ground<WorldMap>, Fauna) {
    static WORLDS: [OnceLock<(Ground<WorldMap>, Fauna)>; 3] = [const { OnceLock::new() }; 3];
    WORLDS[seed as usize].get_or_init(|| {
        let ground = Ground::world(seed);
        let birth = births(ground.map())[1].1;
        let fauna = Fauna::draw(seed, &provinces(ground.map()), birth).expect("a birthplace");
        (ground, fauna)
    })
}

/// Un sol d'essai : hauteur en mètres à (x, z) mètres de `STAGE` ; la mer est au niveau 0.
struct Land<F>(F);

impl<F: Fn(f32, f32) -> f32> Terrain for Land<F> {
    fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        let [x, z] = [x - i64::from(STAGE.x), y - i64::from(STAGE.y)].map(|v| v as f32 / 1_000.0);
        ((self.0)(x, z) * 1_000.0) as i32
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        -self.height_mm(x, y)
    }
}

/// Le vrai sol, lu comme le pont le lira : des hauteurs au pas de 0,75 m, droites entre elles.
struct Laid {
    ground: &'static Ground<WorldMap>,
    kept: BTreeMap<(i64, i64), i32>,
}

impl Terrain for Laid {
    fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        const CELL: i64 = 750;
        let (i, j) = (x.div_euclid(CELL), y.div_euclid(CELL));
        let (u, v) = (x - i * CELL, y - j * CELL);
        let mut at = |i: i64, j: i64| {
            let height = || self.ground.height_mm(i * CELL, j * CELL);
            i64::from(*self.kept.entry((i, j)).or_insert_with(height))
        };
        let near = at(i, j) * (CELL - u) + at(i + 1, j) * u;
        let far = at(i, j + 1) * (CELL - u) + at(i + 1, j + 1) * u;
        ((near * (CELL - v) + far * v) / (CELL * CELL)) as i32
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        -self.height_mm(x, y)
    }
}

/// Un mur nord-sud : sa place à l'est de `STAGE`, sa demi-longueur, en mètres.
type Wall = Option<[f32; 2]>;

/// Un corps d'essai qui imite `Walker::advance_on` : virage borné, élan, barrière de pente.
struct Body {
    at: Vec2,
    rest: [f32; 2],
    heading: f32,
    speed: f32,
    footing: Footing,
    wobble: f32,
    /// La plus grande profondeur où il a mis les pattes (m), et le temps passé à glisser.
    deepest: f32,
    slid: f32,
    turned: f32,
}

impl Body {
    fn new(beast: &Beast) -> Self {
        Self {
            at: beast.at,
            rest: [0.0; 2],
            heading: beast.heading,
            speed: 0.0,
            footing: Footing::default(),
            wobble: 0.0,
            deepest: 0.0,
            slid: 0.0,
            turned: 0.0,
        }
    }

    fn follow(&mut self, beast: &Beast, build: &Build, land: &mut impl Terrain, wall: Wall) {
        let was = self.at;
        let error = (beast.heading - self.heading + PI).rem_euclid(TAU) - PI;
        let top = build.sprint;
        let goal = beast.pace * top * (1.15 - error.abs() / 1.7).clamp(0.12, 1.0);
        let limit = (1.9 / build.leg.sqrt()).min(6.9 / self.speed.max(0.5));
        let turn = (error * 2.6).clamp(-limit, limit) * DT;
        self.heading += turn;
        self.turned += turn.abs();
        let spacing = self.footing.spacing(build.leg, self.speed, DT);
        let (x, y) = (i64::from(self.at.x), i64::from(self.at.y));
        let relief = Relief::sample(spacing, |dx, dz| {
            let [dx, dz] = [dx, dz].map(|v| (v * 1_000.0) as i64);
            land.height_mm(x + dx, y + dz) as f32 / 1_000.0
        });
        let way = [self.heading.sin(), self.heading.cos()];
        let got = pace(&Drive {
            speed: self.speed,
            wish: goal,
            brake: error.abs() > 1.0,
            top,
            sprint: top,
            power: 1_500.0,
            mass: 40.0,
            grade: relief.grade(way, build.leg),
            wobble: self.wobble,
            delta: DT,
        });
        (self.speed, self.wobble) = (got.speed, got.wobble);
        let stride = self.footing.tread(
            &relief,
            &Step {
                by: way.map(|v| v * self.speed * DT),
                speed: self.speed,
                leg: build.leg,
                medium: Medium::Ground,
                delta: DT,
            },
        );
        self.speed = stride.speed;
        self.slid += if stride.sliding { DT } else { 0.0 };
        for (rest, by) in self.rest.iter_mut().zip(stride.by) {
            *rest += by * 1_000.0;
        }
        let whole = self.rest.map(f32::trunc);
        self.rest = [self.rest[0] - whole[0], self.rest[1] - whole[1]];
        (self.at.x, self.at.y) = (self.at.x + whole[0] as i32, self.at.y + whole[1] as i32);
        if let Some([east, half]) = wall {
            // Un solide que `Terrain` ne montre pas : on glisse le long, on ne le passe pas.
            let side = |at: Vec2| apart(place([east, 0.0]), at).x;
            let beside = apart(STAGE, self.at).y as f32 / 1_000.0;
            if beside.abs() < half && (side(was) > 0) != (side(self.at) > 0) {
                self.at.x = was.x;
                self.speed = metres(was, self.at) / DT;
            }
        }
        let depth = land.depth_mm(self.at.x.into(), self.at.y.into());
        self.deepest = self.deepest.max(depth as f32 / 1_000.0);
    }
}

struct Stage<T> {
    herds: Herds,
    land: T,
    build: Build,
    player: Player,
    bodies: BTreeMap<u32, Body>,
    beasts: Vec<Beast>,
    /// Le plus petit écart entre deux corps, en mètres.
    closest: f32,
    time: f32,
    wall: Wall,
}

impl<T: Terrain> Stage<T> {
    fn new(herds: Herds, land: T, player: Vec2) -> Self {
        Self {
            herds,
            land,
            build: BUILD,
            player: Player {
                at: player,
                noise_mm: STILL,
                ..Player::default()
            },
            bodies: BTreeMap::new(),
            beasts: Vec::new(),
            closest: f32::MAX,
            time: 0.0,
            wall: None,
        }
    }

    fn tick(&mut self) {
        for (id, body) in &self.bodies {
            self.herds.moved(*id, body.at, body.heading, body.speed);
        }
        let told = self.herds.step(DT, &[self.player], &mut self.land);
        self.beasts = told.to_vec();
        self.bodies.retain(|id, _| told.iter().any(|b| b.id == *id));
        for beast in &self.beasts {
            let body = (self.bodies.entry(beast.id)).or_insert_with(|| Body::new(beast));
            body.follow(beast, &self.build, &mut self.land, self.wall);
        }
        let places: Vec<Vec2> = self.bodies.values().map(|b| b.at).collect();
        for (i, a) in places.iter().enumerate() {
            for b in &places[i + 1..] {
                self.closest = self.closest.min(metres(*a, *b));
            }
        }
        self.time += DT;
    }

    /// Le joueur va vers `goal` (mètres depuis `STAGE`) à cette allure, le temps donné.
    fn play(&mut self, seconds: f32, walk: Option<([f32; 2], f32)>, noise_mm: i32) {
        self.player.noise_mm = noise_mm;
        for _ in 0..(seconds / DT) as u32 {
            if let Some((goal, speed)) = walk {
                let to = apart(self.player.at, place(goal));
                let by = to.with_length(((speed * DT * 1_000.0) as i32).min(to.length()));
                (self.player.at.x, self.player.at.y) =
                    (self.player.at.x + by.x, self.player.at.y + by.y);
            }
            self.tick();
        }
    }

    fn count(&self, posture: Posture) -> usize {
        self.beasts.iter().filter(|b| b.posture == posture).count()
    }

    fn nearest(&self) -> f32 {
        let far = self.bodies.values().map(|b| metres(b.at, self.player.at));
        far.fold(f32::MAX, f32::min)
    }

    /// Diamètre du groupe.
    fn width(&self) -> f32 {
        let all = || self.bodies.values();
        all()
            .flat_map(|a| all().map(|b| metres(a.at, b.at)))
            .fold(0.0, f32::max)
    }

    fn middle(&self) -> [f32; 2] {
        let n = self.bodies.len() as f32;
        self.bodies.values().fold([0.0; 2], |sum, b| {
            let by = apart(STAGE, b.at);
            [
                sum[0] + by.x as f32 / 1e3 / n,
                sum[1] + by.y as f32 / 1e3 / n,
            ]
        })
    }

    fn deepest(&self) -> f32 {
        self.bodies.values().fold(0.0, |d, b| b.deepest.max(d))
    }
}

fn metres(a: Vec2, b: Vec2) -> f32 {
    apart(a, b).length() as f32 / 1_000.0
}

fn place([x, z]: [f32; 2]) -> Vec2 {
    Vec2 {
        x: STAGE.x + (x * 1_000.0) as i32,
        y: STAGE.y + (z * 1_000.0) as i32,
    }
}

/// Une faune dont l'espèce 0 a ce caractère et cet écart au joueur.
fn fauna_of(temperament: Temperament, gap: i32) -> Fauna {
    static MAP: OnceLock<Fauna> = OnceLock::new();
    let mut fauna = MAP
        .get_or_init(|| {
            let land = core_sim::fauna::Province {
                land: 60,
                temperature: 45,
                water: 50,
                light: 50,
                altitude: 3,
                biome: 3,
                by_land: [true; 2],
            };
            Fauna::draw(1, &[land; 32], 9).expect("land everywhere")
        })
        .clone();
    let first = &mut fauna.species[0];
    (first.temperament, first.start, first.paced) = (temperament, gap, true);
    first.diet = if temperament == Temperament::Hunting {
        Diet::Hunter
    } else {
        Diet::Grazer
    };
    fauna
}

/// Un groupe de l'espèce 0 au milieu de la scène, le joueur à cette place.
fn scene<F: Fn(f32, f32) -> f32>(
    temperament: Temperament,
    gap: i32,
    count: usize,
    ground: F,
    player: [f32; 2],
) -> Stage<Land<F>> {
    let mut herds = Herds::new(
        &fauna_of(temperament, gap),
        0,
        Temper::Brisk,
        Load::default(),
    );
    let square = squares_around(STAGE, 0)[0].1;
    let places = (0..count)
        .map(|k| {
            let (far, angle) = ((k as f32).sqrt() * 2.4, k as f32 * 2.4);
            place([far * angle.sin(), far * angle.cos()])
        })
        .collect();
    let group = Group {
        id: square,
        species: 0,
        seed: 77,
        at: STAGE,
        places,
    };
    for square in herds.lacking(&[Player {
        at: STAGE,
        ..Player::default()
    }]) {
        herds.lay(square, None);
    }
    herds.lay(square, Some(group));
    herds.embody(0, BUILD);
    Stage::new(herds, Land(ground), place(player))
}

fn meadow(x: f32, z: f32) -> f32 {
    5.0 + 0.6 * (x / 9.0).sin() + 0.5 * (z / 7.0).cos()
}

// ---------------------------------------------------------------- la conduite

#[test]
fn a_calm_herd_grazes_with_a_head_up_and_moves_together() {
    let mut s = scene(Temperament::Fearful, 0, 6, meadow, [70.0, 0.0]);
    let (mut grazing, mut unguarded, mut far) = (0.0, 0, 0.0_f32);
    let steps = (600.0 / DT) as u32;
    let mut marks: BTreeMap<u32, (f32, f32, f32)> = BTreeMap::new();
    let (mut longest_still, mut spun) = (0.0_f32, 0.0_f32);
    let mut last = BTreeMap::new();
    for k in 0..steps {
        s.tick();
        grazing += s.count(Posture::Graze) as f32 / 6.0 / steps as f32;
        unguarded += u32::from(s.count(Posture::Graze) == 6);
        far = far.max(s.width());
        // Par minute : ce qu'une bête a parcouru et de combien elle a tourné.
        if k % 1_800 == 0 {
            for (id, body) in &mut s.bodies {
                let was = last.insert(*id, body.at);
                let moved = was.map_or(1.0, |was| metres(was, body.at));
                let mark = marks.entry(*id).or_insert((0.0, 0.0, 0.0));
                mark.0 = if moved < 0.3 { mark.0 + 60.0 } else { 0.0 };
                longest_still = longest_still.max(mark.0);
                spun = spun.max(body.turned);
                body.turned = 0.0;
            }
        }
    }
    println!("broute {grazing:.2}, écart {far:.1} m, au plus près {:.2} m, immobile {longest_still} s, {spun:.1} rad/min",
        s.closest);
    assert_eq!(s.beasts.len(), 6);
    assert_eq!(unguarded, 0, "une tête levée au moins");
    assert!((0.35..0.9).contains(&grazing), "{grazing}");
    assert!(far < 40.0, "groupé : {far}");
    assert!(s.closest > 1.0, "{}", s.closest);
    assert!(longest_still <= 120.0, "{longest_still}");
    assert!(spun < 40.0, "tremble : {spun}");
}

#[test]
fn a_slow_walker_is_watched_then_kept_at_a_distance() {
    let mut s = scene(Temperament::Fearful, 0, 6, meadow, [60.0, 0.0]);
    s.play(5.0, None, STILL);
    // 1,4 m/s, droit sur eux, une minute et demie.
    let (mut watched, mut least, mut fled) = (false, f32::MAX, 0);
    for _ in 0..90 {
        let to = s.middle();
        s.play(1.0, Some((to, 1.4)), WALK);
        watched |= s.count(Posture::Watch) == 6;
        least = least.min(s.nearest());
        fled += s.count(Posture::Flee);
    }
    println!(
        "au plus près {least:.1} m, écart {:.1}, corps {:.2}",
        s.width(),
        s.closest
    );
    assert!(watched && fled == 0, "{watched} {fled}");
    assert!((8.0..20.0).contains(&least), "{least}");
    assert!(
        s.width() < 25.0 && s.closest > 0.9,
        "{} {}",
        s.width(),
        s.closest
    );
    // Il repart : elles se remettent à brouter.
    let mut grazed = 0;
    for _ in 0..90 {
        s.play(1.0, Some(([200.0, 0.0], 1.4)), WALK);
        grazed += u32::from(s.count(Posture::Graze) >= 2);
    }
    assert!(grazed > 20, "{grazed} s");
}

#[test]
fn a_gallop_scatters_nothing_the_herd_flees_as_one() {
    let mut s = scene(Temperament::Fearful, 0, 8, meadow, [60.0, 0.0]);
    s.play(3.0, None, STILL);
    let mut widest = 0.0_f32;
    let mut apart_ways = 0.0_f32;
    let mut fled = false;
    for _ in 0..12 {
        let to = s.middle();
        s.play(1.0, Some((to, 7.0)), RUN);
        fled |= s.count(Posture::Flee) == 8;
        widest = widest.max(s.width());
        if s.count(Posture::Flee) == 8 {
            let ways = s.bodies.values().map(|b| b.heading);
            let sum = ways.fold([0.0, 0.0], |a, h| [a[0] + h.sin(), a[1] + h.cos()]);
            apart_ways = apart_ways.max(1.0 - sum[0].hypot(sum[1]) / 8.0);
        }
    }
    println!(
        "large de {widest:.1} m, caps {apart_ways:.2}, corps {:.2}, au plus près {:.1}",
        s.closest,
        s.nearest()
    );
    assert!(fled && widest < 30.0, "{fled} {widest}");
    assert!(apart_ways < 0.25, "du même côté : {apart_ways}");
    assert!(s.closest > 0.8, "sans se traverser : {}", s.closest);
    // Il renonce : elles se calment, broutent, et rentrent en quelques minutes.
    let gone = s.middle();
    s.play(30.0, Some(([140.0, 0.0], 3.0)), WALK);
    let mut closest = f32::MAX;
    for _ in 0..40 {
        s.play(10.0, None, STILL);
        closest = closest.min(s.middle()[0].hypot(s.middle()[1]));
    }
    let back = s.middle();
    println!("fui à {gone:.0?}, revenu à {back:.0?}");
    assert!(closest < 35.0 && back[0].hypot(back[1]) < 60.0, "{back:?}");
    assert!(s.count(Posture::Flee) == 0);
}

#[test]
fn crouching_lets_us_come_close() {
    let mut s = scene(Temperament::Fearful, 0, 5, meadow, [40.0, 0.0]);
    s.play(60.0, Some(([12.0, 0.0], 0.8)), 2_000);
    assert!(
        s.count(Posture::Flee) == 0 && s.nearest() < 14.0,
        "{}",
        s.nearest()
    );
    assert!(s.count(Posture::Graze) >= 1);
}

/// La mer à `x` = -14, derrière le groupe ; puis une paroi ; puis un fond de baie en U.
fn traps(x: f32, z: f32, trap: usize) -> f32 {
    let bank = |d: f32| (3.0 - 0.35 * d.max(0.0)).max(-8.0);
    match trap {
        0 => bank(-x - 6.0),
        1 => 3.0 + (9.0 * (-x - 12.0)).clamp(0.0, 25.0),
        2 => 3.0 - (9.0 * (-x - 12.0)).clamp(0.0, 25.0) + 30.0,
        _ => bank((-x - 8.0).max(z.abs() - 14.0)),
    }
}

#[test]
fn neither_the_sea_nor_a_cliff_corners_a_herd() {
    for trap in 0..4 {
        let mut s = scene(
            Temperament::Fearful,
            0,
            6,
            |x, z| traps(x, z, trap),
            [40.0, 3.0],
        );
        s.play(3.0, None, STILL);
        let mut pinned = 0.0;
        for _ in 0..25 {
            let to = s.middle();
            s.play(1.0, Some((to, 5.0)), RUN);
            pinned += f32::from(u8::from(s.nearest() < 3.0));
        }
        let slid = s.bodies.values().map(|b| b.slid).fold(0.0, f32::max);
        println!("piège {trap} : eau {:.2} m, glisse {slid:.1} s, collé {pinned} s, au plus près {:.1}, à {:.0?}, large {:.0}",
            s.deepest(), s.nearest(), s.middle(), s.width());
        // On nage à 0,75 patte.
        assert!(s.deepest() < 0.75 * BUILD.leg, "piège {trap}");
        assert!(slid < 1.0, "piège {trap} : {slid}");
        assert!(pinned <= 4.0, "piège {trap} : {pinned}");
        // Laissé en paix, le groupe se calme et se regroupe.
        s.play(20.0, Some(([150.0, 0.0], 5.0)), WALK);
        s.play(120.0, None, STILL);
        assert!(
            s.count(Posture::Flee) == 0 && s.width() < 40.0,
            "piège {trap} : {}",
            s.width()
        );
    }
}

#[test]
fn a_stronger_one_warns_before_it_charges_and_only_two_press() {
    for temperament in [Temperament::Territorial, Temperament::Hunting] {
        let mut s = scene(temperament, 1, 5, meadow, [36.0, 0.0]);
        let mut warned: BTreeMap<u32, f32> = BTreeMap::new();
        let mut struck = 0;
        for k in 0..(40.0 / DT) as u32 {
            // On approche, puis on reste là.
            let at = (36.0 - k as f32 * DT * 2.0).max(5.0);
            s.player.at = place([at, 0.0]);
            s.player.noise_mm = WALK;
            s.tick();
            let pressing = s.beasts.iter().filter(|b| b.posture >= Posture::Threaten);
            assert!(pressing.count() <= 2);
            for beast in &s.beasts {
                let clock = warned.entry(beast.id).or_default();
                match beast.posture {
                    Posture::Threaten => *clock += DT,
                    Posture::Charge | Posture::Hunt => {
                        assert!(*clock >= 1.5, "annoncée {clock} s");
                        struck += 1;
                    }
                    _ => *clock = 0.0,
                }
            }
        }
        assert!(struck > 10, "{temperament:?} : {struck}");
    }
    // Un abri, et la chasseuse renonce.
    let mut s = scene(Temperament::Hunting, 1, 2, meadow, [20.0, 0.0]);
    s.player.sheltered = true;
    s.play(10.0, None, WALK);
    assert_eq!(s.count(Posture::Hunt) + s.count(Posture::Threaten), 0);
}

#[test]
fn an_even_territorial_one_charges_once_and_a_sociable_one_comes_to_see() {
    let mut s = scene(Temperament::Territorial, 0, 1, meadow, [5.0, 0.0]);
    let mut charges = 0;
    let mut before = Posture::Graze;
    for _ in 0..(60.0 / DT) as u32 {
        s.tick();
        let now = s.beasts[0].posture;
        charges += u32::from(now == Posture::Charge && before != Posture::Charge);
        before = now;
    }
    assert_eq!(charges, 1);

    let mut s = scene(Temperament::Sociable, 0, 4, meadow, [22.0, 0.0]);
    let from = s.player.at;
    s.play(20.0, None, STILL);
    assert_eq!(from, s.player.at);
    println!("curieuses à {:.1} m", s.nearest());
    assert!((4.0..11.0).contains(&s.nearest()), "{}", s.nearest());
}

#[test]
fn herds_sleep_and_wake_without_flapping() {
    let mut s = scene(Temperament::Fearful, 0, 5, meadow, [120.0, 0.0]);
    s.tick();
    let ids: Vec<u32> = s.beasts.iter().map(|b| b.id).collect();
    assert_eq!(ids.len(), 5);
    let mut changes = 0;
    let mut there = true;
    for k in 0..1_500 {
        // Trois allers et retours de part et d'autre du rayon d'éveil.
        let at = 140.0 + 20.0 * (k as f32 * DT / 50.0 * 3.0 * TAU).sin();
        s.player.at = place([at, 0.0]);
        s.tick();
        changes += u32::from(there == s.beasts.is_empty());
        there = !s.beasts.is_empty();
    }
    assert_eq!(changes, 0);
    let slept: Vec<Vec2> = s.bodies.values().map(|b| b.at).collect();
    s.player.at = place([185.0, 0.0]);
    s.tick();
    assert!(s.beasts.is_empty());
    s.player.at = place([120.0, 0.0]);
    s.tick();
    assert_eq!(ids, s.beasts.iter().map(|b| b.id).collect::<Vec<_>>());
    for (beast, slept) in s.beasts.iter().zip(slept) {
        assert!(metres(beast.at, slept) < 0.5, "elle reprend sa place");
    }
}

/// Joue une scène seconde par seconde (place du joueur, ou un coup porté) et rend le nombre de
/// départs ; chacun doit suivre 1,5 s d'annonce sans interruption.
fn departures<T: Terrain>(s: &mut Stage<T>, moves: &[(f32, f32, bool)]) -> u32 {
    let mut warned: BTreeMap<u32, f32> = BTreeMap::new();
    let mut gone: BTreeMap<u32, bool> = BTreeMap::new();
    let mut count = 0;
    for (seconds, east, struck) in moves {
        s.player.at = place([*east, 0.0]);
        s.player.struck = struck.then(|| s.beasts[0].id);
        for _ in 0..(seconds / DT) as u32 {
            s.tick();
            s.player.struck = None;
            for beast in &s.beasts {
                let clock = warned.entry(beast.id).or_default();
                let left = beast.posture >= Posture::Charge;
                if left && !gone.insert(beast.id, left).unwrap_or(false) {
                    assert!(*clock >= 1.5, "partie après {clock:.2} s d'annonce");
                    count += 1;
                }
                gone.insert(beast.id, left);
                *clock = if beast.posture == Posture::Threaten {
                    *clock + DT
                } else {
                    0.0
                };
            }
        }
    }
    count
}

#[test]
fn an_old_threat_never_pays_for_the_next_charge() {
    // Une longue menace, on s'éloigne, on revient au contact.
    let mut s = scene(Temperament::Territorial, 1, 1, meadow, [12.0, 0.0]);
    let back = [(40.0, 12.0, false), (6.0, 30.0, false), (4.0, 5.0, false)];
    assert!(departures(&mut s, &back) >= 1);
    // La même, puis un coup porté de loin.
    let mut s = scene(Temperament::Territorial, 1, 1, meadow, [12.0, 0.0]);
    let hit = [(40.0, 12.0, false), (6.0, 30.0, false), (4.0, 30.0, true)];
    assert!(departures(&mut s, &hit) >= 1);
}

#[test]
fn a_charge_carries_even_from_contact() {
    for (temperament, gap) in [(Temperament::Territorial, 0), (Temperament::Hunting, 1)] {
        for east in [1.4, 5.0] {
            let mut s = scene(temperament, gap, 1, meadow, [east, 0.0]);
            s.player.radius_mm = 600;
            let (mut hits, mut clock) = (0, 0.0);
            for _ in 0..(7.0 / DT) as u32 {
                s.tick();
                let beast = &s.beasts[0];
                if beast.strikes {
                    assert!(clock >= 1.5 && beast.posture >= Posture::Charge);
                    assert!(s.nearest() < 0.7 + 0.6 + 0.6, "de loin : {}", s.nearest());
                    hits += 1;
                }
                clock += DT;
            }
            assert_eq!(hits, 1, "{temperament:?} à {east} m");
        }
    }
}

#[test]
fn an_interrupted_charge_was_its_only_one() {
    let mut s = scene(Temperament::Territorial, 0, 1, meadow, [5.5, 0.0]);
    let mut charges = 0;
    let mut before = Posture::Graze;
    for _ in 0..(40.0 / DT) as u32 {
        s.tick();
        let (now, at) = (s.beasts[0].posture, s.beasts[0].at);
        charges += u32::from(now == Posture::Charge && before != Posture::Charge);
        before = now;
        // Dès qu'elle part, on se met à 10 m ; sinon on revient à 5 m.
        let east = if now == Posture::Charge {
            10_000
        } else {
            5_000
        };
        s.player.at = Vec2 {
            x: at.x + east,
            ..at
        };
    }
    assert_eq!(charges, 1);
}

#[test]
fn a_wall_the_ground_does_not_show_is_walked_around() {
    // Un mur derrière elles, le joueur de trois côtés ; puis un mur au milieu d'un groupe au calme.
    for (wall, south, flees) in [
        ([-12.0, 14.0], -8.0, true),
        ([-12.0, 14.0], 0.0, true),
        ([-12.0, 14.0], 8.0, true),
        ([3.0, 9.0], 0.0, false),
    ] {
        let mut s = scene(Temperament::Fearful, 0, 6, |_, _| 5.0, [30.0, south]);
        s.wall = Some(wall);
        s.play(2.0, None, STILL);
        let mut stuck: BTreeMap<u32, u32> = BTreeMap::new();
        let mut longest = 0;
        for _ in 0..if flees { 20 } else { 300 } {
            let was: BTreeMap<u32, Vec2> = s.bodies.iter().map(|(id, b)| (*id, b.at)).collect();
            if flees {
                let to = s.middle();
                s.play(1.0, Some((to, 5.0)), RUN);
            } else {
                s.player.at = place([110.0, 0.0]);
                s.play(1.0, None, STILL);
            }
            // En marche, et pourtant sur place.
            for beast in &s.beasts {
                let still = metres(s.bodies[&beast.id].at, was[&beast.id]) < 0.2;
                let count = stuck.entry(beast.id).or_default();
                *count = if still && beast.pace > 0.0 {
                    *count + 1
                } else {
                    0
                };
                longest = longest.max(*count);
            }
        }
        println!(
            "mur {wall:?}, joueur à {south} : {longest} s contre au plus, à {:.0?}, au plus près {:.1} m",
            s.middle(),
            s.nearest()
        );
        assert!(s.beasts.len() == 6 && longest <= 5, "{longest}");
        assert!(!flees || s.nearest() > 8.0, "{}", s.nearest());
    }
}

#[test]
fn a_group_wakes_by_its_nearest_beast() {
    let mut s = scene(Temperament::Fearful, 0, 2, meadow, [160.0, 0.0]);
    let id = squares_around(STAGE, 0)[0].1;
    let group = Group {
        id,
        species: 0,
        seed: 77,
        at: STAGE,
        places: vec![STAGE, place([35.0, 0.0])],
    };
    s.herds.lay(id, Some(group));
    s.tick();
    assert_eq!(s.beasts.len(), 2, "125 m : la plus proche décide");
    // À 165 m de la plus proche, 200 du milieu, elle ne s'endort pas.
    s.player.at = place([200.0, 0.0]);
    s.tick();
    assert_eq!(s.beasts.len(), 2);
}

#[test]
fn nothing_appears_in_sight() {
    let mut s = scene(Temperament::Fearful, 0, 5, meadow, [400.0, 0.0]);
    let mut herds = Herds::new(
        &fauna_of(Temperament::Fearful, 0),
        0,
        Temper::Brisk,
        Load::default(),
    );
    std::mem::swap(&mut s.herds, &mut herds);
    for square in s.herds.lacking(&[s.player]) {
        s.herds.lay(square, None);
    }
    let id = squares_around(STAGE, 0)[0].1;
    s.play(0.5, None, WALK);
    s.herds.lay(
        id,
        Some(Group {
            id,
            species: 0,
            seed: 77,
            at: STAGE,
            places: vec![STAGE],
        }),
    );
    s.player.at = place([280.0, 0.0]);
    assert_eq!(s.herds.wanted(&[s.player]), [0], "demandé d'assez loin");
    // Le corps n'arrive qu'à 50 m : trop tard pour cette fois.
    s.player.at = place([50.0, 0.0]);
    s.tick();
    s.herds.embody(0, BUILD);
    s.tick();
    assert!(s.beasts.is_empty(), "apparue à 50 m");
    s.player.at = place([95.0, 0.0]);
    s.tick();
    assert_eq!(s.beasts.len(), 1);
    // Son corps rendu, elle s'endort ; un voyage la réveille en vue.
    s.herds.disembody(0);
    s.tick();
    assert!(s.beasts.is_empty());
    assert_eq!(s.herds.in_reach(&[s.player]), [0]);
    s.player.at = place([30.0, 0.0]);
    s.herds.arrive();
    s.tick();
    s.herds.embody(0, BUILD);
    s.tick();
    assert_eq!(s.beasts.len(), 1);
    s.player.at = place([450.0, 0.0]);
    assert!(s.herds.in_reach(&[s.player]).is_empty());
}

#[test]
fn never_more_than_twenty_four_beasts_and_eight_species() {
    let fauna = fauna_of(Temperament::Fearful, 0);
    assert!(fauna.species.len() > 9);
    for (size, most) in [(7, 21), (1, 8)] {
        let mut herds = Herds::new(&fauna, 0, Temper::Brisk, Load::default());
        let player = Player {
            at: STAGE,
            ..Player::default()
        };
        let near = squares_around(STAGE, 250_000);
        for (rank, (_, square)) in near.iter().take(12).enumerate() {
            let far = 20.0 + 8.0 * rank as f32;
            let places = vec![place([far, 0.0]); size];
            // Des groupes de sept de deux espèces, puis dix espèces d'une bête.
            let species = if size == 1 { rank } else { rank % 2 } as u32;
            herds.embody(species, BUILD);
            let group = Group {
                id: *square,
                species,
                seed: rank as u64,
                at: places[0],
                places,
            };
            herds.lay(*square, Some(group));
        }
        let beasts = herds.step(DT, &[player], &mut Land(meadow)).to_vec();
        assert_eq!(beasts.len(), most);
        let far = beasts.iter().map(|b| metres(b.at, STAGE));
        assert!(far.fold(0.0, f32::max) < 85.0, "les plus proches d'abord");
    }
}

/// Un pré sans bord, qui refuse une place hors d'un tour du monde.
struct Flat;

impl Terrain for Flat {
    fn height_mm(&mut self, x: i64, _: i64) -> i32 {
        assert!((0..i64::from(WIDTH_MM)).contains(&x), "{x}");
        5_000
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        -self.height_mm(x, y)
    }
}

#[test]
fn a_herd_flees_across_the_seam() {
    let mut herds = Herds::new(
        &fauna_of(Temperament::Fearful, 0),
        0,
        Temper::Brisk,
        Load::default(),
    );
    let east = |x: i32| Vec2 {
        x: x.rem_euclid(WIDTH_MM),
        ..STAGE
    };
    let group = Group {
        id: squares_around(east(-6_000), 0)[0].1,
        species: 0,
        seed: 77,
        at: east(-6_000),
        places: vec![east(-6_000), east(-9_000), east(-3_000)],
    };
    herds.embody(0, BUILD);
    herds.lay(group.id, Some(group));
    // Le joueur est à l'ouest : elles fuient vers l'est, par la couture.
    let mut player = Player {
        at: east(-25_000),
        noise_mm: RUN,
        ..Player::default()
    };
    let mut bodies: BTreeMap<u32, Body> = BTreeMap::new();
    for _ in 0..(8.0 / DT) as u32 {
        player.at.x += (5.0 * DT * 1e3) as i32;
        for (id, body) in &bodies {
            herds.moved(*id, body.at, body.heading, body.speed);
        }
        let beasts = herds.step(DT, &[player], &mut Flat).to_vec();
        assert_eq!(beasts.len(), 3);
        for beast in beasts {
            assert!((beast.at.x - player.at.x).abs() < 100_000, "autre tour");
            let body = bodies.entry(beast.id).or_insert_with(|| Body::new(&beast));
            body.follow(&beast, &BUILD, &mut Wrapped(Flat), None);
        }
    }
    for body in bodies.values() {
        let by = apart(STAGE_SEAM, body.at).x;
        assert!(by > 15_000, "passée à l'est : {by}");
    }
}

/// Le même sol, lu par un corps qui ne ramène pas ses places dans un tour.
struct Wrapped<T>(T);

impl<T: Terrain> Terrain for Wrapped<T> {
    fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        self.0.height_mm(x.rem_euclid(i64::from(WIDTH_MM)), y)
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        self.0.depth_mm(x.rem_euclid(i64::from(WIDTH_MM)), y)
    }
}

#[test]
fn a_big_body_gets_its_room() {
    let mut s = scene(Temperament::Fearful, 0, 8, meadow, [70.0, 0.0]);
    s.build = Build {
        leg: 1.6,
        sprint: 9.0,
        radius: 2.0,
    };
    s.herds.embody(0, s.build);
    s.tick();
    println!("à l'éveil {:.1} m", s.closest);
    assert!(s.closest >= 4.0, "{}", s.closest);
    s.play(300.0, None, STILL);
    println!("en cinq minutes {:.1} m", s.closest);
    assert!(s.closest >= 3.4, "{}", s.closest);
}

// ---------------------------------------------------------------- de vraies planètes

/// Graines de monde essayées : deux en `--release`, une sinon (une carte est longue en debug).
fn seeds() -> std::ops::RangeInclusive<u64> {
    1..=if cfg!(debug_assertions) { 1 } else { 2 }
}

fn fold(print: u64, value: u64) -> u64 {
    Rng::new(print ^ value).next_u64()
}

#[test]
fn the_same_seed_sows_the_same_groups_on_firm_ground() {
    /// Lieux qui entrent dans l'empreinte ; en debug, les seuls essayés.
    const FROZEN: usize = 3;
    let mut print = u64::from(HERDS_VERSION);
    let (mut groups, mut squares) = (0, 0);
    for seed in seeds() {
        let (ground, fauna) = world(seed);
        let sowing = Sowing::new(fauna);
        let places = ground.map().birthplaces();
        let count = if cfg!(debug_assertions) { FROZEN } else { 10 };
        for (rank, (key, near)) in places.into_iter().take(count).enumerate() {
            let mut herds = [Load::default(); 2].map(|load| {
                Herds::new(
                    fauna,
                    0,
                    Temper::Brisk,
                    Load {
                        beasts: 999,
                        scout_mm: load.sleep_mm,
                        ..load
                    },
                )
            });
            let player = [Player {
                at: near,
                ..Player::default()
            }];
            for species in 0..fauna.species.len() {
                herds
                    .iter_mut()
                    .for_each(|h| h.embody(species as u32, BUILD));
            }
            let mut order = herds[0].lacking(&player);
            for square in &order {
                let group = sowing.sow(ground, *square);
                squares += 1;
                herds[0].lay(*square, group.clone());
                let Some(group) = group else {
                    continue;
                };
                groups += 1;
                let species = &fauna.species[group.species as usize];
                assert!(species.lives_in(province_at(group.at)), "{key}");
                let (least, most) = match species.diet {
                    Diet::Grazer | Diet::SmallPrey => (3, 8),
                    Diet::Hunter => (1, 3),
                    _ => (2, 4),
                };
                assert!((least..=most).contains(&group.places.len()));
                for at in &group.places {
                    let height = |dx: f32, dz: f32| {
                        let [dx, dz] = [dx, dz].map(|v| (v * 1_000.0) as i64);
                        ground.height_mm(i64::from(at.x) + dx, i64::from(at.y) + dz) as f32 / 1e3
                    };
                    let relief = Relief::sample(0.75, height);
                    assert!(relief.center() > 1.0, "{key} : dans l'eau");
                    let mut footing = Footing::default();
                    let stand = Step {
                        by: [0.0; 2],
                        speed: 0.0,
                        leg: 1.0,
                        medium: Medium::Ground,
                        delta: DT,
                    };
                    assert!(!footing.tread(&relief, &stand).sliding && footing.can_jump());
                    if seed == 1 && rank < FROZEN {
                        print = fold(print, at.x as u64);
                        print = fold(print, at.y as u64);
                    }
                }
                if seed == 1 && rank < FROZEN {
                    print = fold(print, group.seed ^ u64::from(group.species));
                }
            }
            order.reverse();
            for square in order {
                herds[1].lay(square, sowing.sow(ground, square));
            }
            let mut land = Laid {
                ground,
                kept: BTreeMap::new(),
            };
            let [a, b] = herds
                .each_mut()
                .map(|h| h.step(0.0, &player, &mut land).to_vec());
            assert_eq!(a, b, "{key}");
        }
    }
    println!("{groups} groupes sur {squares} carrés, empreinte {print:#x}");
    assert!(groups * 10 > squares * 3, "{groups} sur {squares}");
    assert_eq!(
        print, 0x3ecd_018b_ab86_6222,
        "nouvelle empreinte : monter HERDS_VERSION"
    );
}

/// Règle 19 : lignes droites au sec depuis les lieux de naissance ; le temps le plus long sans groupe
/// à portée de vue. `cargo test --release -p core_sim --test herds density -- --ignored --nocapture`.
#[test]
#[ignore = "deux planètes, une minute"]
fn density_along_straight_walks() {
    /// Ce qu'on voit, et ce qu'on marche (m, m/s).
    const VIEW: f32 = 90.0;
    const SPEED: f32 = 2.5;
    const STEP: f32 = 5.0;
    let mut gaps: [Vec<f32>; 2] = [vec![], vec![]];
    let mut kept: BTreeMap<(u64, u32), Option<Group>> = BTreeMap::new();
    let mut diets = BTreeMap::new();
    let mut spent = std::time::Duration::ZERO;
    let mut walked = [0.0_f32; 2];
    for seed in 1..=2 {
        let (ground, fauna) = world(seed);
        let sowing = Sowing::new(fauna);
        for (_, near) in ground.map().birthplaces() {
            let home = ground.landing(near);
            for turn in 0..8 {
                let way = Vec2 { x: 1_000, y: 0 }.rotated(turn * 8_192);
                // En parts de la limite du paysage traversé : 60 s, 120 au désert et sur la glace.
                let (mut since, mut worst, mut long) = (0.0, [0.0_f32; 2], [0, 0]);
                for k in 0..(1_500.0 / STEP) as i32 {
                    let by = |v: i32| v * k * STEP as i32;
                    let at = Vec2 {
                        x: home.x + by(way.x),
                        y: home.y + by(way.y),
                    };
                    let height = |i: i64, j: i64| {
                        ground.height_mm(i64::from(at.x) + i * 750, i64::from(at.y) + j * 750)
                    };
                    let east = f64::from(height(1, 0) - height(-1, 0)) / 1_500.0;
                    let south = f64::from(height(0, 1) - height(0, -1)) / 1_500.0;
                    // La mer, même gelée, ou une pente de 40° : on ne va pas plus loin tout droit.
                    let sea = ground.map().waters()[cell_at(at)] == Water::Sea;
                    if sea || height(0, 0) < 500 || east.hypot(south) > 0.839 {
                        break;
                    }
                    let biome = ground.map().climate_at(at).biome;
                    let kind = usize::from(matches!(biome, Biome::Desert | Biome::Ice));
                    long[kind] += 1;
                    let seen = squares_around(at, VIEW as i32 * 1_000)
                        .iter()
                        .any(|(_, square)| {
                            let group = (kept.entry((seed, *square))).or_insert_with(|| {
                                let start = std::time::Instant::now();
                                let group = sowing.sow(ground, *square);
                                spent += start.elapsed();
                                group
                            });
                            group.as_ref().is_some_and(|g| metres(g.at, at) < VIEW)
                        });
                    let part = STEP / SPEED / [60.0, 120.0][kind];
                    since = if seen { 0.0 } else { since + part };
                    worst[kind] = worst[kind].max(since);
                }
                for kind in 0..2 {
                    // 300 m au moins.
                    if long[kind] >= 60 {
                        gaps[kind].push(worst[kind] * [60.0, 120.0][kind]);
                        walked[kind] += long[kind] as f32 * STEP / 1_000.0;
                    }
                }
            }
        }
        for group in kept
            .iter()
            .filter(|(k, _)| k.0 == seed)
            .filter_map(|(_, g)| g.as_ref())
        {
            let diet = fauna.species[group.species as usize].diet;
            let count = diets.entry(diet).or_insert((0, 0));
            *count = (count.0 + 1, count.1 + group.places.len());
        }
    }
    for (name, limit, kind) in [("ailleurs", 60.0, 0), ("désert, glace", 120.0, 1)] {
        let gaps = &mut gaps[kind];
        gaps.sort_by(f32::total_cmp);
        let over = gaps.iter().filter(|g| **g > limit).count();
        // La règle dit « au plus » ; ce qu'on tient, montagnes et bords de mer compris.
        assert!(
            gaps.len() > 20 && over * 100 <= 8 * gaps.len(),
            "{name} : {over}"
        );
        assert!(gaps[gaps.len() - 1] < 2.5 * limit, "{name}");
        println!("{name} : {} marches, {:.0} km, pire trou médian {:.0} s, 90 % sous {:.0}, pire {:.0}, au-delà de {limit} s : {over}",
            gaps.len(), walked[kind], gaps[gaps.len() / 2], gaps[gaps.len() * 9 / 10], gaps[gaps.len() - 1]);
    }
    let filled = kept.values().filter(|g| g.is_some()).count();
    println!(
        "{filled} carrés habités sur {} (côté {} m), {spent:.1?} de semis ; {diets:?}",
        kept.len(),
        SIDE_MM / 1_000
    );
}

/// Un vrai groupe, sur le vrai sol autour d'un lieu de naissance : approché à pied, chassé au galop,
/// puis laissé tranquille `calm` secondes. Rend ce qu'il ne doit jamais faire.
fn chased(seed: u64, site: usize, calm: f32) -> String {
    let (ground, fauna) = world(seed);
    let sowing = Sowing::new(fauna);
    let (key, near) = ground.map().birthplaces()[site];
    let Some(species) = sowing.peaceful(province_at(near)) else {
        println!("{seed} {key} : aucune espèce paisible dans la province");
        return String::new();
    };
    let Some(group) = sowing.nearest(ground, species, near, 12) else {
        return format!("{key} : aucun groupe à 1 500 m");
    };
    let load = Load {
        only: Some(species),
        wake_mm: 300_000,
        sleep_mm: 400_000,
        ..Load::default()
    };
    let mut herds = Herds::new(fauna, 0, Temper::Brisk, load);
    herds.embody(species, BUILD);
    let player = [Player {
        at: group.at,
        ..Player::default()
    }];
    for square in herds.lacking(&player) {
        herds.lay(square, (square == group.id).then(|| group.clone()));
    }
    let land = Laid {
        ground,
        kept: BTreeMap::new(),
    };
    let at = Vec2 {
        x: group.at.x + 50_000,
        ..group.at
    };
    let mut s = Stage::new(herds, land, at);
    let (mut watched, mut fled) = (0, 0);
    for k in 0..55 {
        let to = s.middle();
        let (speed, noise) = if k < 30 { (1.4, WALK) } else { (6.0, RUN) };
        s.play(1.0, Some((to, speed)), noise);
        watched += u32::from(k < 30 && s.count(Posture::Flee) == 0);
        fled += u32::from(s.count(Posture::Flee) > 0);
    }
    let [x, z] = s.middle();
    s.play(30.0, Some(([x + 250.0, z], 6.0)), WALK);
    let (mut still, mut spun, mut unmoved) = (0, 0.0_f32, 0);
    let mut marks: BTreeMap<u32, Vec2> = BTreeMap::new();
    for _ in 0..(calm / 60.0) as u32 {
        s.bodies.values_mut().for_each(|b| b.turned = 0.0);
        s.play(60.0, None, STILL);
        for (id, body) in &s.bodies {
            let was = marks.insert(*id, body.at);
            unmoved += u32::from(was.is_some_and(|was| metres(was, body.at) < 0.3));
            spun = spun.max(body.turned);
            still += 1;
        }
    }
    let slid = s.bodies.values().map(|b| b.slid).fold(0.0, f32::max);
    println!(
        "{seed} {key} : {} bêtes, {watched} s sans fuir à pied, fuite {fled} s, eau {:.2} m, glisse {slid:.1} s, large {:.0} m, corps {:.2} m, broute {}, {unmoved}/{still} minutes sans bouger, {spun:.0} rad/min",
        s.bodies.len(), s.deepest(), s.width(), s.closest, s.count(Posture::Graze)
    );
    let mut faults = String::new();
    for (bad, what) in [
        (watched < 20, "fuit un marcheur"),
        (fled < 3, "ne fuit pas un galop"),
        (s.deepest() >= 0.75 * BUILD.leg, "nage"),
        (slid > 2.0, "glisse"),
        (s.count(Posture::Flee) > 0, "fuit encore"),
        (s.width() > 60.0, "dispersé"),
        (unmoved * 10 > still, "bloqué"),
        (spun > 40.0, "tremble"),
    ] {
        if bad {
            faults += &format!("{key} (graine {seed}) : {what}. ");
        }
    }
    faults
}

#[test]
#[cfg_attr(debug_assertions, ignore = "trop long en debug : cargo test --release")]
fn a_real_herd_flees_and_settles() {
    let faults: String = [0, 1].map(|site| chased(1, site, 120.0)).concat();
    assert!(faults.is_empty(), "{faults}");
}

/// `cargo test --release -p core_sim --test herds everywhere -- --ignored --nocapture`.
#[test]
#[ignore = "deux planètes, vingt lieux, dix minutes simulées chacun"]
fn everywhere_ten_minutes() {
    let runs = (1..=2).flat_map(|seed| (0..10).map(move |site| chased(seed, site, 600.0)));
    let faults: String = runs.collect();
    assert!(faults.is_empty(), "{faults}");
}

/// `cargo test --release -p core_sim --test herds cost -- --ignored --nocapture`.
#[test]
#[ignore = "une mesure, en --release"]
fn cost_of_a_step() {
    for (name, noise, goal) in [("au calme", STILL, None), ("en fuite", RUN, Some(6.0))] {
        let mut s = scene(Temperament::Fearful, 0, 8, meadow, [45.0, 0.0]);
        // Deux autres groupes de huit, dans les carrés voisins de celui de la scène.
        let id = s.herds.lacking(&[]).len() as u32 + squares_around(STAGE, 0)[0].1;
        for (k, [x, z]) in [[30.0, 25.0], [30.0, -25.0]].into_iter().enumerate() {
            let places: Vec<Vec2> = (0..8)
                .map(|n| place([x + 4.0 * (n % 3) as f32, z + 4.0 * (n / 3) as f32]))
                .collect();
            let group = Group {
                id: id + 1 + k as u32,
                species: 0,
                seed: 5 + k as u64,
                at: places[0],
                places,
            };
            s.herds.lay(group.id, Some(group));
        }
        s.tick();
        assert_eq!(s.beasts.len(), 24);
        let (mut spent, mut worst, mut steps) = (0.0, 0.0_f64, 0);
        for _ in 0..600 {
            let middle = s.middle();
            s.play(DT, goal.map(|speed| (middle, speed)), noise);
            let start = std::time::Instant::now();
            // Le même pas, sans les corps d'essai.
            s.herds.step(DT, &[s.player], &mut s.land);
            let micros = start.elapsed().as_secs_f64() * 1e6;
            (spent, worst, steps) = (spent + micros, worst.max(micros), steps + 1);
        }
        println!(
            "{name} : {:.0} µs par pas, {worst:.0} au pire",
            spent / f64::from(steps)
        );
    }
}

/// Le vrai sol sans aucune mémoire : ce que le pont ne doit pas brancher.
struct Raw {
    ground: &'static Ground<WorldMap>,
    reads: u32,
}

impl Terrain for Raw {
    fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        self.reads += 1;
        self.ground.height_mm(x, y)
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        -self.height_mm(x, y)
    }
}

/// Le choix de fuite sur le vrai sol : lectures par pas, et leur prix avec `Ground::height_mm`.
/// `cargo test --release -p core_sim --test herds flight -- --ignored --nocapture`.
#[test]
#[ignore = "une mesure, en --release"]
fn cost_of_a_flight_on_the_real_ground() {
    let (ground, fauna) = world(1);
    let sowing = Sowing::new(fauna);
    let near = ground.map().birthplaces()[0].1;
    let species = sowing.peaceful(province_at(near)).expect("a peaceful one");
    let group = sowing.nearest(ground, species, near, 12).expect("a group");
    let mut herds = Herds::new(fauna, 0, Temper::Brisk, Load::default());
    herds.embody(species, BUILD);
    herds.lay(group.id, Some(group.clone()));
    let (count, at) = (group.places.len(), group.at);
    let mut s = Stage::new(herds, Raw { ground, reads: 0 }, at);
    s.player.at.x += 12_000;
    s.player.noise_mm = RUN;
    let (mut reads, mut most, mut spent, mut worst) = (0, 0, 0.0, 0.0_f64);
    const STEPS: u32 = 90;
    for _ in 0..STEPS {
        s.tick();
        for (id, body) in &s.bodies {
            s.herds.moved(*id, body.at, body.heading, body.speed);
        }
        s.land.reads = 0;
        let start = std::time::Instant::now();
        s.herds.step(DT, &[s.player], &mut s.land);
        let ms = start.elapsed().as_secs_f64() * 1e3;
        (spent, worst) = (spent + ms, worst.max(ms));
        (reads, most) = (reads + s.land.reads, most.max(s.land.reads));
    }
    println!(
        "{count} bêtes en fuite, sol brut : {} lectures par pas, {most} au pire ; {:.2} ms par pas, {worst:.1} au pire ; {:.1} µs la lecture",
        reads / STEPS,
        spent / f64::from(STEPS),
        spent * 1e3 / f64::from(reads.max(1)),
    );
}
