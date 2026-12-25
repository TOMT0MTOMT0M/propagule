//! « La première nuit » (spec 008, version minimale) : besoins, froid, chasseuse, gîte, aube.
//!
//! Tout est en entiers et à pas fixe : mêmes graine et observations, même état. Le mouvement
//! n'est pas ici : l'appelant dit où sont les corps ([`Senses`]) et la règle répond par ce que la
//! chasseuse veut faire ([`Shore::hunter_goal`]) et par ce qui arrive au joueur. Le sol est plan :
//! `Vec2` porte (x, z) en millimètres.
//!
//! Toutes les valeurs sont provisoires, à régler en jouant.

use crate::{Rng, Vec2, TICK_HZ};

mod beasts;
mod build;
mod cast;
mod curve;
mod harm;
mod omens;
mod save;

pub use beasts::{Beast, Kind, Phase, STOOP};
pub use build::{Build, Notice, Sighting, CARRION, EGGS};
pub use cast::{speed_bounds, Cast};
pub use curve::{plenty, Pressure, Temper, WARNING};
pub use harm::{Source, SICK_LIMIT, STROKE_LIMIT};

use crate::deal::Ground;
use beasts::{Deed, Scene};
use build::Wits;
use harm::Harm;

/// 2 : chasseurs de plus, allures, chaleur, maladie. La version 1 se lit encore.
pub const SHORE_VERSION: i64 = 2;
/// Une réserve pleine.
pub const FULL: i32 = 10_000;
const SECOND: u32 = TICK_HZ;

/// Horloge : crépuscule, nuit, aube.
pub const DUSK: u32 = 390 * SECOND;
pub const NIGHT: u32 = 450 * SECOND;
pub const DAWN: u32 = 600 * SECOND;
/// Au gîte, le repos fait passer la nuit en vingt secondes environ.
const REST_PACE: u32 = 8;

/// Les réserves sont comptées en centièmes, pour qu'un pas ne s'arrondisse pas à zéro.
const FINE: i32 = 100;
/// Faim et soif du premier matin.
const START: [i32; 2] = [6_000 * FINE, 5_000 * FINE];
/// Pleine à vide en 8 min (faim) et 6 min (soif).
const HUNGER_STEP: i32 = FULL * FINE / (480 * SECOND as i32);
const THIRST_STEP: i32 = FULL * FINE / (360 * SECOND as i32);
/// Faim d'une journée entière, à allure ordinaire, sans compter la réserve du départ.
pub(crate) const DAY_HUNGER: i32 = HUNGER_STEP * DAWN as i32 / FINE;
/// De chaude à morte de froid en 100 s, la nuit, au sec.
const COLD_STEP: i32 = FULL * FINE / (100 * SECOND as i32);
/// À bout de souffle dans l'eau, il reste tant de pas avant de se noyer ; provisoire.
pub const DROWN_LIMIT: u32 = 15 * SECOND;
/// Le souffle revenu, la marge se refait tant de fois plus vite qu'elle ne s'use.
const DROWN_RELIEF: u32 = 3;
const WARM_STEP: i32 = COLD_STEP;
const DRINK_STEP: i32 = 2_000 * FINE / SECOND as i32;
const STARVE_LIMIT: u32 = 90 * SECOND;
/// Mouillée pendant tant de pas après l'eau ou la pluie.
const SOAKED: u32 = 30 * SECOND;

/// Une bouchée demande une seconde d'action.
const BITE_TIME: u32 = SECOND;
pub(crate) const BITES_PER_PLANT: u8 = 3;
/// Faim et soif rendues par bouchée : baies, pousses, champignons.
pub(crate) const MEALS: [(i32, i32); 3] = [(900, 500), (600, 250), (1_100, 0)];

pub const REACH: i32 = 1_500;
pub const DEN_REACH: i32 = 2_600;

/// Une motte creusée : faim et soif rendues, profondeur des tubercules.
const TUBER: (i32, i32) = (1_800, 700);
const TUBER_DEPTH: i32 = 420;

