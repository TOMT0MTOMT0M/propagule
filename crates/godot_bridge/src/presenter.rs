//! De la vue réseau (15 instantanés par seconde, en entiers) à l'image : interpolation et
//! conversion en micromètres et radians. Aucune règle de jeu.

use std::collections::VecDeque;
use std::f32::consts::{PI, TAU};

use core_sim::TICK_HZ;
use protocol::{EntityKind, EntityState, SelfState, View, HEADING_STEPS, WIRE_UNITS_PER_UM};

/// Retard visé sur le dernier instantané, en pas : il y a presque toujours une vue de chaque
/// côté de l'instant affiché.
const DELAY: f64 = 1.5;
/// Au-delà de cet écart (gel de l'affichage), l'horloge saute au lieu de rattraper.
const MAX_LAG: f64 = 8.0;
const HISTORY: usize = 12;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct CellPose {
    pub id: u32,
    pub species: u8,
    /// Joueur ou bot qui la mène, 0 pour une cellule sans maître.
    pub owner: u8,
    pub pos: [f32; 2],
    /// Dans `-PI..PI`.
    pub heading: f32,
    pub radius: f32,
    pub tier: u8,
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct PlayerPose {
    /// `id` vaut 0 pendant l'attente d'une réapparition ; le reste garde sa dernière valeur.
    pub cell: CellPose,
    /// 0 à 1.
    pub energy: f32,
}

#[derive(Default)]
pub struct Presenter {
    views: VecDeque<View>,
    /// Instant affiché, en pas du serveur.
    clock: f64,
    me: SelfState,
    player: PlayerPose,
}

impl Presenter {
    pub fn push(&mut self, view: &View) {
        if self.views.is_empty() {
            self.clock = f64::from(view.tick);
        }
        if self.views.len() == HISTORY {
            self.views.pop_front();
        }
        self.views.push_back(view.clone());
    }

    /// Avance l'instant affiché. Il ne recule jamais et ne dépasse jamais la dernière vue.
    pub fn advance(&mut self, delta: f64, me: SelfState) {
        self.me = me;
        let Some(latest) = self.views.back().map(|v| f64::from(v.tick)) else {
            return;
        };
        let error = latest - DELAY - self.clock;
        let next = if error > MAX_LAG {
            latest - DELAY
        } else {
            // Rattrape doucement son retard ou son avance.
            self.clock + delta * f64::from(TICK_HZ) * (1.0 + (error * 0.1).clamp(-0.5, 0.5))
        };
        self.clock = next.min(latest).max(self.clock);
        while self
            .views
            .get(1)
            .is_some_and(|v| f64::from(v.tick) <= self.clock)
        {
            self.views.pop_front();
        }
        self.player = self.current_player();
    }

    pub fn player(&self) -> PlayerPose {
        self.player
    }

    /// Dernier état exact du joueur, sans interpolation.
    pub fn me(&self) -> SelfState {
        self.me
    }

    /// Cellules visibles à l'instant affiché, dans l'ordre des identifiants.
    pub fn cells(&self) -> impl Iterator<Item = CellPose> + '_ {
        let shown = self.views.front().into_iter().flat_map(|v| &v.entities);
        shown
            .filter(|e| e.identity.kind == EntityKind::Cell)
            .map(|e| self.pose(e))
    }

    /// Position et sorte de chaque nourriture visible.
    pub fn food(&self) -> impl Iterator<Item = ([f32; 2], u8)> + '_ {
        let shown = self.views.front().into_iter().flat_map(|v| &v.entities);
        shown
            .filter(|e| e.identity.kind == EntityKind::Food)
            .map(|e| (position((e.x, e.y)), e.identity.species))
    }

    /// Pose de `from` (première vue), interpolée vers la vue suivante si l'entité y est encore.
    fn pose(&self, from: &EntityState) -> CellPose {
        let start = convert(from);
        let (Some(a), Some(b)) = (self.views.front(), self.views.get(1)) else {
            return start;
        };
        let Some(to) = b.get(from.id) else {
            return start;
        };
        let end = convert(to);
        let span = f64::from(b.tick) - f64::from(a.tick);
        let t = ((self.clock - f64::from(a.tick)) / span).clamp(0.0, 1.0) as f32;
        let mix = |a: f32, b: f32| a + (b - a) * t;
        let turn = wrap(end.heading - start.heading);
        CellPose {
            pos: [mix(start.pos[0], end.pos[0]), mix(start.pos[1], end.pos[1])],
            heading: wrap(start.heading + turn * t),
            radius: mix(start.radius, end.radius),
            ..start
        }
    }

    fn current_player(&self) -> PlayerPose {
        let id = self.me.cell;
        let shown = self.views.front().and_then(|v| v.get(id));
        // Tout juste née : elle n'est encore que dans la dernière vue.
        let newborn = || self.views.back().and_then(|v| v.get(id)).map(convert);
        match shown.map(|e| self.pose(e)).or_else(newborn) {
            Some(cell) => PlayerPose {
                cell,
                energy: self.me.energy as f32 / self.me.energy_max.max(1) as f32,
            },
            None => PlayerPose {
                cell: CellPose {
                    id: 0,
                    ..self.player.cell
                },
                energy: 0.0,
            },
        }
    }
}

