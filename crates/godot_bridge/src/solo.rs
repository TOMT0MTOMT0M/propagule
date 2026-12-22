//! Partie locale : un serveur et ses clients dans le même processus, reliés par le canal
//! mémoire. L'affichage ne lit que ce que le client a reçu.

use core_sim::{Complements, PlayerId, SiteModifiers, World, WorldConfig, TICK_HZ};
use creature_core::cell::CellRecipe;
use protocol::{Command, Draft, Event};
use server::{Bot, Client, ClientState, Server, ServerConfig};
use transport::memory::{memory_link, MemoryClient, MemoryServer};

use crate::presenter::Presenter;

/// Pas joués au plus en un appel : après un gel, le jeu reprend au lieu de rattraper.
const MAX_STEPS: u32 = 10;
/// Pas accordés au client pour entrer en jeu ; il lui en faut une dizaine.
const JOIN_STEPS: u32 = 60;
/// Lignées rivales d'une partie normale, et au plus (douze joueurs en tout).
pub const RIVALS: u8 = 3;
pub const MAX_RIVALS: u8 = 11;
/// Événements gardés si l'affichage ne les lit pas ; les plus anciens sont oubliés.
const MAX_EVENTS: usize = 256;

pub struct Solo {
    server: Server<MemoryServer>,
    client: Client<MemoryClient>,
    /// Lignées rivales : des clients comme les autres, que de vrais joueurs pourront remplacer.
    rivals: Vec<Bot<MemoryClient>>,
    pub presenter: Presenter,
    /// Temps pas encore simulé, en pas.
    backlog: f64,
    wish: (i8, i8),
    sent: (i8, i8),
    pressing: bool,
    events: Vec<Event>,
    /// Ébauches proposées, tant qu'aucune n'est choisie.
    drafts: Vec<Draft>,
}

/// Ce qui distingue une partie d'une autre, en plus de la graine.
#[derive(Clone, Debug, Default)]
pub struct Opening {
    pub rivals: u8,
    /// Règles de la spec 009.
    pub complements: Complements,
    pub site: SiteModifiers,
    /// Forme et palier d'une lignée reprise.
    pub lineage: Option<(CellRecipe, u8)>,
}

impl Solo {
    pub fn start(seed: u64, rivals: u8) -> Self {
        Self::open(
            seed,
            Opening {
                rivals,
                ..Opening::default()
            },
        )
    }

    pub fn open(seed: u64, opening: Opening) -> Self {
        let (transport, connector) = memory_link();
        let rivals = opening.rivals;
        let mut config = WorldConfig {
            complements: opening.complements,
            site: opening.site,
            ..WorldConfig::default()
        };
        if let Some((recipe, tier)) = opening.lineage {
            config.player_recipe = recipe;
            config.player_tier = tier;
        }
        let window = config.complements.mouth_window;
        let world = World::new(seed, config);
        // Le joueur se connecte le premier.
        let client = Client::new(connector.connect());
        let rivals = (0..rivals.min(MAX_RIVALS)).map(|n| {
            let seed = seed.wrapping_add(n.into());
            let mut bot = Bot::new(connector.connect(), seed);
            bot.mouth_window = window;
            bot
        });
        let mut solo = Self {
            server: Server::new(world, transport, ServerConfig::default()),
            client,
            rivals: rivals.collect(),
            presenter: Presenter::default(),
            backlog: 0.0,
            wish: (0, 0),
            sent: (0, 0),
            pressing: false,
            events: Vec::new(),
            drafts: Vec::new(),
        };
        for _ in 0..JOIN_STEPS {
            solo.step();
            solo.presenter.advance(0.0, solo.client.me());
            if solo.presenter.player().cell.id != 0 {
                break;
            }
        }
        solo
    }

    /// Direction voulue, longueur ramenée à 1 au plus. Envoyée au prochain pas si elle change.
    pub fn set_wish(&mut self, x: f32, y: f32) {
        let length = x.hypot(y);
        let scale = if length.is_finite() {
            127.0 / length.max(1.0)
        } else {
            0.0
        };
        // La conversion sature et donne 0 pour NaN.
        let axis = |v: f32| (v * scale).round() as i8;
        self.wish = (axis(x), axis(y));
    }