/// Aucune chasse tout de suite après une reprise.
const RETRY_GRACE: u32 = 30 * SECOND;
/// Après une mort rattrapée, le corps ne demande rien pendant tant de pas.
const HUSH: u32 = 5 * SECOND;
/// Assez de vol pour que l'Aplomb vienne voir, quel que soit le jour.
const SPOTTED: u32 = 35 * SECOND;
/// Le déplacement du joueur se lit sur tant de pas.
const STRIDE: i32 = 8;
const FOLLOW_LIMIT: u32 = 40 * SECOND;
const SNIFF: u32 = 2 * SECOND;
/// Distance d'où elle s'annonce avant de charger.
const WARN_RANGE: i32 = 14_000;
const BITE_RANGE: i32 = 1_300;
/// D'où la Coureuse voit une proie à découvert : en plein jour, puis en pleine nuit.
const HUNTER_SIGHT: [i32; 2] = [16_000, 7_000];
/// Herbe assez haute pour cacher un corps baissé, en mm.
const HIDING_GRASS: i32 = 300;
pub const WOUND: u32 = 60 * SECOND;
/// Elle change de guet (point d'eau, gîte) à ce rythme, tant que sa proie est en l'air.
const LURK: u32 = 25 * SECOND;
/// Le guet du gîte se tient à cette distance de l'entrée.
const LURK_DEN: i32 = 8_000;
/// Au-delà, l'eau est trop profonde pour elle.
const HUNTER_DEPTH: i32 = 550;
const ROAM: i32 = 32_000;
/// Au-delà, elle vient d'un bon pas au lieu de rôder (avec la Donne).
const FAR: i32 = 35_000;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Mood {
    #[default]
    Roam = 0,
    Sniff = 1,
    Follow = 2,
    Warn = 3,
    Charge = 4,
    Retreat = 5,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Cause {
    Hunter = 0,
    Hunger = 1,
    Thirst = 2,
    Cold = 3,
    Drowned = 4,
    Ambush = 5,
    Sky = 6,
    Fall = 7,
    Heat = 8,
    Sick = 9,
}

/// Allure au sol. Chacune a son coût, son bruit et ce qu'elle rend de souffle.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub enum Gait {
    #[default]
    Still = 0,
    Walk = 1,
    Trot = 2,
    Run = 3,
}

impl Gait {
    /// L'allure à cette vitesse, pour un corps qui marche et trotte à celles-ci (mm/s ; nulle :
    /// inconnue). `running` : il court, quelle que soit sa vitesse.
    pub fn at(speed: i32, walk: i32, cruise: i32, running: bool) -> Self {
        if running || cruise > 0 && speed > cruise * 105 / 100 {
            Self::Run
        } else if speed <= 300 {
            Self::Still
        } else if walk > 0 && speed > walk * 130 / 100 {
            Self::Trot
        } else {
            Self::Walk
        }
    }

    /// D'où l'on entend un corps à cette allure, en mm, avant ce que le lieu et le jour y changent.
    /// On ne court pas tapi.
    pub fn noise(self, crouching: bool) -> i32 {
        if crouching && self < Self::Run {
            CROUCHED
        } else {
            NOISE[self as usize]
        }
    }
}

/// Ce que coûte chaque allure en faim et en soif, en pour cent, et d'où elle s'entend, en mm.
const TOLL: [i32; 4] = [70, 85, 110, 220];
const NOISE: [i32; 4] = [4_000, 8_000, 14_000, 25_000];
const CROUCHED: i32 = 2_000;

/// Ce que l'action contextuelle ferait maintenant.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Target {
    #[default]
    None = 0,
    Eat = 1,
    Drink = 2,
    Rest = 3,
    Dig = 4,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ShoreEvent {
    Ate {
        kind: u8,
    },
    Drank,
    Warned {
        by: Kind,
    },
    Charged {
        by: Kind,
    },
    Escaped {
        by: Kind,
    },
    Bitten {
        by: Kind,
    },
    Dusk,
    Night,
    Sheltered,
    Died {
        cause: Cause,
    },
    Dawn,
    /// La première mort de la partie, rattrapée.
    Spared {
        cause: Cause,
    },
    Fell,
    Scorched,
    /// L'eau qu'on boit a mauvais goût.
    Foul,
    Sickened {
        from: Source,
    },
    Cured,
    Washed,
    Dug,
}

