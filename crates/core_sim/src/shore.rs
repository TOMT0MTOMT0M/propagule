//! « La première nuit » (spec 008, version minimale) : besoins, froid, chasseuse, gîte, aube.
//!
//! Tout est en entiers et à pas fixe : mêmes graine et observations, même état. Le mouvement
//! n'est pas ici : l'appelant dit où sont les corps ([`Senses`]) et la règle répond par ce que la
//! chasseuse veut faire ([`Shore::hunter_goal`]) et par ce qui arrive au joueur. Le sol est plan :
//! `Vec2` porte (x, z) en millimètres.
//!
//! Toutes les valeurs sont provisoires, à régler en jouant.

use crate::{Rng, Vec2, TICK_HZ};

pub const SHORE_VERSION: i64 = 1;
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
/// Pleine à vide en 8 min (faim) et 6 min (soif).
const HUNGER_STEP: i32 = FULL * FINE / (480 * SECOND as i32);
const THIRST_STEP: i32 = FULL * FINE / (360 * SECOND as i32);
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
const BITES_PER_PLANT: u8 = 3;
/// Faim et soif rendues par bouchée : baies, pousses, champignons.
const MEALS: [(i32, i32); 3] = [(900, 500), (600, 250), (1_100, 0)];

pub const REACH: i32 = 1_500;
pub const DEN_REACH: i32 = 2_600;

/// Aucune chasse au début, ni tout de suite après une reprise.
const GRACE: u32 = 90 * SECOND;
const RETRY_GRACE: u32 = 30 * SECOND;
/// L'avertissement dure toujours au moins ça.
pub const WARNING: u32 = 55;
const CHARGE: u32 = 12 * SECOND;
const RETREAT: u32 = 30 * SECOND;
const FOLLOW_LIMIT: u32 = 40 * SECOND;
const SNIFF: u32 = 2 * SECOND;
/// Distance d'où elle s'annonce avant de charger.
const WARN_RANGE: i32 = 14_000;
const BITE_RANGE: i32 = 1_300;
pub const WOUND: u32 = 60 * SECOND;
/// Elle change de guet (point d'eau, gîte) à ce rythme, tant que sa proie est en l'air.
const LURK: u32 = 25 * SECOND;
/// Le guet du gîte se tient à cette distance de l'entrée.
const LURK_DEN: i32 = 8_000;
/// Au-delà, l'eau est trop profonde pour elle.
const HUNTER_DEPTH: i32 = 550;
const ROAM: i32 = 32_000;
/// Valeurs écrites dans une sauvegarde, avant les plantes.
const SAVED: usize = 24;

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
}

