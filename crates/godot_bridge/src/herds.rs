//! Les troupeaux du monde ouvert (spec 018, `docs/systemes/troupeaux.md`) pour Godot : quelles
//! bêtes vivent autour du joueur, leur corps, et ce que chacune veut faire. La règle
//! (`core_sim::herds`) rend une intention ; Godot mène le corps par son `Walker` et rend sa place
//! réelle (`moved`). Les places passent en millimètres entiers du monde.

use std::collections::BTreeMap;
use std::sync::mpsc::{channel, Receiver, Sender, TryRecvError};
use std::sync::Arc;
use std::thread::JoinHandle;

use core_sim::fauna::{births, gap_at, province_at, provinces, Fauna, Temperament};
use core_sim::herds::{
    squares_around, Beast, Build, Group, Herds, Load, Player, Sowing, Terrain, MOST, SIDE_MM,
};
use core_sim::planet::grid::CELL_MM;
use core_sim::planet::height::Ground;
use core_sim::planet::{cell_at, WorldMap, DEPTH_MM, WIDTH_MM};
use core_sim::shore::{Gait, Temper};
use core_sim::Vec2;
use creature_core::{decode, Capabilities};
use creature_mesh::fauna::{Silhouette, SpeciesTraits};
use creature_mesh::species::{Climate, Habitat, Reference, Species};
use godot::prelude::*;

use crate::fauna::{species_dictionary, standing_species};
use crate::one_world::{slot, Slot};
use crate::world_ground::{Seen, WorldGround};

/// Cran du joueur et allure de la partie : le ruban n'en donne pas encore.
const RUNG: u32 = 0;
const TEMPER: Temper = Temper::Brisk;

/// Allures du joueur, en mm/s.
#[derive(Clone, Copy)]
struct Paces {
    walk: i32,
    cruise: i32,
}

impl Paces {
    /// Le bruit de `Shore::noise`, sans ce qui dépend de la rive (jour, creusement).
    fn noise_mm(self, speed: i32, crouching: bool) -> i32 {
        Gait::at(speed, self.walk, self.cruise, false).noise(crouching)
    }
}

/// Pas de l'origine de Godot (mm), et tour du monde.
const STEP_MM: i64 = 1_536_000;
const TURN_MM: i64 = WIDTH_MM as i64;

/// Le niveau de l'eau, lu sur la carte et retenu par case le temps d'un pas.
struct Water<'a> {
    map: &'a WorldMap,
    known: BTreeMap<usize, i32>,
    last: Option<(usize, i32)>,
}

impl<'a> Water<'a> {
    fn new(map: &'a WorldMap) -> Self {
        Self {
            map,
            known: BTreeMap::new(),
            last: None,
        }
    }

    /// Le plus haut lac de la case et de ses huit voisines, ou la mer. L'eau dessinée déborde un peu
    /// de ses cases : mieux vaut éviter une bande de rive en trop.
    fn level_mm(&mut self, x: i64, y: i64) -> i32 {
        let at = Vec2 {
            x: x.rem_euclid(TURN_MM) as i32,
            y: y.clamp(0, i64::from(DEPTH_MM) - 1) as i32,
        };
        let cell = cell_at(at);
        if let Some((_, level)) = self.last.filter(|(last, _)| *last == cell) {
            return level;
        }
        let level = *self.known.entry(cell).or_insert_with(|| {
            // `cell_at` ramène l'est à l'ouest, et garde la dernière rangée aux pôles.
            let near = (0..9).filter_map(|k| {
                self.map.lake_level_mm(cell_at(Vec2 {
                    x: at.x + (k % 3 - 1) * CELL_MM,
                    y: at.y + (k / 3 - 1) * CELL_MM,
                }))
            });
            near.fold(0, i32::max)
        });
        self.last = Some((cell, level));
        level
    }
}

/// Le sol du ruban, lu dans les morceaux déjà posés autour du joueur : recalculer une hauteur
/// (`Ground::height_mm`) prend 7 µs, et une fuite en lit des milliers. L'eau : la mer, au niveau 0,
/// et les lacs de la carte.
struct Laid<'a> {
    seen: Seen<'a>,
    water: Water<'a>,
    /// Origine de la lecture : le pas le plus proche du joueur.
    origin: [i64; 2],
}