    /// Effort tenu ou relâché. Un seul message par changement.
    pub fn set_burst(&mut self, active: bool) {
        if active != self.pressing && self.client.command(Command::Burst { active }).is_some() {
            self.pressing = active;
        }
    }

    pub fn divide(&mut self) {
        self.client.command(Command::Divide);
    }

    pub fn choose(&mut self, index: u8) {
        self.client.command(Command::Choose { index });
    }

    /// Événements reçus depuis le dernier appel.
    pub fn take_events(&mut self) -> Vec<Event> {
        std::mem::take(&mut self.events)
    }

    pub fn drafts(&self) -> &[Draft] {
        &self.drafts
    }

    /// Change le palier du joueur sur le serveur local, pour une capture.
    pub fn force_tier(&mut self, tier: u8) {
        if let ClientState::Connected(welcome) = self.client.state() {
            self.server.force_tier(welcome.player, tier);
        }
    }

    /// Le monde et le numéro du joueur, pour les lectures qui ne passent pas encore par le
    /// protocole (bilan, surcroît, tempéraments) : partie locale seulement.
    pub fn insight(&self) -> Option<(&World, PlayerId)> {
        match self.client.state() {
            ClientState::Connected(welcome) => Some((self.server.world(), welcome.player)),
            _ => None,
        }
    }

    pub fn advance(&mut self, delta: f64) {
        if !delta.is_finite() || delta <= 0.0 {
            return;
        }
        self.backlog += delta * f64::from(TICK_HZ);
        for _ in 0..MAX_STEPS {
            if self.backlog < 1.0 {
                break;
            }
            self.backlog -= 1.0;
            self.step();
        }
        self.backlog = self.backlog.min(1.0);
        self.presenter.advance(delta, self.client.me());
    }

    pub fn recipe(&self, species: u8) -> Option<&[u8]> {
        self.client.recipe(species)
    }

    /// Empreinte de l'état du serveur local. Pour les tests : ne sert jamais à l'affichage.
    pub fn state_hash(&self) -> u64 {
        self.server.world().state_hash()
    }

