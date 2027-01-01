//! Les troupeaux : semis stable et bien placé sur de vraies planètes, conduite devant le joueur,
//! sur un sol qui borne les corps par la règle de pente (`slope`).

use core_sim::fauna::{births, gap_at, province_at, provinces, Diet, Fauna, Temperament};
use core_sim::herds::{
    apart, squares_around, Beast, Build, Group, Herds, Load, Player, Posture, Sowing, Terrain,
    HERDS_VERSION, SIDE_MM,
};
use core_sim::planet::height::Ground;
use core_sim::planet::{cell_at, Biome, Water, WorldMap, WIDTH_MM};
use core_sim::shore::{Gait, Temper};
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
    mass_g: 20_000,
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

    fn depth_over(&mut self, _: i64, _: i64, height_mm: i32) -> i32 {
        -height_mm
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
    /// Le rang d'une bête qui ne bouge pas, quoi qu'on lui dise.
    rooted: Option<u32>,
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
                day: 4,
                ..Player::default()
            },
            bodies: BTreeMap::new(),
            beasts: Vec::new(),
            closest: f32::MAX,
            time: 0.0,
            wall: None,
            rooted: None,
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
            if self.rooted != Some(beast.id % 8) {
                body.follow(beast, &self.build, &mut self.land, self.wall);
            }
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
        instead: vec![],
        sheltered: false,
        stays: false,
    };
    for square in herds.lacking(&[Player {
        at: STAGE,
        day: 4,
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
fn a_head_raised_at_random_is_not_a_head_raised_at_us() {
    // Loin de tout : des têtes se lèvent, aucune pour nous.
    let mut s = scene(Temperament::Fearful, 0, 6, meadow, [70.0, 0.0]);
    let mut raised = 0;
    for _ in 0..(60.0 / DT) as u32 {
        s.tick();
        assert!(s.beasts.iter().all(|b| !b.wary));
        raised += s.beasts.iter().filter(|b| b.gaze.is_some()).count();
    }
    assert!(raised > 0);
    // Nous approchons : toutes nous regardent, nous et rien d'autre.
    let mut wary = 0;
    for _ in 0..(80.0 / DT) as u32 {
        let to = s.middle();
        s.play(DT * 1.5, Some((to, 1.4)), WALK);
        for beast in s.beasts.iter().filter(|b| b.wary) {
            let gaze = beast.gaze.expect("elle regarde quelque chose");
            assert!(metres(gaze, s.player.at) < 1.0, "{gaze:?}");
        }
        wary = wary.max(s.beasts.iter().filter(|b| b.wary).count());
    }
    assert_eq!(wary, 6);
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

/// Un pré plat, et une vasque allongée (11 m sur 5,2) derrière le groupe, en travers de sa fuite.
struct Pool {
    wet: bool,
}

impl Pool {
    const DEEP_MM: i32 = 600;

    fn holds(at: Vec2) -> bool {
        let by = apart(place([-14.0, 0.0]), at);
        let part = |v: i32, half: f32| (v as f32 / 1_000.0 / half).powi(2);
        part(by.x, 2.6) + part(by.y, 5.5) <= 1.0
    }
}

impl Terrain for Pool {
    fn height_mm(&mut self, _: i64, _: i64) -> i32 {
        3_000
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        let at = Vec2 {
            x: x as i32,
            y: y as i32,
        };
        if self.wet && Self::holds(at) {
            Self::DEEP_MM
        } else {
            -3_000
        }
    }
}

/// Aucune bête n'entre dans une vasque où elle perdrait pied, même en fuite. À sec, le même groupe
/// passe par là.
#[test]
fn a_pool_turns_a_herd_aside() {
    let crossed = [true, false].map(|wet| {
        let field = scene(Temperament::Fearful, 0, 6, |_, _| 3.0, [40.0, 0.0]);
        let mut s = Stage::new(field.herds, Pool { wet }, place([40.0, 0.0]));
        s.play(3.0, None, STILL);
        let mut inside = 0;
        for _ in 0..250 {
            let to = s.middle();
            s.play(0.1, Some((to, 5.0)), RUN);
            inside += s.bodies.values().filter(|b| Pool::holds(b.at)).count();
        }
        inside
    });
    println!("dans la vasque : {} fois, à sec {}", crossed[0], crossed[1]);
    assert!(crossed[0] == 0 && crossed[1] > 0, "{crossed:?}");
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

/// Règle 11 de la spec 026 : une chasseuse entre dans l'eau où le joueur a pied et le frappe, l'eau
/// profonde juste derrière lui. Trop courte sur pattes pour l'y suivre, elle ne l'attaque pas.
#[test]
fn a_hunter_wades_to_who_stands_in_the_water() {
    // Le bord est à 10 m ; quatre centimètres de fond de plus par mètre.
    let shore = |x: f32, _: f32| (0.04 * (10.0 - x)).clamp(-3.0, 2.0);
    for (leg, comes) in [(1.1, true), (0.6, false)] {
        let mut s = scene(Temperament::Hunting, 1, 1, shore, [23.0, 0.0]);
        s.build = Build { leg, ..BUILD };
        s.herds.embody(0, s.build);
        (s.player.radius_mm, s.player.water_mm) = (500, 520);
        let (mut pressed, mut hits) = (0, 0);
        for _ in 0..(12.0 / DT) as u32 {
            s.tick();
            pressed += s.count(Posture::Threaten) + s.count(Posture::Hunt);
            hits += s.beasts.iter().filter(|b| b.strikes).count();
        }
        println!("patte {leg} m : {hits} coups, {:.2} m d'eau", s.deepest());
        assert_eq!((pressed > 0, hits > 0), (comes, comes), "patte {leg}");
        // Plus loin que 0,35 patte, sans perdre pied.
        assert!(!comes || (0.39..0.55).contains(&s.deepest()), "{leg}");
    }
}

/// La limite d'une courte sur pattes, au millimètre : la même pour elle et pour notre morsure
/// (`Herds::can_reach`). Une plus forte ne s'arrête à aucune eau.
#[test]
fn a_short_legged_one_gives_up_where_she_would_lose_her_footing() {
    for (gap, water_mm, comes) in [(1, 300, true), (1, 301, false), (2, 301, true)] {
        let mut s = scene(Temperament::Hunting, gap, 1, meadow, [10.0, 0.0]);
        s.player.water_mm = water_mm;
        let mut pressed = 0;
        for _ in 0..(4.0 / DT) as u32 {
            s.tick();
            pressed += s.count(Posture::Threaten) + s.count(Posture::Hunt);
        }
        assert_eq!(pressed > 0, comes, "{gap} {water_mm}");
        assert_eq!(s.herds.can_reach(0, &s.player), comes, "{gap} {water_mm}");
    }
}

/// Lancée, une chasseuse ne renonce qu'après une demi-seconde d'eau de suite : ni une image, ni dix vagues
/// n'arrêtent sa chasse. Dans l'eau, son coup ne part pas.
#[test]
fn a_single_wave_stops_no_hunt() {
    // Images dans l'eau, puis au sec ; combien de fois ; chasse-t-elle encore ?
    for (wet, dry, times, goes_on) in [(1, 1, 1, true), (12, 1, 4, true), (18, 0, 1, false)] {
        let mut s = scene(Temperament::Hunting, 1, 1, meadow, [30.0, 0.0]);
        while s.count(Posture::Hunt) == 0 {
            s.tick();
            assert!(s.time < 4.0, "elle ne part pas");
        }
        for _ in 0..times {
            for (frames, in_water) in [(wet, true), (dry, false)] {
                s.player.in_water = in_water;
                for _ in 0..frames {
                    // Il reste hors de portée.
                    let at = s.bodies.values().next().expect("elle vit").at;
                    s.player.at.x = at.x + 15_000;
                    s.tick();
                }
            }
        }
        assert_eq!(s.count(Posture::Hunt) > 0, goes_on, "{wet} {dry} {times}");
    }
    let mut s = scene(Temperament::Hunting, 1, 1, meadow, [12.0, 0.0]);
    while s.nearest() > 2.5 {
        s.tick();
        assert!(s.time < 8.0, "elle ne vient pas");
    }
    s.player.in_water = true;
    for _ in 0..30 {
        s.tick();
        assert!(!s.beasts[0].strikes, "un coup dans l'eau");
    }
    assert_eq!(s.count(Posture::Hunt), 0);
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
    assert!((11.0..16.0).contains(&s.nearest()), "{}", s.nearest());
}

/// La curiosité ne mène pas dans le rayon où nous l'effrayons : elle s'arrête avant, et s'écarte au
/// pas quand c'est nous qui avançons.
#[test]
fn a_curious_herd_never_walks_into_its_own_fright() {
    for (start, speed, still) in [(22.0, 1.4, 20.0_f32), (22.0, 0.9, 20.0), (60.0, 1.4, 0.0)] {
        for count in [3, 7] {
            let mut s = scene(Temperament::Sociable, 0, count, meadow, [start, 0.0]);
            s.play(still.max(1.0), None, STILL);
            let waited = s.nearest();
            let (mut least, mut fled, mut left) = (f32::MAX, 0, 0);
            for _ in 0..(60.0 / DT) as u32 {
                let to = s.middle();
                s.play(DT * 1.5, Some((to, speed)), WALK);
                least = least.min(s.nearest());
                fled += s.count(Posture::Flee);
                let pace = s.bodies.values().any(|b| b.speed > 0.5);
                left += u32::from(pace && s.count(Posture::Walk) * 2 > count);
            }
            println!("{start} m, {speed} m/s, {count} : attend à {waited:.1} m, au plus près {least:.1} m");
            assert_eq!(fled, 0, "au pas, elle ne détale pas");
            assert!(waited > 11.0 && least > 8.0, "{waited} {least}");
            assert!(left > 0, "elle s'écarte");
            let to = s.middle();
            s.play(4.0, Some((to, 7.0)), RUN);
            assert!(s.count(Posture::Flee) > 0, "à la course, si");
        }
    }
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

/// Attirée jusqu'au gîte, à 30 m de chez elle : elle menace, se lasse, rentre. À l'abri ou à l'eau.
/// Que le joueur ressorte sous son nez ou aille la retrouver, elle refait toute son annonce.
#[test]
fn a_siege_ends_and_never_pays_for_the_next_charge() {
    const DEN: [f32; 2] = [30.0, 0.0];
    for (count, water, patient) in [
        (1, false, true),
        (1, true, true),
        (3, false, true),
        (1, false, false),
    ] {
        let what = format!("{count} bêtes, eau {water}, patient {patient}");
        let mut s = scene(Temperament::Territorial, 1, count, meadow, [5.0, 0.0]);
        s.player.radius_mm = 500;
        let mut waited = 0.0;
        while s.count(Posture::Charge) == 0 {
            s.play(DT * 1.5, None, WALK);
            waited += DT;
            assert!(waited < 20.0, "{what} : elle ne charge pas");
        }
        // Il court au gîte ; elle le suit.
        while metres(s.player.at, place(DEN)) > 0.1 {
            s.play(DT * 1.5, Some((DEN, 7.0)), RUN);
        }
        let hide = |s: &mut Stage<_>, on: bool| {
            (s.player.sheltered, s.player.in_water) = (on && !water, on && water);
        };
        hide(&mut s, true);
        assert!(s.nearest() < 15.0, "{what} : elle l'a suivi");
        if water {
            // Lancée, elle lui laisse une demi-seconde d'eau.
            s.play(0.6, None, STILL);
        }
        let (mut threat, mut longest) = (0.0_f32, 0.0_f32);
        for _ in 0..(if patient { 60.0 / DT } else { 6.0 / DT }) as u32 {
            s.play(DT * 1.5, None, STILL);
            assert_eq!(s.count(Posture::Charge), 0, "{what} : on est à l'abri");
            let threatens = s.count(Posture::Threaten) > 0;
            threat = if threatens { threat + DT } else { 0.0 };
            longest = longest.max(threat);
        }
        println!(
            "{what} : menace {longest:.1} s, puis à {:.0} m du gîte",
            s.nearest()
        );
        if patient {
            assert!((10.0..12.5).contains(&longest), "{what} : {longest}");
            assert_eq!(s.count(Posture::Threaten), 0, "{what} : elle a renoncé");
            assert!(s.nearest() > 18.0, "{what} : rentrée, {}", s.nearest());
        } else {
            assert!(
                s.count(Posture::Threaten) > 0,
                "{what} : elle est encore là"
            );
        }
        // Il ressort, et va à elle.
        hide(&mut s, false);
        let (mut warned, mut charged): (BTreeMap<u32, f32>, bool) = (BTreeMap::new(), false);
        for _ in 0..(60.0 / DT) as u32 {
            let to = s.middle();
            s.play(DT * 1.5, Some((to, 1.4)), WALK);
            for beast in &s.beasts {
                let clock = warned.entry(beast.id).or_default();
                if beast.posture == Posture::Charge || beast.strikes {
                    assert!(*clock >= 1.5, "{what} : partie après {clock:.2} s");
                    charged = true;
                } else if beast.posture == Posture::Threaten {
                    *clock += DT;
                } else {
                    *clock = 0.0;
                }
            }
        }
        assert!(charged, "{what} : elle défend toujours son coin");
    }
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

/// Un groupe paisible à ces places (la première est son coin), le joueur au loin.
fn herd_at<F: Fn(f32, f32) -> f32>(places: &[[f32; 2]], build: Build, ground: F) -> Stage<Land<F>> {
    let mut s = scene(Temperament::Fearful, 0, 1, ground, [-110.0, 0.0]);
    let id = squares_around(STAGE, 0)[0].1;
    let group = Group {
        id,
        species: 0,
        seed: 77,
        at: STAGE,
        places: places.iter().map(|at| place(*at)).collect(),
        instead: vec![],
        sheltered: false,
        stays: false,
    };
    s.herds.lay(id, Some(group));
    s.herds.embody(0, build);
    s.build = build;
    s
}

const FOUR: [[f32; 2]; 4] = [[0.0, 0.0], [1.6, -1.8], [-3.4, 0.3], [2.6, 2.5]];

/// Écart moyen de la dernière du groupe aux quatre premières.
fn astray<T: Terrain>(s: &Stage<T>, rank: usize) -> f32 {
    let at: Vec<Vec2> = s.bodies.values().map(|b| b.at).collect();
    (0..4).map(|k| metres(at[rank], at[k])).sum::<f32>() / 4.0
}

/// Des bêtes séparées des leurs par un talus trop raide, sans fin : elles essaient de les rejoindre,
/// renoncent, broutent où elles sont, et réessaient plus tard. Bouger n'est pas avancer.
#[test]
fn beasts_cut_off_by_a_bank_do_not_pace_up_and_down() {
    for (bank, lone) in [(5.0, 1), (9.0, 1), (7.0, 2)] {
        let ground = move |x: f32, _: f32| 3.0 + 3.0 * (x - bank).clamp(0.0, 2.0);
        let beyond = (0..lone).map(|k| [bank + 5.0, 3.0 * k as f32]);
        let places: Vec<[f32; 2]> = FOUR.into_iter().chain(beyond).collect();
        let mut s = herd_at(&places, BUILD, ground);
        s.tick();
        for rank in 4..places.len() {
            // Secondes à marcher sans se rapprocher des siennes, à brouter pas à pas, à regarder.
            let (mut vain, mut steps, mut looks, mut nearest) = (0, 0, 0, f32::MAX);
            let mut before = vec![astray(&s, rank)];
            for _ in 0..300 {
                let was = s.bodies.values().nth(rank).expect("elle vit").at;
                s.play(1.0, None, STILL);
                let at = s.bodies.values().nth(rank).expect("elle vit").at;
                let recent = before
                    .iter()
                    .rev()
                    .take(20)
                    .copied()
                    .fold(f32::MAX, f32::min);
                before.push(astray(&s, rank));
                let gains = before[before.len() - 1] < recent - 0.1;
                let (moved, posture) = (metres(was, at), s.beasts[rank].posture);
                vain += u32::from(moved > 0.3 && posture == Posture::Walk && !gains);
                steps += u32::from(moved > 0.1 && posture == Posture::Graze);
                looks += u32::from(posture == Posture::Watch);
                nearest = nearest.min(apart(place([bank + 2.0, 0.0]), at).x as f32 / 1e3);
            }
            println!("talus à {bank} m, bête {rank} : {vain} s sans gain, {steps} s de petits pas, {looks} s tête levée, à {nearest:.1} m du talus");
            assert!(nearest < 1.5, "elle essaie : {nearest}");
            assert!(vain < 170, "{vain} s à faire les cent pas");
            assert!(steps > 5 && looks > 5, "figée : {steps}, {looks}");
        }
    }
}

/// Une bête au large d'un lac, d'où aucune rive n'est à douze mètres, regagne la terre où est son
/// groupe ; seule de son groupe aussi. Une paroi en travers, que le sol ne montre pas et d'où aucune rive
/// n'est en vue, se longe : la plage est à trente mètres de côté.
#[test]
fn a_beast_far_from_any_shore_swims_home() {
    // Le pré s'arrête à 20 m ; plus loin, trois mètres d'eau.
    let lake = |x: f32, _: f32| (2.0 - 0.4 * (x - 20.0).max(0.0)).max(-3.0);
    for (places, rank) in [(&FOUR[..], 3), (&FOUR[..1], 0)] {
        for (out, wall, most) in [
            (45.0, None, 120),
            (80.0, None, 120),
            // Mesuré : 142 s en groupe, 192 s seule, qui essaie les deux côtés.
            (60.0, Some([45.0, 40.0]), 230),
        ] {
            let mut s = herd_at(places, BUILD, lake);
            s.wall = wall;
            // Assez près pour qu'une bête seule au large ne s'endorme pas.
            s.player.at = place([-40.0, 0.0]);
            s.play(1.0, None, STILL);
            let body = s.bodies.values_mut().nth(rank).expect("elle vit");
            (body.at, body.heading) = (place([out, 10.0]), PI / 2.0);
            let mut took = None;
            for second in 1..=240 {
                s.play(1.0, None, STILL);
                let at = s.bodies.values().nth(rank).expect("elle vit").at;
                let (x, y) = (i64::from(at.x), i64::from(at.y));
                if took.is_none() && s.land.depth_mm(x, y) < 0 {
                    took = Some(second);
                }
            }
            let many = places.len();
            println!("{many} bêtes, {out} m, paroi {wall:?} : à terre en {took:?} s");
            assert!(took.is_some_and(|s| s < most), "{out} {wall:?} {took:?}");
        }
    }
}

/// Un groupe dont la place même est sous l'eau, comme un creux au sec sous le niveau d'un lac voisin : nager
/// vers elle n'en sortirait pas. Chacune garde son cap et gagne la rive.
#[test]
fn a_herd_laid_under_water_leaves_it() {
    // Trois mètres d'eau sur douze mètres, puis une rive douce tout autour, au sec à vingt mètres.
    let hollow = |x: f32, z: f32| (0.4 * (x.hypot(z) - 20.0)).clamp(-3.0, 2.0);
    let mut s = herd_at(&[[0.0, 0.0], [4.0, 0.0], [0.0, 4.0]], BUILD, hollow);
    let ashore = (1..=120).find(|_| {
        s.play(1.0, None, STILL);
        let mut all = s.bodies.values().map(|b| b.at);
        all.all(|at| s.land.depth_mm(at.x.into(), at.y.into()) < 0)
    });
    println!("posées sous l'eau : toutes à terre en {ashore:?} s");
    assert!(s.bodies.len() == 3 && ashore.is_some());
}

/// Une voisine qui ne bouge pas tient la place d'une autre : celle-ci s'arrête à côté.
#[test]
fn a_neighbour_on_her_place_does_not_make_her_spin() {
    for from in [[10.0, 0.0], [0.0, 11.0], [3.0, -11.0]] {
        // La place de la troisième : à 3,11 m du coin, à 4,8 radians.
        let place_of_third = [3.11 * 4.8_f32.sin(), 3.11 * 4.8_f32.cos()];
        let mut s = herd_at(&[[0.0; 2], place_of_third, from], BUILD, |_, _| 3.0);
        s.rooted = Some(1);
        let mut most = 0.0_f32;
        for _ in 0..3 {
            s.bodies.values_mut().for_each(|b| b.turned = 0.0);
            s.play(30.0, None, STILL);
            most = s.bodies.values().map(|b| b.turned).fold(most, f32::max);
        }
        println!("place prise, depuis {from:?} : {most:.0} rad en 30 s au plus");
        assert!(most < 12.0, "elle tourne : {most} rad en 30 s");
    }
}

/// Une petite espèce : patte de 12 cm, un demi-mètre par seconde au pas.
const SMALL: Build = Build {
    leg: 0.12,
    sprint: 3.0,
    radius: 0.15,
    mass_g: 2_000,
};

/// Derrière un mur de 18 m que le sol ne montre pas, elle finit par rejoindre les siennes : par le
/// détour, ou parce que le groupe a changé de coin (l'essai ne distingue pas les deux).
#[test]
fn a_beast_behind_a_wall_still_joins_the_herd() {
    for build in [BUILD, SMALL] {
        let places: Vec<[f32; 2]> = FOUR.into_iter().chain([[12.0, 0.0]]).collect();
        let mut s = herd_at(&places, build, |_, _| 3.0);
        s.wall = Some([5.0, 9.0]);
        let joined = (0..240).find(|_| {
            s.play(1.0, None, STILL);
            astray(&s, 4) < 5.0
        });
        println!("mur, patte de {} m : arrivée {joined:?} s", build.leg);
        assert!(joined.is_some(), "patte de {} m", build.leg);
    }
}

/// Un mur entre le gîte et leur coin : lassées du siège, elles rentrent quand même toutes.
#[test]
fn a_wall_does_not_keep_the_besiegers_from_home() {
    let mut s = scene(Temperament::Territorial, 1, 3, meadow, [5.0, 0.0]);
    s.player.radius_mm = 500;
    let mut waited = 0.0;
    while s.count(Posture::Charge) == 0 {
        s.play(DT * 1.5, None, WALK);
        waited += DT;
        assert!(waited < 20.0, "elle ne charge pas");
    }
    while metres(s.player.at, place([30.0, 0.0])) > 0.1 {
        s.play(DT * 1.5, Some(([30.0, 0.0], 7.0)), RUN);
    }
    s.player.sheltered = true;
    s.wall = Some([10.0, 8.0]);
    let out = |s: &Stage<_>| (s.bodies.values().map(|b| metres(b.at, STAGE))).fold(0.0, f32::max);
    s.play(10.0, None, STILL);
    assert!(out(&s) > 20.0, "elles l'ont suivi");
    s.play(110.0, None, STILL);
    println!("siège, mur : la plus loin à {:.0} m de chez elles", out(&s));
    assert!(out(&s) < 9.0, "{}", out(&s));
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
        instead: vec![],
        sheltered: false,
        stays: false,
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
            instead: vec![],
            sheltered: false,
            stays: false,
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
            day: 4,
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
                instead: vec![],
                sheltered: false,
                stays: false,
            };
            herds.lay(*square, Some(group));
        }
        let beasts = herds.step(DT, &[player], &mut Land(meadow)).to_vec();
        assert_eq!(beasts.len(), most);
        let far = beasts.iter().map(|b| metres(b.at, STAGE));
        assert!(far.fold(0.0, f32::max) < 85.0, "les plus proches d'abord");
    }
}

/// Règle 23 : le jour change sous les yeux du joueur, puis il s'éloigne et revient.
#[test]
fn the_fourth_day_changes_nothing_in_sight() {
    let mut fauna = fauna_of(Temperament::Hunting, 2);
    fauna.species[0].paced = false;
    let mild = fauna.species.iter().find(|s| s.start == 0);
    let mild = mild.expect("an even one").number;
    let mut s = scene(Temperament::Fearful, 0, 1, meadow, [120.0, 0.0]);
    s.player.day = 1;
    s.herds = Herds::new(&fauna, 0, Temper::Brisk, Load::default());
    let id = squares_around(STAGE, 0)[0].1;
    let group = |species, count: usize| Group {
        id,
        species,
        seed: 77,
        at: STAGE,
        places: (0..count).map(|k| place([k as f32 * 4.0, 0.0])).collect(),
        instead: vec![],
        sheltered: false,
        stays: false,
    };
    let strong = Group {
        instead: vec![group(mild, 5)],
        sheltered: true,
        ..group(0, 2)
    };
    s.herds.lay(id, Some(strong));
    assert_eq!(s.herds.wanted(&[s.player]), [mild]);
    s.herds.embody(mild, BUILD);
    s.herds.embody(0, BUILD);
    let mut seen = |x: f32, day: u32| {
        // Le pays est vieux : c'est le jour de la vie qui compte.
        s.herds.set_day(20);
        s.player.day = day;
        s.player.at = place([x, 0.0]);
        s.tick();
        let first = s.beasts.first().map(|b| b.species);
        (first, s.beasts.len(), s.herds.in_reach(&[s.player]))
    };
    let milds = (Some(mild), 5, vec![mild]);
    assert_eq!(seen(120.0, 1), milds);
    assert_eq!(seen(200.0, 2), (None, 0, vec![mild]));
    assert_eq!(seen(120.0, 3), milds, "il revient");
    assert_eq!(seen(120.0, 4), milds, "rien ne change en vue");
    assert_eq!(seen(165.0, 4), milds);
    assert_eq!(seen(200.0, 4), (None, 0, vec![0]));
    assert_eq!(seen(120.0, 4), (Some(0), 2, vec![0]), "la forte rentre");
}

#[test]
fn a_body_is_heard_by_its_gait() {
    let heard = |speed, crouching| Gait::at(speed, 1_500, 4_000, false).noise(crouching);
    let loud = [0, 1_500, 3_000, 6_000].map(|speed| heard(speed, false));
    assert_eq!(loud, [4_000, 8_000, 14_000, 25_000]);
    assert_eq!([1_500, 6_000].map(|v| heard(v, true)), [2_000, 25_000]);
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
        instead: vec![],
        sheltered: false,
        stays: false,
    };
    herds.embody(0, BUILD);
    herds.lay(group.id, Some(group));
    // Le joueur est à l'ouest : elles fuient vers l'est, par la couture.
    let mut player = Player {
        at: east(-25_000),
        noise_mm: RUN,
        day: 4,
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
        mass_g: 400_000,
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
                day: 4,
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
        print, 0x5621_19e4_5bda_94c0,
        "nouvelle empreinte : monter HERDS_VERSION"
    );
}

/// Faux dans la mer, même gelée, dans un lac ou sur une pente de 40° : on ne va pas plus loin tout droit.
fn walkable(ground: &Ground<WorldMap>, at: Vec2) -> bool {
    let height =
        |i: i64, j: i64| ground.height_mm(i64::from(at.x) + i * 750, i64::from(at.y) + j * 750);
    let east = f64::from(height(1, 0) - height(-1, 0)) / 1_500.0;
    let south = f64::from(height(0, 1) - height(0, -1)) / 1_500.0;
    let cell = cell_at(at);
    let sea = ground.map().waters()[cell] == Water::Sea;
    let lake = ground.map().lake_level_mm(cell);
    let drowned = lake.is_some_and(|level| height(0, 0) < level);
    !(sea || drowned || height(0, 0) < 500 || east.hypot(south) > 0.839)
}

/// Une naissance : son nom, sa place, la faune tirée pour elle.
type Home = (String, Vec2, Fauna);

/// Les premiers lieux de naissance, puis une à 200 m de la couture est-ouest et une à 50 m du bord
/// d'une province.
fn homes(seed: u64, sites: usize) -> Vec<Home> {
    let ground = &world(seed).0;
    let map = ground.map();
    let places = map.birthplaces().into_iter().zip(births(map)).take(sites);
    let mut homes: Vec<(String, Vec2, usize)> = places
        .map(|((key, near), (_, province))| (key.to_string(), ground.landing(near), province))
        .collect();
    for (name, columns, off) in [
        ("couture", 0..1, 200_000),
        ("bord de province", 1..8, 50_000),
    ] {
        // La place la plus au sec : une planète n'a pas toujours 2 km de terre pleine à cet endroit.
        let dry = |at: &Vec2| {
            let points = (0..81).filter(|k| {
                let [x, y] = [at.x + (k % 9 - 4) * 250_000, at.y + (k / 9 - 4) * 250_000];
                ground.height_mm(x.into(), y.into()) > 2_000
            });
            points.count()
        };
        let at = (4..60)
            .flat_map(|row| columns.clone().map(move |column| (column, row)))
            .map(|(column, row)| Vec2 {
                x: column * (WIDTH_MM / 8) + off,
                y: row * 500_000,
            })
            .filter(|at| ground.height_mm(at.x.into(), at.y.into()) > 2_000)
            .max_by_key(dry)
            .expect("some land");
        assert!(dry(&at) > 27, "{name} : trop de mer autour");
        homes.push((name.to_string(), at, province_at(at)));
    }
    let drawn = homes.into_iter().map(|(name, home, birth)| {
        let fauna = Fauna::draw(seed, &provinces(map), birth).expect("a birthplace");
        (name, home, fauna)
    });
    drawn.collect()
}

/// Une naissance, son semis et ses troupeaux, tout éveillé jusqu'à plus de 1 km.
struct Around {
    ground: &'static Ground<WorldMap>,
    home: Vec2,
    sowing: Sowing,
    herds: Herds,
    sown: BTreeMap<u32, Option<Group>>,
    /// Jour du joueur.
    day: u32,
}

impl Around {
    fn new(seed: u64, home: Vec2, fauna: &Fauna, rung: u32) -> Self {
        let load = Load {
            wake_mm: 500_000,
            sleep_mm: 500_000,
            beasts: 9_999,
            species: 99,
            ..Load::default()
        };
        let mut herds = Herds::new(fauna, rung, Temper::Brisk, load);
        (0..fauna.species.len()).for_each(|s| herds.embody(s as u32, BUILD));
        Self {
            ground: &world(seed).0,
            home,
            sowing: Sowing::new(fauna).around_birth(&world(seed).0, home),
            herds,
            sown: BTreeMap::new(),
            day: 1,
        }
    }

    /// Le joueur arrive : l'espèce et l'effectif éveillés dans chaque carré.
    fn awake(&mut self) -> BTreeMap<u32, (u32, usize)> {
        let players: Vec<Player> = (0..9)
            .map(|k| Player {
                at: Vec2 {
                    x: self.home.x + (k % 3 - 1) * 600_000,
                    y: self.home.y + (k / 3 - 1) * 600_000,
                },
                day: self.day,
                ..Player::default()
            })
            .collect();
        self.herds.arrive();
        for square in self.herds.lacking(&players) {
            let sow = || self.sowing.sow(self.ground, square);
            let group = self.sown.entry(square).or_insert_with(sow);
            self.herds.lay(square, group.clone());
        }
        let mut awake = BTreeMap::new();
        for beast in self.herds.step(0.0, &players, &mut Flat) {
            awake.entry(beast.group).or_insert((beast.species, 0)).1 += 1;
        }
        awake
    }

    /// Il s'en va à 5 km : tout s'oublie.
    fn leave(&mut self) {
        let mut away = Player {
            at: self.home,
            day: self.day,
            ..Player::default()
        };
        away.at.x += 5_000_000;
        assert!(self.herds.step(DT, &[away], &mut Flat).is_empty());
    }

    /// Les groupes du semis à moins de 1 km.
    fn near(&self) -> Vec<&Group> {
        let near = |g: &&Group| g.places.iter().any(|at| metres(*at, self.home) < 1_000.0);
        self.sown.values().flatten().filter(near).collect()
    }
}

#[test]
fn three_quiet_days_around_home() {
    quiet_days(if cfg!(debug_assertions) { 0 } else { 2 });
}

#[test]
#[ignore = "deux planètes, vingt-quatre naissances"]
fn everywhere_three_quiet_days() {
    quiet_days(10);
}

/// Règle 23, avec la règle 19 : le carré d'une espèce interdite n'est jamais vide.
fn quiet_days(sites: usize) {
    let mut replaced = 0;
    // La part de la compagne forte entre 200 m et 1 km, en pour cent : semée, puis gardée.
    let mut parts = [vec![], vec![]];
    for (seed, (name, home, fauna)) in
        seeds().flat_map(|seed| homes(seed, sites).into_iter().map(move |home| (seed, home)))
    {
        // Au départ, puis après deux montées de cran : les écarts ont changé.
        for rung in [0, 2] {
            let mut around = Around::new(seed, home, &fauna, rung);
            let friend = around.sowing.strong(fauna.birth).expect("a companion");
            let gap = |s: u32| gap_at(fauna.seed, &fauna.species[s as usize], rung);
            assert!(fauna.species[friend as usize].paced && gap(friend) == 1);

            let first = around.awake();
            let near = around.near();
            let (mut changed, mut close, mut emptied) = (0, 0, 0);
            let mut strong = [0, 0];
            for group in &near {
                let Some((species, count)) = first.get(&group.id) else {
                    // Un sol trop étroit pour tout autre groupe ; rare, sinon la règle 19 casse.
                    assert!(
                        gap(group.species) > 0 && group.instead.iter().all(|g| gap(g.species) > 0)
                    );
                    emptied += 1;
                    continue;
                };
                let kept = *species == group.species;
                let far = group.places.iter().map(|at| metres(*at, home));
                let close_by = far.fold(f32::MAX, f32::min) < 200.0;
                close += usize::from(close_by);
                if *species == friend {
                    assert!(kept && !close_by, "{name} : la forte à la porte");
                    strong[1] += 1;
                } else {
                    assert!(gap(*species) <= 0, "{name} : une +{}", gap(*species));
                    assert!(kept || gap(group.species) > 0, "{name}");
                }
                strong[0] += usize::from(group.species == friend && !close_by);
                let kin = &fauna.species[*species as usize];
                assert!(kin.lives_in(fauna.birth) || kin.lives_in(province_at(group.at)));
                assert!(kin.diet == Diet::Hunter || *count >= 2, "{name}");
                changed += u32::from(!kept);
            }
            assert!(
                emptied * 25 <= near.len(),
                "{name} : {emptied} carrés vidés"
            );
            let beyond = near.len() - close;
            assert!(strong[1] <= (beyond / 6).max(1), "{name} : {strong:?}");
            assert_eq!(strong[1] == 0, strong[0] == 0, "{name} : {strong:?}");
            if rung == 0 {
                for (parts, count) in parts.iter_mut().zip(strong) {
                    parts.push(count as f32 * 100.0 / beyond as f32);
                }
            }
            println!(
                "{seed} {name}, cran {rung} : {} groupes, {changed} remplacés ; de 200 m à 1 km, {beyond}, dont {} de la compagne sur {} semés",
                near.len(), strong[1], strong[0]
            );
            replaced += changed;
            let sheltered: Vec<u32> = near.iter().map(|g| g.id).collect();
            let as_sown = |around: &Around, awake: &BTreeMap<u32, (u32, usize)>, skip: &[u32]| {
                (awake.iter().filter(|(square, _)| !skip.contains(square)))
                    .all(|(square, a)| around.sown[square].as_ref().map(|g| g.species) == Some(a.0))
            };
            assert!(as_sown(&around, &first, &sheltered), "au-delà de 1 km");

            // Il part et revient : au troisième jour, rien n'a changé ; au quatrième, tout est rendu.
            around.leave();
            around.day = 3;
            assert_eq!(around.awake(), first, "{name}");
            around.leave();
            around.day = 4;
            let fourth = around.awake();
            assert!(as_sown(&around, &fourth, &[]), "{name}");
        }
    }
    assert!(replaced > 0);
    for (name, mut parts) in ["semée", "gardée"].iter().zip(parts) {
        parts.sort_by(f32::total_cmp);
        let none = parts.iter().filter(|p| **p == 0.0).count();
        println!(
            "compagne {name} : {} naissances, médiane {:.1} %, pire {:.1} %, {none} à zéro",
            parts.len(),
            parts[parts.len() / 2],
            parts[parts.len() - 1]
        );
    }
}

/// Pour les captures : d'où voir trois espèces à la fois, dont une plus forte que nous, et où vivent
/// celles qui attaquent, autour de la naissance du ruban, le premier jour. Rien n'est déplacé : c'est
/// le semis. `cargo test --release -p core_sim --test herds where_to -- --ignored --nocapture`.
#[test]
#[ignore = "pour les captures"]
fn where_to_watch_the_strong_ones() {
    for seed in 1..=2 {
        let ground = &world(seed).0;
        let map = ground.map();
        let site = (births(map).into_iter())
            .position(|(key, _)| key == "meltwater_pool")
            .expect("the site");
        let (birth, near) = (births(map)[site].1, map.birthplaces()[site].1);
        let home = ground.landing(near);
        let fauna = Fauna::draw(seed, &provinces(map), birth).expect("a birthplace");
        let sowing = Sowing::new(&fauna).around_birth(ground, home);
        let gap = |g: &Group| gap_at(seed, &fauna.species[g.species as usize], 0);
        let groups: Vec<Group> = (squares_around(home, 6_000_000).into_iter())
            .filter_map(|(_, square)| sowing.sow(ground, square))
            .filter_map(|g| {
                if !g.sheltered || g.stays || gap(&g) <= 0 {
                    return Some(g);
                }
                g.instead.into_iter().find(|g| gap(g) <= 0)
            })
            .collect();
        let height = |at: Vec2| ground.height_mm(at.x.into(), at.y.into()) as f32 / 1_000.0;
        let told = |g: &Group, from: Vec2| {
            let s = &fauna.species[g.species as usize];
            let (gap, far) = (gap(g), metres(g.at, from));
            println!(
                "    n° {} {:?} {:?} écart {gap:+} ×{} à {far:.0} m, en {:?}",
                g.species,
                s.diet,
                s.temperament,
                g.places.len(),
                g.at
            );
        };
        // Rien du sol ne cache le groupe à un œil de 2 m.
        let clear = |from: Vec2, to: Vec2| {
            let (low, high) = (height(from) + 2.0, height(to) + 0.5);
            let by = apart(from, to);
            (1..20).all(|k| {
                let at = Vec2 {
                    x: from.x + by.x / 20 * k,
                    y: from.y + by.y / 20 * k,
                };
                height(at) < low + (high - low) * k as f32 / 20.0
            })
        };
        // Trois groupes éveillés à la fois (130 m), dans un champ de 90°.
        let mut found: Vec<(f32, Vec2, Vec<&Group>)> = Vec::new();
        for strong in groups.iter().filter(|g| gap(g) > 0) {
            let around: Vec<&Group> = (groups.iter())
                .filter(|g| metres(g.at, strong.at) < 260.0)
                .collect();
            for k in 0..900 {
                let at = Vec2 {
                    x: strong.at.x + (k % 30 - 15) * 8_000,
                    y: strong.at.y + (k / 30 - 15) * 8_000,
                };
                let turn = |g: &Group| {
                    let way = |g: &Group| {
                        let by = apart(at, g.at);
                        (by.x as f32).atan2(by.y as f32)
                    };
                    (way(g) - way(strong) + PI).rem_euclid(TAU) - PI
                };
                let far = |g: &Group| metres(g.at, at);
                let mut others = around.clone();
                others.retain(|g| (20.0..130.0).contains(&far(g)));
                others.sort_by(|a, b| far(a).total_cmp(&far(b)));
                let mut seen: Vec<&Group> = vec![strong];
                for group in others {
                    let fits = |s: &&Group| {
                        s.species != group.species && (turn(s) - turn(group)).abs() < 1.5
                    };
                    if seen.len() < 3 && seen.iter().all(fits) {
                        seen.push(group);
                    }
                }
                if seen.len() == 3 && (20.0..130.0).contains(&far(strong)) {
                    let worst = seen.iter().map(|g| far(g)).fold(0.0, f32::max);
                    found.push((worst, at, seen));
                }
            }
        }
        found.sort_by(|a, b| a.0.total_cmp(&b.0));
        println!(
            "graine {seed}, naissance {home:?}, {} groupes",
            groups.len()
        );
        let mut kept: Vec<Vec2> = Vec::new();
        for (worst, at, seen) in &found {
            let new = kept.len() < 6 && kept.iter().all(|k| metres(*k, *at) > 150.0);
            if !new || height(*at) < 1.0 || !seen.iter().all(|g| clear(*at, g.at)) {
                continue;
            }
            kept.push(*at);
            let (x, y) = (at.x / 1_000, at.y / 1_000);
            let away = metres(*at, home);
            println!(
                "  trois à {worst:.0} m au plus, depuis {x},{y} ({away:.0} m de la naissance)"
            );
            seen.iter().for_each(|g| told(g, *at));
        }
        for temperament in [Temperament::Territorial, Temperament::Hunting] {
            let mut strong: Vec<&Group> = (groups.iter())
                .filter(|g| fauna.species[g.species as usize].temperament == temperament)
                .filter(|g| gap(g) >= 0)
                .collect();
            strong.sort_by_key(|g| apart(home, g.at).length());
            println!("  {temperament:?}, depuis la naissance");
            for group in strong.into_iter().take(8) {
                told(group, home);
                let rough = (0..16).map(|k| {
                    let way = Vec2 { x: 30_000, y: 0 }.rotated(k * 4_096);
                    let at = Vec2 {
                        x: group.at.x + way.x,
                        y: group.at.y + way.y,
                    };
                    (height(at) - height(group.at)).abs()
                });
                println!("      relief à 30 m : {:.1} m", rough.fold(0.0, f32::max));
            }
        }
    }
}

/// Règle 19 dans le premier kilomètre, le premier jour : ce que donnent les remplaçants, et ce que
/// donnerait un carré simplement vidé.
#[test]
#[ignore = "une mesure, en --release"]
fn density_in_the_first_kilometre() {
    let mut gaps = [vec![], vec![]];
    let mut slowest = std::time::Duration::ZERO;
    for (seed, (_, home, fauna)) in
        (1..=2).flat_map(|seed| homes(seed, 10).into_iter().map(move |home| (seed, home)))
    {
        let start = std::time::Instant::now();
        let mut around = Around::new(seed, home, &fauna, 0);
        slowest = slowest.max(start.elapsed());
        let awake = around.awake();
        let there = |emptied: bool| -> Vec<Vec2> {
            (around.sown.values().flatten())
                .filter(|g| (awake.get(&g.id)).is_some_and(|a| !emptied || a.0 == g.species))
                .map(|g| g.at)
                .collect()
        };
        let groups = [there(false), there(true)];
        for turn in 0..8 {
            let way = Vec2 { x: 1_000, y: 0 }.rotated(turn * 8_192);
            let line: Vec<Vec2> = (0..200)
                .map(|k| Vec2 {
                    x: home.x + way.x * k * 5,
                    y: home.y + way.y * k * 5,
                })
                .take_while(|at| walkable(around.ground, *at))
                .collect();
            if line.len() < 60 {
                continue;
            }
            for (groups, gaps) in groups.iter().zip(&mut gaps) {
                let (mut since, mut worst) = (0.0, 0.0_f32);
                for at in &line {
                    let seen = groups.iter().any(|g| metres(*g, *at) < 90.0);
                    since = if seen { 0.0 } else { since + 2.0 };
                    worst = worst.max(since);
                }
                gaps.push(worst);
            }
        }
    }
    println!("`around_birth` : {slowest:.1?} au pire");
    for (name, gaps) in ["remplacés", "vidés"].iter().zip(&mut gaps) {
        gaps.sort_by(f32::total_cmp);
        let over = gaps.iter().filter(|g| **g > 60.0).count();
        println!("{name} : {} marches, pire trou médian {:.0} s, 90 % sous {:.0}, pire {:.0}, au-delà de 60 s : {over}",
            gaps.len(), gaps[gaps.len() / 2], gaps[gaps.len() * 9 / 10], gaps[gaps.len() - 1]);
    }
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
                    if !walkable(ground, at) {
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
        day: 4,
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
                instead: vec![],
                sheltered: false,
                stays: false,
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

    fn depth_over(&mut self, _: i64, _: i64, height_mm: i32) -> i32 {
        -height_mm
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
