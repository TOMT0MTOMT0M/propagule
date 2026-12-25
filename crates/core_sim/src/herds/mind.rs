//! La conduite d'un groupe éveillé. Le groupe a une humeur, chaque bête une occupation ; ce que
//! l'espèce fait face au joueur vient de `fauna::react`. Mètres et secondes, dans le repère du
//! groupe (origine : sa place de semis). Flottants : du mouvement, rien qui se sauvegarde.

use super::sow::{Group, MOST};
use super::way::{add, dot, heading_of, length, sub, toward, turn, Eyes, V2};
use super::{apart, Beast, Build, Kind, Player, Posture, Terrain};
use crate::fauna::{react, Diet, Reaction, Scene, Temperament};
use crate::{Rng, Vec2};
use std::f32::consts::PI;

/// Réglages, provisoires. Mètres, secondes, ou parts du rayon de bruit du joueur.
mod tuning {
    /// Une bête paisible lève la tête à tant de rayons de bruit du joueur, et s'écarte à tant ;
    /// bornes en mètres. Au-dessous d'un rayon, `react` la fait fuir.
    pub const NOTICE: f32 = 3.5;
    pub const NOTICE_WITHIN: (f32, f32) = (10.0, 45.0);
    pub const EASE: f32 = 2.0;
    pub const EASE_WITHIN: (f32, f32) = (4.0, 30.0);
    /// Une sociable laisse venir de plus près, mais à tant de mètres au moins de l'endroit où nous
    /// l'effrayons : là où elle nous entend, et à `STARTLE` au plus (`STARTLE_MM` de `react.rs`).
    pub const EASE_SOCIABLE: f32 = 1.2;
    pub const EASE_MARGIN: f32 = 3.0;
    pub const STARTLE: f32 = 12.0;
    /// Quand c'est nous qui avançons : de quoi se retourner et prendre son pas.
    pub const EASE_COMING: f32 = 6.0;
    /// Curieuse, elle s'arrête à tant de mètres du bruit que ferait notre premier pas : à l'arrêt, on
    /// n'est entendu que de 4 m, mais de 8 m dès qu'on marche. Tapi, on la laisse venir plus près.
    pub const CURIOUS_MARGIN: f32 = 5.0;
    pub const WALKED: f32 = 8.0;
    pub const CROUCHED: f32 = 2.0;
    /// Le joueur vient vers elles, en m/s : elles l'attendent au lieu d'avancer.
    pub const COMING: f32 = 0.4;
    /// Une espèce qui nous accompagne s'arrête à tant de rayons.
    pub const FOLLOW_STOP: f32 = 1.6;
    /// Elle regarde ainsi un moment, puis s'en désintéresse.
    pub const CURIOUS_FOR: f32 = 25.0;
    pub const CURIOUS_REST: f32 = 60.0;
    /// Un joueur immobile finit par ne plus compter, tant qu'il ne vient pas de tant plus près.
    pub const USED_AFTER: f32 = 14.0;
    pub const USED_STEP: f32 = 3.0;
    /// La fuite s'arrête à cette distance, ou quand plus rien ne l'entretient.
    pub const FLIGHT_FAR: f32 = 45.0;
    pub const FLIGHT_LEAST: f32 = 2.5;
    pub const FLIGHT_QUIET: f32 = 5.0;
    /// Allures de fuite et d'écart, en parts de la pointe.
    pub const FLIGHT_PACE: f32 = 0.95;
    pub const EASE_PACE: f32 = 0.45;
    pub const HUNT_PACE: f32 = 0.9;
    /// Annonce d'une charge ou d'une chasse (règle 25). Un dixième de marge sur 1,5 s.
    pub const WARNING: f32 = 1.6;
    /// Durée au plus, repos ensuite, et distance au-delà de laquelle on ne poursuit pas (règle 26).
    pub const CHARGE_FOR: f32 = 4.0;
    pub const HUNT_FOR: f32 = 13.0;
    pub const REST: f32 = 8.0;
    pub const HUNT_REST: f32 = 30.0;
    pub const CHASE: f32 = 40.0;
    /// Devant un joueur à l'abri, une menace dure tant, puis le groupe rentre chez lui.
    pub const SIEGE: f32 = 12.0;
    /// Jeu laissé entre deux corps qui se touchent.
    pub const TOUCH: f32 = 0.3;
    /// Un cap où l'on n'avance pas s'évite, à tant de radians près, le temps de faire tant de
    /// mètres (secondes bornées).
    pub const SHUN: f32 = 1.0;
    pub const SHUN_OVER: f32 = 20.0;
    pub const SHUN_FOR: (f32, f32) = (3.0, 12.0);
    pub const TRIES: u32 = 4;
    /// Entre deux déplacements du groupe, et leur longueur.
    pub const STAY: (f32, f32) = (35.0, 80.0);
    pub const SHIFT: (f32, f32) = (12.0, 24.0);
    /// Au-delà, le groupe rentre vers sa place.
    pub const ROAM: f32 = 35.0;
    /// Freinage sur lequel une bête compte, en m/s².
    pub const BRAKE: f32 = 3.0;
}
use tuning::*;

/// Caps essayés de part et d'autre du cap voulu, en radians.
const TURNS: [f32; 12] = [
    0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.3, -2.3, PI,
];
/// Caps essayés pour le groupe entier.
const WAYS: usize = 16;
/// Dont tant par pas : le regard au loin est ce qui lit le plus de sol.
const WAYS_A_STEP: usize = 2;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Mood {
    Calm,
    /// Vers un autre coin.
    Shift,
    /// Têtes levées : après une alerte, ou parce que le joueur est en vue.
    Wary,
    Curious,
    Ease,
    Flight,
}

/// Ce qu'une bête regarde.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Gaze {
    /// Rien de précis.
    Ahead,
    /// Au loin : elle a levé la tête d'elle-même.
    Afar(V2),
    /// Le joueur, qu'elle a perçu.
    Player(V2),
}

impl Gaze {
    fn at(self) -> Option<V2> {
        match self {
            Self::Ahead => None,
            Self::Afar(at) | Self::Player(at) => Some(at),
        }
    }
}

