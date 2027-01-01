//! Les bêtes répondent aux morsures (spec 026, règles 21 à 25, 27, 29 à 31 et 40) : des corps d'essai
//! simples, la vraie règle des corps et la vraie conduite.

use core_sim::fauna::{Diet, Fauna, Province, Temperament};
use core_sim::herds::{
    apart, is_player, squares_around, Beast, Bodies, Body, Build, Group, Herds, Load, Player,
    Posture, Terrain, PLAYER,
};
use core_sim::hunt::{Bite, Carcass, Feeder, Outcome, Shape, Sight};
use core_sim::planet::WIDTH_MM;
use core_sim::shore::Temper;
use core_sim::Vec2;
use creature_core::carrion::{three_bones, Mouth, MouthShape};
use std::collections::{BTreeMap, BTreeSet};
use std::f32::consts::{FRAC_PI_2, PI, TAU};
use std::sync::Arc;

use Temperament::{Fearful, Hunting, Sociable, Territorial};

const DT: f32 = 1.0 / 30.0;
const STILL: i32 = 4_000;
const WALK: i32 = 8_000;
const RUN: i32 = 25_000;
const CROUCHED: i32 = 2_000;
const STAGE: Vec2 = Vec2 {
    x: 20_000_000,
    y: 16_000_000,
};
/// Pointe du joueur, en m/s, et le temps qu'il la tient : le corps de départ (15 à 19 kg).
const TOP: f32 = 8.0;
const BREATH: f32 = 30.0;

type Ground = fn(f32, f32) -> f32;

/// Hauteur en mètres à (x, z) mètres de `STAGE` ; l'eau est au niveau 0.
struct Land(Ground);

impl Terrain for Land {
    fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        let [x, z] = [x - i64::from(STAGE.x), y - i64::from(STAGE.y)].map(|v| v as f32 / 1_000.0);
        ((self.0)(x, z) * 1_000.0).round() as i32
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        -self.height_mm(x, y)
    }
}

fn flat(_: f32, _: f32) -> f32 {
    2.0
}

fn place([x, z]: [f32; 2]) -> Vec2 {
    shifted(STAGE, [x, z])
}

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

fn heading_to(a: Vec2, b: Vec2) -> f32 {
    let [x, z] = offset(a, b);
    x.atan2(z)
}

fn turn(from: f32, to: f32) -> f32 {
    (to - from + PI).rem_euclid(TAU) - PI
}

fn presses(posture: Posture) -> bool {
    matches!(posture, Posture::Threaten | Posture::Charge | Posture::Hunt)
}

/// Un corps d'essai, du joueur ou d'une bête.
#[derive(Clone, Copy, Debug)]
struct Puppet {
    at: Vec2,
    heading: f32,
    speed: f32,
    wall: [f32; 2],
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
            wall: [0.0; 2],
            posture: Posture::Graze,
            warned: 0.0,
        }
    }

    fn body(&self, id: u32, land: &mut Land) -> Body {
        let mine = is_player(id);
        let pick = |me: f32, it: f32| if mine { me } else { it };
        let way = [self.heading.sin(), self.heading.cos()];
        Body {
            id,
            at: self.at,
            heading: self.heading,
            speed: self.speed,
            drift: [0.0; 2],
            will: way.map(|v| v * self.speed),
            front: pick(0.6, 0.7),
            back: pick(0.5, 0.6),
            girth: 0.25,
            radius: pick(0.6, 0.7),
            feet: land.height_mm(self.at.x.into(), self.at.y.into()) as f32 / 1_000.0,
            lift: 0.0,
            tall: pick(0.8, 0.9),
            mass: pick(18.0, 20.0),
            leg: pick(0.5, 0.6),
            wall: self.wall,
            aloft: false,
            fixed: self.posture == Posture::Down,
            housed: false,
        }
    }

    /// Tourne et accélère comme un corps de cette patte, vers ce cap et cette vitesse.
    fn steer(&mut self, heading: f32, speed: f32, delta: f32) {
        let limit = (1.9 / 0.6_f32.sqrt()).min(6.9 / self.speed.max(0.5)) * delta;
        let error = turn(self.heading, heading);
        self.heading += error.clamp(-limit, limit);
        let speed = speed * (1.15 - error.abs() / 1.7).clamp(0.12, 1.0);
        self.speed += (speed - self.speed).clamp(-10.0 * delta, 10.0 * delta);
    }
}

struct Stage {
    herds: Herds,
    rule: Bodies,
    land: Land,
    player: Player,
    me: Puppet,
    bodies: BTreeMap<u32, Puppet>,
    beasts: Vec<Beast>,
    bites: Vec<Bite>,
    sprint: f32,
    delta: f32,
    /// Personne ne bouge : seule la règle avance.
    pinned: bool,
    first: u32,
    group: Group,
    /// Un second joueur, qui ne bouge que si l'essai le déplace.
    friend: Option<(Player, Puppet)>,
    /// Nous voilà à tant de mètres du sol, en vol ou d'un bond.
    lift: f32,
    aloft: bool,
    /// Ce que leur museau dépasse d'ordinaire, en mètres.
    snout: f32,
}

impl Stage {
    /// `places` : un groupe de l'espèce 0, en mètres depuis `STAGE` ; nous, à 40 m à l'est.
    fn new(temperament: Temperament, gap: i32, places: &[[f32; 2]], ground: Ground) -> Self {
        Self::with(temperament, gap, places, ground, 8.0, 77)
    }

    fn with(
        temperament: Temperament,
        gap: i32,
        places: &[[f32; 2]],
        ground: Ground,
        sprint: f32,
        seed: u64,
    ) -> Self {
        Self::paced(
            Temper::Brisk,
            temperament,
            gap,
            places,
            ground,
            sprint,
            seed,
        )
    }

    /// `temper` : l'allure de la partie.
    fn paced(
        temper: Temper,
        temperament: Temperament,
        gap: i32,
        places: &[[f32; 2]],
        ground: Ground,
        sprint: f32,
        seed: u64,
    ) -> Self {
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
            Diet::Grazer
        };
        let mut herds = Herds::new(&fauna, 0, temper, Load::default());
        let center = Player {
            at: STAGE,
            day: 4,
            ..Player::default()
        };
        for square in herds.lacking(&[center]) {
            herds.lay(square, None);
        }
        let square = squares_around(STAGE, 0)[0].1;
        let group = Group {
            id: square,
            species: 0,
            seed,
            at: STAGE,
            places: places.iter().map(|at| place(*at)).collect(),
            instead: vec![],
            sheltered: false,
            stays: false,
        };
        let first = group.beast(0).0;
        herds.lay(square, Some(group.clone()));
        let build = Build {
            leg: 0.6,
            sprint,
            radius: 0.7,
            mass_g: 24_000,
        };
        herds.embody(0, build);
        let me = Puppet::new(place([40.0, 0.0]), -FRAC_PI_2);
        let mut stage = Self {
            herds,
            rule: Bodies::default(),
            land: Land(ground),
            player: Player {
                at: me.at,
                radius_mm: 600,
                noise_mm: STILL,
                day: 4,
                ..Player::default()
            },
            me,
            bodies: BTreeMap::new(),
            beasts: Vec::new(),
            bites: Vec::new(),
            sprint,
            delta: DT,
            pinned: false,
            first,
            group,
            friend: None,
            lift: 0.0,
            aloft: false,
            snout: 0.0,
        };
        stage.tick();
        assert_eq!(stage.beasts.len(), places.len());
        // Rangées là où l'essai les veut, tournées vers le sud.
        for (rank, at) in places.iter().enumerate() {
            stage.put(rank as u32, *at, 0.0, 0.0);
        }
        stage
    }

    fn put(&mut self, rank: u32, at: [f32; 2], heading: f32, speed: f32) {
        let body = self.bodies.get_mut(&(self.first + rank)).expect("awake");
        (body.at, body.heading, body.speed) = (place(at), heading, speed);
    }

    /// Une image, dans l'ordre du pont : les corps, ce que la règle en voit, la conduite.
    fn tick(&mut self) {
        let mut me = self.me.body(PLAYER, &mut self.land);
        (me.feet, me.lift, me.aloft) = (me.feet + self.lift, self.lift, self.aloft);
        let mut all = vec![me];
        for (id, body) in &self.bodies {
            let mut body = body.body(*id, &mut self.land);
            body.front += self.snout;
            all.push(body);
        }
        if let Some((friend, puppet)) = &self.friend {
            all.push(puppet.body(friend.id, &mut self.land));
        }
        let strides = (self.rule.part(self.delta, &all, &mut self.land)).to_vec();
        if !self.pinned {
            for stride in strides {
                if stride.id == PLAYER {
                    self.me.at = shifted(self.me.at, stride.by);
                } else if let Some(body) = self.bodies.get_mut(&stride.id) {
                    body.at = shifted(body.at, stride.by);
                }
            }
        }
        self.herds.see(&self.rule);
        for (id, body) in &self.bodies {
            self.herds.moved(*id, body.at, body.heading, body.speed);
        }
        self.player.at = self.me.at;
        let mut players = vec![self.player];
        if let Some((friend, puppet)) = &mut self.friend {
            friend.at = puppet.at;
            players.push(*friend);
        }
        let told = (self.herds).step(self.delta, &players, &mut self.land);
        self.beasts = told.to_vec();
        self.bites.extend(self.herds.bites());
        let told = &self.beasts;
        self.bodies.retain(|id, _| told.iter().any(|b| b.id == *id));
        for beast in told {
            let body = (self.bodies.entry(beast.id))
                .or_insert_with(|| Puppet::new(beast.at, beast.heading));
            // Règle 23 : aucun coup sans 1,5 s d'annonce ininterrompue.
            let rushes = |posture: Posture| presses(posture) && posture != Posture::Threaten;
            if beast.strikes || (rushes(beast.posture) && !rushes(body.posture)) {
                let ready = rushes(body.posture) || body.warned >= 1.5;
                assert!(ready, "{beast:?} après {} s", body.warned);
            }
            let warns = beast.posture == Posture::Threaten;
            body.warned = if warns { body.warned + self.delta } else { 0.0 };
            body.posture = beast.posture;
            if beast.posture == Posture::Down {
                (body.at, body.heading, body.speed) = (beast.at, beast.heading, 0.0);
            } else if !self.pinned {
                body.steer(beast.heading, beast.pace * self.sprint, self.delta);
            }
        }
    }

    fn play(&mut self, seconds: f32) {
        for _ in 0..(seconds / self.delta).round() as u32 {
            self.tick();
        }
    }

    fn hold(&mut self, seconds: f32) {
        self.pinned = true;
        self.play(seconds);
        self.pinned = false;
    }

    /// Vrai si l'une de ces images montre ceci.
    fn shows(&mut self, seconds: f32, what: impl Fn(&Beast) -> bool) -> bool {
        let mut shown = false;
        for _ in 0..(seconds / self.delta).round() as u32 {
            self.tick();
            shown |= self.beasts.iter().any(&what);
        }
        shown
    }

    fn beast(&self, rank: u32) -> Option<&Beast> {
        self.beasts.iter().find(|b| b.id == self.first + rank)
    }

    /// Nous voilà à un mètre du flanc de cette bête, à sa gauche (1) ou à sa droite (-1), et l'on
    /// mord ; tout reste en place jusqu'au contact.
    fn bite(&mut self, rank: u32, side: f32) -> Outcome {
        let bite = self.snap_at(rank, side);
        assert_eq!((bite.by, bite.on), (PLAYER, Some(self.first + rank)));
        bite.outcome
    }

    /// La même, qu'elle porte ou non.
    fn snap_at(&mut self, rank: u32, side: f32) -> Bite {
        let id = self.first + rank;
        let prey = self.bodies[&id];
        let left = [prey.heading.cos(), -prey.heading.sin()];
        self.me.at = shifted(prey.at, left.map(|v| v * side));
        self.me.heading = heading_to(self.me.at, prey.at);
        self.me.speed = 0.0;
        assert!(self.herds.bite(PLAYER), "gueule pas prête");
        self.bites.clear();
        self.pinned = true;
        for _ in 0..(0.5 / self.delta) as u32 {
            self.tick();
            if let Some(bite) = self.bites.first() {
                self.pinned = false;
                return *bite;
            }
        }
        panic!("la gueule ne s'est pas fermée");
    }

    fn kill(&mut self, rank: u32, side: f32) -> Carcass {
        self.herds.hunt_mut().set_deadly(true);
        assert_eq!(self.bite(rank, side), Outcome::Wounded);
        self.hold(2.2);
        assert_eq!(self.bite(rank, side), Outcome::Killed);
        let id = self.first + rank;
        assert_eq!(self.herds.species_of(id), Some(0));
        let mut laid = self.herds.hunt().carcasses();
        *laid.find(|c| c.id == id).expect("a carcass")
    }

    /// Une autre gueule mord, sans que rien ne bouge.
    fn bite_by(&mut self, by: u32) -> Bite {
        assert!(self.herds.bite(by), "gueule pas prête");
        self.bites.clear();
        self.hold(0.5);
        assert_eq!(self.bites.len(), 1);
        self.bites[0]
    }

    fn any(&self, what: impl Fn(&Beast) -> bool) -> bool {
        self.beasts.iter().any(what)
    }

    /// Le temps que la première, blessée, ait chargé et porté son coup.
    fn wait_for_the_blow(&mut self) {
        let first = self.first;
        for _ in 0..(12.0 / DT) as u32 {
            self.tick();
            if self.any(|b| b.id == first && b.strikes) {
                return;
            }
        }
        panic!("elle n'a pas chargé");
    }

    /// Nous voilà à tant de mètres à l'est de la bête la plus avancée.
    fn keep_ahead(&mut self, metres: f32) {
        let far = |body: &Puppet| offset(STAGE, body.at)[0];
        let first = self.bodies.values().map(far).fold(f32::MIN, f32::max);
        self.me = Puppet::new(place([first + metres, 4.0]), -FRAC_PI_2);
    }

    /// Nous voilà à tant de mètres à l'est de cette bête.
    fn stand_off(&mut self, rank: u32, metres: f32) {
        let at = self.bodies[&(self.first + rank)].at;
        self.me = Puppet::new(shifted(at, [metres, 0.0]), -FRAC_PI_2);
    }
}

