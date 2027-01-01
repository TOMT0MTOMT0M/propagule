//! Un groupe venu pour une carcasse (spec 054, règles 12 à 12 septies ; décision 339) : des corps d'essai
//! simples, la vraie règle des corps et la vraie conduite. L'écran est remplacé par [`Stage::answer`],
//! qui donne sa place à chaque gueule.

use core_sim::fauna::{Diet, Fauna, Province, Temperament};
use core_sim::herds::{
    apart, is_player, squares_around, Beast, Bodies, Body, Build, Group, Herds, Load, Player,
    Posture, Serve, Terrain, PLAYER,
};
use core_sim::hunt::{Carcass, Fate, Feeder, Outcome, Sight, Why};
use core_sim::planet::WIDTH_MM;
use core_sim::shore::Temper;
use core_sim::{Rng, Vec2};
use creature_core::carrion::{three_bones, Mouth, MouthShape};
use std::collections::{BTreeMap, BTreeSet};
use std::f32::consts::{PI, TAU};
use std::sync::Arc;

use Temperament::{Fearful, Hunting, Sociable, Territorial};

const DT: f32 = 1.0 / 30.0;
const STILL: i32 = 4_000;
const RUN: i32 = 25_000;
const STAGE: Vec2 = Vec2 {
    x: 20_000_000,
    y: 16_000_000,
};
const MASS: u64 = 24_000;
/// Deux repas d'une bête : deux huitièmes de sa masse ; et sa plus grosse bouchée, le double de la sienne.
const FULL: u64 = MASS / 4;
const MOST_BITE: u64 = MASS / 12;
/// Une bouchée y fait un dixième de plus que la bouchée de base : six pour deux repas.
const MOUTH: Mouth = Mouth {
    jaw_mm: 72,
    mouth_mm: 73,
    gape_mm: 38,
    shape: MouthShape::Crescent,
};
const PAIR: [[f32; 2]; 2] = [[0.0, 0.0], [3.0, 1.0]];
const THREE: [[f32; 2]; 3] = [[0.0, 0.0], [3.0, 1.0], [1.0, -3.0]];
/// La carcasse, à l'est du groupe.
const TABLE: [f32; 2] = [60.0, 0.0];
/// Personne n'est là : assez loin pour ne rien tenir ni rien faire voir.
const ABSENT: [f32; 2] = [60.0, 70.0];

struct Flat;

impl Terrain for Flat {
    fn height_mm(&mut self, _: i64, _: i64) -> i32 {
        2_000
    }

    fn depth_mm(&mut self, _: i64, _: i64) -> i32 {
        -2_000
    }
}

fn shifted(at: Vec2, by: [f32; 2]) -> Vec2 {
    let mm = by.map(|v| (v * 1_000.0).round() as i32);
    Vec2 {
        x: (at.x + mm[0]).rem_euclid(WIDTH_MM),
        y: at.y + mm[1],
    }
}

fn place(at: [f32; 2]) -> Vec2 {
    shifted(STAGE, at)
}

fn metres(a: Vec2, b: Vec2) -> f32 {
    let by = apart(a, b);
    (by.x as f32 / 1_000.0).hypot(by.y as f32 / 1_000.0)
}

fn presses(posture: Posture) -> bool {
    matches!(posture, Posture::Threaten | Posture::Charge | Posture::Hunt)
}

#[derive(Clone, Copy)]
struct Puppet {
    at: Vec2,
    heading: f32,
    speed: f32,
    fixed: bool,
    posture: Posture,
    /// Temps passé à menacer sans s'interrompre.
    warned: f32,
}

impl Puppet {
    fn new(at: Vec2, heading: f32) -> Self {
        Self {
            at,
            heading,
            speed: 0.0,
            fixed: false,
            posture: Posture::Graze,
            warned: 0.0,
        }
    }

    fn body(&self, id: u32) -> Body {
        let way = [self.heading.sin(), self.heading.cos()];
        Body {
            id,
            at: self.at,
            heading: self.heading,
            speed: self.speed,
            drift: [0.0; 2],
            will: way.map(|v| v * self.speed),
            front: 0.7,
            back: 0.6,
            girth: 0.25,
            radius: 0.7,
            feet: 2.0,
            lift: 0.0,
            tall: if self.fixed { 0.5 } else { 0.9 },
            mass: if is_player(id) { 18.0 } else { 24.0 },
            leg: 0.6,
            wall: [0.0; 2],
            aloft: false,
            fixed: self.fixed,
            housed: false,
        }
    }

    fn steer(&mut self, heading: f32, speed: f32, dt: f32) {
        let limit = 2.45_f32.min(6.9 / self.speed.max(0.5)) * dt;
        let error = (heading - self.heading + PI).rem_euclid(TAU) - PI;
        self.heading += error.clamp(-limit, limit);
        let speed = speed * (1.15 - error.abs() / 1.7).clamp(0.12, 1.0);
        self.speed += (speed - self.speed).clamp(-10.0 * dt, 10.0 * dt);
    }
}

struct Stage {
    herds: Herds,
    /// Durée d'une image.
    dt: f32,
    rule: Bodies,
    players: Vec<Player>,
    bodies: BTreeMap<u32, Puppet>,
    beasts: Vec<Beast>,
    carcass: Option<Carcass>,
    /// Du milieu de la morte au bout de sa tête.
    neck: f32,
    /// Ce que l'écran répond à une gueule qui attend sa place.
    answer: Option<Serve>,
    /// L'écran n'a encore posé le corps d'aucune bête.
    unposed: bool,
    first: u32,
    /// Secondes jouées, et ce que les bêtes ont montré depuis [`Stage::forget`].
    clock: f32,
    fed: BTreeMap<u32, f32>,
    pressed: Vec<(f32, u32, Posture)>,
    /// Qui est parti en charge, et celles qui courent après un joueur resté trop longtemps.
    charges: Vec<u32>,
    late: BTreeSet<u32>,
    /// Nous avons mordu : la trêve est finie. `strict` : elle tenait, aucune course au-delà de quinze mètres.
    bitten: bool,
    strict: bool,
}

/// L'espèce 0 mange de la chair ; l'espèce 1 est celle de la morte.
fn fauna(temperament: Temperament, gap: i32) -> Fauna {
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
    first.diet = if temperament == Hunting {
        Diet::Hunter
    } else {
        Diet::Omnivore
    };
    fauna
}

impl Stage {
    fn new(temperament: Temperament, gap: i32, places: &[[f32; 2]]) -> Self {
        Self::with(temperament, gap, &[places], ABSENT)
    }

    /// Des groupes de l'espèce 0, éveillés, et le joueur à cette place.
    fn with(temperament: Temperament, gap: i32, groups: &[&[[f32; 2]]], me: [f32; 2]) -> Self {
        Self::drawn(temperament, gap, groups, me, Temper::Brisk, 77)
    }

    fn drawn(
        temperament: Temperament,
        gap: i32,
        groups: &[&[[f32; 2]]],
        me: [f32; 2],
        temper: Temper,
        seed: u64,
    ) -> Self {
        let mut herds = Herds::new(&fauna(temperament, gap), 0, temper, Load::default());
        let center = Player {
            at: STAGE,
            day: 4,
            ..Player::default()
        };
        for square in herds.lacking(&[center]) {
            herds.lay(square, None);
        }
        let square = squares_around(STAGE, 0)[0].1;
        for (k, places) in groups.iter().enumerate() {
            let group = Group {
                id: square + k as u32,
                species: 0,
                seed: seed + k as u64,
                at: place(places[0]),
                places: places.iter().map(|at| place(*at)).collect(),
                instead: vec![],
                sheltered: false,
                stays: false,
            };
            herds.lay(group.id, Some(group));
        }
        let build = Build {
            leg: 0.6,
            sprint: 8.0,
            radius: 0.7,
            mass_g: MASS,
        };
        herds.embody(0, build);
        herds.embody(1, build);
        let player = Player {
            at: place(me),
            radius_mm: 600,
            noise_mm: STILL,
            day: 4,
            ..Player::default()
        };
        let mut stage = Self {
            herds,
            dt: DT,
            rule: Bodies::default(),
            players: vec![player],
            bodies: BTreeMap::new(),
            beasts: Vec::new(),
            carcass: None,
            neck: 0.7,
            answer: Some(Serve::Any),
            unposed: false,
            first: square * 8,
            clock: 0.0,
            fed: BTreeMap::new(),
            pressed: Vec::new(),
            charges: Vec::new(),
            late: BTreeSet::new(),
            bitten: false,
            strict: false,
        };
        stage.feed_with(MOUTH);
        stage.tick();
        let all: usize = groups.iter().map(|places| places.len()).sum();
        assert_eq!(stage.beasts.len(), all);
        stage
    }

    /// Les deux espèces ont cette bouche.
    fn feed_with(&mut self, mouth: Mouth) {
        let feeder = Feeder::new(&self.herds, mouth, MASS, 600, true);
        let table = Arc::new(three_bones());
        let hunt = self.herds.hunt_mut();
        for species in [0, 1] {
            assert!(hunt.set_species(species, feeder, Some(table.clone())));
        }
    }