    fn step(&mut self) {
        if self.wish != self.sent {
            let (dx, dy) = self.wish;
            if self.client.command(Command::Move { dx, dy }).is_some() {
                self.sent = self.wish;
            }
        }
        self.client.send();
        for bot in &mut self.rivals {
            bot.update(|_| {});
        }
        self.server.tick();
        let presenter = &mut self.presenter;
        self.client.receive(|view| presenter.push(view));
        for event in self.client.take_events() {
            match &event {
                Event::Offered { drafts } => self.drafts.clone_from(drafts),
                Event::Drafted { .. } => self.drafts.clear(),
                _ => {}
            }
            self.events.push(event);
        }
        let excess = self.events.len().saturating_sub(MAX_EVENTS);
        self.events.drain(..excess);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const FRAME: f64 = 1.0 / 60.0;

    #[test]
    fn a_solo_game_starts_ready_moves_and_eats() {
        let mut solo = Solo::start(1, 0);
        let born = solo.presenter.player();
        assert!(born.cell.id > 0 && born.cell.radius > 0.0);
        assert!(born.energy > 0.4 && born.energy <= 1.0);
        assert!(solo.presenter.food().count() > 20);
        let mut fastest = 0f32;
        let mut last = born.cell.pos;
        for frame in 0..600u32 {
            // Vers le centre du monde, pour ne pas finir contre un bord.
            let to_center = born.cell.pos.map(|v| 1_024.0 - v);
            solo.set_wish(to_center[0], to_center[1]);
            solo.advance(FRAME);
            let now = solo.presenter.player();
            if now.cell.id == born.cell.id && frame > 0 {
                let step = (now.cell.pos[0] - last[0]).hypot(now.cell.pos[1] - last[1]);
                fastest = fastest.max(step * 60.0);
            }
            last = now.cell.pos;
            for cell in solo.presenter.cells() {
                assert!(solo.recipe(cell.species).is_some());
            }
        }
        // De l'ordre de 75 µm/s, sans saut d'une image à l'autre.
        assert!((50.0..130.0).contains(&fastest), "{fastest} um/s");
        assert_eq!(solo.client.invalid_messages(), 0);
    }

    #[test]
    fn events_burst_and_drafts_reach_the_display() {
        let mut solo = Solo::start(1, 0);
        let play = |solo: &mut Solo| (0..30).for_each(|_| solo.advance(FRAME));
        let born = |e: &Event| matches!(e, Event::Spawned { sister: false, .. });
        assert!(solo.take_events().iter().any(born));
        assert!(solo.take_events().is_empty());
        assert!(solo.presenter.me().shield > 0);
        assert!(solo.presenter.food().any(|(_, kind)| kind > 0));

        solo.set_wish(1.0, 0.0);
        solo.set_burst(true);
        play(&mut solo);
        assert!(solo.presenter.me().burst > 0);
        solo.set_burst(false);
        solo.force_tier(5);
        play(&mut solo);
        let me = solo.presenter.me();
        assert_eq!((me.burst, me.lineage_tier, me.drafts_ready), (0, 3, 3));
        assert_eq!(solo.presenter.player().cell.tier, 5);
        solo.divide();
        play(&mut solo);
        assert_eq!(solo.drafts().len(), 3);
        solo.choose(2);
        play(&mut solo);
        assert!(solo.drafts().is_empty() && solo.presenter.me().lineage_tier == 5);
        let events = solo.take_events();
        let drafted = |e: &Event| matches!(e, Event::Drafted { .. });
        assert!(events.iter().any(drafted));
    }

    #[test]
    fn a_lineage_resumes_and_finishes_the_phase() {
        let recipe = creature_core::cell::random_cell(3);
        let mut solo = Solo::open(
            4,
            Opening {
                complements: Complements::ALL,
                site: SiteModifiers::for_site(2),
                lineage: Some((recipe.clone(), 5)),
                ..Opening::default()
            },
        );
        assert_eq!(solo.presenter.player().cell.tier, 5);
        solo.force_tier(6);
        (0..30).for_each(|_| solo.advance(FRAME));
        solo.divide();
        (0..30).for_each(|_| solo.advance(FRAME));
        let (world, me) = solo.insight().unwrap();
        assert!(world.phase_complete(me));
        assert_eq!(world.report(me).unwrap().divisions, 1);
        assert_eq!(world.species()[0].recipe, recipe);
    }

    #[test]
    fn rivals_share_the_world_and_runs_are_repeatable() {
        let play = |rivals| {
            let mut solo = Solo::start(9, rivals);
            for frame in 0..900 {
                solo.set_wish((frame as f32 / 100.0).cos(), 0.5);
                solo.advance(FRAME);
            }
            assert_eq!(solo.server.players().count(), 1 + usize::from(rivals));
            assert!(solo.rivals.iter().all(|b| b.meals > 0));
            solo.state_hash()
        };
        assert_eq!(play(RIVALS), play(RIVALS));
        assert_ne!(play(RIVALS), play(0));
    }

    #[test]
    fn hostile_input_and_long_freezes_are_harmless() {
        let mut solo = Solo::start(2, 0);
        for (x, y) in [
            (f32::NAN, 1.0),
            (f32::INFINITY, 0.0),
            (0.0, f32::NEG_INFINITY),
            (f32::MAX, f32::MAX),
        ] {
            solo.set_wish(x, y);
            let (dx, dy) = solo.wish;
            assert!(f32::from(dx).hypot(dy.into()) <= 128.0);
        }
        solo.set_wish(30.0, -40.0);
        assert_eq!(solo.wish, (76, -102));
        let before = solo.server.world().tick();
        for delta in [f64::NAN, -1.0, 0.0] {
            solo.advance(delta);
        }
        assert_eq!(solo.server.world().tick(), before);
        solo.advance(3_600.0);
        assert_eq!(solo.server.world().tick(), before + MAX_STEPS);
    }
}