// ---------------------------------------------------------------- la plaie

/// Point 12 de T1 : le reste du temps se garde d'une image à l'autre.
#[test]
fn a_wound_closes_after_a_minute_at_any_frame_rate() {
    for rate in [30.0, 60.0, 144.0] {
        let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
        s.delta = 1.0 / rate;
        assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
        s.stand_off(0, 60.0);
        let (mut images, mut fastest) = (0, 0.0_f32);
        while s.herds.hunt().is_wounded(s.first, 0) {
            assert!(s.beasts[0].wounded);
            fastest = fastest.max(s.beasts[0].pace);
            s.tick();
            images += 1;
            assert!(
                images < 100 * rate as u32,
                "{rate} images/s : elle ne guérit pas"
            );
        }
        let lasted = images as f32 / rate;
        assert!(
            (59.8..60.2).contains(&lasted),
            "{rate} images/s : {lasted} s"
        );
        // Règle 21 : un cinquième d'allure en moins.
        assert!(fastest <= 0.8, "{fastest}");
        s.tick();
        assert!(!s.beasts[0].wounded);
    }
}

#[test]
fn while_death_is_off_a_second_bite_only_opens_the_wound_again() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
    assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
    s.hold(1.0);
    assert_eq!(s.bite(0, 1.0), Outcome::Struggled);
    s.hold(1.5);
    assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
    assert!(s.beasts[0].posture != Posture::Down);
    assert_eq!(s.herds.hunt().carcasses().count(), 0);
}

// ---------------------------------------------------------------- sa réponse

/// Règle 23 : à -1 et 0, elle s'annonce, charge une fois, puis fuit tant que la plaie est ouverte.
#[test]
fn a_wounded_beast_charges_once_then_flees() {
    for (temperament, gap) in [
        (Territorial, 0),
        (Territorial, -1),
        (Hunting, 0),
        (Hunting, -1),
        (Sociable, 0),
    ] {
        let told = format!("{temperament:?} {gap}");
        let mut s = Stage::new(temperament, gap, &[[0.0, 0.0]], flat);
        assert_eq!(s.bite(0, 1.0), Outcome::Wounded, "{told}");
        s.stand_off(0, 5.0);
        s.player.noise_mm = WALK;
        let (mut charges, mut strikes, mut was) = (0, 0, s.beasts[0].posture);
        for _ in 0..(12.0 / DT) as u32 {
            s.tick();
            let beast = s.beasts[0];
            charges += u32::from(beast.posture == Posture::Charge && was != Posture::Charge);
            strikes += u32::from(beast.strikes);
            was = beast.posture;
        }
        assert_eq!((charges, strikes), (1, 1), "{told}");
        // Son coup nous a blessés, et il fait nuit : elle ne vient pas finir ce qu'elle a commencé.
        s.player.wounded = true;
        for (far, night) in [(20.0, false), (30.0, false), (12.0, true), (17.0, true)] {
            s.player.night = night;
            s.stand_off(0, far);
            let back = s.shows(3.0, |b| b.comes || presses(b.posture));
            assert!(!back, "{told}, à {far} m, nuit : {night}");
        }
        (s.player.wounded, s.player.night) = (false, false);
        // Même perdue de vue un moment, sa charge est faite : elle ne sait plus que fuir.
        s.stand_off(0, 65.0);
        s.play(1.0);
        s.stand_off(0, 5.0);
        let mut fled = false;
        for _ in 0..(3.0 / DT) as u32 {
            s.tick();
            assert!(!presses(s.beasts[0].posture), "{told}");
            fled |= s.beasts[0].posture == Posture::Flee;
        }
        assert!(fled, "{told}");
    }
}

#[test]
fn a_fearful_or_much_weaker_one_only_flees() {
    for (temperament, gap) in [(Fearful, 0), (Fearful, 1), (Territorial, -2), (Hunting, -2)] {
        let mut s = Stage::new(temperament, gap, &[[0.0, 0.0], [3.0, 3.0]], flat);
        assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
        let pressed = s.shows(2.0, |b| presses(b.posture));
        assert!(!pressed, "{temperament:?} {gap}");
        assert_eq!(s.beast(0).map(|b| b.posture), Some(Posture::Flee));
    }
}

/// Règle 22 : ni plaie ni ralentissement, mais elle répond.
#[test]
fn a_much_stronger_one_feels_nothing_and_answers() {
    for temperament in [Territorial, Hunting] {
        let mut s = Stage::new(temperament, 2, &[[0.0, 0.0]], flat);
        s.herds.hunt_mut().set_deadly(true);
        assert_eq!(s.bite(0, 1.0), Outcome::Slipped);
        s.hold(1.0);
        assert_eq!(s.bite(0, 1.0), Outcome::Slipped);
        s.stand_off(0, 14.0);
        let mut fastest = 0.0_f32;
        for _ in 0..(4.0 / DT) as u32 {
            s.tick();
            assert!(!s.beasts[0].wounded);
            if s.beasts[0].posture >= Posture::Charge {
                fastest = fastest.max(s.beasts[0].pace);
            }
        }
        assert!(fastest > 0.85, "{temperament:?} : {fastest}");
    }
}

/// Règle 24 : à 15 m au plus, et d'écart 0 au moins.
#[test]
fn neighbours_help_from_fifteen_metres_and_never_more_than_two_press() {
    for (gap, far, helps) in [(0, 14.0, true), (0, 16.0, false), (-1, 5.0, false)] {
        let mut s = Stage::new(Hunting, gap, &[[0.0, 0.0], [0.0, far]], flat);
        assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
        let other = s.first + 1;
        let helped = s.shows(3.0, |b| b.id == other && presses(b.posture));
        assert_eq!(helped, helps, "écart {gap}, à {far} m");
    }
    let five = [
        [0.0, 0.0],
        [4.0, 4.0],
        [-4.0, 4.0],
        [4.0, -4.0],
        [-4.0, -4.0],
    ];
    let mut s = Stage::new(Hunting, 0, &five, flat);
    assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
    let mut most = 0;
    for _ in 0..(8.0 / DT) as u32 {
        s.tick();
        most = most.max(s.beasts.iter().filter(|b| presses(b.posture)).count());
    }
    assert_eq!(most, 2);
}