    /// Une morte de cette espèce, couchée là, sous ce numéro.
    fn lay(&mut self, id: u32, species: u32, at: [f32; 2], grams: u64) {
        let carcass = Carcass {
            id,
            species,
            seed: 1,
            at: place(at),
            heading_mrad: 700,
            side: 1,
            grams,
            day: 1,
            by: PLAYER,
        };
        let players: Vec<Vec2> = self.players.iter().map(|p| p.at).collect();
        let sight = Sight {
            players: &players,
            reach_mm: 170_000,
        };
        self.herds.hunt_mut().lay_down(carcass, sight);
        self.carcass = Some(carcass);
    }

    /// Une morte étrangère, à cette place, assez grosse pour tout le monde.
    fn kill_at(&mut self, at: [f32; 2]) {
        self.lay(self.first + 8 * 100, 1, at, 200_000);
    }

    /// La même, sans plus de chair.
    fn empty(&mut self) {
        let Carcass { id, species, .. } = self.carcass.expect("laid");
        self.lay(id, species, TABLE, 0);
    }

    fn grams(&self) -> u64 {
        self.herds.hunt().carcasses().map(|c| c.grams).sum()
    }

    fn tick(&mut self) {
        let mut all: Vec<Body> = self.bodies.iter().map(|(id, b)| b.body(*id)).collect();
        for player in &self.players {
            all.push(Puppet::new(player.at, 0.0).body(player.id));
        }
        if let Some(carcass) = self.carcass.filter(|c| !self.bodies.contains_key(&c.id)) {
            let mut lying = Puppet::new(carcass.at, carcass.heading_mrad as f32 / 1_000.0);
            lying.fixed = true;
            all.push(Body {
                front: self.neck,
                ..lying.body(carcass.id)
            });
        }
        for stride in self.rule.part(self.dt, &all, &mut Flat) {
            // Le joueur tient sa place : l'essai la choisit.
            if let Some(body) = self.bodies.get_mut(&stride.id) {
                body.at = shifted(body.at, stride.by);
            }
        }
        if self.unposed {
            // Elles avancent, mais la règle ne voit que nous et la morte.
            all.retain(|body| !self.bodies.contains_key(&body.id));
            let mut shown = Bodies::default();
            shown.part(self.dt, &all, &mut Flat);
            self.herds.see(&shown);
        } else {
            self.herds.see(&self.rule);
        }
        for (id, body) in &self.bodies {
            (self.herds).moved(*id, body.at, body.heading, body.speed);
        }
        self.beasts = self.herds.step(self.dt, &self.players, &mut Flat).to_vec();
        self.clock += self.dt;
        self.bitten |= self.players.iter().any(|p| p.struck.is_some());
        let chased = self.strict && !self.bitten && self.is_out() && self.gap() > 15.0;
        let told = &self.beasts;
        self.bodies.retain(|id, _| told.iter().any(|b| b.id == *id));
        for beast in told {
            let body = (self.bodies.entry(beast.id))
                .or_insert_with(|| Puppet::new(beast.at, beast.heading));
            let rushes = |p: Posture| matches!(p, Posture::Charge | Posture::Hunt);
            if beast.strikes || (rushes(beast.posture) && !rushes(body.posture)) {
                let ready = rushes(body.posture) || body.warned >= 1.5;
                assert!(ready, "{beast:?} après {} s d'annonce", body.warned);
            }
            let warns = beast.posture == Posture::Threaten;
            body.warned = if warns { body.warned + self.dt } else { 0.0 };
            assert!(!(chased && rushes(beast.posture)), "poursuite : {beast:?}");
            if beast.posture != Posture::Charge {
                self.late.remove(&beast.id);
            } else if body.posture != Posture::Charge {
                self.charges.push(beast.id);
                let far = self.players.iter().map(|p| metres(body.at, p.at));
                if !self.bitten && far.fold(f32::MAX, f32::min) >= 6.0 {
                    self.late.insert(beast.id);
                    assert!(self.late.len() <= 1, "deux charges des vingt secondes");
                }
            }
            body.posture = beast.posture;
            if beast.posture == Posture::Down {
                (body.at, body.heading, body.fixed) = (beast.at, beast.heading, true);
            } else {
                body.steer(beast.heading, beast.pace * 8.0, self.dt);
            }
            if presses(beast.posture) {
                self.pressed.push((self.clock, beast.id, beast.posture));
            }
            if beast.posture == Posture::Feed {
                *self.fed.entry(beast.id).or_default() += self.dt;
            }
        }
        if let Some(answer) = self.answer {
            for beast in &self.beasts {
                if self.herds.meal(beast.id).is_some_and(|meal| meal.asks) {
                    let grips = self.herds.serve(beast.id, answer).is_some();
                    assert_eq!(grips, answer == Serve::Any);
                    assert_eq!(self.herds.hunt().grip_of(beast.id).is_some(), grips);
                }
            }
        }
    }

    /// De nous au bord du corps couché, en mètres.
    fn gap(&self) -> f32 {
        let on = self.carcass.expect("laid").which();
        let gap = self.herds.hunt().edge_gap(self.players[0].at, on);
        gap.expect("une table")
    }

    fn is_out(&self) -> bool {
        self.herds.is_out(self.first / 8)
    }

    /// Nous allons là, à quatre mètres par seconde, et y restons.
    fn walk(&mut self, to: [f32; 2], seconds: f32) {
        for _ in 0..(seconds / self.dt).round() as u32 {
            let me = &mut self.players[0];
            let by = apart(me.at, place(to));
            let by = [by.x, by.y].map(|v| v as f32 / 1_000.0);
            let part = 4.0 * self.dt / by[0].hypot(by[1]).max(1e-3);
            me.at = if part < 1.0 {
                shifted(me.at, by.map(|v| v * part))
            } else {
                place(to)
            };
            me.noise_mm = if part < 1.0 { 2 * STILL } else { STILL };
            self.tick();
        }
    }

    /// Nous voilà contre celle-ci, et nous mordons. Rend celle que nos dents ont prise, et
    /// ce qu'elles lui ont fait.
    fn bite(&mut self, id: u32) -> Option<(u32, Outcome)> {
        self.herds.bites();
        assert!(self.herds.bite(PLAYER), "gueule pas prête");
        self.bitten = true;
        for _ in 0..(0.5 / self.dt) as u32 {
            self.players[0].at = shifted(self.bodies[&id].at, [0.0, -1.0]);
            self.tick();
            let bites = self.herds.bites();
            let mut ours = bites.iter().filter(|b| b.by == PLAYER);
            if let Some(told) = ours.find_map(|b| Some((b.on?, b.outcome))) {
                return Some(told);
            }
        }
        None
    }

    /// À cinq mètres d'elle, du côté de la carcasse.
    fn beside(&self, id: u32) -> Vec2 {
        let her = self.bodies[&id].at;
        let by = apart(her, place(TABLE));
        let by = [by.x, by.y].map(|v| v as f32 / 1_000.0);
        let far = by[0].hypot(by[1]);
        shifted(her, by.map(|v| v * 5.0 / far))
    }

    fn come_near(&mut self, id: u32) {
        self.players[0].at = self.beside(id);
    }

    /// Un ami se tient là, à ce jour de sa vie.
    fn befriend(&mut self, at: Vec2, day: u32) {
        let friend = Player {
            id: PLAYER - 1,
            at,
            day,
            ..self.players[0]
        };
        self.players.push(friend);
    }

    fn play(&mut self, seconds: f32) {
        for _ in 0..(seconds / self.dt).round() as u32 {
            self.tick();
        }
    }

    /// Joue jusqu'à ce que ceci soit vrai ; rend le temps passé.
    fn until(&mut self, seconds: f32, told: &str, what: impl Fn(&Self) -> bool) -> f32 {
        let start = self.clock;
        for _ in 0..(seconds / self.dt).round() as u32 {
            self.tick();
            if what(self) {
                return self.clock - start;
            }
        }
        panic!("toujours pas après {seconds} s : {told}");
    }

    fn forget(&mut self) {
        self.fed.clear();
        self.pressed.clear();
    }

    /// Combien de bêtes montrent ceci.
    fn count(&self, posture: Posture) -> usize {
        self.beasts.iter().filter(|b| b.posture == posture).count()
    }

    fn eats(&self) -> bool {
        self.count(Posture::Feed) > 0
    }

    fn charged(&self) -> bool {
        let rush = |p: &(f32, u32, Posture)| p.2 != Posture::Threaten;
        self.pressed.iter().any(rush)
    }

    /// De la bête la plus proche, ou la plus lointaine, à cette place.
    fn nearest(&self, at: Vec2) -> f32 {
        let far = self.bodies.values().map(|b| metres(b.at, at));
        far.fold(f32::MAX, f32::min)
    }

    fn farthest(&self, at: Vec2) -> f32 {
        let far = self.bodies.values().map(|b| metres(b.at, at));
        far.fold(0.0, f32::max)
    }

    /// Nous voilà à tant de mètres au nord du milieu de la carcasse.
    fn stand_by(&mut self, far: f32) {
        self.players[0].at = place([TABLE[0], TABLE[1] - far]);
    }

