//! La nuit loin du gîte (spec 050, règles 1 à 10) : se coucher où l'on est, le froid de la halte, ce qui
//! réveille, la chaleur prévue pour l'aube, et si l'on a encore le temps de rentrer.
//!
//! Une halte n'est qu'un sommeil hors du gîte : rien ne s'en sauve, on reprend debout.

use super::{can_sip, within, Senses, Water, Wild, WildEvent, HUDDLED_COLD};
use crate::country::Country;
use crate::shore::Target;
use crate::vitals::{frost, Around, Gait, DAWN, DUSK, FINE, FULL, NIGHT, SECOND, WETTING};

/// Fin de l'après-midi : l'heure de penser à la nuit.
pub const LATE: u32 = DUSK * 3 / 4;
/// Au-dessus de cette réserve, on se couche plutôt que de manger ou de boire.
pub(super) const PECKISH: i32 = FULL / 2;
/// Roulé en boule, la rigueur du lieu ne compte que pour tant de pour cent ; la pluie en ajoute, et le tout
/// est plafonné : couché au crépuscule, au chaud et au sec, on voit l'aube partout.
const CURLED: i32 = 60;
const RAIN: i32 = 25;
const CURLED_MOST: i32 = 100;
/// Sous cette chaleur, le froid réveille, une fois par nuit, et tient éveillé tant de pas. On reste en
/// boule si l'on tient l'action : l'avertissement ne coûte aucune chaleur.
const SHIVER: i32 = FULL * 15 / 100;
const SHAKEN: u32 = 10 * SECOND;
/// Après un réveil par une bête : tant de pas sans menace avant de se recoucher, et tant de pas où la boule
/// garde encore sa chaleur.
const CALM: u32 = 10 * SECOND;
const WARM: u32 = 20 * SECOND;
/// Chaleur à l'aube d'une nuit tranquille, et chaleur sous laquelle on se couche déjà transi.
const QUIET: i32 = FULL / 4;
const NUMB: i32 = FULL * 60 / 100;
/// Couché dans ces premiers pas du crépuscule, on l'est à l'heure.
const PROMPT: u32 = 10 * SECOND;
/// Chemin du retour, en pour cent de la ligne droite.
const DETOUR: i64 = 130;
/// La nuit noire venue, on ne rentre plus que de tant de pas de trot.
const DARK: u32 = 60 * SECOND;
/// Trop loin, on ne l'est plus qu'à moins de tant de mm. De là, il faut s'éloigner un peu plus pour le
/// redevenir : sans cet écart, la consigne danserait au bord.
const ARRIVED: i32 = 200_000;
const LEFT: i32 = 250_000;
/// Trot d'un corps dont l'appelant n'a rien dit, en mm/s.
const TROT: i32 = 3_000;

/// Ce qui a réveillé un corps couché dehors.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Rouser {
    Beast = 0,
    Cold = 1,
}

/// Peut-on rentrer dormir ?
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Home {
    /// Rien à dire : il fait jour, ou l'on y est.
    #[default]
    Quiet = 0,
    Near = 1,
    Far = 2,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Grade {
    Quiet = 0,
    Harsh = 1,
    Deadly = 2,
}

/// Pourquoi la nuit ne serait pas tranquille : la première de ces causes qui vaut.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Why {
    Nothing = 0,
    Soaked = 1,
    Numb = 2,
    Rain = 3,
    ColdPlace = 4,
    Late = 5,
}

/// Ce que vaudrait la nuit en se couchant maintenant, si le temps ne change pas.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Outlook {
    /// Chaleur au dernier pas de la nuit, de 0 (mort) à [`FULL`].
    pub heat: i32,
    pub why: Why,
}

impl Outlook {
    pub fn grade(&self) -> Grade {
        match self.heat {
            ..=0 => Grade::Deadly,
            heat if heat < QUIET => Grade::Harsh,
            _ => Grade::Quiet,
        }
    }
}

