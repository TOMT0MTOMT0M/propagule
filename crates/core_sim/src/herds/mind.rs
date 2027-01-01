//! La conduite d'un groupe éveillé. Le groupe a une humeur, chaque bête une occupation ; ce que
//! l'espèce fait face au joueur vient de `fauna::react`. Mètres et secondes, dans le repère du
//! groupe (origine : sa place de semis). Flottants : du mouvement, rien qui se sauvegarde.

use super::sow::{Group, MOST};
use super::way::{add, dot, heading_of, length, sub, toward, turn, Eyes, V2};
use super::{apart, body_of, Beast, Build, Kind, Player, Posture, Terrain, PLAYER};
use crate::fauna::{react, Diet, Reaction, Scene, Temperament};
use crate::hunt::{is_level, Hunt, Shape};
use crate::shore::{Pressure, Temper};
use crate::{Rng, Vec2, TICK_HZ};
use std::f32::consts::{FRAC_PI_2, PI};

pub mod feast;

use feast::Errand;

/// Réglages, provisoires. Mètres, secondes, ou parts du rayon de bruit du joueur. Ceux d'une sortie vers
/// une carcasse sont dans [`feast::tuning`].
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
    pub const CROUCHED: f32 = super::super::HUSHED_MM as f32 / 1_000.0;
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
    /// Annonce d'une charge ou d'une chasse (règle 25). Un dixième de marge sur 1,5 s. Le moins qu'une
    /// allure de jeu puisse demander ([`super::Zeal`]).
    pub const WARNING: f32 = 1.6;
    /// Durée au plus, repos ensuite, et distance au-delà de laquelle on ne poursuit pas (règle 26) ; celle
    /// d'une chasse suit l'allure de la partie, pas celle d'une charge.
    pub const CHARGE_FOR: f32 = 4.0;
    pub const HUNT_FOR: f32 = 13.0;
    pub const REST: f32 = 8.0;
    pub const HUNT_REST: f32 = 30.0;
    pub const CHASE: f32 = 40.0;
    /// Jour de la vie du joueur où les bêtes ne se retiennent plus.
    pub const FULL_DAY: u32 = 4;
    /// Mordue, elle nous en veut tant de secondes ; ses voisines répondent aussi, jusqu'à tant de
    /// mètres (spec 026, règle 24).
    pub const PROVOKED: f32 = 10.0;
    pub const HELP: f32 = 15.0;
    /// Devant un joueur à l'abri, une menace dure tant, puis le groupe rentre chez lui.
    pub const SIEGE: f32 = 12.0;
    /// L'eau ne met le joueur à l'abri de qui court déjà après lui qu'après tant de secondes de suite : un
    /// trou ou une vague n'arrête rien.
    pub const DIP: f32 = 0.5;
    /// Jeu laissé entre deux corps qui se touchent.
    pub const TOUCH: f32 = 0.3;
    /// Un cap où l'on n'avance pas s'évite, à tant de radians près, le temps de faire tant de
    /// mètres (secondes bornées).
    pub const SHUN: f32 = 1.0;
    pub const SHUN_OVER: f32 = 20.0;
    pub const SHUN_FOR: (f32, f32) = (3.0, 12.0);
    pub const TRIES: u32 = 4;
    /// Au large : en tant de secondes, n'avoir pas gagné tant de mètres vers son but, c'est buter sur une
    /// paroi. On la longe sur tant de mètres, deux fois plus à chaque essai manqué, jusqu'à tant.
    pub const SWUM_IN: f32 = 4.0;
    pub const SWUM_LEAST: f32 = 0.6;
    pub const TACK: f32 = 20.0;
    pub const TACK_MOST: f32 = 160.0;
    /// Un but dont on ne s'approche plus, de tant de mètres au moins, s'abandonne : après tant de
    /// secondes pour un petit pas ; pour aller plus loin, le temps d'un détour de tant de mètres à
    /// son allure, et jamais moins que devant un obstacle (`TRIES` fois plus). La même place ne se
    /// retente qu'à `AFRESH` mètres de là : au même endroit, l'essai serait le même.
    pub const NEARER: f32 = 0.3;
    pub const VAIN: f32 = 3.0;
    pub const DETOUR: f32 = 15.0;
    pub const AFRESH: f32 = 4.0;
    /// Une voisine à moins de `ROOM` de nos deux corps se contourne, avec cette force : à cet écart,
    /// l'attirance d'un but et le recul s'annulent.
    pub const ROOM: f32 = 1.5;
    pub const YIELD: f32 = 3.0;
    /// D'aussi loin, une bête en sortie fait le tour d'un joueur en travers de son chemin.
    pub const SKIRT: f32 = 8.0;
    /// Entre deux déplacements du groupe, et leur longueur.
    pub const STAY: (f32, f32) = (35.0, 80.0);
    pub const SHIFT: (f32, f32) = (12.0, 24.0);
    /// Un déplacement s'arrête là, fini ou non ; le retour d'une carcasse a le sien, selon la distance.
    pub const TREK: f32 = 45.0;
    /// Au-delà, le groupe rentre vers sa place.
    pub const ROAM: f32 = 35.0;
    /// Freinage sur lequel une bête compte, en m/s².
    pub const BRAKE: f32 = 3.0;
}
use tuning::*;

/// Ce que l'allure de la partie et les premiers jours changent à une menace (spec 026, règle 10), lu dans
/// la table de la rive. Au quatrième jour en Vive, les nombres de `tuning`.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Zeal {
    /// Annonce, en secondes ; jamais sous [`WARNING`].
    warning: f32,
    /// Une charge ou une chasse dure tant de fois moins qu'en Vive ; une chasse, en mètres aussi.
    ease: f32,
    /// Et une chasse, tant de fois ce qu'elle dure au quatrième jour.
    hunt: f32,
    /// Un repos dure tant de fois celui de Vive au quatrième jour.
    rest: f32,
}

impl Zeal {
    /// Au quatrième jour en Vive, et pour toujours.
    const FULL: Self = Self {
        warning: WARNING,
        ease: 1.0,
        hunt: 1.0,
        rest: 1.0,
    };