/// Une bête d'un autre groupe ou du même, dans le monde.
pub struct Neighbour {
    id: u32,
    at: Vec2,
    velocity: V2,
    radius: f32,
}

struct Mind {
    id: u32,
    seed: u64,
    rng: Rng,
    // Ce que l'appelant a rendu.
    at: V2,
    heading: f32,
    speed: f32,
    // Ce que la bête veut.
    course: f32,
    /// En m/s.
    pace: f32,
    posture: Posture,
    gaze: Gaze,
    // Son occupation : reste à faire, petit but, tête levée depuis la dernière fois.
    left: f32,
    goal: Option<V2>,
    since_look: f32,
    reflex: f32,
    facing: bool,
    // Sa conduite : prochain regard au sol, place libre devant, dernier côté pris.
    think: f32,
    room: f32,
    side: f32,
    mark: V2,
    marked: f32,
    /// Dont le temps passé derrière une voisine.
    jam: f32,
    /// Mal placée : dans l'eau, ou sur un versant trop raide. Revu de temps en temps.
    lost: bool,
    check: f32,
    /// Caps où quelque chose d'invisible l'a arrêtée, et temps qui reste à les éviter.
    shunned: Vec<(f32, f32)>,
    tries: u32,
    /// Elle vient de s'y heurter.
    bumped: bool,
    // Face au joueur.
    foe: V2,
    foe_radius: f32,
    far: f32,
    reaction: Reaction,
    /// Annonce affichée sans interruption jusqu'ici, plafonnée à [`WARNING`].
    warned: f32,
    pressing: f32,
    from: V2,
    charged: bool,
    rest: f32,
    struck: f32,
    strikes: bool,
    /// Le joueur est là où elle ne peut pas le charger, et le temps passé à l'y menacer.
    refuge: bool,
    besieged: f32,
}

pub struct Herd {
    group: u32,
    species: u32,
    origin: Vec2,
    mood: Mood,
    clock: f32,
    /// Le joueur le plus proche : sa place, sa distance, son bruit, sa vitesse vers le groupe.
    foe: V2,
    far: f32,
    noise: f32,
    closing: f32,
    /// Distance à laquelle on s'est fait à lui.
    used: f32,
    quiet: f32,
    /// Cap commun de fuite, et temps avant de le revoir.
    way: f32,
    review: f32,
    scan: Scan,
    next_shift: f32,
    corner: V2,
    home: V2,
    fails: u32,
    bored: f32,
    /// Lassé d'un joueur à l'abri, le groupe rentre sans plus s'occuper de lui.
    leaving: bool,
    minds: Vec<Mind>,
}

/// Le choix d'un cap commun, étalé sur plusieurs pas.
#[derive(Clone, Copy, Debug, Default)]
struct Scan {
    /// Caps déjà vus, le premier droit à l'opposé du joueur, les autres de part et d'autre.
    seen: usize,
    base: f32,
    best: f32,
    way: f32,
    /// Le premier choix d'une alerte sert à mesure ; les suivants attendent la fin.
    settled: bool,
}

fn between(rng: &mut Rng, (low, high): (f32, f32)) -> f32 {
    low + (high - low) * rng.below(1_000) as f32 / 999.0
}

fn unit(v: V2) -> V2 {
    let l = length(v);
    if l > 1e-4 {
        [v[0] / l, v[1] / l]
    } else {
        [0.0; 2]
    }
}

impl Build {
    /// Marche tranquille : un nombre de Froude de 0,2 sur la patte, sous le tiers de la pointe.
    fn stroll(&self) -> f32 {
        (0.2 * 9.81 * self.leg).sqrt().min(0.33 * self.sprint)
    }

    /// Écart entre deux places d'un coin à brouter.
    fn spacing(&self) -> f32 {
        2.0 * self.radius + 2.0
    }

    /// Le moins qu'il faut entre deux bêtes posées ou arrêtées, de milieu à milieu.
    fn clearance(&self) -> f32 {
        2.0 * self.radius + 0.8
    }
}

impl Mind {
    fn new(id: u32, seed: u64, at: V2) -> Self {
        let mut rng = Rng::new(seed);
        let heading = between(&mut rng, (-PI, PI));
        Self {
            id,
            seed,
            at,
            heading,
            speed: 0.0,
            course: heading,
            pace: 0.0,
            posture: Posture::Graze,
            gaze: Gaze::Ahead,
            left: between(&mut rng, (1.0, 9.0)),
            goal: None,
            since_look: between(&mut rng, (0.0, 10.0)),
            reflex: 0.0,
            facing: false,
            think: between(&mut rng, (0.0, 0.3)),
            room: 0.0,
            side: 0.0,
            mark: at,
            marked: 0.0,
            jam: 0.0,
            lost: false,
            check: 0.0,
            shunned: Vec::new(),
            tries: 0,
            bumped: false,
            foe: [0.0; 2],
            foe_radius: 0.0,
            far: f32::MAX,
            reaction: Reaction::Ignore,
            warned: 0.0,
            pressing: 0.0,
            from: at,
            charged: false,
            rest: 0.0,
            struck: 0.0,
            strikes: false,
            refuge: false,
            besieged: 0.0,
            rng,
        }
    }

    /// S'arrête, et garde le cap de son corps.
    fn stand(&mut self, posture: Posture) {
        self.posture = posture;
        self.pace = 0.0;
        self.course = self.heading;
        self.goal = None;
        self.tries = 0;
        self.start_from_here();
    }

    /// Renonce, et oublie tout de la rencontre : il lui faudra une annonce entière pour charger.
    fn forget(&mut self) {
        self.give_up();
        (self.warned, self.besieged, self.charged) = (0.0, 0.0, false);
        self.rest = HUNT_REST;
    }

    /// Repart de zéro pour juger si elle avance.
    fn start_from_here(&mut self) {
        (self.mark, self.marked, self.jam) = (self.at, 0.0, 0.0);
    }

    /// La charge s'arrête là. Même interrompue, c'était sa charge.
    fn give_up(&mut self) {
        self.charged |= self.pressing > 0.0;
        self.pressing = 0.0;
    }

