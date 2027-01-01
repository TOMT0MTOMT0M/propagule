//! La vie d'un joueur dans le monde ouvert (spec 026) : les bêtes qui blessent, la mort et le gîte où
//! l'on se relève. Les besoins du corps sont ceux de la rive ([`crate::vitals`]).
//!
//! L'heure, le jour et les plantes mangées sont au pays ([`Country`]) : une vie les lit et y mord, elle
//! ne les tient pas. Plusieurs vies peuvent donc partager le même ([`tick`]).
//!
//! [`Wild`] ne lit pas la carte : l'appelant dit à chaque pas ce qui est à portée ([`Senses`]) et
//! signale chaque coup reçu ([`Wild::strike`]). Ce qui pousse et l'eau de la carte sont à côté, en
//! fonctions pures ([`forage`], [`water`]). Tout est en entiers et à pas fixe ([`crate::TICK_HZ`]),
//! sans tirage : mêmes observations, même état. Page :
//! `docs/systemes/vivre-dans-le-monde.md`.
//!
//! Toutes les valeurs sont provisoires, à régler en jouant.

mod deeds;
pub mod forage;
mod night;
mod save;
pub mod water;

pub use night::{late, Grade, Home, Outlook, Rouser, Why, LATE};
pub use save::WILD_VERSION;
pub(crate) use save::{seal, unseal, MOST};

use crate::clock::Turn;
use crate::country::Country;
use crate::herds::{self, apart};
use crate::planet::{DEPTH_MM, WIDTH_MM};
use crate::shore::{plenty, Pressure, Target, Temper, DEN_REACH, HUNTER_DEPTH};
use crate::vitals::{
    Around, Body, Cause, Event, Gait, Source, Vitals, FLESH, FULL, RESPITE, REST_PACE, SECOND,
    WETTING,
};
use crate::Vec2;
use deeds::{Deeds, LEAP};
use night::{curled, Camp, Press, PECKISH};

/// Aucun mur n'arrête le corps au pôle : on a pu dormir un peu plus loin (mm). `PAST_POLE_MM`
/// d'`open_save.gd`, qui juge de même la place du joueur.
pub const PAST_POLE: i32 = 1_536_000;
/// Après un coup qui blesse, aucun autre ne porte pendant tant de pas : le temps de partir.
pub const STAGGER: u32 = 2 * SECOND;
/// Une bête de cet écart fait boiter en blessant (règle 9), tant de pas, et ralentit d'autant.
const LAMING_GAP: i32 = 2;
pub const LIMP: u32 = 20 * SECOND;
const LIMP_PACE: i32 = 30;
/// Même boiteux, affamé et malade, on avance encore, en pour cent.
const SLOWEST: i32 = 40;
/// L'eau n'arrête que les bêtes de cet écart au plus (règle 24 de la spec 018).
const SHY_OF_WATER: i32 = 1;
/// Après de l'eau de mer, la soif presse pendant tant de pas, en pour cent de l'ordinaire.
pub const BRINE: u32 = 60 * SECOND;
const BRINE_THIRST: i32 = 200;
/// Tapi, au sec et sous un couvert, le froid d'un lieu ne mord pas plus fort que cela, en pour cent :
/// une nuit dehors se survit alors partout (règle 15).
const HUDDLED_COLD: i32 = 100;
/// Ce que coûte la nage, en pour cent d'une allure ordinaire : comme sur la rive.
const SWIM_TOLL: i32 = 200;
/// Réserve à partir de laquelle on passe de l'eau au repas voisin, ou l'inverse.
const SATED: i32 = FULL * 95 / 100;
/// À la nage, l'eau est toujours à portée : on ne s'y met à boire que sous cette réserve.
const AFLOAT: i32 = FULL * 70 / 100;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Water {
    Fresh,
    /// Croupie : elle rend malade.
    Foul,
    /// La mer : elle ne désaltère pas, elle donne soif.
    Salt,
}

/// Un repas à portée de bouche.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Meal {
    /// Sorte, comme sur la rive : 0 baies, 1 pousses (elles soignent), 2 champignons, 3 œufs,
    /// 4 charogne ; [`FLESH`], une carcasse, qui ne nourrit que par [`Wild::feed_flesh`] ; au-delà, une
    /// plante sans autre effet.
    pub kind: u8,
    /// Faim et soif rendues par tiers de repas, avant ce que le régime en tire.
    pub food: i32,
    pub water: i32,
    /// La plante semée d'où il vient ([`forage::Plant::id`]) : le pays compte ce qu'on y prend, et elle
    /// ne donne rien une fois vide. `None` : l'appelant s'en charge.
    pub plant: Option<u32>,
}

