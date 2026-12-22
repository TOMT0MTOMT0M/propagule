//! Compléments de la spec 009 : interrupteurs de règles, site, vécu et bilan.

use creature_core::cell::OrganelleKind;

use crate::rules::FOOD_KINDS;
use crate::{Vec2, UNITS_PER_UM};

/// Règles ajoutées, toutes éteintes par défaut.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Complements {
    /// Une proie trop petite échappe à la bouche.
    pub mouth_window: bool,
    /// Le contact d'un prédateur coûte de l'énergie.
    pub touch_damage: bool,
    /// Le surcroît ralentit et attire.
    pub surplus_effects: bool,
    /// Un caractère par espèce sauvage.
    pub temperaments: bool,
    /// Le vécu pèse sur le tirage des ébauches.
    pub lived_drafts: bool,
}

impl Complements {
    pub const ALL: Self = Self {
        mouth_window: true,
        touch_damage: true,
        surplus_effects: true,
        temperaments: true,
        lived_drafts: true,
    };
}

/// Ce que le lieu de naissance change. En pour cent, sauf le courant.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SiteModifiers {
    /// Multiplie entretien et digestion.
    pub temperature: i32,
    /// Multiplie les perceptions des cellules sauvages.
    pub light: i32,
    /// Multiplie la quantité de grains et leur repousse.
    pub richness: i32,
    /// Dérive des cellules, en unités par pas.
    pub current: Vec2,
}

impl Default for SiteModifiers {
    fn default() -> Self {
        Self {
            temperature: 100,
            light: 100,
            richness: 100,
            current: Vec2::default(),
        }
    }
}

impl SiteModifiers {
    /// Préréglage provisoire d'un site de `monde.md` (1 à 9) ; neutre sinon.
    pub fn for_site(site: u8) -> Self {
        let (temperature, light, richness) = match site {
            1 => (100, 100, 130),
            2 => (70, 130, 60),
            3 => (100, 100, 90),
            4 => (130, 60, 100),
            5 => (60, 50, 50),
            6 => (110, 70, 150),
            7 => (135, 140, 80),
            8 => (100, 80, 90),
            9 => (90, 90, 80),
            _ => (100, 100, 100),
        };
        // Les Cheminées ont des courants montants : environ 5 µm/s.
        let current = if site == 4 {
            Vec2 {
                x: 0,
                y: -UNITS_PER_UM / 6,
            }
        } else {
            Vec2::default()
        };
        Self {
            temperature,
            light,
            richness,
            current,
        }
    }

    pub(crate) fn clamped(self) -> Self {
        let limit = 4 * UNITS_PER_UM;
        Self {
            temperature: self.temperature.clamp(50, 200),
            light: self.light.clamp(50, 150),
            richness: self.richness.clamp(25, 200),
            current: Vec2 {
                x: self.current.x.clamp(-limit, limit),
                y: self.current.y.clamp(-limit, limit),
            },
        }
    }
}

/// Vécu d'un joueur depuis sa dernière division.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Experience {
    pub meals: u32,
    pub prey: u32,
    pub grazed: u32,
    pub touched: u32,
    /// Pas passés sous un dixième d'énergie.
    pub famine: u32,
}

impl Experience {
    /// Poids d'une ébauche dans le tirage, de 1 à 9.
    pub fn weight(&self, kind: OrganelleKind) -> u32 {
        let score = match kind {
            OrganelleKind::Retort => self.meals / 10,
            OrganelleKind::Beater => self.prey.saturating_add(self.grazed),
            OrganelleKind::Ember => self.grazed.saturating_mul(3).saturating_add(self.touched),
            OrganelleKind::Garner => (self.famine / 30).saturating_add(self.touched * 2),
        };
        1 + score.min(8)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Death {
    pub tick: u32,
    /// Espèce du mangeur.
    pub by: u8,
    /// Paliers perdus.
    pub lost: u8,
}

/// Bilan d'un joueur depuis son arrivée.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Report {
    /// Durée en pas, figée à la fin de phase.
    pub ticks: u32,
    pub eaten_food: [u32; FOOD_KINDS as usize],
    pub eaten_prey: u32,
    pub divisions: u32,
    /// Organites gardés, dans l'ordre.
    pub organelles: Vec<OrganelleKind>,
    pub deaths: Vec<Death>,
    pub touched: u32,
    pub grazed: u32,
}