/// Règle 24 : la mort d'une des leurs les fait fuir ensemble, sauf celles qui nous dominent.
#[test]
fn a_death_scatters_the_weak_and_angers_the_strong() {
    let four = [[0.0, 0.0], [4.0, 4.0], [-4.0, 4.0], [4.0, -4.0]];
    // Des craintives qui nous tolèrent : au calme à cinq mètres de nous, seule la mort les disperse.
    let mut s = Stage::new(Fearful, 1, &four, flat);
    s.herds.set_trust(0, 50);
    s.herds.hunt_mut().set_deadly(true);
    assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
    s.stand_off(0, 70.0);
    s.play(25.0);
    s.stand_off(0, 5.0);
    let stirred = s.shows(2.0, |b| presses(b.posture) || b.posture == Posture::Flee);
    assert!(!stirred, "déjà inquiètes avant la mort");
    assert_eq!(s.bite(0, 1.0), Outcome::Killed);
    let mut fled = BTreeSet::new();
    for _ in 0..(1.5 / DT) as u32 {
        s.tick();
        fled.extend((s.beasts.iter()).filter_map(|b| (b.posture == Posture::Flee).then_some(b.id)));
    }
    assert_eq!(fled.len(), 3);

    for (temperament, gap) in [(Hunting, 0), (Territorial, 0), (Hunting, -1), (Fearful, 0)] {
        let mut s = Stage::new(temperament, gap, &four, flat);
        s.kill(0, 1.0);
        let mut fled = BTreeSet::new();
        for _ in 0..(1.5 / DT) as u32 {
            s.tick();
            for beast in &s.beasts {
                assert!(!presses(beast.posture), "{temperament:?} {gap}");
                if beast.posture == Posture::Flee {
                    fled.insert(beast.id);
                }
            }
        }
        assert_eq!(fled.len(), 3, "{temperament:?} {gap}");
    }
    // Des territoriales qui nous dominent : à plus de six mètres, d'elles-mêmes, elles menacent sans
    // charger. Seule la mort d'une des leurs les lance.
    let far_off = [[0.0, 0.0], [0.0, 10.0], [-10.0, 0.0]];
    let charges = |kills: bool| {
        let mut s = Stage::new(Territorial, 1, &far_off, flat);
        s.herds.hunt_mut().set_deadly(true);
        assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
        s.stand_off(0, 120.0);
        s.play(25.0);
        assert!(!s.shows(2.0, |b| presses(b.posture)));
        for (rank, at) in far_off.iter().enumerate() {
            s.put(rank as u32, *at, 0.0, 0.0);
        }
        if kills {
            assert_eq!(s.bite(0, 1.0), Outcome::Killed);
        } else {
            // La blessée n'est plus là, et nous sommes où nous l'aurions tuée.
            s.put(0, [0.0, 60.0], 0.0, 0.0);
            s.me = Puppet::new(place([1.0, 0.0]), -FRAC_PI_2);
        }
        let first = s.first;
        s.shows(2.5, |b| b.id != first && b.posture == Posture::Charge)
    };
    assert!(charges(true) && !charges(false));
}

/// Règle 25 : au gîte et dans l'eau, l'attaque n'ouvre aucun droit de charger.
#[test]
fn a_refuge_holds_even_after_an_attack() {
    for (temperament, gap, sheltered) in [
        (Hunting, 0, true),
        (Hunting, 0, false),
        (Territorial, 0, true),
        (Territorial, 0, false),
        (Hunting, 1, true),
        (Hunting, 1, false),
        (Territorial, 1, true),
        (Territorial, 1, false),
        // L'eau n'arrête pas les plus fortes ; le gîte, si.
        (Hunting, 2, true),
        (Territorial, 2, true),
    ] {
        let told = format!("{temperament:?} {gap}, au gîte : {sheltered}");
        let mut s = Stage::new(temperament, gap, &[[0.0, 0.0]], flat);
        let _ = s.bite(0, 1.0);
        (s.player.sheltered, s.player.in_water) = (sheltered, !sheltered);
        let mut threatened = false;
        for _ in 0..(9.0 / DT) as u32 {
            s.tick();
            let beast = s.beasts[0];
            let rushes = matches!(beast.posture, Posture::Charge | Posture::Hunt);
            assert!(!beast.strikes && !rushes, "{told}");
            threatened |= beast.posture == Posture::Threaten;
        }
        // Une territoriale plus forte menace encore, sans plus.
        assert_eq!(threatened, temperament == Territorial && gap > 0, "{told}");
    }
}

/// Règle 20 : ni du gîte, ni de l'eau, ni en vol, même si l'on y entre après avoir appuyé.
#[test]
fn nothing_is_bitten_from_a_refuge_nor_in_flight() {
    let cases: [fn(&mut Stage); 3] = [
        |s| s.player.sheltered = true,
        |s| s.player.in_water = true,
        // Assez bas pour mordre d'un bond : c'est bien le vol qui l'empêche.
        |s| (s.lift, s.aloft) = (0.4, true),
    ];
    for (case, enter) in cases.into_iter().enumerate() {
        let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
        enter(&mut s);
        let bite = s.snap_at(0, 1.0);
        assert_eq!((bite.on, bite.outcome), (None, Outcome::Missed), "{case}");
    }
    // Un bond à la même hauteur ne l'empêche pas.
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
    s.lift = 0.4;
    assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
    // L'appui dehors, l'issue dedans.
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
    s.stand_off(0, 1.0);
    assert!(s.herds.bite(PLAYER));
    s.bites.clear();
    s.hold(0.05);
    s.player.sheltered = true;
    s.hold(0.4);
    assert_eq!(s.bites.len(), 1);
    assert_eq!(s.bites[0].outcome, Outcome::Missed);
}

/// Règle 25 : là où une bête ne peut pas venir nous frapper, on ne peut pas la mordre. Une patte de 0,6 m
/// nous suit dans 30 cm d'eau.
#[test]
fn nobody_bites_from_water_the_beast_cannot_enter() {
    for (gap, water_mm, outcome) in [
        (0, 300, Outcome::Wounded),
        (0, 301, Outcome::Missed),
        (0, 500, Outcome::Missed),
        // À +2, aucune eau ne l'arrête : la morsure glisse, comme à terre.
        (2, 500, Outcome::Slipped),
    ] {
        let mut s = Stage::new(Hunting, gap, &[[0.0, 0.0]], flat);
        s.player.water_mm = water_mm;
        assert_eq!(s.snap_at(0, 1.0).outcome, outcome, "{gap} {water_mm}");
    }
}

/// Règle 23 : une plaie, une charge. Ni la distance, ni le sommeil, ni une nouvelle morsure n'en rendent.
#[test]
fn neither_sleep_nor_a_new_bite_gives_the_charge_back() {
    for sleeps in [false, true] {
        let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
        assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
        s.stand_off(0, 5.0);
        s.wait_for_the_blow();
        if sleeps {
            let home = s.bodies[&s.first].at;
            for far in [250.0, 110.0] {
                s.me = Puppet::new(shifted(home, [far, 0.0]), -FRAC_PI_2);
                s.play(1.0);
                assert_eq!(s.beasts.is_empty(), far > 200.0);
            }
        }
        s.hold(1.0);
        assert_eq!(s.bite(0, 1.0), Outcome::Wounded, "la même plaie, rouverte");
        s.stand_off(0, 5.0);
        let pressed = s.shows(12.0, |b| presses(b.posture));
        assert!(!pressed, "endormie : {sleeps}");
    }
}

/// Devant un joueur au gîte, elle n'a pas pu charger ; il en sort dix secondes plus tard, blessé.
#[test]
fn one_that_could_not_charge_does_not_come_back_either() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
    assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
    s.player.sheltered = true;
    assert!(!s.shows(11.0, |b| presses(b.posture)));
    (s.player.sheltered, s.player.wounded) = (false, true);
    for far in [30.0, 20.0, 10.0] {
        s.stand_off(0, far);
        assert!(!s.shows(3.0, |b| presses(b.posture)), "à {far} m");
    }
    assert_eq!(s.beasts[0].posture, Posture::Flee);
}

/// Mordre au bord d'un lac, reculer dans l'eau trois secondes, ressortir : elle en veut encore à son
/// mordeur, mais elle a fui, et ne fait pas demi-tour. De même au gîte.
#[test]
fn a_refuge_costs_the_wounded_one_its_charge() {
    for (temperament, gap) in [(Hunting, 0), (Hunting, -1), (Territorial, 0), (Sociable, 0)] {
        for sheltered in [false, true] {
            let mut s = Stage::new(temperament, gap, &[[0.0, 0.0]], flat);
            assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
            (s.player.sheltered, s.player.in_water) = (sheltered, !sheltered);
            assert!(!s.shows(3.0, |b| presses(b.posture)));
            (s.player.sheltered, s.player.in_water) = (false, false);
            for far in [10.0, 5.0] {
                s.stand_off(0, far);
                let back = s.shows(4.0, |b| presses(b.posture));
                assert!(
                    !back,
                    "{temperament:?} {gap}, au gîte : {sheltered}, à {far} m"
                );
            }
            assert_eq!(s.beasts[0].posture, Posture::Flee);
        }
    }
}

/// Une plus forte, elle, oublie sa charge dès qu'on s'éloigne, plaie ouverte ou non : de retour à 35 m on
/// ne la lance pas, à 12 m elle menace. À +2, seule une autre bête peut la blesser.
#[test]
fn a_wound_makes_no_stronger_one_bolder() {
    for gap in [1, 2] {
        let mut s = Stage::new(Territorial, gap, &[[0.0, 0.0], [1.0, 0.0]], flat);
        let first = s.first;
        if gap == 1 {
            assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
        } else {
            s.put(1, [1.0, 0.0], -FRAC_PI_2, 0.0);
            let bite = s.bite_by(first + 1);
            assert_eq!((bite.on, bite.outcome), (Some(first), Outcome::Wounded));
        }
        s.stand_off(0, 5.0);
        s.wait_for_the_blow();
        // Le temps de sa rancune et de son repos.
        s.stand_off(0, 65.0);
        s.play(12.0);
        s.stand_off(0, 35.0);
        let bold = s.shows(3.0, |b| b.id == first && presses(b.posture));
        assert!(!bold, "écart {gap}");
        assert!(s.beast(0).is_some_and(|b| b.wounded), "écart {gap}");
        s.stand_off(0, 12.0);
        assert!(s.shows(1.0, |b| b.id == first && b.posture == Posture::Threaten));
        assert!(!s.shows(1.0, |b| b.id == first && b.posture == Posture::Charge));
    }
}