impl<'a> Laid<'a> {
    fn around(ground: &'a WorldGround, map: &'a WorldMap, player: Vec2) -> Self {
        let step = [player.x, player.y].map(|v| (i64::from(v) + STEP_MM / 2).div_euclid(STEP_MM));
        Self {
            seen: ground.seen_from(step.map(|v| v as i32)),
            water: Water::new(map),
            origin: step.map(|v| v * STEP_MM),
        }
    }
}

impl Terrain for Laid<'_> {
    fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        // Le joueur peut être à plusieurs tours vers l'est : la même place, au plus près de lui.
        let dx = (x - self.origin[0] + TURN_MM / 2).rem_euclid(TURN_MM) - TURN_MM / 2;
        let [dx, dy] = [dx, y - self.origin[1]].map(|v| v as f32 / 1_000.0);
        (self.seen.height(dx, dy) * 1_000.0).round() as i32
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        self.water.level_mm(x, y) - self.height_mm(x, y)
    }
}

/// Un fil qui répond aux demandes, une à une. Le fil principal prend les réponses sans attendre ;
/// seule la destruction attend celle en cours : la bibliothèque ne doit pas partir sous le fil.
struct Hand<A, B> {
    ask: Option<Sender<A>>,
    made: Receiver<B>,
    thread: Option<JoinHandle<()>>,
}

impl<A: Send + 'static, B: Send + 'static> Hand<A, B> {
    fn new(name: &str, work: impl Fn(A) -> B + Send + 'static) -> Option<Self> {
        let (ask, asked) = channel();
        let (tell, made) = channel();
        let run = move || {
            for what in asked {
                if tell.send(work(what)).is_err() {
                    return;
                }
            }
        };
        let thread = std::thread::Builder::new().name(name.into()).spawn(run);
        Some(Self {
            ask: Some(ask),
            made,
            thread: Some(thread.ok()?),
        })
    }

    /// Faux si le fil n'est plus là.
    fn ask(&self, what: A) -> bool {
        self.ask.as_ref().is_some_and(|ask| ask.send(what).is_ok())
    }
}