/// À quoi sert l'appui en cours, fixé au pas où il sert d'abord : un appui ne fait qu'une chose.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(super) enum Press {
    /// L'action est lâchée, ou tenue sans avoir encore servi.
    #[default]
    Free,
    /// Se coucher dehors, et rien d'autre.
    Bed,
    /// Manger, boire ou le gîte : il ne couche jamais dehors.
    Other,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(super) struct Camp {
    press: Press,
    /// Couché, qu'il dorme ou que le froid le tienne éveillé.
    pub(super) down: bool,
    /// Pas sans menace qui restent avant de se recoucher, et pas de chaleur gardée.
    wary: u32,
    warm: u32,
    /// Le froid a réveillé cette nuit, et tient éveillé tant de pas encore.
    warned: bool,
    pub(super) shaken: u32,
    home: Home,
    /// La halte était proposée au dernier pas ; la dernière prévision, et l'heure où elle a été faite.
    offered: bool,
    foreseen: Option<(u32, Outlook)>,
    cold_place: bool,
}

/// Le même lieu pour un corps roulé en boule : la pluie ne le trempe plus. Il n'est pas au gîte : ni abri,
/// ni soin plus rapide.
pub(super) fn curled(around: Around) -> Around {
    Around {
        crouching: true,
        raining: false,
        sheltered: false,
        resting: false,
        ..around
    }
}

/// Rigueur du froid pour lui, en pour cent.
fn chill_of(s: &Senses) -> i32 {
    let place = s.cold.clamp(25, 300);
    let (place, rain) = match (s.cover, s.raining) {
        (true, _) => (place.min(HUDDLED_COLD), 0),
        (false, true) => (place, RAIN),
        (false, false) => (place, 0),
    };
    (place * CURLED / 100 + rain).min(CURLED_MOST)
}

/// À découvert, là où la nuit mord plus que d'ordinaire : un couvert y changerait tout.
fn bare_and_cold(s: &Senses) -> bool {
    !s.cover && s.cold > HUDDLED_COLD
}

fn threatened(s: &Senses) -> bool {
    s.threatened || s.chased
}

impl Wild {
    /// Couché à la halte, et pas dans un gîte. Il dort, sauf un moment après que le froid l'a réveillé
    /// ([`Wild::resting`]).
    pub fn camping(&self) -> bool {
        self.camp.down && !self.dead()
    }

    /// Peut-on rentrer, d'après le dernier pas ?
    pub fn home(&self) -> Home {
        self.camp.home
    }

    /// Il se fait tard, et la nuit sera froide ici tant qu'on reste à découvert. Se sait dès la fin
    /// d'après-midi, quand il n'y a pas encore de prévision.
    pub fn cold_place(&self, s: &Senses, country: &Country) -> bool {
        late(country) && bare_and_cold(s)
    }

    /// La même chose au dernier pas.
    pub fn last_cold_place(&self) -> bool {
        self.camp.cold_place
    }

    /// L'action proposée est-elle la halte, et non le gîte ?
    pub fn camp_offered(&self, s: &Senses, country: &Country) -> bool {
        self.target(s, country) == Target::Rest && self.den_near(s).is_none()
    }

    /// Ce que vaudrait la nuit ici, tant que la halte est proposée. Une prévision sert une seconde.
    pub fn outlook(&self, s: &Senses, country: &Country) -> Option<Outlook> {
        if !self.camp_offered(s, country) {
            return None;
        }
        let kept = self.kept_outlook(country);
        Some(kept.unwrap_or_else(|| self.foresee(s, country)))
    }

    /// La même chose au dernier pas, sans rien relire.
    pub fn last_outlook(&self) -> Option<Outlook> {
        let (_, outlook) = self.camp.foreseen.filter(|_| self.camp.offered)?;
        Some(outlook)
    }

    fn kept_outlook(&self, country: &Country) -> Option<Outlook> {
        let (at, outlook) = self.camp.foreseen?;
        let fresh = at..at + SECOND;
        fresh.contains(&country.clock().time()).then_some(outlook)
    }