/// Une plus faible fuit tant que sa plaie est ouverte : on revient sur elle pendant toute la minute.
#[test]
fn a_weaker_one_flees_as_long_as_it_bleeds() {
    for temperament in [Territorial, Hunting, Sociable] {
        let mut s = Stage::new(temperament, -1, &[[0.0, 0.0]], flat);
        assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
        s.stand_off(0, 5.0);
        s.wait_for_the_blow();
        let mut left = 0;
        loop {
            s.stand_off(0, 10.0);
            let mut fled = false;
            for _ in 0..(2.0 / DT) as u32 {
                s.tick();
                if !s.beasts[0].wounded {
                    break;
                }
                assert!(!presses(s.beasts[0].posture) && !s.beasts[0].comes);
                fled |= s.beasts[0].posture == Posture::Flee;
            }
            if !s.beasts[0].wounded {
                break;
            }
            assert!(fled, "{temperament:?}, au retour {left}");
            left += 1;
        }
        assert!(left > 20, "{temperament:?} : {left} retours");
    }
}

/// Une sauvegarde d'un jour d'avant : la bête tuée ensuite n'est pas morte. Son corps disparaît, et elle
/// revient avec le réveil suivant de son groupe, prête à venir nous voir.
#[test]
fn a_day_that_goes_back_gives_the_dead_back() {
    let mut s = Stage::new(Sociable, 0, &[[0.0, 0.0], [4.0, 4.0]], flat);
    s.herds.set_day(5);
    let id = s.kill(0, 1.0).id;
    s.herds.set_day(2);
    s.play(1.0);
    assert!(s.beasts.len() == 1 && s.beasts[0].id != id);
    for far in [250.0, 110.0] {
        s.me = Puppet::new(place([far, 0.0]), -FRAC_PI_2);
        s.play(1.0);
    }
    assert_eq!(s.beasts.len(), 2);
    let back = s.beast(0).expect("back");
    assert!(back.posture != Posture::Down && !back.wounded);
    s.stand_off(1, 20.0);
    assert!(s.shows(20.0, |b| b.comes));
}

/// Un groupe qui nous a vus blesser ou tuer l'une des siennes ne vient plus nous voir avant l'aube.
#[test]
fn a_group_that_saw_blood_does_not_come_until_dawn() {
    let three = [[0.0, 0.0], [3.0, 3.0], [-3.0, 3.0]];
    for (gap, kills) in [(-2, false), (1, false), (1, true), (0, true)] {
        let mut s = Stage::new(Sociable, gap, &three, flat);
        if kills {
            s.kill(0, 1.0);
        } else {
            assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
        }
        // Loin d'elles, le temps que la plaie se ferme : ouverte, la blessée fuit et emmène les autres, et
        // ce n'est plus la mémoire du groupe que l'on mesure.
        s.stand_off(1, 60.0);
        s.play(62.0);
        assert!(!s.any(|b| b.wounded));
        for _ in 0..10 {
            s.stand_off(1, 20.0);
            assert!(!s.shows(3.0, |b| b.comes), "écart {gap}, tuée : {kills}");
        }
        s.herds.set_day(2);
        s.stand_off(1, 20.0);
        assert!(s.shows(20.0, |b| b.comes), "écart {gap} : jamais plus");
    }
}

/// Règle 24 : la rancune finit. À toute allure, une morsure vaut une charge de la mordue et une de sa
/// voisine, puis plus personne ne menace ; une morsure de plus, après elles, en vaut une de plus. Une
/// territoriale plus forte menace encore qui reste à moins de quinze mètres, mais ne charge plus.
#[test]
fn the_grudge_ends() {
    let two = [[0.0, 0.0], [0.0, 8.0]];
    for (temper, (temperament, gap)) in PACES
        .map(|t| {
            [
                (Hunting, 0),
                (Sociable, 1),
                (Territorial, 1),
                (Territorial, 2),
            ]
            .map(|k| (t, k))
        })
        .concat()
    {
        let fierce = temperament == Territorial;
        let told = format!("{temper:?} {temperament:?} {gap}");
        let mut s = Stage::paced(temper, temperament, gap, &two, flat, 8.0, 77);
        for _ in 0..if fierce { 1 } else { gap + 1 } {
            for (rank, at) in two.iter().enumerate() {
                s.put(rank as u32, *at, 0.0, 0.0);
            }
            let slips = if gap == 2 {
                Outcome::Slipped
            } else {
                Outcome::Wounded
            };
            assert_eq!(s.bite(0, 1.0), slips, "{told}");
            s.stand_off(0, 6.0);
            let (mut charges, mut was) = ([0; 2], [Posture::Graze; 2]);
            let grudge = (15.5 / DT) as u32;
            for image in 0..grudge + 450 {
                let late = image.checked_sub(grudge);
                if fierce {
                    // Hors des six mètres où elle charge d'elle-même.
                    s.keep_ahead(10.0);
                } else if late.is_some_and(|n| n % 90 == 0) {
                    s.stand_off(1, 14.0);
                }
                s.tick();
                let still = s.any(|b| presses(b.posture));
                assert!(fierce || late.is_none() || !still, "{told}");
                for rank in 0..2 {
                    let now = s.beasts[rank].posture;
                    let starts = now == Posture::Charge && was[rank] != now;
                    charges[rank] += u32::from(starts);
                    was[rank] = now;
                }
            }
            assert_eq!(charges, [1, 1], "{told}");
        }
    }
}

/// Deux autres pressent déjà : la mordue fuit, elle ne reste pas figée devant nous.
#[test]
fn a_third_one_bitten_flees_instead_of_waiting_her_turn() {
    let three = [[0.0, 0.0], [0.0, 3.0], [0.0, -3.0]];
    let mut s = Stage::new(Territorial, 0, &three, flat);
    s.stand_off(0, 4.0);
    s.play(0.5);
    let waits: Vec<u32> = (0..3)
        .filter(|rank| s.beast(*rank).is_some_and(|b| !presses(b.posture)))
        .collect();
    let [third] = waits[..] else {
        panic!("{waits:?} attendent");
    };
    assert_eq!(s.bite(third, 1.0), Outcome::Wounded);
    let (id, mut fled) = (s.first + third, false);
    for _ in 0..(3.0 / DT) as u32 {
        s.tick();
        let beast = *s.beast(third).expect("debout");
        assert!(!presses(beast.posture));
        fled |= beast.posture == Posture::Flee && beast.pace > 0.5;
    }
    assert!(fled && s.herds.hunt().is_wounded(id, 0));
}

/// Une chasse partie se paie de son repos, même arrêtée par la distance, l'eau, un abri ou un autre joueur.
#[test]
fn a_hunt_that_started_is_always_followed_by_its_rest() {
    let stops: [fn(&mut Stage); 4] = [
        |s| s.stand_off(0, 41.0),
        |s| s.player.in_water = true,
        |s| s.player.sheltered = true,
        |s| {
            // Un ami, en vue, quand nous n'y sommes plus.
            let at = shifted(s.bodies[&s.first].at, [-20.0, 0.0]);
            s.friend = Some(second(at));
            s.player.sheltered = true;
        },
    ];
    for (rank, stop) in stops.into_iter().enumerate() {
        let mut s = Stage::new(Hunting, 1, &[[0.0, 0.0]], flat);
        s.stand_off(0, 39.0);
        for _ in 0..(4.0 / DT) as u32 {
            s.tick();
            if s.beasts[0].posture == Posture::Hunt {
                break;
            }
        }
        assert_eq!(s.beasts[0].posture, Posture::Hunt);
        stop(&mut s);
        // L'eau n'arrête une chasse qu'au bout d'une demi-seconde.
        s.play(0.6);
        (s.player.in_water, s.player.sheltered) = (false, false);
        for _ in 0..28 {
            s.stand_off(0, 39.0);
            assert!(!s.shows(1.0, |b| presses(b.posture)), "arrêt {rank}");
        }
        s.stand_off(0, 39.0);
        assert!(s.shows(4.0, |b| presses(b.posture)), "arrêt {rank}");
    }
}

/// De même quand la mort d'une compagne l'arrête : après la fuite, elle ne repart pas aussitôt.
#[test]
fn a_hunt_stopped_by_a_death_is_followed_by_its_rest() {
    let three = [[0.0, 0.0], [1.0, 0.0], [4.0, 0.0]];
    let mut s = Stage::new(Hunting, 0, &three, flat);
    s.herds.hunt_mut().set_deadly(true);
    // De nuit, à égalité, elles chassent.
    s.player.night = true;
    s.me = Puppet::new(place([17.3, 0.0]), -FRAC_PI_2);
    let killer = s.first + 1;
    s.put(1, three[1], -FRAC_PI_2, 0.0);
    assert_eq!(s.bite_by(killer).outcome, Outcome::Wounded);
    s.hold(2.0);
    assert_eq!(s.beast(2).map(|b| b.posture), Some(Posture::Hunt));
    assert_eq!(s.bite_by(killer).outcome, Outcome::Killed);
    for second in 0..28 {
        s.stand_off(2, 14.0);
        assert!(!s.shows(1.0, |b| presses(b.posture)), "après {second} s");
    }
    s.stand_off(2, 14.0);
    assert!(s.shows(5.0, |b| presses(b.posture)));
}

/// Une bête vient de tuer l'une des leurs : que le joueur, plus loin, les fasse fuir aussi ne les ramène pas
/// vers elle.
#[test]
fn a_louder_player_does_not_send_them_back_to_the_killer() {
    let four = [[0.0, 0.0], [1.0, 0.0], [5.0, 1.0], [5.0, -2.0]];
    let mut s = Stage::new(Fearful, 0, &four, flat);
    s.herds.hunt_mut().set_deadly(true);
    s.me = Puppet::new(place([50.0, 0.0]), -FRAC_PI_2);
    for outcome in [Outcome::Wounded, Outcome::Killed] {
        s.put(0, four[0], 0.0, 0.0);
        s.put(1, four[1], -FRAC_PI_2, 0.0);
        assert_eq!(s.bite_by(s.first + 1).outcome, outcome);
        s.hold(if outcome == Outcome::Wounded {
            2.0
        } else {
            0.0
        });
    }
    s.player.noise_mm = 60_000;
    let far = |s: &Stage| metres(s.bodies[&(s.first + 2)].at, place(four[1]));
    let before = far(&s);
    s.play(1.5);
    assert!(far(&s) > before + 1.0, "{before} puis {}", far(&s));
}