    fn shun(&mut self, wall: (f32, f32)) {
        self.shunned.truncate(2);
        self.shunned.insert(0, wall);
        self.think = 0.0;
    }

    fn shuns(&self, course: f32) -> bool {
        let near = |shunned: &(f32, f32)| turn(shunned.0, course).abs() < SHUN;
        self.shunned.iter().any(near)
    }

    /// S'arrête, tête levée vers `at` ; ne tourne le corps que si c'est dans son dos.
    fn watch(&mut self, at: V2) {
        self.stand(Posture::Watch);
        self.gaze = Gaze::Player(at);
        self.since_look = 0.0;
        let to = heading_of(sub(at, self.at));
        let off = turn(self.heading, to).abs();
        self.facing = off > if self.facing { 0.8 } else { 1.9 };
        if self.facing {
            self.course = to;
        }
    }

    /// Un regard au loin, au hasard, un peu devant.
    fn look_out(&mut self) {
        let to = self.heading + between(&mut self.rng, (-1.4, 1.4));
        let far = add(self.at, toward(to), 25.0);
        self.stand(Posture::Watch);
        self.gaze = Gaze::Afar(far);
        self.since_look = 0.0;
        self.left = between(&mut self.rng, (2.5, 7.0));
    }

    /// Va dans cette direction : contourne ce qui ne se marche pas, garde de quoi s'arrêter, cède à
    /// ses voisines. Faux si la bête n'avance plus.
    fn go<T: Terrain>(
        &mut self,
        wish: V2,
        speed: f32,
        around: &[Around],
        eyes: &mut Eyes<T>,
        delta: f32,
    ) -> bool {
        // Les voisines d'abord : on s'en écarte avant de regarder le sol.
        let mut way = unit(wish);
        for near in around {
            let apart = sub(self.at, near.at);
            let gap = length(apart);
            let keep = near.reach + 1.5;
            if gap < keep {
                way = add(way, unit(apart), 3.0 * (1.0 - gap / keep));
            }
        }
        let wanted = heading_of(if length(way) > 0.05 { way } else { wish });
        self.think -= delta;
        let look = 1.5 + self.leg_room(eyes.leg, speed);
        if self.think <= 0.0 {
            self.think = if speed > 2.0 { 0.2 } else { 0.35 };
            let mut best = f32::MAX;
            let keen = if speed > 2.0 { 0.0 } else { 0.25 };
            for off in TURNS {
                if 0.8 * off.abs() - 0.3 >= best {
                    // Les caps s'écartent de plus en plus : aucun autre ne fera mieux.
                    break;
                }
                let run = eyes.run(self.at, toward(wanted + off), look);
                let blocked = 1.0 - (run.free / look).min(1.0);
                let same = if off * self.side > 0.0 { 0.3 } else { 0.0 };
                let shunned = self.shuns(wanted + off);
                let wall = if shunned { 3.0 } else { 0.0 };
                // Entre deux caps qui se valent, celui du corps : sinon, au pas, elle hésite sur place.
                let turned = keen * turn(self.heading, wanted + off).abs();
                let cost =
                    0.8 * off.abs() + 3.5 * blocked + 0.4 * run.trouble + wall + turned - same;
                if cost < best {
                    best = cost;
                    self.course = wanted + off;
                    self.room = if run.trouble > 0.0 { look } else { run.free };
                }
                if off == 0.0 && blocked <= 0.0 && run.trouble <= 0.0 && !shunned {
                    break;
                }
            }
            let off = turn(wanted, self.course);
            if off.abs() > 0.01 {
                self.side = off.signum();
            }
        }
        // De quoi s'arrêter avant le bout de la place libre.
        let mut pace = speed.min((2.0 * BRAKE * (self.room - 0.4).max(0.0)).sqrt());
        let free = 0.5 * pace;
        let ahead = toward(self.course);
        for near in around {
            let to = sub(near.at, self.at);
            let gap = length(to) - near.reach;
            if gap < 0.6 * speed + 0.5 && dot(unit(to), ahead) > 0.6 {
                let theirs = dot(near.velocity, ahead).max(0.0);
                pace = pace.min(theirs + gap.max(0.0));
            }
        }
        self.jam += if pace < free { delta } else { 0.0 };
        self.pace = pace;

        self.marked += delta;
        if self.marked < if speed > 2.0 { 1.5 } else { 3.0 } {
            return true;
        }
        let moved = length(sub(self.at, self.mark));
        let hoped = 0.25 * speed * self.marked;
        let crowded = self.jam > 0.5 * self.marked;
        self.start_from_here();
        // Glisser le long d'un mur n'est pas avancer.
        if moved < hoped.clamp(0.4, 1.0) {
            if !crowded {
                // Un solide que `Terrain` ne montre pas : on le contourne.
                let long = (SHUN_OVER / speed.max(0.1)).clamp(SHUN_FOR.0, SHUN_FOR.1);
                self.shun((self.course, long));
                self.bumped = true;
            }
            return false;
        }
        true
    }

    /// Ce qu'il faut voir devant soi à cette allure.
    fn leg_room(&self, leg: f32, speed: f32) -> f32 {
        let v = self.speed.max(speed);
        leg + 0.6 * v + v * v / (2.0 * BRAKE)
    }
}

/// L'espèce nous tolère : même une craintive ne fuirait plus. Lu dans `react`, pour ne pas recopier
/// ses paliers.
fn at_peace(kind: &Kind) -> bool {
    let heard = Scene {
        heard: true,
        ..Scene::default()
    };
    react(Temperament::Fearful, kind.gap, kind.trust, &heard) != Reaction::Flee
}

/// L'espèce nous accompagne : elle vient même quand elle nous entend.
fn follows(kind: &Kind) -> bool {
    let heard = Scene {
        heard: true,
        ..Scene::default()
    };
    react(kind.temperament, kind.gap, kind.trust, &heard) == Reaction::Approach
}

/// Une voisine vue du groupe : `reach` est la distance où les deux corps se touchent.
struct Around {
    at: V2,
    velocity: V2,
    reach: f32,
}

