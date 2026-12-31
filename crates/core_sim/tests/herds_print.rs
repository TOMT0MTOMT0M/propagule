//! L'empreinte des troupeaux : tout ce que rend `Herds::step` sur des scènes fixes, au bit près.
//! Une optimisation ne la change pas ; une règle ou un réglage changé exprès la change.
//!
//! Elle vaut pour Windows x86-64 seulement : `sin`, `cos`, `hypot` et `exp` viennent de la
//! bibliothèque du système. Pour la refiger après un changement voulu : relire d'abord pourquoi elle
//! bouge, lancer `cargo test -p core_sim --test herds_print`, puis recopier dans `FROZEN` et
//! `FROZEN_WORLD` les lignes que l'échec affiche, dans le même commit que la règle.
#![cfg(all(target_os = "windows", target_arch = "x86_64"))]

use core_sim::fauna::{births, province_at, provinces, Diet, Fauna, Province, Temperament};
use core_sim::herds::{
    apart, squares_around, Beast, Bodies, Body, Build, Group, Herds, Load, Player, Posture, Sowing,
    Terrain, PLAYER,
};
use core_sim::hunt::{Bite, Carcass, Outcome};
use core_sim::planet::height::Ground;
use core_sim::planet::{WorldMap, WIDTH_MM};
use core_sim::shore::Temper;
use core_sim::{Rng, Vec2};
use std::collections::{BTreeMap, BTreeSet};
use std::f32::consts::{PI, TAU};
use std::fmt::Write;

/// Une ligne par scène, dans l'ordre du test.
const FROZEN: [(&str, u64); 7] = [
    ("crowd", 0xcc82c053708046a2),
    ("relief", 0xc49839f73c94c856),
    ("pool", 0xf5a9656a39c17181),
    ("hunters", 0x539ad8522d74c7e4),
    ("wardens", 0xb51369a793ee4d40),
    ("bitten", 0xcb55b4bd02266289),
    ("seam", 0xc7a8b219cd1e594a),
];
const FROZEN_WORLD: [(&str, u64); 1] = [("world", 0x8fd5d3c355cf63c6)];

const RATE: u32 = 30;
const DT: f32 = 1.0 / RATE as f32;
const STILL: i32 = 4_000;
const WALK: i32 = 8_000;
const RUN: i32 = 25_000;
const BUILD: Build = Build {
    leg: 0.6,
    sprint: 8.0,
    radius: 0.7,
    mass_g: 20_000,
};
const STAGE: Vec2 = Vec2 {
    x: 20_000_000,
    y: 16_000_000,
};
const SEAM: Vec2 = Vec2 { x: 0, ..STAGE };
/// Au-delà, une patte de `BUILD` refuse l'eau (m) et la pente (35°).
const WADE: f32 = 0.21;
const STEEP: f32 = 0.7;

// ---------------------------------------------------------------- l'empreinte

struct Print(u64);

impl Print {
    fn add(&mut self, value: u64) {
        self.0 = Rng::new(self.0 ^ value).next_u64();
    }

    fn place(&mut self, at: Vec2) {
        self.add((u64::from(at.x as u32) << 32) | u64::from(at.y as u32));
    }

    /// Sans `..` : un champ ajouté à [`Beast`] ne compile plus tant qu'il n'est pas ici.
    fn beast(&mut self, beast: &Beast) {
        let Beast {
            id,
            group,
            species,
            seed,
            at,
            heading,
            pace,
            posture,
            strikes,
            gaze,
            wary,
            comes,
            wounded,
        } = *beast;
        for value in [id, group, species, heading.to_bits(), pace.to_bits()] {
            self.add(value.into());
        }
        self.add(seed);
        self.place(at);
        self.add(posture as u64);
        for flag in [strikes, gaze.is_some(), wary, comes, wounded] {
            self.add(flag.into());
        }
        if let Some(gaze) = gaze {
            self.place(gaze);
        }
    }

    fn bite(&mut self, bite: &Bite) {
        let Bite { by, on, outcome } = *bite;
        self.add(by.into());
        self.add(on.map_or(u64::MAX, u64::from));
        self.add(outcome as u64);
    }

