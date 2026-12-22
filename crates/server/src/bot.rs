use core_sim::rules::{can_eat, too_small, CHASE_LIMIT, WINDED};
use core_sim::{Rng, Vec2};
use protocol::{Command, EntityKind, Event, View, WIRE_UNITS_PER_UM};
use transport::Transport;

use crate::Client;

const DECIDE_PERIOD: u32 = 4;
/// Distance de membrane à membrane à laquelle le robot fuit un prédateur.
const FEAR: i32 = 60 * WIRE_UNITS_PER_UM;
/// En dessous, il fuit à l'effort.
const PANIC: i32 = 25 * WIRE_UNITS_PER_UM;
/// Pas entre deux demandes de division ou d'ébauche : le temps que la réponse arrive.
const ASK_PERIOD: u32 = 32;
/// Une proie vaut un détour deux fois plus long qu'une particule.
const PREY_DETOUR: i64 = 4;
/// Les angles sont arrondis à ce pas : ne renvoyer une commande que si le cap change vraiment.
const WISH_STEP: i32 = 8;
/// Pas de poursuite sans gain net au bout desquels la proie est jugée hors d'atteinte (3 s).
const STALL_LIMIT: u32 = CHASE_LIMIT * 3 / 4;
/// Ce qu'il faut gagner sur la proie pour que ce soit un gain net.
const CLEAR_GAIN: i32 = 8 * WIRE_UNITS_PER_UM;
/// Pas avant de reprendre une cible abandonnée (8 s).
const GIVE_UP_DELAY: u32 = 240;

/// But retenu : coût, position, et pour une proie son identifiant et l'écart des membranes.
type Goal = (i64, Vec2, Option<(u32, i32)>);

/// La poursuite en cours.
struct Hunt {
    id: u32,
    /// Dernier pas où le robot l'a poursuivie.
    last: u32,
    /// Pas de poursuite cumulés, et depuis le dernier gain net.
    spent: u32,
    stalled: u32,
    best_gap: i32,
}

/// Souffle et renoncements du robot. La vue ne dit rien de son essoufflement : il le compte
/// lui-même, comme la règle (`CHASE_LIMIT`, puis `WINDED` sans chasser). Tout en pas de
/// simulation.
#[derive(Default)]
struct Chase {
    hunt: Option<Hunt>,
    winded_until: u32,
    /// Cibles abandonnées et pas à partir duquel les reprendre.
    dropped: Vec<(u32, u32)>,
}

impl Chase {
    fn allows(&self, tick: u32, id: u32) -> bool {
        tick >= self.winded_until
            && !self
                .dropped
                .iter()
                .any(|&(d, until)| d == id && tick < until)
    }

    /// Compte un pas de décision passé à poursuivre `id`. Vrai s'il faut renoncer.
    fn follow(&mut self, tick: u32, id: u32, gap: i32) -> bool {
        // Une autre proie, ou la même longtemps après : poursuite neuve.
        let same = self
            .hunt
            .take()
            .filter(|h| h.id == id && tick - h.last <= WINDED);
        let mut h = same.unwrap_or(Hunt {
            id,
            last: tick,
            spent: 0,
            stalled: 0,
            best_gap: gap,
        });
        // Une interruption (fuite, détour) ne compte pas comme de la poursuite.
        let step = (tick - h.last).min(DECIDE_PERIOD);
        h.last = tick;
        h.spent += step;
        h.stalled += step;
        if gap <= h.best_gap - CLEAR_GAIN {
            (h.best_gap, h.stalled) = (gap, 0);
        }
        let out_of_breath = h.spent >= CHASE_LIMIT;
        if !out_of_breath && h.stalled < STALL_LIMIT {
            self.hunt = Some(h);
            return false;
        }
        if out_of_breath {
            self.winded_until = tick + WINDED;
        }
        self.dropped.retain(|&(_, until)| tick < until);
        self.dropped.push((id, tick + GIVE_UP_DELAY));
        true
    }
}

/// Joueur scripté : fuit plus gros, sinon va vers ce qu'il peut manger de plus proche. Renonce à
/// une proie hors d'atteinte ou quand le souffle lui manque. Se divise dès qu'il le peut et garde
/// la première ébauche.
/// Ne décide qu'à partir des instantanés reçus.
pub struct Bot<T: Transport> {
    pub client: Client<T>,
    rng: Rng,
    clock: u32,
    wish: (i8, i8),
    pressing: bool,
    chase: Chase,
    /// La partie applique la fenêtre des bouches (spec 009) : ne pas viser trop petit.
    pub mouth_window: bool,
    pub meals: u32,
    pub deaths: u32,
}

impl<T: Transport> Bot<T> {
    pub fn new(transport: T, seed: u64) -> Self {
        Self {
            client: Client::new(transport),
            rng: Rng::new(seed),
            clock: 0,
            wish: (0, 0),
            pressing: false,
            chase: Chase::default(),
            mouth_window: false,
            meals: 0,
            deaths: 0,
        }
    }