/// Ce que l'action contextuelle ferait maintenant.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Target {
    #[default]
    None = 0,
    Eat = 1,
    Drink = 2,
    Rest = 3,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ShoreEvent {
    Ate { kind: u8 },
    Drank,
    Warned,
    Charged,
    Escaped,
    Bitten,
    Dusk,
    Night,
    Sheltered,
    Died { cause: Cause },
    Dawn,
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
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ShoreConfig {
    pub seed: u64,
    pub den: Vec2,
    pub lair: Vec2,
    /// Place et sorte (0 à 2) de chaque plante.
    pub plants: Vec<(Vec2, u8)>,
    /// Rigueur du froid, en pour cent.
    pub cold: i32,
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
}

impl Shore {
    pub fn new(config: ShoreConfig) -> Self {
        let mut config = config;
        config.cold = config.cold.clamp(25, 300);
        Self {
            rng: Rng::new(config.seed),
            clock: 0,
            since: 0,
            hunger: 6_000 * FINE,
            thirst: 5_000 * FINE,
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
            config,
        }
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
        pace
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
        self.eaten.get(plant).is_none_or(|b| *b >= BITES_PER_PLANT)
    }

    pub fn drain_events(&mut self) -> Vec<ShoreEvent> {
        std::mem::take(&mut self.events)
    }

    /// La plante encore garnie la plus proche, à portée de bouche.
    fn plant_near(&self, at: Vec2) -> Option<usize> {
        let near = self.config.plants.iter().enumerate();
        near.filter(|(i, _)| !self.is_bare(*i))
            .map(|(i, (place, _))| (at.dist_sq(*place), i))
            .filter(|(gap, _)| *gap <= i64::from(REACH).pow(2))
            .min()
            .map(|(_, i)| i)
    }

    pub fn target(&self, s: &Senses) -> Target {
        if s.swimming || s.airborne {
            Target::None
        } else if within(s.player, self.config.den, DEN_REACH) {
            Target::Rest
        } else if self.plant_near(s.player).is_some() {
            Target::Eat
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
        if let Some(last) = self.last {
            // Un saut de plus d'un mètre en un pas n'est pas un déplacement.
            let moved = last.to(s.player).length();
            self.tally.distance += i64::from(if moved < 1_000 { moved } else { 0 });
        }
        self.last = Some(s.player);
        self.act(s);
        self.tire(s);
        self.advance_clock();
        self.chill(s);
        self.hunt(s);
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
        if !(s.acting && target == Target::Eat) {
            return;
        }
        self.chewing += 1;
        if self.chewing < BITE_TIME {
            return;
        }
        self.chewing = 0;
        let Some(plant) = self.plant_near(s.player) else {
            return;
        };
        let kind = self.config.plants[plant].1.min(2);
        let (food, water) = MEALS[usize::from(kind)];
        self.eaten[plant] += 1;
        self.hunger = (self.hunger + food * FINE).min(FULL * FINE);
        self.thirst = (self.thirst + water * FINE).min(FULL * FINE);
        self.tally.bites += 1;
        self.events.push(ShoreEvent::Ate { kind });
    }

    fn tire(&mut self, s: &Senses) {
        let effort = if self.resting {
            // Le repos allonge le temps, pas la faim.
            0
        } else if s.running || s.swimming {
            2
        } else {
            1
        };
        self.hunger = (self.hunger - HUNGER_STEP * effort).max(0);
        self.thirst = (self.thirst - THIRST_STEP * effort).max(0);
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
        let dark = (self.clock.min(NIGHT).saturating_sub(DUSK)) as i32;
        if self.sheltered || dark == 0 {
            self.heat = (self.heat + WARM_STEP).min(FULL * FINE);
            return;
        }
        let mut loss = COLD_STEP * dark / (NIGHT - DUSK) as i32 * self.config.cold / 100;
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
        let noise = match (s.running, s.crouching, s.speed > 300) {
            (true, _, _) => 25_000,
            (_, true, _) => 2_000,
            (_, _, true) => 11_000,
            _ => 5_000,
        };
        // Une proie en l'air ne se suit pas : elle va l'attendre là où il faudra se poser.
        if s.flying && self.mood != Mood::Retreat {
            if self.mood == Mood::Charge {
                self.tally.escapes += 1;
                self.events.push(ShoreEvent::Escaped);
            }
            if self.mood != Mood::Roam {
                self.enter(Mood::Roam);
            }
            self.goal = self.lurk(s);
            return;
        }
        match self.mood {
            Mood::Roam => {
                let quiet = if self.tally.deaths > 0 {
                    RETRY_GRACE
                } else {
                    GRACE
                };
                if within(s.hunter, self.goal, 2_500) || self.mood_time > 25 * SECOND {
                    self.mood_time = 0;
                    self.roam(s);
                }
                if self.since > quiet && !safe && gap < noise {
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
                // Elle va où elle a entendu ; le silence la perd.
                if gap < noise * 2 {
                    self.goal = s.player;
                }
                if safe || self.mood_time > FOLLOW_LIMIT {
                    self.flee_from(s.player, s.hunter);
                    self.enter(Mood::Retreat);
                } else if gap < WARN_RANGE && gap < noise.max(6_000) * 2 {
                    self.goal = s.hunter;
                    self.enter(Mood::Warn);
                    self.events.push(ShoreEvent::Warned);
                } else if within(s.hunter, self.goal, 2_000) {
                    self.enter(Mood::Roam);
                }
            }
            Mood::Warn => {
                if self.mood_time >= WARNING {
                    self.goal = s.player;
                    self.enter(Mood::Charge);
                    self.events.push(ShoreEvent::Charged);
                }
            }
            Mood::Charge => {
                self.goal = s.player;
                if gap < BITE_RANGE && !s.airborne && !safe {
                    self.bite(s);
                } else if safe || s.hunter_winded || self.mood_time > CHARGE {
                    self.tally.escapes += 1;
                    self.events.push(ShoreEvent::Escaped);
                    self.flee_from(s.player, s.hunter);
                    self.enter(Mood::Retreat);
                }
            }
            Mood::Retreat => {
                if self.mood_time > RETREAT {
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
    fn roam(&mut self, s: &Senses) {
        let toward = s.hunter.to(s.player);
        let lead = toward.with_length((toward.length() / 2).min(ROAM));
        self.goal = Vec2 {
            x: s.hunter.x + lead.x + self.rng.range(-ROAM, ROAM) / 2,
            y: s.hunter.y + lead.y + self.rng.range(-ROAM, ROAM) / 2,
        };
    }

    fn bite(&mut self, s: &Senses) {
        if self.wound > 0 {
            self.die(Cause::Hunter);
            return;
        }
        self.wound = WOUND;
        self.tally.wounds += 1;
        self.events.push(ShoreEvent::Bitten);
        self.flee_from(s.player, s.hunter);
        self.enter(Mood::Retreat);
    }

    fn die(&mut self, cause: Cause) {
        if self.over.is_none() {
            self.over = Some(Some(cause));
            self.tally.deaths += 1;
            self.events.push(ShoreEvent::Died { cause });
        }
    }

    /// Reprise à la rive de départ après une mort : réserves refaites, horloge ramenée avant le
    /// crépuscule. Rend faux s'il n'y a pas de mort à reprendre.
    pub fn retry(&mut self) -> bool {
        if !matches!(self.over, Some(Some(_))) {
            return false;
        }
        self.over = None;
        self.since = 0;
        self.last = None;
        self.clock = self.clock.min(DUSK - 90 * SECOND);
        self.hunger = self.hunger.max(5_000 * FINE);
        self.thirst = self.thirst.max(5_000 * FINE);
        self.heat = FULL * FINE;
        (self.starving, self.soaked, self.wound, self.chewing) = (0, 0, 0, 0);
        self.drowning = 0;
        (self.sheltered, self.resting, self.drinking) = (false, false, false);
        self.goal = self.config.lair;
        self.enter(Mood::Roam);
        true
    }

    /// Met fin au répit du début. Pour les captures, jamais pour une partie.
    pub fn force_prowl(&mut self) {
        self.since = self.since.max(GRACE);
    }

    /// Avance l'heure sans jouer. Pour les captures, jamais pour une partie.
    pub fn force_clock(&mut self, clock: u32) {
        self.clock = clock.min(DAWN - 1);
    }

    /// État complet, sauf le décor (`ShoreConfig`), que l'appelant redonne à la lecture.
    pub fn save(&self) -> Vec<u8> {
        let t = &self.tally;
        let mut values = vec![
            SHORE_VERSION,
            self.rng.state() as i64,
            self.clock.into(),
            self.since.into(),
            self.hunger.into(),
            self.thirst.into(),
            self.heat.into(),
            self.starving.into(),
            self.soaked.into(),
            self.wound.into(),
            self.mood as i64,
            self.mood_time.into(),
            self.goal.x.into(),
            self.goal.y.into(),
            t.bites.into(),
            t.drinks.into(),
            t.wounds.into(),
            t.escapes.into(),
            t.deaths.into(),
            t.distance,
            self.chewing.into(),
            i64::from(self.last.is_some()),
            self.last.unwrap_or_default().x.into(),
            self.last.unwrap_or_default().y.into(),
        ];
        values.extend(self.eaten.iter().map(|b| i64::from(*b)));
        values.push(checksum(&values));
        values.iter().flat_map(|v| v.to_le_bytes()).collect()
    }

    /// `None` si les octets sont abîmés, d'une autre version ou d'un autre décor.
    pub fn load(config: ShoreConfig, bytes: &[u8]) -> Option<Self> {
        let (chunks, rest) = bytes.as_chunks::<8>();
        let values: Vec<i64> = chunks.iter().map(|c| i64::from_le_bytes(*c)).collect();
        let (sum, values) = values.split_last()?;
        let plants = config.plants.len();
        let sound = rest.is_empty() && *sum == checksum(values) && values.len() == SAVED + plants;
        if !sound || values[0] != SHORE_VERSION {
            return None;
        }
        let count = |i: usize| u32::try_from(values[i]).ok();
        let whole = |i: usize| i32::try_from(values[i]).ok();
        let mut shore = Self::new(config);
        shore.rng = Rng::new(values[1] as u64);
        shore.clock = count(2)?.min(DAWN - 1);
        shore.since = count(3)?;
        shore.hunger = whole(4)?.clamp(0, FULL * FINE);
        shore.thirst = whole(5)?.clamp(0, FULL * FINE);
        shore.heat = whole(6)?.clamp(1, FULL * FINE);
        shore.starving = count(7)?;
        shore.soaked = count(8)?;
        shore.wound = count(9)?;
        shore.mood = match values[10] {
            0 => Mood::Roam,
            1 => Mood::Sniff,
            2 => Mood::Follow,
            3 => Mood::Warn,
            4 => Mood::Charge,
            5 => Mood::Retreat,
            _ => return None,
        };
        shore.mood_time = count(11)?;
        shore.goal = Vec2 {
            x: whole(12)?,
            y: whole(13)?,
        };
        shore.tally = Tally {
            bites: count(14)?,
            drinks: count(15)?,
            wounds: count(16)?,
            escapes: count(17)?,
            deaths: count(18)?,
            distance: values[19],
        };
        shore.chewing = count(20)?;
        if values[21] != 0 {
            shore.last = Some(Vec2 {
                x: whole(22)?,
                y: whole(23)?,
            });
        }
        for (eaten, value) in shore.eaten.iter_mut().zip(&values[SAVED..]) {
            *eaten = u8::try_from(*value).ok()?;
        }
        Some(shore)
    }
}

fn within(a: Vec2, b: Vec2, reach: i32) -> bool {
    a.dist_sq(b) <= i64::from(reach).pow(2)
}

/// FNV-1a 64 des valeurs.
fn checksum(values: &[i64]) -> i64 {
    let mut hash = 0xCBF2_9CE4_8422_2325u64;
    for byte in values.iter().flat_map(|v| v.to_le_bytes()) {
        hash = (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01B3);
    }
    hash as i64
}