    fn carcass(&mut self, carcass: &Carcass) {
        let Carcass {
            id,
            species,
            seed,
            at,
            heading_mrad,
            side,
            grams,
            day,
            by,
        } = *carcass;
        for value in [id, species, heading_mrad as u32, day, by] {
            self.add(value.into());
        }
        self.add(seed);
        self.place(at);
        self.add(side as u64);
        self.add(grams);
    }
}

// ---------------------------------------------------------------- les sols

type Field = fn(f32, f32) -> f32;

/// Hauteur et eau en mètres à (x, z) mètres d'`origin` ; sans `depth`, la mer est au niveau 0.
struct Land {
    origin: Vec2,
    height: Field,
    depth: Option<Field>,
    /// Fois où l'on a lu une eau trop profonde.
    wet: u32,
}

impl Land {
    fn new(origin: Vec2, height: Field, depth: Option<Field>) -> Self {
        Self {
            origin,
            height,
            depth,
            wet: 0,
        }
    }

    fn read(&self, field: Field, x: i64, y: i64) -> i32 {
        let at = Vec2 {
            x: x as i32,
            y: y as i32,
        };
        let [x, z] = offset(self.origin, at);
        (field(x, z) * 1_000.0).round() as i32
    }

    /// Ce sol ne porte pas la bête : trop raide, ou trop d'eau.
    fn is_bad(&mut self, at: Vec2) -> bool {
        let mut height = |by: [f32; 2]| {
            let at = shifted(at, by);
            self.height_mm(at.x.into(), at.y.into()) as f32 / 1_000.0
        };
        let east = (height([0.6, 0.0]) - height([-0.6, 0.0])) / 1.2;
        let south = (height([0.0, 0.6]) - height([0.0, -0.6])) / 1.2;
        let depth = self.depth_mm(at.x.into(), at.y.into()) as f32 / 1_000.0;
        east.hypot(south) > STEEP || depth > WADE
    }
}

impl Terrain for Land {
    fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        self.read(self.height, x, y)
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        let height = self.height_mm(x, y);
        self.depth_over(x, y, height)
    }

    /// Se fie à la hauteur reçue : celle d'une autre place changerait l'empreinte.
    fn depth_over(&mut self, x: i64, y: i64, height_mm: i32) -> i32 {
        let depth = match self.depth {
            Some(depth) => self.read(depth, x, y),
            None => -height_mm,
        };
        self.wet += u32::from(depth as f32 / 1_000.0 > WADE);
        depth
    }
}

/// Le vrai sol, lu comme le pont le lit : des hauteurs au pas de 0,75 m, droites entre elles.
struct Laid {
    ground: Ground<WorldMap>,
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

fn meadow(x: f32, z: f32) -> f32 {
    5.0 + 0.6 * (x / 9.0).sin() + 0.5 * (z / 7.0).cos()
}

/// Des rides nord-sud : versants trop raides, creux noyés par endroits.
fn ridges(x: f32, z: f32) -> f32 {
    1.5 + 3.0 * (x / 4.0).sin() + 2.0 * (z / 9.0).cos()
}

/// Un pré de part et d'autre du niveau de la mer, et sec : sa hauteur ne dit rien de l'eau.
fn hollow(x: f32, z: f32) -> f32 {
    meadow(x, z) - 5.5
}

/// Une vasque de 5,2 m sur 11 derrière le groupe, en travers de sa fuite ; ailleurs, à sec.
fn basin(x: f32, z: f32) -> f32 {
    let part = ((x + 14.0) / 2.6).powi(2) + (z / 5.5).powi(2);
    if part <= 1.0 {
        0.7 * (1.0 - part)
    } else {
        -0.05
    }
}

// ---------------------------------------------------------------- les corps

fn shifted(at: Vec2, by: [f32; 2]) -> Vec2 {
    let mm = by.map(|v| (v * 1_000.0).round() as i32);
    Vec2 {
        x: (at.x + mm[0]).rem_euclid(WIDTH_MM),
        y: at.y + mm[1],
    }
}

/// De `a` à `b`, en mètres.
fn offset(a: Vec2, b: Vec2) -> [f32; 2] {
    let by = apart(a, b);
    [by.x, by.y].map(|v| v as f32 / 1_000.0)
}

fn metres(a: Vec2, b: Vec2) -> f32 {
    let [x, z] = offset(a, b);
    x.hypot(z)
}

/// Un corps d'essai : il tourne et accélère sans excès, et rien ne l'arrête.
struct Puppet {
    at: Vec2,
    heading: f32,
    speed: f32,
    down: bool,
}

impl Puppet {
    fn new(at: Vec2, heading: f32) -> Self {
        Self {
            at,
            heading,
            speed: 0.0,
            down: false,
        }
    }