    /// Un pas : recevoir, décider, envoyer.
    pub fn update(&mut self, on_view: impl FnMut(&View)) {
        self.client.receive(on_view);
        for event in self.client.take_events() {
            match event {
                Event::Ate { .. } => self.meals += 1,
                Event::Died { .. } => {
                    self.deaths += 1;
                    // Le corps suivant repart avec tout son souffle.
                    self.chase = Chase::default();
                }
                _ => {}
            }
        }
        self.clock += 1;
        if self.clock.is_multiple_of(DECIDE_PERIOD) {
            self.decide();
        }
        self.client.send();
    }

    fn takes(&self, eater: i32, prey: i32) -> bool {
        can_eat(eater, prey) && !(self.mouth_window && too_small(eater, prey))
    }

    fn decide(&mut self) {
        if self.clock.is_multiple_of(ASK_PERIOD) {
            let me = self.client.me();
            if me.drafts_open > 0 {
                self.client.command(Command::Choose { index: 0 });
            } else if me.drafts_ready > 0 {
                self.client.command(Command::Divide);
            }
        }
        let Some(view) = self.client.view() else {
            return;
        };
        let Some(me) = view.get(self.client.me().cell) else {
            return;
        };
        let here = Vec2 { x: me.x, y: me.y };
        let my_radius = i32::from(me.radius);
        let mut threat = None;
        let mut goal: Option<Goal> = None;
        for e in view.entities.iter().filter(|e| e.id != me.id) {
            let there = Vec2 { x: e.x, y: e.y };
            let radius = i32::from(e.radius);
            let dist_sq = here.dist_sq(there);
            if e.identity.kind == EntityKind::Cell && self.takes(radius, my_radius) {
                let gap = here.to(there).length() - radius - my_radius;
                if gap < FEAR && threat.is_none_or(|(g, _, _)| gap < g) {
                    threat = Some((gap, e.id, there));
                }
                continue;
            }
            let cost = match e.identity.kind {
                EntityKind::Food => dist_sq,
                EntityKind::Cell
                    if self.takes(my_radius, radius) && self.chase.allows(view.tick, e.id) =>
                {
                    dist_sq / PREY_DETOUR
                }
                EntityKind::Cell => continue,
            };
            if goal.is_none_or(|(c, ..)| cost < c) {
                let prey = (e.identity.kind == EntityKind::Cell)
                    .then(|| (e.id, here.to(there).length() - radius - my_radius));
                goal = Some((cost, there, prey));
            }
        }
        // Renoncer : tourner le dos à la proie ; la décision suivante vise autre chose.
        let given_up = match (threat, goal) {
            (None, Some((_, _, Some((id, gap))))) => self.chase.follow(view.tick, id, gap),
            _ => false,
        };
        let pressing = threat.is_some_and(|(gap, _, _)| gap < PANIC);
        if pressing != self.pressing {
            self.pressing = pressing;
            self.client.command(Command::Burst { active: pressing });
        }
        let direction = match (threat, goal) {
            (Some((_, _, from)), _) => from.to(here),
            (None, Some((_, at, _))) if given_up => at.to(here),
            (None, Some((_, at, _))) => here.to(at),
            (None, None) if self.rng.below(30) == 0 => Vec2 {
                x: self.rng.range(-127, 127),
                y: self.rng.range(-127, 127),
            },
            (None, None) => return,
        };
        let full = direction.with_length(127);
        let axis = |v: i32| (v / WISH_STEP * WISH_STEP) as i8;
        let wish = (axis(full.x), axis(full.y));
        if wish != self.wish {
            self.wish = wish;
            let (dx, dy) = wish;
            self.client.command(Command::Move { dx, dy });
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Joue des décisions jusqu'au renoncement ; `gap` suit le temps. Rend le pas atteint.
    fn chase_until_given_up(chase: &mut Chase, gap: impl Fn(u32) -> i32) -> u32 {
        (0..=CHASE_LIMIT + DECIDE_PERIOD)
            .step_by(DECIDE_PERIOD as usize)
            .find(|&tick| chase.follow(tick, 7, gap(tick)))
            .expect("never gave up")
    }

    #[test]
    fn a_faster_prey_is_dropped_and_not_taken_again_before_the_delay() {
        let mut chase = Chase::default();
        let at = chase_until_given_up(&mut chase, |tick| 500 + tick as i32);
        assert!((STALL_LIMIT..CHASE_LIMIT).contains(&at), "gave up at {at}");
        assert!(!chase.allows(at + GIVE_UP_DELAY - 1, 7));
        assert!(chase.allows(at + 1, 8), "only that prey is dropped");
        assert!(chase.allows(at + GIVE_UP_DELAY, 7));
    }

    #[test]
    fn a_long_chase_leaves_the_bot_winded_even_while_gaining() {
        let mut chase = Chase::default();
        let at = chase_until_given_up(&mut chase, |tick| 4_000 - 8 * tick as i32);
        assert_eq!(at, CHASE_LIMIT);
        assert!(!chase.allows(at + WINDED - 1, 8), "no hunting while winded");
        assert!(chase.allows(at + WINDED, 8));
    }
}
