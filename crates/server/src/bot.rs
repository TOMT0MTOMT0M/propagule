use core_sim::rules::{can_eat, too_small};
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

/// Joueur scripté : fuit plus gros, sinon va vers ce qu'il peut manger de plus proche. Se divise
/// dès qu'il le peut et garde la première ébauche.
/// Ne décide qu'à partir des instantanés reçus.
pub struct Bot<T: Transport> {
    pub client: Client<T>,
    rng: Rng,
    clock: u32,
    wish: (i8, i8),
    pressing: bool,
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
                Event::Died { .. } => self.deaths += 1,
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
        let (mut threat, mut goal) = (None, None);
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
                EntityKind::Cell if self.takes(my_radius, radius) => dist_sq / PREY_DETOUR,
                EntityKind::Cell => continue,
            };
            if goal.is_none_or(|(c, _, _)| cost < c) {
                goal = Some((cost, e.id, there));
            }
        }
        let pressing = threat.is_some_and(|(gap, _, _)| gap < PANIC);
        if pressing != self.pressing {
            self.pressing = pressing;
            self.client.command(Command::Burst { active: pressing });
        }
        let direction = match (threat, goal) {
            (Some((_, _, from)), _) => from.to(here),
            (None, Some((_, _, at))) => here.to(at),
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