    fn follow(&mut self, beast: &Beast) {
        if beast.posture == Posture::Down {
            *self = Self::new(beast.at, beast.heading);
            self.down = true;
            return;
        }
        let error = (beast.heading - self.heading + PI).rem_euclid(TAU) - PI;
        self.heading += error.clamp(-2.4 * DT, 2.4 * DT);
        let goal = beast.pace * BUILD.sprint * (1.15 - error.abs() / 1.7).clamp(0.12, 1.0);
        self.speed += (goal - self.speed).clamp(-10.0 * DT, 10.0 * DT);
        let way = [self.heading.sin(), self.heading.cos()];
        self.at = shifted(self.at, way.map(|v| v * self.speed * DT));
    }

    /// Ce qu'une morsure lit de lui.
    fn body(&self, id: u32, land: &mut impl Terrain) -> Body {
        let way = [self.heading.sin(), self.heading.cos()];
        Body {
            id,
            at: self.at,
            heading: self.heading,
            speed: self.speed,
            drift: [0.0; 2],
            will: way.map(|v| v * self.speed),
            front: 0.6,
            back: 0.5,
            girth: 0.25,
            radius: 0.6,
            feet: land.height_mm(self.at.x.into(), self.at.y.into()) as f32 / 1_000.0,
            lift: 0.0,
            tall: 0.8,
            mass: 20.0,
            leg: BUILD.leg,
            wall: [0.0; 2],
            aloft: false,
            fixed: self.down,
            housed: false,
        }
    }
}

// ---------------------------------------------------------------- la scène

struct Stage<T> {
    herds: Herds,
    land: T,
    origin: Vec2,
    players: Vec<Player>,
    bodies: BTreeMap<u32, Puppet>,
    beasts: Vec<Beast>,
    /// Les corps que lit la gueule du premier joueur, et son cap ; rien hors des scènes de morsure.
    rule: Option<(Bodies, f32)>,
    /// Personne ne bouge : seule la règle avance.
    pinned: bool,
    /// Les bêtes de rang plus petit ne bougent pas, quoi qu'on leur dise.
    rooted: u32,
    print: Print,
    /// Ce que la scène a montré : pas de bête par posture, coups portés, morsures par issue.
    postures: [u32; 8],
    strikes: u32,
    bites: [u32; 5],
    /// Les groupes qui ont fui, et les joueurs qu'on a pressés.
    fled: BTreeSet<u32>,
    pressed: BTreeSet<u32>,
}

/// Une scène jouée : son nom, son empreinte, et ce qu'elle devait montrer et n'a pas montré.
struct Played {
    name: &'static str,
    print: u64,
    missing: Vec<&'static str>,
}

fn player(at: Vec2, noise_mm: i32) -> Player {
    Player {
        at,
        radius_mm: 600,
        noise_mm,
        day: 4,
        ..Player::default()
    }
}

impl<T: Terrain> Stage<T> {
    /// Le joueur attend à cette place, en mètres depuis `origin`.
    fn new(herds: Herds, land: T, origin: Vec2, at: [f32; 2]) -> Self {
        Self {
            herds,
            land,
            origin,
            players: vec![player(shifted(origin, at), STILL)],
            bodies: BTreeMap::new(),
            beasts: Vec::new(),
            rule: None,
            pinned: false,
            rooted: 0,
            print: Print(0),
            postures: [0; 8],
            strikes: 0,
            bites: [0; 5],
            fled: BTreeSet::new(),
            pressed: BTreeSet::new(),
        }
    }