/// Règle 23 : elle répond même quand son groupe s'enfuit.
#[test]
fn one_bitten_in_the_flight_of_its_group_still_answers() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0], [3.0, 3.0], [-3.0, 3.0]], flat);
    s.kill(0, 1.0);
    s.play(1.0);
    assert_eq!(s.beast(1).map(|b| b.posture), Some(Posture::Flee));
    assert_eq!(s.bite(1, 1.0), Outcome::Wounded);
    let bitten = s.first + 1;
    assert!(s.shows(4.0, |b| b.id == bitten && b.posture == Posture::Charge));
}

/// Une bête mordue puis tuée par une autre bête : personne ne s'en prend au joueur, et le groupe fuit
/// celle qui a tué, même vers lui.
#[test]
fn what_another_beast_does_is_never_our_fault() {
    let four = [[0.0, 0.0], [1.0, 0.0], [5.0, 1.0], [5.0, -2.0]];
    for (temperament, gap) in [(Hunting, 0), (Hunting, -1), (Sociable, 1), (Territorial, 1)] {
        let told = format!("{temperament:?} {gap}");
        let mut s = Stage::new(temperament, gap, &four, flat);
        s.herds.hunt_mut().set_deadly(true);
        s.me = Puppet::new(place([50.0, 0.0]), -FRAC_PI_2);
        let killer = s.first + 1;
        for outcome in [Outcome::Wounded, Outcome::Killed] {
            s.put(0, four[0], 0.0, 0.0);
            s.put(1, four[1], -FRAC_PI_2, 0.0);
            let bite = s.bite_by(killer);
            assert_eq!((bite.on, bite.outcome), (Some(s.first), outcome), "{told}");
            assert!(!s.any(|b| presses(b.posture)), "{told}");
            if outcome == Outcome::Wounded {
                // Le temps qu'elle se débat.
                s.hold(2.0);
                assert!(!s.any(|b| presses(b.posture)), "{told}");
            }
        }
        let before = metres(s.bodies[&(s.first + 2)].at, place(four[1]));
        let mut fled = false;
        for _ in 0..(1.5 / DT) as u32 {
            s.tick();
            assert!(!s.any(|b| presses(b.posture)), "{told}");
            fled |= s.any(|b| b.posture == Posture::Flee);
        }
        let after = metres(s.bodies[&(s.first + 2)].at, place(four[1]));
        assert!(
            fled && after > before + 1.0,
            "{told} : {before} puis {after}"
        );
        // Et ce sang-là n'est pas le nôtre : la curieuse vient toujours.
        if temperament == Sociable {
            s.play(15.0);
            s.stand_off(2, 20.0);
            assert!(s.shows(20.0, |b| b.comes));
        }
    }
}

// ---------------------------------------------------------------- à deux joueurs

const FRIEND: u32 = PLAYER - 1;

fn second(at: Vec2) -> (Player, Puppet) {
    let player = Player {
        id: FRIEND,
        at,
        radius_mm: 600,
        noise_mm: STILL,
        day: 4,
        ..Player::default()
    };
    (player, Puppet::new(at, 0.0))
}

/// La rancune retient qui a mordu : le plus proche, qui n'a rien fait, n'est pas menacé.
#[test]
fn the_grudge_is_against_the_one_who_bit() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0], [0.0, 6.0]], flat);
    s.me = Puppet::new(place([-3.0, 0.0]), FRAC_PI_2);
    let mut friend = second(place([1.0, 0.0]));
    friend.1.heading = -FRAC_PI_2;
    s.friend = Some(friend);
    let bite = s.bite_by(FRIEND);
    assert_eq!((bite.on, bite.outcome), (Some(s.first), Outcome::Wounded));
    // Le voilà plus loin que nous.
    s.friend = Some(second(place([9.0, 0.0])));
    let theirs = place([9.0, 0.0]);
    let mut pressed = BTreeSet::new();
    for _ in 0..(3.0 / DT) as u32 {
        s.tick();
        for beast in s.beasts.iter().filter(|b| presses(b.posture)) {
            assert_eq!(beast.gaze, Some(theirs));
            pressed.insert(beast.id);
        }
    }
    // La mordue et sa voisine.
    assert_eq!(pressed.len(), 2);
}

/// Nous blessons la première, un ami mord sa voisine : chacune rend son coup à qui l'a mordue.
#[test]
fn a_bite_beside_does_not_turn_the_wounded_one_away() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0], [0.0, 6.0]], flat);
    assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
    s.me = Puppet::new(place([-9.0, 0.0]), FRAC_PI_2);
    let mut friend = second(place([1.0, 6.0]));
    friend.1.heading = -FRAC_PI_2;
    s.friend = Some(friend);
    s.put(1, [0.0, 6.0], 0.0, 0.0);
    let bite = s.bite_by(FRIEND);
    assert_eq!(
        (bite.on, bite.outcome),
        (Some(s.first + 1), Outcome::Wounded)
    );
    let theirs = place([9.0, 6.0]);
    s.friend = Some(second(theirs));
    let (first, mut pressed) = (s.first, BTreeSet::new());
    for _ in 0..(3.0 / DT) as u32 {
        s.tick();
        for beast in s.beasts.iter().filter(|b| presses(b.posture)) {
            let biter = if beast.id == first { s.me.at } else { theirs };
            assert_eq!(beast.gaze, Some(biter), "{}", beast.id - first);
            pressed.insert(beast.id);
        }
    }
    assert_eq!(pressed.len(), 2);
}

/// Elle court après nous ; un ami la mord au passage, puis s'écarte. Rend vrai si elle se retourne contre lui
/// et lui rend sa charge (l'annonce entière, elle, se vérifie à chaque image).
fn turns_on_the_biter(temperament: Temperament, gap: i32, metres: f32) -> bool {
    let mut s = Stage::new(temperament, gap, &[[0.0, 0.0]], flat);
    s.stand_off(0, metres);
    let rushes = |b: &Beast| matches!(b.posture, Posture::Charge | Posture::Hunt);
    for _ in 0..(4.0 / DT) as u32 {
        s.tick();
        if s.any(rushes) {
            break;
        }
    }
    assert!(s.any(|b| rushes(b) && b.gaze == Some(s.me.at)));
    let at = s.bodies[&s.first].at;
    let mut friend = second(shifted(at, [0.0, 1.0]));
    friend.1.heading = PI;
    s.friend = Some(friend);
    assert_eq!(s.bite_by(FRIEND).outcome, Outcome::Wounded);
    let theirs = shifted(at, [-12.0, 0.0]);
    s.friend = Some(second(theirs));
    s.shows(4.0, |b| rushes(b) && b.gaze == Some(theirs))
}

#[test]
fn one_bitten_while_charging_another_still_owes_its_charge() {
    assert!(turns_on_the_biter(Territorial, 0, 5.0));
}

#[test]
fn a_hunter_bitten_on_the_run_turns_on_the_biter() {
    assert!(turns_on_the_biter(Hunting, 1, 25.0));
}

/// À même distance, le numéro départage, pas l'ordre de la liste.
#[test]
fn between_two_players_as_near_the_number_decides() {
    let mut s = Stage::new(Hunting, 1, &[[0.0, 0.0]], flat);
    s.me = Puppet::new(place([10.0, 0.0]), -FRAC_PI_2);
    s.friend = Some(second(place([-10.0, 0.0])));
    s.tick();
    assert_eq!(s.beasts[0].posture, Posture::Threaten);
    assert_eq!(s.beasts[0].gaze, Some(s.me.at));
}

/// L'ami mord, puis quitte la partie ; un autre prend sa place dans la liste. On ne lui reproche rien, et sa
/// gueule est prête.
#[test]
fn a_newcomer_inherits_nothing_from_the_one_who_left() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
    let mut friend = second(place([1.0, 0.0]));
    friend.1.heading = -FRAC_PI_2;
    s.friend = Some(friend);
    assert_eq!(s.bite_by(FRIEND).outcome, Outcome::Wounded);
    assert!(!s.herds.can_bite(FRIEND));
    let newcomer = FRIEND - 1;
    let mut other = second(place([4.0, 0.0]));
    other.0.id = newcomer;
    s.friend = Some(other);
    assert!(s.herds.can_bite(newcomer) && s.herds.bite(newcomer) && !s.herds.can_bite(newcomer));
    assert!(!s.shows(12.0, |b| presses(b.posture)));
}

/// Un long museau dépasse la demi-longueur que connaît la conduite : les corps se gênent moins, et l'ami est
/// frappé de face comme nous.
#[test]
fn a_friend_is_struck_as_we_are() {
    let struck = |friendly: bool| {
        let mut s = Stage::new(Hunting, 1, &[[0.0, 0.0]], flat);
        s.snout = 2.5;
        if friendly {
            s.player.sheltered = true;
            s.friend = Some(second(place([10.0, 0.0])));
        } else {
            s.stand_off(0, 10.0);
        }
        s.shows(10.0, |b| b.strikes)
    };
    assert!(struck(false) && struck(true));
}

/// Le plus proche est au gîte : la chasseuse s'en prend à l'autre, qu'elle voit.
#[test]
fn a_sheltered_friend_does_not_hide_the_other_player() {
    let mut s = Stage::new(Hunting, 1, &[[0.0, 0.0]], flat);
    let mut friend = second(place([-5.0, 0.0]));
    friend.0.sheltered = true;
    s.friend = Some(friend);
    s.stand_off(0, 15.0);
    let mut hunted = false;
    for _ in 0..(3.0 / DT) as u32 {
        s.tick();
        let beast = s.beasts[0];
        if presses(beast.posture) {
            assert_eq!(beast.gaze, Some(s.me.at));
            hunted |= beast.posture == Posture::Hunt;
        }
    }
    assert!(hunted);
}

// ---------------------------------------------------------------- les trois allures

const PACES: [Temper; 3] = [Temper::Calm, Temper::Brisk, Temper::Harsh];