impl<A, B> Drop for Hand<A, B> {
    fn drop(&mut self) {
        self.ask = None;
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

/// Le semis sur un fil, un carré en vol au plus. Un carré prend de 0,3 à 1 ms, mais près d'un lac dont
/// la nappe n'est pas prête il l'attend, jusqu'à 1,6 s. `Sowing::sow` est pure : le même carré rend
/// le même groupe, seul l'instant où il est posé change. Sans fil, tout se fait dans l'appel.
struct Sower {
    sowing: Arc<Sowing>,
    hand: Option<Hand<u32, Option<Group>>>,
    /// Le carré en vol ; faux : son groupe sera jeté.
    flight: Option<(u32, bool)>,
}

impl Sower {
    /// `world` : la place du monde semé, que le fil garde.
    fn new(sowing: Sowing, world: Option<Arc<Slot>>) -> Self {
        let sowing = Arc::new(sowing);
        let hand = world.and_then(|world| {
            let sowing = Arc::clone(&sowing);
            Hand::new("semis des betes", move |square| {
                world.get().and_then(|ground| sowing.sow(ground, square))
            })
        });
        Self {
            sowing,
            hand,
            flight: None,
        }
    }

    /// Le carré demandé et son groupe, s'ils sont prêts et toujours voulus.
    fn take(&mut self) -> Option<(u32, Option<Group>)> {
        let (square, wanted) = self.flight?;
        let group = match self.hand.as_ref()?.made.try_recv() {
            Ok(group) => group,
            Err(TryRecvError::Empty) => return None,
            Err(TryRecvError::Disconnected) => {
                (self.hand, self.flight) = (None, None);
                return None;
            }
        };
        self.flight = None;
        wanted.then_some((square, group))
    }

    /// Demande un carré quand aucun n'est en vol. Rend son groupe tout de suite s'il n'y a pas de fil.
    fn send(&mut self, ground: &Ground<WorldMap>, square: u32) -> Option<Option<Group>> {
        if self.hand.as_ref().is_some_and(|hand| hand.ask(square)) {
            self.flight = Some((square, true));
            return None;
        }
        Some(self.sowing.sow(ground, square))
    }

    /// Le joueur ou la faune ont changé : ce qui est en vol ne sera pas posé.
    fn forget(&mut self) {
        if let Some((_, wanted)) = &mut self.flight {
            *wanted = false;
        }
    }
}

/// La faune de la partie, ses corps déjà tirés et ses groupes.
struct World {
    fauna: Arc<Fauna>,
    player: Reference,
    paces: Paces,
    /// Demi-longueur de son corps, en mm.
    radius_mm: i32,
    bodies: BTreeMap<u32, Option<Species>>,
    /// Le fil qui tire les corps, et l'espèce en cours.
    drawer: Option<Hand<u32, Option<Species>>>,
    drawing: Option<u32>,
    sower: Sower,
    herds: Herds,
    /// Pour les preuves : seules les espèces paisibles sont posées.
    peaceful: bool,
}

impl World {
    /// `shared` : la place de `ground`, pour le fil du semis ; sans elle, on sème dans l'appel.
    fn new(
        seed: u64,
        ground: &Ground<WorldMap>,
        shared: Option<Arc<Slot>>,
        site: &str,
        player: &[u8],
        peaceful: bool,
    ) -> Option<Self> {
        let map = ground.map();
        let (_, birth) = births(map).into_iter().find(|(key, _)| *key == site)?;
        let (_, near) = (map.birthplaces().into_iter()).find(|(key, _)| *key == site)?;
        let player = decode(player).ok()?;
        let able = Capabilities::of(&player).ground;
        let fauna = Arc::new(Fauna::draw(seed, &provinces(map), birth)?);
        let sowing = Sowing::new(&fauna).around_birth(ground, ground.landing(near));
        let reference = Reference::of(&player);
        let kinds = Arc::clone(&fauna);
        Some(Self {
            radius_mm: Silhouette::of(&player).length / 2,
            player: reference,
            paces: Paces {
                walk: able.walk_mm_s as i32,
                cruise: able.cruise_mm_s as i32,
            },
            bodies: BTreeMap::new(),
            drawer: Hand::new("corps des betes", move |number| {
                draw(&kinds, &reference, number)
            }),
            drawing: None,
            sower: Sower::new(sowing, shared),
            herds: Herds::new(&fauna, RUNG, TEMPER, Load::default()),
            peaceful,
            fauna,
        })
    }

    /// Une espèce qui fuit ou s'approche en paix.
    fn is_peaceful(&self, number: u32) -> bool {
        let species = self.fauna.species.get(number as usize);
        species
            .is_some_and(|s| matches!(s.temperament, Temperament::Fearful | Temperament::Sociable))
    }

    /// Ce qu'un carré porte ici : son groupe et ses remplaçants (règle 23) ; avec `peaceful`, les
    /// paisibles seulement, dans le même ordre.
    fn allowed(&self, mut group: Group) -> Option<Group> {
        if !self.peaceful {
            return Some(group);
        }
        let mut others = std::mem::take(&mut group.instead);
        others.retain(|g| self.is_peaceful(g.species));
        if !self.is_peaceful(group.species) {
            if others.is_empty() {
                return None;
            }
            group = others.remove(0);
        }
        group.instead = others;
        Some(group)
    }

    /// Pose un carré semé, avec ce que la partie en admet.
    fn lay(&mut self, square: u32, group: Option<Group>) {
        let group = group.and_then(|group| self.allowed(group));
        self.herds.lay(square, group);
    }

    /// Pose le carré prêt, puis demande le plus proche qui manque : un par image au plus.
    fn sow(&mut self, ground: &Ground<WorldMap>, players: &[Player]) {
        if let Some((square, group)) = self.sower.take() {
            self.lay(square, group);
        }
        if self.sower.flight.is_some() {
            return;
        }
        if let Some(square) = self.herds.lacking(players).first().copied() {
            if let Some(group) = self.sower.send(ground, square) {
                self.lay(square, group);
            }
        }
    }

    /// Le corps de cette espèce est-il tiré, ou connu pour ne pas exister ? Sinon son tirage part sur
    /// le fil, un à la fois.
    fn is_drawn(&mut self, number: u32) -> bool {
        if let (Some(hand), Some(drawing)) = (&self.drawer, self.drawing) {
            match hand.made.try_recv() {
                Ok(made) => {
                    self.bodies.entry(drawing).or_insert(made);
                    self.drawing = None;
                }
                Err(TryRecvError::Empty) => {}
                Err(TryRecvError::Disconnected) => (self.drawer, self.drawing) = (None, None),
            }
        }
        if self.bodies.contains_key(&number) {
            return true;
        }
        if self.drawing.is_some() {
            return false;
        }
        if self.drawer.as_ref().is_some_and(|hand| hand.ask(number)) {
            self.drawing = Some(number);
            return false;
        }
        // Sans fil, `body` le tirera dans l'appel.
        true
    }

    /// Le corps d'une espèce ; le tire dans l'appel si `is_drawn` ne l'a pas fait.
    fn body(&mut self, number: u32) -> Option<&Species> {
        let (fauna, player) = (&self.fauna, &self.player);
        let made = (self.bodies.entry(number)).or_insert_with(|| draw(fauna, player, number));
        made.as_ref()
    }

    fn build(&mut self, number: u32) -> Option<Build> {
        let body = self.body(number)?;
        let able = Capabilities::of(&body.recipe).ground;
        Some(Build {
            leg: able.leg_length_mm as f32 / 1_000.0,
            sprint: able.sprint_mm_s as f32 / 1_000.0,
            radius: body.size.length as f32 / 2_000.0,
        })
    }
}

/// Le corps d'une espèce face au joueur de départ ; `None` si aucune graine ne tient.
fn draw(fauna: &Fauna, player: &Reference, number: u32) -> Option<Species> {
    let s = fauna.species.get(number as usize)?;
    let gap = gap_at(fauna.seed, s, RUNG);
    let from = s.traits(gap, player.mass_g);
    // Sans `..` : un trait ajouté aux règles ne passe pas inaperçu.
    let core_sim::fauna::SpeciesTraits {
        size,
        speed,
        defence,
        tempo,
        flesh,
        light,
    } = from;
    let traits = SpeciesTraits {
        size,
        speed,
        defence,
        tempo,
        flesh,
        light,
    };
    let climate = Climate {
        habitat: Habitat::from_code(s.habitat)?,
        fat: s.fat,
        fur: s.fur,
        limbs: s.limbs,
    };
    let mut made = standing_species(s.body_seed, &traits, climate, gap, player)?;
    made.number = number;
    Some(made)
}

/// La faune qui vit autour du joueur, dans le monde de `ground`.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct HerdSim {
    base: Base<RefCounted>,
    ground: Option<Gd<WorldGround>>,
    world: Option<World>,
    prey: Prey,
}

/// L'état du joueur qui change la conduite des bêtes (`HerdSim.set_prey`).
#[derive(Clone, Copy, Default)]
struct Prey {
    sheltered: bool,
    wounded: bool,
    night: bool,
}

#[godot_api]
impl HerdSim {
    /// Tire la faune de la partie sur la carte de `ground`, qui doit être prête. `site` : le lieu de
    /// naissance (`low_streets`…). `player` : la recette du joueur au départ, dont dépend la taille
    /// des espèces. `peaceful` : aucune espèce qui attaque, pour les preuves. Faux si l'un manque ; il
    /// n'y a alors aucune bête. Prend jusqu'à 90 ms : pendant le chargement.
    #[func]
    fn open(
        &mut self,
        ground: Gd<WorldGround>,
        seed: i64,
        site: GString,
        player: PackedByteArray,
        peaceful: bool,
    ) -> bool {
        self.world = (ground.bind().known()).and_then(|known| {
            let shared = slot(seed as u64);
            let same = shared.get().is_some_and(|own| std::ptr::eq(own, known));
            World::new(
                seed as u64,
                known,
                same.then_some(shared),
                &site.to_string(),
                player.as_slice(),
                peaceful,
            )
        });
        self.ground = Some(ground);
        self.world.is_some()
    }