    /// Nous tenons la carcasse, et le groupe est arrivé devant nous.
    fn face_off(temperament: Temperament, gap: i32, places: &[[f32; 2]], day: u32) -> Self {
        let mut s = Self::with(temperament, gap, &[places], ABSENT);
        s.players[0].day = day;
        s.kill_at(TABLE);
        s.play(21.0);
        s.stand_by(2.0);
        let me = s.players[0].at;
        s.until(40.0, "le groupe devant nous", |s| s.nearest(me) < 13.5);
        s
    }
}

// ---------------------------------------------------------------- qui vient

/// Vingt secondes après la mort, au trot, et pas de plus de 120 m.
#[test]
fn a_herd_comes_after_twenty_seconds_from_a_hundred_and_twenty_metres() {
    let mut s = Stage::new(Hunting, 0, &THREE);
    s.kill_at(TABLE);
    s.play(19.5);
    assert!(s.nearest(place([0.0, 0.0])) < 15.0);
    assert!(s.nearest(place(TABLE)) > 40.0, "partie trop tôt");
    let took = s.until(40.0, "à table", Stage::eats);
    // 58 m à 0,45 de 8 m/s : 16 s.
    assert!((12.0..30.0).contains(&took), "{took} s");

    for (far, comes) in [(112.0, true), (126.0, false)] {
        let alone = [[0.0, 0.0]];
        let mut s = Stage::with(Hunting, 0, &[&alone], [60.0, 90.0]);
        s.kill_at([far, 0.0]);
        s.play(32.0);
        let came = s.nearest(place([far, 0.0])) < far - 20.0;
        assert_eq!(came, comes, "{far} m");
    }
}

/// Ni les siennes, ni une morte de sa propre espèce.
#[test]
fn nobody_eats_her_own() {
    let mut s = Stage::new(Hunting, 0, &THREE);
    let own = s.first + 1;
    s.lay(own, 0, [4.0, 0.0], 200_000);
    s.play(40.0);
    assert!(s.fed.is_empty(), "une des siennes");
    let mut s = Stage::new(Hunting, 0, &THREE);
    s.lay(s.first + 8 * 100, 0, [20.0, 0.0], 200_000);
    s.play(40.0);
    assert!(s.fed.is_empty(), "une autre de son espèce");
}

// ---------------------------------------------------------------- le repas

/// Personne alentour : deux repas par bête, puis tout le groupe rentre, d'une traite, de 110 m.
#[test]
fn each_eats_two_meals_and_all_go_home_in_one_go() {
    let mut s = Stage::with(Hunting, 1, &[&THREE], [60.0, 90.0]);
    s.kill_at([110.0, 0.0]);
    s.until(75.0, "à table", Stage::eats);
    let last = s.until(120.0, "repues", |s| {
        s.fed.len() == 3 && !s.eats() && s.farthest(place([110.0, 0.0])) > 15.0
    });
    assert!(last > 10.0, "{last} s de repas");
    let eaten = 200_000 - s.grams();
    // Chacune s'arrête à la bouchée qui atteint ses deux repas.
    let most = 3 * (FULL + MOST_BITE);
    assert!((3 * FULL..=most).contains(&eaten), "{eaten} g");
    s.forget();
    s.until(200.0, "rentrées", |s| s.farthest(STAGE) < 16.0);
    assert!(s.fed.is_empty() && s.pressed.is_empty());
    // Une sortie par jour.
    s.play(40.0);
    assert!(s.fed.is_empty() && s.farthest(STAGE) < 50.0);
}

/// Le geste ne mord que le tronc. Venues par la tête, elles vont se mettre le long des flancs ; les flancs
/// pleins, à la croupe ; à la tête, seulement si l'encolure est courte. Jamais hors de portée du geste.
#[test]
fn they_eat_from_the_flanks() {
    let six = [
        [0.0, 0.0],
        [3.0, 1.0],
        [1.0, -3.0],
        [-2.0, 2.0],
        [4.0, -2.0],
        [-3.0, -1.0],
    ];
    // À cinquante mètres, la tête vers le groupe, puis la croupe.
    let ahead = [0.7_f32.sin(), 0.7_f32.cos()];
    for (way, neck, group, [flanks, rumps, heads]) in [
        (-50.0, 1.9, &THREE[..], [3, 0, 0]),
        (50.0, 1.9, &THREE[..], [3, 0, 0]),
        (-50.0, 1.9, &six[..], [4, 1, 0]),
        (50.0, 1.9, &six[..], [4, 1, 0]),
        (-50.0, 0.6, &six[..], [4, 1, 1]),
    ] {
        let told = format!("{} bêtes, {way} m, tête à {neck} m", group.len());
        let mut s = Stage::new(Hunting, 1, group);
        s.neck = neck;
        let table = ahead.map(|v| v * way);
        s.players[0].at = place([table[0] + 70.0, table[1]]);
        s.kill_at(table);
        s.until(60.0, "à table", Stage::eats);
        let mut sides = BTreeMap::new();
        for _ in 0..(12.0 / DT) as u32 {
            s.tick();
            for (id, body) in &s.bodies {
                // Les dents dans la chair : avant, elle se tourne encore.
                if s.herds.hunt().grip_of(*id).is_none() {
                    continue;
                }
                let by = apart(place(table), body.at);
                let by = [by.x, by.y].map(|v| v as f32 / 1_000.0);
                let split = |by: [f32; 2]| {
                    let along = by[0] * ahead[0] + by[1] * ahead[1];
                    (along, by[0] * ahead[1] - by[1] * ahead[0])
                };
                let way = [body.heading.sin(), body.heading.cos()];
                let (along, aside) = split([by[0] + 0.7 * way[0], by[1] + 0.7 * way[1]]);
                // Du museau au tronc, long de 1,2 m et large de 50 cm.
                let gap = (along.abs() - 0.35).max(0.0).hypot(aside) - 0.25;
                assert!(gap <= 0.56, "{told} : {id} mord à {gap} m du tronc");
                let (along, aside) = split(by);
                let end = if along < 0.0 { 1 } else { 2 };
                sides.insert(*id, if aside.abs() > 0.6 { 0 } else { end });
            }
        }
        let count = |k: usize| sides.values().filter(|side| **side == k).count();
        let found = [count(0), count(1), count(2)];
        assert_eq!(found, [flanks, rumps, heads], "{told}");
    }
}

/// Une petite bouche mange plus longtemps qu'une grande, et finit ses deux repas comme elle. Le temps va de la
/// première à table à la dernière qui la quitte, chemin compris ; `--nocapture` le montre.
#[test]
fn a_small_mouth_takes_longer() {
    let took = [(20, 20, 10), (72, 73, 38), (200, 200, 100)].map(|(jaw_mm, mouth_mm, gape_mm)| {
        let mouth = Mouth {
            jaw_mm,
            mouth_mm,
            gape_mm,
            shape: MouthShape::Crescent,
        };
        let mut s = Stage::new(Hunting, 1, &THREE);
        s.feed_with(mouth);
        s.kill_at(TABLE);
        s.until(60.0, "à table", Stage::eats);
        let start = s.clock;
        let mut end = start;
        for _ in 0..(300.0 / DT) as u32 {
            s.tick();
            if s.eats() {
                end = s.clock;
            }
            if !s.is_out() {
                break;
            }
        }
        assert!(200_000 - s.grams() >= 3 * FULL, "{} g", 200_000 - s.grams());
        let each: Vec<f32> = s.fed.values().copied().collect();
        println!(
            "bouche de {jaw_mm} mm : {:.1} s, chacune {each:.1?}",
            end - start
        );
        end - start
    });
    assert!(took[0] > took[1] && took[1] > took[2], "{took:?}");
}

/// Trois secondes au moins entre deux prises d'une même bête.
#[test]
fn three_seconds_between_two_mouthfuls() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]]);
    s.kill_at([20.0, 0.0]);
    let (mut before, mut bites) = (s.grams(), Vec::new());
    for _ in 0..(75.0 / DT) as u32 {
        s.tick();
        if s.grams() < before {
            before = s.grams();
            bites.push(s.clock);
        }
    }
    assert_eq!(bites.len(), 6, "{bites:?}");
    // Entre deux morceaux : le repos, puis la traction.
    assert!(bites.windows(2).all(|w| w[1] - w[0] > 3.5), "{bites:?}");
}

/// L'écran donne la place où il a posé la gueule. Dérangée, elle lâche : rien n'est mangé.
#[test]
fn a_place_from_the_screen_holds_until_she_is_disturbed() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]]);
    s.answer = None;
    s.kill_at(TABLE);
    let (id, asks) = (s.first, |s: &Stage| {
        s.herds.meal(s.first).is_some_and(|m| m.asks)
    });
    s.until(60.0, "une place attendue", asks);
    let on = s.herds.meal(id).expect("à table").on;
    let eater = s.herds.eater(id).expect("une bouche");
    let place = s.herds.hunt().any_place(&eater, on).expect("une place");
    let no = s.herds.serve(id, Serve::At(place)).expect("une prise");
    let held = s.herds.hunt().grip_of(id).expect("elle tient");
    assert_eq!(
        (held.grip_no, held.on, held.place.bone),
        (no, on, place.bone)
    );
    assert_eq!(s.herds.serve(id, Serve::At(place)), None, "deux prises");
    s.play(0.5);
    assert!(s.herds.meal(id).is_some_and(|m| m.grips && !m.asks));
    s.stand_by(3.0);
    s.until(1.0, "lâché", |s| s.herds.hunt().grip_of(id).is_none());
    let end = s.herds.hunt().end_of(id).expect("une fin");
    let released = matches!(
        end.fate,
        Fate::LetGo {
            why: Why::Released,
            ..
        }
    );
    assert!(end.grip_no == no && released, "{end:?}");
    assert_eq!(s.grams(), 200_000);
}

