use core_sim::{Rng, Vec2, EAT_RANGE};
use protocol::{Command, EntityKind, Event, View};
use transport::Transport;

use crate::Client;

const DECIDE_PERIOD: u32 = 4;
/// Pas entre deux tentatives de repas : couvre un aller-retour à 150 ms par sens.
const EAT_PERIOD: u32 = 15;
/// En deçà de cette distance le robot ralentit : il voit et agit en retard.
const SLOW_DISTANCE: i64 = 1500;

/// Joueur scripté : va vers la nourriture visible la plus proche et la mange.
/// Ne décide qu'à partir des instantanés reçus.
pub struct Bot<T: Transport> {
    pub client: Client<T>,
    rng: Rng,
    clock: u32,
    next_eat: u32,
    heading: (i8, i8),
    pub meals: u32,
    pub deaths: u32,
}

impl<T: Transport> Bot<T> {
    pub fn new(transport: T, seed: u64) -> Self {
        Self {
            client: Client::new(transport),
            rng: Rng::new(seed),
            clock: 0,
            next_eat: 0,
            heading: (0, 0),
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
                Event::Died => self.deaths += 1,
                // Le serveur a remis l'intention à zéro avec la créature.
                Event::Spawned { .. } => self.heading = (0, 0),
                _ => {}
            }
        }
        self.clock += 1;
        if self.clock.is_multiple_of(DECIDE_PERIOD) {
            self.decide();
        }
        self.client.send();
    }

    fn decide(&mut self) {
        let Some(view) = self.client.view() else {
            return;
        };
        let Some(me) = view.get(self.client.me().creature) else {
            return;
        };
        let me = Vec2 { x: me.x, y: me.y };
        let food = view
            .entities
            .iter()
            .filter(|e| e.kind == EntityKind::Food)
            .map(|e| (me.dist_sq(Vec2 { x: e.x, y: e.y }), e.id, e.x, e.y))
            .min();

        let heading = match food {
            Some((dist_sq, id, x, y)) => {
                let dist = dist_sq.isqrt();
                if dist < i64::from(EAT_RANGE) * 3 / 4 && self.clock >= self.next_eat {
                    self.next_eat = self.clock + EAT_PERIOD;
                    self.client.command(Command::Eat { food: id });
                }
                // Cap arrondi par 8 : ne renvoyer une commande que s'il change.
                let axis = |d: i32| (i64::from(d) * 15 / dist.max(SLOW_DISTANCE) * 8) as i8;
                (axis(x - me.x), axis(y - me.y))
            }
            None if self.rng.below(30) == 0 => {
                let mut axis = || self.rng.range(-15, 15) as i8 * 8;
                (axis(), axis())
            }
            None => self.heading,
        };
        if heading != self.heading {
            self.heading = heading;
            let (dx, dy) = heading;
            self.client.command(Command::Move { dx, dy });
        }
    }
}