impl Herd {
    /// `places` : où les bêtes s'étaient endormies ; sinon, leurs places de semis, écartées si le
    /// corps est grand.
    pub fn new<T: Terrain>(
        group: &Group,
        places: Option<Vec<Vec2>>,
        build: &Build,
        terrain: &mut T,
    ) -> Self {
        let rel = |at: &Vec2| {
            let by = apart(group.at, *at);
            [by.x as f32 / 1_000.0, by.y as f32 / 1_000.0]
        };
        let places: Vec<V2> = match places {
            Some(places) => places.iter().map(rel).collect(),
            None => {
                let sown: Vec<V2> = group.places.iter().map(rel).collect();
                let mut eyes = Eyes {
                    terrain,
                    origin: group.at,
                    leg: build.leg,
                };
                room_for(&sown, build.clearance(), &mut eyes)
            }
        };
        let mut rng = Rng::new(group.seed);
        Self {
            group: group.id,
            species: group.species,
            origin: group.at,
            mood: Mood::Calm,
            clock: 0.0,
            foe: [0.0; 2],
            far: f32::MAX,
            noise: 0.0,
            closing: 0.0,
            used: f32::MAX,
            quiet: 0.0,
            way: 0.0,
            review: 0.0,
            scan: Scan::default(),
            next_shift: between(&mut rng, STAY),
            corner: places[0],
            home: [0.0; 2],
            fails: 0,
            bored: 0.0,
            leaving: false,
            minds: (places.iter().enumerate())
                .map(|(rank, at)| {
                    let (id, seed) = group.beast(rank);
                    Mind::new(id, seed, *at)
                })
                .collect(),
        }
    }

    pub fn species(&self) -> usize {
        self.species as usize
    }

    fn world(&self, at: V2) -> Vec2 {
        let mm = at.map(|v| (v * 1_000.0).round() as i32);
        Vec2 {
            x: self.origin.x + mm[0],
            y: self.origin.y + mm[1],
        }
    }

    fn rel(&self, at: Vec2) -> V2 {
        let by = apart(self.origin, at);
        [by.x as f32 / 1_000.0, by.y as f32 / 1_000.0]
    }

    fn center(&self) -> V2 {
        let sum = (self.minds.iter()).fold([0.0; 2], |sum, m| add(sum, m.at, 1.0));
        sum.map(|v| v / self.minds.len().max(1) as f32)
    }

    /// Place de la bête la plus au milieu : le centre, lui, peut tomber dans l'eau.
    fn inmost(&self) -> V2 {
        let center = self.center();
        let near = |m: &Mind| length(sub(m.at, center));
        let inmost = (self.minds.iter()).min_by(|a, b| near(a).total_cmp(&near(b)));
        inmost.map_or(center, |m| m.at)
    }

    fn middle(&self) -> Vec2 {
        self.world(self.center())
    }

    pub fn places(&self) -> Vec<Vec2> {
        self.minds.iter().map(|m| self.world(m.at)).collect()
    }

    pub fn moved(&mut self, id: u32, at: Vec2, heading: f32, speed: f32) {
        let at = self.rel(at);
        if let Some(mind) = self.minds.get_mut((id % MOST) as usize) {
            (mind.at, mind.heading, mind.speed) = (at, heading, speed);
        }
    }

    pub fn crowd(&self, radius: f32) -> Vec<Neighbour> {
        (self.minds.iter())
            .map(|m| Neighbour {
                id: m.id,
                at: self.world(m.at),
                velocity: toward(m.heading).map(|v| v * m.speed),
                radius,
            })
            .collect()
    }

    /// Ce que chaque bête perçoit, et ce que son espèce en fait.
    pub fn sense(&mut self, delta: f32, kind: &Kind, players: &[Player]) {
        let seen: Vec<(V2, &Player)> = players.iter().map(|p| (self.rel(p.at), p)).collect();
        let was = (self.foe, self.far);
        self.far = f32::MAX;
        for mind in &mut self.minds {
            let near = seen
                .iter()
                .map(|(at, p)| (length(sub(*at, mind.at)), *at, *p));
            let Some((far, at, player)) = near.min_by(|a, b| a.0.total_cmp(&b.0)) else {
                continue;
            };
            (mind.foe, mind.far) = (at, far);
            mind.foe_radius = player.radius_mm as f32 / 1_000.0;
            mind.shunned.iter_mut().for_each(|s| s.1 -= delta);
            mind.shunned.retain(|s| s.1 > 0.0);
            mind.rest = (mind.rest - delta).max(0.0);
            mind.struck = (mind.struck - delta).max(0.0);
            if player.struck == Some(mind.id) {
                (mind.struck, mind.rest) = (10.0, 0.0);
            }
            if far > 60.0 {
                mind.charged = false;
            }
            // Les mêmes refuges que `react`. En sortir redonne droit à une annonce entière.
            let refuge = player.sheltered || (player.in_water && kind.gap <= 1);
            if mind.refuge && !refuge {
                mind.warned = 0.0;
            }
            mind.refuge = refuge;
            let distance_mm = (far * 1_000.0) as i32;
            mind.reaction = react(
                kind.temperament,
                kind.gap,
                kind.trust,
                &Scene {
                    distance_mm,
                    heard: distance_mm <= player.noise_mm,
                    wounded: player.wounded,
                    sheltered: player.sheltered,
                    in_water: player.in_water,
                    night: player.night,
                    young: player.young,
                    attacked: mind.struck > 0.0,
                    charged: mind.charged,
                },
            );
            if mind.rest > 0.0 && mind.reaction.presses() {
                mind.reaction = Reaction::Ignore;
            }
            if !mind.reaction.presses() {
                mind.besieged = 0.0;
            }
            if far < self.far {
                (self.far, self.foe) = (far, at);
                self.noise = player.noise_mm as f32 / 1_000.0;
            }
        }
        // Sa vitesse vers le groupe, lissée ; un saut de place (réveil, voyage) ne compte pas.
        let by = sub(self.foe, was.0);
        let toward_us = dot(by, unit(sub(self.center(), self.foe))) / delta.max(1e-3);
        let closing = if was.1 == f32::MAX || toward_us.abs() > 40.0 {
            0.0
        } else {
            toward_us
        };
        self.closing += (closing - self.closing) * (1.0 - (-3.0 * delta).exp());
    }

