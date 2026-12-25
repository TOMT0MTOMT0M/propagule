//! Partie locale : un serveur et ses clients dans le même processus, reliés par le canal
//! mémoire. L'affichage ne lit que ce que le client a reçu.

use core_sim::pond::{Pond, FIXED_MATTERS};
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
    /// La mare tirée ; `None` pour la mare fixe.
    pond: Option<Pond>,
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
    /// Corps de naissance de cette lignée, repère du tirage : la mare d'une partie reprise reste
    /// la même, quoi que la lignée soit devenue. `None` : le corps de `lineage`.
    pub born: Option<CellRecipe>,
    /// La mare fixe de `WorldConfig::default`, pour les preuves. Sinon, elle est tirée.
    pub fixed_pond: bool,
}

impl Opening {
    /// Le monde de cette partie, et sa mare si elle est tirée (spec 021).
    fn world(self, seed: u64) -> (WorldConfig, Option<Pond>) {
        let mut config = WorldConfig {
            complements: self.complements,
            site: self.site,
            ..WorldConfig::default()
        };
        if let Some((recipe, tier)) = self.lineage {
            config.player_recipe = recipe;
            config.player_tier = tier;
        }
        let rivals = self.rivals.min(MAX_RIVALS);
        let born = self.born.as_ref().unwrap_or(&config.player_recipe);
        let pond = (!self.fixed_pond).then(|| Pond::draw(seed, self.site, born, rivals));
        if let Some(pond) = &pond {
            pond.furnish(&mut config);
        }
        (config, pond)
    }
}