/// Une seule bête, plus forte, contre un joueur à ce jour de sa vie, toujours à `metres` à l'est d'elle :
/// ce qu'elle annonce, ce qu'elle court en secondes et en mètres, ce qu'elle se repose ensuite.
fn pursuit(
    temper: Temper,
    day: u32,
    temperament: Temperament,
    metres: f32,
    sprint: f32,
) -> [f32; 4] {
    let mut s = Stage::paced(temper, temperament, 1, &[[0.0, 0.0]], flat, sprint, 77);
    s.player.day = day;
    let [mut warned, mut ran, mut rested] = [0.0; 3];
    let (mut from, mut far) = (None, 0.0);
    for _ in 0..(90.0 / DT) as u32 {
        s.stand_off(0, metres);
        s.tick();
        let at = s.bodies[&s.first].at;
        match s.beasts[0].posture {
            Posture::Charge | Posture::Hunt => {
                let start = *from.get_or_insert(at);
                ran += DT;
                far = self::metres(start, at);
            }
            Posture::Threaten if from.is_none() => warned += DT,
            Posture::Threaten => return [warned, ran, far, rested],
            _ => rested += if from.is_some() { DT } else { 0.0 },
        }
    }
    panic!("{temper:?} {temperament:?} : pas de seconde annonce");
}

/// Annonce de 2,2 s en Calme, 1,6 s ailleurs ; chasse et charge plus courtes d'un tiers en Calme, plus
/// longues de moitié en Rude ; repos à l'inverse. En Vive, les nombres d'avant les allures.
#[test]
fn a_pursuit_follows_the_pace_of_the_game() {
    for (temper, warning, ease) in [
        (Temper::Calm, 2.2, 1.5),
        (Temper::Brisk, 1.6, 1.0),
        (Temper::Harsh, 1.6, 2.0 / 3.0),
    ] {
        let close =
            |a: f32, b: f32, by: f32| assert!((a - b).abs() < by, "{temper:?} : {a} et {b}");
        // Une chasseuse lente se lasse au temps, une rapide à la distance.
        let [warned, ran, _, rested] = pursuit(temper, 4, Hunting, 15.0, 3.0);
        close(warned, warning, 0.1);
        close(ran, 13.0 / ease, 0.1);
        close(rested, 30.0 * ease, 0.1);
        let [warned, _, far, rested] = pursuit(temper, 4, Hunting, 15.0, 10.0);
        close(warned, warning, 0.1);
        close(far, 40.0 / ease, 0.5);
        close(rested, 30.0 * ease, 0.1);
        // Assez lente pour se lasser au temps, même en Rude.
        let [warned, ran, _, rested] = pursuit(temper, 4, Territorial, 5.0, 5.0);
        close(warned, warning, 0.1);
        close(ran, 4.0 / ease, 0.1);
        close(rested, 8.0 * ease, 0.1);
        // Spec 018, règle 26 : une charge s'arrête à 40 m, même en Rude.
        let [.., far, _] = pursuit(temper, 4, Territorial, 5.0, 12.0);
        assert!(far < 40.5, "{temper:?} : {far} m");
        assert!(temper != Temper::Harsh || far > 39.5, "{far} m");
    }
}

/// Les trois premiers jours de la vie du joueur sont plus doux, comme sur la rive, à toute allure ; à partir
/// du quatrième, plus rien ne change. L'annonce ne passe jamais sous 1,6 s.
#[test]
fn the_first_three_days_are_gentler() {
    let days = [
        (1, 2.6, 7.0, 40.0),
        (2, 2.2, 10.0, 34.0),
        (3, 1.9, 12.0, 30.0),
        (4, 1.6, 13.0, 30.0),
        (20, 1.6, 13.0, 30.0),
    ];
    for (day, warning, hunt, rest) in days {
        for (temper, longer, ease) in [
            (Temper::Calm, 2.2 / 1.6, 1.5),
            (Temper::Brisk, 1.0, 1.0),
            (Temper::Harsh, 1.0, 2.0 / 3.0),
        ] {
            let [warned, ran, _, rested] = pursuit(temper, day, Hunting, 10.0, 3.0);
            let told = [warned, ran, rested];
            let awaited = [warning * longer, hunt / ease, rest * ease];
            let close = told.iter().zip(awaited).all(|(a, b)| (a - b).abs() < 0.1);
            assert!(close, "{temper:?}, jour {day} : {told:?} et {awaited:?}");
            assert!(warned > 1.55, "{temper:?}, jour {day} : {warned}");
        }
    }
    // Sans le jour du joueur, celui des troupeaux.
    let [warned, ..] = pursuit(Temper::Brisk, 0, Hunting, 10.0, 3.0);
    assert!((warned - 2.6).abs() < 0.1, "{warned}");
}

/// À plusieurs, c'est le jour de celui qu'elle vise qui compte : ni le nôtre, ni celui du monde.
#[test]
fn the_day_that_counts_is_the_prey_s() {
    let mut s = Stage::new(Hunting, 1, &[[0.0, 0.0]], flat);
    s.herds.set_day(20);
    (s.player.day, s.player.sheltered) = (20, true);
    let mut friend = second(place([-15.0, 0.0]));
    friend.0.day = 1;
    s.friend = Some(friend);
    let mut warned = 0.0;
    for _ in 0..(6.0 / DT) as u32 {
        s.tick();
        match s.beasts[0].posture {
            Posture::Threaten => warned += DT,
            Posture::Hunt => break,
            _ => {}
        }
    }
    assert_eq!(s.beasts[0].posture, Posture::Hunt);
    assert!((warned - 2.6_f32).abs() < 0.1, "{warned}");
}

/// La portée se juge avant l'annonce, une fois : lente, elle part quand même après un joueur qui s'éloigne au
/// pas pendant qu'elle dure.
#[test]
fn a_slow_hunter_still_goes_after_one_who_walks_away() {
    let mut s = Stage::paced(Temper::Calm, Hunting, 1, &[[0.0, 0.0]], flat, 3.0, 77);
    (s.player.day, s.player.noise_mm) = (1, WALK);
    s.stand_off(0, 10.0);
    let mut hunted = false;
    for _ in 0..(5.0 / DT) as u32 {
        s.me.at = shifted(s.me.at, [2.5 * DT, 0.0]);
        s.tick();
        hunted |= s.beasts[0].posture == Posture::Hunt;
    }
    assert!(hunted);
}

/// Un joueur qui va et vient à la limite de cette portée ne la fait pas menacer en boucle ; et mordue, elle
/// répond d'où que ce soit.
#[test]
fn a_calm_hunter_does_not_waver_at_the_edge_of_her_reach() {
    let mut s = Stage::paced(Temper::Calm, Hunting, 1, &[[0.0, 0.0]], flat, 8.0, 77);
    let (mut threats, mut was) = (0, Posture::Graze);
    for image in 0..(40.0 / DT) as u32 {
        s.stand_off(0, 26.7 + 0.6 * (image as f32 * DT * TAU).sin());
        s.tick();
        let now = s.beasts[0].posture;
        threats += u32::from(now == Posture::Threaten && was != now);
        was = now;
    }
    assert_eq!(threats, 1);

    let mut s = Stage::paced(Temper::Calm, Hunting, 1, &[[0.0, 0.0]], flat, 8.0, 77);
    assert_eq!(s.bite(0, 1.0), Outcome::Wounded);
    s.stand_off(0, 35.0);
    assert!(s.shows(4.0, |b| b.posture == Posture::Hunt));
}

/// En Calme, une chasse ne part que si elle peut aboutir : à 30 m, une chasseuse nous laisse ; à 25 m, elle
/// vient jusqu'à nous. Une lente, qui se lasse avant 27 m, attend qu'on soit plus près encore. En Vive aussi
/// les premiers jours : au premier, sa chasse dure 7 s.
#[test]
fn a_calm_hunter_starts_only_what_she_can_finish() {
    let from = |day: u32, temper: Temper, metres: f32, sprint: f32| {
        let mut s = Stage::paced(temper, Hunting, 1, &[[0.0, 0.0]], flat, sprint, 77);
        s.player.day = day;
        // Hors de vue d'abord : la scène s'ouvre au quatrième jour, à 40 m, et l'annonce d'alors est lancée.
        s.stand_off(0, 60.0);
        s.play(0.5);
        s.stand_off(0, metres);
        let (mut pressed, mut struck) = (false, false);
        for _ in 0..(15.0 / DT) as u32 {
            s.tick();
            pressed |= s.any(|b| presses(b.posture));
            struck |= s.any(|b| b.strikes);
        }
        (pressed, struck)
    };
    assert_eq!(from(1, Temper::Brisk, 30.0, 4.0), (false, false));
    assert_eq!(from(1, Temper::Brisk, 20.0, 4.0), (true, true));
    let hunt = |temper: Temper, metres: f32, sprint: f32| from(4, temper, metres, sprint);
    assert_eq!(hunt(Temper::Calm, 30.0, 8.0), (false, false));
    assert_eq!(hunt(Temper::Calm, 25.0, 8.0), (true, true));
    assert_eq!(hunt(Temper::Calm, 26.0, 3.0), (false, false));
    assert_eq!(hunt(Temper::Calm, 20.0, 3.0), (true, true));
    // Aux autres allures, elle part toujours d'aussi loin qu'elle nous voit.
    assert_eq!(hunt(Temper::Brisk, 30.0, 8.0), (true, true));
    assert_eq!(hunt(Temper::Harsh, 30.0, 8.0), (true, true));
}

/// Spec 018, règle 25 : deux menaces à la fois en Calme et en Vive, aucune limite en Rude.
#[test]
fn only_a_harsh_game_lets_them_all_press() {
    let five = [
        [0.0, 0.0],
        [4.0, 4.0],
        [-4.0, 4.0],
        [4.0, -4.0],
        [-4.0, -4.0],
    ];
    let most = PACES.map(|temper| {
        let mut s = Stage::paced(temper, Hunting, 1, &five, flat, 8.0, 77);
        s.stand_off(0, 14.0);
        let pressing = |s: &Stage| s.beasts.iter().filter(|b| presses(b.posture)).count();
        let count = (0..(3.0 / DT) as u32).map(|_| {
            s.tick();
            pressing(&s)
        });
        count.max()
    });
    assert_eq!(most, [Some(2), Some(2), Some(5)]);
}

