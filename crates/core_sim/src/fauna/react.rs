//! Ce qu'une espèce fait face au joueur, et ce que nos actes changent à sa confiance
//! (règles 24 à 29). Fonctions pures, sans mémoire : ce qui dure est dans [`Scene`].

use super::Temperament;
use crate::shore::{Pressure, Temper};

/// Une territoriale menace, charge, renonce : distances en mm (règle 26).
pub const THREAT_MM: i32 = 15_000;
pub const CHARGE_MM: i32 = 6_000;
pub const CHASE_LIMIT_MM: i32 = 40_000;
/// Les mêmes quand elle nous en veut (confiance sous -30).
pub const SORE_THREAT_MM: i32 = 25_000;
pub const SORE_CHARGE_MM: i32 = 12_000;
/// Une craintive qui nous en veut fuit d'aussi loin, même sans nous entendre.
pub const SORE_FLIGHT_MM: i32 = 30_000;
/// Une chasseuse nous voit debout d'aussi loin, de jour ; une compagne aussi, à toute heure.
pub const SIGHT_MM: i32 = 40_000;
/// De nuit : le rapport de la Coureuse (décision 87, 16 m puis 7 m). Tapi, moitié moins.
pub const NIGHT_SIGHT_MM: i32 = SIGHT_MM / 16 * 7;
/// Une sociable vient voir de cette distance, et s'écarte du bruit en dessous de la seconde.
pub const CURIOUS_MM: i32 = 25_000;
pub const STARTLE_MM: i32 = 12_000;

/// Paliers de la confiance (règle 28). Le gîte partagé, à 90, se branchera avec E7b.
pub const TRUST_SORE: i32 = -30;
pub const TRUST_PEACE: i32 = 30;
pub const TRUST_FOLLOWS: i32 = 60;
pub const MOST_TRUST: i32 = 100;
/// Une chasseuse tolère, sans plus (règle 29).
pub const TRUST_HUNTER_CAP: i32 = 30;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Reaction {
    Ignore = 0,
    Approach = 1,
    Threaten = 2,
    Charge = 3,
    Hunt = 4,
    Flee = 5,
}

impl Reaction {
    /// Compte parmi les menaces pressantes (règle 25).
    pub fn presses(self) -> bool {
        matches!(self, Self::Threaten | Self::Charge | Self::Hunt)
    }
}

/// Ce que l'espèce perçoit du joueur.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Scene {
    pub distance_mm: i32,
    /// Elle est dans son rayon de bruit.
    pub heard: bool,
    pub wounded: bool,
    pub sheltered: bool,
    pub in_water: bool,
    pub night: bool,
    /// Il est tapi.
    pub crouching: bool,
    /// Elle court déjà après lui.
    pub chasing: bool,
    /// C'est un petit du joueur, pas le joueur.
    pub young: bool,
    /// Il vient de l'attaquer.
    pub attacked: bool,
    /// Elle a déjà chargé pendant cette rencontre.
    pub charged: bool,
    /// Une plaie est ouverte, de qui qu'elle vienne.
    pub hurt: bool,
}

/// D'où une chasseuse voit le joueur, en mm : moins loin la nuit, et de moitié s'il est tapi
/// (décision 87). Lancée, elle ne le quitte plus des yeux.
fn hunter_sight(scene: &Scene) -> i32 {
    if scene.chasing {
        return SIGHT_MM;
    }
    let far = if scene.night {
        NIGHT_SIGHT_MM
    } else {
        SIGHT_MM
    };
    if scene.crouching {
        far / 2
    } else {
        far
    }
}

