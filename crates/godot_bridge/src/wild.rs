//! La vie dans le monde ouvert pour Godot : `core_sim::wild` à pas fixe, avec ce qui pousse et l'eau
//! de la carte. Godot dit où est le corps, lit l'état et l'affiche ; aucune règle de son côté. L'état
//! a les clés de celui de la rive (`shore.rs`) : le même affichage le lit. Page :
//! `docs/systemes/vivre-dans-le-monde.md`.

use std::cell::Cell;
use std::collections::btree_map::Entry;
use std::collections::{BTreeMap, BTreeSet};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::{channel, Receiver, Sender, TryRecvError};
use std::sync::Arc;
use std::thread::JoinHandle;

use core_sim::country::Country;
use core_sim::herds::apart;
use core_sim::planet::height::Ground;
use core_sim::planet::lakes::Lakes;
use core_sim::planet::sky::{Birth, Moment};
use core_sim::planet::{fresh_level_mm, WorldMap, WIDTH_MM};
use core_sim::shore::Target;
use core_sim::vitals::{Body, FLESH, FULL};
use core_sim::wild::forage::{self, Plant};
use core_sim::wild::water::{basin_within, Seek, Springs, FILM_MM};
use core_sim::wild::{self, Blow, Meal, Outlook, Senses, Water, Wild, WildConfig, WildEvent};
use core_sim::{Vec2, TICK_HZ};
use godot::prelude::*;

use crate::country::{clock_at, hour_of, CountrySim, Land};
use crate::creature::senses_in;
use crate::deal::temper_of;
use crate::herds::HerdSim;
use crate::one_world::slot;
use crate::weather::{self, later};
use crate::world_ground::WorldGround;

/// Pas joués au plus en un appel : après un gel, le jeu reprend au lieu de rattraper.
const MAX_STEPS: u32 = 10;
/// Une plante à portée de bouche est à moins de tant (mm).
const NEAR_MM: i32 = 8_000;
/// Décalage d'essai le plus grand de l'heure du ciel, en secondes : trente ans.
const LEAD_S: i64 = 1_000_000_000;

/// L'heure du pays, celle que lit le ciel.
fn moment(country: &Country) -> Moment {
    Moment::of(country.clock().day(), country.clock().time())
}

/// La vie d'une partie, l'eau de sa carte et les plantes déjà semées.
struct Life {
    wild: Wild,
    springs: Springs,
    /// La dernière eau lue, avec la place et la portée de bouche : dans un monde, elle ne dépend de rien
    /// d'autre.
    sip: Cell<Option<(Vec2, i32, Option<Water>)>>,
    squares: BTreeMap<u32, Vec<Plant>>,
    /// Où et quand la lignée est née : la trêve du premier matin (spec 028, règle 6).
    births: [Birth; 1],
    /// Une carcasse à portée de gueule, ou déjà tenue, et sa distance (mm) : `HerdSim::flesh_at_hand`.
    carcass: Option<i32>,
    /// Ce que le corps sentait au dernier appel : `may_bite` et `provoke` le lisent entre deux.
    last: Option<Senses>,
}

/// Ce qu'un coup change : blessé, et le répit de qui vient d'être relevé d'une mort.
type Hurt = (bool, u32);

impl Life {
    fn new(wild: Wild, springs: Springs, home: Vec2, country: &Country) -> Self {
        // Le matin où cette vie est née, au calendrier du pays.
        let lived = wild.day() - 1;
        let first = country.clock().day().saturating_sub(lived).max(1);
        Self {
            wild,
            springs,
            sip: Cell::new(None),
            squares: BTreeMap::new(),
            births: [Birth {
                at: on_map(home),
                moment: Moment::of(first, 0),
            }],
            carcass: None,
            last: None,
        }
    }

    /// Ce que la bouche et le corps trouvent là, d'après la carte. Un carré que Godot n'a pas encore
    /// reçu (`plants`) n'offre rien : on ne mange que ce qui est dessiné.
    fn look_around(&self, ground: &Ground<WorldMap>, country: &Country, s: &mut Senses) {
        self.find_meal(country, s);
        let reach = self.wild.vitals().body().mouth_reach();
        // Dix-sept points du sol au moins : un corps immobile ne les relit pas.
        let kept = (self.sip.get()).filter(|(at, far, _)| (*at, *far) == (s.player, reach));
        s.water = match kept {
            Some((.., water)) => water,
            None => self.springs.at_hand(ground, s.player, reach),
        };
        self.sip.set(Some((s.player, reach, s.water)));
        // Air du lieu, en dixièmes de degré ; la rigueur du froid s'en tire comme sur la rive.
        s.warmth = ground.map().climate_at(on_map(s.player)).temperature * 8 - 200;
        s.cold = (100 + (120 - s.warmth) / 4).clamp(70, 150);
    }

    /// Une bouchée a pu vider la plante ; l'eau et l'air ne dépendent que de la place, de la carte et de la
    /// bouche de ce corps : ni l'heure ni le pas n'y changent rien.
    fn step(&mut self, land: &mut Land, s: &mut Senses) {
        land.tick(&mut self.wild, s);
        s.fall = 0;
        self.find_meal(&land.country, s);
    }

    /// Le repas à portée : tout ce qu'un pas de règle peut changer autour d'un corps qui n'a pas bougé.
    fn find_meal(&self, country: &Country, s: &mut Senses) {
        let near = forage::squares_around(s.player, NEAR_MM);
        let plants = || {
            let near = near.iter().filter_map(|square| self.squares.get(square));
            near.flatten()
        };
        s.meal = forage::at_hand(plants(), &self.wild, country, s.player);
        // Spec 026, règle 33 : ce que ce corps digère d'abord, puis le plus proche. Une carcasse n'est
        // proposée qu'à qui la digère.
        let Some(flesh) = self.carcass else {
            return;
        };
        let body = self.wild.vitals().body();
        let chosen = s.meal.filter(|meal| body.digests(meal.kind));
        let plant = chosen.and_then(|meal| plants().find(|plant| Some(plant.id) == meal.plant));
        if plant.is_none_or(|plant| apart(s.player, plant.at).length() >= flesh) {
            s.meal = Some(CARCASS);
        }
    }

    fn hurt(&self) -> Hurt {
        (self.wild.vitals().wounded(), self.wild.respite())
    }

    /// L'action proposée est bien cette carcasse, et rien d'autre ne nourrirait en même temps.
    fn eats_flesh(&self, s: &Senses, country: &Country) -> bool {
        s.meal.is_some_and(|meal| meal.kind == FLESH) && self.wild.target(s, country) == Target::Eat
    }

    /// Sa prise ne tient plus : en l'air ou sous l'eau, couché, mort, un autre repas en bouche, ou un coup
    /// reçu depuis `before`.
    fn must_let_go(&self, s: &Senses, country: &Country, before: Hurt) -> bool {
        let (wounded, respite) = self.hurt();
        let struck = wounded && !before.0 || respite > before.1;
        let away = s.airborne || s.flying || s.under || self.wild.resting();
        struck || away || self.wild.death().is_some() || !self.eats_flesh(s, country)
    }

    /// Il va mordre : son répit finit, et voici ce que les bêtes doivent en savoir (abri, blessure). Rien, et
    /// le répit reste, si sa gueule n'est pas prête ou s'il ne peut pas mordre d'ici.
    fn provoke(&mut self, country: &Country, ready: bool) -> Option<[bool; 2]> {
        let s = self.last.filter(|_| ready)?;
        if !self.wild.provoke(&s) {
            return None;
        }
        let prey = self.wild.prey(&s, country, 0);
        Some([prey.sheltered, prey.wounded || self.wild.limping()])
    }
}

/// Une carcasse, dans [`Senses::meal`] : elle ne nourrit que par ses prises (`Wild::feed_flesh`).
const CARCASS: Meal = Meal {
    kind: FLESH,
    food: 0,
    water: 0,
    plant: None,
};

/// Une place où l'on boit, et sa distance (mm).
type Spring = (i32, Vec2);

/// Où en est la dernière recherche d'eau.
#[derive(Debug, PartialEq)]
enum Answer {
    /// Elle court encore.
    Soon,
    /// Le fil est mort : elle ne répondra pas, il faut la relancer.
    Never,
    Here(Option<Spring>),
}

enum Task {
    /// Numéro de la liste, et carré à semer.
    Sow(u64, u32),
    /// Ce que l'on cherche, numéro de la recherche, et où elle en est.
    Seek(Quest, u64, Seek),
}

/// Deux recherches peuvent courir à la fois : de quoi boire, et où reprendre pied.
#[derive(Clone, Copy)]
enum Quest {
    Water,
    Shore,
}

/// Le fil qui sème les carrés demandés, dans l'ordre, et cherche l'eau et la berge, un bout à la fois, entre
/// deux demandes. Le fil principal ne l'attend qu'à la libération : le carré ou le bout en cours.
struct Sower {
    seed: u64,
    /// `None` : la file est fermée.
    ask: Option<Sender<Task>>,
    sown: Receiver<(u64, u32, Vec<Plant>)>,
    /// Les réponses des recherches d'eau, et le numéro de la dernière : une neuve la remplace.
    springs: [Receiver<(u64, Option<Spring>)>; 2],
    quests: [Arc<AtomicU64>; 2],
    /// Numéro de la dernière liste : tout ce qui vient d'une liste d'avant se jette.
    turn: Arc<AtomicU64>,
    hand: Option<JoinHandle<()>>,
    /// Carrés de la dernière liste pas encore pris, et ceux que le fil a rendus.
    asked: BTreeSet<u32>,
    ready: BTreeMap<u32, Vec<Plant>>,
}