/// Spec 012 : un cinquième de bouchées de plus en Calme, de moins en Rude. Celles de Vive sont celles de
/// `hunt::mouthful_g`.
#[test]
fn a_carcass_feeds_a_fifth_more_or_less() {
    let bites = PACES.map(|temper| {
        let mut s = Stage::paced(temper, Fearful, 0, &[[0.0, 0.0]], flat, 8.0, 77);
        let carcass = s.kill(0, 1.0);
        let on = carcass.which();
        assert_eq!(s.herds.mouthful_g(0, 0), 1);
        // Une gueule si grande qu'elle prend toujours deux bouchées à la fois.
        let mouth = Mouth {
            jaw_mm: 400,
            mouth_mm: 400,
            gape_mm: 400,
            shape: MouthShape::Crescent,
        };
        // Un petit mangeur : assez de prises pour que cinq pour cent se voient.
        let feeder = Feeder::new(&s.herds, mouth, 6_000, 9_000, true);
        let table = Some(Arc::new(three_bones()));
        // Une bête qui n'a pas mordu, un pas au sud d'elle, tournée vers elle.
        let shape = Shape {
            id: 5,
            at: Vec2 {
                y: carcass.at.y + 1_000,
                ..carcass.at
            },
            heading: PI,
            front: 0.6,
            back: 0.6,
            girth: 0.2,
            radius: 0.6,
            feet: 0.0,
            lift: 0.0,
            tall: 0.8,
        };
        let hunt = s.herds.hunt_mut();
        assert!(hunt.set_species(0, feeder, table));
        let eater = hunt.eater(&shape, 0).unwrap();
        let mut bites = 0;
        while let Ok(place) = hunt.any_place(&eater, on) {
            hunt.grip(&eater, on, place);
            assert!(hunt.grip_of(5).is_some(), "{:?}", hunt.end_of(5));
            (0..60).for_each(|_| hunt.pull(0.1, &[]));
            bites += hunt.take_ends().len();
        }
        bites
    });
    assert_eq!(bites, [58, 48, 39]);
}

/// À chaque allure, la même partie se rejoue à l'identique ; et les trois ne se ressemblent pas.
#[test]
fn every_pace_plays_the_same_twice() {
    let told = |temper: Temper| {
        let mut s = Stage::paced(temper, Hunting, 1, &[[0.0, 0.0], [5.0, 3.0]], flat, 8.0, 77);
        s.stand_off(0, 20.0);
        let mut told = String::new();
        for _ in 0..(40.0 / DT) as u32 {
            s.tick();
            told += &format!("{:?}", s.beasts);
        }
        told
    };
    let once = PACES.map(told);
    assert!(once == PACES.map(told));
    assert!(once[0] != once[1] && once[1] != once[2]);
}

// ---------------------------------------------------------------- la hauteur, les bornes

/// Envolés pendant sa charge, à dix mètres au-dessus d'elle : son coup ne porte pas.
#[test]
fn a_charge_does_not_land_ten_metres_up() {
    let mut s = Stage::new(Territorial, 1, &[[0.0, 0.0]], flat);
    s.stand_off(0, 5.0);
    (s.lift, s.aloft) = (10.0, true);
    let (mut charged, mut under) = (false, f32::MAX);
    for _ in 0..(10.0 / DT) as u32 {
        s.tick();
        assert!(!s.beasts[0].strikes);
        charged |= s.beasts[0].posture == Posture::Charge;
        under = under.min(metres(s.me.at, s.bodies[&s.first].at));
    }
    assert!(charged && under < 1.7, "{under}");
    (s.lift, s.aloft) = (0.0, false);
    assert!(s.shows(20.0, |b| b.strikes));
}

/// La dix-septième carcasse en retire une d'un autre groupe : dans la même image, elle n'est plus là.
#[test]
fn a_carcass_pushed_out_leaves_its_own_group_at_once() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0], [3.0, 3.0]], flat);
    let square = squares_around(shifted(STAGE, [0.0, 128.0]), 0)[0].1;
    let other = Group {
        id: square,
        seed: 78,
        at: place([0.0, 60.0]),
        places: vec![place([0.0, 60.0]), place([3.0, 63.0])],
        ..s.group.clone()
    };
    let (ours, theirs) = (s.first, other.beast(0).0);
    s.herds.summon(other);
    s.play(1.0);
    assert_eq!(s.beasts.len(), 4);
    s.first = theirs;
    s.put(0, [0.0, 60.0], 0.0, 0.0);
    let laid = s.kill(0, 1.0);
    s.first = ours;
    s.stand_off(0, 3.0);
    // Toutes en vue : c'est la plus lointaine qui s'en ira.
    let eyes = [s.me.at];
    let sight = Sight {
        players: &eyes,
        reach_mm: 170_000,
    };
    for id in 0..15 {
        let near = Carcass {
            id,
            at: place([6.0, id as f32]),
            ..laid
        };
        s.herds.hunt_mut().lay_down(near, sight);
    }
    s.play(1.0);
    assert!(s.any(|b| b.id == theirs && b.posture == Posture::Down));
    s.kill(0, 1.0);
    assert!(!s.any(|b| b.id == theirs));
}

#[test]
fn bites_that_nobody_reads_do_not_pile_up() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
    for _ in 0..70 {
        assert!(s.herds.bite(PLAYER));
        for _ in 0..28 {
            s.herds.step(DT, &[s.player], &mut s.land);
        }
    }
    assert_eq!(s.herds.bites().len(), 64);
}

/// La chair vient de la masse entière de l'espèce, pas du flottant des collisions (20 kg ici).
#[test]
fn the_flesh_is_the_mass_of_the_species() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
    assert_eq!(s.kill(0, 1.0).grams, 24_000);
}

#[test]
fn places_at_both_ends_of_the_numbers_have_a_distance() {
    let [low, high] = [i32::MIN, i32::MAX].map(|y| Vec2 { x: 0, y });
    assert_eq!(apart(low, high).y, i32::MAX);
    assert_eq!(apart(high, low).y, i32::MIN);
}

// ---------------------------------------------------------------- la carcasse

/// Règle 27 : un coup venu de sa gauche la couche sur le droit (1), et l'inverse.
#[test]
fn it_falls_away_from_the_blow() {
    for heading in [0.0, 2.0, -1.2, PI] {
        for side in [1.0, -1.0] {
            let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
            s.put(0, [0.0, 0.0], heading, 0.0);
            let laid = s.kill(0, side);
            assert_eq!(f32::from(laid.side), side, "cap {heading}");
            assert_eq!((laid.grams, laid.by, laid.day), (24_000, PLAYER, 1));
            let off = turn(heading, laid.heading_mrad as f32 / 1_000.0);
            assert!(off.abs() < 0.002, "{off}");
            // Et c'est elle, couchée là, qui est dite.
            let beast = s.beast(0).expect("still told");
            assert_eq!((beast.posture, beast.at), (Posture::Down, laid.at));
            assert_eq!((beast.pace, beast.seed), (0.0, laid.seed));
        }
    }
}

/// Ce que la bête tuée en courant vers l'est a glissé, en mètres.
fn slide(speed: f32, ground: Ground, change: impl Fn(&mut Stage)) -> f32 {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0], [0.0, 30.0]], ground);
    s.put(0, [0.0, 0.0], FRAC_PI_2, speed);
    change(&mut s);
    let laid = s.kill(0, 1.0);
    let [x, z] = offset(STAGE, laid.at);
    assert!(z.abs() < 0.01, "{z}");
    x
}

#[test]
fn a_running_beast_slides_and_stops_short_of_what_blocks_it() {
    let close = |a: f32, b: f32| (a - b).abs() < 0.01;
    // 0,35 s de sa vitesse, d'une longueur de corps au plus (1,3 m).
    assert!(close(slide(0.0, flat, |_| {}), 0.0));
    assert!(close(slide(2.0, flat, |_| {}), 0.7));
    assert!(close(slide(8.0, flat, |_| {}), 1.3));
    // Un décor touché devant elle ; derrière, il ne retient rien.
    let wall = |east: f32| {
        move |s: &mut Stage| {
            let id = s.first;
            s.bodies.get_mut(&id).expect("awake").wall = [east, 0.0];
        }
    };
    assert!(close(slide(8.0, flat, wall(-1.0)), 0.0));
    assert!(close(slide(8.0, flat, wall(1.0)), 1.3));
    // Une voisine, 2 m devant : museau contre croupe, il reste 0,7 m.
    let slid = slide(8.0, flat, |s| s.put(1, [2.0, 0.0], FRAC_PI_2, 0.0));
    assert!((0.59..0.71).contains(&slid), "{slid}");
    // Le bord d'un ravin à 0,6 m : elle s'arrête avant qu'il ne porte plus.
    let slid = slide(8.0, |x, _| 9.0 - 2.0 * (x - 0.6).max(0.0), |_| {});
    assert!((0.29..0.51).contains(&slid), "{slid}");
    // Une grève douce, 0,3 m d'eau sous elle : 0,55 m est à 0,5 m de là.
    let slid = slide(8.0, |x, _| -0.3 - 0.5 * x, |_| {});
    assert!((0.39..0.51).contains(&slid), "{slid}");
}

/// Un versant à 45° ne tient personne : la place tenable la plus proche, à 8 m au plus, l'aval à
/// distance comparable, et jamais plus de 0,55 m plus haut.
#[test]
fn on_a_cliff_side_it_lies_where_it_can() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], |_, z| 10.0 + z.clamp(-3.0, 3.0));
    let [x, z] = offset(STAGE, s.kill(0, 1.0).at);
    assert!(z < -2.4 && x.hypot(z) <= 4.6, "{x} {z}");
    // Un replat tout près, 0,4 m plus haut, l'aval étant trop loin.
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], |_, z| 100.0 + (2.0 * z).min(0.4));
    let [_, z] = offset(STAGE, s.kill(0, 1.0).at);
    assert!((0.2..2.0).contains(&z), "{z}");
    // Un fond plat à 7 m en contrebas ne vaut pas ce replat ; à 1,2 m, si.
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], |_, z| 100.0 + z.clamp(-7.0, 0.3));
    let [_, z] = offset(STAGE, s.kill(0, 1.0).at);
    assert!((0.2..1.6).contains(&z), "{z}");
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], |_, z| 100.0 + z.clamp(-1.0, 0.5));
    let [_, z] = offset(STAGE, s.kill(0, 1.0).at);
    assert!((-2.6..-0.9).contains(&z), "{z}");
    // Le même à un mètre plus haut : elle n'y monte pas.
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], |_, z| 100.0 + (2.0 * z).min(1.0));
    assert_eq!(s.kill(0, 1.0).at, STAGE);
    // Aucune à 8 m : elle reste là.
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], |_, z| 100.0 + z);
    assert_eq!(s.kill(0, 1.0).at, STAGE);
}