/// Un geste raté, ou douze secondes sans place : elle renonce, et le groupe rentre sans avoir mangé.
#[test]
fn without_a_place_she_gives_up() {
    for (answer, least, most) in [(Some(Serve::Missed), 0.0, 3.0), (None, 11.5, 15.0)] {
        let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]]);
        s.answer = answer;
        s.kill_at(TABLE);
        s.until(60.0, "à table", Stage::eats);
        let sat = s.until(20.0, "levée", |s| !s.eats());
        assert!((least..most).contains(&sat), "{answer:?} : {sat} s");
        s.until(120.0, "rentrée", |s| s.farthest(STAGE) < 16.0);
        assert_eq!(s.grams(), 200_000);
    }
}

/// Sans corps posé, l'écran ne montre ni ne répond rien : elles mangent quand même leurs deux repas.
#[test]
fn without_a_body_on_screen_they_still_eat() {
    let mut s = Stage::new(Hunting, 0, &PAIR);
    (s.unposed, s.answer) = (true, None);
    s.kill_at(TABLE);
    s.until(60.0, "à table", Stage::eats);
    s.until(300.0, "rentrées", |s| !s.is_out());
    let eaten = 200_000 - s.grams();
    let most = 2 * (FULL + MOST_BITE);
    assert!((2 * FULL..=most).contains(&eaten), "{eaten} g");
}

/// Un autre a tout pris pendant qu'elles venaient, ou pendant qu'elles mangeaient.
#[test]
fn an_emptied_carcass_sends_them_home() {
    for at_table in [false, true] {
        let mut s = Stage::new(Hunting, 0, &THREE);
        s.kill_at(TABLE);
        if at_table {
            s.until(60.0, "à table", Stage::eats);
            s.play(1.0);
        } else {
            s.play(28.0);
            assert!(s.nearest(STAGE) > 10.0, "pas partie");
        }
        s.empty();
        s.forget();
        s.play(1.0);
        s.forget();
        s.until(120.0, "rentrées", |s| s.farthest(STAGE) < 16.0);
        assert!(s.fed.is_empty());
    }
}

/// Deux groupes pour une carcasse : le plus proche d'abord, l'autre quand il est parti.
#[test]
fn two_herds_eat_one_after_the_other() {
    let far = [[-20.0, 0.0], [-23.0, 1.0]];
    let mut s = Stage::with(Hunting, 0, &[&far, &PAIR], ABSENT);
    s.kill_at(TABLE);
    let (mut turns, before) = (Vec::new(), s.first / 8);
    for _ in 0..(200.0 / DT) as u32 {
        s.tick();
        let mut at_table: Vec<u32> = (s.beasts.iter())
            .filter(|b| b.posture == Posture::Feed)
            .map(|b| b.group)
            .collect();
        at_table.dedup();
        assert!(at_table.len() <= 1, "deux groupes à table");
        if let Some(group) = at_table
            .first()
            .filter(|group| turns.last() != Some(*group))
        {
            turns.push(*group);
        }
    }
    assert_eq!(turns, [before + 1, before]);
    assert_eq!(s.fed.keys().filter(|id| *id / 8 == before + 1).count(), 2);
}

// ---------------------------------------------------------------- devant le joueur

/// Point 1 : de l'aller au retour, une chasseuse plus forte ne chasse pas le joueur qu'elle voit.
#[test]
fn the_truce_holds_from_start_to_home() {
    // Sans carcasse, elle le chasserait de là.
    let mut s = Stage::with(Hunting, 1, &[&PAIR], [30.0, 0.0]);
    s.play(6.0);
    assert!(s.charged(), "elle ne chasse jamais");

    let mut s = Stage::new(Hunting, 1, &PAIR);
    s.kill_at(TABLE);
    s.play(22.0);
    // À 25 m de la carcasse, bien en vue.
    s.stand_by(25.0);
    s.until(60.0, "à table", Stage::eats);
    s.until(90.0, "sur le retour", |s| {
        !s.eats() && s.nearest(place(TABLE)) > 15.0
    });
    assert!(s.pressed.is_empty(), "{:?}", s.pressed.first());
}

/// Mordre l'une d'elles fait tomber la trêve : les règles de la morsure d'abord, entraide comprise, puis tout
/// le groupe rentre, même plus fort, et ne ressort pas. À +2, nos dents glissent (spec 026, règle 22) : sans
/// plaie, cela reste une morsure, et elles répondent.
#[test]
fn a_bite_breaks_the_truce_then_all_go_home() {
    for (temperament, gap, answers) in [
        (Hunting, 1, true),
        (Territorial, 1, true),
        (Hunting, 2, true),
        (Territorial, 0, true),
        (Fearful, 0, false),
    ] {
        let told = format!("{temperament:?} {gap}");
        let mut s = Stage::new(temperament, gap, &PAIR);
        s.kill_at(TABLE);
        s.until(60.0, "à table", Stage::eats);
        let (hit, outcome) = s.bite(s.first).expect("mordue");
        let bites = if gap >= 2 {
            Outcome::Slipped
        } else {
            Outcome::Wounded
        };
        assert_eq!(outcome, bites, "{told}");
        s.forget();
        s.play(3.5);
        let who: BTreeSet<u32> = s.pressed.iter().map(|p| p.1).collect();
        // Elle et sa voisine, à moins de quinze mètres d'elle.
        assert_eq!(who.len(), if answers { 2 } else { 0 }, "{told}");
        assert!(!answers || (who.contains(&hit) && s.charged()), "{told}");
        s.players[0].at = place(ABSENT);
        s.until(400.0, "rentrées", |s| !s.is_out());
        s.play(30.0);
        assert!(s.fed.is_empty() && !s.is_out(), "{told}");
    }
}

/// Point 2 : à douze mètres de nous. Plus forts ou égaux à deux, ils menacent, deux à la fois ; une égale
/// seule, des plus faibles ou des sociables attendent, tête levée.
#[test]
fn they_stop_twelve_metres_from_who_holds_the_carcass() {
    let alone = [[0.0, 0.0]];
    for (temperament, gap, places, threatens) in [
        (Hunting, 1, &THREE[..], true),
        (Territorial, 0, &THREE[..], true),
        (Hunting, 0, &alone[..], false),
        (Territorial, -1, &THREE[..], false),
        (Sociable, 1, &THREE[..], false),
    ] {
        let told = format!("{temperament:?} {gap}, {} bêtes", places.len());
        // Au premier jour, personne ne charge celui qui reste.
        let mut s = Stage::face_off(temperament, gap, places, 1);
        let me = s.players[0].at;
        s.play(2.0);
        let mut most = 0;
        for _ in 0..(20.0 / DT) as u32 {
            s.tick();
            most = most.max(s.beasts.iter().filter(|b| presses(b.posture)).count());
            let near = s.nearest(me);
            assert!(near > 10.0, "{told} : {near} m");
        }
        assert!(s.nearest(me) < 14.0 && !s.charged() && !s.eats(), "{told}");
        assert_eq!(
            most,
            if threatens { places.len().min(2) } else { 0 },
            "{told}"
        );
        if !threatens {
            assert_eq!(s.count(Posture::Watch), places.len(), "{told}");
        }
    }
}

/// Point 3 : elle charge si l'on vient à moins de six mètres d'elle, même au premier jour. [`Stage::tick`]
/// vérifie l'annonce.
#[test]
fn one_that_threatens_charges_who_comes_near() {
    for day in [1, 4] {
        let mut s = Stage::face_off(Hunting, 1, &THREE, day);
        s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
        assert!(!s.charged());
        let (_, who, _) = s.pressed[s.pressed.len() - 1];
        s.come_near(who);
        s.until(4.0, "la charge", Stage::charged);
    }
}

/// Point 3 : au quatrième jour, une plus forte charge après vingt secondes de menace ; ni avant ce jour, ni
/// une égale.
#[test]
fn a_stronger_one_charges_who_stays_from_the_fourth_day() {
    for (gap, day, charges) in [(1, 4, true), (1, 3, false), (0, 4, false)] {
        let told = format!("écart {gap}, jour {day}");
        let mut s = Stage::face_off(Hunting, gap, &THREE, day);
        s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
        s.play(19.0);
        assert!(!s.charged(), "{told} : trop tôt");
        s.play(5.0);
        assert_eq!(s.charged(), charges, "{told}");
    }
}

/// Entre six et quinze mètres de la carcasse, le compte des vingt secondes s'arrête, sans repartir de zéro.
#[test]
fn the_count_waits_while_we_stand_back() {
    let mut s = Stage::face_off(Hunting, 1, &THREE, 4);
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    s.play(10.0);
    s.stand_by(8.0);
    assert!((6.0..15.0).contains(&s.gap()));
    s.play(14.0);
    assert!(!s.charged(), "le compte a couru");
    s.stand_by(2.0);
    s.play(6.0);
    assert!(!s.charged(), "trop tôt");
    s.until(9.0, "la charge", Stage::charged);
}