    /// Jour de partie, à partir de 1 : à l'ouverture, puis à chaque aube. Les espèces fortes
    /// reviennent près de la naissance après le troisième.
    #[func]
    fn set_day(&mut self, day: i64) {
        if let (Some(world), Ok(day)) = (&mut self.world, u32::try_from(day)) {
            world.herds.set_day(day);
        }
    }

    /// Les espèces dont il faut bâtir le corps, la plus proche du joueur d'abord.
    #[func]
    fn wanted(&self, player: Vector2i) -> PackedInt32Array {
        let wanted = self.world.iter().flat_map(|w| w.herds.wanted(&at(player)));
        wanted.map(|number| number as i32).collect()
    }

    /// Les espèces encore à portée : un corps bâti d'une autre peut se rendre par `disembody`.
    #[func]
    fn in_reach(&self, player: Vector2i) -> PackedInt32Array {
        let near = self
            .world
            .iter()
            .flat_map(|w| w.herds.in_reach(&at(player)));
        near.map(|number| number as i32).collect()
    }

    /// Le corps de cette espèce est rendu : ses bêtes s'endorment au pas suivant.
    #[func]
    fn disembody(&mut self, species: i64) {
        if let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) {
            world.herds.disembody(number);
        }
    }

    /// Le joueur vient d'être posé ailleurs : ses environs peuvent s'éveiller même tout près.
    #[func]
    fn arrive(&mut self) {
        if let Some(world) = &mut self.world {
            world.sower.forget();
            world.herds.arrive();
        }
    }