    /// Qui presse le joueur : nouvelle venue ou non, distance, numéro, réaction.
    pub fn pressing(&self) -> impl Iterator<Item = (bool, i32, u32, Reaction)> + '_ {
        (self.minds.iter())
            .filter(|_| self.mood != Mood::Flight)
            .map(|m| {
                let fresh = m.warned <= 0.0 && m.pressing <= 0.0;
                (fresh, (m.far * 1_000.0) as i32, m.id, m.reaction)
            })
    }

    pub fn act<T: Terrain>(
        &mut self,
        delta: f32,
        kind: &Kind,
        build: &Build,
        allowed: &[u32],
        crowd: &[Neighbour],
        terrain: &mut T,
    ) {
        let mut eyes = Eyes {
            terrain,
            origin: self.origin,
            leg: build.leg,
        };
        self.clock += delta;
        self.feel(delta, kind);
        match self.mood {
            Mood::Flight | Mood::Ease => self.review_way(delta, &mut eyes),
            Mood::Calm => self.plan_shift(delta, build, &mut eyes),
            _ => {}
        }

        let crowd: Vec<(u32, Around)> = (crowd.iter())
            .map(|n| {
                let around = Around {
                    at: self.rel(n.at),
                    velocity: n.velocity,
                    reach: n.radius + build.radius,
                };
                (n.id, around)
            })
            .collect();
        let center = self.center();
        let mut minds = std::mem::take(&mut self.minds);
        for mind in &mut minds {
            let near = |n: &&(u32, Around)| n.0 != mind.id && length(sub(n.1.at, mind.at)) < 14.0;
            let around: Vec<Around> = (crowd.iter().filter(near))
                .map(|(_, a)| Around { ..*a })
                .collect();
            mind.since_look += delta;
            let mut on = Turn {
                delta,
                build,
                around: &around,
                eyes: &mut eyes,
            };
            mind.strikes = false;
            if self.mood != Mood::Flight && mind.reaction.presses() {
                press(mind, kind, allowed, &mut on);
            } else {
                mind.give_up();
                self.behave(mind, center, kind, &mut on);
            }
            if mind.posture != Posture::Threaten {
                // Une annonce ne vaut que pour ce qui la suit aussitôt (règle 25).
                mind.warned = 0.0;
            }
        }
        self.minds = minds;
        if self.minds.iter().any(|m| m.besieged > SIEGE) {
            self.go_home(build);
        }
        self.warn_of_a_wall();
        self.post_a_lookout();
        if self.mood == Mood::Shift && self.clock > 1.0 {
            let there = self.minds.iter().all(|m| m.posture != Posture::Walk);
            if there || self.clock > 45.0 {
                self.enter(Mood::Calm);
            }
        }
    }

    /// Quand un tiers du groupe s'est heurté à un solide que le sol ne montre pas, tout le groupe
    /// l'évite, et son cap commun se revoit tout de suite. Une seule bête contourne son arbre.
    fn warn_of_a_wall(&mut self) {
        let mut wall = None;
        for mind in &mut self.minds {
            if std::mem::take(&mut mind.bumped) {
                wall = mind.shunned.first().copied();
            }
        }
        let Some(wall) = wall else {
            return;
        };
        let hurt = self.minds.iter().filter(|m| !m.shunned.is_empty()).count();
        if hurt < 2 || hurt * 3 < self.minds.len() {
            return;
        }
        for mind in &mut self.minds {
            if !mind.shuns(wall.0) {
                mind.shun(wall);
            }
        }
        (self.scan.seen, self.review) = (0, 0.0);
    }

    fn enter(&mut self, mood: Mood) {
        if self.mood == mood {
            return;
        }
        // L'alerte part de qui a vu, et gagne les voisines.
        let first = (self.minds.iter()).min_by(|a, b| a.far.total_cmp(&b.far));
        let first = first.map_or([0.0; 2], |m| m.at);
        let (slow, spread) = match mood {
            Mood::Flight => ((0.05, 0.25), 25.0),
            _ => ((0.2, 0.9), 9.0),
        };
        let curious = self.mood == Mood::Curious;
        for mind in &mut self.minds {
            if curious {
                // Serrées pour nous voir, elles se gênent et croient à un mur : le chemin par où
                // elles sont venues reste ouvert.
                mind.shunned.clear();
            }
            let up = mind.posture != Posture::Graze;
            let lag = between(&mut mind.rng, slow) + length(sub(mind.at, first)) / spread;
            mind.reflex = if up { 0.3 * lag } else { lag };
            mind.think = 0.0;
            mind.start_from_here();
        }
        if mood == Mood::Calm {
            if self.mood != Mood::Shift {
                // Après une alerte, on broute là où l'on est ; le retour viendra plus tard.
                self.corner = self.inmost();
            }
            for mind in &mut self.minds {
                // Les têtes se baissent l'une après l'autre.
                mind.left = between(&mut mind.rng, (0.0, 3.0));
                mind.goal = None;
            }
            self.next_shift = between(&mut self.minds[0].rng, STAY);
        }
        (self.mood, self.clock, self.review) = (mood, 0.0, 0.0);
        self.scan = Scan::default();
    }

    /// L'humeur du groupe, d'après ce que ses bêtes perçoivent.
    fn feel(&mut self, delta: f32, kind: &Kind) {
        self.bored = (self.bored - delta).max(0.0);
        let any = |r: Reaction| self.minds.iter().any(|m| m.reaction == r);
        if any(Reaction::Flee) {
            self.quiet = 0.0;
            self.used = f32::MAX;
            return self.enter(Mood::Flight);
        }
        self.quiet += delta;
        if self.mood == Mood::Flight {
            let far = self.far > FLIGHT_FAR && self.clock > FLIGHT_LEAST;
            let spent = self.quiet > FLIGHT_QUIET;
            if far || spent {
                self.enter(Mood::Wary);
            }
            return;
        }
        self.leaving &= self.mood == Mood::Shift;
        if self.leaving {
            return;
        }
        let peace = at_peace(kind);
        let sociable = kind.temperament == Temperament::Sociable;
        let shy = !peace
            && match kind.temperament {
                Temperament::Fearful | Temperament::Sociable => true,
                Temperament::Hunting => kind.gap < 0,
                Temperament::Territorial => false,
            };
        let ease = if sociable {
            let startle = self.noise.min(STARTLE);
            let margin = if self.closing > COMING {
                EASE_COMING
            } else {
                EASE_MARGIN
            };
            (EASE_SOCIABLE * self.noise).max(startle + margin)
        } else {
            EASE * self.noise
        };
        let ease = ease.clamp(EASE_WITHIN.0, EASE_WITHIN.1);
        // Une fois en route, on s'écarte un peu plus loin que le seuil.
        let ease = ease * if self.mood == Mood::Ease { 1.3 } else { 1.0 };
        if shy && self.far < ease {
            self.used = f32::MAX;
            return self.enter(Mood::Ease);
        }
        if any(Reaction::Approach) && (self.bored <= 0.0 || follows(kind)) {
            if self.mood == Mood::Curious && self.clock > CURIOUS_FOR {
                self.bored = CURIOUS_REST;
                self.used = self.far;
                return self.enter(Mood::Calm);
            }
            return self.enter(Mood::Curious);
        }
        let notice = (self.noise * NOTICE).clamp(NOTICE_WITHIN.0, NOTICE_WITHIN.1);
        if self.far > notice * 1.2 {
            self.used = f32::MAX;
        }
        let pressed = self.minds.iter().any(|m| m.reaction.presses());
        if pressed || self.far < notice.min(self.used - USED_STEP) {
            self.enter(Mood::Wary);
            if !pressed && self.clock > USED_AFTER && self.closing < 0.3 {
                self.used = self.far;
                self.enter(Mood::Calm);
            }
        } else if matches!(self.mood, Mood::Ease | Mood::Curious) {
            self.enter(Mood::Wary);
        } else if self.mood == Mood::Wary && self.clock > 5.0 {
            self.enter(Mood::Calm);
        }
    }

    /// Le cap commun pour s'éloigner : loin du joueur, là où le sol reste libre le plus longtemps.
    /// Un cul-de-sac compte moins qu'un côté ouvert, et l'on ne repasse pas contre le joueur.
    fn review_way<T: Terrain>(&mut self, delta: f32, eyes: &mut Eyes<T>) {
        self.review -= delta;
        if self.review > 0.0 {
            return;
        }
        let reach = if self.mood == Mood::Flight {
            40.0
        } else {
            20.0
        };
        let from = self.inmost();
        let to_foe = sub(self.foe, from);
        let away = unit(to_foe).map(|v| -v);
        let mut scan = self.scan;
        if scan.seen == 0 {
            (scan.base, scan.best) = (heading_of(away), f32::MIN);
        }
        let clear = !eyes.bad(from);
        for k in scan.seen..scan.seen + WAYS_A_STEP {
            let side = if k % 2 == 1 { 1.0 } else { -1.0 };
            let way = scan.base + side * k.div_ceil(2) as f32 * 2.0 * PI / WAYS as f32;
            let dir = toward(way);
            let run = eyes.glance(from, dir, reach, clear);
            let mut score = 1.6 * (run.free / reach).min(1.0) + dot(dir, away) - 0.1 * run.trouble;
            // Un solide que le sol ne montre pas : celles qui s'y sont heurtées le disent.
            let hurt = self.minds.iter().filter(|m| m.shuns(way)).count();
            score -= 2.5 * hurt as f32 / self.minds.len() as f32;
            if scan.settled {
                score += 0.5 * dot(dir, toward(self.way));
            }
            let along = dot(to_foe, dir);
            if along > 0.0 {
                let beside = length(sub(to_foe, dir.map(|v| v * along)));
                score -= 1.5 * (1.0 - beside / 12.0).max(0.0);
            }
            if score > scan.best {
                (scan.best, scan.way) = (score, way);
            }
        }
        scan.seen += WAYS_A_STEP;
        let done = scan.seen >= WAYS;
        if done || !scan.settled {
            self.way = scan.way;
        }
        if done {
            (scan.seen, scan.settled, self.review) = (0, true, 0.5);
        }
        self.scan = scan;
    }

    /// De temps en temps, un autre coin ; trop loin de sa place, on y revient.
    fn plan_shift<T: Terrain>(&mut self, delta: f32, build: &Build, eyes: &mut Eyes<T>) {
        self.next_shift -= delta;
        if self.next_shift > 0.0 {
            return;
        }
        let from = self.inmost();
        let back = sub(self.home, from);
        let homesick = length(back) > ROAM;
        let rng = &mut self.minds[0].rng;
        for _ in 0..6 {
            let way = if homesick {
                heading_of(back) + between(rng, (-0.7, 0.7))
            } else {
                between(rng, (-PI, PI))
            };
            let far = between(rng, SHIFT) + 2.0 * build.radius;
            let corner = add(from, toward(way), far);
            if length(sub(corner, self.foe)) < 1.3 * self.noise * NOTICE.min(3.0)
                || eyes.run(from, toward(way), far + 2.0).free < far
            {
                continue;
            }
            (self.corner, self.fails) = (corner, 0);
            for rank in 0..self.minds.len() {
                self.minds[rank].goal = Some(self.slot(rank, build));
            }
            return self.enter(Mood::Shift);
        }
        self.next_shift = 8.0;
        self.fails += 1;
        if homesick && self.fails >= 5 {
            // Le chemin du retour est coupé : ce coin fera l'affaire.
            (self.home, self.fails) = (from, 0);
        }
    }

    /// Assez menacé : tout le groupe rentre, et se repose comme après une chasse.
    fn go_home(&mut self, build: &Build) {
        self.enter(Mood::Shift);
        (self.corner, self.leaving) = (self.home, true);
        for rank in 0..self.minds.len() {
            let goal = self.slot(rank, build);
            let mind = &mut self.minds[rank];
            mind.forget();
            mind.stand(Posture::Watch);
            mind.goal = Some(goal);
        }
    }

    /// Place d'une bête dans le coin du groupe : une spirale, la première au milieu.
    fn slot(&self, rank: usize, build: &Build) -> V2 {
        let far = build.clearance() * (rank as f32).sqrt();
        add(self.corner, toward(rank as f32 * 2.4), far)
    }

    /// Une bête qui ne presse pas le joueur.
    fn behave<T: Terrain>(&self, m: &mut Mind, center: V2, kind: &Kind, on: &mut Turn<T>) {
        let build = on.build;
        let late = self.clock < m.reflex;
        let from_center = sub(m.at, center);
        let gather = |k: f32| {
            let far = length(from_center);
            let loose = ((far - 1.2 * build.spacing()) / 10.0).clamp(0.0, 1.0);
            unit(from_center).map(|v| -v * loose * k)
        };
        match self.mood {
            Mood::Flight if !late => {
                let way = toward(self.way);
                // Celles de devant se retiennent, celles de derrière donnent tout.
                let lead = (dot(from_center, way) / 8.0).clamp(-1.0, 1.0);
                let urge = if self.quiet > 1.0 && self.far > 30.0 {
                    0.65
                } else {
                    FLIGHT_PACE
                };
                let speed = build.sprint * urge * (1.0 - 0.2 * lead.max(0.0));
                m.posture = Posture::Flee;
                m.gaze = Gaze::Ahead;
                m.since_look = 0.0;
                m.go(
                    add(way, gather(0.6), 1.0),
                    speed,
                    on.around,
                    on.eyes,
                    on.delta,
                );
            }
            Mood::Ease if !late => {
                let most = EASE_PACE * build.sprint;
                let speed =
                    (1.2 * self.closing).clamp(1.2 * build.stroll(), most.max(build.stroll()));
                m.posture = Posture::Walk;
                m.gaze = Gaze::Player(self.foe);
                m.since_look = 0.0;
                let wish = add(toward(self.way), gather(0.5), 1.0);
                m.go(wish, speed, on.around, on.eyes, on.delta);
            }
            Mood::Curious if !late => {
                let friend = follows(kind);
                let stop = if friend {
                    FOLLOW_STOP * self.noise
                } else if self.noise <= CROUCHED {
                    self.noise + CURIOUS_MARGIN
                } else {
                    self.noise.max(WALKED) + CURIOUS_MARGIN
                };
                let stop = stop.max(4.0 + build.radius);
                let waits = !friend && self.closing > COMING;
                if !waits && m.far > stop + if m.pace > 0.0 { 0.0 } else { 2.0 } {
                    m.posture = Posture::Walk;
                    m.gaze = Gaze::Player(m.foe);
                    m.go(
                        sub(m.foe, m.at),
                        build.stroll(),
                        on.around,
                        on.eyes,
                        on.delta,
                    );
                } else {
                    m.watch(m.foe);
                }
            }
            Mood::Wary if !late => {
                if on.leave_bad_ground(m) {
                    m.watch(self.foe);
                }
            }
            Mood::Shift => {
                let Some(goal) = m.goal else {
                    return self.idle(m, kind, on);
                };
                on.walk_to(m, goal);
            }
            // Au calme, ou pas encore alertée.
            _ => self.idle(m, kind, on),
        }
    }

    /// Brouter : longues bouchées, quelques petits pas, la tête qui se lève sans régularité.
    fn idle<T: Terrain>(&self, m: &mut Mind, kind: &Kind, on: &mut Turn<T>) {
        let build = on.build;
        if let Some(goal) = m.goal {
            return on.walk_to(m, goal);
        }
        if !on.leave_bad_ground(m) {
            return;
        }
        m.left -= on.delta;
        // Un chasseur au repos ne broute pas.
        let rest = if kind.diet == Diet::Hunter {
            Posture::Watch
        } else {
            Posture::Graze
        };
        let looking = m.posture == Posture::Watch && rest == Posture::Graze;
        if m.left > 0.0 {
            let (posture, gaze) = if looking {
                (Posture::Watch, m.gaze)
            } else {
                (rest, Gaze::Ahead)
            };
            m.stand(posture);
            m.gaze = gaze;
            return;
        }
        let rank = (m.id % MOST) as usize;
        let slot = self.slot(rank, build);
        let strayed = length(sub(m.at, slot)) > 1.5 * build.spacing() + 3.0;
        let roll = m.rng.below(100);
        if !strayed && !looking && roll < 40 {
            return m.look_out();
        }
        m.stand(rest);
        m.gaze = Gaze::Ahead;
        m.left = between(&mut m.rng, (3.0, 14.0));
        if strayed {
            m.goal = Some(slot);
        } else if roll < 85 {
            // Un petit pas, plutôt devant, sans quitter le coin.
            let home = heading_of(sub(slot, m.at));
            let pull = (length(sub(slot, m.at)) / build.spacing()).min(1.0);
            let way = m.heading + between(&mut m.rng, (-1.0, 1.0));
            let way = way + turn(way, home) * pull;
            let far = between(&mut m.rng, (0.8, 2.5)) + 0.5 * build.radius;
            let goal = add(m.at, toward(way), far);
            let free = on
                .around
                .iter()
                .all(|n| length(sub(n.at, goal)) > n.reach + 0.5);
            if free && on.eyes.run(m.at, toward(way), far + 1.0).free >= far {
                m.goal = Some(goal);
            }
        }
        if m.goal.is_some() {
            m.think = 0.0;
            m.start_from_here();
        }
    }

    /// Au calme, une tête au moins reste levée : celle qui a brouté le plus longtemps.
    fn post_a_lookout(&mut self) {
        if !matches!(self.mood, Mood::Calm | Mood::Shift) || self.minds.len() < 2 {
            return;
        }
        if self.minds.iter().any(|m| m.posture != Posture::Graze) {
            return;
        }
        let tired = |a: &&mut Mind, b: &&mut Mind| a.since_look.total_cmp(&b.since_look);
        if let Some(mind) = self.minds.iter_mut().max_by(tired) {
            mind.look_out();
        }
    }

    pub fn tell(&self, build: &Build, players: &[Player], out: &mut Vec<Beast>) {
        let near = (players.iter()).min_by_key(|p| apart(p.at, self.middle()).length());
        let near = near.map_or(self.origin, |p| p.at);
        // Dans le même tour du monde que le joueur.
        let beside = |at: V2| {
            let by = apart(near, self.world(at));
            Vec2 {
                x: near.x + by.x,
                y: near.y + by.y,
            }
        };
        out.extend(self.minds.iter().map(|m| Beast {
            id: m.id,
            group: self.group,
            species: self.species,
            seed: m.seed,
            at: beside(m.at),
            heading: turn(0.0, m.course),
            pace: (m.pace / build.sprint.max(0.1)).clamp(0.0, 1.0),
            posture: m.posture,
            strikes: m.strikes,
            gaze: m.gaze.at().map(beside),
            wary: matches!(m.gaze, Gaze::Player(_)),
        }));
    }
}

