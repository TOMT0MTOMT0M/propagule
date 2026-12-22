//! Deux chasseurs qui ne ressemblent pas à la Coureuse, ni par le corps ni par la façon.
//!
//! - **L'Affût** (la dalle) : couché au fond, près d'une berge où l'on vient boire. Il s'annonce,
//!   se détend en ligne droite vers l'endroit où l'on était à l'annonce, puis renonce : il ne
//!   poursuit jamais. Bouger ou bondir suffit. Le point d'eau reste ensuite libre un moment.
//! - **L'Aplomb** (l'éventail) : tourne haut dans le jour, se cale au-dessus de sa proie, puis
//!   pique là où elle **sera** si elle continue. Couvert, eau profonde ou changement de cap au
//!   dernier moment le font manquer. Voler ne protège pas : il pique aussi en l'air.
//!
//! Leur mouvement est ici, en entiers, et non dans le marcheur : l'affichage pose les corps où la
//! règle dit qu'ils sont.

use super::curve::Pressure;
use super::{within, Senses, SECOND};
use crate::{Rng, Vec2, TICK_HZ};

const HZ: i32 = TICK_HZ as i32;

/// Qui a annoncé, chargé, mordu ou renoncé.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Kind {
    #[default]
    Runner = 0,
    Ambush = 1,
    Sky = 2,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Phase {
    /// Pas là.
    #[default]
    Away = 0,
    /// Guette, ou tourne.
    Lurk = 1,
    Warn = 2,
    Strike = 3,
    /// A frappé ou renoncé : repart.
    Spent = 4,
}

impl Phase {
    pub(super) fn from_code(code: i64) -> Option<Self> {
        Some(match code {
            0 => Self::Away,
            1 => Self::Lurk,
            2 => Self::Warn,
            3 => Self::Strike,
            4 => Self::Spent,
            _ => return None,
        })
    }
}

/// Un des deux, `kind` disant lequel.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Beast {
    pub kind: Kind,
    pub phase: Phase,
    pub time: u32,
    pub at: Vec2,
    /// Hauteur au-dessus du sol, en mm ; l'Affût reste au fond.
    pub height: i32,
    /// Où il frappe.
    pub aim: Vec2,
    pub aim_height: i32,
    /// D'où il est parti.
    pub from: Vec2,
    pub from_height: i32,
}

/// Ce qu'un pas de chasseur change pour le joueur.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Deed {
    Warned,
    Struck,
    Bit,
    Missed,
}

/// Ce que la rive sait et que le chasseur n'a pas à deviner.
pub(super) struct Scene<'a> {
    /// Où l'Affût peut se coucher.
    pub pools: &'a [Vec2],
    /// Ces places sont sous le couvert, à sec : il y attend qui passe, pas qui boit.
    pub dry: bool,
    /// Places que l'Aplomb survole. Vide : il tourne autour de sa proie.
    pub haunts: &'a [Vec2],
    /// Portée de l'Affût à la place de [`SPRING`], eau basse.
    pub spring: Option<i32>,
    pub pressure: &'a Pressure,
    /// Le répit est fini et le nombre de menaces permet d'en ouvrir une.
    pub open: bool,
    /// Il est de la partie, entré et dans ses heures.
    pub called: bool,
    /// Au bout de quoi il se lasse, en pour cent. Rien : il ne se lasse pas.
    pub patience: Option<u32>,
    /// L'Aplomb ne corrige pas son piqué et se repose deux fois plus.
    pub gentle: bool,
    pub sheltered: bool,
    /// Déplacement du joueur par pas, lissé.
    pub pace: Vec2,
}

/// L'Affût : portée de la détente, vitesse, gueule.
const SPRING: i32 = 5_200;
const SPRING_SPEED: i32 = 10_000 / HZ;
const JAWS: i32 = 1_250;
/// Le point d'eau reste libre tant de temps après une détente.
const SULK: u32 = 70 * SECOND;
/// Loin de sa proie aussi longtemps, il change de berge.
const BORED: u32 = 12 * SECOND;
const SETTLE: i32 = 14_000;
/// Il se retire si sa proie, toute proche, ne vient pas à portée en tant de temps. L'Aplomb, de
/// même, quitte sa ronde. Avec la Donne seulement, à une patience de 100 %.
const STAKE: u32 = 60 * SECOND;