/// Le contact d'une bête : `Beast::strikes`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Blow {
    /// Numéro de l'espèce : c'est elle que nomme la phrase de mort.
    pub species: u32,
    /// Son écart avec le joueur, de -2 à 2 (`fauna::gap_at`).
    pub gap: i32,
}

/// Le décor : il n'est pas sauvegardé, l'appelant le redonne à la reprise.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct WildConfig {
    /// Le gîte de naissance.
    pub home: Vec2,
    pub temper: Temper,
    pub body: Body,
    /// La première mort de la partie est encore offerte. Lu à la création seulement.
    pub mercy: bool,
    /// Trot de ce corps, en mm/s : le temps de rentrer s'en tire ([`Wild::home`]). Nul : inconnu, et c'est
    /// `body.cruise` qui sert, puis 3 m/s.
    pub trot: i32,
}

/// Où en est le corps et ce qui l'entoure, dit par le mouvement à chaque pas.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Senses {
    /// Place du monde, en mm, dans n'importe quel tour.
    pub player: Vec2,
    /// mm/s.
    pub speed: i32,
    pub running: bool,
    pub airborne: bool,
    /// Le joueur pousse le manche, que le corps avance ou non : il veut marcher.
    pub moving: bool,
    /// Porté par ses voiles.
    pub flying: bool,
    pub crouching: bool,
    /// Eau entre le sol et la surface à cette place, en mm, que le corps y soit ou passe au-dessus : la vie
    /// en tire l'eau où il est.
    pub depth: i32,
    pub swimming: bool,
    /// En plongée, la tête sous l'eau.
    pub under: bool,
    /// Plus de souffle.
    pub winded: bool,
    pub acting: bool,
    pub raining: bool,
    /// Sous un houppier, une dalle : ni le soleil ni la pluie ne touchent le corps.
    pub cover: bool,
    /// Choc à l'arrivée au sol, en hauteur de chute équivalente (mm) ; un seul pas.
    pub fall: i32,
    /// Air, en dixièmes de degré, et part de soleil qui passe les nuages, en millièmes.
    pub warmth: i32,
    pub sun: i32,
    /// Rigueur du froid de la nuit en ce lieu, en pour cent ; ramenée entre 25 et 300.
    pub cold: i32,
    /// À portée de bouche ([`Body::mouth_reach`]).
    pub meal: Option<Meal>,
    pub water: Option<Water>,
    /// On connaît de l'eau douce : la mer n'est plus proposée.
    pub spring: bool,
    /// L'entrée d'un gîte proche. Celui de naissance et le dernier où l'on a dormi sont déjà connus.
    pub den: Option<Vec2>,
    /// Au moins une bête charge ou chasse, à ce pas.
    pub chased: bool,
    /// Au moins une bête menace, charge ou chasse : la rencontre n'est pas finie.
    pub threatened: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum WildEvent {
    /// Une bouchée du repas à portée.
    Ate {
        kind: u8,
    },
    /// La dernière bouchée de cette plante semée, par qui que ce soit : elle est vide jusqu'à ce qu'elle
    /// repousse. Dit à toutes les vies du pays, à la fin du pas.
    Emptied {
        plant: u32,
    },
    Drank,
    /// Première gorgée d'eau de mer de la partie : le corps le montre, une fois.
    Salted,
    Dusk,
    Night,
    /// Un jour nouveau commence ; rien ne s'arrête. Des plantes ont pu repousser.
    Dawn {
        day: u32,
    },
    Sheltered,
    /// On a dormi dans un autre gîte : c'est là qu'on se relèvera.
    Settled,
    Bitten {
        by: Blow,
    },
    /// `by` : l'espèce, quand une bête a tué.
    Died {
        cause: Cause,
        by: Option<u32>,
    },
    /// La première mort de la partie, rattrapée.
    Spared {
        cause: Cause,
        by: Option<u32>,
    },
    Fell,
    Scorched,
    /// Ce qu'on boit ou mange a mauvais goût.
    Foul,
    Sickened {
        from: Source,
    },
    Cured,
    Washed,
    /// À l'aube : ni blessée par une bête, ni morte, depuis l'aube d'avant ou la naissance.
    Unmarked,
    /// À l'aube : elle la trouve endormie dans un gîte, après une minute de sommeil au moins cette nuit.
    Woke,
    /// Une bête chargeait ou chassait ; plus aucune ne menace, et rien n'a blessé.
    Escaped,
    /// On reprend pied loin de là où on l'avait perdu, à la nage.
    Crossed,
    /// Couchée hors du gîte, elle vient d'être réveillée.
    Roused {
        by: Rouser,
    },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Wild {
    config: WildConfig,
    vitals: Vitals,
    /// Aubes vues, mort compris. Une absence n'en compte aucune.
    dawns: u32,
    place: Option<Vec2>,
    /// L'eau où était le corps au dernier pas, en mm : un bond garde celle d'où il part.
    stood: i32,
    /// Le dernier gîte où l'on a dormi.
    den: Vec2,
    sheltered: bool,
    resting: bool,
    /// Pas de répit, d'écart entre deux coups, de boiterie, d'eau salée qui restent.
    respite: u32,
    stagger: u32,
    limp: u32,
    brine: u32,
    knows_salt: bool,
    /// L'espèce qui a tué.
    killer: Option<u32>,
    deeds: Deeds,
    camp: Camp,
    /// Coups reçus depuis le dernier pas.
    blows: Vec<Blow>,
    events: Vec<WildEvent>,
}

impl Wild {
    pub fn new(config: WildConfig) -> Self {
        let mut wild = Self {
            vitals: Vitals::new(config.body.clone(), config.mercy),
            dawns: 0,
            place: None,
            stood: 0,
            den: config.home,
            sheltered: false,
            resting: false,
            respite: 0,
            stagger: 0,
            limp: 0,
            brine: 0,
            knows_salt: false,
            killer: None,
            deeds: Deeds::default(),
            camp: Camp::default(),
            blows: Vec::new(),
            events: Vec::new(),
            config,
        };
        wild.live_the_day();
        wild
    }

    /// Jour de cette vie, à partir de 1 : les aubes où elle était là. C'est lui qui la protège à ses
    /// débuts, pas celui du pays : qui arrive au dixième jour vit son premier.
    pub fn day(&self) -> u32 {
        self.dawns.saturating_add(1)
    }

    /// Ce que ce jour demande au corps.
    fn live_the_day(&mut self) {
        let pressure = self.pressure();
        (self.vitals.heats, self.vitals.sickens) = (pressure.heat, pressure.sickness);
    }

    fn pressure(&self) -> Pressure {
        Pressure::of(self.day(), self.config.temper)
    }

    /// Les besoins du corps, à lire.
    pub fn vitals(&self) -> &Vitals {
        &self.vitals
    }

    /// Dernière place connue du joueur : on y revient après une lecture.
    pub fn place(&self) -> Option<Vec2> {
        self.place
    }

    /// Le gîte où l'on se relèverait.
    pub fn den(&self) -> Vec2 {
        self.den
    }

    pub fn sheltered(&self) -> bool {
        self.sheltered
    }

    pub fn resting(&self) -> bool {
        self.resting
    }

    pub fn limping(&self) -> bool {
        self.limp > 0
    }

    /// L'eau de mer presse encore la soif.
    pub fn salted(&self) -> bool {
        self.brine > 0
    }

    /// Pas de répit qui restent après une reprise.
    pub fn respite(&self) -> u32 {
        self.respite
    }

    /// Ce qui a tué, et l'espèce si c'est une bête ; rien tant qu'on vit.
    pub fn death(&self) -> Option<(Cause, Option<u32>)> {
        let cause = self.vitals.over.flatten()?;
        Some((cause, self.killer))
    }

    /// Bouchées d'une plante intacte : `bites_per_plant()`, un cinquième de plus en Calme et de moins en
    /// Rude, en moyenne. Le numéro de la plante dit de quel côté tombe la bouchée entamée : une plante
    /// de trois en rend trois ou quatre en Calme, deux ou trois en Rude, toujours autant.
    fn bites_in(&self, plant: u32) -> u8 {
        let bites = i32::from(self.vitals.body.bites_per_plant());
        let share = u64::from(plant).wrapping_mul(0x9E37_79B9_7F4A_7C15) >> 32;
        let part = ((share * 100) >> 32) as i32;
        ((bites * plenty(1, self.config.temper) + part) / 100).clamp(1, u8::MAX.into()) as u8
    }

    /// Bouchées que ce corps trouve encore à cette plante semée : toutes si elle est intacte, 0 si elle
    /// est vide. Change à une bouchée de n'importe qui, et à l'aube.
    pub fn bites_left(&self, country: &Country, plant: u32) -> u8 {
        country.plants.left(plant, self.bites_in(plant))
    }

    /// Une bouchée de moins. Vrai si la plante est vide.
    fn deplete(&self, country: &mut Country, plant: u32) -> bool {
        let today = country.clock().day();
        country.plants.bite(plant, self.bites_in(plant), today)
    }

    /// Vitesse permise, en pour cent.
    pub fn pace(&self) -> i32 {
        let limp = if self.limp > 0 { LIMP_PACE } else { 0 };
        (self.vitals.pace() - limp).max(SLOWEST)
    }

    /// Couché, un corps poussé ne marche pas.
    pub fn gait(&self, s: &Senses) -> Gait {
        if self.camping() {
            Gait::Still
        } else {
            self.vitals.body.gait(s.speed, s.running)
        }
    }

    /// D'où l'on entend ce corps, en mm, avant ce que l'allure de la partie y change.
    pub fn noise(&self, s: &Senses) -> i32 {
        self.gait(s).noise(s.crouching || self.camping())
    }

    /// Ce que l'action contextuelle ferait maintenant. Au gîte, manger et boire passent d'abord le jour,
    /// dormir dès le crépuscule. À la surface d'une eau douce, on boit en nageant : dans un lac, et
    /// un petit corps au milieu des vasques profondes. Désaltéré, on ne se remet pas à boire ([`Wild::thirsty`]).
    /// Dehors dès le crépuscule, se coucher passe avant un repas ou de l'eau dont on n'a pas grand besoin, et
    /// toujours avant la mer. Un appui ne fait qu'une chose, celle où il sert d'abord : qui s'est couché ne se
    /// met ni à manger ni à boire ; qui a mangé ou bu ne se couche pas dehors. Tant qu'il n'a pas servi, ou
    /// lâchée, l'action dit ce qu'un appui neuf ferait. Réveillé par une bête, ces priorités tiennent tant qu'on
    /// attend de se recoucher : sans besoin pressant, l'action ne propose rien.
    pub fn target(&self, s: &Senses, country: &Country) -> Target {
        let fresh = matches!(s.water, Some(Water::Fresh | Water::Foul));
        let drinks = self.thirsty(s) && (fresh || s.water.is_some() && !s.spring);
        let press = self.press(s);
        let abed = country.clock().is_late() && self.den_near(s).is_some();
        if s.airborne || s.under {
            Target::None
        } else if abed || press == Press::Bed {
            if abed || self.lies_here(s, country) {
                Target::Rest
            } else {
                Target::None
            }
        } else if s.swimming {
            if fresh && drinks {
                Target::Drink
            } else {
                Target::None
            }
        } else {
            let free = press == Press::Free;
            let bed = free && self.bedtime(s, country);
            let [hunger, thirst, _] = self.vitals.reserves();
            let eats = (!bed || hunger < PECKISH) && self.meal_near(s, country).is_some();
            let drinks = drinks && (!bed || fresh && thirst < PECKISH);
            if eats && !(fresh && drinks && self.thirst_first(s)) {
                Target::Eat
            } else if drinks {
                Target::Drink
            } else if free && self.lies_here(s, country) || self.den_near(s).is_some() {
                Target::Rest
            } else {
                Target::None
            }
        }
    }

    /// A-t-on assez soif pour se mettre à boire ? La gorgée tenue continue aussi longtemps qu'on veut.
    fn thirsty(&self, s: &Senses) -> bool {
        let most = if s.swimming { AFLOAT } else { SATED };
        s.acting && self.vitals.drinking || self.vitals.reserves()[1] < most
    }

    /// Le besoin suivant est-il de boire ? Le plus bas des deux, à égalité manger.
    pub fn needs_water(&self) -> bool {
        let [hunger, thirst, _] = self.vitals.reserves();
        thirst < hunger
    }

    /// Entre un repas et de l'eau douce : le besoin le plus bas, à égalité manger. Tant que l'action est
    /// tenue, on finit d'abord ce qu'on a commencé.
    fn thirst_first(&self, s: &Senses) -> bool {
        let [hunger, thirst, _] = self.vitals.reserves();
        if s.acting && self.vitals.drinking {
            thirst < SATED || hunger >= SATED
        } else if s.acting && self.vitals.eating {
            hunger >= SATED && thirst < SATED
        } else {
            self.needs_water()
        }
    }

    /// Le joueur tel que les bêtes le perçoivent, à passer à `Herds::step`. `radius_mm` : la
    /// demi-longueur de son corps.
    pub fn prey(&self, s: &Senses, country: &Country, radius_mm: i32) -> herds::Player {
        herds::Player {
            id: herds::PLAYER,
            at: s.player,
            radius_mm,
            noise_mm: self.noise(s) * self.pressure().ears / 100,
            wounded: self.vitals.wounded(),
            // Mort, plus rien à chasser jusqu'à la reprise.
            sheltered: self.dead() || self.respite > 0 || self.den_near(s).is_some(),
            in_water: self.in_water(s),
            water_mm: self.water(s),
            night: country.clock().is_night(),
            young: false,
            struck: None,
            day: self.day(),
        }
    }

    pub fn drain_events(&mut self) -> Vec<WildEvent> {
        std::mem::take(&mut self.events)
    }

    /// Une bête vient de toucher le joueur (`Beast::strikes`). Le coup compte au pas suivant ; un
    /// appel par coup, aucun ne se perd entre deux pas.
    pub fn strike(&mut self, blow: Blow) {
        self.blows.push(blow);
    }

    /// Peut-il mordre d'ici (spec 026, règle 20) ? Ni au gîte, ni dans l'eau, ni porté par ses voiles, ni
    /// endormi, ni mort. Le répit ne l'empêche pas, un simple bond non plus ; mais un bond au gîte y reste.
    pub fn may_bite(&self, s: &Senses) -> bool {
        let home = self.dens(s).any(|den| within(s.player, den, DEN_REACH));
        let away = s.flying || s.under || self.in_water(s) || home;
        !(self.dead() || self.resting || self.camping() || away)
    }

    /// Il va mordre : son répit finit là. À appeler avant la morsure, puis relire [`Wild::prey`] dans la même
    /// image et le donner aux bêtes : elles le voient alors hors de l'abri. Faux s'il ne peut pas mordre, et
    /// le répit reste.
    #[must_use]
    pub fn provoke(&mut self, s: &Senses) -> bool {
        let may = self.may_bite(s);
        if may {
            self.respite = 0;
        }
        may
    }

    /// Sa prise sur une carcasse vient de céder (`hunt::Fate::Gave::meal_ppm`) : il est nourri aussitôt. Un
    /// appel par prise. Faux s'il est mort ou si son régime ne prend pas la chair.
    pub fn feed_flesh(&mut self, meal_ppm: u32) -> bool {
        let eats = !self.dead() && self.vitals.body.digests(FLESH);
        if eats {
            self.vitals.savour(meal_ppm);
            self.relay(None);
        }
        eats
    }

    /// Un pas, après celui du pays ([`Country::step`]), qui a rendu `turn`. Rend la plante que cette vie
    /// vient de vider. Mort, on entend encore le pays, et rien d'autre ne bouge : voir [`Wild::retry`].
    fn step(&mut self, s: &Senses, country: &mut Country, turn: Option<Turn>) -> Option<u32> {
        let blows = std::mem::take(&mut self.blows);
        self.stood = self.water(s);
        self.heed(s, turn);
        if self.dead() {
            return None;
        }
        let last = self.place.replace(s.player);
        if last.is_some_and(|last| !within(last, s.player, LEAP)) {
            self.deeds.cut();
        }
        self.keep_watch(s);
        self.grip(s, country);
        let emptied = self.live(s, country, blows);
        // À chaque pas du pays, même endormi, et après les coups : qui est blessé n'a pas fui.
        if self.dead() {
            self.forget_unsaved();
        } else {
            let told = (self.deeds).step(s, last, self.resting && self.sheltered);
            self.events.extend(told.into_iter().flatten());
            self.look_ahead(s, country);
        }
        emptied
    }

    /// Ce que ce pas fait au corps.
    fn live(&mut self, s: &Senses, country: &mut Country, blows: Vec<Blow>) -> Option<u32> {
        // Endormi, le corps vit au ralenti : ses besoins, ses maux et ses délais passent un pas sur huit,
        // à l'heure du pays. Se lever, lui, se peut à chaque pas. À la halte, le froid et le séchage ne
        // ralentissent pas : la nuit y coûte sa chaleur entière.
        if self.sleeps() && s.fall == 0 && !country.clock().time().is_multiple_of(REST_PACE) {
            let outside = self.camping();
            let emptied = self.act(s, country);
            if outside || self.camping() {
                self.cool(s, country);
            }
            for blow in blows {
                self.suffer(s, blow);
            }
            return emptied;
        }
        for left in [
            &mut self.respite,
            &mut self.stagger,
            &mut self.limp,
            &mut self.brine,
        ] {
            *left = left.saturating_sub(1);
        }
        self.live_the_day();
        let emptied = self.act(s, country);
        let around = self.around(s);
        self.vitals.tire(&around);
        self.relay(None);
        if self.dead() {
            return emptied;
        }
        self.cool(s, country);
        if !self.dead() {
            self.vitals.hurt(&around);
        }
        self.relay(None);
        for blow in blows {
            self.suffer(s, blow);
        }
        if !self.dead() {
            self.vitals.digest();
        }
        emptied
    }

    /// Ce que le pays vient de passer. L'aube trouve dans son gîte celui qui y dormait.
    fn heed(&mut self, s: &Senses, turn: Option<Turn>) {
        self.events.extend(turn.map(|turn| match turn {
            Turn::Dusk => WildEvent::Dusk,
            Turn::Night => WildEvent::Night,
            Turn::Dawn { day } => WildEvent::Dawn { day },
        }));
        if turn == Some(Turn::Dusk) {
            self.deeds.dusk();
        }
        if !matches!(turn, Some(Turn::Dawn { .. })) {
            return;
        }
        self.end_night(s);
        self.dawns = self.dawns.saturating_add(1);
        let slept = self.den_near(s).filter(|_| self.sleeps());
        if let Some(den) = slept.filter(|den| !within(*den, self.den, DEN_REACH)) {
            self.den = den;
            self.events.push(WildEvent::Settled);
        }
        let [unmarked, woke] = self.deeds.dawn(slept.is_some(), self.dead());
        self.events.extend(unmarked.then_some(WildEvent::Unmarked));
        self.events.extend(woke.then_some(WildEvent::Woke));
    }

    fn dead(&self) -> bool {
        self.vitals.over.is_some()
    }

    fn sleeps(&self) -> bool {
        self.resting && !self.dead()
    }

    /// Les gîtes que l'on connaît.
    fn dens(&self, s: &Senses) -> impl Iterator<Item = Vec2> {
        let known = [s.den, Some(self.den), Some(self.config.home)];
        known.into_iter().flatten()
    }

    fn den_near(&self, s: &Senses) -> Option<Vec2> {
        let den = self.dens(s).find(|den| within(s.player, *den, DEN_REACH));
        den.filter(|_| !s.swimming && !s.airborne)
    }

    /// L'eau où est le corps, en mm. En vol, celle qu'il survole ne mouille ni ne cache. Un bond garde celle
    /// d'où il part : on ne quitte pas un refuge en sautant sur place, et sauter une mare depuis le sec ne
    /// mouille pas.
    fn water(&self, s: &Senses) -> i32 {
        if s.flying {
            0
        } else if s.airborne {
            self.stood
        } else {
            s.depth
        }
    }

    /// Assez d'eau pour arrêter une bête qui n'y entre pas.
    fn in_water(&self, s: &Senses) -> bool {
        s.swimming || self.water(s) > HUNTER_DEPTH
    }

    /// Rigueur du froid de la nuit pour ce corps, en pour cent.
    fn cold(&self, s: &Senses) -> i32 {
        let cold = s.cold.clamp(25, 300);
        let dry = !self.vitals.soaked() && self.water(s) <= WETTING;
        let huddled = s.crouching && s.cover && dry;
        let standing = if huddled {
            cold.min(HUDDLED_COLD)
        } else {
            cold
        };
        self.curled_cold(s, standing)
    }

    /// Le repas à portée, si ce corps le digère et si la plante n'est pas vide.
    fn meal_near(&self, s: &Senses, country: &Country) -> Option<Meal> {
        let left = |plant| self.bites_left(country, plant);
        let full = |m: &Meal| m.plant.is_none_or(|plant| left(plant) > 0);
        let digests = |m: &Meal| self.vitals.body.digests(m.kind);
        s.meal.filter(|m| digests(m) && full(m))
    }

    /// Rend la plante que ce pas vient de vider.
    fn act(&mut self, s: &Senses, country: &mut Country) -> Option<u32> {
        let target = self.target(s, country);
        let inside = self.den_near(s).is_some();
        if inside && !self.sheltered {
            self.events.push(WildEvent::Sheltered);
        }
        self.sheltered = inside;
        // On ne dort qu'à la tombée du jour, comme sur la rive ; dehors, pas tant que le froid secoue.
        let abed = target == Target::Rest && s.acting && country.clock().is_late();
        self.camp.down = abed && !inside;
        self.resting = abed && (inside || self.camp.shaken == 0);
        let sips = s.acting && target == Target::Drink && can_sip(s);
        let salt = s.water == Some(Water::Salt);
        self.vitals.sip(sips && !salt);
        if sips && salt {
            self.brine = BRINE;
            if !self.knows_salt {
                self.knows_salt = true;
                self.events.push(WildEvent::Salted);
            }
        }
        let eats = s.acting && target == Target::Eat;
        let meal = self.meal_near(s, country);
        let bite = if eats && meal.is_some_and(|meal| meal.kind == FLESH) {
            // La carcasse a son horloge : c'est la prise qui nourrit ([`Wild::feed_flesh`]).
            self.vitals.gnaw();
            false
        } else {
            self.vitals.chew(eats)
        };
        let meal = meal.filter(|_| bite);
        if let Some(meal) = meal {
            let value = (meal.food, meal.water);
            self.vitals.swallow(meal.kind, value, 100);
        }
        self.relay(None);
        let plant = meal.and_then(|meal| meal.plant)?;
        self.deplete(country, plant).then_some(plant)
    }

    fn around(&self, s: &Senses) -> Around {
        let around = Around {
            gait: self.gait(s),
            flying: s.flying,
            swimming: s.swimming,
            winded: s.winded,
            crouching: s.crouching,
            depth: self.water(s),
            raining: s.raining && !s.cover,
            cover: s.cover,
            sheltered: self.sheltered,
            resting: self.resting,
            at_water: s.water.is_some(),
            foul: s.water == Some(Water::Foul),
            fall: s.fall,
            warmth: s.warmth,
            sun: s.sun,
            swim_toll: SWIM_TOLL,
            thirst: if self.brine > 0 { BRINE_THIRST } else { 100 },
        };
        if self.camping() {
            curled(around)
        } else {
            around
        }
    }

    /// Un coup : la première blessure, puis la mort. Rien ne porte au gîte, dans le répit, en l'air,
    /// dans
    /// l'eau devant une bête qui n'y entre pas, ni juste après un premier coup.
    fn suffer(&mut self, s: &Senses, blow: Blow) {
        let out_of_reach = s.airborne || self.in_water(s) && blow.gap <= SHY_OF_WATER;
        let spared = self.sheltered || self.respite > 0 || self.stagger > 0;
        if self.dead() || spared || out_of_reach {
            return;
        }
        if self.vitals.bite(Cause::Beast) {
            self.stagger = STAGGER;
            if blow.gap >= LAMING_GAP {
                self.limp = LIMP;
            }
            self.deeds.wounded(true);
            self.events.push(WildEvent::Bitten { by: blow });
        }
        self.relay(Some(blow.species));
        // Une bête que personne n'a dite menaçante : on ne dort pas sous ses dents.
        if self.camping() {
            self.rouse(Rouser::Beast);
        }
    }

    /// Ce qui vient d'arriver au corps, à sa place parmi les événements. `by` : l'espèce qui frappe.
    fn relay(&mut self, by: Option<u32>) {
        for event in self.vitals.drain() {
            let event = match event {
                Event::Ate { kind } => WildEvent::Ate { kind },
                Event::Drank => WildEvent::Drank,
                Event::Died { cause } => {
                    self.killer = by;
                    self.deeds.died();
                    WildEvent::Died { cause, by }
                }
                Event::Spared { cause } => {
                    self.breathe();
                    self.deeds.died();
                    WildEvent::Spared { cause, by }
                }
                Event::Fell => {
                    self.deeds.wounded(false);
                    WildEvent::Fell
                }
                Event::Scorched => WildEvent::Scorched,
                Event::Foul => WildEvent::Foul,
                Event::Sickened { from } => WildEvent::Sickened { from },
                Event::Cured => WildEvent::Cured,
                Event::Washed => WildEvent::Washed,
            };
            self.events.push(event);
        }
    }

    /// Pas de répit après une reprise : trente secondes, et en Calme ce que la rive y ajoute.
    /// Le jour n'y change rien.
    fn whole_respite(&self) -> u32 {
        let grace = |temper| Pressure::of(1, temper).grace;
        RESPITE + grace(self.config.temper).saturating_sub(grace(Temper::Brisk))
    }

    /// Le répit d'un corps remis d'aplomb.
    fn breathe(&mut self) {
        (self.respite, self.stagger) = (self.whole_respite(), 0);
        (self.limp, self.brine) = (0, 0);
    }

    /// Reprise après une mort, au dernier gîte où l'on a dormi : rend sa place, où poser le corps.
    /// Réserves à moitié au moins. Rien tant qu'on vit. L'heure est au pays : voir
    /// [`Country::turn_back`], à appeler ensuite.
    pub fn retry(&mut self) -> Option<Vec2> {
        if !self.dead() {
            return None;
        }
        self.vitals.revive();
        self.breathe();
        self.killer = None;
        self.blows.clear();
        (self.sheltered, self.resting) = (false, false);
        self.place = Some(self.den);
        Some(self.den)
    }

    /// La planète n'est plus celle de cette vie. Tout ce qui tient au lieu repart à neuf : le gîte
    /// redevient celui de la naissance (`WildConfig::home`), on est dehors, réveillé, sec, ni transi
    /// ni accablé, avec un répit. La faim, la soif et les maux restent, la mort aussi ; mais l'espèce
    /// qui a tué n'existe plus. Le pays change de son côté : [`Country::resettle`].
    pub fn resettle(&mut self) {
        self.den = self.config.home;
        self.place = None;
        self.killer = None;
        self.forget_unsaved();
        self.respite = self.respite.max(self.whole_respite());
        self.vitals.dry_off();
        (self.sheltered, self.resting) = (false, false);
    }

    /// Le gîte relu d'une sauvegarde, s'il n'est nulle part : au-delà d'un pôle de plus de [`PAST_POLE`],
    /// trop près du bout des 32 bits pour un tour de plus, ou au fond de l'eau d'après `drowned`, lu
    /// seulement pour un gîte qui n'est pas celui de la naissance. On se relèvera alors à la naissance,
    /// et rien d'autre ne change. Rend le gîte refusé.
    pub fn leave_lost_den(&mut self, drowned: impl FnOnce(Vec2) -> bool) -> Option<Vec2> {
        let (den, home) = (self.den, self.config.home);
        let south = -PAST_POLE..=DEPTH_MM + PAST_POLE;
        let east = WIDTH_MM - i32::MAX..=i32::MAX - WIDTH_MM;
        let found = south.contains(&den.y) && east.contains(&den.x);
        if den == home || (found && !drowned(den)) {
            return None;
        }
        self.den = home;
        Some(den)
    }

    /// Remet les besoins à plein et soigne tout. Pour le monde ouvert de debug, jamais pour une partie.
    /// Rien une fois mort : voir [`Wild::retry`]. Ce qu'on fait à l'abri de tout n'est ni une fuite ni une
    /// traversée.
    pub fn refill(&mut self) {
        if !self.dead() {
            self.vitals.refill();
            (self.limp, self.brine) = (0, 0);
            self.deeds.cut();
        }
    }

    /// La poursuite, la nage, l'eau d'un bond, le sommeil de la nuit et la halte repartent de zéro, comme à
    /// une relecture.
    pub fn forget_unsaved(&mut self) {
        self.stood = 0;
        self.deeds.clear();
        self.camp = Camp::default();
        self.resting &= self.sheltered;
    }
}

/// Un pas du pays, puis de toutes les vies qui y sont, dans l'ordre de la liste : c'est à l'appelant de
/// garder toujours le même. Quand toutes sont mortes, le pays les attend.
pub fn tick(country: &mut Country, lives: &mut [(&mut Wild, &Senses)]) {
    let waits = !lives.is_empty() && lives.iter().all(|(wild, _)| wild.dead());
    let turn = if waits { None } else { country.step() };
    let mut emptied = Vec::new();
    for (wild, s) in lives.iter_mut() {
        emptied.extend(wild.step(s, country, turn));
    }
    // Une plante vidée l'est pour tous : chacun l'apprend, qui que ce soit qui l'ait mangée.
    for (wild, _) in lives {
        let told = emptied
            .iter()
            .map(|plant| WildEvent::Emptied { plant: *plant });
        wild.events.extend(told);
    }
}

/// Peut-on jouer un autre pas dans la même image ? Oui tant que tous ceux qui sont là dorment, un au
/// moins ; un mort ne dort pas. À redemander après chaque pas, bêtes comprises : le premier qui se lève
/// arrête tout. Combien de pas par image, c'est l'affaire de l'appelant : l'état n'en dépend pas.
pub fn leaps<'a>(lives: impl IntoIterator<Item = &'a Wild>) -> bool {
    let mut lives = lives.into_iter().peekable();
    lives.peek().is_some() && lives.all(Wild::sleeps)
}

/// On ne boit pas en courant.
fn can_sip(s: &Senses) -> bool {
    s.speed < 1_500
}

/// À cette distance au plus, au plus court : l'est rejoint l'ouest.
fn within(a: Vec2, b: Vec2, reach: i32) -> bool {
    let level = Vec2 { x: a.x, y: 0 };
    let across = apart(level, Vec2 { x: b.x, y: 0 }).x;
    let along = i64::from(b.y) - i64::from(a.y);
    i64::from(across).pow(2) + along.pow(2) <= i64::from(reach).pow(2)
}