    fn tick(&mut self) {
        if let Some((rule, heading)) = &mut self.rule {
            let me = Puppet::new(self.players[0].at, *heading);
            let mut all = vec![me.body(PLAYER, &mut self.land)];
            for (id, puppet) in &self.bodies {
                all.push(puppet.body(*id, &mut self.land));
            }
            rule.part(DT, &all, &mut self.land);
            self.herds.see(rule);
        }
        for (id, puppet) in &self.bodies {
            (self.herds).moved(*id, puppet.at, puppet.heading, puppet.speed);
        }
        let told = self.herds.step(DT, &self.players, &mut self.land);
        self.beasts = told.to_vec();
        self.record();
        let told = &self.beasts;
        self.bodies.retain(|id, _| told.iter().any(|b| b.id == *id));
        for beast in told {
            let puppet = (self.bodies.entry(beast.id))
                .or_insert_with(|| Puppet::new(beast.at, beast.heading));
            if !self.pinned && beast.id % 8 >= self.rooted {
                puppet.follow(beast);
            }
        }
    }

    fn record(&mut self) {
        self.print.add(self.beasts.len() as u64);
        for beast in &self.beasts {
            self.print.beast(beast);
            self.postures[beast.posture as usize] += 1;
            self.strikes += u32::from(beast.strikes);
            match (beast.posture, beast.gaze) {
                (Posture::Flee, _) => {
                    self.fled.insert(beast.group);
                }
                (Posture::Threaten | Posture::Charge | Posture::Hunt, Some(gaze)) => {
                    let far = |p: &&Player| apart(p.at, gaze).length();
                    let whom = self.players.iter().min_by_key(far);
                    self.pressed.extend(whom.map(|p| p.id));
                }
                _ => {}
            }
        }
        for bite in self.herds.bites() {
            self.print.bite(&bite);
            self.bites[bite.outcome as usize] += 1;
        }
        for carcass in self.herds.hunt().carcasses() {
            self.print.carcass(carcass);
        }
    }

    fn play(&mut self, seconds: u32) {
        for _ in 0..seconds * RATE {
            self.tick();
        }
    }

    /// Le milieu des bêtes éveillées.
    fn middle(&self) -> Vec2 {
        let from = self.players[0].at;
        let n = self.bodies.len().max(1) as f32;
        let sum = self.bodies.values().fold([0.0; 2], |sum, puppet| {
            let by = offset(from, puppet.at);
            [sum[0] + by[0] / n, sum[1] + by[1] / n]
        });
        shifted(from, sum)
    }

    /// Ce joueur va vers le milieu des bêtes, à tant de m/s, et s'arrête à cinq mètres.
    fn approach(&mut self, seconds: u32, who: usize, speed: f32) {
        for _ in 0..seconds * RATE {
            let (from, to) = (self.players[who].at, self.middle());
            let far = metres(from, to);
            let part = (speed * DT).min(far - 5.0).max(0.0) / far.max(1.0);
            self.players[who].at = shifted(from, offset(from, to).map(|v| v * part));
            self.tick();
        }
    }

    /// Le joueur mord la première bête, à un mètre de son flanc gauche ; tout est figé une demi-seconde.
    /// `apart_from` : posée d'abord à tant de mètres du groupe, pour qu'aucune autre ne prenne le coup.
    fn bite(&mut self, apart_from: Option<f32>) {
        let middle = self.middle();
        let Some(prey) = self.bodies.values_mut().next() else {
            return;
        };
        prey.speed = 0.0;
        if let Some(far) = apart_from {
            prey.at = shifted(middle, [0.0, far]);
        }
        self.players[0].at = shifted(prey.at, [prey.heading.cos(), -prey.heading.sin()]);
        let [x, z] = offset(self.players[0].at, prey.at);
        self.rule = Some((Bodies::default(), x.atan2(z)));
        // Une gueule pas prête se verrait au compte des morsures.
        let _ = self.herds.bite(PLAYER);
        self.pinned = true;
        for _ in 0..RATE / 2 {
            self.tick();
        }
        self.pinned = false;
    }

    fn showed(&self, posture: Posture) -> bool {
        self.postures[posture as usize] > 0
    }