/// Point du protocole, en micromètres.
pub fn position((x, y): (i32, i32)) -> [f32; 2] {
    [micrometers(x), micrometers(y)]
}

fn micrometers(v: i32) -> f32 {
    v as f32 / WIRE_UNITS_PER_UM as f32
}

fn wrap(angle: f32) -> f32 {
    (angle + PI).rem_euclid(TAU) - PI
}

fn convert(e: &EntityState) -> CellPose {
    CellPose {
        id: e.id,
        species: e.identity.species,
        owner: e.identity.owner,
        pos: position((e.x, e.y)),
        heading: wrap(f32::from(e.heading) / f32::from(HEADING_STEPS) * TAU),
        radius: micrometers(e.radius.into()),
        tier: e.tier,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use protocol::Identity;

    fn view(tick: u32, x: i32, heading: u16) -> View {
        let identity = Identity {
            kind: EntityKind::Cell,
            owner: 1,
            species: 0,
        };
        let cell = EntityState {
            x,
            heading,
            radius: 320,
            ..EntityState::blank(7, identity)
        };
        View {
            tick,
            entities: vec![cell],
        }
    }

    #[test]
    fn motion_is_smooth_between_snapshots() {
        let me = SelfState {
            cell: 7,
            energy: 30,
            energy_max: 60,
            ..SelfState::default()
        };
        let mut presenter = Presenter::default();
        let (mut last, mut steps) = (None, Vec::new());
        // 60 images par seconde, une vue toutes les 4 images, 2 µm par vue.
        for frame in 0..400u32 {
            if frame % 4 == 0 {
                let n = frame / 4;
                presenter.push(&view(
                    n * 2,
                    (n * 32) as i32,
                    (1_000 + n * 8) as u16 % 1_024,
                ));
            }
            presenter.advance(1.0 / 60.0, me);
            let pose = presenter.player();
            assert_eq!(presenter.cells().next(), Some(pose.cell));
            assert_eq!((pose.energy, pose.cell.radius), (0.5, 20.0));
            if let Some(last) = last.replace(pose.cell) {
                steps.push((
                    pose.cell.pos[0] - last.pos[0],
                    wrap(pose.cell.heading - last.heading),
                ));
            }
        }
        // En régime établi, chaque image avance d'environ un quart de vue.
        for (dx, turn) in &steps[60..] {
            assert!((0.35..0.65).contains(dx), "{dx}");
            assert!((0.008..0.017).contains(turn), "{turn}");
        }
    }

    #[test]
    fn a_dead_player_keeps_its_last_place() {
        let alive = SelfState {
            cell: 7,
            energy: 1,
            energy_max: 1,
            ..SelfState::default()
        };
        let mut presenter = Presenter::default();
        presenter.push(&view(2, 160, 0));
        presenter.advance(0.01, alive);
        presenter.push(&View {
            tick: 4,
            entities: vec![],
        });
        presenter.advance(0.01, SelfState::default());
        let player = presenter.player();
        assert_eq!((player.cell.id, player.energy), (0, 0.0));
        assert_eq!(player.cell.pos, [10.0, 0.0]);
    }
}
