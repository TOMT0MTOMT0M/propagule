//! Le pays : ce qui est au monde et à aucune vie (spec 018, règle 81 ; spec 038, règles 1 et 5).
//! Aujourd'hui son horloge et les plantes mangées ; les nombres d'espèces y entreront (E7-1b).
//!
//! Le serveur local en tient un par partie. Chaque pas le fait avancer une fois
//! ([`Country::step`]), puis toutes les vies jouent dedans ([`crate::wild::tick`]).

use crate::clock::{Clock, Turn};
use crate::vitals::DAWN;
use crate::wild::forage::{Eaten, PLANTS};
use crate::wild::{seal, unseal, MOST};

/// À augmenter dès que ce que `save` écrit change : une version d'avant ne se relit pas (décision 214).
pub const COUNTRY_VERSION: i64 = 1;
/// « LAND ».
const HEADER: i64 = 0x4C41_4E44 << 32;

mod key {
    pub const SEED: i64 = 1;
    pub const TIME: i64 = 2;
    pub const DAY: i64 = 3;
    /// Une plante vidée : son numéro, et le jour au-dessus de 32 bits. Autant de paires que de plantes.
    pub const EMPTIED: i64 = 4;
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Country {
    seed: u64,
    clock: Clock,
    pub(crate) plants: Eaten,
}

impl Country {
    /// Le premier jour, à l'aube, tout est entier.
    pub fn new(seed: u64) -> Self {
        Self {
            seed,
            clock: Clock::default(),
            plants: Eaten::default(),
        }
    }

    /// Un pays refait pour une partie déjà commencée : tout est entier, à l'aube de ce jour.
    pub fn from_day(seed: u64, day: u32) -> Self {
        let mut country = Self::new(seed);
        country.clock.day = day.clamp(1, MOST);
        country
    }

    pub fn seed(&self) -> u64 {
        self.seed
    }

    pub fn clock(&self) -> &Clock {
        &self.clock
    }

    /// Un pas du pays, avant celui des vies : ce qui commence, à dire à chacune. Ce que l'aube change au
    /// pays se fait ici, une fois par jour passé.
    pub fn step(&mut self) -> Option<Turn> {
        let turn = self.clock.step();
        if let Some(Turn::Dawn { day }) = turn {
            self.plants.regrow(day);
        }
        turn
    }

    /// Quelqu'un vient de se relever ([`crate::wild::Wild::retry`]). `present` : ceux qui
    /// sont dans le pays, lui compris. Seul, l'heure est ramenée avant le crépuscule.
    pub fn turn_back(&mut self, present: u32) {
        self.clock.turn_back(present);
    }

    /// Une vie va naître ici. `present` : ceux qui y seront, elle comprise. Seule, elle naît à l'aube : un
    /// pays en cours de journée passe à la suivante, sans être joué. À plusieurs, elle arrive à l'heure
    /// des autres. À appeler avant le premier pas de cette vie.
    pub fn dawn_for_newborn(&mut self, present: u32) {
        if present == 1 && self.clock.time > 0 {
            self.clock.time = 0;
            self.clock.day = self.clock.day.saturating_add(1);
            self.plants.regrow(self.clock.day);
        }
    }

    /// La planète n'est plus la même : les plantes sont entières ; l'heure et le jour restent.
    pub fn resettle(&mut self) {
        self.plants = Eaten::default();
    }

    /// Change l'heure sans jouer. Pour les captures, les preuves et le debug, jamais pour une partie.
    pub fn force_time(&mut self, time: u32) {
        self.clock.force(time);
    }

    /// Tout, sauf les bouchées prises à des plantes encore bonnes : elles se refont à la relecture.
    pub fn save(&self) -> Vec<u8> {
        let mut pairs = vec![
            [key::SEED, self.seed as i64],
            [key::TIME, self.clock.time.into()],
            [key::DAY, self.clock.day.into()],
        ];
        pairs.extend(self.plants.emptied().map(|(plant, day)| {
            let day = i64::from(day) << 32;
            [key::EMPTIED, day | i64::from(plant)]
        }));
        seal(HEADER | COUNTRY_VERSION, pairs)
    }

    /// `None` si les octets sont abîmés, tronqués, d'une autre version ou d'une autre graine.
    pub fn load(seed: u64, bytes: &[u8]) -> Option<Self> {
        let mut country = Self::new(seed);
        let mut own = false;
        for [key, value] in unseal(HEADER | COUNTRY_VERSION, bytes)? {
            let up_to = |most: u32| Some(u32::try_from(value).ok()?.min(most));
            match key {
                key::SEED => own = value as u64 == seed,
                key::TIME => country.clock.time = up_to(DAWN - 1)?,
                key::DAY => country.clock.day = up_to(MOST)?.max(1),
                key::EMPTIED => {
                    let day = u32::try_from(value >> 32).ok()?;
                    let plant = (value & 0xFFFF_FFFF) as u32;
                    if plant >= PLANTS {
                        return None;
                    }
                    country.plants.empty(plant, day);
                }
                _ => {}
            }
        }
        // Un jour à venir n'a rien vidé ; ce qui a repoussé s'oublie.
        let today = country.clock.day;
        country.plants.forget_after(today);
        country.plants.regrow(today);
        own.then_some(country)
    }
}