    /// Rejoue le froid de tous les pas qui restent, par les fonctions qui le font vraiment.
    fn foresee(&self, s: &Senses, country: &Country) -> Outlook {
        let mut body = self.vitals.clone();
        // Une première mort rattrapée reste une mort annoncée.
        body.mercy = false;
        let (around, cold) = (curled(self.around(s)), chill_of(s));
        for time in country.clock().time() + 1..DAWN {
            body.chill(&around, frost(time, DUSK, cold));
            if body.over.is_some() {
                break;
            }
        }
        let heat = body.heat.max(0) / FINE;
        let why = if heat >= QUIET {
            Why::Nothing
        } else if self.vitals.soaked() {
            Why::Soaked
        } else if self.vitals.heat < NUMB * FINE {
            Why::Numb
        } else if s.raining && !s.cover {
            Why::Rain
        } else if bare_and_cold(s) {
            Why::ColdPlace
        } else if country.clock().time() > DUSK + PROMPT {
            Why::Late
        } else {
            // À l'heure, au sec et au doux : il ne reste que le froid qu'on avait déjà.
            Why::Numb
        };
        Outlook { heat, why }
    }

    /// L'appui que ce pas tient.
    pub(super) fn press(&self, s: &Senses) -> Press {
        if s.acting {
            self.camp.press
        } else {
            Press::Free
        }
    }

    /// L'appui reçoit son usage quand il sert pour la première fois, avant tout geste de ce pas ; lâché, il
    /// l'oublie. Pris en marchant, devant une bête ou avant l'heure, il attend donc : sinon on resterait debout
    /// dans le froid, la touche tenue, en croyant dormir.
    pub(super) fn grip(&mut self, s: &Senses, country: &Country) {
        self.camp.press = match self.press(s) {
            Press::Free if s.acting => match self.target(s, country) {
                Target::None => Press::Free,
                // Passer au bord d'un lac en courant n'est pas boire.
                Target::Drink if !can_sip(s) => Press::Free,
                Target::Rest if self.den_near(s).is_none() => Press::Bed,
                wants if self.passes_by(s, country, wants) => Press::Free,
                _ => Press::Other,
            },
            held => held,
        };
    }

    /// L'aube efface la nuit, pas l'appui : la touche encore tenue ne se met pas à manger, même si elle
    /// attendait la fin d'une alerte pour recoucher.
    pub(super) fn end_night(&mut self, s: &Senses) {
        let alarmed = self.camp.wary > 0 || threatened(s);
        let waited = s.acting && self.camp.press == Press::Free && alarmed && self.settled(s);
        self.camp = Camp {
            press: if waited { Press::Bed } else { self.camp.press },
            ..Camp::default()
        };
    }

    /// Peut-on se coucher ici, ou y rester ?
    pub(super) fn lies_here(&self, s: &Senses, country: &Country) -> bool {
        self.could_lie(s, country) && !threatened(s) && self.camp.wary == 0
    }

    /// Le sommeil passe-t-il avant un petit creux ? Là où l'on se coucherait, là où l'on freine pour le
    /// faire, et là où l'on attend de se recoucher après une alerte : sinon une gorgée prise en attendant
    /// coûterait la nuit. Menacé sans avoir été réveillé, non.
    pub(super) fn bedtime(&self, s: &Senses, country: &Country) -> bool {
        let stops = country.clock().is_late() && self.grounded(s) && !s.moving;
        stops && (self.camp.wary > 0 || !threatened(s))
    }

    /// Ce repas ou cette eau ne sont-ils que sur le chemin d'un corps rassasié, qui se coucherait s'il
    /// s'arrêtait et sans la bête qui menace ? Il y goûte en attendant, et l'appui reste libre : pris ainsi,
    /// il le laisserait debout toute la nuit, la touche tenue.
    fn passes_by(&self, s: &Senses, country: &Country, wants: Target) -> bool {
        let [hunger, thirst, _] = self.vitals.reserves();
        let needed = match wants {
            Target::Eat => hunger < PECKISH,
            Target::Drink => s.water != Some(Water::Salt) && thirst < PECKISH,
            _ => true,
        };
        country.clock().is_late() && self.grounded(s) && !needed && self.den_near(s).is_none()
    }

    /// La même chose que [`Wild::lies_here`], sans regarder les bêtes.
    fn could_lie(&self, s: &Senses, country: &Country) -> bool {
        country.clock().is_late() && self.settled(s)
    }