/// Ce qu'il faut à une bête pour bouger pendant un pas.
struct Turn<'a, 'b, T> {
    delta: f32,
    build: &'a Build,
    around: &'a [Around],
    eyes: &'a mut Eyes<'b, T>,
}

impl<T: Terrain> Turn<'_, '_, T> {
    fn walk_to(&mut self, m: &mut Mind, goal: V2) {
        let to = sub(goal, m.at);
        let far = length(to);
        // Broutant, elle marche tête basse ; pour aller plus loin, elle la relève.
        let small = far < 3.5 && m.posture == Posture::Graze;
        let stroll = self.build.stroll();
        let speed = if small { 0.55 * stroll } else { stroll };
        let mut moving = far > 0.4 + 0.3 * self.build.leg;
        if moving && !m.go(to, speed.min(0.3 + far), self.around, self.eyes, self.delta) {
            // Un petit pas ne vaut pas un détour.
            m.tries += 1;
            moving = !small && m.tries < TRIES;
        }
        if !moving {
            m.stand(m.posture);
            return;
        }
        if !small {
            m.posture = Posture::Walk;
        }
        m.gaze = Gaze::Ahead;
    }

    /// Vrai si la bête est bien où elle est. Sinon (poussée dans l'eau, sur un versant trop raide),
    /// elle gagne le sol sûr le plus proche.
    fn leave_bad_ground(&mut self, m: &mut Mind) -> bool {
        m.check -= self.delta;
        if m.check <= 0.0 {
            m.check = 0.4;
            let was = m.lost;
            m.lost = self.eyes.bad(m.at);
            if m.lost && !was {
                m.think = 0.0;
            }
        }
        if m.lost {
            let speed = 1.5 * self.build.stroll();
            let way = toward(m.course);
            m.go(way, speed, self.around, self.eyes, self.delta);
            m.posture = Posture::Walk;
            m.gaze = Gaze::Ahead;
        }
        !m.lost
    }
}