/// Point 3 : la charge des vingt secondes a son propre avertissement. Celle qui part quitte sa menace, la
/// reprend, et l'annonce est entière ; jamais plus de deux à la fois pendant ce temps.
#[test]
fn the_last_warning_is_a_new_one() {
    let mut s = Stage::face_off(Hunting, 1, &THREE, 4);
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    // Par bête : sa posture, et depuis quand elle la tient.
    let mut held: BTreeMap<u32, (Posture, f32)> = BTreeMap::new();
    let mut left: BTreeMap<u32, f32> = BTreeMap::new();
    for _ in 0..(30.0 / DT) as u32 {
        s.tick();
        assert!(s.beasts.iter().filter(|b| presses(b.posture)).count() <= 2);
        for beast in &s.beasts {
            let now = held.entry(beast.id).or_insert((beast.posture, s.clock));
            if now.0 == beast.posture {
                continue;
            }
            let (was, since) = *now;
            *now = (beast.posture, s.clock);
            if was == Posture::Threaten && beast.posture == Posture::Watch {
                left.insert(beast.id, s.clock);
            }
            if beast.posture == Posture::Charge {
                let warned = s.clock - since;
                assert_eq!(was, Posture::Threaten);
                // 1,6 s au quatrième jour, et non les vingt secondes d'avant.
                assert!((1.5..2.0).contains(&warned), "{warned} s d'annonce");
                let pause = since - left[&beast.id];
                assert!((0.7..1.2).contains(&pause), "{pause} s d'arrêt");
                return;
            }
        }
    }
    panic!("elle n'a pas chargé");
}

/// Reculer de deux mètres pendant ce dernier avertissement annule la charge une fois ; le compte reprend à
/// dix secondes. Ensuite, il faut quitter la carcasse de plus de six mètres.
#[test]
fn stepping_back_calls_the_charge_off_only_once() {
    for (away, charges) in [(4.5, true), (9.0, false)] {
        let mut s = Stage::face_off(Hunting, 1, &THREE, 4);
        s.until(10.0, "deux menaces", |s| s.count(Posture::Threaten) == 2);
        s.until(25.0, "le temps d'arrêt", |s| {
            s.count(Posture::Threaten) < 2
        });
        // Au milieu de l'annonce neuve.
        s.play(1.6);
        s.stand_by(4.5);
        assert!(s.gap() < 6.0);
        s.play(2.0);
        assert!(!s.charged(), "la première fois");
        s.stand_by(2.0);
        let again = s.until(12.0, "le second arrêt", |s| s.count(Posture::Threaten) < 2);
        assert!(again > 5.0, "{again} s : le compte n'a pas repris à dix");
        s.play(1.6);
        assert!(!s.charged(), "{away} m : déjà partie");
        s.stand_by(away);
        s.play(3.0);
        assert_eq!(s.charged(), charges, "{away} m");
    }
}

/// Après une charge, le joueur à seize mètres : aucune poursuite, et le groupe mange.
#[test]
fn nobody_is_chased_after_a_charge() {
    for temperament in [Hunting, Territorial] {
        let mut s = Stage::face_off(temperament, 1, &THREE, 4);
        s.until(35.0, "la charge", Stage::charged);
        s.strict = true;
        s.stand_by(17.0);
        assert!(s.gap() > 15.0);
        s.forget();
        s.until(20.0, "à table", Stage::eats);
        s.play(3.0);
        assert!(s.pressed.is_empty(), "{temperament:?}");
    }
}

/// De même force, une bête qui a chargé ne recharge pas, même si nous revenons à cinq mètres d'elle.
#[test]
fn an_equal_charges_only_once() {
    let mut s = Stage::face_off(Territorial, 0, &PAIR, 4);
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    s.come_near(s.pressed[s.pressed.len() - 1].1);
    s.until(4.0, "la charge", |s| !s.charges.is_empty());
    let who = s.charges[0];
    for far in [72.0, 2.0, 2.0] {
        // Même si nous passons d'abord à plus de soixante mètres d'elle.
        s.stand_by(far);
        s.play(2.0);
        s.stand_by(2.0);
        s.play(7.0);
        if !s.is_out() || s.nearest(place(TABLE)) > 20.0 {
            break;
        }
        s.come_near(who);
        s.play(3.0);
    }
    assert_eq!(s.charges.iter().filter(|id| **id == who).count(), 1);
}

/// Une charge d'avant le départ ne compte pas : la même a droit à la sienne pendant la sortie.
#[test]
fn an_equal_that_charged_before_may_charge_again_on_the_way() {
    let mut s = Stage::with(Territorial, 0, &[&PAIR], [5.0, 0.0]);
    s.until(10.0, "une charge chez elle", |s| !s.charges.is_empty());
    let who = s.charges[0];
    // Hors de sa menace, mais à moins de soixante mètres : au-delà, elle oublierait d'elle-même.
    s.players[0].at = place([30.0, 20.0]);
    s.play(6.0);
    s.kill_at(TABLE);
    s.until(60.0, "parties", Stage::is_out);
    s.play(4.0);
    s.stand_by(2.0);
    s.until(40.0, "toutes deux menacent", |s| {
        s.count(Posture::Threaten) == 2
    });
    let before = s.charges.len();
    s.come_near(who);
    s.until(4.0, "sa charge", |s| s.charges[before..].contains(&who));
}

