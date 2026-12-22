//! Les chasseurs de la partie, tirés par la Donne (spec 012) : jour d'entrée, heures, patience,
//! terrain.
//!
//! La rive s'en passe : sans [`Cast`], les jours viennent de [`Pressure`](super::Pressure) et
//! chacun chasse à toute heure, comme avant. Un `Cast` est du décor, comme `ShoreConfig` : il
//! n'entre pas dans la sauvegarde, l'appelant le redonne à la reprise.
//!
//! Toutes les valeurs sont provisoires, à régler en jouant.

use super::{Kind, Shore, Temper, DAWN, DUSK, NIGHT, SECOND};
use crate::deal::{Deal, Event, Hunter, Watch};
use crate::Vec2;

/// Rondes de la Coureuse hors de sa garde : elle seule est de toutes les parties, dès le jour 1 et
/// toujours dessinée. Quelle que soit la garde tirée et le troupeau (`omens.rs`), jamais plus de
/// 120 s sans personne. En secondes, début compris, fin exclue.
const ROUNDS: [(u32, u32); 4] = [(0, 120), (210, 270), (390, 450), (540, 600)];
/// Répit du premier matin avec la Donne, puis quand la partie est douce : sans lui, 90 et 120 s.
/// Une première rencontre reste possible avant 90 s ; l'annonce garde toute sa durée.
const FIRST_GRACE: [u32; 2] = [45 * SECOND, 60 * SECOND];

/// Ce que la Donne dit de la journée à la rive.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Cast {
    pub hunters: Vec<Hunter>,
    /// L'affichage sait montrer l'Affût, puis l'Aplomb. Éteint, il dort : rien d'invisible ne mord.
    pub drawn: [bool; 2],
    /// Places de chaque terrain, rangées par [`Ground`](crate::deal::Ground). Une liste vide : le chasseur se passe de
    /// préférence.
    pub grounds: [Vec<Vec2>; 4],
    /// Calme ou partie d'accueil : l'Aplomb ne corrige pas son piqué et se repose deux fois plus.
    pub gentle: bool,
    /// Événement du jour ; ses effets sont dans `omens.rs`.
    pub event: Option<Event>,
}

impl Cast {
    /// Les chasseurs d'une Donne, sans terrain ni dessin.
    pub fn of(deal: &Deal, event: Option<Event>) -> Self {
        Self {
            hunters: deal.hunters.clone(),
            gentle: deal.welcome || deal.temper == Temper::Calm,
            event,
            ..Self::default()
        }
    }

    pub(super) fn hunter(&self, kind: Kind) -> Option<&Hunter> {
        self.hunters.iter().find(|h| h.kind == kind)
    }

    /// Les places du terrain préféré de ce chasseur.
    pub(super) fn haunts(&self, kind: Kind) -> &[Vec2] {
        self.hunter(kind)
            .map_or(&[], |h| &self.grounds[h.ground as usize])
    }

    fn is_drawn(&self, kind: Kind) -> bool {
        match kind {
            Kind::Runner => true,
            Kind::Ambush => self.drawn[0],
            Kind::Sky => self.drawn[1],
        }
    }
}

impl Watch {
    /// Chasse-t-il à cette heure ? Les heures sont larges et débordent sur le jour : le joueur
    /// passe la nuit au gîte, un chasseur qu'il ne croiserait jamais n'existerait pas.
    pub fn covers(self, clock: u32) -> bool {
        match self {
            Self::Day => clock < DUSK,
            Self::Dusk => (210 * SECOND..NIGHT + 30 * SECOND).contains(&clock),
            Self::Night => clock >= 300 * SECOND,
            Self::Dawn => !(270 * SECOND..DAWN - 60 * SECOND).contains(&clock),
        }
    }
}

impl Hunter {
    /// Dehors à cette heure : dans sa garde, ou pour la Coureuse dans une de ses rondes.
    pub fn on_duty(&self, clock: u32) -> bool {
        let round = |(from, to): (u32, u32)| (from * SECOND..to * SECOND).contains(&clock);
        self.watch.covers(clock) || self.kind == Kind::Runner && ROUNDS.into_iter().any(round)
    }
}

impl Shore {
    /// Donne à la rive les chasseurs de la partie. À appeler juste après `new` ou `load`.
    pub fn set_cast(&mut self, cast: Cast) {
        if self.config.day <= 1 {
            self.quiet = self.quiet.min(FIRST_GRACE[usize::from(cast.gentle)]);
        }
        self.cast = Some(cast);
    }

    pub fn cast(&self) -> Option<&Cast> {
        self.cast.as_ref()
    }

    /// Ce chasseur est-il de la partie, entré, montré, dans ses heures, et laissé libre par
    /// l'événement du jour ? Sinon il dort ou se
    /// tient à l'écart. Sans Donne, les jours de `Pressure` décident.
    pub fn awake(&self, kind: Kind) -> bool {
        let night = self.clock >= NIGHT;
        let Some(cast) = &self.cast else {
            let called = self.pressure.sky || self.tally.flew > super::SPOTTED;
            return match kind {
                Kind::Runner => true,
                Kind::Ambush => self.pressure.ambush,
                Kind::Sky => self.config.open_sky && called && !night,
            };
        };
        cast.is_drawn(kind)
            && !(kind == Kind::Sky && night)
            && !self.held_back(kind)
            && (cast.hunter(kind))
                .is_some_and(|h| self.config.day.max(1) >= h.enters && h.on_duty(self.clock))
    }

    /// Patience de ce chasseur, en pour cent. Rien sans Donne.
    pub(super) fn patience(&self, kind: Kind) -> Option<u32> {
        let hunter = self.cast.as_ref()?.hunter(kind)?;
        Some(hunter.patience.clamp(25, 400) as u32)
    }
}

/// Pointes admises pour le corps d'un chasseur, en mm/s : (la plus basse, la plus haute), selon
/// la pointe du joueur. À passer au tirage du corps.
///
/// - Coureuse, au sol : 85 à 108 %. À 108 %, sa plus longue charge (13 s, patience 130 %) reprend
///   moins de terrain que l'avertissement le plus court n'en laisse à qui file aussitôt.
/// - Affût, au sol : 30 à 80 %. Il ne poursuit pas ; sa détente est réglée par `beasts.rs`.
/// - Aplomb, en vol : 110 à 200 %. Il suit qui court ; on lui échappe par le couvert ou un
///   écart, pas à la course.
pub fn speed_bounds(kind: Kind, player_top: i32) -> (i32, i32) {
    let (low, high) = match kind {
        Kind::Runner => (85, 108),
        Kind::Ambush => (30, 80),
        Kind::Sky => (110, 200),
    };
    let part = |share: i64| (i64::from(player_top.max(0)) * share / 100).min(i32::MAX.into());
    (part(low) as i32, part(high) as i32)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shore::{Pressure, WARNING};

    #[test]
    fn a_sprint_away_beats_the_longest_charge() {
        let top = 8_000;
        let (_, fastest) = speed_bounds(Kind::Runner, top);
        let charge = Pressure::of(9, Temper::Harsh).charge as i32 * 130 / 100;
        assert!((fastest - top) * charge < top * WARNING as i32);
        for kind in [Kind::Runner, Kind::Ambush, Kind::Sky] {
            let (low, high) = speed_bounds(kind, i32::MAX);
            assert!(0 < low && low <= high);
            assert_eq!(speed_bounds(kind, -5), (0, 0));
        }
    }
}