/// Règles 29 à 31 : la même, à la même place, puis absente, puis revenue ; jamais sous nos yeux.
#[test]
fn a_carcass_is_found_again_and_the_beast_is_back_two_days_later() {
    let three = [[0.0, 0.0], [4.0, 4.0], [-4.0, 4.0]];
    let mut s = Stage::new(Hunting, 0, &three, flat);
    let laid = s.kill(0, 1.0);
    let id = laid.id;
    let goes = |s: &mut Stage, far: f32| {
        s.me = Puppet::new(place([far, 0.0]), -FRAC_PI_2);
        s.play(1.0);
    };
    let lying = |s: &Stage| {
        let down = s.beasts.iter().filter(|b| b.posture == Posture::Down);
        down.map(|b| (b.id, b.at, b.seed)).collect::<Vec<_>>()
    };
    let body = vec![(id, laid.at, laid.seed)];
    s.play(10.0);
    assert_eq!((lying(&s), s.beasts.len()), (body.clone(), 3));
    // Endormie avec son groupe, puis retrouvée.
    goes(&mut s, 250.0);
    assert_eq!(s.beasts, []);
    goes(&mut s, 110.0);
    assert_eq!((lying(&s), s.beasts.len()), (body.clone(), 3));
    // À l'aube, en vue, elle reste, même deux jours.
    for day in [2, 3] {
        s.herds.set_day(day);
        s.play(1.0);
        assert_eq!(lying(&s), body, "jour {day}");
    }

    // Loin d'elle au jour 2 : plus de corps, et une bête de moins.
    let mut s = Stage::new(Hunting, 0, &three, flat);
    s.kill(0, 1.0);
    goes(&mut s, 250.0);
    s.herds.set_day(2);
    s.play(1.0);
    goes(&mut s, 110.0);
    assert!(s.beasts.len() == 2 && s.beasts.iter().all(|b| b.id != id));
    // Le jour de son retour, elle ne se relève pas devant nous.
    s.herds.set_day(3);
    s.play(2.0);
    assert_eq!(s.beasts.len(), 2);
    goes(&mut s, 250.0);
    goes(&mut s, 110.0);
    assert_eq!(s.beasts.len(), 3);
    let back = s.beast(0).expect("back");
    assert!(back.posture != Posture::Down && !back.wounded);
}

/// Règle 31 : un groupe tué en entier laisse son carré vide.
#[test]
fn a_group_killed_whole_leaves_its_square_empty() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0]], flat);
    s.kill(0, 1.0);
    s.play(5.0);
    assert_eq!(s.beasts.len(), 1);
    s.herds.set_day(2);
    for far in [250.0, 110.0] {
        s.me = Puppet::new(place([far, 0.0]), -FRAC_PI_2);
        s.play(1.0);
        assert_eq!(s.beasts, [], "à {far} m");
    }
    // Deux jours après sa mort, le carré se repeuple, hors de vue.
    s.herds.set_day(3);
    for far in [250.0, 110.0] {
        s.me = Puppet::new(place([far, 0.0]), -FRAC_PI_2);
        s.play(1.0);
    }
    assert_eq!(s.beasts.len(), 1);
    assert_ne!(s.beasts[0].posture, Posture::Down);
}

/// À 700 m, le carré s'oublie et se sème de nouveau : la morte manque toujours, puis revient à son jour.
#[test]
fn a_death_outlives_a_forgotten_square() {
    let mut s = Stage::new(Hunting, 0, &[[0.0, 0.0], [4.0, 4.0]], flat);
    s.kill(0, 1.0);
    for (day, left) in [(2, 1), (3, 2)] {
        s.me = Puppet::new(place([700.0, 0.0]), -FRAC_PI_2);
        s.play(1.0);
        s.herds.set_day(day);
        s.play(1.0);
        let here = s.player;
        let there = Player { at: STAGE, ..here };
        let lacking = s.herds.lacking(&[there]);
        assert!(lacking.contains(&s.group.id), "le carré n'est pas oublié");
        s.me = Puppet::new(place([110.0, 0.0]), -FRAC_PI_2);
        for square in lacking {
            let group = (square == s.group.id).then(|| s.group.clone());
            s.herds.lay(square, group);
        }
        s.play(1.0);
        assert_eq!(s.beasts.len(), left, "jour {day}");
        assert!(!s.any(|b| b.posture == Posture::Down));
    }
}

// ---------------------------------------------------------------- venir, s'écarter

#[test]
fn a_curious_one_comes() {
    let mut s = Stage::new(Sociable, 0, &[[0.0, 0.0]], flat);
    s.stand_off(0, 20.0);
    let mut came = 0;
    for _ in 0..(10.0 / DT) as u32 {
        s.tick();
        let beast = s.beasts[0];
        if beast.comes {
            came += 1;
            assert_eq!((beast.posture, beast.wary), (Posture::Walk, true));
            let off = turn(beast.heading, heading_to(beast.at, s.me.at));
            assert!(off.abs() < FRAC_PI_2, "{off}");
        }
    }
    assert!(came > 60, "{came}");
}

#[test]
fn one_that_steps_aside_does_not_come() {
    let mut s = Stage::new(Sociable, 0, &[[0.0, 0.0]], flat);
    // À 20 m, on marche vers elle : entendue de 8 m, elle s'écarte dès 14 m.
    s.stand_off(0, 20.0);
    s.player.noise_mm = WALK;
    let mut aside = 0;
    for _ in 0..(12.0 / DT) as u32 {
        let to = heading_to(s.me.at, s.bodies[&s.first].at);
        s.me.steer(to, 1.4, DT);
        s.tick();
        let beast = s.beasts[0];
        let away = turn(beast.heading, heading_to(beast.at, s.me.at)).abs() > FRAC_PI_2;
        if beast.posture == Posture::Walk && away {
            aside += 1;
            assert!(!beast.comes);
        }
    }
    assert!(aside > 30, "{aside}");
}

// ---------------------------------------------------------------- la chasse entière

/// D'où l'on bondit après s'être approché tapi, en mètres ; `None` : en courant de loin.
type Leap = Option<f32>;
/// Tapi à 2 m de bruit, on tient jusque-là.
const CLOSE: Leap = Some(4.8);

/// Une chasse de 90 s au plus sur quatre craintives d'écart -1 : secondes jusqu'à la mort.
fn chase(seed: u64, prey_top: f32, leap: Leap) -> Option<f32> {
    let four = [[0.0, 0.0], [2.4, 1.0], [-2.0, 2.4], [-1.0, -3.0]];
    let mut s = Stage::with(Fearful, -1, &four, flat, prey_top, seed);
    s.herds.hunt_mut().set_deadly(true);
    let from = seed as f32 * 0.7;
    s.me = Puppet::new(place([40.0 * from.sin(), 40.0 * from.cos()]), from + PI);
    let (mut breath, mut rushes) = (BREATH, leap.is_none());
    for image in 0..(90.0 / DT) as u32 {
        // Celle que l'on a blessée, sinon la plus proche.
        let prey = (s.beasts.iter())
            .filter(|b| b.posture != Posture::Down)
            .min_by_key(|b| (!b.wounded, apart(s.me.at, b.at).length()))
            .copied()?;
        let at = s.bodies[&prey.id].at;
        let (far, to) = (metres(s.me.at, at), heading_to(s.me.at, at));
        // Une fois en fuite, plus rien à cacher.
        rushes |= leap.is_some_and(|from| far < from) || prey.posture == Posture::Flee;
        let speed = match (rushes, breath > 0.0) {
            (false, _) => 1.2,
            (true, true) => TOP,
            (true, false) => 0.5 * TOP,
        };
        breath -= if rushes { DT } else { 0.0 };
        s.player.noise_mm = if rushes { RUN } else { CROUCHED };
        s.me.steer(to, speed, DT);
        if far < 1.7 && turn(s.me.heading, to).abs() < 0.7 {
            let _ = s.herds.bite(PLAYER);
        }
        s.bites.clear();
        s.tick();
        if s.bites.iter().any(|b| b.outcome == Outcome::Killed) {
            return Some(image as f32 * DT);
        }
    }
    None
}

/// Réussites sur dix, et la plus longue.
fn ten(prey_top: f32, leap: Leap) -> (usize, f32) {
    let won: Vec<f32> = (1..=10)
        .filter_map(|seed| chase(seed, prey_top, leap))
        .collect();
    (won.len(), won.iter().copied().fold(0.0, f32::max))
}

/// Règle 40, contre une proie de même pointe que nous. La vraie pointe des espèces se mesure dans le
/// pont, qui connaît leurs corps ; [`a_hunt_by_speed`] dit ce qui en dépend.
#[test]
fn a_stalker_kills_and_a_runner_does_not() {
    let (sneaking, longest) = ten(TOP, CLOSE);
    let (running, _) = ten(TOP, None);
    println!("tapi {sneaking}/10 ({longest:.0} s au plus), en courant {running}/10");
    assert!(sneaking >= 6, "tapi : {sneaking}/10");
    assert!(running <= 3, "en courant : {running}/10");
}

/// Aux deux bouts des pointes que nos proies peuvent avoir : 75 % de la nôtre, l'affût réussit ; 120 %,
/// courir de loin réussit trois fois sur dix au plus. L'autre chiffre se lit, il ne se juge pas.
#[test]
fn a_slow_prey_is_stalked_and_a_fast_one_is_rarely_run_down() {
    let slow = [CLOSE, None].map(|leap| ten(0.75 * TOP, leap).0);
    let fast = [CLOSE, None].map(|leap| ten(1.2 * TOP, leap).0);
    println!("75 % : tapi {}/10, en courant {}/10", slow[0], slow[1]);
    println!("120 % : tapi {}/10, en courant {}/10", fast[0], fast[1]);
    assert!(slow[0] >= 6 && fast[1] <= 3, "{slow:?} {fast:?}");
}

/// `cargo test -p core_sim --test herds_bite a_hunt_by_speed -- --ignored --nocapture`
#[test]
#[ignore = "un tableau à lire, pas une vérification"]
fn a_hunt_by_speed() {
    println!("| Pointe de la proie / la nôtre | Bond à 4,8 m | À 6 m | À 8 m | En courant |");
    println!("|---|---|---|---|---|");
    for percent in (60..=150).step_by(10) {
        let top = TOP * percent as f32 / 100.0;
        let cells = [CLOSE, Some(6.0), Some(8.0), None].map(|leap| {
            let (won, longest) = ten(top, leap);
            format!("{won}/10, {longest:.0} s")
        });
        println!("| {percent} % | {} |", cells.join(" | "));
    }
}