/// Ni après un sommeil : la sortie s'en souvient.
#[test]
fn a_sleep_does_not_give_an_equal_a_second_charge() {
    let mut s = Stage::face_off(Territorial, 0, &PAIR, 4);
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    s.come_near(s.pressed[s.pressed.len() - 1].1);
    s.until(4.0, "la charge", |s| !s.charges.is_empty());
    let who = s.charges[0];
    s.until(6.0, "sa fin", |s| s.count(Posture::Charge) == 0);
    s.players[0].at = place([60.0, 200.0]);
    s.play(1.0);
    assert!(s.beasts.is_empty(), "toujours éveillées");
    s.players[0].at = place([60.0, 100.0]);
    s.play(1.0);
    assert!(s.beasts.len() == 2 && s.is_out(), "pas réveillées");
    s.stand_by(2.0);
    s.until(20.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    s.come_near(who);
    s.play(3.0);
    assert_eq!(s.charges.iter().filter(|id| **id == who).count(), 1);
}

/// Après une charge, le compte des vingt secondes repart de zéro.
#[test]
fn after_a_charge_the_count_starts_over() {
    let mut s = Stage::face_off(Hunting, 1, &THREE, 4);
    s.until(35.0, "la charge", Stage::charged);
    s.until(6.0, "sa fin", |s| s.count(Posture::Charge) == 0);
    s.play(16.0);
    assert_eq!(s.charges.len(), 1);
}

/// Un coup porté dès la première image de la charge, le joueur déjà contre elle, remet aussi ce compte à zéro.
#[test]
fn a_blow_without_a_run_starts_the_count_over() {
    let mut s = Stage::face_off(Territorial, 1, &[[0.0, 0.0]], 4);
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    s.play(15.0);
    // Assez long pour que ses dents nous touchent sans que les corps se poussent.
    s.players[0].radius_mm = 900;
    let first = s.first;
    let blow = |s: &Stage| s.beasts.iter().any(|b| b.strikes);
    for _ in 0..(4.0 / DT) as u32 {
        s.players[0].at = shifted(s.bodies[&first].at, [1.5, 0.0]);
        s.tick();
        if s.charged() {
            break;
        }
    }
    assert!(blow(&s), "elle a couru : l'essai ne prouve rien");
    s.players[0].radius_mm = 600;
    s.stand_by(2.0);
    // Sans remise à zéro, la seconde viendrait avant : huit secondes de repos, cinq de menace, puis l'annonce.
    s.play(17.0);
    assert_eq!(s.charges.len(), 1);
}

/// La charge des vingt secondes revient à la plus proche de celles qui menacent.
#[test]
fn the_nearest_of_those_that_threaten_charges() {
    let mut uneven = false;
    for seed in 1..=4 {
        let mut s = Stage::drawn(Hunting, 1, &[&THREE], ABSENT, Temper::Brisk, seed);
        s.kill_at(TABLE);
        s.play(21.0);
        s.stand_by(2.0);
        let me = s.players[0].at;
        s.until(40.0, "deux menaces", |s| s.count(Posture::Threaten) == 2);
        s.play(17.0);
        let mut left = None;
        for _ in 0..(8.0 / DT) as u32 {
            let threaten = s.beasts.iter().filter(|b| b.posture == Posture::Threaten);
            let before: Vec<(u32, f32)> = threaten
                .map(|b| (b.id, metres(s.bodies[&b.id].at, me)))
                .collect();
            s.tick();
            let quits = |id: u32| {
                let now = s.beasts.iter().find(|b| b.id == id);
                now.is_some_and(|b| b.posture == Posture::Watch)
            };
            if let Some((_, far)) = before.iter().find(|(id, _)| quits(*id)) {
                left = Some((*far, before.clone()));
                break;
            }
        }
        let (far, all) = left.expect("aucun temps d'arrêt");
        assert!(
            all.iter().all(|(_, other)| far <= *other),
            "{far} : {all:?}"
        );
        uneven |= all.iter().any(|(_, other)| *other > far + 0.02);
    }
    assert!(uneven, "toujours à égalité : l'essai ne prouve rien");
}

/// Une espèce qui nous tolère attend, même plus forte.
#[test]
fn those_at_peace_with_us_only_wait() {
    for temperament in [Hunting, Territorial] {
        let mut s = Stage::new(temperament, 1, &THREE);
        s.herds.set_trust(0, 40);
        s.kill_at(TABLE);
        s.play(21.0);
        s.stand_by(2.0);
        let me = s.players[0].at;
        s.until(40.0, "le groupe devant nous", |s| s.nearest(me) < 13.5);
        s.play(25.0);
        assert!(s.pressed.is_empty() && !s.eats(), "{temperament:?}");
    }
}

/// Arrêté par la carcasse, à plus de quinze mètres de nous qui la tenons de l'autre côté, un groupe plus fort
/// menace quand même.
#[test]
fn a_stronger_herd_threatens_from_across_the_carcass() {
    let mut s = Stage::new(Hunting, 1, &THREE);
    s.kill_at(TABLE);
    s.play(21.0);
    s.players[0].at = place([TABLE[0] + 14.0, TABLE[1]]);
    assert!((6.0..15.0).contains(&s.gap()));
    s.until(40.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    assert!(s.nearest(s.players[0].at) > 15.0 && !s.charged());
}

/// Nous partons au bout de quarante secondes : le groupe a tout le temps d'aller à table, et finit son repas.
#[test]
fn leaving_late_still_lets_them_eat() {
    let mut s = Stage::face_off(Territorial, -1, &THREE, 4);
    s.play(40.0);
    assert!(s.is_out() && s.fed.is_empty());
    s.stand_by(20.0);
    s.until(300.0, "rentrées", |s| !s.is_out());
    assert!(200_000 - s.grams() >= 3 * FULL, "{} g", 200_000 - s.grams());
}

/// Sans bouchée pendant 45 s, le groupe rentre, et ne revient pas : devant un joueur contre la carcasse comme
/// devant un joueur arrêté à dix mètres d'elle, qui la tient déjà quand le groupe arrive.
#[test]
fn a_herd_that_could_not_eat_goes_home_after_forty_five_seconds() {
    for (temperament, gap, by) in [
        (Territorial, -1, 2.0),
        (Territorial, -1, 10.5),
        (Hunting, 1, 10.5),
    ] {
        let told = format!("{temperament:?} {gap}, à {by} m");
        let mut s = Stage::new(temperament, gap, &THREE);
        s.kill_at(TABLE);
        s.play(21.0);
        s.stand_by(by);
        let me = s.players[0].at;
        s.until(40.0, "le groupe devant nous", |s| s.nearest(me) < 14.0);
        let waited = s.until(70.0, "partie", |s| s.nearest(me) > 18.0);
        assert!((40.0..60.0).contains(&waited), "{told} : {waited} s");
        assert!(!s.charged() && s.fed.is_empty(), "{told}");
        s.until(200.0, "rentrée", |s| !s.is_out());
        s.players[0].at = place(ABSENT);
        s.play(30.0);
        assert!(s.fed.is_empty() && s.grams() == 200_000, "{told}");
    }
}

/// Les quarante-cinq secondes ne coupent pas une charge partie : elle va jusqu'au coup, puis le groupe rentre.
#[test]
fn the_forty_five_seconds_do_not_cut_a_charge() {
    let (mut struck, mut late) = (0, 0);
    for tenths in (420..=456).step_by(2) {
        let mut s = Stage::face_off(Territorial, 1, &[[0.0, 0.0]], 1);
        s.play(tenths as f32 / 10.0);
        if s.count(Posture::Threaten) == 0 {
            late += 1;
            continue;
        }
        s.come_near(s.first);
        let mut runs = false;
        for _ in 0..(5.0 / DT) as u32 {
            s.tick();
            if s.beasts[0].strikes {
                struck += 1;
                break;
            }
            let charges = s.beasts[0].posture == Posture::Charge;
            assert!(charges || !runs, "coupée, {tenths} dixièmes");
            runs = charges;
        }
    }
    assert!(struck > 0 && late > 0, "{struck} coups, {late} trop tard");
}

/// À moins de six mètres d'une mangeuse, la carcasse est à nous, même à plus de six mètres du corps ; plus
/// loin, elle mange sans s'occuper de nous.
#[test]
fn who_crowds_an_eater_holds_the_carcass() {
    for (far, rises) in [(7.0, true), (9.0, false)] {
        let mut s = Stage::new(Hunting, 1, &[[0.0, 0.0]]);
        s.kill_at(TABLE);
        s.until(60.0, "à table", Stage::eats);
        s.play(1.0);
        s.players[0].at = place([TABLE[0] - far, TABLE[1]]);
        assert!(s.gap() > 6.0);
        let me = s.players[0].at;
        assert_eq!(s.nearest(me) < 6.0, rises, "{} m", s.nearest(me));
        s.forget();
        s.play(1.2);
        assert_eq!(!s.pressed.is_empty(), rises, "{far} m");
    }
}

/// Un joueur immobile à plus de six mètres de la carcasse, qu'il ne tient plus : elles s'installent loin de lui,
/// et mangent sans le menacer.
#[test]
fn nobody_sits_down_against_who_stands_still() {
    let mut s = Stage::face_off(Hunting, 1, &PAIR, 4);
    s.stand_by(20.0);
    s.play(0.3);
    assert!(!s.eats(), "déjà à table");
    // Du côté d'où elles viennent.
    s.players[0].at = place([TABLE[0] - 7.2, TABLE[1]]);
    assert!((6.0..7.0).contains(&s.gap()), "{} m", s.gap());
    let me = s.players[0].at;
    s.forget();
    for _ in 0..(300.0 / DT) as u32 {
        s.tick();
        for beast in s.beasts.iter().filter(|b| b.posture == Posture::Feed) {
            let far = metres(s.bodies[&beast.id].at, me);
            assert!(far > 6.0, "assise à {far} m");
        }
        assert!(s.pressed.is_empty(), "{:?}", s.pressed[0]);
        if !s.is_out() {
            break;
        }
    }
    assert!(!s.is_out() && s.fed.len() == 2, "{:?}", s.fed);
}

/// Les craintives s'arrêtent à leur distance d'écart si elle passe douze mètres ; celles que nous faisons fuir
/// rentrent.
#[test]
fn shy_ones_wait_farther_away() {
    let mut s = Stage::new(Fearful, 0, &THREE);
    // Elles s'écartent à deux fois ce bruit.
    s.players[0].noise_mm = 9_000;
    s.kill_at(TABLE);
    s.play(21.0);
    s.stand_by(2.0);
    let me = s.players[0].at;
    s.until(40.0, "devant nous", |s| s.nearest(me) < 19.0);
    for _ in 0..(20.0 / DT) as u32 {
        s.tick();
        assert!(s.nearest(me) > 16.5 && s.count(Posture::Flee) == 0);
    }
}

/// En Rude, tout le groupe menace.
#[test]
fn a_harsh_game_lets_the_whole_herd_threaten() {
    let most = [Temper::Brisk, Temper::Harsh].map(|temper| {
        let mut s = Stage::drawn(Hunting, 1, &[&THREE], ABSENT, temper, 77);
        s.players[0].day = 1;
        s.kill_at(TABLE);
        s.play(21.0);
        s.stand_by(2.0);
        let count = (0..(40.0 / DT) as u32).map(|_| {
            s.tick();
            s.count(Posture::Threaten)
        });
        count.max()
    });
    assert_eq!(most, [Some(2), Some(3)]);
}

/// Point 5 : nous voilà à plus de quinze mètres, elles mangent sans s'occuper de nous ; revenus, elles
/// lâchent, et menacent de nouveau.
#[test]
fn they_eat_once_we_leave_and_stop_when_we_come_back() {
    let mut s = Stage::face_off(Hunting, 1, &THREE, 1);
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    // À douze mètres, la carcasse est encore à nous.
    s.stand_by(12.0);
    s.play(5.0);
    assert!(!s.eats());
    s.stand_by(20.0);
    s.play(3.0);
    s.forget();
    s.until(20.0, "à table", Stage::eats);
    s.play(4.0);
    assert!(s.pressed.is_empty());
    s.stand_by(3.0);
    s.until(3.0, "levées", |s| !s.eats());
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
}

/// Au gîte, en répit, mort ou dans l'eau, personne ne tient la carcasse.
#[test]
fn who_is_out_of_reach_holds_nothing() {
    for in_water in [false, true] {
        let mut s = Stage::new(Hunting, 1, &PAIR);
        s.kill_at(TABLE);
        s.stand_by(5.0);
        (s.players[0].sheltered, s.players[0].in_water) = (!in_water, in_water);
        s.until(60.0, "à table", Stage::eats);
        assert!(s.pressed.is_empty());
    }
}

/// À deux, c'est la personne la plus proche de la carcasse qui la tient, pas la première de la liste.
#[test]
fn the_nearest_person_holds_the_carcass() {
    let mut s = Stage::new(Hunting, 1, &THREE);
    let friend = Player {
        id: PLAYER - 1,
        day: 1,
        at: place([TABLE[0], TABLE[1] - 2.0]),
        ..s.players[0]
    };
    s.players.push(friend);
    s.kill_at(TABLE);
    s.until(60.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    let gaze = s.beasts.iter().filter(|b| b.posture == Posture::Threaten);
    for gaze in gaze.filter_map(|b| b.gaze) {
        assert!(metres(gaze, friend.at) < 0.1);
    }
    s.play(5.0);
    assert!(!s.eats());
}

/// À la même place, c'est le plus petit numéro : lui seul décide si l'on charge au bout de vingt secondes.
#[test]
fn between_two_as_near_the_smallest_number_holds_it() {
    for (day, friend, charges) in [(1, 4, true), (4, 1, false)] {
        let mut s = Stage::new(Hunting, 1, &THREE);
        s.players[0].day = day;
        s.befriend(place(ABSENT), friend);
        s.kill_at(TABLE);
        s.play(21.0);
        s.stand_by(2.0);
        s.players[1].at = s.players[0].at;
        s.until(40.0, "une menace", |s| s.count(Posture::Threaten) > 0);
        s.play(25.0);
        assert_eq!(s.charged(), charges, "jour {friend}");
    }
}

/// Deux joueurs qui bougent, tour à tour le plus proche : la carcasse reste tenue, et le compte des vingt
/// secondes ne repart pas de zéro.
#[test]
fn two_who_trade_places_are_charged_all_the_same() {
    let mut s = Stage::face_off(Hunting, 1, &THREE, 4);
    s.befriend(place([TABLE[0], TABLE[1] + 3.5]), 4);
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    let start = s.clock;
    while !s.charged() {
        assert!(s.clock - start < 30.0, "toujours pas chargés");
        let (mine, other) = if (s.clock as u32).is_multiple_of(2) {
            (2.0, 3.5)
        } else {
            (3.5, 2.0)
        };
        s.stand_by(mine);
        s.players[1].at = place([TABLE[0], TABLE[1] + other]);
        s.tick();
    }
    assert!(s.clock - start > 19.0, "{} s", s.clock - start);
}

/// Six mètres d'une bête valent pour tout joueur : l'ami qui s'en approche se fait charger, même si c'est nous
/// qui tenons la carcasse.
#[test]
fn a_friend_who_comes_near_is_charged_too() {
    let mut s = Stage::face_off(Territorial, 1, &THREE, 1);
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    let friend = s.beside(s.pressed[s.pressed.len() - 1].1);
    s.befriend(friend, 1);
    s.until(4.0, "la charge", Stage::charged);
    let charge = s.beasts.iter().find(|b| b.posture == Posture::Charge);
    let gaze = charge
        .and_then(|b| b.gaze)
        .expect("elle regarde qui elle charge");
    assert!(metres(gaze, friend) < 0.1);
}

/// Même à plus de quinze mètres de la carcasse, l'ami qui vient contre une bête qui menace se fait charger.
#[test]
fn a_friend_far_from_the_carcass_but_near_her_is_charged_too() {
    let mut s = Stage::face_off(Territorial, 1, &THREE, 1);
    s.until(5.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    // À quatre mètres et demi derrière elle.
    let her = s.bodies[&s.pressed[s.pressed.len() - 1].1].at;
    let by = apart(place(TABLE), her);
    let by = [by.x, by.y].map(|v| v as f32 / 1_000.0);
    let friend = shifted(her, by.map(|v| v * 4.5 / by[0].hypot(by[1])));
    let on = s.carcass.expect("laid").which();
    let gap = s.herds.hunt().edge_gap(friend, on).expect("une table");
    assert!(gap > 15.0, "{gap} m : l'essai ne prouve rien");
    s.befriend(friend, 1);
    s.until(4.0, "la charge", Stage::charged);
    let charge = s.beasts.iter().find(|b| b.posture == Posture::Charge);
    let gaze = charge
        .and_then(|b| b.gaze)
        .expect("elle regarde qui elle charge");
    assert!(metres(gaze, friend) < 0.1);
}

/// Un ami immobile là où le groupe vient s'arrêter : c'est à elles de passer au large, et personne ne charge.
#[test]
fn a_friend_who_stands_still_is_not_charged() {
    let mut s = Stage::with(Territorial, 1, &[&THREE], ABSENT);
    s.players[0].day = 1;
    s.befriend(place([48.0, -1.0]), 1);
    s.kill_at(TABLE);
    s.play(21.0);
    s.stand_by(2.0);
    s.until(40.0, "une menace", |s| s.count(Posture::Threaten) > 0);
    s.play(25.0);
    assert!(s.charges.is_empty() && s.fed.is_empty());
}

/// Une charge lancée va à son terme, même si un autre devient le plus proche de la carcasse.
#[test]
fn a_charge_is_not_given_up_for_who_comes_nearer() {
    let mut s = Stage::face_off(Hunting, 1, &THREE, 4);
    s.until(35.0, "la charge", Stage::charged);
    s.befriend(place([TABLE[0], TABLE[1] + 1.0]), 4);
    let strikes = |s: &Stage| s.beasts.iter().any(|b| b.strikes);
    s.until(4.0, "le coup", strikes);
}

// ---------------------------------------------------------------- ce qui dure

/// Dérangé par un bruit de course, un groupe craintif s'enfuit : sa sortie est finie.
#[test]
fn a_herd_that_flees_does_not_come_back() {
    let mut s = Stage::new(Fearful, 0, &THREE);
    s.kill_at(TABLE);
    s.until(60.0, "à table", Stage::eats);
    s.play(2.0);
    s.stand_by(20.0);
    s.players[0].noise_mm = RUN;
    s.until(3.0, "la fuite", |s| s.count(Posture::Flee) == 3);
    s.players[0].at = place(ABSENT);
    s.players[0].noise_mm = STILL;
    s.forget();
    s.until(400.0, "rentrées", |s| !s.is_out());
    s.play(30.0);
    assert!(s.fed.is_empty() && !s.is_out());
}

/// Un joueur bruyant reste sur le chemin du retour d'un groupe craintif : au troisième essai au plus, il y
/// renonce. Pas d'allers et retours sans fin, même si la carcasse est vide.
#[test]
fn a_shy_herd_gives_up_going_home_past_who_stays() {
    for emptied in [false, true] {
        let mut s = Stage::new(Fearful, 0, &THREE);
        s.kill_at(TABLE);
        s.until(60.0, "à table", Stage::eats);
        if emptied {
            s.empty();
        }
        (s.players[0].at, s.players[0].noise_mm) = (place([30.0, 0.0]), 9_000);
        let (mut flights, mut fled) = (0, false);
        for _ in 0..(400.0 / DT) as u32 {
            s.tick();
            let flees = s.count(Posture::Flee) > 0;
            flights += u32::from(flees && !fled);
            fled = flees;
            if !s.is_out() {
                break;
            }
        }
        let told = format!("vidée : {emptied}, {flights} fuites");
        assert!(!s.is_out(), "{told}, toujours dehors");
        assert!((1..=3).contains(&flights), "{told}");
    }
}

/// Carcasse vidée, et le chemin du retour coupé (ici, des corps qui n'avancent pas) : après trois essais, la
/// sortie d'un groupe plus fort finit là où il est, et la trêve avec elle.
#[test]
fn a_herd_cut_off_from_home_ends_its_truce() {
    let mut s = Stage::new(Hunting, 1, &PAIR);
    s.kill_at(TABLE);
    s.until(60.0, "à table", Stage::eats);
    s.empty();
    s.play(1.0);
    let stuck: Vec<(u32, Vec2)> = s.bodies.iter().map(|(id, b)| (*id, b.at)).collect();
    for _ in 0..(500.0 / DT) as u32 {
        if !s.is_out() {
            break;
        }
        s.tick();
        for (id, at) in &stuck {
            s.bodies.get_mut(id).expect("éveillée").at = *at;
        }
    }
    assert!(!s.is_out(), "toujours en trêve");
    assert!(s.nearest(STAGE) > 40.0, "rentrées : l'essai ne prouve rien");
}

/// Un joueur immobile en travers du chemin, à l'aller puis au retour : chacune le contourne.
#[test]
fn nobody_shoves_who_stands_in_the_way() {
    let mut s = Stage::new(Hunting, 1, &THREE);
    s.kill_at(TABLE);
    s.until(30.0, "parties", Stage::is_out);
    s.players[0].at = place([30.0, 0.3]);
    let me = s.players[0].at;
    let mut least = f32::MAX;
    for _ in 0..(300.0 / DT) as u32 {
        s.tick();
        least = least.min(s.nearest(me));
        if !s.is_out() {
            break;
        }
    }
    assert!(!s.is_out() && s.fed.len() == 3, "{:?}", s.fed);
    // Corps contre corps, elles seraient à un mètre de lui.
    assert!(least > 1.8, "{least} m");
}

/// Un groupe que nous avons fait saigner ce jour-là ne sort pas ; sans cette morsure, il sortirait.
#[test]
fn a_herd_that_bled_today_stays_home() {
    for bled in [false, true] {
        let mut s = Stage::new(Hunting, 1, &PAIR);
        if bled {
            let (_, outcome) = s.bite(s.first).expect("mordue");
            assert_eq!(outcome, Outcome::Wounded);
            s.players[0].at = place(ABSENT);
        }
        s.play(60.0);
        s.kill_at(TABLE);
        let mut out = false;
        for _ in 0..(60.0 / DT) as u32 {
            s.tick();
            out |= s.is_out();
        }
        assert_eq!(out, !bled);
    }
}

/// Tué jusqu'au dernier, un groupe n'est plus en sortie.
#[test]
fn a_herd_killed_to_the_last_is_no_longer_out() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]]);
    s.kill_at(TABLE);
    s.until(30.0, "partie", Stage::is_out);
    s.play(3.0);
    let by = apart(STAGE, s.bodies[&s.first].at);
    let at = [by.x, by.y].map(|v| v as f32 / 1_000.0);
    s.lay(s.first, 0, at, MASS);
    s.play(1.0);
    assert!(!s.is_out());
}