/// L'Aplomb : rayon et hauteur de sa ronde, hauteur d'où il pique, durée du piqué.
const ORBIT: i32 = 20_000;
const CRUISE_HEIGHT: i32 = 24_000;
const PERCH: i32 = 17_000;
pub const STOOP: u32 = 40;
/// Ce qu'il peut corriger pendant le piqué, par pas : à plat, puis en hauteur.
const STEER: i32 = 1_700 / HZ;
const STEER_HEIGHT: i32 = 1_500 / HZ;
const TALONS: i32 = 1_500;
const CLIMB: u32 = 5 * SECOND;
const SOAR: u32 = 55 * SECOND;
const CIRCLE_SPEED: i32 = 13_000 / HZ;

impl Beast {
    pub(super) fn new(kind: Kind) -> Self {
        Self {
            kind,
            ..Self::default()
        }
    }

    pub fn pressing(&self) -> bool {
        matches!(self.phase, Phase::Warn | Phase::Strike)
    }

    fn enter(&mut self, phase: Phase) {
        self.phase = phase;
        self.time = 0;
    }

    /// Le fait renoncer : la première mort offerte, le gîte.
    pub(super) fn dismiss(&mut self) {
        if self.phase != Phase::Away {
            self.leave(Vec2 { x: 1, y: 0 });
        }
    }

    /// L'Affût repart d'où il venait ; l'Aplomb file dans le sens de `way` en remontant.
    fn leave(&mut self, way: Vec2) {
        self.enter(Phase::Spent);
        if self.kind == Kind::Sky {
            (self.from, self.from_height) = (self.at, self.height);
            self.aim = add(self.at, way.with_length(90_000));
        }
    }

    pub(super) fn step(&mut self, s: &Senses, scene: &Scene, rng: &mut Rng) -> Option<Deed> {
        self.time += 1;
        match self.kind {
            Kind::Runner => None,
            Kind::Ambush => self.ambush(s, scene, rng),
            Kind::Sky => self.stoop(s, scene),
        }
    }

    fn ambush(&mut self, s: &Senses, scene: &Scene, rng: &mut Rng) -> Option<Deed> {
        let wet = s.at_water || s.depth > 0 || s.swimming;
        let there = if scene.dry { !s.swimming } else { wet };
        let reachable = there && !s.airborne && !s.flying && !scene.sheltered;
        match self.phase {
            Phase::Away if scene.dry => {
                if !(scene.open && scene.called) {
                    return None;
                }
                // Un des trois couverts les plus proches, hors de vue.
                let far = scene
                    .pools
                    .iter()
                    .filter(|p| !within(**p, s.player, SETTLE));
                let mut near: Vec<_> = far.map(|p| (p.dist_sq(s.player), p.x, p.y)).collect();
                near.sort_unstable();
                near.truncate(3);
                let (_, x, y) = *near.get(rng.below(near.len() as u32) as usize)?;
                (self.at, self.from) = (Vec2 { x, y }, Vec2 { x, y });
                self.enter(Phase::Lurk);
                None
            }
            Phase::Away => {
                let last = scene.pools.len().checked_sub(1).filter(|_| scene.open)?;
                let near = (0..=last).min_by_key(|i| scene.pools[*i].dist_sq(s.player))?;
                // Il s'installe près de la berge la plus proche, jamais sous les yeux du joueur.
                let pick = near as i32 + rng.range(-3, 3);
                let at = scene.pools[pick.clamp(0, last as i32) as usize];
                if scene.called && !within(at, s.player, SETTLE) {
                    (self.at, self.from) = (at, at);
                    self.enter(Phase::Lurk);
                }
                None
            }
            Phase::Lurk => {
                let ready = scene.open && scene.called && reachable;
                if ready && within(self.at, s.player, scene.spring.unwrap_or(SPRING)) {
                    // Il vise où l'on est maintenant : bouger pendant l'annonce suffit.
                    self.aim = s.player;
                    self.from = self.at;
                    self.enter(Phase::Warn);
                    return Some(Deed::Warned);
                }
                let patience = scene.patience.unwrap_or(100);
                if !within(self.at, s.player, 40_000) {
                    if self.time > BORED * patience / 100 {
                        self.enter(Phase::Away);
                    }
                } else if scene.patience.is_none() {
                    self.time = 0;
                } else if self.time > STAKE * patience / 100 {
                    self.leave(Vec2::default());
                }
                None
            }
            Phase::Warn => {
                if self.time < scene.pressure.warning {
                    return None;
                }
                self.enter(Phase::Strike);
                Some(Deed::Struck)
            }
            Phase::Strike => {
                let way = self.from.to(self.aim);
                let whole = (way.length() + 500).min(SPRING + 500);
                let gone = (self.time as i32 * SPRING_SPEED).min(whole);
                let step = way.with_length(gone);
                self.at = add(self.from, step);
                if !s.airborne && !scene.sheltered && within(self.at, s.player, JAWS) {
                    self.enter(Phase::Spent);
                    return Some(Deed::Bit);
                }
                if gone >= whole {
                    self.enter(Phase::Spent);
                    return Some(Deed::Missed);
                }
                None
            }
            Phase::Spent => {
                // Il se tire à reculons jusqu'à l'eau, puis boude.
                let back = self.at.to(self.from);
                let step = back.with_length((2_400 / HZ).min(back.length()));
                self.at = add(self.at, step);
                if self.time > SULK {
                    self.enter(Phase::Away);
                }
                None
            }
        }
    }

