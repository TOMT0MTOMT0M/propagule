//! L'heure et le jour du pays (spec 018, règle 81). Ils n'appartiennent à personne : le pays
//! ([`crate::country::Country`]) tient cette horloge, les vies la lisent, l'écran l'affiche.
//!
//! Elle n'avance que par [`Clock::step`], un pas de simulation à la fois, et ne lit jamais l'heure de
//! la machine. La nuit dormie a les mêmes pas qu'une autre : elle en joue seulement plus par image
//! ([`crate::wild::leaps`]).

use crate::vitals::{DAWN, DUSK, NIGHT, RETRY_CLOCK};

/// Ce que l'horloge vient de passer.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Turn {
    Dusk,
    Night,
    /// Un jour nouveau commence, dit une fois par jour passé.
    Dawn {
        day: u32,
    },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Clock {
    /// En pas depuis l'aube, de 0 à `DAWN` exclu.
    pub(crate) time: u32,
    /// À partir de 1.
    pub(crate) day: u32,
}

impl Default for Clock {
    fn default() -> Self {
        Self { time: 0, day: 1 }
    }
}

impl Clock {
    /// Heure du jour, en pas depuis l'aube : mêmes repères que la rive (`DUSK`, `NIGHT`, `DAWN`).
    pub fn time(&self) -> u32 {
        self.time
    }

    /// Jour de partie, à partir de 1.
    pub fn day(&self) -> u32 {
        self.day
    }

    /// Du crépuscule à l'aube : c'est l'heure où l'on peut dormir.
    pub fn is_late(&self) -> bool {
        self.time >= DUSK
    }

    pub fn is_night(&self) -> bool {
        self.time >= NIGHT
    }

    /// Un pas, toujours le même. Rend ce qui commence.
    pub(crate) fn step(&mut self) -> Option<Turn> {
        self.time += 1;
        match self.time {
            DUSK => Some(Turn::Dusk),
            NIGHT => Some(Turn::Night),
            DAWN => {
                self.time = 0;
                self.day = self.day.saturating_add(1);
                Some(Turn::Dawn { day: self.day })
            }
            _ => None,
        }
    }

    /// Quelqu'un se relève après une mort. Seul dans le pays, il retrouve l'heure d'avant le
    /// crépuscule, le jour gardé ; à plusieurs, l'heure des autres ne recule pas.
    pub(crate) fn turn_back(&mut self, present: u32) {
        if present == 1 {
            self.time = self.time.min(RETRY_CLOCK);
        }
    }

    pub(crate) fn force(&mut self, time: u32) {
        self.time = time.min(DAWN - 1);
    }
}