/// Ce que l'affichage doit savoir de la mare (spec 021, « Ce que le pont donne »).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PondLook {
    /// `core_sim::pond::POND_VERSION`, ou 0 pour la mare fixe.
    pub version: u32,
    pub species: Vec<WildLook>,
    /// Vide pour la mare fixe : ses rivales n'ont ni nom ni teinte à elles.
    pub rivals: Vec<RivalLook>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WildLook {
    /// Numéro d'espèce des cellules reçues.
    pub species: u8,
    pub matter: u8,
    pub shade: u16,
    pub tier: u8,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RivalLook {
    /// Joueur qui la mène.
    pub owner: u8,
    pub name: String,
    pub hue: u16,
    pub depth: u16,
}

impl Solo {
    pub fn start(seed: u64, rivals: u8) -> Self {
        Self::open(
            seed,
            Opening {
                rivals,
                fixed_pond: true,
                ..Opening::default()
            },
        )
    }

    pub fn open(seed: u64, opening: Opening) -> Self {
        let (transport, connector) = memory_link();
        let rivals = opening.rivals;
        let (config, pond) = opening.world(seed);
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
            pond,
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

    pub fn pond(&self) -> PondLook {
        let Some(pond) = &self.pond else {
            let wild = WorldConfig::default().wild;
            let species = (1..).zip(wild.iter().zip(FIXED_MATTERS));
            let species = species.map(|(species, (wild, matter))| WildLook {
                species,
                matter,
                shade: 500,
                tier: wild.tier,
            });
            return PondLook {
                version: 0,
                species: species.collect(),
                rivals: Vec::new(),
            };
        };
        let species = (1..).zip(&pond.species).map(|(species, s)| WildLook {
            species,
            matter: s.matter,
            shade: s.shade,
            tier: s.tier,
        });
        let world = self.server.world();
        let rivals = self.server.players().filter_map(|(owner, _)| {
            let rival = &pond.rivals[usize::from(world.player(owner)?.rival?)];
            Some(RivalLook {
                owner,
                name: rival.name.clone(),
                hue: rival.hue,
                depth: rival.depth,
            })
        });
        let mut rivals: Vec<_> = rivals.collect();
        rivals.sort_by_key(|r| r.owner);
        PondLook {
            version: pond.version,
            species: species.collect(),
            rivals,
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

    /// Une partie du jeu : compléments allumés, mare tirée ou fixe.
    fn game(rivals: u8, site: u8, fixed_pond: bool) -> Opening {
        Opening {
            rivals,
            complements: Complements::ALL,
            site: SiteModifiers::for_site(site),
            fixed_pond,
            ..Opening::default()
        }
    }

    /// Les numéros de `pond()` sont ceux des cellules reçues, dès l'ouverture, avec trois ou
    /// onze rivales, et chaque numéro porte le corps tiré.
    #[test]
    fn the_pond_is_told_with_the_numbers_of_the_cells() {
        for (seed, rivals) in [(5, 3), (6, 11)] {
            let mut solo = Solo::open(seed, game(rivals, 1, false));
            let look = solo.pond();
            let drawn = solo.pond.clone().unwrap();
            assert_eq!(look.version, core_sim::pond::POND_VERSION);
            assert_eq!(look.species.len(), drawn.species.len());
            let owners: Vec<u8> = look.rivals.iter().map(|r| r.owner).collect();
            assert_eq!(owners, (2..rivals + 2).collect::<Vec<_>>());

            // Au dernier palier, on voit une bonne part de la mare.
            solo.force_tier(7);
            let (mut wild, mut led) = (0, 0);
            for _ in 0..300 {
                solo.advance(FRAME);
                for cell in solo.presenter.cells() {
                    let body = solo.recipe(cell.species).unwrap();
                    let body = creature_core::cell::decode(body).unwrap();
                    if let Some(r) = look.rivals.iter().position(|r| r.owner == cell.owner) {
                        // Nommées dans l'ordre où elles entrent.
                        assert_eq!(look.rivals[r].name, drawn.rivals[r].name);
                        assert_eq!(body, drawn.rivals[r].recipe);
                        led += 1;
                    } else if cell.owner == 0 {
                        let s = look.species.iter().position(|s| s.species == cell.species);
                        let (told, drawn) = (&look.species[s.unwrap()], &drawn.species[s.unwrap()]);
                        assert_eq!(body, drawn.recipe);
                        assert_eq!((told.matter, told.tier), (drawn.matter, drawn.tier));
                        assert!((told.tier..=told.tier + 1).contains(&cell.tier) || cell.tier < 3);
                        wild += 1;
                    }
                }
            }
            println!("seed {seed}: {wild} wild cells seen, {led} rivals");
            assert!(wild > 0 && led > 0);
            assert_eq!(solo.pond(), look);
        }
        let same = |fixed| Solo::open(5, game(3, 1, fixed)).state_hash();
        assert_eq!(same(false), same(false));
        assert_ne!(same(false), same(true));
    }

    /// Reprendre une partie avec une lignée qui a changé de corps rend la mare de sa naissance.
    #[test]
    fn a_resumed_game_keeps_its_pond() {
        let usual = WorldConfig::default();
        let (born, grown) = (usual.player_recipe, usual.wild[1].recipe.clone());
        let resumed = |born| Opening {
            lineage: Some((grown.clone(), 4)),
            born,
            ..game(3, 1, false)
        };
        let first = game(3, 1, false).world(5).1.unwrap().fingerprint();
        let drawn = |opening: Opening| opening.world(5).1.unwrap().fingerprint();
        assert_eq!(drawn(resumed(Some(born))), first);
        assert_ne!(drawn(resumed(None)), first);
    }

    #[test]
    fn the_fixed_pond_is_only_given_on_demand() {
        assert!(!Opening::default().fixed_pond);
        let fixed = Solo::open(5, game(3, 1, true));
        let usual = WorldConfig::default().wild;
        for (number, wild) in (1..).zip(&usual) {
            assert_eq!(fixed.server.world().species()[number].recipe, wild.recipe);
        }
        let look = fixed.pond();
        assert_eq!((look.version, look.rivals.len()), (0, 0));
        let look = look.species.iter().map(|s| (s.species, s.matter, s.tier));
        assert_eq!(
            look.collect::<Vec<_>>(),
            [(1, 3, 1), (2, 1, 5), (3, 2, 3), (4, 4, 7)]
        );
    }

    /// Fils de la mesure d'équilibre : d'autres compilent sur la même machine.
    const THREADS: usize = 6;
    /// Au-delà, la phase est dite inachevée.
    const CAP_MINUTES: u32 = 20;

    /// Ce qu'une partie de robots a donné.
    #[derive(Clone, Debug, Default)]
    struct Tally {
        /// Grains et proies du joueur, morts, divisions, pas joués.
        meals: u32,
        prey: u32,
        deaths: u32,
        by_rival: u32,
        divisions: u32,
        ticks: u32,
        complete: bool,
        /// Repas et morts des rivales.
        rival_meals: u32,
        rival_deaths: u32,
        /// Par palier du joueur, de 3 à 6, et par rôle (proie, menace, concurrente) : la plus
        /// longue absence, en secondes.
        absent: [[u32; 3]; 4],
        /// Effectif moyen des concurrentes par palier.
        peers: [u32; 4],
    }

    /// Le joueur est un robot, comme ses rivales ; la partie va jusqu'au bout de la phase.
    fn bots_play(seed: u64, opening: Opening) -> Tally {
        use core_sim::rules::{size_refusal, tier_radius};
        let rivals = opening.rivals;
        let (config, _) = opening.world(seed);
        // Les formes des lignées viennent après les espèces sauvages.
        let wild_species = config.wild.len();
        let (transport, connector) = memory_link();
        let mut bots: Vec<_> = (0..=rivals)
            .map(|n| {
                let mut bot = Bot::new(connector.connect(), seed + 1_000 * u64::from(n));
                bot.mouth_window = true;
                bot
            })
            .collect();
        let world = World::new(seed, config);
        let mut server = Server::new(world, transport, ServerConfig::default());
        let mut tally = Tally::default();
        let (mut running, mut samples) = ([[0u32; 3]; 4], 0);
        for tick in 1..=CAP_MINUTES * 60 * TICK_HZ {
            bots.iter_mut().for_each(|b| b.update(|_| {}));
            server.tick();
            tally.ticks = tick;
            if !tick.is_multiple_of(TICK_HZ) {
                continue;
            }
            samples += 1;
            let world = server.world();
            let wild = |c: &&core_sim::Cell| c.owner.is_none() && c.sister_of.is_none();
            let mut heads = [0u32; 8];
            for c in world.cells().iter().filter(wild) {
                heads[usize::from(c.tier)] += 1;
            }
            let takes = |a: u8, b: u8| size_refusal(true, tier_radius(a), tier_radius(b)).is_none();
            for (at, me) in (3..=6u8).enumerate() {
                let count = |fits: &dyn Fn(u8) -> bool| -> u32 {
                    (0..=7u8)
                        .filter(|t| fits(*t))
                        .map(|t| heads[usize::from(t)])
                        .sum()
                };
                let roles = [
                    count(&|t| takes(me, t)),
                    count(&|t| takes(t, me)),
                    count(&|t| t == me),
                ];
                tally.peers[at] += roles[2];
                for (role, present) in roles.into_iter().enumerate() {
                    let gap = &mut running[at][role];
                    *gap = if present > 0 { 0 } else { *gap + 1 };
                    let worst = &mut tally.absent[at][role];
                    *worst = (*worst).max(*gap);
                }
            }
            if world.phase_complete(1) {
                tally.complete = true;
                break;
            }
        }
        tally.peers.iter_mut().for_each(|p| *p /= samples.max(1));
        let world = server.world();
        let report = world.report(1).unwrap();
        tally.meals = report.eaten_food.iter().sum();
        tally.prey = report.eaten_prey;
        tally.deaths = report.deaths.len() as u32;
        let by_line = report
            .deaths
            .iter()
            .filter(|d| usize::from(d.by) > wild_species);
        tally.by_rival = by_line.count() as u32;
        tally.divisions = report.divisions;
        for bot in &bots[1..] {
            tally.rival_meals += bot.meals;
            tally.rival_deaths += bot.deaths;
        }
        tally
    }

    /// Mesure d'équilibre (spec 021) : la même partie, mare fixe puis mare tirée.
    /// `cargo test --release -p godot_bridge -- --ignored --nocapture balance`
    #[test]
    #[ignore = "a measure, one minute in release"]
    fn balance_of_drawn_ponds_against_the_fixed_one() {
        use std::sync::atomic::{AtomicUsize, Ordering};
        let sites = [1u8, 2, 5, 7];
        let games: Vec<(u8, u64, bool)> = sites
            .iter()
            .flat_map(|&site| (1..=20).flat_map(move |s| [(site, s, true), (site, s, false)]))
            .collect();
        let next = AtomicUsize::new(0);
        let mut played: Vec<(usize, Tally)> = std::thread::scope(|scope| {
            let worker = || {
                let mut done = Vec::new();
                while let Some(&(site, seed, fixed)) =
                    games.get(next.fetch_add(1, Ordering::Relaxed))
                {
                    let at = games
                        .iter()
                        .position(|g| *g == (site, seed, fixed))
                        .unwrap();
                    done.push((at, bots_play(seed, game(RIVALS, site, fixed))));
                }
                done
            };
            let workers: Vec<_> = (0..THREADS).map(|_| scope.spawn(worker)).collect();
            let done = workers.into_iter().flat_map(|w| w.join().unwrap());
            done.collect()
        });
        played.sort_by_key(|p| p.0);
        println!("site seed pond | min done meals prey deaths(rival) div | rivals meals/min deaths | absent 3 4 5 6 | peers");
        for ((site, seed, fixed), (_, t)) in games.iter().zip(&played) {
            println!(
                "{site} {seed:2} {} | {:4.1} {} {:4} {:3} {:2}({}) {} | {:5.1} {:2} | {:?} | {:?}",
                if *fixed { "fixed" } else { "drawn" },
                f64::from(t.ticks) / 1_800.0,
                u8::from(t.complete),
                t.meals,
                t.prey,
                t.deaths,
                t.by_rival,
                t.divisions,
                f64::from(t.rival_meals) * 600.0 / f64::from(t.ticks),
                t.rival_deaths,
                t.absent,
                t.peers,
            );
        }
    }
}