    fn stoop(&mut self, s: &Senses, scene: &Scene) -> Option<Deed> {
        let hidden = s.cover || scene.sheltered || s.under || s.swimming && s.depth > 1_500;
        let hunts = scene.called;
        // Il tient son terrain : loin de là, il ne vient pas.
        let haunts = scene.haunts.iter();
        let centre = haunts.min_by_key(|p| (p.dist_sq(s.player), p.x, p.y));
        let centre = *centre.unwrap_or(&s.player);
        match self.phase {
            Phase::Away => {
                if hunts && scene.open {
                    // Il arrive de loin et de haut : on a le temps de le voir tourner.
                    self.at = add(centre, Vec2 { x: 60_000, y: 0 });
                    self.height = s.altitude + CRUISE_HEIGHT + 10_000;
                    self.enter(Phase::Lurk);
                }
                None
            }
            Phase::Lurk => {
                self.circle(s, centre);
                let weary = (scene.patience).is_some_and(|p| self.time > STAKE * p / 100);
                if !hunts || weary {
                    self.dismiss();
                    return None;
                }
                let close = within(self.at, s.player, ORBIT * 3 / 2);
                if self.time > 8 * SECOND && scene.open && !hidden && close {
                    (self.from, self.from_height) = (self.at, self.height);
                    self.enter(Phase::Warn);
                    return Some(Deed::Warned);
                }
                None
            }
            Phase::Warn => {
                if hidden {
                    self.dismiss();
                    return Some(Deed::Missed);
                }
                // Il glisse à l'aplomb : son ombre se resserre sur sa proie.
                let whole = scene.pressure.warning + 12;
                let t = self.time.min(whole) as i32;
                let whole = whole as i32;
                let to = self.from.to(s.player);
                let ease = i64::from(t * (2 * whole - t));
                let part = |v: i32| (i64::from(v) * ease / i64::from(whole * whole)) as i32;
                self.at = add(
                    self.from,
                    Vec2 {
                        x: part(to.x),
                        y: part(to.y),
                    },
                );
                self.height = self.from_height + part(s.altitude + PERCH - self.from_height);
                if t < whole {
                    return None;
                }
                (self.from, self.from_height) = (self.at, self.height);
                let lead = STOOP as i32;
                self.aim = Vec2 {
                    x: s.player.x + scene.pace.x * lead,
                    y: s.player.y + scene.pace.y * lead,
                };
                self.aim_height = s.altitude;
                self.enter(Phase::Strike);
                Some(Deed::Struck)
            }
            Phase::Strike => {
                let left = STOOP.saturating_sub(self.time) as i32;
                let sure = Vec2 {
                    x: s.player.x + scene.pace.x * left,
                    y: s.player.y + scene.pace.y * left,
                };
                let drift = self.aim.to(sure);
                if !scene.gentle {
                    self.aim = add(self.aim, drift.with_length(STEER.min(drift.length())));
                    self.aim_height +=
                        (s.altitude - self.aim_height).clamp(-STEER_HEIGHT, STEER_HEIGHT);
                }
                let whole = i64::from(STOOP * STOOP);
                // Lent d'abord, puis de plus en plus vite.
                let fallen = i64::from(self.time.min(STOOP)).pow(2);
                let part = |a: i32, b: i32| a + (i64::from(b - a) * fallen / whole) as i32;
                self.at = Vec2 {
                    x: part(self.from.x, self.aim.x),
                    y: part(self.from.y, self.aim.y),
                };
                self.height = part(self.from_height, self.aim_height);
                if self.time < STOOP {
                    return None;
                }
                let level = (self.height - s.altitude).abs() < TALONS;
                let caught = !hidden && level && within(self.at, s.player, TALONS);
                self.leave(self.from.to(self.at));
                Some(if caught { Deed::Bit } else { Deed::Missed })
            }
            Phase::Spent => {
                // Il reprend de la hauteur droit devant lui, puis tourne de nouveau.
                let way = self.at.to(self.aim);
                self.at = add(self.at, way.with_length((9_000 / HZ).min(way.length())));
                let up = (CRUISE_HEIGHT + 6_000) / CLIMB as i32;
                self.height = (self.height + up).min(self.from_height + CRUISE_HEIGHT + 6_000);
                if self.time > SOAR * if scene.gentle { 2 } else { 1 } {
                    self.enter(if hunts { Phase::Lurk } else { Phase::Away });
                }
                None
            }
        }
    }