    /// `day` : celui de la vie du joueur visé, à partir de 1.
    pub fn of(temper: Temper, day: u32) -> Self {
        // L'écart entre deux allures est le même tous les jours.
        let (here, brisk) = (Pressure::of(1, temper), Pressure::of(1, Temper::Brisk));
        let longer = here.warning.saturating_sub(brisk.warning) as f32 / TICK_HZ as f32;
        let ease = here.retreat as f32 / brisk.retreat as f32;
        let full = Self {
            warning: WARNING + longer,
            ease,
            rest: ease,
            ..Self::FULL
        };
        if day >= FULL_DAY {
            return full;
        }
        let early = Pressure::of(day, Temper::Brisk);
        let part = |steps: u32, usual: f32| steps as f32 / (usual * TICK_HZ as f32);
        Self {
            warning: (full.warning * part(early.warning, WARNING)).max(WARNING),
            hunt: part(early.charge, HUNT_FOR),
            rest: ease * part(early.retreat, HUNT_REST),
            ..full
        }
    }

    /// Durée au plus d'une chasse, en secondes.
    fn hunt_for(&self) -> f32 {
        HUNT_FOR * self.hunt / self.ease
    }

    /// Plus courte que celle de tous les jours en Vive, une chasse ne part que si la proie est à portée de
    /// sa course : elle ne s'arrête pas devant un joueur immobile.
    fn reaches(&self, far: f32, build: Option<Build>) -> bool {
        if self.hunt >= self.ease {
            return true;
        }
        let run = build.map_or(0.0, |b| HUNT_PACE * b.sprint * self.hunt_for());
        far <= run.min(CHASE / self.ease)
    }
}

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
    /// En route vers une carcasse, ou autour d'elle ([`feast`]).
    Feed,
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

/// Un groupe garde ses rangs : une morte y tient sa place jusqu'au réveil suivant.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Fate {
    Up,
    /// Couchée, là où est sa carcasse.
    Down,
    /// Ni bête ni corps.
    Gone,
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
    fate: Fate,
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
    /// Son dernier cap mène à un sol qui la porte.
    firm: bool,
    check: f32,
    swim: Swim,
    /// Caps où quelque chose d'invisible l'a arrêtée, et temps qui reste à les éviter.
    shunned: Vec<(f32, f32)>,
    tries: u32,
    /// Le but suivi, le plus près qu'elle en a été, et le temps passé sans faire mieux.
    aim: Option<V2>,
    nearest: f32,
    vain: f32,
    /// La place qu'elle n'a pas pu gagner, et d'où elle y a renoncé.
    forsaken: Option<(V2, V2)>,
    /// Elle vient de s'y heurter.
    bumped: bool,
    // Face au joueur : lequel, et où.
    foe_id: u32,
    foe: V2,
    foe_radius: f32,
    far: f32,
    reaction: Reaction,
    /// Annonce affichée sans interruption jusqu'ici, plafonnée à [`Zeal::warning`].
    warned: f32,
    /// Ce que vaut cette menace, pour celui qu'elle regarde.
    zeal: Zeal,
    pressing: f32,
    from: V2,
    charged: bool,
    hurt: bool,
    rest: f32,
    /// Temps qui reste à en vouloir à qui l'a mordue, elle ou une voisine ; et à quel joueur.
    struck: f32,
    struck_by: u32,
    /// Plus forte que nous, elle rend une morsure : cette charge-là n'en ouvre pas d'autres.
    answers: bool,
    /// Blessée et pas plus forte : après sa charge, elle fuit celui qui l'a mordue.
    cowed: bool,
    strikes: bool,
    /// Il est trop haut pour elle : son coup ne porte pas.
    above: bool,
    /// Le joueur est là où elle ne peut pas le charger, et le temps passé à l'y menacer.
    refuge: bool,
    besieged: f32,
    /// Depuis combien de secondes de suite il est dans une eau où elle ne vient pas.
    dipped: f32,
}