    /// Le joueur est à l'abri dans un gîte, blessé, et il fait nuit : dit aux bêtes à chaque `step`,
    /// jusqu'au prochain appel. Tout est faux au départ.
    #[func]
    fn set_prey(&mut self, sheltered: bool, wounded: bool, night: bool) {
        self.prey = Prey {
            sheltered,
            wounded,
            night,
        };
    }

    /// Nombre d'espèces de la faune de la partie, numérotées à partir de 0. Pour le debug.
    #[func]
    fn species_count(&self) -> i64 {
        self.world
            .as_ref()
            .map_or(0, |w| w.fauna.species.len() as i64)
    }

    /// Debug : pose un groupe de `count` bêtes (1 à 8) de cette espèce autour de `at`, à la place du
    /// groupe du carré. Il s'éveille quand son corps est bâti (`wanted`, puis `embody`). Faux sans
    /// faune ou pour une espèce inconnue.
    #[func]
    fn summon(&mut self, species: i64, at: Vector2i, count: i64) -> bool {
        let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) else {
            return false;
        };
        if number as usize >= world.fauna.species.len() {
            return false;
        }
        let middle = place(at);
        let square = squares_around(middle, 0).first().map(|(_, square)| *square);
        let Some(square) = square else {
            return false;
        };
        let count = count.clamp(1, i64::from(MOST)) as i32;
        let places = (0..count).map(|k| Vec2 {
            x: (middle.x + (k % 3 - 1) * 2_500).rem_euclid(WIDTH_MM),
            y: middle.y + (k / 3) * 2_500,
        });
        world.sower.forget();
        world.herds.summon(Group {
            id: square,
            species: number,
            seed: u64::from(square) << 8 | u64::from(number),
            at: middle,
            places: places.collect(),
            instead: Vec::new(),
            sheltered: false,
            stays: true,
        });
        true
    }

    /// Vrai quand `body` et `embody` répondent sans calcul : le corps de cette espèce est tiré, ou l'on
    /// sait qu'elle n'en a pas. Sinon lance le tirage sur un fil (2 à 130 ms), un à la fois : à
    /// redemander à l'image suivante.
    #[func]
    fn body_ready(&mut self, species: i64) -> bool {
        match (&mut self.world, u32::try_from(species)) {
            (Some(world), Ok(number)) => world.is_drawn(number),
            _ => true,
        }
    }

    /// Le corps d'une espèce, aux clés de `FaunaSim.species`, avec `diet` (0 broute, 1 petite proie,
    /// 2 chasse, 3 charogne, 4 de tout) et `temperament` (0 craintive, 1 territoriale, 2 chasseuse,
    /// 3 sociable) et `gap`, son écart, de -2 à 2. Vide si elle n'en a pas.
    #[func]
    fn body(&mut self, species: i64) -> VarDictionary {
        let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) else {
            return VarDictionary::new();
        };
        let (seed, known) = (world.fauna.seed, world.fauna.species.get(number as usize));
        let nature = known.map(|s| (s.diet, s.temperament, gap_at(seed, s, RUNG)));
        let (Some((diet, temperament, gap)), Some(body)) = (nature, world.body(number)) else {
            return VarDictionary::new();
        };
        let mut out = species_dictionary(body);
        out.set("diet", diet as i64);
        out.set("temperament", temperament as i64);
        out.set("gap", i64::from(gap));
        out
    }

    /// La peau de cette espèce est prête : ses bêtes peuvent s'éveiller.
    #[func]
    fn embody(&mut self, species: i64) {
        let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) else {
            return;
        };
        if let Some(build) = world.build(number) {
            world.herds.embody(number, build);
        }
    }

    /// Place réelle d'une bête, à rendre avant chaque pas. Cap en radians, vitesse en m/s.
    #[func]
    fn moved(&mut self, id: i64, at: Vector2i, heading: f64, speed: f64) {
        if let Some(world) = &mut self.world {
            let (heading, speed) = (heading as f32, speed as f32);
            world.herds.moved(id as u32, place(at), heading, speed);
        }
    }

    /// Un pas. `speed` (m/s), `crouching` et `in_water` : ce que le joueur laisse percevoir. Une fiche
    /// par bête éveillée : `id` (stable), `group`, `species`, `seed`, `at` (où poser son corps quand elle
    /// apparaît), `heading` (cap voulu, donné même à l'arrêt), `pace` (allure voulue, de 0 à 1, en
    /// part de sa pointe), `posture` (0 broute, 1 guette, 2 marche, 3 fuit, 4 menace, 5 charge,
    /// 6 chasse), `strikes` (son coup porte, à ce pas seulement), `wary` (elle regarde le joueur parce
    /// qu'elle l'a perçu ; faux quand elle lève la tête d'elle-même) et, si elle regarde quelque chose,
    /// `gaze` (sa place). Une bête absente s'est endormie.
    #[func]
    fn step(
        &mut self,
        delta: f64,
        player: Vector2i,
        speed: f64,
        crouching: bool,
        in_water: bool,
    ) -> Array<VarDictionary> {
        let (Some(ground), Some(world)) = (&self.ground, &mut self.world) else {
            return Array::new();
        };
        let ground = ground.bind();
        let Some(known) = ground.known() else {
            return Array::new();
        };
        let players = [Player {
            at: place(player),
            radius_mm: world.radius_mm,
            noise_mm: world.paces.noise_mm((speed * 1_000.0) as i32, crouching),
            in_water,
            sheltered: self.prey.sheltered,
            wounded: self.prey.wounded,
            night: self.prey.night,
            ..Player::default()
        }];
        world.sow(known, &players);
        let mut terrain = Laid::around(&ground, known.map(), players[0].at);
        let beasts = world.herds.step(delta as f32, &players, &mut terrain);
        beasts.iter().map(told).collect()
    }

    /// Pour les preuves : ne garde que l'espèce paisible de la province de `near`, et rend la place
    /// de son groupe le plus proche. Zéro s'il n'y en a pas à `rings` carrés de 128 m à la ronde.
    /// Les corps sont à redonner par `embody`.
    #[func]
    fn show_only_peaceful(&mut self, near: Vector2i, rings: i64) -> Vector2i {
        let (Some(ground), Some(world)) = (&self.ground, &mut self.world) else {
            return Vector2i::ZERO;
        };
        let ground = ground.bind();
        let near = place(near);
        let rings = rings.clamp(0, i64::from(i32::MAX / SIDE_MM)) as i32;
        let found = ground.known().and_then(|known| {
            let sowing = &world.sower.sowing;
            let species = sowing.peaceful(province_at(near))?;
            sowing.nearest(known, species, near, rings)
        });
        let Some(group) = found else {
            return Vector2i::ZERO;
        };
        let load = Load {
            only: Some(group.species),
            ..Load::default()
        };
        world.sower.forget();
        world.herds = Herds::new(&world.fauna, RUNG, TEMPER, load);
        Vector2i::new(group.at.x, group.at.y)
    }
}