pub fn react(temperament: Temperament, gap: i32, trust: i32, scene: &Scene) -> Reaction {
    let within = |mm: i32| scene.distance_mm <= mm;
    // L'abri arrête tout le monde ; l'eau, pas la plus forte.
    let refuge = scene.sheltered || (scene.in_water && gap <= 1);
    let sore = trust < TRUST_SORE;
    let peace = trust >= TRUST_PEACE;

    // Blessée, une bête qui n'est pas plus forte charge une fois, puis fuit tant que la plaie est ouverte
    // (règle 23 de la spec 026). Son tempérament ne la ramène jamais vers nous.
    let answers = scene.attacked && !scene.charged && !refuge;
    if scene.hurt && gap <= 0 && !answers {
        return if scene.attacked || scene.heard || within(THREAT_MM) {
            Reaction::Flee
        } else {
            Reaction::Ignore
        };
    }
    if scene.attacked {
        if gap <= -2 || temperament == Temperament::Fearful {
            return Reaction::Flee;
        }
        if !refuge {
            return if gap >= 1 && temperament == Temperament::Hunting {
                Reaction::Hunt
            } else {
                Reaction::Charge
            };
        }
    }
    match temperament {
        Temperament::Fearful => {
            if (scene.heard && !peace) || (sore && within(SORE_FLIGHT_MM)) {
                Reaction::Flee
            } else {
                Reaction::Ignore
            }
        }
        Temperament::Territorial => {
            let (threat, charge) = if sore {
                (SORE_THREAT_MM, SORE_CHARGE_MM)
            } else if peace {
                // Elle nous tolère, mais pas dans ses pattes : ni charge ni fuite.
                (CHARGE_MM, -1)
            } else {
                (THREAT_MM, CHARGE_MM)
            };
            // Lancée, une plus forte va jusqu'à sa limite ; à égalité, elle ne charge qu'une fois. Devant
            // un abri ou dans l'eau, elle menace, sans plus.
            let chases = scene.charged && gap >= 1 && !peace && within(CHASE_LIMIT_MM);
            let provoked = within(charge);
            let charges = chases || (provoked && gap >= 0 && !(gap == 0 && scene.charged));
            if charges && !refuge {
                Reaction::Charge
            } else if provoked && gap < 0 {
                Reaction::Flee
            } else if within(threat) {
                Reaction::Threaten
            } else {
                Reaction::Ignore
            }
        }
        Temperament::Hunting => {
            let noticed = scene.heard || within(hunter_sight(scene));
            let dares = gap >= 1 || scene.young || (gap == 0 && (scene.night || scene.wounded));
            if noticed && dares && !peace && !refuge {
                Reaction::Hunt
            } else {
                Reaction::Ignore
            }
        }
        Temperament::Sociable => {
            let startled = scene.heard && within(STARTLE_MM) && !peace;
            let follows = trust >= TRUST_FOLLOWS && within(SIGHT_MM);
            if startled || (sore && (scene.heard || within(SORE_FLIGHT_MM))) {
                Reaction::Flee
            } else if follows || (!scene.heard && within(CURIOUS_MM)) {
                Reaction::Approach
            } else {
                Reaction::Ignore
            }
        }
    }
}

/// Lesquelles de ces réactions ont le droit de presser le joueur, toutes espèces confondues : les
/// premières de la liste, deux au plus hors allure Rude (décision 44). Ce qui ne presse pas rend
/// faux. À l'appelant de mettre en tête celles qui pressent déjà.
pub fn may_press(temper: Temper, reactions: &[Reaction]) -> Vec<bool> {
    let mut left = Pressure::of(1, temper).most;
    reactions
        .iter()
        .map(|reaction| {
            let allowed = reaction.presses() && left > 0;
            left -= u32::from(allowed);
            allowed
        })
        .collect()
}

/// Un acte du joueur envers une espèce (règle 27).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Deed {
    /// Calme à moins de 12 m, une minute. Une fois par jour et par groupe : à l'appelant.
    StayedCalm,
    LeftFood,
    DroveHunterOff,
    RanThrough,
    Wounded,
    Killed,
}

impl Deed {
    pub fn effect(self) -> i32 {
        match self {
            Self::StayedCalm => 4,
            Self::LeftFood => 8,
            Self::DroveHunterOff => 15,
            Self::RanThrough => -5,
            Self::Wounded => -20,
            Self::Killed => -40,
        }
    }
}

/// Confiance d'une espèce après un acte, de -100 à 100, ou à 30 pour une chasseuse.
pub fn trust_after(temperament: Temperament, trust: i32, deed: Deed) -> i32 {
    let most = if temperament == Temperament::Hunting {
        TRUST_HUNTER_CAP
    } else {
        MOST_TRUST
    };
    (trust + deed.effect()).clamp(-MOST_TRUST, most)
}