/// Le détour d'une bête au large, le long d'une paroi ([`Mind::swim_home`]).
#[derive(Clone, Copy, Default)]
struct Swim {
    /// Longueur du détour en cours ou du dernier, en mètres ; son signe dit le côté. Nul : aucun.
    tack: f32,
    /// Le cap de ce détour et d'où il part, tant qu'il dure.
    along: Option<(f32, V2)>,
    /// Où elle était au dernier bilan, et le temps passé depuis.
    mark: V2,
    since: f32,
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
    /// La bête qui vient d'en tuer une, si c'est elle que l'on fuit et pas le joueur.
    killer: Option<V2>,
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
    /// Rentrée d'un siège, elle ne renonce pas à sa place, même le groupe calmé.
    homing: bool,
    /// Sortie vers une carcasse, retour compris.
    errand: Option<Errand>,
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
            fate: Fate::Up,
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
            firm: true,
            check: 0.0,
            swim: Swim::default(),
            shunned: Vec::new(),
            tries: 0,
            aim: None,
            nearest: 0.0,
            vain: 0.0,
            forsaken: None,
            bumped: false,
            foe_id: PLAYER,
            foe: [0.0; 2],
            foe_radius: 0.0,
            far: f32::MAX,
            reaction: Reaction::Ignore,
            warned: 0.0,
            zeal: Zeal::FULL,
            pressing: 0.0,
            from: at,
            charged: false,
            hurt: false,
            rest: 0.0,
            struck: 0.0,
            struck_by: PLAYER,
            answers: false,
            cowed: false,
            strikes: false,
            above: false,
            refuge: false,
            besieged: 0.0,
            dipped: 0.0,
            rng,
        }
    }

    fn is_up(&self) -> bool {
        self.fate == Fate::Up
    }

    /// Morte : elle ne perçoit et ne veut plus rien.
    fn end(&mut self, fate: Fate) {
        self.fate = fate;
        self.stand(Posture::Down);
        self.gaze = Gaze::Ahead;
        (self.speed, self.far, self.reaction) = (0.0, f32::MAX, Reaction::Ignore);
        (self.warned, self.pressing, self.besieged) = (0.0, 0.0, 0.0);
        (self.struck, self.strikes, self.bumped) = (0.0, false, false);
        self.shunned.clear();
    }

    /// Ce joueur vient de l'attaquer, elle ou une voisine. Celle qui doit encore sa charge à un autre ne
    /// change pas de cible.
    fn provoke(&mut self, by: u32, gap: i32) {
        if self.struck_by == by || !self.owes(gap) {
            (self.struck, self.struck_by, self.rest) = (PROVOKED, by, 0.0);
        }
    }

    /// Blessée et pas plus forte, elle n'a pas encore rendu le coup.
    fn owes(&self, gap: i32) -> bool {
        self.hurt && self.struck > 0.0 && !self.charged && gap <= 0
    }

    /// Ce joueur vient de la mordre, elle ou une voisine.
    fn resents(&self, id: u32) -> bool {
        self.struck > 0.0 && self.struck_by == id
    }

    /// L'eau le met-elle à l'abri d'elle ? Lancée après lui, pas avant [`DIP`].
    fn is_held_by_water(&self, kind: &Kind, id: u32, player: &Player) -> bool {
        let runs = self.pressing > 0.0 && self.foe_id == id;
        kind.is_out_of_reach(player) && !(runs && self.dipped < DIP)
    }

    /// Ce qu'elle ferait face à ce joueur, seul.
    fn meet(
        &self,
        kind: &Kind,
        zeal: &Zeal,
        id: u32,
        far: f32,
        player: &Player,
        soured: bool,
    ) -> Reaction {
        if self.owes(kind.gap) && self.struck_by != id {
            // Elle doit sa charge à celui qui l'a mordue, pas à son voisin.
            return Reaction::Ignore;
        }
        let distance_mm = (far * 1_000.0) as i32;
        let reaction = react(
            kind.temperament,
            kind.gap,
            kind.trust,
            &Scene {
                distance_mm,
                heard: distance_mm <= player.noise_mm,
                wounded: player.wounded,
                sheltered: player.sheltered,
                in_water: self.is_held_by_water(kind, id, player),
                night: player.night,
                crouching: player.crouched(),
                chasing: self.pressing > 0.0 && self.foe_id == id,
                young: player.young,
                attacked: self.resents(id),
                charged: self.charged,
                hurt: self.hurt,
            },
        );
        let tired = self.rest > 0.0 && reaction.presses();
        // La portée se juge une fois, avant l'annonce : ni un joueur qui s'éloigne pendant qu'elle dure, ni
        // un joueur à la limite ne la font hésiter. Mordue, elle ne compte pas.
        let begun = self.foe_id == id && (self.warned > 0.0 || self.pressing > 0.0);
        let starts = reaction == Reaction::Hunt && !begun && !self.resents(id);
        let too_far = starts && !zeal.reaches(far, kind.build);
        if tired || too_far || (soured && reaction == Reaction::Approach) {
            Reaction::Ignore
        } else {
            reaction
        }
    }

    /// S'arrête, et garde le cap de son corps.
    fn stand(&mut self, posture: Posture) {
        self.posture = posture;
        self.pace = 0.0;
        self.course = self.heading;
        (self.goal, self.aim) = (None, None);
        self.tries = 0;
        self.start_from_here();
    }

    /// Renonce, et oublie tout de la rencontre : il lui faudra une annonce entière pour charger.
    fn forget(&mut self) {
        self.give_up();
        (self.warned, self.besieged, self.charged) = (0.0, 0.0, false);
        self.rest = HUNT_REST * self.zeal.rest;
    }

    /// Repart de zéro pour juger si elle avance.
    fn start_from_here(&mut self) {
        (self.mark, self.marked, self.jam) = (self.at, 0.0, 0.0);
    }

    /// La charge s'arrête là. Même interrompue, c'était sa charge : une morsure n'en vaut qu'une, à celle
    /// qui l'a reçue comme à chaque voisine, même si une autre morsure est venue entre-temps. Une plus forte
    /// l'oublie aussitôt : avoir chargé d'elle-même la lance jusqu'à sa limite, avoir répondu, non.
    fn give_up(&mut self) {
        if self.pressing > 0.0 {
            self.charged = !self.answers;
            self.struck = if self.cowed { self.struck } else { 0.0 };
        }
        self.pressing = 0.0;
    }

    /// Renonce sans avoir frappé. Une chasse partie se paie de son repos, quoi qui l'arrête : la distance,
    /// l'eau, un abri, un autre joueur.
    fn break_off(&mut self) {
        if self.pressing > 0.0 && self.posture == Posture::Hunt {
            self.rest = HUNT_REST * self.zeal.rest;
        }
        self.give_up();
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

    /// Vrai si elle s'approche encore de `goal`, à `far` mètres. Bouger ne suffit pas : coupée de sa
    /// place par un talus, elle ferait les cent pas.
    fn nears(&mut self, goal: V2, far: f32, patience: f32, delta: f32) -> bool {
        if self.aim != Some(goal) || far < self.nearest - NEARER {
            (self.aim, self.nearest, self.vain) = (Some(goal), far, 0.0);
        }
        self.vain += delta;
        self.vain < patience
    }

    /// Le cap d'une bête au large, d'où elle ne voit aucune terre : vers `home`. Une paroi l'arrête : elle la
    /// longe, puis réessaie. Toujours du même côté, et deux fois plus loin à chaque essai : revenir droit
    /// vers les siens la ramènerait sans fin au même endroit. Un cul-de-sac la fait changer de côté.
    fn swim_home(&mut self, home: V2, delta: f32) -> V2 {
        let to = unit(sub(home, self.at));
        let mut swim = self.swim;
        if swim.since <= 0.0 {
            swim.mark = self.at;
        }
        swim.since += delta;
        let way = swim.along.map_or(to, |(course, _)| toward(course));
        let far = |(_, from): (f32, V2)| length(sub(self.at, from)) >= swim.tack.abs();
        let past = swim.along.is_some_and(far);
        if !past && swim.since < SWUM_IN {
            self.swim = swim;
            return way;
        }
        let stuck = dot(sub(self.at, swim.mark), way) < SWUM_LEAST;
        if past {
            swim.along = None;
        } else if stuck {
            let tack = if swim.tack == 0.0 {
                // Du côté où elle a déjà commencé à la contourner.
                TACK.copysign(self.side)
            } else if swim.along.is_none() {
                2.0 * swim.tack
            } else {
                -2.0 * swim.tack
            };
            swim.tack = tack.clamp(-TACK_MOST, TACK_MOST);
            let along = heading_of(to) + FRAC_PI_2.copysign(tack);
            swim.along = Some((along, self.at));
        }
        if past || stuck {
            self.think = 0.0;
        }
        swim.since = 0.0;
        self.swim = swim;
        swim.along.map_or(to, |(course, _)| toward(course))
    }

    /// Elle a renoncé à cette place, et n'a pas assez bougé depuis pour l'aborder autrement.
    fn forsook(&self, place: V2) -> bool {
        (self.forsaken).is_some_and(|(at, from)| at == place && length(sub(self.at, from)) < AFRESH)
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
        let people = around.iter().filter(|near| near.person);
        let wish = people.fold(wish, |wish, near| skirt(self.at, wish, near));
        // Les voisines d'abord : on s'en écarte avant de regarder le sol.
        let mut way = unit(wish);
        for near in around {
            let apart = sub(self.at, near.at);
            let gap = length(apart);
            let keep = near.reach + ROOM;
            if gap < keep {
                way = add(way, unit(apart), YIELD * (1.0 - gap / keep));
            }
        }
        let wanted = heading_of(if length(way) > 0.05 { way } else { wish });
        self.think -= delta;
        let look = 1.5 + self.leg_room(eyes.leg, speed);
        // Qui court après quelqu'un n'a pas besoin de place au-delà : l'eau profonde derrière lui ne la
        // détourne pas.
        let need = if eyes.rushes {
            (length(wish) - 1.0).clamp(0.5, look)
        } else {
            look
        };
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
                let blocked = 1.0 - (run.free / need).min(1.0);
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
                    self.firm = run.free > 0.0;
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

/// Ce cap, détourné de quelqu'un qui se tient en travers : du côté où la bête passe déjà, et au large.
fn skirt(from: V2, wish: V2, near: &Around) -> V2 {
    let (ahead, far) = (unit(wish), length(wish));
    let aside = [ahead[1], -ahead[0]];
    let to = sub(near.at, from);
    let (along, off) = (dot(to, ahead), dot(to, aside));
    let clear = near.reach + ROOM;
    // S'il est contre le but, en faire le tour n'y mènerait pas : elle y va, et cède en arrivant.
    let waits = length(sub(near.at, add(from, wish, 1.0))) < clear;
    if along <= 0.0 || along > SKIRT.min(far) || off.abs() >= clear || waits {
        return wish;
    }
    let past = ahead.map(|v| v * along.max(1.0));
    let way = unit(add(past, aside, off - clear.copysign(off)));
    way.map(|v| v * far)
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
#[derive(Clone, Copy)]
struct Around {
    at: V2,
    velocity: V2,
    reach: f32,
    /// Un joueur : il ne cède pas la place, on passe à côté de lui.
    person: bool,
}

/// La foule d'un pas, et de quoi la trier. Les listes gardent leur place d'un pas à l'autre, jamais
/// leur contenu : chacune se vide juste avant de se remplir.
#[derive(Default)]
pub struct Crowd {
    /// Toutes les bêtes éveillées, dans l'ordre des groupes puis des rangs.
    pub all: Vec<Neighbour>,
    /// Les mêmes, dans le repère du groupe qui agit.
    seen: Vec<(u32, Around)>,
    /// Celles à portée de la bête qui agit, dans le même ordre : ses sommes flottantes en dépendent.
    near: Vec<Around>,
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
                    rushes: false,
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
            killer: None,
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
            homing: false,
            errand: None,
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

    /// Celles qui vivent.
    fn up(&self) -> impl Iterator<Item = &Mind> {
        self.minds.iter().filter(|m| m.is_up())
    }

    fn up_mut(&mut self) -> impl Iterator<Item = &mut Mind> {
        self.minds.iter_mut().filter(|m| m.is_up())
    }

    fn rank(&self, id: u32) -> Option<&Mind> {
        self.minds.get((id % MOST) as usize)
    }

    pub fn stands(&self, id: u32) -> bool {
        self.rank(id).is_some_and(Mind::is_up)
    }

    pub fn seed_of(&self, id: u32) -> u64 {
        self.rank(id).map_or(0, |m| m.seed)
    }

    /// Couche les tuées là où est leur corps ; sans corps, elles ne sont plus là. Aucune ne se relève :
    /// une revenue attend le réveil suivant.
    pub fn settle(&mut self, hunt: &Hunt) {
        for rank in 0..self.minds.len() {
            let Mind { id, fate, .. } = self.minds[rank];
            if fate == Fate::Gone || (fate == Fate::Up && !hunt.is_missing(id, self.species)) {
                continue;
            }
            let body = body_of(hunt, id, self.species);
            let place = body.map(|body| (self.rel(body.at), body.heading_mrad as f32 / 1_000.0));
            let mind = &mut self.minds[rank];
            match place {
                Some(_) if fate == Fate::Down => {}
                Some(place) => {
                    (mind.at, mind.heading) = place;
                    mind.end(Fate::Down);
                }
                None => mind.end(Fate::Gone),
            }
        }
    }

    /// Mordue par ce joueur : elle répond, et ses voisines qui ne nous craignent pas aussi (spec 026,
    /// règles 23 et 24). `react` dit comment.
    pub fn answer(&mut self, id: u32, kind: &Kind, by: u32, hunt: &Hunt) {
        self.break_truce();
        let brave = kind.temperament != Temperament::Fearful && kind.gap >= 0;
        self.call(id, if brave { HELP } else { 0.0 }, by, kind.gap);
        let species = self.species;
        let hit = self.up_mut().find(|m| m.id == id);
        if let Some(mind) = hit.filter(|_| kind.gap <= 0 && hunt.is_wounded(id, species)) {
            // Une plaie neuve vaut une charge ; la rouvrir, non.
            mind.charged = hunt.has_charged(id, species);
        }
    }

    /// Tuée par `by` : les autres fuient ensemble, ou la défendent si elles nous dominent. `killer` : la
    /// place de la bête qui l'a tuée ; c'est elle que l'on fuit alors, toutes, et le joueur n'y est pour
    /// rien.
    pub fn lose(&mut self, id: u32, kind: &Kind, by: u32, killer: Option<Vec2>) {
        if killer.is_none() {
            self.break_truce();
        }
        if killer.is_none() && kind.temperament != Temperament::Fearful && kind.gap > 0 {
            return self.call(id, HELP, by, kind.gap);
        }
        for mind in self.up_mut() {
            mind.break_off();
            (mind.struck, mind.warned) = (0.0, 0.0);
        }
        (self.quiet, self.used) = (0.0, f32::MAX);
        if self.up().next().is_some() {
            self.enter(Mood::Flight);
            (self.clock, self.review, self.scan) = (0.0, 0.0, Scan::default());
        }
        self.killer = killer.map(|at| self.rel(at));
    }

    /// Celle-ci, morte ou vive, et les vivantes à `reach` mètres d'elle en veulent à ce joueur.
    fn call(&mut self, id: u32, reach: f32, by: u32, gap: i32) {
        let Some(from) = self.rank(id).map(|m| m.at) else {
            return;
        };
        for mind in self.up_mut() {
            if mind.id == id || (reach > 0.0 && length(sub(mind.at, from)) <= reach) {
                mind.provoke(by, gap);
            }
        }
    }

    /// Les charges faites sous une plaie se gardent avec elle. D'une plus forte, rien : avoir chargé la
    /// rend plus hardie, et cela s'oublie comme sans plaie.
    pub fn note_charges(&self, gap: i32, hunt: &mut Hunt) {
        for mind in self.up().filter(|m| gap <= 0 && m.hurt && m.charged) {
            hunt.note_charge(mind.id, self.species);
        }
    }

    /// Le joueur qu'elle regarde est-il trop haut ? `shapes` : les corps de l'image ; sans eux, non.
    pub fn look_up(&mut self, shapes: &[Shape]) {
        if let Some(errand) = &mut self.errand {
            errand.measure(shapes);
        }
        let find = |id: u32| shapes.iter().find(|shape| shape.id == id);
        for mind in self.up_mut() {
            let both = find(mind.id).zip(find(mind.foe_id));
            mind.above = both.is_some_and(|(it, foe)| !is_level(it, foe));
        }
    }

    fn center(&self) -> V2 {
        let sum = self.up().fold([0.0; 2], |sum, m| add(sum, m.at, 1.0));
        sum.map(|v| v / self.up().count().max(1) as f32)
    }

    /// Place de la bête la plus au milieu : le centre, lui, peut tomber dans l'eau.
    fn inmost(&self) -> V2 {
        let center = self.center();
        let near = |m: &Mind| length(sub(m.at, center));
        let inmost = self.up().min_by(|a, b| near(a).total_cmp(&near(b)));
        inmost.map_or(center, |m| m.at)
    }

    fn middle(&self) -> Vec2 {
        self.world(self.center())
    }

    /// Places de celles que l'on voit, debout ou couchées.
    pub fn present(&self) -> impl Iterator<Item = Vec2> + '_ {
        let there = self.minds.iter().filter(|m| m.fate != Fate::Gone);
        there.map(|m| self.world(m.at))
    }

    /// Une place par rang, à retrouver au réveil.
    pub fn places(&self) -> Vec<Vec2> {
        self.minds.iter().map(|m| self.world(m.at)).collect()
    }

    pub fn moved(&mut self, id: u32, at: Vec2, heading: f32, speed: f32) {
        let at = self.rel(at);
        let mind = self.minds.get_mut((id % MOST) as usize);
        if let Some(mind) = mind.filter(|m| m.is_up()) {
            (mind.at, mind.heading, mind.speed) = (at, heading, speed);
        }
    }

    pub fn crowd(&self, radius: f32) -> impl Iterator<Item = Neighbour> + '_ {
        (self.minds.iter())
            .filter(|m| m.fate != Fate::Gone)
            .map(move |m| Neighbour {
                id: m.id,
                at: self.world(m.at),
                velocity: toward(m.heading).map(|v| v * m.speed),
                radius,
            })
    }

    /// Ce que chaque bête perçoit, et ce que son espèce en fait : face à plusieurs joueurs, la plus forte
    /// des réactions. `soured` : un joueur a blessé ou tué l'une d'elles aujourd'hui ; elles ne viennent
    /// plus voir personne (spec 026, règle 24).
    pub fn sense(
        &mut self,
        delta: f32,
        kind: &Kind,
        temper: Temper,
        players: &[Player],
        hunt: &Hunt,
        soured: bool,
    ) {
        let seen: Vec<(u32, V2, &Player, Zeal)> = (players.iter())
            .map(|p| (p.id, self.rel(p.at), p, Zeal::of(temper, p.day)))
            .collect();
        let was = (self.foe, self.far);
        self.far = f32::MAX;
        let struck = |p: &Player| {
            p.struck
                .is_some_and(|id| id / MOST == self.group && self.stands(id))
        };
        if players.iter().any(struck) {
            self.break_truce();
        }
        let many = self.up().count() >= 2;
        let mut errand = self.errand.take();
        if let Some(errand) = &mut errand {
            let threatened = self.up().any(|m| m.warned > 0.0);
            let eating = self.up().filter(|m| m.posture == Posture::Feed);
            let eating: Vec<V2> = eating.map(|m| m.at).collect();
            errand.watch(delta, &seen, threatened, &eating, hunt);
            errand.keep_off(self.ease(kind));
        }
        let mut closest = 0;
        for mind in self.minds.iter_mut().filter(|m| m.is_up()) {
            mind.shunned.iter_mut().for_each(|s| s.1 -= delta);
            mind.shunned.retain(|s| s.1 > 0.0);
            mind.rest = (mind.rest - delta).max(0.0);
            mind.struck = (mind.struck - delta).max(0.0);
            let mut nearest = f32::MAX;
            let mut dipped = 0.0;
            for (id, at, player, _) in &seen {
                if *id == mind.foe_id && kind.is_out_of_reach(player) {
                    dipped = mind.dipped + delta;
                }
                if player.struck == Some(mind.id) {
                    mind.provoke(*id, kind.gap);
                }
                let far = length(sub(*at, mind.at));
                nearest = nearest.min(far);
                // À même distance, le plus grand numéro : l'ordre de la liste ne décide de rien.
                if far < self.far || (far == self.far && *id > closest) {
                    (self.far, self.foe, closest) = (far, *at, *id);
                    self.noise = player.noise_mm as f32 / 1_000.0;
                }
            }
            mind.dipped = dipped;
            mind.hurt = hunt.is_wounded(mind.id, self.species);
            mind.cowed = mind.hurt && kind.gap <= 0;
            if mind.hurt && kind.gap <= 0 {
                mind.charged |= hunt.has_charged(mind.id, self.species);
            } else if nearest > 60.0 {
                mind.charged = false;
            }
            let faced = seen.iter().map(|(id, at, player, zeal)| {
                let far = length(sub(*at, mind.at));
                let mut reaction = mind.meet(kind, zeal, *id, far, player, soured);
                if let Some(errand) = &errand {
                    reaction = errand.verdict(mind, kind, many, far, player, reaction);
                }
                // À égalité, celui qui vient de la mordre, puis celui qu'elle menace déjà, puis le plus proche.
                let kept = mind.foe_id == *id && (mind.warned > 0.0 || mind.pressing > 0.0);
                let first = (mind.resents(*id), kept);
                (reaction, first, far, *id, *at, (*player, *zeal))
            });
            let strongest = faced.max_by(|a, b| {
                let first = (a.0, a.1).cmp(&(b.0, b.1));
                first.then(b.2.total_cmp(&a.2)).then(a.3.cmp(&b.3))
            });
            let Some((mut reaction, _, far, id, at, (player, zeal))) = strongest else {
                continue;
            };
            if mind.foe_id != id {
                // Un autre joueur a droit à une annonce entière.
                mind.warned = 0.0;
                if mind.resents(id) {
                    // Il vient de la mordre : elle laisse là sa course et lui doit sa charge entière.
                    mind.pressing = 0.0;
                } else {
                    // Et au repos d'une chasse arrêtée.
                    mind.break_off();
                    if mind.rest > 0.0 && reaction.presses() {
                        reaction = Reaction::Ignore;
                    }
                }
                mind.foe_id = id;
            }
            (mind.foe, mind.far, mind.reaction) = (at, far, reaction);
            mind.zeal = zeal;
            mind.foe_radius = player.radius_mm as f32 / 1_000.0;
            // Les mêmes refuges que `react`. En sortir redonne droit à une annonce entière.
            let refuge = player.sheltered || mind.is_held_by_water(kind, id, player);
            if mind.refuge && !refuge {
                mind.warned = 0.0;
            }
            mind.refuge = refuge;
            // Elle fuit celui qui l'a mordue et s'est mis à l'abri : elle a perdu sa charge.
            mind.charged |= refuge && mind.struck_by == id && mind.owes(kind.gap);
            if !mind.reaction.presses() {
                mind.besieged = 0.0;
            }
        }
        self.errand = errand;
        if self.errand.is_some() {
            self.vow(kind, players);
            self.hold_back(temper);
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
        self.up().filter(move |m| self.may_answer(m)).map(|m| {
            let fresh = m.warned <= 0.0 && m.pressing <= 0.0;
            (fresh, (m.far * 1_000.0) as i32, m.id, m.reaction)
        })
    }

    /// Pendant que le groupe s'enfuit, seule presse celle que l'on vient d'attaquer.
    fn may_answer(&self, mind: &Mind) -> bool {
        self.mood != Mood::Flight || mind.struck > 0.0
    }

    pub fn act<T: Terrain>(
        &mut self,
        delta: f32,
        kind: &Kind,
        build: &Build,
        allowed: &[u32],
        crowd: &mut Crowd,
        terrain: &mut T,
    ) {
        if self.up().next().is_none() {
            // Tué en entier : plus personne n'est en sortie.
            self.errand = None;
            return;
        }
        let mut eyes = Eyes {
            terrain,
            origin: self.origin,
            leg: build.leg,
            rushes: false,
        };
        self.clock += delta;
        // Deux autres pressent déjà : la blessée n'attend pas son tour sous nos dents, elle fuit.
        for mind in self.up_mut().filter(|m| m.owes(kind.gap)) {
            if mind.reaction.presses() && !allowed.contains(&mind.id) {
                (mind.charged, mind.reaction) = (true, Reaction::Flee);
            }
        }
        let mut errand = self.errand.take();
        match &mut errand {
            Some(errand) => self.follow_errand(delta, build, errand),
            None => self.feel(delta, kind),
        }
        match self.mood {
            Mood::Flight | Mood::Ease => self.review_way(delta, &mut eyes),
            Mood::Calm => self.plan_shift(delta, build, &mut eyes),
            _ => {}
        }

        let Crowd { all, seen, near } = crowd;
        seen.clear();
        seen.extend(all.iter().map(|n| {
            let around = Around {
                at: self.rel(n.at),
                velocity: n.velocity,
                reach: n.radius + build.radius,
                person: false,
            };
            (n.id, around)
        }));
        let center = self.center();
        let mut minds = std::mem::take(&mut self.minds);
        for mind in minds.iter_mut().filter(|m| m.is_up()) {
            let overlooked = |id: u32| errand.as_ref().is_some_and(|e| e.overlooks(mind, id));
            let close = |n: &&(u32, Around)| {
                n.0 != mind.id && length(sub(n.1.at, mind.at)) < 14.0 && !overlooked(n.0)
            };
            near.clear();
            near.extend(seen.iter().filter(close).map(|(_, around)| *around));
            if let Some(errand) = &errand {
                near.extend(errand.people(mind, build.radius));
            }
            mind.since_look += delta;
            let mut on = Turn {
                delta,
                build,
                around: near,
                eyes: &mut eyes,
            };
            mind.strikes = false;
            if self.may_answer(mind) && mind.reaction.presses() {
                press(mind, kind, allowed, &mut on);
            } else {
                mind.break_off();
                match &mut errand {
                    Some(errand) if self.mood == Mood::Feed => self.dine(mind, errand, &mut on),
                    _ => self.behave(mind, center, kind, &mut on),
                }
            }
            if mind.posture != Posture::Threaten {
                // Une annonce ne vaut que pour ce qui la suit aussitôt (règle 25).
                mind.warned = 0.0;
            }
        }
        self.minds = minds;
        if let Some(errand) = &mut errand {
            self.judge_errand(delta, build, errand);
        } else if self.minds.iter().any(|m| m.besieged > SIEGE) {
            self.go_home(build);
        }
        self.warn_of_a_wall();
        self.post_a_lookout();
        if self.mood == Mood::Shift && self.clock > 1.0 {
            let there = self.minds.iter().all(|m| m.posture != Posture::Walk);
            let longest = errand.as_ref().map_or(TREK, Errand::trek);
            if there || self.clock > longest {
                let forsook =
                    |(rank, m): &(usize, &Mind)| m.is_up() && m.forsook(self.slot(*rank, build));
                let lost = self.minds.iter().enumerate().filter(forsook).count();
                if 2 * lost > self.up().count() {
                    // Le coin ne se gagne pas : on reste où l'on est.
                    self.corner = self.inmost();
                }
                self.enter(Mood::Calm);
                if errand.as_mut().is_some_and(|errand| self.is_back(errand)) {
                    errand = None;
                }
            }
        }
        self.errand = errand.filter(|errand| !errand.is_spent());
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
        if hurt < 2 || hurt * 3 < self.up().count() {
            return;
        }
        for mind in self.up_mut() {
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
        let first = self.up().min_by(|a, b| a.far.total_cmp(&b.far));
        let first = first.map_or([0.0; 2], |m| m.at);
        let (slow, spread) = match mood {
            Mood::Flight => ((0.05, 0.25), 25.0),
            _ => ((0.2, 0.9), 9.0),
        };
        if !matches!(mood, Mood::Flight | Mood::Wary) {
            self.killer = None;
        }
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
        self.homing &= mood == Mood::Calm;
        (self.mood, self.clock, self.review) = (mood, 0.0, 0.0);
        self.scan = Scan::default();
    }

    /// Il fuit, ou se remet à peine de sa fuite. Faux : rien ne presse.
    fn flees(&mut self, delta: f32) -> bool {
        if self.minds.iter().any(|m| m.reaction == Reaction::Flee) {
            // On fuit le plus proche des deux : la bête qui vient de tuer, ou le joueur.
            let center = self.center();
            self.killer = (self.killer).filter(|at| length(sub(*at, center)) < self.far);
            self.quiet = 0.0;
            self.used = f32::MAX;
            self.enter(Mood::Flight);
            return true;
        }
        self.quiet += delta;
        if self.mood == Mood::Flight {
            let far = match self.killer {
                Some(at) => length(sub(at, self.center())),
                None => self.far,
            };
            let far = far > FLIGHT_FAR && self.clock > FLIGHT_LEAST;
            let spent = self.quiet > FLIGHT_QUIET;
            if far || spent {
                self.enter(Mood::Wary);
            }
            return true;
        }
        false
    }

    /// Distance où il s'écarte du joueur ; rien pour une espèce qui ne s'écarte pas.
    fn ease(&self, kind: &Kind) -> Option<f32> {
        let sociable = kind.temperament == Temperament::Sociable;
        let shy = !at_peace(kind)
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
        shy.then_some(ease.clamp(EASE_WITHIN.0, EASE_WITHIN.1))
    }

    /// L'humeur du groupe, d'après ce que ses bêtes perçoivent.
    fn feel(&mut self, delta: f32, kind: &Kind) {
        self.bored = (self.bored - delta).max(0.0);
        if self.flees(delta) {
            return;
        }
        self.leaving &= self.mood == Mood::Shift;
        if self.leaving {
            return;
        }
        // Une fois en route, on s'écarte un peu plus loin que le seuil.
        let more = if self.mood == Mood::Ease { 1.3 } else { 1.0 };
        if self.ease(kind).is_some_and(|ease| self.far < ease * more) {
            self.used = f32::MAX;
            return self.enter(Mood::Ease);
        }
        let comes = self.minds.iter().any(|m| m.reaction == Reaction::Approach);
        if comes && (self.bored <= 0.0 || follows(kind)) {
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

    /// Le cap commun pour s'éloigner : loin du joueur, ou de la bête qui vient de tuer, là où le sol
    /// reste libre le plus longtemps. Un cul-de-sac compte moins qu'un côté ouvert, et l'on ne repasse
    /// pas contre le joueur.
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
        let to_foe = sub(self.killer.unwrap_or(self.foe), from);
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
            score -= 2.5 * hurt as f32 / self.up().count().max(1) as f32;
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
        if homesick && self.fails >= 5 && !eyes.deep(from) {
            // Le chemin du retour est coupé : ce coin fera l'affaire, s'il n'est pas sous l'eau.
            (self.home, self.fails) = (from, 0);
        }
    }

    /// Assez menacé : tout le groupe rentre, et se repose comme après une chasse.
    fn go_home(&mut self, build: &Build) {
        self.enter(Mood::Shift);
        (self.corner, self.leaving, self.homing) = (self.home, true, true);
        for rank in 0..self.minds.len() {
            let goal = self.slot(rank, build);
            let mind = &mut self.minds[rank];
            if !mind.is_up() {
                continue;
            }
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
                let far = self.killer.map_or(self.far, |at| length(sub(at, m.at)));
                let urge = if self.quiet > 1.0 && far > 30.0 {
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
            // Blessée, elle laisse les autres aller voir.
            Mood::Curious if m.hurt => m.watch(m.foe),
            Mood::Curious if !late => {
                let friend = follows(kind);
                let stop = if friend {
                    FOLLOW_STOP * self.noise
                } else if self.noise < CROUCHED {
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
                if on.leave_bad_ground(m, self.home) {
                    m.watch(self.killer.unwrap_or(self.foe));
                    if let Some(at) = self.killer {
                        // Ce n'est pas le joueur qu'elle surveille.
                        m.gaze = Gaze::Afar(at);
                    }
                }
            }
            Mood::Shift => {
                let Some(goal) = m.goal else {
                    return self.idle(m, kind, on);
                };
                on.walk_to(m, goal, self.homing);
            }
            // Au calme, ou pas encore alertée.
            _ => self.idle(m, kind, on),
        }
    }

    /// Brouter : longues bouchées, quelques petits pas, la tête qui se lève sans régularité.
    fn idle<T: Terrain>(&self, m: &mut Mind, kind: &Kind, on: &mut Turn<T>) {
        let build = on.build;
        if let Some(goal) = m.goal {
            return on.walk_to(m, goal, self.homing);
        }
        if !on.leave_bad_ground(m, self.home) {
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
        // Une place abandonnée ne l'attire plus : elle broute où elle est.
        let forsook = m.forsook(slot);
        let strayed = !forsook && length(sub(m.at, slot)) > 1.5 * build.spacing() + 3.0;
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
            let pull = if forsook {
                0.0
            } else {
                length(sub(slot, m.at)) / build.spacing()
            }
            .min(1.0);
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
        if !matches!(self.mood, Mood::Calm | Mood::Shift) || self.up().count() < 2 {
            return;
        }
        if self.up().any(|m| m.posture != Posture::Graze) {
            return;
        }
        let tired = |a: &&mut Mind, b: &&mut Mind| a.since_look.total_cmp(&b.since_look);
        if let Some(mind) = self.up_mut().max_by(tired) {
            mind.look_out();
        }
    }

    pub fn tell(&self, build: &Build, players: &[Player], hunt: &Hunt, out: &mut Vec<Beast>) {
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
        let there = self.minds.iter().filter(|m| m.fate != Fate::Gone);
        out.extend(there.map(|m| {
            // Une plaie ralentit toutes les allures (spec 026, règle 21).
            let vigour = hunt.pace(m.id, self.species) as f32 / 100.0;
            let wary = matches!(m.gaze, Gaze::Player(_));
            Beast {
                id: m.id,
                group: self.group,
                species: self.species,
                seed: m.seed,
                at: beside(m.at),
                heading: turn(0.0, m.course),
                pace: (m.pace / build.sprint.max(0.1)).clamp(0.0, 1.0) * vigour,
                posture: m.posture,
                strikes: m.strikes,
                gaze: m.gaze.at().map(beside),
                wary,
                comes: self.mood == Mood::Curious && wary && m.posture == Posture::Walk,
                wounded: hunt.is_wounded(m.id, self.species),
            }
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
    /// Une voisine arrêtée tient ce but, et la bête est déjà contre elle : elle n'ira pas plus près.
    fn is_taken(&self, at: V2, goal: V2) -> bool {
        self.around.iter().any(|near| {
            let rim = (near.reach + ROOM) * (1.0 - 1.0 / YIELD);
            length(near.velocity) < 0.1
                && length(sub(goal, near.at)) < rim
                && length(sub(at, near.at)) < rim + NEARER
        })
    }

    /// Va à `goal`, et s'y arrête. Celle qui ne s'en approche plus y renonce, sauf `stubborn`.
    fn walk_to(&mut self, m: &mut Mind, goal: V2, stubborn: bool) {
        if m.swim.tack != 0.0 && !self.leave_bad_ground(m, goal) {
            // Au large, elle finit d'abord de contourner la paroi qui l'a arrêtée.
            return;
        }
        let to = sub(goal, m.at);
        let far = length(to);
        // Broutant, elle marche tête basse ; pour aller plus loin, elle la relève.
        let small = far < 3.5 && m.posture == Posture::Graze;
        let stroll = self.build.stroll();
        let speed = if small { 0.55 * stroll } else { stroll };
        let there = far <= 0.4 + 0.3 * self.build.leg || self.is_taken(m.at, goal);
        let mut moving = !there;
        if moving && !m.go(to, speed.min(0.3 + far), self.around, self.eyes, self.delta) {
            // Un petit pas ne vaut pas un détour.
            m.tries += 1;
            moving = !small && m.tries < TRIES;
        }
        if moving && !stubborn {
            let long = (DETOUR / stroll.max(0.1)).max(VAIN * TRIES as f32);
            moving = m.nears(goal, far, if small { VAIN } else { long }, self.delta);
        }
        if !moving {
            if !(there || small || stubborn) {
                m.forsaken = Some((goal, m.at));
            }
            m.stand(m.posture);
            return;
        }
        if !small {
            m.posture = Posture::Walk;
        }
        m.gaze = Gaze::Ahead;
    }

    /// Vrai si la bête est bien où elle est. Sinon (poussée dans l'eau, sur un versant trop raide),
    /// elle gagne le sol sûr le plus proche. Au large, d'où elle n'en voit aucun, elle nage vers la
    /// place de son groupe ([`Mind::swim_home`]).
    fn leave_bad_ground(&mut self, m: &mut Mind, home: V2) -> bool {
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
            // Sous l'eau elle aussi, la place du groupe ne mène à aucune terre : elle garde son cap.
            let adrift = !m.firm && self.eyes.deep(m.at) && !self.eyes.deep(home);
            let way = if !adrift {
                m.swim.since = 0.0;
                toward(m.course)
            } else {
                m.swim_home(home, self.delta)
            };
            m.go(way, speed, self.around, self.eyes, self.delta);
            m.posture = Posture::Walk;
            m.gaze = Gaze::Ahead;
        } else {
            m.swim = Swim::default();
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

/// Menacer, charger, chasser. Rien ne part sans [`Zeal::warning`] secondes d'annonce, face au joueur.
fn press<T: Terrain>(m: &mut Mind, kind: &Kind, allowed: &[u32], on: &mut Turn<T>) {
    m.aim = None;
    if !allowed.contains(&m.id) {
        m.break_off();
        m.watch(m.foe);
        return;
    }
    let zeal = m.zeal;
    let to = sub(m.foe, m.at);
    let threatens = m.reaction == Reaction::Threaten;
    if threatens {
        m.break_off();
    }
    if threatens || (m.pressing <= 0.0 && m.warned < zeal.warning) {
        m.warned = (m.warned + on.delta).min(zeal.warning);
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
        m.answers = kind.gap >= 1 && m.resents(m.foe_id);
    }
    m.pressing += on.delta;
    // À +1 et au-delà, `react` poursuit dès qu'elle a chargé. À égalité, une seule charge : elle ne
    // compte qu'une fois finie.
    m.charged |= kind.gap >= 1;
    let (longest, rest, pace) = if hunting {
        (zeal.hunt_for(), HUNT_REST, HUNT_PACE)
    } else {
        (CHARGE_FOR / zeal.ease, REST, 1.0)
    };
    let posture = if hunting {
        Posture::Hunt
    } else {
        Posture::Charge
    };
    let near = m.far < on.build.radius + m.foe_radius + TOUCH;
    if near && !m.above && m.dipped <= 0.0 {
        // Le coup porte, même si elle n'avait pas à courir.
        m.stand(posture);
        m.course = heading_of(to);
        m.gaze = Gaze::Player(m.foe);
        (m.strikes, m.rest) = (true, REST * zeal.rest);
        m.give_up();
        return;
    }
    let farthest = if hunting { CHASE / zeal.ease } else { CHASE };
    if m.pressing > longest || length(sub(m.at, m.from)) > farthest {
        m.give_up();
        m.rest = rest * zeal.rest;
        m.watch(m.foe);
        return;
    }
    if near {
        // Juste au-dessous de lui, ou devant l'eau où il vient d'entrer : elle l'attend.
        m.stand(posture);
        m.course = heading_of(to);
        m.gaze = Gaze::Player(m.foe);
        return;
    }
    m.posture = posture;
    m.gaze = Gaze::Player(m.foe);
    let speed = pace * on.build.sprint;
    on.eyes.rushes = true;
    m.go(to, speed, on.around, on.eyes, on.delta);
    on.eyes.rushes = false;
}