/// Le joueur, pour ce qui ne dépend que de sa place.
fn at(player: Vector2i) -> [Player; 1] {
    [Player {
        at: place(player),
        ..Player::default()
    }]
}

fn place(at: Vector2i) -> Vec2 {
    Vec2 { x: at.x, y: at.y }
}

fn told(b: &Beast) -> VarDictionary {
    let mut out = vdict! {
        "id" => i64::from(b.id),
        "group" => i64::from(b.group),
        "species" => i64::from(b.species),
        "seed" => b.seed as i64,
        "at" => Vector2i::new(b.at.x, b.at.y),
        "heading" => b.heading,
        "pace" => b.pace,
        "posture" => b.posture as i64,
        "strikes" => b.strikes,
        "wary" => b.wary,
    };
    if let Some(gaze) = b.gaze {
        out.set("gaze", Vector2i::new(gaze.x, gaze.y));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use core_sim::herds::apart;
    use core_sim::planet::center_of;
    use core_sim::planet::grid::CELLS;

    /// Un monde ouvert comme en jeu : le sol partagé, et un corps d'exemple pour joueur.
    fn open(seed: u64) -> (Arc<Slot>, World) {
        let shared = slot(seed);
        let ground = shared.get_or_init(|| Ground::world(seed));
        let site = births(ground.map())[0].0;
        let recipes = creature_mesh::samples::all().expect("samples");
        let player = creature_core::encode(&recipes[0]);
        let own = Some(Arc::clone(&shared));
        let world = World::new(seed, ground, own, site, &player, false).expect("a fauna");
        (shared, world)
    }

    fn spin<T>(mut ready: impl FnMut() -> Option<T>) -> T {
        let start = std::time::Instant::now();
        loop {
            if let Some(found) = ready() {
                return found;
            }
            assert!(start.elapsed().as_secs() < 120, "the thread never answered");
            std::thread::yield_now();
        }
    }

    #[test]
    fn the_threads_make_what_a_direct_call_makes() {
        compare_threads(1..=1);
    }

    #[test]
    #[ignore = "trois planètes, long"]
    fn the_threads_make_what_a_direct_call_makes_on_three_seeds() {
        compare_threads(1..=3);
    }

    fn compare_threads(seeds: std::ops::RangeInclusive<u64>) {
        for seed in seeds {
            let (shared, mut world) = open(seed);
            let ground = shared.get().expect("a world");
            let map = ground.map();
            let near = map.birthplaces()[0].1;
            let far = Vec2 {
                x: near.x,
                y: DEPTH_MM / 2,
            };
            let mut squares = squares_around(near, 500_000);
            squares.extend(squares_around(far, 500_000));
            let mut groups = 0;
            for (_, square) in squares {
                assert!(world.sower.send(ground, square).is_none(), "no thread");
                let (which, group) = spin(|| world.sower.take());
                assert_eq!(which, square);
                assert_eq!(group, world.sower.sowing.sow(ground, square));
                groups += usize::from(group.is_some());
            }
            assert!(groups > 10, "seed {seed}: {groups} groups");
            for number in 0..world.fauna.species.len() as u32 {
                spin(|| world.is_drawn(number).then_some(()));
                assert!(world.bodies.contains_key(&number), "drawn in the call");
                let direct = draw(&world.fauna, &world.player, number);
                // Chaque champ du corps, recette comprise.
                assert_eq!(
                    format!("{:?}", world.body(number)),
                    format!("{:?}", direct.as_ref())
                );
            }
        }
    }

    #[test]
    fn a_square_in_flight_is_dropped_after_a_journey() {
        let (shared, mut world) = open(1);
        let ground = shared.get().expect("a world");
        let square = squares_around(ground.map().birthplaces()[0].1, 0)[0].1;
        assert!(world.sower.send(ground, square).is_none());
        world.sower.forget();
        spin(|| {
            assert!(world.sower.take().is_none(), "a stale group came back");
            world.sower.flight.is_none().then_some(())
        });
    }

    #[test]
    fn a_lake_is_deep_and_dry_land_is_not() {
        let ground = Ground::world(1);
        let map = ground.map();
        let mut water = Water::new(map);
        let mut depth = |cell: usize| {
            let [x, y] = [center_of(cell).x, center_of(cell).y].map(i64::from);
            // Un tour plus loin, c'est la même place.
            let level = water.level_mm(x + TURN_MM, y);
            assert_eq!(level, water.level_mm(x, y));
            level - ground.height_mm(x, y)
        };
        let lakes: Vec<usize> = (0..CELLS)
            .filter(|cell| map.lake_level_mm(*cell).is_some())
            .collect();
        let deepest = lakes.iter().map(|cell| depth(*cell)).max();
        assert!(deepest > Some(2_000), "{deepest:?}");
        // À 5 km au moins de tout lac, bien au-dessus de la mer : au sec.
        let dry = (0..CELLS).step_by(97).find(|cell| {
            let far = |lake: &usize| apart(center_of(*cell), center_of(*lake)).length();
            let at = center_of(*cell);
            ground.height_mm(at.x.into(), at.y.into()) > 5_000
                && lakes.iter().all(|lake| far(lake) > 5_000_000)
        });
        assert!(depth(dry.expect("dry land")) < -5_000);
        // De part et d'autre de la couture, et aux deux bords : la même règle, sans déborder.
        for (x, y) in [(0, 0), (TURN_MM - 1, i64::from(DEPTH_MM) - 1), (-1, -1)] {
            assert!(Water::new(map).level_mm(x, y) >= 0);
        }
        let seam = lakes.iter().map(|cell| center_of(*cell));
        for at in seam.filter(|at| at.x < CELL_MM) {
            let level = map.lake_level_mm(cell_at(at)).unwrap_or(0);
            assert!(Water::new(map).level_mm(-1, at.y.into()) >= level);
        }
    }

    #[test]
    #[ignore = "mesure, à lancer avec --release --nocapture"]
    fn water_cost() {
        let ground = Ground::world(1);
        let map = ground.map();
        let lake = (0..CELLS).find(|cell| map.lake_level_mm(*cell).is_some());
        let at = center_of(lake.expect("a lake"));
        // Un pas de fuite au pire : 1 050 lectures sur 60 m autour du groupe, cache vide.
        let start = std::time::Instant::now();
        let mut sum = 0_i64;
        for _ in 0..1_000 {
            let mut water = Water::new(std::hint::black_box(map));
            for k in 0..1_050_i64 {
                let (x, y) = ((k * 7_919) % 120_000, (k * 104_729) % 120_000);
                let place = [i64::from(at.x) + x - 60_000, i64::from(at.y) + y - 60_000];
                sum += i64::from(water.level_mm(place[0], place[1]));
            }
        }
        println!(
            "{:?} par pas de 1 050 lectures ({sum})",
            start.elapsed() / 1_000
        );
    }

    #[test]
    fn the_player_is_heard_as_on_the_shore() {
        let paces = Paces {
            walk: 1_500,
            cruise: 4_000,
        };
        let heard = [0, 1_500, 3_000, 6_000].map(|v| paces.noise_mm(v, false));
        assert_eq!(heard, [4_000, 8_000, 14_000, 25_000]);
        assert_eq!(paces.noise_mm(1_500, true), 2_000);
    }
}