/// Endormi en plein repas, un groupe n'oublie ni la carcasse, ni ce qu'il a déjà mangé ; vidée pendant son
/// sommeil, il rentre.
#[test]
fn sleep_forgets_nothing() {
    for emptied in [false, true] {
        let mut s = Stage::new(Hunting, 1, &PAIR);
        s.kill_at(TABLE);
        s.until(60.0, "à table", Stage::eats);
        s.until(20.0, "une bouchée", |s| s.grams() < 200_000);
        s.players[0].at = place([60.0, 200.0]);
        s.play(1.0);
        assert!(s.beasts.is_empty(), "toujours éveillées");
        let left = s.grams();
        s.play(10.0);
        assert_eq!(s.grams(), left, "elles mangent en dormant");
        if emptied {
            s.empty();
        }
        s.forget();
        s.players[0].at = place([60.0, 100.0]);
        s.play(1.0);
        assert_eq!(s.beasts.len(), 2, "pas réveillées");
        if emptied {
            s.until(120.0, "rentrées", |s| s.farthest(STAGE) < 16.0);
            assert!(s.fed.is_empty());
        } else {
            s.until(20.0, "de retour à table", Stage::eats);
            s.until(200.0, "rentrées", |s| s.farthest(STAGE) < 16.0);
            let eaten = 200_000 - s.grams();
            let most = 2 * (FULL + MOST_BITE);
            assert!((2 * FULL..=most).contains(&eaten), "{eaten} g");
        }
    }
}