    /// Une ronde autour de sa proie ou de son terrain, à sa vitesse de vol.
    fn circle(&mut self, s: &Senses, centre: Vec2) {
        let out = centre.to(self.at);
        let ring = if out == Vec2::default() {
            Vec2 { x: ORBIT, y: 0 }
        } else {
            out.with_length(ORBIT)
        };
        // Un douzième de tour en avance sur la ronde : il y entre en spirale.
        let to = self.at.to(add(centre, ring.rotated(5_461)));
        self.at = add(self.at, to.with_length(CIRCLE_SPEED.min(to.length())));
        let gap = s.altitude + CRUISE_HEIGHT - self.height;
        self.height += gap.clamp(-120, 120);
    }

    /// Nombre de valeurs écrites dans une sauvegarde.
    pub(super) const SAVED: usize = 11;

    pub(super) fn save(&self) -> [i64; Self::SAVED] {
        [
            self.phase as i64,
            self.time.into(),
            self.at.x.into(),
            self.at.y.into(),
            self.height.into(),
            self.aim.x.into(),
            self.aim.y.into(),
            self.aim_height.into(),
            self.from.x.into(),
            self.from.y.into(),
            self.from_height.into(),
        ]
    }

    pub(super) fn load(kind: Kind, v: &[i64]) -> Option<Self> {
        let whole = |i: usize| i32::try_from(*v.get(i)?).ok();
        let place = |i: usize| {
            Some(Vec2 {
                x: whole(i)?,
                y: whole(i + 1)?,
            })
        };
        Some(Self {
            kind,
            phase: Phase::from_code(*v.first()?)?,
            time: u32::try_from(*v.get(1)?).ok()?,
            at: place(2)?,
            height: whole(4)?,
            aim: place(5)?,
            aim_height: whole(7)?,
            from: place(8)?,
            from_height: whole(10)?,
        })
    }
}

fn add(a: Vec2, b: Vec2) -> Vec2 {
    Vec2 {
        x: a.x + b.x,
        y: a.y + b.y,
    }
}