    /// À l'arrêt, au sol et au sec. Couché, être poussé ne lève pas ; vouloir marcher, si.
    fn settled(&self, s: &Senses) -> bool {
        let still = self.vitals.body.gait(s.speed, s.running) == Gait::Still;
        self.grounded(s) && !s.moving && (still || self.stays_down(s))
    }

    /// La même chose, sans regarder s'il avance.
    fn grounded(&self, s: &Senses) -> bool {
        let afoot = !(s.airborne || s.flying || s.swimming || s.under);
        !self.dead() && afoot && s.depth <= WETTING
    }

    fn stays_down(&self, s: &Senses) -> bool {
        self.camping() && s.acting
    }

    /// Avant ce que le pas fait au corps, à chaque pas du pays : la menace réveille, jamais le coup.
    pub(super) fn keep_watch(&mut self, s: &Senses) {
        let camp = &mut self.camp;
        for left in [&mut camp.warm, &mut camp.shaken] {
            *left = left.saturating_sub(1);
        }
        if !threatened(s) {
            camp.wary = camp.wary.saturating_sub(1);
        } else if camp.wary > 0 {
            camp.wary = CALM;
        }
        if threatened(s) && self.camping() {
            self.rouse(Rouser::Beast);
        }
    }

    pub(super) fn rouse(&mut self, by: Rouser) {
        self.resting = false;
        match by {
            Rouser::Beast => {
                (self.camp.wary, self.camp.warm) = (CALM, WARM);
                self.camp.down = false;
            }
            Rouser::Cold => (self.camp.warned, self.camp.shaken) = (true, SHAKEN),
        }
        self.events.push(WildEvent::Roused { by });
    }

    /// Le froid de ce pas ; il réveille avant de tuer.
    pub(super) fn cool(&mut self, s: &Senses, country: &Country) {
        let frost = frost(country.clock().time(), DUSK, self.cold(s));
        self.vitals.chill(&self.around(s), frost);
        self.relay(None);
        if self.camping() && !self.camp.warned && self.vitals.heat < SHIVER * FINE {
            self.rouse(Rouser::Cold);
        }
    }

    /// Rigueur de la halte, tant qu'on y est couché et un moment après qu'une bête en a chassé. Une pluie
    /// légère en pays doux ne la rend pas pire que debout.
    pub(super) fn curled_cold(&self, s: &Senses, standing: i32) -> i32 {
        if self.camping() {
            chill_of(s)
        } else if self.camp.warm > 0 {
            chill_of(s).min(standing)
        } else {
            standing
        }
    }

    /// Après le pas : ce que l'écran dira du retour et de la nuit.
    pub(super) fn look_ahead(&mut self, s: &Senses, country: &Country) {
        self.camp.home = self.way_home(s, country);
        self.camp.cold_place = self.cold_place(s, country);
        let outlook = self.outlook(s, country);
        self.camp.offered = outlook.is_some();
        if self.kept_outlook(country).is_none() {
            let now = country.clock().time();
            self.camp.foreseen = outlook.map(|outlook| (now, outlook));
        }
    }

    fn way_home(&self, s: &Senses, country: &Country) -> Home {
        let time = country.clock().time();
        if time < LATE || self.sheltered {
            return Home::Quiet;
        }
        let left = i64::from(NIGHT.saturating_sub(time).max(DARK));
        let trots = i64::from(self.trot()) * left * 100 / (i64::from(SECOND) * DETOUR);
        let reach = match self.camp.home {
            Home::Far => ARRIVED - 1,
            _ => i32::try_from(trots).unwrap_or(i32::MAX).max(LEFT),
        };
        let mut dens = self.dens(s);
        if dens.any(|den| within(s.player, den, reach)) {
            Home::Near
        } else {
            Home::Far
        }
    }

    /// Ce que l'appelant a dit ; sinon l'allure la plus rapide qui n'essouffle pas.
    fn trot(&self) -> i32 {
        let said = [self.config.trot, self.vitals.body.cruise];
        said.into_iter().find(|trot| *trot > 0).unwrap_or(TROT)
    }
}

/// Fin d'après-midi passée, et jusqu'à l'aube.
pub fn late(country: &Country) -> bool {
    country.clock().time() >= LATE
}
