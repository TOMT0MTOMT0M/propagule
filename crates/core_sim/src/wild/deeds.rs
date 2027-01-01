//! Les faits que la Strate compte (spec 049, règles 1 à 6) : un jour intact, une nuit au gîte, une
//! fuite, une autre berge. La règle les dit ; compter et récompenser sont à l'écran.
//!
//! Tout se mesure en pas du pays, endormi ou non : au ralenti du sommeil, le corps vit moins vite, pas
//! les bêtes.

use super::{within, Senses, WildEvent};
use crate::vitals::SECOND;
use crate::Vec2;

/// Une nuit au gîte : tant de pas dormis en tout.
const SLEPT: u32 = 60 * SECOND;
/// Une fuite : tant de pas chargé ou chassé en tout ; la rencontre finit après tant de pas sans menace.
const PRESSED: u32 = SECOND;
const RELIEF: u32 = 2 * SECOND;
/// Une autre berge : à tant de mm au moins de là où l'on a perdu pied, après tant de pas de nage.
const BANK: i32 = 30_000;
const SWUM: u32 = 5 * SECOND;
/// Plus de mm que cela en un pas : on n'y est pas allé, on y a été reposé.
pub(super) const LEAP: i32 = 20_000;

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(super) struct Deeds {
    /// Une bête a blessé cette vie, ou elle est morte, depuis l'aube. Seul ce champ se sauve.
    pub(super) marked: bool,
    /// Blessé à ce pas, par quoi que ce soit.
    hurt: bool,
    /// Pas dormis cette nuit.
    slept: u32,
    chase: Chase,
    crossing: Crossing,
}

/// Une rencontre, de la première charge à deux secondes sans menace. Sans charge, tout est à zéro.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
struct Chase {
    pressed: u32,
    calm: u32,
    hurt: bool,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
enum Crossing {
    /// On a pied.
    #[default]
    Ashore,
    /// Pied perdu à cette place, et tant de pas de nage depuis.
    Away { from: Vec2, swum: u32 },
    /// Annulée, jusqu'à ce que l'on reprenne pied.
    Void,
}

impl Deeds {
    /// Une nuit commence.
    pub(super) fn dusk(&mut self) {
        self.slept = 0;
    }

    /// L'aube : le jour fini est-il resté intact, et la nuit, `asleep` à cet instant, a-t-elle été dormie ?
    /// Un mort entame le jour suivant déjà marqué.
    pub(super) fn dawn(&mut self, asleep: bool, dead: bool) -> [bool; 2] {
        let unmarked = !std::mem::replace(&mut self.marked, dead);
        [unmarked, std::mem::take(&mut self.slept) >= SLEPT && asleep]
    }

    /// Une chute blesse sans marquer le jour ; une bête, si.
    pub(super) fn wounded(&mut self, by_beast: bool) {
        self.marked |= by_beast;
        self.hurt = true;
    }

    /// Une mort rattrapée : la partie continue sur place.
    pub(super) fn died(&mut self) {
        (self.marked, self.hurt) = (true, true);
        self.crossing = Crossing::Void;
    }

    /// On a été reposé ailleurs, ou le debug a aidé : ni la rencontre ni la traversée n'ont de suite.
    pub(super) fn cut(&mut self) {
        (self.chase, self.crossing) = (Chase::default(), Crossing::Void);
    }

    /// Ne garde que ce qui se sauve.
    pub(super) fn clear(&mut self) {
        *self = Self {
            marked: self.marked,
            ..Self::default()
        };
    }

    /// Un pas vécu jusqu'au bout, coups compris. `last` : la place au pas d'avant.
    pub(super) fn step(
        &mut self,
        s: &Senses,
        last: Option<Vec2>,
        resting: bool,
    ) -> [Option<WildEvent>; 2] {
        self.slept += u32::from(resting);
        let hurt = std::mem::take(&mut self.hurt);
        [
            self.chase.step(s, hurt).then_some(WildEvent::Escaped),
            self.crossing.step(s, last).then_some(WildEvent::Crossed),
        ]
    }
}

impl Chase {
    /// Vrai quand la rencontre finit en fuite.
    fn step(&mut self, s: &Senses, hurt: bool) -> bool {
        self.pressed = self.pressed.saturating_add(s.chased.into());
        if self.pressed == 0 {
            return false;
        }
        self.hurt |= hurt;
        self.calm = if s.chased || s.threatened {
            0
        } else {
            self.calm + 1
        };
        if self.calm < RELIEF {
            return false;
        }
        let over = std::mem::take(self);
        over.pressed >= PRESSED && !over.hurt
    }
}

impl Crossing {
    /// Vrai quand on reprend pied sur une autre berge.
    fn step(&mut self, s: &Senses, last: Option<Vec2>) -> bool {
        let swims = s.swimming || s.under;
        if s.flying {
            *self = Self::Void;
        } else if !swims && !s.airborne {
            let Self::Away { from, swum } = std::mem::take(self) else {
                return false;
            };
            return swum >= SWUM && !within(from, s.player, BANK - 1);
        } else if *self == Self::Ashore {
            let from = last.unwrap_or(s.player);
            *self = Self::Away { from, swum: 0 };
        }
        // Un saut, de la berge ou au milieu de l'eau, n'est pas de la nage et n'annule rien.
        if let Self::Away { swum, .. } = self {
            *swum = swum.saturating_add(swims.into());
        }
        false
    }
}
