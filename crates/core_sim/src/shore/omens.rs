//! Ce que l'événement du jour, tiré par la Donne (spec 012), change dans la règle.
//!
//! Rien n'est retenu ni sauvegardé : tout se relit sur [`Cast::event`](super::Cast) à chaque pas,
//! et l'appelant peut redonner le même `Cast` autant de fois qu'il veut. Sans `Cast` ou sans
//! événement, chaque fonction rend la valeur neutre.
//!
//! Sans effet ici : étoile filante, pluie d'étoiles, météorite, halo, arc-en-ciel (du ciel, à
//! regarder). La crue, l'étiage et l'éboulis demandent aussi un geste du paysage : le plan d'eau
//! suit [`Shore::water_shift`], les blocs sont posés par l'affichage.
//!
//! Toutes les valeurs sont provisoires, à régler en jouant.

use creature_core::Diet;

use super::{Gait, Kind, Shore, DUSK, SECOND};
use crate::deal::Event;
use crate::Vec2;

/// La crue ou l'étiage déplacent le plan d'eau d'autant, en mm.
const WATER_SHIFT: i32 = 300;
/// Le troupeau passe entre ces deux heures.
const HERD_COMES: u32 = 90 * SECOND;
/// Deux minutes, pas plus : la rive n'est jamais plus longtemps sans chasseur (`cast.rs`).
const HERD_GONE: u32 = 210 * SECOND;
/// Dans la brume, on ne voit pas plus loin ; l'Affût couché, lui, se devine de plus près encore.
const MIST_SIGHT: [i32; 3] = [15_000, 8_000, 15_000];
/// Le gel précoce : le froid vient plus tôt, mord plus fort, sans pousser au-delà de `FROST_MOST`
/// un lieu qui n'y était pas déjà.
const FROST_LEAD: u32 = 30 * SECOND;
const FROST_BITE: i32 = 125;
const FROST_MOST: i32 = 160;
/// Portée de la détente de l'Affût quand l'eau basse le tient loin de la berge, en mm.
const LOW_SPRING: i32 = 3_600;

impl Shore {
    pub(super) fn event(&self) -> Option<Event> {
        self.cast.as_ref()?.event
    }

    /// Écart du plan d'eau aujourd'hui, en mm : la crue le monte, l'étiage le baisse. L'affichage
    /// déplace l'eau d'autant, et `Senses::depth` le dit alors : la règle ne l'ajoute pas.
    pub fn water_shift(&self) -> i32 {
        match self.event() {
            Some(Event::Flood) => WATER_SHIFT,
            Some(Event::LowWater) => -WATER_SHIFT,
            _ => 0,
        }
    }

    /// Un troupeau passe en ce moment : il couvre les bruits et détourne les chasseurs.
    pub fn herd_passing(&self) -> bool {
        self.event() == Some(Event::Herd) && (HERD_COMES..HERD_GONE).contains(&self.clock)
    }

    /// Ce que l'événement écarte : l'Aplomb ne vole ni dans la brume ni sous l'orage, et le
    /// troupeau occupe tout le monde.
    pub(super) fn held_back(&self, kind: Kind) -> bool {
        let grounded = matches!(self.event(), Some(Event::ThickMist | Event::DryStorm));
        kind == Kind::Sky && grounded || self.herd_passing()
    }

    /// Bruit du corps, en pour cent : couvert par le tonnerre ou le troupeau, grossi par les
    /// pierres d'un éboulis dès qu'on trotte.
    pub(super) fn din(&self, gait: Gait) -> i32 {
        match self.event() {
            Some(Event::DryStorm) => 75,
            Some(Event::Herd) if self.herd_passing() => 50,
            Some(Event::Rockfall) if gait >= Gait::Trot => 125,
            _ => 100,
        }
    }

    /// Ce que le joueur entend des chasseurs, en pour cent : les mêmes bruits le gênent aussi.
    pub(super) fn hearing(&self) -> i32 {
        if self.event() == Some(Event::DryStorm) || self.herd_passing() {
            50
        } else {
            100
        }
    }

    /// Portée de vue la nuit, en millièmes de celle du jour, d'après celle du corps.
    pub(super) fn night_sight(&self, body: i64) -> i64 {
        match self.event() {
            Some(Event::Aurora) => (1_000 + body) / 2,
            Some(Event::MoonlessNight) => body * 60 / 100,
            _ => body,
        }
    }

    /// Au-delà, la brume cache ce chasseur.
    pub(super) fn haze(&self, by: Kind) -> i32 {
        if self.event() == Some(Event::ThickMist) {
            MIST_SIGHT[by as usize]
        } else {
            i32::MAX
        }
    }

    /// Ce que coûte la nage, en pour cent d'une allure ordinaire.
    pub(super) fn swim_toll(&self) -> i32 {
        match self.event() {
            Some(Event::Flood) => 300,
            Some(Event::LowWater) => 150,
            _ => 200,
        }
    }

    /// Faim rendue par une plante, en pour cent. Les insectes éclos nourrissent qui les digère.
    pub(super) fn harvest(&self, diet: Option<Diet>) -> i32 {
        match self.event() {
            Some(Event::Bloom) => 140,
            Some(Event::InsectHatch) if diet == Some(Diet::Omnivore) => 140,
            _ => 100,
        }
    }

    /// Heure où le froid commence, et sa rigueur, en pour cent.
    pub(super) fn frost(&self) -> (u32, i32) {
        let cold = self.config.cold;
        if self.event() == Some(Event::EarlyFrost) {
            let sharper = (cold * FROST_BITE / 100).min(FROST_MOST);
            (DUSK - FROST_LEAD, sharper.max(cold))
        } else {
            (DUSK, cold)
        }
    }

    /// La crue rince les mares croupies.
    pub(super) fn rinsed(&self) -> bool {
        self.event() == Some(Event::Flood)
    }

    /// Portée de la détente de l'Affût couché dans l'eau, en mm, si l'événement la change.
    pub(super) fn low_spring(&self) -> Option<i32> {
        (self.event() == Some(Event::LowWater)).then_some(LOW_SPRING)
    }

    /// La carcasse échouée la plus proche : la Coureuse y vient. Ses places sont celles de
    /// [`Build::carrion`](super::Build).
    pub(super) fn lure(&self, player: Vec2) -> Option<Vec2> {
        let build = self.build.as_ref()?;
        let carrion = build
            .carrion
            .iter()
            .filter(|_| self.event() == Some(Event::Carcass));
        carrion
            .copied()
            .min_by_key(|p| (p.dist_sq(player), p.x, p.y))
    }
}