impl Sower {
    /// Le monde de `seed` doit être calculé et tenu par quelqu'un.
    fn new(seed: u64) -> Self {
        let world = slot(seed);
        let (ask, asked) = channel::<Task>();
        let (made, sown) = channel();
        let ((told, spring), (landed, shore)) = (channel(), channel());
        let tellers = [told, landed];
        let turn = Arc::new(AtomicU64::new(0));
        let quests = [(); 2].map(|()| Arc::new(AtomicU64::new(0)));
        let (last, latest) = (Arc::clone(&turn), quests.clone());
        let work = move || {
            let Some(ground) = world.get() else {
                return;
            };
            let lakes = Lakes::shared(ground.map());
            let waters = Springs::read(ground.map());
            let mut searches: [Option<(u64, Seek)>; 2] = [None, None];
            loop {
                // Une demande d'abord ; sinon un bout d'une recherche en cours, la berge avant l'eau.
                let search = searches.iter().rposition(Option::is_some);
                let task = match search {
                    None => asked.recv().map_err(|_| TryRecvError::Disconnected),
                    Some(_) => asked.try_recv(),
                };
                let sent = match task {
                    Ok(Task::Sow(turn, _)) if turn != last.load(Ordering::Relaxed) => continue,
                    Ok(Task::Sow(turn, square)) => {
                        let plants = forage::sow(ground, &lakes, square);
                        made.send((turn, square, plants)).is_ok()
                    }
                    Ok(Task::Seek(quest, number, seek)) => {
                        searches[quest as usize] = Some((number, seek));
                        continue;
                    }
                    Err(TryRecvError::Disconnected) => return,
                    Err(TryRecvError::Empty) => {
                        let Some((quest, (number, mut seek))) =
                            search.and_then(|quest| Some((quest, searches[quest].take()?)))
                        else {
                            continue;
                        };
                        if number != latest[quest].load(Ordering::Relaxed) {
                            continue;
                        }
                        match waters.seek(ground, &mut seek) {
                            Some(found) => tellers[quest].send((number, found)).is_ok(),
                            None => {
                                searches[quest] = Some((number, seek));
                                continue;
                            }
                        }
                    }
                };
                if !sent {
                    return;
                }
            }
        };
        let hand = std::thread::Builder::new().name("semis".into()).spawn(work);
        Self {
            seed,
            ask: Some(ask),
            sown,
            springs: [spring, shore],
            quests,
            turn,
            hand: hand.ok(),
            asked: BTreeSet::new(),
            ready: BTreeMap::new(),
        }
    }

    /// Remplace la liste ; ce qui n'a pas été pris de l'ancienne est oublié.
    fn ask(&mut self, squares: impl IntoIterator<Item = u32>) {
        let turn = self.turn.fetch_add(1, Ordering::Relaxed) + 1;
        self.asked.clear();
        self.ready.clear();
        let Some(ask) = &self.ask else {
            return;
        };
        for square in squares {
            if self.asked.insert(square) {
                // Un fil mort ne lit plus : `take` s'en aperçoit.
                let _ = ask.send(Task::Sow(turn, square));
            }
        }
    }

    /// Lance une recherche ; remplace celle d'avant du même but. Faux si le fil est mort.
    fn seek(&mut self, quest: Quest, seek: Seek) -> bool {
        let number = self.quests[quest as usize].fetch_add(1, Ordering::Relaxed) + 1;
        let task = Task::Seek(quest, number, seek);
        (self.ask.as_ref()).is_some_and(|ask| ask.send(task).is_ok())
    }

    /// Aucune recherche en cours ne répondra plus.
    fn forget(&mut self) {
        for quest in &self.quests {
            quest.fetch_add(1, Ordering::Relaxed);
        }
    }

    /// La réponse à la dernière recherche de ce but, une fois.
    fn answer(&mut self, quest: Quest) -> Answer {
        let last = self.quests[quest as usize].load(Ordering::Relaxed);
        loop {
            match self.springs[quest as usize].try_recv() {
                Ok((number, found)) if number == last => return Answer::Here(found),
                Ok(_) => {}
                Err(TryRecvError::Empty) => return Answer::Soon,
                Err(TryRecvError::Disconnected) => return Answer::Never,
            }
        }
    }

    fn is_dead(&self) -> bool {
        self.hand.as_ref().is_none_or(JoinHandle::is_finished)
    }

    /// Ce carré est demandé et pas encore pris.
    fn owes(&self, square: u32) -> bool {
        self.asked.contains(&square)
    }

    /// Les plantes d'un carré demandé, une fois ; `None` si le fil ne les a pas encore rendues.
    fn take(&mut self, square: u32) -> Option<Vec<Plant>> {
        loop {
            match self.sown.try_recv() {
                Ok((turn, square, plants)) => {
                    if turn == self.turn.load(Ordering::Relaxed) {
                        self.ready.insert(square, plants);
                    }
                }
                Err(TryRecvError::Empty) => break,
                Err(TryRecvError::Disconnected) => {
                    // Plus de fil : ce qui manque se sèmera sur place.
                    let ready = &self.ready;
                    self.asked.retain(|square| ready.contains_key(square));
                    break;
                }
            }
        }
        let plants = self.ready.remove(&square)?;
        self.asked.remove(&square);
        Some(plants)
    }
}

/// Les plantes d'un carré : du fil s'il les doit, sinon semées ici. `None` : le fil y travaille encore.
fn plants_of(
    sower: Option<&mut Sower>,
    ground: &Ground<WorldMap>,
    square: u32,
) -> Option<Vec<Plant>> {
    if let Some(sower) = sower.filter(|sower| sower.owes(square)) {
        let plants = sower.take(square);
        // Un fil mort ne doit plus rien.
        if plants.is_some() || sower.owes(square) {
            return plants;
        }
    }
    Some(forage::sow(ground, &Lakes::shared(ground.map()), square))
}

impl Drop for Sower {
    fn drop(&mut self) {
        // Le reste de la file se passe sans être semé ni cherché.
        self.turn.fetch_add(1, Ordering::Relaxed);
        self.forget();
        self.ask = None;
        if let Some(hand) = self.hand.take() {
            let _ = hand.join();
        }
    }
}