    fn bit(&self, outcome: Outcome) -> bool {
        self.bites[outcome as usize] == 1
    }

    fn end(&self, name: &'static str, aims: &[(bool, &'static str)]) -> Played {
        println!(
            "{name} : postures {:?}, coups {}, morsures {:?}",
            self.postures, self.strikes, self.bites
        );
        let missing = aims.iter().filter(|(met, _)| !met);
        Played {
            name,
            print: self.print.0,
            missing: missing.map(|(_, aim)| *aim).collect(),
        }
    }
}

/// Une faune dont l'espèce 0 a ce caractère et cet écart au joueur.
fn fauna_of(temperament: Temperament, gap: i32) -> Fauna {
    let land = Province {
        land: 60,
        temperature: 45,
        water: 50,
        light: 50,
        altitude: 3,
        biome: 3,
        by_land: [true; 2],
    };
    let mut fauna = Fauna::draw(1, &[land; 32], 9).expect("land everywhere");
    let first = &mut fauna.species[0];
    (first.temperament, first.start, first.paced) = (temperament, gap, true);
    first.diet = if temperament == Temperament::Hunting {
        Diet::Hunter
    } else {
        Diet::Grazer
    };
    fauna
}

/// Des groupes de `count` bêtes de l'espèce 0 autour de ces milieux, le joueur à cette place : mètres
/// depuis l'origine du sol.
fn scene(
    (temperament, gap): (Temperament, i32),
    middles: &[[f32; 2]],
    count: usize,
    land: Land,
    at: [f32; 2],
) -> Stage<Land> {
    let fauna = fauna_of(temperament, gap);
    let mut herds = Herds::new(&fauna, 0, Temper::Brisk, Load::default());
    let origin = land.origin;
    for square in herds.lacking(&[player(origin, STILL)]) {
        herds.lay(square, None);
    }
    for (k, middle) in middles.iter().enumerate() {
        let at = shifted(origin, *middle);
        let places = (0..count).map(|rank| {
            let (far, angle) = ((rank as f32).sqrt() * 2.4, rank as f32 * 2.4);
            shifted(at, [far * angle.sin(), far * angle.cos()])
        });
        let group = Group {
            // Un numéro à chacun, même dans un seul carré.
            id: squares_around(at, 0)[0].1 + k as u32,
            species: 0,
            seed: 77 + k as u64,
            at,
            places: places.collect(),
            instead: vec![],
            sheltered: false,
            stays: false,
        };
        herds.lay(group.id, Some(group));
    }
    herds.embody(0, BUILD);
    Stage::new(herds, land, origin, at)
}

// ---------------------------------------------------------------- les scènes

/// Vingt-quatre bêtes en trois groupes qui se touchent, au calme puis en fuite.
fn crowd() -> Played {
    let middles = [[0.0, 0.0], [14.0, 8.0], [14.0, -8.0]];
    let land = Land::new(STAGE, meadow, None);
    let calm = (Temperament::Fearful, 0);
    let mut s = scene(calm, &middles, 8, land, [60.0, 0.0]);
    s.play(8);
    let (all, grazed) = (s.beasts.len() == 24, s.showed(Posture::Graze));
    let early = s.showed(Posture::Flee);
    s.players[0].noise_mm = RUN;
    s.approach(12, 0, 7.0);
    s.end(
        "crowd",
        &[
            (all, "24 bêtes"),
            (grazed && !early, "du calme d'abord"),
            (s.fled.len() >= 2, "deux groupes en fuite"),
        ],
    )
}

/// Versants raides et creux noyés, dès le départ ; puis des bêtes que rien ne fait avancer.
fn relief() -> Played {
    let land = Land::new(STAGE, ridges, None);
    let mut s = scene(
        (Temperament::Fearful, 0),
        &[[0.0, 0.0]],
        8,
        land,
        [40.0, 0.0],
    );
    s.tick();
    let places: Vec<Vec2> = s.beasts.iter().map(|b| b.at).collect();
    let bad = places.iter().filter(|at| s.land.is_bad(**at)).count();
    s.play(5);
    s.land.wet = 0;
    s.players[0].noise_mm = RUN;
    s.approach(9, 0, 6.0);
    s.rooted = 4;
    s.approach(5, 0, 6.0);
    s.end(
        "relief",
        &[
            (bad > 0, "un départ sur un mauvais sol"),
            (s.showed(Posture::Flee), "une fuite"),
            (s.land.wet > 0, "de l'eau devant la fuite"),
        ],
    )
}