/// Les places du semis, assez loin les unes des autres pour ce corps ; une place déplacée reste
/// joignable à pied depuis le milieu.
fn room_for<T: Terrain>(sown: &[V2], room: f32, eyes: &mut Eyes<T>) -> Vec<V2> {
    let mut kept: Vec<V2> = Vec::new();
    for at in sown {
        let free = |p: V2| kept.iter().all(|k| length(sub(*k, p)) >= room);
        let (far, from) = (length(*at).max(room), heading_of(*at));
        let tries = (0..40).map(|k| {
            let way = from + (k % 8) as f32 * PI / 4.0;
            (toward(way), far * (1.0 + 0.25 * (k / 8) as f32))
        });
        let mut fits = tries.filter(|(way, far)| free(way.map(|v| v * far)));
        let place = if free(*at) {
            *at
        } else {
            let fit = fits.find(|(way, far)| eyes.run([0.0; 2], *way, *far + 0.5).free >= *far);
            fit.map_or(*at, |(way, far)| way.map(|v| v * far))
        };
        kept.push(place);
    }
    kept
}

/// Menacer, charger, chasser. Rien ne part sans [`WARNING`] secondes d'annonce, face au joueur.
fn press<T: Terrain>(m: &mut Mind, kind: &Kind, allowed: &[u32], on: &mut Turn<T>) {
    if !allowed.contains(&m.id) {
        m.give_up();
        m.watch(m.foe);
        return;
    }
    let to = sub(m.foe, m.at);
    let threatens = m.reaction == Reaction::Threaten;
    if threatens {
        m.give_up();
    }
    if threatens || (m.pressing <= 0.0 && m.warned < WARNING) {
        m.warned = (m.warned + on.delta).min(WARNING);
        m.besieged += if m.refuge { on.delta } else { 0.0 };
        m.stand(Posture::Threaten);
        m.course = heading_of(to);
        m.gaze = Gaze::Player(m.foe);
        return;
    }
    let hunting = m.reaction == Reaction::Hunt;
    if m.pressing <= 0.0 {
        m.from = m.at;
        m.think = 0.0;
        m.start_from_here();
    }
    m.pressing += on.delta;
    // À +1 et au-delà, `react` poursuit dès qu'elle a chargé. À égalité, une seule charge : elle ne
    // compte qu'une fois finie.
    m.charged |= kind.gap >= 1;
    let (longest, rest, pace) = if hunting {
        (HUNT_FOR, HUNT_REST, HUNT_PACE)
    } else {
        (CHARGE_FOR, REST, 1.0)
    };
    let posture = if hunting {
        Posture::Hunt
    } else {
        Posture::Charge
    };
    if m.far < on.build.radius + m.foe_radius + TOUCH {
        // Le coup porte, même si elle n'avait pas à courir.
        m.stand(posture);
        m.course = heading_of(to);
        m.gaze = Gaze::Player(m.foe);
        (m.strikes, m.rest) = (true, REST);
        m.give_up();
        return;
    }
    if m.pressing > longest || length(sub(m.at, m.from)) > CHASE {
        m.give_up();
        m.rest = rest;
        m.watch(m.foe);
        return;
    }
    m.posture = posture;
    m.gaze = Gaze::Player(m.foe);
    let speed = pace * on.build.sprint;
    m.go(to, speed, on.around, on.eyes, on.delta);
}