/// Où en sont les corps, dit par le mouvement à chaque pas.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Senses {
    pub player: Vec2,
    /// mm/s.
    pub speed: i32,
    /// Au-dessus de la croisière : on s'entend de loin.
    pub running: bool,
    pub airborne: bool,
    pub crouching: bool,
    /// Eau sous le corps, en mm.
    pub depth: i32,
    pub swimming: bool,
    /// Plus de souffle.
    pub winded: bool,
    /// L'eau est à portée de bouche.
    pub at_water: bool,
    pub acting: bool,
    pub raining: bool,
    pub hunter: Vec2,
    pub hunter_winded: bool,
    /// Porté par ses voiles.
    pub flying: bool,
    /// Où guetter au bord de l'eau, près du joueur.
    pub bank: Vec2,
    /// Hauteur au-dessus du sol, en mm.
    pub altitude: i32,
    /// Sous un houppier, une dalle : ni le ciel ni le soleil ne voient le corps.
    pub cover: bool,
    /// Sous la surface.
    pub under: bool,
    /// Choc à l'arrivée au sol, en hauteur de chute équivalente (mm) ; un seul pas.
    pub fall: i32,
    /// Vient de quitter le sol d'un bond ; un seul pas.
    pub leapt: bool,
    /// Air, en dixièmes de degré, et part de soleil qui passe les nuages, en millièmes.
    pub warmth: i32,
    pub sun: i32,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ShoreConfig {
    pub seed: u64,
    pub den: Vec2,
    pub lair: Vec2,
    /// Place et sorte (0 à 2) de chaque plante.
    pub plants: Vec<(Vec2, u8)>,
    /// Rigueur du froid, en pour cent.
    pub cold: i32,
    /// Jour de la partie, à partir de 1, et dureté choisie.
    pub day: u32,
    pub temper: Temper,
    /// Allures du corps, en mm/s : pas, puis la plus rapide qui n'entame pas le souffle. À 0, seul
    /// [`Senses::running`] compte.
    pub walk: i32,
    pub cruise: i32,
    /// Chute que le corps encaisse, en mm.
    pub safe_fall: i32,
    /// Terre meuble remuée, en mm/s.
    pub dig: i32,
    /// Où l'Affût peut se coucher, le long de la rivière.
    pub pools: Vec<Vec2>,
    /// Eaux croupies : place, rayon.
    pub foul: Vec<(Vec2, i32)>,
    /// L'affichage sait montrer l'Aplomb ; sans cela il ne chasse pas (rien d'invisible ne mord).
    pub open_sky: bool,
    /// Mottes à creuser.
    pub mounds: Vec<Vec2>,
    /// La première mort de la partie est encore offerte.
    pub mercy: bool,
    /// Le parent a guéri d'une maladie : ses petits y résistent.
    pub hardy: bool,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Tally {
    pub bites: u32,
    pub drinks: u32,
    pub wounds: u32,
    pub escapes: u32,
    pub deaths: u32,
    /// Chemin parcouru, en mm.
    pub distance: i64,
    pub falls: u32,
    pub cures: u32,
    pub dug: u32,
    /// Ce que la vie a demandé au corps : pas de course, de nage, de vol, et nombre de bonds.
    pub ran: u32,
    pub swam: u32,
    pub flew: u32,
    pub leaps: u32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Shore {
    config: ShoreConfig,
    rng: Rng,
    /// Heure de la nuit, en pas ; le repos la fait courir.
    clock: u32,
    /// Pas joués depuis le début ou la dernière reprise.
    since: u32,
    hunger: i32,
    thirst: i32,
    heat: i32,
    starving: u32,
    soaked: u32,
    /// Pas passés à se noyer. Non sauvegardé : une reprise rend la marge entière.
    drowning: u32,
    wound: u32,
    eaten: Vec<u8>,
    chewing: u32,
    drinking: bool,
    sheltered: bool,
    resting: bool,
    mood: Mood,
    mood_time: u32,
    goal: Vec2,
    last: Option<Vec2>,
    over: Option<Option<Cause>>,
    tally: Tally,
    events: Vec<ShoreEvent>,
    pressure: Pressure,
    harm: Harm,
    beasts: [Beast; 2],
    /// Répit en cours, compté sur `since`.
    quiet: u32,
    /// La première mort n'a pas encore servi.
    mercy: bool,
    hush: u32,
    /// Places récentes du joueur, pour savoir où il va.
    trail: [Vec2; STRIDE as usize],
    digging: u32,
    dug: Vec<bool>,
    /// Chasseurs tirés par la Donne. Non sauvegardé, comme `config`.
    cast: Option<Cast>,
    /// La Coureuse rôde trop loin pour se laisser voir. Non sauvegardé : redit à chaque pas.
    eager: bool,
    /// Corps composé dans la Trame. Non sauvegardé, comme `config`.
    build: Option<Build>,
    wits: Wits,
}

impl Shore {
    pub fn new(config: ShoreConfig) -> Self {
        let mut config = config;
        config.cold = config.cold.clamp(25, 300);
        let pressure = Pressure::of(config.day, config.temper);
        Self {
            rng: Rng::new(config.seed),
            clock: 0,
            since: 0,
            hunger: START[0],
            thirst: START[1],
            heat: FULL * FINE,
            starving: 0,
            soaked: 0,
            drowning: 0,
            wound: 0,
            eaten: vec![0; config.plants.len()],
            chewing: 0,
            drinking: false,
            sheltered: false,
            resting: false,
            mood: Mood::Roam,
            mood_time: 0,
            goal: config.lair,
            last: None,
            over: None,
            tally: Tally::default(),
            events: Vec::new(),
            quiet: pressure.grace,
            pressure,
            harm: Harm::default(),
            beasts: [Beast::new(Kind::Ambush), Beast::new(Kind::Sky)],
            mercy: config.mercy,
            hush: 0,
            trail: [Vec2::default(); STRIDE as usize],
            digging: 0,
            dug: vec![false; config.mounds.len()],
            cast: None,
            eager: false,
            build: None,
            wits: Wits::default(),
            config,
        }
    }

    /// Réserves de départ en plus, en pour cent d'une réserve pleine : l'étoffe que la Trame n'a
    /// pas dépensée (voir [`crate::trame::spare`]). À dire juste après `new`. Sans effet passé le
    /// premier matin ; le redire ne rajoute rien.
    pub fn stock(&mut self, spare: i32) {
        if self.config.day > 1 || self.clock > 0 {
            return;
        }
        let more = FULL * FINE / 100 * spare.clamp(0, crate::trame::MOST_SPARE);
        self.hunger = self.hunger.max(START[0] + more);
        self.thirst = self.thirst.max(START[1] + more);
    }

    pub fn clock(&self) -> u32 {
        self.clock
    }

    /// Faim, soif, chaleur, de 0 à [`FULL`].
    pub fn reserves(&self) -> [i32; 3] {
        [self.hunger / FINE, self.thirst / FINE, self.heat / FINE]
    }

    pub fn mood(&self) -> Mood {
        self.mood
    }

    /// Où la chasseuse veut aller.
    pub fn hunter_goal(&self) -> Vec2 {
        self.goal
    }

    /// Elle rôde loin du joueur : l'affichage la fait venir au trot, pas au pas.
    pub fn hunter_eager(&self) -> bool {
        self.eager
    }

    /// L'Affût, puis l'Aplomb.
    pub fn beasts(&self) -> &[Beast; 2] {
        &self.beasts
    }

    pub fn pressure(&self) -> &Pressure {
        &self.pressure
    }

    /// Vrai tant que la première mort de la partie reste offerte.
    pub fn mercy(&self) -> bool {
        self.mercy
    }

    /// Allure au sol, d'après ce que ce corps appelle marcher et trotter.
    pub fn gait(&self, s: &Senses) -> Gait {
        let c = &self.config;
        Gait::at(s.speed, c.walk, c.cruise, s.running)
    }

    /// D'où l'on s'entend, en mm.
    pub fn noise(&self, s: &Senses) -> i32 {
        let gait = self.gait(s);
        let made = gait.noise(s.crouching);
        let made = if self.digging > 0 {
            made.max(12_000)
        } else {
            made
        };
        made * self.pressure.ears / 100 * self.din(gait) / 100
    }

    /// Mottes déjà creusées.
    pub fn dug(&self) -> &[bool] {
        &self.dug
    }

    /// Part du trou en cours, en pour mille.
    pub fn digging(&self) -> u32 {
        self.digging * 1_000 / self.dig_time()
    }

    fn dig_time(&self) -> u32 {
        let claws = TUBER_DEPTH as u32 * SECOND / self.config.dig.max(1) as u32;
        // La bouche ouvre ce que les griffes dégagent.
        claws.clamp(SECOND, 12 * SECOND) * 100 / self.bite_pace() as u32
    }

    fn mound_near(&self, at: Vec2) -> Option<usize> {
        let mounds = self.config.mounds.iter().enumerate();
        mounds
            .filter(|(i, place)| !self.dug[*i] && within(at, **place, REACH))
            .map(|(i, place)| (at.dist_sq(*place), i))
            .min()
            .map(|(_, i)| i)
    }

    /// Menaces qui pressent en ce moment.
    pub fn pressing(&self) -> u32 {
        let runner = matches!(self.mood, Mood::Follow | Mood::Warn | Mood::Charge);
        let beasts = self.beasts.iter().filter(|b| b.pressing()).count() as u32;
        let cold = self.heat < 3_000 * FINE;
        let stew = self.harm.stew >= harm::SCORCHED;
        beasts
            + u32::from(runner)
            + u32::from(cold)
            + u32::from(stew)
            + u32::from(self.drowning > 0)
    }

    pub fn tally(&self) -> Tally {
        self.tally
    }

    pub fn sheltered(&self) -> bool {
        self.sheltered
    }

    pub fn resting(&self) -> bool {
        self.resting
    }

    pub fn soaked(&self) -> bool {
        self.soaked > 0
    }

    /// Part de la marge de noyade entamée, en pour mille.
    pub fn drowning(&self) -> u32 {
        self.drowning.min(DROWN_LIMIT) * 1_000 / DROWN_LIMIT
    }

    pub fn wounded(&self) -> bool {
        self.wound > 0
    }

    /// Vitesse permise, en pour cent : blessure et privation ralentissent.
    pub fn pace(&self) -> i32 {
        let mut pace = 100;
        if self.wound > 0 {
            pace -= 20;
        }
        if self.starving > 0 {
            pace -= 20;
        }
        if self.harm.sick > 0 {
            pace -= 15;
        }
        if self.harm.stew >= harm::SCORCHED {
            pace -= 15;
        }
        pace.max(50)
    }

    /// `None` tant qu'on joue, `Some(None)` à l'aube, `Some(Some(cause))` à la mort.
    pub fn outcome(&self) -> Option<Option<Cause>> {
        self.over
    }

    /// Dernière place connue du joueur : on y revient après une lecture.
    pub fn place(&self) -> Option<Vec2> {
        self.last
    }

    /// Bouchées prises sur chaque plante.
    pub fn eaten(&self) -> &[u8] {
        &self.eaten
    }

    pub fn is_bare(&self, plant: usize) -> bool {
        self.eaten
            .get(plant)
            .is_none_or(|b| *b >= self.bites_per_plant())
    }

    pub fn drain_events(&mut self) -> Vec<ShoreEvent> {
        std::mem::take(&mut self.events)
    }

    /// La plante encore garnie la plus proche, à portée de bouche.
    fn plant_near(&self, at: Vec2) -> Option<(i64, usize)> {
        let near = self.config.plants.iter().enumerate();
        near.filter(|(i, _)| !self.is_bare(*i))
            .map(|(i, (place, _))| (at.dist_sq(*place), i))
            .filter(|(gap, _)| *gap <= i64::from(self.mouth_reach()).pow(2))
            .min()
    }

    pub fn target(&self, s: &Senses) -> Target {
        if s.swimming || s.airborne {
            Target::None
        } else if within(s.player, self.config.den, DEN_REACH) {
            Target::Rest
        } else if self.meal_near(s.player).is_some() {
            Target::Eat
        } else if self.config.dig > 0 && self.mound_near(s.player).is_some() {
            Target::Dig
        } else if s.at_water {
            Target::Drink
        } else {
            Target::None
        }
    }

    /// Un pas. Sans effet une fois la partie finie.
    pub fn step(&mut self, s: &Senses) {
        if self.over.is_some() {
            return;
        }
        self.since += 1;
        let mut moved_far = self.last.is_none();
        if let Some(last) = self.last {
            // Un saut de plus d'un mètre en un pas n'est pas un déplacement.
            let moved = last.to(s.player).length();
            moved_far = moved >= 1_000;
            self.tally.distance += i64::from(if moved < 1_000 { moved } else { 0 });
        }
        self.last = Some(s.player);
        self.live(s, moved_far);
        self.act(s);
        self.dig(s);
        self.tire(s);
        self.advance_clock();
        self.chill(s);
        if self.over.is_none() {
            self.hurt_by_the_land(s);
        }
        self.hunt(s);
        self.stalk(s);
        self.watch(s);
    }

    /// Ce que cette vie demande au corps : le premier petit y répondra.
    fn live(&mut self, s: &Senses, jumped_away: bool) {
        self.hush = self.hush.saturating_sub(1);
        if jumped_away {
            self.trail = [s.player; STRIDE as usize];
        }
        self.trail.rotate_right(1);
        self.trail[0] = s.player;
        self.tally.leaps += u32::from(s.leapt);
        if s.flying {
            self.tally.flew += 1;
        } else if s.swimming || s.under {
            self.tally.swam += 1;
        } else if self.gait(s) == Gait::Run {
            self.tally.ran += 1;
        }
    }

    fn act(&mut self, s: &Senses) {
        let target = self.target(s);
        let inside = target == Target::Rest;
        if inside && !self.sheltered {
            self.events.push(ShoreEvent::Sheltered);
        }
        self.sheltered = inside;
        // On ne se repose qu'à la tombée du jour : avant, il n'y a rien à laisser passer.
        self.resting = inside && s.acting && self.clock >= DUSK;
        if !(s.acting && target == Target::Eat) {
            self.chewing = 0;
        }
        let drinks = s.acting && target == Target::Drink && s.speed < 1_500;
        if drinks {
            self.thirst = (self.thirst + DRINK_STEP).min(FULL * FINE);
            if !self.drinking {
                self.tally.drinks += 1;
                self.events.push(ShoreEvent::Drank);
            }
        }
        self.drinking = drinks;
        self.wits.eating = s.acting && target == Target::Eat;
        if !self.wits.eating {
            return;
        }
        self.chewing += 1;
        if self.chewing < self.bite_time() {
            return;
        }
        self.chewing = 0;
        if let Some(meal) = self.meal_near(s.player) {
            self.swallow(meal);
        }
    }

    fn tire(&mut self, s: &Senses) {
        let effort = if self.resting || self.hush > 0 {
            // Le repos allonge le temps, pas la faim.
            0
        } else if s.swimming {
            self.swim_toll()
        } else if s.flying {
            200
        } else {
            TOLL[self.gait(s) as usize]
        };
        let ill = if self.harm.sick > 0 { 150 } else { 100 };
        let parched = if self.harm.stew >= harm::SCORCHED {
            200
        } else {
            100
        };
        self.hunger =
            (self.hunger - HUNGER_STEP * effort * ill / 100 * self.appetite() / 10_000).max(0);
        self.thirst = (self.thirst - THIRST_STEP * effort / 100 * ill / 100 * parched / 100).max(0);
        self.wound = self.wound.saturating_sub(1);
        let (hungry, thirsty) = (self.hunger == 0, self.thirst == 0);
        if hungry || thirsty {
            self.starving += 1;
            if self.starving > STARVE_LIMIT {
                self.die(if thirsty {
                    Cause::Thirst
                } else {
                    Cause::Hunger
                });
            }
        } else {
            self.starving = 0;
        }
    }

    fn advance_clock(&mut self) {
        let before = self.clock;
        self.clock += if self.resting { REST_PACE } else { 1 };
        let passed = |mark: u32| before < mark && self.clock >= mark;
        let (dusk, night, dawn) = (passed(DUSK), passed(NIGHT), passed(DAWN));
        if dusk {
            self.events.push(ShoreEvent::Dusk);
        }
        if night {
            self.events.push(ShoreEvent::Night);
        }
        if dawn && self.over.is_none() {
            self.over = Some(None);
            self.events.push(ShoreEvent::Dawn);
        }
    }

    /// Le froid monte pendant le crépuscule et tient toute la nuit.
    fn chill(&mut self, s: &Senses) {
        self.soaked = if s.depth > 150 || s.raining && !self.sheltered {
            SOAKED
        } else {
            self.soaked.saturating_sub(1)
        };
        if s.swimming && s.winded {
            self.drowning += 1;
            if self.drowning >= DROWN_LIMIT {
                self.die(Cause::Drowned);
                return;
            }
        } else {
            self.drowning = self.drowning.saturating_sub(DROWN_RELIEF);
        }
        let (falls, cold) = self.frost();
        let dark = (self.clock.min(NIGHT).saturating_sub(falls)) as i32;
        if self.sheltered || dark == 0 {
            self.heat = (self.heat + WARM_STEP).min(FULL * FINE);
            return;
        }
        let mut loss = COLD_STEP * dark / (NIGHT - falls) as i32 * cold / 100;
        if self.soaked > 0 {
            loss *= 2;
        }
        if s.crouching {
            loss /= 2;
        }
        self.heat -= loss;
        if self.heat <= 0 {
            self.die(Cause::Cold);
        }
    }

    fn enter(&mut self, mood: Mood) {
        self.mood = mood;
        self.mood_time = 0;
    }

    /// Vrai si rien ne montre le corps à la Coureuse : sous un couvert, sous l'eau, ou baissé dans
    /// l'herbe haute. Le gîte et l'eau profonde la tiennent déjà à l'écart.
    pub fn hidden(&self, s: &Senses) -> bool {
        s.cover || s.under || s.crouching && self.wits.grass >= HIDING_GRASS
    }

    /// D'où la Coureuse voit le joueur en ce moment, en mm : moins loin la nuit, dans la brume,
    /// les premiers jours, et de moitié s'il se baisse. Zéro s'il est caché.
    pub fn hunter_sight(&self, s: &Senses) -> i32 {
        if self.hidden(s) {
            return 0;
        }
        let [day, night] = HUNTER_SIGHT;
        let dark = (self.clock.clamp(DUSK, NIGHT) - DUSK) as i32;
        let far = day - (day - night) * dark / (NIGHT - DUSK) as i32;
        let far = far.min(self.haze(Kind::Runner)) * self.pressure.ears / 100;
        if s.crouching {
            far / 2
        } else {
            far
        }
    }

    /// Loin de `from`, dans le prolongement de la chasseuse.
    fn flee_from(&mut self, from: Vec2, hunter: Vec2) {
        let away = from.to(hunter);
        let away = if away == Vec2::default() {
            Vec2 { x: 1, y: 0 }
        } else {
            away
        };
        let step = away.with_length(35_000);
        self.goal = Vec2 {
            x: hunter.x + step.x,
            y: hunter.y + step.y,
        };
    }

    fn hunt(&mut self, s: &Senses) {
        if self.over.is_some() {
            return;
        }
        self.mood_time += 1;
        let gap = s.hunter.to(s.player).length();
        // Ce qui la met hors jeu : elle n'entre ni au gîte ni en eau profonde.
        let safe = self.sheltered || s.depth > HUNTER_DEPTH || s.swimming;
        let noise = self.noise(s);
        let seen = !safe && gap < self.hunter_sight(s);
        self.eager = false;
        if !self.awake(Kind::Runner) {
            // Hors de ses heures, elle lâche la piste et dort chez elle ; un assaut annoncé finit.
            match self.mood {
                Mood::Roam => {
                    self.goal = self.config.lair;
                    return;
                }
                Mood::Sniff | Mood::Follow => {
                    self.flee_from(s.player, s.hunter);
                    self.enter(Mood::Retreat);
                    return;
                }
                _ => {}
            }
        }
        // Avec la Donne, elle laisse la place dès qu'une menace de trop presse.
        let crowded = |spare| self.cast.is_some() && self.pressing() + spare > self.pressure.most;
        let crowded = match self.mood {
            Mood::Sniff => crowded(1),
            Mood::Follow => crowded(0),
            _ => false,
        };
        if crowded {
            self.flee_from(s.player, s.hunter);
            self.enter(Mood::Retreat);
            return;
        }
        let patience = self.patience(Kind::Runner).unwrap_or(100);
        // Une proie en l'air ne se suit pas : elle va l'attendre là où il faudra se poser.
        if s.flying && self.mood != Mood::Retreat {
            if self.mood == Mood::Charge {
                self.tally.escapes += 1;
                self.events.push(ShoreEvent::Escaped { by: Kind::Runner });
            }
            if self.mood != Mood::Roam {
                self.enter(Mood::Roam);
            }
            self.goal = self.lurk(s);
            return;
        }
        match self.mood {
            Mood::Roam => {
                self.eager = self.cast.is_some() && gap > FAR;
                if within(s.hunter, self.goal, 2_500) || self.mood_time > 25 * SECOND {
                    self.mood_time = 0;
                    self.roam(s);
                }
                let room = self.pressing() < self.pressure.most;
                if self.since > self.quiet && room && !safe && (seen || gap < noise) {
                    self.goal = s.hunter;
                    self.enter(Mood::Sniff);
                }
            }
            Mood::Sniff => {
                if self.mood_time > SNIFF {
                    self.goal = s.player;
                    self.enter(Mood::Follow);
                }
            }
            Mood::Follow => {
                // Elle va où elle a vu ou entendu ; le silence à couvert la perd. Cachée, la proie
                // ne se trouve plus qu'à portée d'oreille : il faut presque lui marcher dessus.
                let (track, near) = if self.hidden(s) {
                    (noise, noise)
                } else {
                    (noise * 2, noise.max(6_000) * 2)
                };
                if seen || gap < track {
                    self.goal = s.player;
                }
                if safe || self.mood_time > FOLLOW_LIMIT * patience / 100 {
                    self.flee_from(s.player, s.hunter);
                    self.enter(Mood::Retreat);
                } else if gap < WARN_RANGE && (seen || gap < near) {
                    self.goal = s.hunter;
                    self.enter(Mood::Warn);
                    self.events.push(ShoreEvent::Warned { by: Kind::Runner });
                } else if within(s.hunter, self.goal, 2_000) {
                    // Piste perdue : elle s'éloigne pour de bon avant de rôder à nouveau.
                    self.flee_from(s.player, s.hunter);
                    self.enter(Mood::Retreat);
                }
            }
            Mood::Warn => {
                if self.mood_time >= self.pressure.warning {
                    self.goal = s.player;
                    self.enter(Mood::Charge);
                    self.events.push(ShoreEvent::Charged { by: Kind::Runner });
                }
            }
            Mood::Charge => {
                self.goal = s.player;
                if gap < BITE_RANGE && !s.airborne && !safe {
                    self.bite(Kind::Runner);
                    if self.over.is_none() && self.mood == Mood::Charge {
                        self.flee_from(s.player, s.hunter);
                        self.enter(Mood::Retreat);
                    }
                } else if safe
                    || s.hunter_winded
                    || self.mood_time > self.pressure.charge * patience / 100
                {
                    self.tally.escapes += 1;
                    self.events.push(ShoreEvent::Escaped { by: Kind::Runner });
                    self.flee_from(s.player, s.hunter);
                    self.enter(Mood::Retreat);
                }
            }
            Mood::Retreat => {
                if self.mood_time > self.pressure.retreat {
                    self.goal = self.config.lair;
                    self.enter(Mood::Roam);
                }
            }
        }
    }

    /// Au point d'eau le plus proche de sa proie, puis devant le gîte, tour à tour.
    fn lurk(&self, s: &Senses) -> Vec2 {
        if (self.since / LURK).is_multiple_of(2) {
            return s.bank;
        }
        let den = self.config.den;
        let side = den.to(self.config.lair).with_length(LURK_DEN);
        Vec2 {
            x: den.x + side.x,
            y: den.y + side.y,
        }
    }

    /// Un tour au hasard, tiré un peu vers le joueur : elle rôde, elle n'attend pas chez elle.
    /// Avec la Donne, un tour sur deux passe par son terrain préféré, au plus près du joueur, ou
    /// par la carcasse échouée.
    fn roam(&mut self, s: &Senses) {
        if let Some(cast) = &self.cast {
            let haunts = cast.haunts(Kind::Runner).iter().copied();
            let mut spot = haunts.min_by_key(|p| (p.dist_sq(s.player), p.x, p.y));
            let banks = cast.hunter(Kind::Runner);
            if spot.is_none() && banks.is_some_and(|h| h.ground == Ground::Bank) {
                spot = Some(s.bank);
            }
            let spot = self.lure(s.player).or(spot);
            let spot = spot.filter(|p| within(*p, s.player, 2 * ROAM));
            if let Some(spot) = spot.filter(|_| self.rng.below(2) == 0) {
                self.goal = Vec2 {
                    x: spot.x + self.rng.range(-4_000, 4_000),
                    y: spot.y + self.rng.range(-4_000, 4_000),
                };
                return;
            }
        }
        let toward = s.hunter.to(s.player);
        let lead = toward.with_length((toward.length() / 2).min(ROAM));
        self.goal = Vec2 {
            x: s.hunter.x + lead.x + self.rng.range(-ROAM, ROAM) / 2,
            y: s.hunter.y + lead.y + self.rng.range(-ROAM, ROAM) / 2,
        };
    }

    /// Les deux autres chasseurs, qui se meuvent ici.
    fn stalk(&mut self, s: &Senses) {
        for i in 0..self.beasts.len() {
            if self.over.is_some() {
                return;
            }
            let first = self.trail[STRIDE as usize - 1];
            let gone = first.to(s.player);
            let by = self.beasts[i].kind;
            let cast = self.cast.as_ref();
            let haunts = cast.map_or(&[][..], |c| c.haunts(by));
            let ground = cast.and_then(|c| c.hunter(by)).map(|h| h.ground);
            let dry = !haunts.is_empty() && ground != Some(Ground::Bank);
            let pools = &self.config.pools[..];
            let scene = Scene {
                pools: if dry || pools.is_empty() {
                    haunts
                } else {
                    pools
                },
                dry,
                haunts,
                spring: self.low_spring().filter(|_| !dry),
                called: self.awake(by),
                patience: self.patience(by),
                gentle: cast.is_some_and(|c| c.gentle),
                pressure: &self.pressure,
                open: self.since > self.quiet && self.pressing() < self.pressure.most,
                sheltered: self.sheltered,
                pace: Vec2 {
                    x: gone.x / (STRIDE - 1),
                    y: gone.y / (STRIDE - 1),
                },
            };
            match self.beasts[i].step(s, &scene, &mut self.rng) {
                Some(Deed::Warned) => self.events.push(ShoreEvent::Warned { by }),
                Some(Deed::Struck) => self.events.push(ShoreEvent::Charged { by }),
                Some(Deed::Bit) => self.bite(by),
                Some(Deed::Missed) => {
                    self.tally.escapes += 1;
                    self.events.push(ShoreEvent::Escaped { by });
                }
                None => {}
            }
        }
    }

    /// Une première morsure blesse ; une seconde, avant que la plaie se ferme, tue.
    fn bite(&mut self, by: Kind) {
        if self.wound > 0 {
            self.die(match by {
                Kind::Runner => Cause::Hunter,
                Kind::Ambush => Cause::Ambush,
                Kind::Sky => Cause::Sky,
            });
            return;
        }
        self.wound = WOUND;
        self.harm.dirty = true;
        self.tally.wounds += 1;
        self.events.push(ShoreEvent::Bitten { by });
    }

    fn die(&mut self, cause: Cause) {
        if self.over.is_some() {
            return;
        }
        if self.mercy {
            self.spare(cause);
            return;
        }
        self.over = Some(Some(cause));
        self.tally.deaths += 1;
        self.events.push(ShoreEvent::Died { cause });
    }

    /// La première mort de la partie est rattrapée, une fois : le corps repart sur place avec la
    /// moitié de ses réserves, et tout ce qui chassait s'éloigne.
    fn spare(&mut self, cause: Cause) {
        self.mercy = false;
        let half = FULL * FINE / 2;
        self.hunger = self.hunger.max(half);
        self.thirst = self.thirst.max(half);
        self.recover();
        self.hush = HUSH;
        self.events.push(ShoreEvent::Spared { cause });
    }

    /// Un corps remis d'aplomb, et le répit qui va avec.
    fn recover(&mut self) {
        self.since = 0;
        self.quiet = RETRY_GRACE;
        self.heat = FULL * FINE;
        (self.starving, self.soaked, self.wound, self.chewing) = (0, 0, 0, 0);
        self.drowning = 0;
        self.harm = Harm::default();
        self.forget();
        self.goal = self.config.lair;
        self.enter(Mood::Retreat);
        for beast in &mut self.beasts {
            beast.dismiss();
        }
    }

    /// Reprise à la rive de départ après une mort : réserves refaites, horloge ramenée avant le
    /// crépuscule. Rend faux s'il n'y a pas de mort à reprendre.
    pub fn retry(&mut self) -> bool {
        if !matches!(self.over, Some(Some(_))) {
            return false;
        }
        self.over = None;
        self.last = None;
        self.clock = self.clock.min(DUSK - 90 * SECOND);
        self.hunger = self.hunger.max(5_000 * FINE);
        self.thirst = self.thirst.max(5_000 * FINE);
        self.recover();
        (self.sheltered, self.resting, self.drinking) = (false, false, false);
        self.enter(Mood::Roam);
        true
    }

    /// Met fin au répit du début. Pour les captures, jamais pour une partie.
    pub fn force_prowl(&mut self) {
        self.since = self.since.max(self.quiet);
    }

    /// Avance l'heure sans jouer. Pour les captures, jamais pour une partie.
    pub fn force_clock(&mut self, clock: u32) {
        self.clock = clock.min(DAWN - 1);
    }
}

fn within(a: Vec2, b: Vec2, reach: i32) -> bool {
    a.dist_sq(b) <= i64::from(reach).pow(2)
}