/// L'eau n'est pas l'opposé de la hauteur : une vasque perchée, et des creux secs sous le niveau 0.
fn pool() -> Played {
    let land = Land::new(STAGE, hollow, Some(basin));
    let mut s = scene(
        (Temperament::Fearful, 0),
        &[[0.0, 0.0]],
        6,
        land,
        [40.0, 0.0],
    );
    s.play(3);
    s.land.wet = 0;
    s.players[0].noise_mm = RUN;
    s.approach(15, 0, 5.0);
    s.end(
        "pool",
        &[
            (s.showed(Posture::Flee), "une fuite"),
            (s.land.wet > 0, "la vasque devant la fuite"),
        ],
    )
}

/// Des chasseuses entre deux joueurs, qui viennent l'un après l'autre ; puis personne, puis un seul.
fn hunters() -> Played {
    let land = Land::new(STAGE, meadow, None);
    let mut s = scene(
        (Temperament::Hunting, 1),
        &[[0.0, 0.0]],
        5,
        land,
        [36.0, 0.0],
    );
    let friend = Player {
        id: PLAYER - 1,
        ..player(shifted(STAGE, [-60.0, 0.0]), STILL)
    };
    s.players.push(friend);
    s.players[0].noise_mm = WALK;
    s.approach(20, 0, 2.0);
    s.players[0].at = shifted(s.middle(), [80.0, 0.0]);
    s.players[1].at = shifted(s.middle(), [-25.0, 0.0]);
    s.players[1].noise_mm = WALK;
    s.approach(20, 1, 2.0);
    let away = std::mem::take(&mut s.players);
    s.tick();
    let alone = s.beasts.is_empty();
    s.players = away;
    s.players.truncate(1);
    s.play(2);
    s.end(
        "hunters",
        &[
            (s.showed(Posture::Threaten), "une menace"),
            (s.showed(Posture::Hunt), "une chasse"),
            (s.strikes > 0, "un coup porté"),
            (s.pressed.len() == 2, "les deux joueurs pressés"),
            (alone && !s.beasts.is_empty(), "un pas sans joueur"),
        ],
    )
}

/// Des territoriales plus fortes, et un joueur qui vient au contact.
fn wardens() -> Played {
    let land = Land::new(STAGE, meadow, None);
    let mut s = scene(
        (Temperament::Territorial, 1),
        &[[0.0, 0.0]],
        5,
        land,
        [30.0, 0.0],
    );
    s.players[0].noise_mm = WALK;
    s.approach(25, 0, 2.0);
    s.end(
        "wardens",
        &[
            (s.showed(Posture::Threaten), "une menace"),
            (s.showed(Posture::Charge), "une charge"),
            (s.strikes > 0, "un coup porté"),
        ],
    )
}

/// Une morsure blesse, la seconde tue : des craintives, puis des territoriales, dans une empreinte.
fn bitten() -> Played {
    let mut print = Print(0);
    let mut missing = Vec::new();
    for (temperament, gap, answer) in [
        (Temperament::Fearful, 0, Posture::Flee),
        (Temperament::Territorial, 1, Posture::Charge),
    ] {
        let land = Land::new(STAGE, meadow, None);
        let mut s = scene((temperament, gap), &[[0.0, 0.0]], 4, land, [40.0, 0.0]);
        s.herds.hunt_mut().set_deadly(true);
        s.play(1);
        s.bite(None);
        s.play(4);
        let answered = s.showed(answer);
        s.bite(Some(14.0));
        s.play(4);
        let laid = s.herds.hunt().carcasses().count() == 1;
        let played = s.end(
            "bitten",
            &[
                (s.bit(Outcome::Wounded), "une morsure qui blesse"),
                (answered, "une réponse à la plaie"),
                (s.bit(Outcome::Killed), "une morsure qui tue"),
                (laid && s.showed(Posture::Down), "une carcasse"),
            ],
        );
        print.add(played.print);
        missing.extend(played.missing);
    }
    Played {
        name: "bitten",
        print: print.0,
        missing,
    }
}