/// Un groupe qui s'endort les dents dans la chair lâche à l'instant, et cela se lit dans les fins de l'image :
/// sans corps, rien d'autre ne finirait sa prise, et elle mangerait de loin.
#[test]
fn a_herd_that_falls_asleep_lets_go() {
    let mut s = Stage::new(Hunting, 1, &PAIR);
    s.kill_at(TABLE);
    let holds = |s: &Stage| s.herds.hunt().grips().next().is_some();
    s.until(60.0, "des dents qui tiennent", holds);
    let held: Vec<u32> = s.herds.hunt().grips().map(|grip| grip.grip_no).collect();
    let left = s.grams();
    s.players[0].at = place([60.0, 200.0]);
    s.until(0.5, "endormies", |s| s.beasts.is_empty());
    assert!(!holds(&s), "elles tiennent en dormant");
    for no in held {
        let end = s.herds.ends().iter().find(|end| end.grip_no == no);
        let fate = end.expect("une fin").fate;
        assert!(matches!(fate, Fate::LetGo { .. }), "{fate:?}");
    }
    s.play(10.0);
    assert_eq!(s.grams(), left, "elles mangent en dormant");
}

/// Rentré de sa sortie, un groupe endormi puis réveillé le même jour ne ressort pas.
#[test]
fn sleep_does_not_give_a_second_outing() {
    let mut s = Stage::new(Hunting, 0, &PAIR);
    s.kill_at(TABLE);
    s.until(60.0, "à table", Stage::eats);
    s.until(300.0, "rentrées", |s| !s.is_out());
    s.players[0].at = place([60.0, 250.0]);
    s.play(1.0);
    assert!(s.beasts.is_empty(), "toujours éveillées");
    s.players[0].at = place([60.0, 100.0]);
    s.play(1.0);
    assert_eq!(s.beasts.len(), 2, "pas réveillées");
    s.forget();
    for _ in 0..(40.0 / DT) as u32 {
        s.tick();
        assert!(!s.is_out());
    }
    assert!(s.fed.is_empty() && s.grams() > 100_000);
}

/// La règle entière, jouée : nous gardons la carcasse, reculons, partons, revenons, reculons, puis mordons.
/// Toute sortie finit, et une seule ; [`Stage::tick`] vérifie l'annonce de chaque charge, une seule charge des
/// vingt secondes à la fois, et aucune course au-delà de quinze mètres avant la morsure.
#[test]
fn the_whole_rule_played() {
    for (temperament, gap) in [
        (Hunting, 1),
        (Territorial, 1),
        (Hunting, 0),
        (Territorial, 0),
        (Territorial, -1),
        (Fearful, 0),
    ] {
        for seed in 1..=4 {
            let told = format!("{temperament:?} {gap}, graine {seed}");
            let mut rng = Rng::new(seed);
            let mut s = Stage::drawn(temperament, gap, &[&THREE], ABSENT, Temper::Brisk, seed);
            s.kill_at(TABLE);
            s.until(30.0, "parties", Stage::is_out);
            s.strict = true;
            s.stand_by(25.0);
            let hold = rng.range(20, 45) as f32 / 10.0;
            // Le temps que le groupe arrive, puis celui d'une charge.
            s.walk([TABLE[0], -hold], 15.0 + rng.range(24, 28) as f32);
            // Puis nous allons voir de près l'une de celles qui menacent : chacune qui l'ose charge.
            let threatens = s.beasts.iter().find(|b| b.posture == Posture::Threaten);
            if let Some(id) = threatens.map(|b| b.id) {
                s.come_near(id);
                s.play(4.0);
            }
            if gap >= 0 && temperament != Fearful {
                assert!(!s.charges.is_empty(), "{told} : aucune charge");
            }
            for (least, most, seconds) in [(45, 75, 4), (170, 260, 18), (20, 45, 20), (60, 140, 6)]
            {
                let far = rng.range(least, most) as f32 / 10.0;
                let aside = rng.range(-20, 20) as f32 / 10.0;
                s.walk(
                    [TABLE[0] + aside, -far],
                    rng.range(seconds / 2, seconds) as f32,
                );
            }
            if gap < 0 || temperament == Fearful {
                assert!(s.pressed.is_empty(), "{told}");
            }
            let me = s.players[0].at;
            let near = s
                .bodies
                .iter()
                .min_by(|a, b| metres(a.1.at, me).total_cmp(&metres(b.1.at, me)));
            let near = *near.expect("une bête").0;
            if s.is_out() && s.herds.can_bite(PLAYER) {
                let bite = s.bite(near);
                assert!(bite.is_none_or(|(_, outcome)| outcome == Outcome::Wounded));
                s.play(3.0);
            }
            s.players[0].at = place(ABSENT);
            for _ in 0..(600.0 / DT) as u32 {
                if !s.is_out() {
                    break;
                }
                s.tick();
            }
            assert!(!s.is_out(), "{told} : jamais rentrées");
            for _ in 0..(30.0 / DT) as u32 {
                s.tick();
                assert!(!s.is_out(), "{told} : ressorties");
            }
        }
    }
}

/// La même scène à 30, 60 et 144 images par seconde : la charge vient au même moment, et le repas est le même.
#[test]
fn the_scene_is_the_same_at_every_frame_rate() {
    for rate in [30.0, 60.0, 144.0] {
        let mut s = Stage::new(Hunting, 1, &THREE);
        s.dt = 1.0 / rate;
        s.kill_at(TABLE);
        s.play(21.0);
        s.stand_by(2.0);
        s.until(40.0, "une menace", |s| s.count(Posture::Threaten) > 0);
        let charge = s.until(30.0, "la charge", Stage::charged);
        // Vingt secondes, le temps d'arrêt, l'annonce.
        assert!((21.5..24.0).contains(&charge), "{rate} : {charge} s");
        s.strict = true;
        s.stand_by(20.0);
        s.until(20.0, "à table", Stage::eats);
        s.until(300.0, "rentrées", |s| !s.is_out());
        let eaten = 200_000 - s.grams();
        let most = 3 * (FULL + MOST_BITE);
        assert!((3 * FULL..=most).contains(&eaten), "{rate} : {eaten} g");
    }
}

/// Même graine, mêmes gestes : au bit près.
#[test]
fn the_same_seed_gives_the_same_feast() {
    let run = || {
        let mut s = Stage::face_off(Hunting, 1, &THREE, 4);
        let mut told = Vec::new();
        for k in 0..(60.0 / DT) as u32 {
            if k == (30.0 / DT) as u32 {
                s.stand_by(20.0);
            }
            s.tick();
            told.push(s.beasts.clone());
        }
        (told, s.grams())
    };
    let (one, two) = (run(), run());
    assert!(one == two, "deux passages différents");
    assert!(one.1 < 200_000, "personne n'a mangé");
}
