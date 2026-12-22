//! La courbe des premières journées (`le-jeu-complet.md` §4, `boucle-de-jeu.md` §3) : une chose
//! nouvelle par jour, et un avertissement qui raccourcit sans jamais passer sous [`WARNING`].
//! Une journée dure sept à dix minutes : les vingt premières minutes couvrent les jours 1 à 3.
//!
//! Rien n'est caché : l'allure et le jour décident, pas le nombre de morts.

use super::SECOND;

/// Aucun danger ne frappe moins de tant de pas après s'être annoncé (1,6 s).
pub const WARNING: u32 = 48;

/// Dureté choisie par le joueur (décision 44).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub enum Temper {
    Calm = 0,
    #[default]
    Brisk = 1,
    Harsh = 2,
}

/// Ce que la rive demande un jour donné.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Pressure {
    /// Pas sans chasse au début du jour.
    pub grace: u32,
    /// Durée d'un avertissement.
    pub warning: u32,
    /// Durée d'une charge de la Coureuse, puis de son repos.
    pub charge: u32,
    pub retreat: u32,
    /// Part de sa pointe de vitesse que la Coureuse engage, en pour cent.
    pub fierce: i32,
    /// L'Affût tient les points d'eau.
    pub ambush: bool,
    /// L'Aplomb tourne dans le ciel. Il vient de toute façon chercher qui vole.
    pub sky: bool,
    /// Eau croupie et plaies négligées rendent malade.
    pub sickness: bool,
    /// Le soleil et l'effort échauffent.
    pub heat: bool,
    /// Portée de l'ouïe, en pour cent.
    pub ears: i32,
    /// Menaces pressantes à la fois ; aucune nouvelle ne s'ouvre au-delà.
    pub most: u32,
}

impl Pressure {
    pub fn of(day: u32, temper: Temper) -> Self {
        let (grace, warning, charge, retreat, fierce) = match day {
            0 | 1 => (90, 78, 7, 40, 82),
            // Le corps vient de changer : deux minutes pour l'essayer.
            2 => (120, 66, 10, 34, 92),
            3 => (120, 57, 12, 30, 100),
            _ => (90, 50, 13, 26, 100),
        };
        let mut p = Self {
            grace: grace * SECOND,
            warning,
            charge: charge * SECOND,
            retreat: retreat * SECOND,
            fierce,
            ambush: day >= 2,
            sky: day >= 3,
            sickness: day >= 2,
            heat: day >= 3,
            ears: 100,
            most: 2,
        };
        match temper {
            Temper::Calm => {
                p.grace += 30 * SECOND;
                p.warning += 18;
                p.retreat = p.retreat * 3 / 2;
                p.sky = false;
                p.ears = 80;
            }
            Temper::Brisk => {}
            Temper::Harsh => {
                p.retreat = p.retreat * 2 / 3;
                p.warning = WARNING;
                p.ears = 125;
                p.most = u32::MAX;
            }
        }
        p
    }
}

/// Nourriture que la rive offre un jour donné, en pour cent du premier jour en allure Vive. Lue
/// par la Donne (`core_sim::deal`), pas encore par la rive.
pub fn plenty(day: u32, temper: Temper) -> i32 {
    let base = match day {
        0 | 1 => 100,
        2 => 85,
        3 => 75,
        _ => 65,
    };
    match temper {
        Temper::Calm => base * 120 / 100,
        Temper::Brisk => base,
        Temper::Harsh => base * 80 / 100,
    }
}