/// La même place, dans le premier tour.
fn on_map(at: Vec2) -> Vec2 {
    Vec2 {
        x: at.x.rem_euclid(WIDTH_MM),
        y: at.y,
    }
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct WildSim {
    base: Base<RefCounted>,
    ground: Option<Gd<WorldGround>>,
    /// Le pays où l'on vit : le même que celui des bêtes.
    country: Option<Gd<CountrySim>>,
    life: Option<Life>,
    /// Le fil du semis, à la première demande ; il sert d'une vie à l'autre dans le même monde.
    sower: Option<Sower>,
    backlog: f64,
    /// Chute vue entre deux pas de la règle : elle compte une fois, au pas suivant.
    fall: i32,
    /// Le gîte gardé n'était nulle part : celui de la naissance l'a remplacé.
    den_lost: bool,
    /// Debug : ni besoins ni coups.
    untouchable: bool,
    /// Debug : part de pas que `hasten` n'a pas encore rendue.
    ahead: f64,
    /// Essai : secondes d'avance de l'heure lue par `weather`. Ni la règle ni la sauvegarde ne le voient.
    lead: i64,
    /// Les bêtes de ce monde, et leurs carcasses.
    herds: Option<Gd<HerdSim>>,
}

#[godot_api]
impl WildSim {
    // `type` des événements : ceux de `ShoreSim`, aux mêmes numéros, puis ceux d'ici.
    #[constant]
    const ATE: i64 = 0;
    #[constant]
    const DRANK: i64 = 1;
    #[constant]
    const BITTEN: i64 = 5;
    #[constant]
    const DUSK: i64 = 6;
    #[constant]
    const NIGHT: i64 = 7;
    #[constant]
    const SHELTERED: i64 = 8;
    #[constant]
    const DIED: i64 = 9;
    #[constant]
    const DAWN: i64 = 10;
    #[constant]
    const SPARED: i64 = 11;
    #[constant]
    const FELL: i64 = 12;
    #[constant]
    const SCORCHED: i64 = 13;
    #[constant]
    const FOUL: i64 = 14;
    #[constant]
    const SICKENED: i64 = 15;
    #[constant]
    const CURED: i64 = 16;
    #[constant]
    const WASHED: i64 = 17;
    #[constant]
    const EMPTIED: i64 = 19;
    #[constant]
    const SALTED: i64 = 20;
    #[constant]
    const SETTLED: i64 = 21;
    /// À l'aube : un jour et une nuit sans blessure de bête ni mort.
    #[constant]
    const UNMARKED: i64 = 22;
    /// À l'aube : endormi dans un gîte, après une minute de sommeil au moins.
    #[constant]
    const WOKE: i64 = 23;
    /// Chargé ou chassé, puis plus aucune menace, sans blessure.
    #[constant]
    const ESCAPED: i64 = 24;
    /// Une autre berge, gagnée à la nage.
    #[constant]
    const CROSSED: i64 = 25;
    /// Réveillé à la halte ; `detail` : 0 par une bête, 1 par le froid.
    #[constant]
    const ROUSED: i64 = 26;

    /// Ouvre une vie dans le monde de `ground`, dont la carte doit être prête, et dans `country`, déjà
    /// ouvert, qui tient l'heure, le jour et les plantes mangées. `place` : `home`
    /// (Vector2i, mm : le gîte de naissance), `walk`, `cruise` (m/s), `safe_fall` (m). Facultatifs :
    /// `temper` (0 calme, 1 vive, 2 rude ; 1 par défaut), `mercy` (première mort offerte ; vrai par
    /// défaut), `hardy`, `senses` (`capabilities.senses`), `upkeep` (% de faim en plus), `trot` (m/s : de
    /// quoi juger si l'on peut rentrer ; `cruise` par défaut), `moved`
    /// (`saved` vient d'une autre planète : `Wild::resettle`, ce qui tient au lieu repart à neuf). `saved` :
    /// octets de `save()`, ou vide. Rend faux si la carte ou le pays manque (`is_open` est alors faux), ou
    /// si ces octets sont abîmés ou d'une autre version : une vie neuve est alors commencée, à
    /// l'appelant de garder les anciens à part. Une vie neuve naît à l'aube : `country` y passe. Un gîte
    /// gardé qui n'est nulle part se dit au journal et redevient celui de la naissance : `den_lost`.
    #[func]
    fn open(
        &mut self,
        ground: Gd<WorldGround>,
        country: Gd<CountrySim>,
        place: VarDictionary,
        saved: PackedByteArray,
    ) -> bool {
        let length = |key: &str| {
            let value = place.get(key).unwrap_or_default();
            (value.try_to::<f64>().unwrap_or(0.0) * 1_000.0) as i32
        };
        let flag = |key: &str, usual: bool| {
            let value = place.get(key).unwrap_or_default();
            value.try_to::<bool>().unwrap_or(usual)
        };
        let whole = |key: &str, usual: i64| {
            let value = place.get(key).unwrap_or_default();
            value.try_to::<i64>().unwrap_or(usual)
        };
        let home = place.get("home").unwrap_or_default();
        let senses = place.get("senses").unwrap_or_default();
        let config = WildConfig {
            home: millimetres(home.try_to::<Vector2i>().unwrap_or_default()),
            temper: temper_of(whole("temper", 1)),
            mercy: flag("mercy", true),
            trot: length("trot"),
            body: Body {
                walk: length("walk"),
                cruise: length("cruise"),
                safe_fall: length("safe_fall"),
                hardy: flag("hardy", false),
                senses: (senses.try_to::<VarDictionary>().ok()).and_then(|s| senses_in(&s)),
                upkeep: whole("upkeep", 0).clamp(0, 100) as i32,
            },
        };
        (self.backlog, self.fall) = (0.0, 0);
        self.den_lost = false;
        if let Some(sower) = &mut self.sower {
            sower.ask([]);
            // Une réponse encore en route serait celle d'une autre vie.
            sower.forget();
        }
        let springs = (ground.bind().known()).map(|known| Springs::read(known.map()));
        let home = config.home;
        self.ground = Some(ground);
        self.country = Some(country.clone());
        let mut country = country;
        let mut country = country.bind_mut();
        let (Some(springs), Some(land)) = (springs, &mut country.land) else {
            self.life = None;
            return false;
        };
        let mut old = Wild::load(config.clone(), saved.as_slice());
        if let Some(wild) = old.as_mut().filter(|_| flag("moved", false)) {
            wild.resettle();
        }
        let lost = {
            let ground = self.ground.as_ref().map(|ground| ground.bind());
            let known = ground.as_ref().and_then(|ground| ground.known());
            old.as_mut()
                .zip(known)
                .and_then(|(wild, known)| wild.leave_lost_den(|den| springs.drowns(known, den)))
        };
        if let Some(den) = lost {
            godot_warn!("WildSim.open: no such den, back to the birthplace: {den:?}");
        }
        self.den_lost = lost.is_some();
        let sound = saved.is_empty() || old.is_some();
        let wild = land.settle(old, || Wild::new(config));
        self.life = Some(Life::new(wild, springs, home, &land.country));
        sound
    }

    /// Les bêtes de ce monde, une fois après `open` : la chair se compte de Rust à Rust. `tick` propose
    /// alors une carcasse à portée, nourrit quand une prise cède et lâche quand le corps ne peut plus tenir.
    /// Sans cet appel, aucune carcasse ne se mange.
    #[func]
    fn follow_herds(&mut self, herds: Gd<HerdSim>) {
        self.herds = Some(herds);
    }

    /// Peut-il mordre d'ici ? Ni au gîte, ni dans l'eau, ni en vol, ni couché, ni mort. Lit le dernier `tick`.
    /// La gueule peut ne pas être prête : `HerdSim.can_bite`.
    #[func]
    fn may_bite(&self) -> bool {
        let life = self.life.as_ref();
        life.is_some_and(|life| life.last.is_some_and(|s| life.wild.may_bite(&s)))
    }

    /// Il va mordre : son répit finit, et les bêtes le savent aussitôt. À suivre de `HerdSim.bite()` dans la
    /// même image, sans rappeler `set_prey` avec le `safe` d'avant. Faux, et le répit reste, s'il ne peut pas
    /// mordre d'ici, si sa gueule n'est pas prête ou sans `follow_herds`.
    #[func]
    fn provoke(&mut self) -> bool {
        let (Some(life), Some(herds)) = (&mut self.life, &mut self.herds) else {
            return false;
        };
        let country = self.country.as_ref().map(|country| country.bind());
        let Some(land) = country.as_ref().and_then(|held| held.land.as_ref()) else {
            return false;
        };
        let mut herds = herds.bind_mut();
        let Some([sheltered, wounded]) = life.provoke(&land.country, herds.is_ready()) else {
            return false;
        };
        herds.see_prey(sheltered, wounded);
        true
    }

    #[func]
    fn is_open(&self) -> bool {
        self.life.is_some()
    }

    /// La vie vient-elle de s'ouvrir sur un gîte qui n'était nulle part (`open`) ? Le joueur l'apprend.
    #[func]
    fn den_lost(&self) -> bool {
        self.den_lost
    }

    /// Où poser un gîte près de `near` (mm) : le sol sec le plus plat entre 7 et 25 m. `at` (mm), et
    /// `mouth` : le cap de l'entrée vers `near`, en radians de l'est vers le sud. Toujours la même
    /// réponse pour un même monde.
    #[func]
    fn den_site(ground: Gd<WorldGround>, near: Vector2i) -> VarDictionary {
        let ground = ground.bind();
        let near = millimetres(near);
        let at = ground.known().map_or(near, |known| flattest(known, near));
        let mouth = f64::from(near.y - at.y).atan2(f64::from(near.x - at.x));
        vdict! { "at" => Vector2i::new(at.x, at.y), "mouth" => mouth }
    }

    /// Avance avec la place d'aujourd'hui : `player` (Vector2i, mm du monde), `speed` (m/s), `depth` (m,
    /// l'eau à cette place, même survolée : la vie en tire celle où est le corps), `fall` (m), `sun` (0 à 1),
    /// et les drapeaux `running`, `airborne` (en l'air, d'un bond ou en vol), `flying`, `crouching`, `swimming`,
    /// `under` (en plongée), `spring` (on connaît de l'eau douce), `winded`, `acting`, `raining`, `cover`,
    /// `moving` (le joueur pousse le manche, que le corps avance ou non : couché à la halte, cela le lève ;
    /// faux si Godot ne le dit pas), `chased` (une bête au moins charge ou chasse, d'après sa posture) et `threatened` (menace, charge ou chasse). La nourriture, l'eau et l'air du
    /// lieu sont lus ici, sur la carte. Rend l'état (voir `state`), avec `target`, `gait`, `noise`, `water`
    /// (ce que la bouche atteint : 0 rien, 1 eau douce, 2 croupie, 3 salée), `meal` (la sorte du repas à
    /// portée, 6 une carcasse, -1 rien ; `target` dit s'il se mange), `safe`
    /// (aucune bête ne le chasse), `water_mm` (l'eau où est le corps, en mm), `in_water`
    /// (à la nage ou dans plus de 55 cm d'eau : les bêtes d'écart +1 ou moins y renoncent, et
    /// n'y mordent pas) et `camping_offered` (`target` vaut `REST`, et c'est la halte, non le gîte ;
    /// `outlook` dit alors ce que vaudrait la nuit).
    #[func]
    fn tick(&mut self, senses: VarDictionary, delta: f64) -> VarDictionary {
        let flag = |key: &str| {
            let value = senses.get(key).unwrap_or_default();
            value.try_to::<bool>().unwrap_or(false)
        };
        let thousandths = |key: &str| {
            let value = senses.get(key).unwrap_or_default();
            (value.try_to::<f64>().unwrap_or(0.0) * 1_000.0) as i32
        };
        let (Some(ground), Some(life)) = (&self.ground, &mut self.life) else {
            return VarDictionary::new();
        };
        let ground = ground.bind();
        let mut country = self.country.as_mut().map(|country| country.bind_mut());
        let land = country.as_mut().and_then(|held| held.land.as_mut());
        let (Some(known), Some(land)) = (ground.known(), land) else {
            return VarDictionary::new();
        };
        let player = senses.get("player").unwrap_or_default();
        self.fall = self.fall.max(thousandths("fall"));
        let mut s = Senses {
            player: millimetres(player.try_to::<Vector2i>().unwrap_or_default()),
            speed: thousandths("speed"),
            running: flag("running"),
            airborne: flag("airborne"),
            moving: flag("moving"),
            flying: flag("flying"),
            crouching: flag("crouching"),
            depth: thousandths("depth"),
            swimming: flag("swimming"),
            under: flag("under"),
            spring: flag("spring"),
            winded: flag("winded"),
            acting: flag("acting"),
            raining: flag("raining"),
            cover: flag("cover"),
            fall: self.fall,
            sun: thousandths("sun"),
            chased: flag("chased") && !self.untouchable,
            threatened: flag("threatened") && !self.untouchable,
            ..Senses::default()
        };
        let mut herds = self.herds.as_mut().map(|herds| herds.bind_mut());
        if let Some(herds) = &mut herds {
            // Une fois par prise qui a cédé, dans l'ordre.
            for meal_ppm in herds.take_meals() {
                life.wild.feed_flesh(meal_ppm);
            }
        }
        life.carcass = herds.as_ref().and_then(|herds| herds.flesh_at_hand());
        let before = life.hurt();
        life.look_around(known, &land.country, &mut s);
        if delta.is_finite() && delta > 0.0 {
            self.backlog += delta * f64::from(TICK_HZ);
        }
        for _ in 0..MAX_STEPS {
            if self.backlog < 1.0 {
                break;
            }
            self.backlog -= 1.0;
            if self.untouchable {
                // Oublie aussi la traversée en cours : elle ne compte pas dans ce mode.
                life.wild.refill();
                s.fall = 0;
            }
            life.step(land, &mut s);
            self.fall = 0;
        }
        self.backlog = self.backlog.min(1.0);
        let country = &land.country;
        if let Some(herds) = &mut herds {
            if life.must_let_go(&s, country, before) {
                herds.drop_grip();
            }
            herds.wait_for_place(delta, s.acting, life.eats_flesh(&s, country));
        }
        life.last = Some(s);
        let mut state = describe(&life.wild, country);
        let gait = life.wild.gait(&s);
        state.set("target", life.wild.target(&s, country) as i64);
        let water = s.water.map_or(0, |water| match water {
            Water::Fresh => 1,
            Water::Foul => 2,
            Water::Salt => 3,
        });
        state.set("water", water);
        state.set("meal", s.meal.map_or(-1, |meal| i64::from(meal.kind)));
        state.set("gait", gait as i64);
        state.set("noise", life.wild.noise(&s) as f32 / 1_000.0);
        state.set("camping_offered", life.wild.camp_offered(&s, country));
        state.set("cold_place", life.wild.cold_place(&s, country));
        foretell(&mut state, life.wild.outlook(&s, country));
        let prey = life.wild.prey(&s, country, 0);
        state.set("safe", prey.sheltered);
        state.set("in_water", prey.in_water);
        state.set("water_mm", i64::from(prey.water_mm));
        state
    }

    /// Une bête vient de toucher le joueur : son espèce et son écart (`HerdSim.body`, `gap`).
    #[func]
    fn strike(&mut self, species: i64, gap: i64) {
        if self.untouchable {
            return;
        }
        if let (Some(life), Ok(species)) = (&mut self.life, u32::try_from(species)) {
            let gap = gap.clamp(-2, 2) as i32;
            life.wild.strike(Blow { species, gap });
        }
    }

    /// Clés de `ShoreSim.state` : `hunger`, `thirst`, `heat` (0 à 1), `hour` (0 à l'aube, 1 au
    /// crépuscule, 2 à la nuit, jusqu'à 3), `sheltered`, `resting`, `wet`, `drowning`, `wounded`,
    /// `pace`, `over`, `cause` (-1, codes de `ShoreSim.state`, 10 une bête), `stew`, `sick`, `illness`,
    /// `unwashed`, `mercy`. En plus : `need` (le besoin le plus bas : 0 manger, 1 boire), `day`,
    /// `night`, `limping`, `salted`, `respite` (s) et `killer` (espèce, ou -1) ; puis, pour la nuit loin du
    /// gîte : `late` (fin d'après-midi passée, jusqu'à l'aube), `home` (0 rien à dire, 1 on peut rentrer
    /// dormir, 2 trop loin), `camping` (couché à la halte ; `resting` dit s'il y dort : faux les dix
    /// secondes où le froid le secoue, sans qu'il se lève), `cold_place` (lieu froid et à découvert, dit dès
    /// `late`, avant que `outlook` ne vaille), `outlook` (la nuit si l'on se couchait maintenant :
    /// 0 tranquille, 1 rude, 2 mortelle, -1 quand la halte n'est pas proposée) et `outlook_why` (0 rien, 1 trempé, 2 transi, 3 pluie, 4 pays froid, 5 heure tardive).
    #[func]
    fn state(&self) -> VarDictionary {
        let told = |life: &Life| self.read(|country| describe(&life.wild, country));
        (self.life.as_ref().and_then(told)).unwrap_or_default()
    }

    /// Événements depuis le dernier appel : `type` (constantes), `detail` (sorte de plante, cause,
    /// source du mal, espèce qui a mordu, numéro du jour ou de la plante, ce qui réveille) et `by` (l'espèce qui a
    /// tué, ou -1).
    #[func]
    fn events(&mut self) -> Array<VarDictionary> {
        let events = self.life.as_mut().map(|life| life.wild.drain_events());
        let mut out = Array::new();
        for event in events.into_iter().flatten() {
            let (code, detail, by) = code_of(event);
            out.push(&vdict! {
                "type" => code,
                "detail" => detail,
                "by" => by.map_or(-1, i64::from),
            });
        }
        out
    }

    /// Les carrés de 32 m à moins de `radius` (m) d'une place (mm), du plus proche au plus lointain.
    #[func]
    fn squares(around: Vector2i, radius: f64) -> PackedInt32Array {
        let radius = (radius.clamp(0.0, 1_000.0) * 1_000.0) as i32;
        let near = forage::squares_around(millimetres(around), radius);
        near.into_iter().map(|square| square as i32).collect()
    }

    /// Demande ces carrés au fil du semis, dans l'ordre ; `plants` les rend ensuite. La liste remplace
    /// la précédente : ce qui n'en a pas été pris se jette. À redire quand le corps a été reposé
    /// ailleurs, quand l'origine a bougé et après `open`.
    #[func]
    fn sow(&mut self, squares: PackedInt32Array) {
        let (Some(ground), Some(life)) = (&self.ground, &self.life) else {
            return;
        };
        let ground = ground.bind();
        let Some(known) = ground.known() else {
            return;
        };
        let sower = sower_of(&mut self.sower, known.map().seed());
        let wanted = squares.as_slice().iter();
        sower.ask(
            wanted
                .filter_map(|square| u32::try_from(*square).ok())
                .filter(|square| !life.squares.contains_key(square)),
        );
    }

    /// Les plantes d'un carré, deux au plus : `id`, `kind` (0 baies, 1 pousses, 2 champignons,
    /// 5 racines) et `at` (Vector2i, mm du monde). Elles ne se mangent qu'une fois rendues ici.
    /// `null` : demandé par `sow`, pas encore prêt ; réessayer à l'image suivante. Un carré que `sow`
    /// n'a pas demandé est semé sur place : un dixième de milliseconde d'ordinaire, jusqu'à 50 ms
    /// relevées.
    #[func]
    fn plants(&mut self, square: i64) -> Variant {
        let none = Array::<VarDictionary>::new();
        let (Some(ground), Some(life)) = (&self.ground, &mut self.life) else {
            return none.to_variant();
        };
        let ground = ground.bind();
        let (Some(known), Ok(square)) = (ground.known(), u32::try_from(square)) else {
            return none.to_variant();
        };
        if let Entry::Vacant(free) = life.squares.entry(square) {
            let Some(sown) = plants_of(self.sower.as_mut(), known, square) else {
                return Variant::nil();
            };
            free.insert(sown);
        }
        let plants: Array<VarDictionary> = life.squares[&square]
            .iter()
            .map(|plant| {
                vdict! {
                    "id" => i64::from(plant.id),
                    "kind" => i64::from(plant.kind),
                    "at" => Vector2i::new(plant.at.x, plant.at.y),
                }
            })
            .collect();
        plants.to_variant()
    }

    /// Bouchées qui restent à cette plante ; 0 : vide. Change à une bouchée et à l'aube.
    #[func]
    fn bites_left(&self, plant: i64) -> i64 {
        let known = self.life.as_ref().zip(u32::try_from(plant).ok());
        let left = known.and_then(|(life, plant)| {
            self.read(|country| life.wild.bites_left(country, plant).into())
        });
        left.unwrap_or(0)
    }

    /// Portée de la bouche autour du corps, en m. 0 sans partie.
    #[func]
    fn mouth_reach(&self) -> f64 {
        (self.life.as_ref()).map_or(0.0, |l| {
            f64::from(l.wild.vitals().body().mouth_reach()) / 1_000.0
        })
    }

    /// Cherche sur le fil du semis l'eau douce visible la plus proche, à `limit` mètres au plus (8 000) ;
    /// `spring` rend la réponse. Remplace la recherche d'avant, et un fil mort par un neuf. Faux si elle
    /// n'est pas partie : à redemander plus tard.
    #[func]
    fn seek_water(&mut self, around: Vector2i, limit: f64) -> bool {
        self.set_out(Quest::Water, Seek::new, around, limit)
    }

    /// Cherche de même la berge la plus proche où l'on a pied, quelle que soit l'eau, mer comprise :
    /// pendant la noyade. `shore` rend la réponse. Les deux recherches ne se gênent pas.
    #[func]
    fn seek_shore(&mut self, around: Vector2i, limit: f64) -> bool {
        self.set_out(Quest::Shore, Seek::ashore, around, limit)
    }

    fn set_out(
        &mut self,
        quest: Quest,
        seek: fn(Vec2, i32) -> Seek,
        around: Vector2i,
        limit: f64,
    ) -> bool {
        let Some(ground) = self.ground.as_ref().filter(|_| self.life.is_some()) else {
            return false;
        };
        let ground = ground.bind();
        let Some(known) = ground.known() else {
            return false;
        };
        let limit = (limit.clamp(0.0, 8_000.0) * 1_000.0) as i32;
        let sower = sower_of(&mut self.sower, known.map().seed());
        sower.seek(quest, seek(on_map(millimetres(around)), limit))
    }

    /// La réponse à `seek_water`, une fois : comme `nearest_water`. `null` : elle n'est pas encore là ;
    /// `false` : elle ne viendra pas, la recherche est à relancer.
    #[func]
    fn spring(&mut self) -> Variant {
        self.answer(Quest::Water)
    }

    /// La réponse à `seek_shore`, comme `spring` : `at` (mm) et `gap` (m), vide si aucune n'est à portée.
    #[func]
    fn shore(&mut self) -> Variant {
        self.answer(Quest::Shore)
    }

    fn answer(&mut self, quest: Quest) -> Variant {
        let answer = (self.sower.as_mut()).map_or(Answer::Never, |sower| sower.answer(quest));
        match answer {
            Answer::Soon => Variant::nil(),
            Answer::Never => false.to_variant(),
            Answer::Here(found) => told(found).to_variant(),
        }
    }

    /// Profondeur jusqu'à laquelle l'eau n'est qu'un film, en m : ni la règle ni le geste n'y boivent.
    #[func]
    fn film(&self) -> f64 {
        f64::from(FILM_MM) / 1_000.0
    }

    /// Niveau du lac ou de la vasque en un point (mm du monde), en m ; -INF : ni l'un ni l'autre. Un lac
    /// croupi compte : ce n'est pas dire que l'on peut y boire (`water`, dans `tick`). Pour les preuves :
    /// l'image doit montrer cette eau-là.
    #[func]
    fn fresh_level(&self, at: Vector2i) -> f64 {
        let Some(ground) = &self.ground else {
            return f64::NEG_INFINITY;
        };
        let ground = ground.bind();
        let level = (ground.known()).and_then(|known| {
            fresh_level_mm(known, &Lakes::shared(known.map()), on_map(millimetres(at)))
        });
        level.map_or(f64::NEG_INFINITY, |level| f64::from(level) / 1_000.0)
    }

    /// L'eau douce visible la plus proche, à `limit` mètres au plus (8 000) : `gap` (m) et `at` (mm), un
    /// point où l'on boit. Vide s'il n'y en a pas. Sur place, des dizaines de millisecondes ou plus :
    /// pour les preuves. En jeu, `seek_water`.
    #[func]
    fn nearest_water(&self, around: Vector2i, limit: f64) -> VarDictionary {
        let (Some(ground), Some(life)) = (&self.ground, &self.life) else {
            return VarDictionary::new();
        };
        let ground = ground.bind();
        let limit = (limit.clamp(0.0, 8_000.0) * 1_000.0) as i32;
        let found = (ground.known()).and_then(|known| {
            life.springs
                .nearest(known, on_map(millimetres(around)), limit)
        });
        told(found)
    }

    /// La nuit dormie : vrai si l'on peut jouer une autre image de règles avant de dessiner. À redemander
    /// après chacune, vie et bêtes jouées (`wild::leaps`).
    #[func]
    fn leaps(&self) -> bool {
        self.life.as_ref().is_some_and(|l| wild::leaps([&l.wild]))
    }

    /// Jour du pays, à partir de 1 : pour l'affichage.
    #[func]
    fn day(&self) -> i64 {
        (self.read(|country| country.clock().day().into())).unwrap_or(1)
    }

    fn read<T>(&self, look: impl FnOnce(&Country) -> T) -> Option<T> {
        let held = self.country.as_ref()?.bind();
        held.land.as_ref().map(|land| look(&land.country))
    }

    fn change(&mut self, act: impl FnOnce(&mut Country)) {
        let mut held = self.country.as_mut().map(|country| country.bind_mut());
        if let Some(land) = held.as_mut().and_then(|held| held.land.as_mut()) {
            act(&mut land.country);
        }
    }

    /// Le gîte où l'on se relèverait (mm).
    #[func]
    fn den(&self) -> Vector2i {
        let den = self.life.as_ref().map(|l| l.wild.den()).unwrap_or_default();
        Vector2i::new(den.x, den.y)
    }

    /// Le temps qu'il fait en un lieu (mm du monde), à l'heure de la partie et avec la trêve de naissance :
    /// clés et unités de `WorldGround.weather`. Vide tant que la carte n'est pas prête ou que la vie n'est
    /// pas ouverte. L'heure saute après une mort et court au gîte : au rendu de lisser.
    #[func]
    fn weather(&self, at: Vector2i) -> VarDictionary {
        let now = self.read(moment);
        let (Some(ground), Some(life), Some(now)) = (&self.ground, &self.life, now) else {
            return VarDictionary::new();
        };
        let ground = ground.bind();
        let view = ground.view(&life.births);
        let then = later(now, self.lead);
        weather::told(view.map(|view| view.read(on_map(millimetres(at)), then)))
    }

    /// Secondes de jeu avant la prochaine averse, à l'heure de la partie : voir `WorldGround.next_rain`. Ne
    /// tient pas compte de `weather_ahead` : `weather_ahead(next_rain(at))` mène à la première goutte,
    /// autant de fois qu'on l'écrit.
    #[func]
    fn next_rain(&self, at: Vector2i) -> i64 {
        let now = self.read(moment);
        let (Some(ground), Some(life), Some(now)) = (&self.ground, &self.life, now) else {
            return -1;
        };
        let ground = ground.bind();
        let view = ground.view(&life.births);
        view.and_then(|view| view.next_rain(on_map(millimetres(at)), now))
            .unwrap_or(-1)
    }

    /// Essai : `weather` lit le ciel d'ici tant de secondes de jeu (avant, si c'est négatif). 0 au départ ;
    /// remplace le décalage d'avant. Ni la vie, ni les bêtes, ni la sauvegarde n'en savent rien.
    #[func]
    fn weather_ahead(&mut self, seconds: i64) {
        self.lead = seconds.clamp(-LEAD_S, LEAD_S);
    }

    /// Reprise après une mort : le corps est à reposer à `den()`. Faux s'il n'y a rien à reprendre.
    #[func]
    fn retry(&mut self) -> bool {
        let back = (self.life.as_mut()).is_some_and(|life| life.wild.retry().is_some());
        if back {
            // Seul dans le pays, l'heure est ramenée avant le crépuscule.
            self.change(|country| country.turn_back(1));
        }
        back
    }

    /// Debug : les besoins à plein et le corps soigné ; la poursuite et la traversée en cours ne comptent
    /// plus. Rien une fois mort.
    #[func]
    fn refill(&mut self) {
        if let Some(life) = &mut self.life {
            life.wild.refill();
        }
    }

    /// Debug : plus aucun besoin ne baisse, aucun coup ni aucune chute ne compte, ni fuite ni
    /// traversée ne se gagne, jusqu'au prochain appel.
    #[func]
    fn set_untouchable(&mut self, on: bool) {
        self.untouchable = on;
    }

    /// Debug : avance l'heure de tant de secondes de jeu. L'aube vient au pas suivant.
    #[func]
    fn hasten(&mut self, seconds: f64) {
        self.ahead += seconds.clamp(0.0, 600.0) * f64::from(TICK_HZ);
        let more = self.ahead as u32;
        self.ahead -= f64::from(more);
        self.change(|country| country.force_time(country.clock().time() + more));
    }

    /// Cette vie seule. L'heure, le jour et les plantes sont dans `CountrySim.save`.
    #[func]
    fn save(&self) -> PackedByteArray {
        let bytes = self.life.as_ref().map(|l| l.wild.save());
        PackedByteArray::from(bytes.unwrap_or_default().as_slice())
    }

    /// Avance l'heure (même échelle que `hour`), pour les captures et les preuves.
    #[func]
    fn force_hour(&mut self, hour: f64) {
        self.change(|country| country.force_time(clock_at(hour)));
    }
}

fn describe(wild: &Wild, country: &Country) -> VarDictionary {
    let clock = country.clock();
    let body = wild.vitals();
    let [hunger, thirst, heat] = body.reserves().map(|v| v as f32 / FULL as f32);
    let death = wild.death();
    let mut state = vdict! {
        "hunger" => hunger,
        "thirst" => thirst,
        "heat" => heat,
        "need" => i64::from(wild.needs_water()),
        "hour" => hour_of(clock.time()),
        "day" => i64::from(clock.day()),
        "night" => clock.is_night(),
        "sheltered" => wild.sheltered(),
        "resting" => wild.resting(),
        "wet" => body.soaked(),
        "drowning" => body.drowning() as f32 / 1_000.0,
        "wounded" => body.wounded(),
        "limping" => wild.limping(),
        "salted" => wild.salted(),
        "respite" => wild.respite() as f32 / TICK_HZ as f32,
        "pace" => wild.pace() as f32 / 100.0,
        "over" => death.is_some(),
        "cause" => death.map_or(-1, |(cause, _)| cause as i64),
        "killer" => death.and_then(|(_, by)| by).map_or(-1, i64::from),
        "stew" => body.stew() as f32 / 1_000.0,
        "sick" => body.sick(),
        "illness" => body.illness() as f32 / 1_000.0,
        "unwashed" => body.unwashed(),
        "mercy" => body.mercy(),
        "late" => wild::late(country),
        "home" => wild.home() as i64,
        "camping" => wild.camping(),
        "cold_place" => wild.last_cold_place(),
    };
    foretell(&mut state, wild.last_outlook());
    state
}

/// Un fait, tel que l'écran le lit : `type`, `detail`, et l'espèce qui a tué.
fn code_of(event: WildEvent) -> (i64, i64, Option<u32>) {
    match event {
        WildEvent::Ate { kind } => (WildSim::ATE, i64::from(kind), None),
        WildEvent::Emptied { plant } => (WildSim::EMPTIED, i64::from(plant), None),
        WildEvent::Drank => (WildSim::DRANK, 0, None),
        WildEvent::Salted => (WildSim::SALTED, 0, None),
        WildEvent::Dusk => (WildSim::DUSK, 0, None),
        WildEvent::Night => (WildSim::NIGHT, 0, None),
        WildEvent::Dawn { day } => (WildSim::DAWN, i64::from(day), None),
        WildEvent::Sheltered => (WildSim::SHELTERED, 0, None),
        WildEvent::Settled => (WildSim::SETTLED, 0, None),
        WildEvent::Bitten { by } => (WildSim::BITTEN, i64::from(by.species), None),
        WildEvent::Died { cause, by } => (WildSim::DIED, cause as i64, by),
        WildEvent::Spared { cause, by } => (WildSim::SPARED, cause as i64, by),
        WildEvent::Fell => (WildSim::FELL, 0, None),
        WildEvent::Scorched => (WildSim::SCORCHED, 0, None),
        WildEvent::Foul => (WildSim::FOUL, 0, None),
        WildEvent::Sickened { from } => (WildSim::SICKENED, from as i64, None),
        WildEvent::Cured => (WildSim::CURED, 0, None),
        WildEvent::Washed => (WildSim::WASHED, 0, None),
        WildEvent::Unmarked => (WildSim::UNMARKED, 0, None),
        WildEvent::Woke => (WildSim::WOKE, 0, None),
        WildEvent::Escaped => (WildSim::ESCAPED, 0, None),
        WildEvent::Crossed => (WildSim::CROSSED, 0, None),
        WildEvent::Roused { by } => (WildSim::ROUSED, by as i64, None),
    }
}

/// La nuit prévue, ou -1 quand la halte n'est pas proposée.
fn foretell(state: &mut VarDictionary, outlook: Option<Outlook>) {
    let (grade, why) = foretold(outlook);
    state.set("outlook", grade);
    state.set("outlook_why", why);
}

fn foretold(outlook: Option<Outlook>) -> (i64, i64) {
    outlook.map_or((-1, 0), |o| (o.grade() as i64, o.why as i64))
}

fn told(found: Option<Spring>) -> VarDictionary {
    found.map_or_else(VarDictionary::new, |(gap, at)| {
        vdict! { "gap" => f64::from(gap) / 1_000.0, "at" => Vector2i::new(at.x, at.y) }
    })
}

/// Le fil de ce monde ; celui d'un autre monde est rendu, un fil mort remplacé.
fn sower_of(sower: &mut Option<Sower>, seed: u64) -> &mut Sower {
    sower.take_if(|sower| sower.seed != seed || sower.is_dead());
    sower.get_or_insert_with(|| Sower::new(seed))
}

/// Le sol le plus plat autour de `near`, à portée de vue mais pas sous le corps, à l'écart de la mer,
/// des lacs et des vasques ; à pente égale, le plus proche.
fn flattest(ground: &Ground<WorldMap>, near: Vec2) -> Vec2 {
    let around = |at: Vec2, far: i32, turn: u16| {
        let by = Vec2 { x: far, y: 0 }.rotated(turn);
        Vec2 {
            x: at.x + by.x,
            y: at.y + by.y,
        }
    };
    let height = |at: Vec2| ground.height_mm(i64::from(at.x), i64::from(at.y));
    let lakes = Lakes::shared(ground.map());
    let rings = (7..=25).step_by(3).map(|far| far * 1_000);
    let spots = rings.flat_map(|far| (0..12u16).map(move |k| (far, around(near, far, k * 5_461))));
    let judged = spots.map(|(far, at)| {
        let middle = height(at);
        let rim = (0..8u16).map(|k| around(at, 3_000, k * 8_192));
        let edge = rim.clone().map(|spot| (height(spot) - middle).abs());
        let wet = basin_within(ground, at, 4_000)
            || rim.chain([at]).any(|spot| {
                fresh_level_mm(ground, &lakes, spot).is_some_and(|level| height(spot) < level + 300)
            });
        let sunk = if wet || middle < 1_200 { 100_000 } else { 0 };
        (edge.max().unwrap_or(0) + sunk + far / 100, at)
    });
    judged
        .min_by_key(|(worth, _)| *worth)
        .map_or(near, |(_, at)| at)
}

fn millimetres(at: Vector2i) -> Vec2 {
    Vec2 { x: at.x, y: at.y }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::weather::View;
    use core_sim::herds::apart;
    use core_sim::planet::sky::Sky;
    use core_sim::planet::{basins_near, DEPTH_MM};
    use core_sim::vitals::{Cause, DAWN, NIGHT};
    use core_sim::wild::{Grade, Home, Rouser, Why};

    fn sow(ground: &Ground<WorldMap>, square: u32) -> Vec<Plant> {
        forage::sow(ground, &Lakes::shared(ground.map()), square)
    }

    fn born_at(ground: &Ground<WorldMap>, home: Vec2) -> Life {
        let config = WildConfig {
            home,
            mercy: true,
            ..WildConfig::default()
        };
        let country = Country::new(1);
        Life::new(
            Wild::new(config),
            Springs::read(ground.map()),
            home,
            &country,
        )
    }

    /// Ce que l'écran compare à des nombres : ils sont écrits ici une seconde fois, exprès.
    #[test]
    fn the_screen_reads_the_numbers_it_was_told() {
        let roused = [Rouser::Beast, Rouser::Cold].map(|by| code_of(WildEvent::Roused { by }));
        assert_eq!(roused, [(26, 0, None), (26, 1, None)]);
        assert_eq!(code_of(WildEvent::Dawn { day: 7 }), (10, 7, None));
        let (cause, by) = (Cause::Beast, Some(3));
        let spared = code_of(WildEvent::Spared { cause, by });
        assert_eq!(spared, (11, cause as i64, by));
        let homes = [Home::Quiet, Home::Near, Home::Far];
        assert_eq!(homes.map(|home| home as i64), [0, 1, 2]);
        assert_eq!(foretold(None), (-1, 0));
        let told = |heat, why| foretold(Some(Outlook { heat, why }));
        assert_eq!(told(FULL, Why::Nothing), (Grade::Quiet as i64, 0));
        let causes = [Why::Soaked, Why::Numb, Why::Rain, Why::ColdPlace, Why::Late];
        for (rank, why) in causes.into_iter().enumerate() {
            let rank = rank as i64 + 1;
            assert_eq!((told(1, why), told(0, why)), ((1, rank), (2, rank)));
        }
    }

    /// L'eau gardée est celle d'une lecture neuve, d'une place à l'autre et d'une bouche à l'autre ; un
    /// corps immobile ne relit rien.
    #[test]
    fn the_kept_water_is_the_water_a_new_reading_finds() {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        let fresh = |at: Vec2, reach: i32| Springs::read(ground.map()).at_hand(ground, at, reach);
        let births = ground.map().birthplaces();
        let mut life = born_at(ground, births[0].1);
        let country = Country::new(1);
        let look = |life: &Life, at: Vec2| {
            let mut s = Senses {
                player: at,
                ..Senses::default()
            };
            life.look_around(ground, &country, &mut s);
            s.water
        };
        let mouth = |life: &Life| life.wild.vitals().body().mouth_reach();
        let small = mouth(&life);
        let long = WildConfig {
            body: Body {
                senses: Some(creature_core::Senses {
                    mouth_reach_mm: 4_000,
                    ..Default::default()
                }),
                ..Body::default()
            },
            ..WildConfig::default()
        };
        let large = long.body.mouth_reach();
        assert!(large > small + 2_000);

        let springs = Springs::read(ground.map());
        let mut pools = (births.iter()).flat_map(|(_, at)| basins_near(ground, *at, 300_000));
        let pool = pools
            .find(|pool| springs.at_hand(ground, pool.at, small) == Some(Water::Fresh))
            .unwrap();
        let east = |k: i32| Vec2 {
            x: pool.at.x + k * 500,
            ..pool.at
        };
        // Au bord : hors de portée d'une petite bouche, pas d'une longue.
        let edge = (1..400).map(east).find(|at| {
            springs.at_hand(ground, *at, small).is_none()
                && springs.at_hand(ground, *at, large).is_some()
        });
        let sea = (0..WIDTH_MM / 48_000)
            .map(|k| Vec2 {
                x: k * 48_000,
                y: DEPTH_MM / 2,
            })
            .find(|at| springs.at_hand(ground, *at, small) == Some(Water::Salt));
        let dry = (1..400)
            .map(|k| east(k * 20))
            .find(|at| springs.at_hand(ground, *at, large).is_none());
        let [edge, sea, dry] = [edge, sea, dry].map(Option::unwrap);

        // La dernière place est la première de la bouche suivante : seule la portée change.
        let walk = [edge, pool.at, pool.at, sea, dry, sea, pool.at, dry, edge];
        for reach in [small, large] {
            if reach == large {
                life.wild = Wild::new(long.clone());
            }
            assert_eq!(mouth(&life), reach);
            for at in walk {
                assert_eq!(look(&life, at), fresh(at, reach), "{at:?}, {reach} mm");
            }
        }

        // Une réponse fausse glissée à la place de la vraie : immobile, c'est elle qui sort.
        life.sip.set(Some((edge, large, Some(Water::Foul))));
        assert_eq!(look(&life, edge), Some(Water::Foul));
        assert_eq!(look(&life, dry), None);
        assert_eq!(look(&life, edge), fresh(edge, large));
    }

    /// Dans un pays vieux, la trêve est au premier matin de la vie, relue des jours plus tard aussi.
    #[test]
    fn the_quiet_of_birth_is_on_the_first_morning_of_the_life() {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        let home = ground.landing(ground.map().birthplaces()[0].1);
        let config = WildConfig {
            home,
            ..WildConfig::default()
        };
        let quiet = |wild: Wild, land: &Land| {
            Life::new(wild, Springs::read(ground.map()), home, &land.country).births[0].moment
        };
        let mut land = Land::new(Country::from_day(1, 9));
        land.country.force_time(NIGHT);
        let mut wild = land.settle(None, || Wild::new(config.clone()));
        assert!(quiet(wild.clone(), &land) == Moment::of(10, 0));
        land.country.force_time(DAWN - 1);
        land.tick(&mut wild, &Senses::default());
        assert_eq!((land.country.clock().day(), wild.day()), (11, 2));
        assert!(quiet(wild, &land) == Moment::of(10, 0));
    }

    /// La vie lit son ciel à son heure et avec sa naissance, décalage compris ; et le lire, même des jours
    /// plus loin, ne change ni la vie ni ses octets.
    #[test]
    fn the_weather_ahead_is_the_one_of_the_rule_and_leaves_the_life_alone() {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        let map = ground.map();
        let sky = Sky::shared(map);
        let (mut spared, mut rains) = (0, 0);
        for (_, near) in map.birthplaces() {
            let home = ground.landing(near);
            let (mut read, mut left) = (born_at(ground, home), born_at(ground, home));
            let [mut here, mut there] = [(); 2].map(|()| Land::new(Country::new(1)));
            let births = [Birth {
                at: home,
                moment: Moment::of(1, 0),
            }];
            for step in 0..240u32 {
                let mut s = Senses {
                    player: home,
                    ..Senses::default()
                };
                read.look_around(ground, &here.country, &mut s);
                let mut twin = s;
                let view = View {
                    map,
                    sky: &sky,
                    births: &read.births,
                };
                // Les trois premières minutes, puis au-delà : la trêve, et sa fin.
                let lead = i64::from(step) * 5;
                let then = Moment::of(1, step).after(lead * i64::from(TICK_HZ));
                let (weather, soil) = view.read(home, later(moment(&here.country), lead));
                assert_eq!(weather, sky.weather(map, home, then, &births));
                assert_eq!(soil, sky.soil(map, home, then, &births));
                if lead < 180 {
                    assert_eq!(weather.rain + weather.snowfall, 0);
                }
                let free = sky.weather(map, home, then, &[]);
                spared += i32::from(free.rain > weather.rain);
                rains += i32::from(weather.rain > 0);
                read.step(&mut here, &mut s);
                left.step(&mut there, &mut twin);
                assert_eq!(s, twin);
            }
            assert_eq!(read.wild, left.wild);
            assert_eq!(read.wild.save(), left.wild.save());
            assert_eq!(here.country, there.country);
        }
        assert!(rains > 0 && spared > 0, "{rains} rains, {spared} spared");
    }

    /// Deux vies jumelles vont de plante en plante, puis à l'eau, l'action tenue. Après chaque pas,
    /// l'une ne relit que le repas ; l'autre relit tout, comme avant.
    #[test]
    fn reading_only_the_meal_again_changes_nothing() {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        let home = ground.landing(ground.map().birthplaces()[1].1);
        let life = || {
            let near = forage::squares_around(home, 200_000).into_iter();
            let mut life = born_at(ground, home);
            life.squares = near.map(|k| (k, sow(ground, k))).collect();
            life
        };
        let (mut new, mut old) = (life(), life());
        // Un pays chacune : l'une ne mange pas les plantes de l'autre.
        let [mut here, mut there] = [(); 2].map(|()| Land::new(Country::new(1)));
        let plants = new.squares.values().flatten().take(12);
        let mut stops: Vec<Vec2> = plants.map(|plant| plant.at).collect();
        let water = new.springs.nearest(ground, home, 8_000_000);
        // L'eau d'abord : les baies désaltèrent.
        stops.insert(0, water.expect("fresh water").1);
        let (mut ate, mut emptied, mut drank) = (0, 0, 0);
        for at in stops {
            // De zéro à dix pas par image.
            for frame in 0..80 {
                let seen = Senses {
                    player: at,
                    acting: true,
                    fall: 40 * (frame % 3),
                    ..Senses::default()
                };
                let (mut a, mut b) = (seen, seen);
                new.look_around(ground, &here.country, &mut a);
                old.look_around(ground, &there.country, &mut b);
                for _ in 0..frame % 11 {
                    new.step(&mut here, &mut a);
                    there.tick(&mut old.wild, &b);
                    b.fall = 0;
                    old.look_around(ground, &there.country, &mut b);
                    assert_eq!(a, b);
                }
                let events = new.wild.drain_events();
                assert_eq!(events, old.wild.drain_events());
                for event in events {
                    match event {
                        WildEvent::Ate { .. } => ate += 1,
                        WildEvent::Emptied { .. } => emptied += 1,
                        WildEvent::Drank => drank += 1,
                        _ => {}
                    }
                }
            }
        }
        assert_eq!((new.wild, here.country), (old.wild, there.country));
        assert!(
            ate > 20 && emptied > 5 && drank > 0,
            "{ate} bites, {emptied} plants emptied, {drank} sips"
        );
    }

    /// Une vie à un kilomètre de son gîte, devant une carcasse qu'elle digère.
    fn at_a_carcass() -> (Life, Land, Senses) {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        let home = ground.landing(ground.map().birthplaces()[1].1);
        let config = WildConfig {
            home,
            body: Body {
                senses: Some(creature_core::Senses {
                    diet: Some(creature_core::Diet::Omnivore),
                    ..creature_core::Senses::default()
                }),
                ..Body::default()
            },
            ..WildConfig::default()
        };
        let land = Land::new(Country::new(1));
        let springs = Springs::read(ground.map());
        let mut life = Life::new(Wild::new(config), springs, home, &land.country);
        life.carcass = Some(900);
        let mut s = Senses {
            player: Vec2 {
                x: home.x + 1_000_000,
                ..home
            },
            warmth: 200,
            ..Senses::default()
        };
        life.find_meal(&land.country, &mut s);
        life.last = Some(s);
        (life, land, s)
    }

    #[test]
    fn a_grip_holds_until_the_body_cannot() {
        let (mut life, mut land, s) = at_a_carcass();
        let acting = Senses { acting: true, ..s };
        for _ in 0..90 {
            let before = life.hurt();
            life.step(&mut land, &mut { acting });
            assert!(!life.must_let_go(&acting, &land.country, before));
        }
        // Tenir la touche ne nourrit pas : seule une prise qui cède le fait.
        let ate = |life: &mut Life| {
            let events = life.wild.drain_events();
            let ate = |e: &&WildEvent| matches!(e, WildEvent::Ate { kind: FLESH });
            events.iter().filter(ate).count()
        };
        assert_eq!(ate(&mut life), 0);
        assert!(life.wild.feed_flesh(300_000));
        assert_eq!(ate(&mut life), 1);

        let calm = life.hurt();
        let country = &land.country;
        let lets_go = |s: Senses| life.must_let_go(&s, country, calm);
        let berry = Meal {
            kind: 0,
            food: 1,
            water: 1,
            plant: None,
        };
        for (why, s) in [
            (
                "a hop",
                Senses {
                    airborne: true,
                    ..s
                },
            ),
            ("a flight", Senses { flying: true, ..s }),
            ("a dive", Senses { under: true, ..s }),
            (
                "afloat",
                Senses {
                    swimming: true,
                    ..s
                },
            ),
            (
                "a berry",
                Senses {
                    meal: Some(berry),
                    ..s
                },
            ),
            ("no carcass", Senses { meal: None, ..s }),
        ] {
            assert!(lets_go(s), "{why}");
        }
        assert!(!lets_go(s));
        // De jour, on mange aussi à son gîte.
        let home = life.wild.den();
        assert!(!lets_go(Senses { player: home, ..s }));
    }

    #[test]
    fn a_blow_a_death_and_sleep_end_the_grip() {
        let blow = Blow { species: 2, gap: 0 };
        let struck = |life: &mut Life, land: &mut Land, mut s: Senses| {
            let before = life.hurt();
            life.wild.strike(blow);
            life.step(land, &mut s);
            life.must_let_go(&s, &land.country, before)
        };
        let (mut life, mut land, s) = at_a_carcass();
        assert!(struck(&mut life, &mut land, s), "the first wound");
        let before = life.hurt();
        life.step(&mut land, &mut { s });
        let still = life.must_let_go(&s, &land.country, before);
        assert!(!still, "a wound from before does not count");
        // Le second coup tue ; la première mort est rattrapée, sans plaie neuve, si la vie l'offre.
        for _ in 0..120 {
            life.step(&mut land, &mut { s });
        }
        assert!(struck(&mut life, &mut land, s), "the second blow");

        let (mut life, mut land, mut s) = at_a_carcass();
        s.player = life.wild.den();
        s.acting = true;
        land.country.force_time(clock_at(2.0));
        for _ in 0..90 {
            life.step(&mut land, &mut s);
        }
        assert!(life.wild.resting());
        let calm = life.hurt();
        assert!(life.must_let_go(&s, &land.country, calm), "asleep");
    }

    #[test]
    fn only_a_bite_that_leaves_ends_the_respite() {
        let (mut life, land, s) = at_a_carcass();
        // Une vie reposée ailleurs a son répit.
        life.wild.resettle();
        life.last = Some(s);
        let respite = life.wild.respite();
        assert!(respite > 0);
        assert_eq!(life.provoke(&land.country, false), None, "too early");
        assert_eq!(life.wild.respite(), respite);
        life.last = Some(Senses { flying: true, ..s });
        assert_eq!(life.provoke(&land.country, true), None, "in flight");
        assert_eq!(life.wild.respite(), respite);
        life.last = None;
        assert_eq!(life.provoke(&land.country, true), None, "no tick yet");
        life.last = Some(s);
        assert!(life.wild.prey(&s, &land.country, 0).sheltered);
        assert_eq!(life.provoke(&land.country, true), Some([false; 2]));
        assert_eq!(life.wild.respite(), 0);
    }

    #[test]
    fn the_nearer_of_a_plant_and_a_carcass_is_offered() {
        let (mut life, land, mut s) = at_a_carcass();
        let berry = Plant {
            id: 1,
            kind: 0,
            at: Vec2 {
                x: s.player.x + 400,
                ..s.player
            },
        };
        let square = forage::squares_around(s.player, 0)[0];
        life.squares.insert(square, vec![berry]);
        let mut kind = |far| {
            life.carcass = far;
            life.find_meal(&land.country, &mut s);
            s.meal.map(|meal| meal.kind)
        };
        assert_eq!(kind(None), Some(0));
        assert_eq!(kind(Some(900)), Some(0));
        assert_eq!(kind(Some(200)), Some(FLESH));
        // Une prise en cours vaut zéro : aucune plante ne la fait lâcher.
        assert_eq!(kind(Some(0)), Some(FLESH));
    }

    /// Ce que le fil rend pour ce carré, attendu.
    fn wait_for(sower: &mut Sower, square: u32) -> Vec<Plant> {
        while sower.owes(square) {
            if let Some(plants) = sower.take(square) {
                return plants;
            }
            std::thread::yield_now();
        }
        panic!("square {square}: the thread is gone");
    }

    #[test]
    fn the_thread_sows_what_a_direct_call_sows() {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        // Cent carrés autour de chacun des deux premiers lieux de naissance.
        let places = ground.map().birthplaces();
        let squares: Vec<u32> = (places.iter().take(2))
            .flat_map(|(_, near)| {
                let near = forage::squares_around(ground.landing(*near), 300_000);
                near.into_iter().take(100)
            })
            .collect();
        assert_eq!(squares.len(), 200);
        let mut sower = Sower::new(1);
        sower.ask(squares.iter().copied());
        let mut count = 0;
        for square in &squares {
            let plants = wait_for(&mut sower, *square);
            assert_eq!(plants, sow(ground, *square), "square {square}");
            assert!(!sower.owes(*square));
            count += plants.len();
        }
        assert!(count > 100, "{count} plants");

        // Une liste neuve jette l'ancienne, même déjà rendue par le fil.
        sower.ask(squares.iter().copied());
        wait_for(&mut sower, squares[50]);
        sower.ask([squares[1]]);
        assert!(!sower.owes(squares[0]) && sower.take(squares[0]).is_none());
        assert_eq!(wait_for(&mut sower, squares[1]), sow(ground, squares[1]));
        assert!(sower.ready.is_empty());
    }

    /// La recherche sur le fil rend ce que rend un appel direct ; une neuve jette l'ancienne, et les
    /// carrés demandés entre-temps se sèment.
    #[test]
    fn the_thread_finds_the_water_a_direct_call_finds() {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        let springs = Springs::read(ground.map());
        // En mer, là où l'on nage, la côte à moins d'un kilomètre.
        let adrift = (0..WIDTH_MM / 48_000)
            .map(|k| Vec2 {
                x: k * 48_000,
                y: DEPTH_MM / 2,
            })
            .filter(|at| springs.at_hand(ground, *at, 0) == Some(Water::Salt));
        let coast = |at: &Vec2| {
            springs
                .shore(ground, *at, 1_000_000)
                .is_some_and(|s| s.0 > 0)
        };
        let adrift = adrift.step_by(5).find(coast).unwrap();
        let mut sower = Sower::new(1);
        for (_, home) in ground.map().birthplaces().into_iter().take(4) {
            let far = Vec2 {
                x: home.x + 900_000,
                ..home
            };
            assert!(sower.seek(Quest::Water, Seek::new(far, 4_000_000)));
            assert!(sower.seek(Quest::Water, Seek::new(home, 4_000_000)));
            assert!(sower.seek(Quest::Shore, Seek::ashore(adrift, 1_000_000)));
            let square = forage::squares_around(home, 0)[0];
            sower.ask([square]);
            assert_eq!(wait_for(&mut sower, square), sow(ground, square));
            let found = answer_of(&mut sower, Quest::Water);
            let direct = springs.nearest(ground, home, 4_000_000);
            assert_eq!(found, Answer::Here(direct));
            let direct = springs.shore(ground, adrift, 1_000_000);
            assert_eq!(answer_of(&mut sower, Quest::Shore), Answer::Here(direct));
            assert_eq!(sower.answer(Quest::Water), Answer::Soon);
        }
    }

    /// Attend la fin de la recherche, une minute au plus.
    fn answer_of(sower: &mut Sower, quest: Quest) -> Answer {
        let since = std::time::Instant::now();
        loop {
            let answer = sower.answer(quest);
            if answer != Answer::Soon {
                return answer;
            }
            assert!(since.elapsed().as_secs() < 60, "no answer");
            std::thread::yield_now();
        }
    }

    /// Un fil mort le dit, et la recherche suivante part sur un fil neuf.
    #[test]
    fn a_dead_thread_says_so_and_the_next_search_answers() {
        const SEED: u64 = 910_011;
        let world = slot(SEED);
        // Un monde que personne n'a calculé : le fil s'arrête sans rien chercher.
        let mut held = Some(Sower::new(SEED));
        let dead = held.as_mut().unwrap();
        dead.seek(Quest::Water, Seek::new(Vec2::default(), 1_000_000));
        assert_eq!(answer_of(dead, Quest::Water), Answer::Never);
        while !dead.is_dead() {
            std::thread::yield_now();
        }
        let ground = world.get_or_init(|| Ground::world(1));
        let home = ground.map().birthplaces()[0].1;
        let fresh = sower_of(&mut held, SEED);
        assert!(fresh.seek(Quest::Water, Seek::new(home, 4_000_000)));
        let springs = Springs::read(ground.map());
        let direct = springs.nearest(ground, home, 4_000_000);
        assert_eq!(answer_of(fresh, Quest::Water), Answer::Here(direct));
    }

    /// Aucun gîte dans une vasque : le corps posé à côté, ou dedans, `flattest` choisit plus loin.
    #[test]
    fn no_den_is_laid_in_a_basin() {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        let births = ground.map().birthplaces();
        let mut asked = 0;
        for (_, birth) in births.into_iter().take(6) {
            let pools = basins_near(ground, birth, 300_000).into_iter();
            // Au ras de la mer, `flattest` n'a parfois que de mauvaises places.
            let pools = pools.filter(|pool| pool.level_mm > 4_000).take(4);
            for (basin, turn) in pools.flat_map(|pool| (0..8u16).map(move |k| (pool, k * 8_192))) {
                // Sept, dix et treize mètres : les premiers pas de `flattest` tombent dans l'eau.
                for far in [0, 7_000, 10_000, 13_000] {
                    let by = Vec2 { x: far, y: 0 }.rotated(turn);
                    let near = on_map(Vec2 {
                        x: basin.at.x + by.x,
                        y: basin.at.y + by.y,
                    });
                    let den = flattest(ground, near);
                    let gap = apart(on_map(den), basin.at).length() - basin.radius_mm;
                    assert!(gap > 4_000, "{basin:?}, depuis {near:?} : {gap} mm");
                    asked += 1;
                }
            }
        }
        assert!(asked > 100, "{asked}");
    }

    #[test]
    fn without_its_thread_a_square_is_sown_on_the_spot() {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        let home = ground.landing(ground.map().birthplaces()[0].1);
        let squares = forage::squares_around(home, 90_000);
        // Un monde que personne n'a calculé : le fil s'arrête sans rien rendre.
        let mut sower = Sower::new(910_010);
        sower.ask(squares.iter().copied());
        for square in squares {
            let plants = loop {
                if let Some(plants) = plants_of(Some(&mut sower), ground, square) {
                    break plants;
                }
                std::thread::yield_now();
            };
            assert_eq!(plants, sow(ground, square));
        }
        assert!(sower.asked.is_empty());
    }
}