/// Une fuite par la couture du monde ; de l'autre côté, le groupe s'endort, se réveille et repart.
fn seam() -> Played {
    let land = Land::new(SEAM, meadow, None);
    let mut s = scene(
        (Temperament::Fearful, 0),
        &[[-8.0, 0.0]],
        5,
        land,
        [-28.0, 0.0],
    );
    s.tick();
    let east = |s: &Stage<Land>| {
        let sides = s.bodies.values().map(|p| offset(s.origin, p.at)[0] > 0.0);
        sides.filter(|east| *east).count()
    };
    let before = east(&s);
    s.players[0].noise_mm = RUN;
    s.approach(9, 0, 5.0);
    let (after, fled) = (east(&s), s.showed(Posture::Flee));
    let middle = s.middle();
    s.players[0] = player(shifted(middle, [-215.0, 0.0]), STILL);
    s.play(1);
    let slept = s.beasts.is_empty();
    s.players[0].at = shifted(middle, [-118.0, 0.0]);
    s.play(3);
    let woke = s.beasts.len() == 5;
    s.postures = [0; 8];
    s.players[0] = player(shifted(middle, [-20.0, 0.0]), RUN);
    s.approach(4, 0, 5.0);
    s.end(
        "seam",
        &[
            (fled && before < 5 && after == 5, "la couture passée"),
            (slept, "un sommeil"),
            (woke, "un réveil"),
            (s.showed(Posture::Flee), "une fuite après le réveil"),
        ],
    )
}

/// Un groupe semé sur la vraie planète, et sa fuite.
fn on_the_world() -> Played {
    let ground = Ground::world(1);
    let birth = births(ground.map())[1].1;
    let fauna = Fauna::draw(1, &provinces(ground.map()), birth).expect("a birthplace");
    let sowing = Sowing::new(&fauna);
    let near = ground.map().birthplaces()[0].1;
    let species = sowing.peaceful(province_at(near)).expect("a peaceful one");
    let group = sowing.nearest(&ground, species, near, 12).expect("a group");
    let mut herds = Herds::new(&fauna, 0, Temper::Brisk, Load::default());
    herds.embody(species, BUILD);
    let (origin, count) = (group.at, group.places.len());
    herds.lay(group.id, Some(group));
    let land = Laid {
        ground,
        kept: BTreeMap::new(),
    };
    let mut s = Stage::new(herds, land, origin, [12.0, 0.0]);
    s.players[0].noise_mm = RUN;
    s.approach(4, 0, 6.0);
    s.end(
        "world",
        &[
            (s.beasts.len() == count, "tout le groupe éveillé"),
            (s.showed(Posture::Flee), "une fuite"),
        ],
    )
}

// ---------------------------------------------------------------- les tests

/// Toutes les scènes sont jouées avant de juger : un échec donne toutes les empreintes d'un coup.
fn compare(played: &[Played], frozen: &[(&str, u64)]) {
    let (mut lines, mut missing) = (String::new(), String::new());
    for Played {
        name,
        print,
        missing: aims,
    } in played
    {
        writeln!(lines, "    (\"{name}\", {print:#018x}),").expect("a string");
        for aim in aims {
            writeln!(missing, "    {name} : {aim}").expect("a string");
        }
    }
    let same = (played.iter().map(|p| (p.name, p.print))).eq(frozen.iter().copied());
    assert!(
        same && missing.is_empty(),
        "empreintes {} :\n{lines}ce que les scènes n'ont pas montré :\n{missing}",
        if same { "inchangées" } else { "changées" }
    );
}

#[test]
fn herds_tell_the_same_to_the_bit() {
    let played = [
        crowd(),
        relief(),
        pool(),
        hunters(),
        wardens(),
        bitten(),
        seam(),
    ];
    compare(&played, &FROZEN);
}

#[test]
fn herds_tell_the_same_on_the_real_ground() {
    compare(&[on_the_world()], &FROZEN_WORLD);
}
