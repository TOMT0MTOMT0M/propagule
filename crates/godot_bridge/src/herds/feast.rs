//! La morsure et le repas sur une carcasse (spec 054, annexe, § 3 et 5), côté pont : les tables et les
//! bouches données à la règle, la prise du joueur, ses fins lues une fois, les carcasses pour l'écran.
//! La règle est dans `core_sim::hunt`. Page : `docs/systemes/troupeaux.md`.

use std::collections::BTreeMap;
use std::sync::Arc;

use core_sim::fauna::Diet;
use core_sim::herds::{apart, Body, Herds, Terrain, PLAYER};
use core_sim::hunt::grip::GIVE_UP;
use core_sim::hunt::{
    Carcass, Eater, End, Fate, Feeder, Found, Grip, Hunt, Outcome, Place, Which, Why,
};
use core_sim::slope::TUNING;
use core_sim::vitals::{self, FLESH};
use core_sim::Vec2;
use creature_mesh::species::Cover;
use godot::prelude::*;

use super::{HerdSim, Laid};
use crate::creature::{Carrion, CreatureBody};

/// Au-delà, aucune gueule n'atteint une carcasse (mm) : le plus grand corps couché, et le plus long cou.
const AROUND_MM: i32 = 40_000;
/// Ce que le sol monte encore entre les deux (m), comme `hunt::STEP`.
const STEP: f32 = 0.3;
/// Fins et repas gardés pour qui ne les lit pas : les derniers.
const MOST_ENDS: usize = 64;
const MOST_MEALS: usize = 8;

/// Les régimes d'une bête qui prennent la chair. La seule liste, à remplacer par celle de `core_sim::herds`
/// quand les mangeuses entrent.
fn eats_flesh(diet: Diet) -> bool {
    matches!(diet, Diet::Hunter | Diet::Scavenger | Diet::Omnivore)
}

/// La même place, dans le tour du joueur : l'est rejoint l'ouest.
fn beside(player: Vec2, at: Vec2) -> Vec2 {
    let by = apart(player, at);
    Vec2 {
        x: player.x.saturating_add(by.x),
        y: at.y,
    }
}

/// Le vide, en hauteur, entre ce corps debout et un sol à l'altitude `bed` (m), à `far` mètres de lui. Comme
/// `hunt::rise` : une pente où l'on marche ne sépare personne, une corniche si.
fn rise(body: &Body, bed: f32, far: f32) -> f32 {
    let shape = body.shape();
    let tall = shape.tall.max(0.0);
    let space = |feet: f32, bed: f32| feet.max(bed) - (feet + tall).min(bed);
    let up = bed - (shape.feet - shape.lift);
    let walked = far * TUNING.limit.to_radians().tan();
    let ledge = up.signum() * (up.abs() - walked).max(0.0);
    space(shape.feet, bed).min(space(shape.lift, ledge))
}

/// Une fin, avec ce que le son en lit : l'espèce, la place et les masses, tant que la règle les connaît.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Told {
    end: End,
    eater_g: u64,
    carcass: Option<(Carcass, u64)>,
}

/// Une espèce : son corps, et si elle mange de la chair.
struct Kind {
    body: Carrion,
    eats: bool,
}

/// Ce que le pont garde entre deux images. Un `Herds` neuf oublie tout : [`Feast::renew`].
#[derive(Default)]
pub(super) struct Feast {
    kinds: BTreeMap<u32, Kind>,
    player: Option<Carrion>,
    /// Le joueur, tel que [`Bodies::part`](core_sim::herds::Bodies) l'a reçu à cette image.
    me: Option<Body>,
    /// Sa dernière place connue.
    at: Vec2,
    /// Dernière prise finie et lue, par mangeur : ses prises se suivent, leur numéro croît.
    read: BTreeMap<u32, u32>,
    ends: Vec<Told>,
    /// Repas du joueur, en millionièmes, pas encore donnés à sa vie.
    meals: Vec<u32>,
    /// Temps passé à vouloir manger sans qu'aucune place ne vienne, en µs.
    waited: u32,
    /// Ce que la liste des carcasses montrait, et combien de fois elle a changé.
    shown: Option<(u32, Vec<Vec2>)>,
    changes: u32,
}

impl Feast {
    fn set_kind(&mut self, herds: &mut Herds, species: u32, body: Carrion, eats: bool) -> bool {
        let kind = Kind { body, eats };
        let sound = give(herds, species, &kind);
        self.kinds.insert(species, kind);
        sound
    }

    fn set_player(&mut self, herds: Option<&mut Herds>, body: Carrion) {
        if let Some(herds) = herds {
            give_player(herds, &body);
        }
        self.player = Some(body);
    }

    /// Une autre faune : les numéros d'espèce ne désignent plus les mêmes bêtes.
    pub(super) fn forget_kinds(&mut self) {
        self.kinds.clear();
    }

    /// Ces bêtes sont neuves : elles reçoivent tous les corps connus, et rien d'avant ne compte plus.
    pub(super) fn renew(&mut self, herds: &mut Herds) {
        for (species, kind) in &self.kinds {
            give(herds, *species, kind);
        }
        if let Some(body) = &self.player {
            give_player(herds, body);
        }
        self.read.clear();
        self.ends.clear();
        self.meals.clear();
        (self.waited, self.shown) = (0, None);
    }

    /// Les corps de l'image, avant [`Herds::step`].
    pub(super) fn meet(&mut self, bodies: &[Body]) {
        self.me = bodies.iter().find(|body| body.id == PLAYER).copied();
        if let Some(me) = &self.me {
            self.at = me.at;
        }
    }

    /// Les fins de ce pas, après [`Herds::step`] : chacune une seule fois, même relue.
    pub(super) fn gather(&mut self, herds: &Herds) {
        for end in herds.ends() {
            self.take(herds, *end);
        }
        let extra = |len: usize, most| len.saturating_sub(most);
        self.ends.drain(..extra(self.ends.len(), MOST_ENDS));
        self.meals.drain(..extra(self.meals.len(), MOST_MEALS));
    }

    /// Une prise qui cède nourrit, même si elle n'a laissé aucune bouchée à montrer (`rank` absent).
    fn take(&mut self, herds: &Herds, end: End) {
        let last = self.read.entry(end.eater).or_default();
        if end.grip_no <= *last {
            return;
        }
        *last = end.grip_no;
        if let (PLAYER, Fate::Gave { meal_ppm, .. }) = (end.eater, end.fate) {
            self.meals.push(meal_ppm);
        }
        self.ends.push(Told {
            end,
            eater_g: self.mass_g(herds, end.eater),
            carcass: lying(herds.hunt(), end.on),
        });
    }

    fn mass_g(&self, herds: &Herds, eater: u32) -> u64 {
        if eater == PLAYER {
            return self.player.as_ref().map_or(0, |body| body.mass_g);
        }
        let kind = herds
            .species_of(eater)
            .and_then(|species| self.kinds.get(&species));
        kind.map_or(0, |kind| kind.body.mass_g)
    }

    /// Le joueur, en mangeur. Rien sans corps à cette image, sans bouche, ou en vol.
    fn eater(&self, hunt: &Hunt) -> Option<Eater> {
        let me = self.me.filter(|me| !me.aloft)?;
        hunt.eater(&me.shape(), 0)
    }

    /// Rien de trop haut ni de trop bas entre le joueur et cette carcasse : la règle, elle, lit à plat.
    fn is_level(&self, carcass: &Carcass, terrain: &mut impl Terrain) -> bool {
        let Some(me) = &self.me else {
            return false;
        };
        let bed = terrain.height_mm(carcass.at.x.into(), carcass.at.y.into());
        rise(
            me,
            bed as f32 / 1_000.0,
            far_mm(me.at, carcass.at) as f32 / 1_000.0,
        ) <= STEP
    }

    /// La carcasse qui reste à manger pour le joueur, et vrai s'il peut y prendre d'ici : celle à portée
    /// d'abord, sinon la plus proche à `within_mm`. Jamais une trop haut ou trop bas, ni sans place.
    fn nearest(
        &self,
        hunt: &Hunt,
        within_mm: i32,
        terrain: &mut impl Terrain,
    ) -> Option<(Found, bool)> {
        let eater = self.eater(hunt)?;
        let close = |c: &&Carcass| far_mm(self.at, c.at) <= i64::from(within_mm.max(0));
        let fits: Vec<Which> = (hunt.carcasses().filter(close))
            .filter(|c| hunt.has_place(&eater, c.which()))
            .filter(|c| self.is_level(c, terrain))
            .map(Carcass::which)
            .collect();
        let find = |reached: bool| {
            hunt.nearest_flesh(self.at, within_mm, |c| {
                let on = c.which();
                fits.contains(&on) && (!reached || hunt.is_in_reach(&eater, on))
            })
        };
        let here = find(true).map(|found| (found, true));
        here.or_else(|| Some((find(false)?, false)))
    }

    /// De combien de millimètres le joueur est du repas à proposer ; 0 dès qu'il tient sa prise. Rien s'il a
    /// trop attendu une place : il faut relâcher la touche.
    fn offer(&self, hunt: &Hunt, terrain: &mut impl Terrain) -> Option<i32> {
        if hunt.grip_of(PLAYER).is_some() {
            return Some(0);
        }
        if self.waited >= GIVE_UP {
            return None;
        }
        let (found, _) = (self.nearest(hunt, AROUND_MM, terrain)).filter(|(_, here)| *here)?;
        let gap = hunt.edge_gap(self.at, found.carcass.which())?;
        Some((gap.max(0.0) * 1_000.0) as i32)
    }

    /// Le temps d'attendre une place ([`GIVE_UP`]), mâcher et avaler non comptés. `acting` : la touche est
    /// tenue ; `eating` : elle sert à manger cette chair.
    fn wait(&mut self, hunt: &Hunt, delta: f64, acting: bool, eating: bool) {
        if !acting || hunt.grip_of(PLAYER).is_some() {
            self.waited = 0;
        } else if eating && hunt.can_grip(PLAYER) {
            let step = (delta.clamp(0.0, 1.0) * 1e6) as u32;
            self.waited = self.waited.saturating_add(step);
        }
    }

    /// Le joueur prend. 0 : rien n'est parti, et aucune fin ne viendra.
    fn grip(&self, hunt: &mut Hunt, on: Which, place: Place, terrain: &mut impl Terrain) -> u32 {
        let Some(eater) = self.eater(hunt) else {
            return 0;
        };
        if let Some((carcass, _)) = lying(hunt, on) {
            if !self.is_level(&carcass, terrain) {
                return 0;
            }
        }
        hunt.grip(&eater, on, place)
    }

    /// Combien de fois la liste des carcasses a changé : une morte de plus ou de moins, sa chair, sa place
    /// dans le tour du joueur, des bêtes neuves. Ne revient jamais en arrière.
    fn shelf(&mut self, hunt: &Hunt) -> u32 {
        let places = hunt.carcasses().map(|c| beside(self.at, c.at)).collect();
        let now = Some((hunt.flesh_count(), places));
        if self.shown != now {
            self.shown = now;
            self.changes += 1;
        }
        self.changes
    }
}

/// Donne cette espèce à la règle. Faux si elle n'a pas de table, ou si la règle la refuse.
fn give(herds: &mut Herds, species: u32, kind: &Kind) -> bool {
    let feeder = feeder(herds, &kind.body, kind.eats);
    let table = kind.body.flesh.clone();
    let known = table.is_some();
    herds.hunt_mut().set_species(species, feeder, table) && known
}

fn give_player(herds: &mut Herds, body: &Carrion) {
    let gut = vitals::Body {
        senses: Some(body.senses),
        ..vitals::Body::default()
    };
    let feeder = feeder(herds, body, gut.digests(FLESH));
    herds.hunt_mut().set_player(PLAYER, feeder);
}

fn feeder(herds: &Herds, body: &Carrion, eats: bool) -> Feeder {
    Feeder::new(herds, body.mouth, body.mass_g, body.hip_mm, eats)
}

/// Écailles et plaques : toute la peau de la table est épaisse.
fn harden(body: &mut Carrion) {
    if let Some(table) = &mut body.flesh {
        let table = Arc::make_mut(table);
        table.bones.iter_mut().for_each(|bone| bone.thick = true);
    }
}

fn far_mm(a: Vec2, b: Vec2) -> i64 {
    apart(a, b).dist_sq(Vec2::default()).isqrt()
}

/// Cette carcasse, et sa chair de départ en grammes.
fn lying(hunt: &Hunt, on: Which) -> Option<(Carcass, u64)> {
    let carcass = hunt.carcasses().find(|c| c.which() == on)?;
    Some((*carcass, hunt.flesh(on)?.start_g()))
}

fn which(id: i64, day: i64) -> Option<Which> {
    Some(Which {
        id: u32::try_from(id).ok()?,
        day: u32::try_from(day).ok()?,
    })
}

/// La place que Godot rend. `None` : un nombre hors de ses bornes.
fn place_of([bone, along, turn]: [i64; 3], at: [i32; 3], way: [i32; 3]) -> Option<Place> {
    let [x, y, z] = at.map(|v| i16::try_from(v).ok());
    let [a, b, c] = way.map(|v| i8::try_from(v).ok());
    Some(Place {
        bone: bone.try_into().ok()?,
        along_pm: along.try_into().ok()?,
        turn_pm: u16::try_from(turn).ok().filter(|turn| *turn < 1_000)?,
        at_mm: [x?, y?, z?],
        way: [a?, b?, c?],
    })
}

fn read_place(told: &VarDictionary) -> Option<Place> {
    let whole = |key: &str| told.get(key)?.try_to::<i64>().ok();
    let three = |key: &str| {
        let v = told.get(key)?.try_to::<Vector3i>().ok()?;
        Some([v.x, v.y, v.z])
    };
    place_of(
        [whole("bone")?, whole("along_pm")?, whole("turn_pm")?],
        three("at_mm")?,
        three("way").unwrap_or_default(),
    )
}

fn write_place(out: &mut VarDictionary, place: &Place) {
    let three = |v: [i32; 3]| Vector3i::new(v[0], v[1], v[2]);
    out.set("bone", i64::from(place.bone));
    out.set("along_pm", i64::from(place.along_pm));
    out.set("turn_pm", i64::from(place.turn_pm));
    out.set("at_mm", three(place.at_mm.map(i32::from)));
    out.set("way", three(place.way.map(i32::from)));
}

fn aimed(found: Result<Place, Why>) -> VarDictionary {
    let mut out = vdict! { "why" => found.err().map_or(-1, |why| why as i64) };
    if let Ok(place) = found {
        write_place(&mut out, &place);
    }
    out
}

fn on_screen(at: Vec2) -> Vector2i {
    Vector2i::new(at.x, at.y)
}

/// Où et qui, pour une carcasse : ce que partagent une prise, une fin et la liste.
fn write_carcass(out: &mut VarDictionary, player: Vec2, carcass: &Carcass, start_g: u64) {
    out.set("species", i64::from(carcass.species));
    out.set("at", on_screen(beside(player, carcass.at)));
    out.set("carcass_g", start_g as i64);
}

fn write_which(out: &mut VarDictionary, on: Which) {
    out.set("id", i64::from(on.id));
    out.set("day", i64::from(on.day));
}

impl Feast {
    fn told_grip(&self, herds: &Herds, grip: &Grip) -> VarDictionary {
        let mut out = vdict! {
            "eater" => i64::from(grip.eater),
            "grip_no" => i64::from(grip.grip_no),
            "tug" => i64::from(grip.tug),
            "tugs" => i64::from(grip.tugs),
            "pull_pm" => i64::from(grip.pull_pm),
            "layer" => grip.layer as i64,
            "thick" => grip.thick,
            "wide_mm" => i64::from(grip.wide_mm),
            "long_mm" => i64::from(grip.long_mm),
            "mouth" => i64::from(grip.mouth.code()),
            "eater_g" => self.mass_g(herds, grip.eater) as i64,
        };
        write_which(&mut out, grip.on);
        write_place(&mut out, &grip.place);
        if let Some((carcass, start_g)) = lying(herds.hunt(), grip.on) {
            write_carcass(&mut out, self.at, &carcass, start_g);
        }
        out
    }

    fn told_end(&self, told: &Told) -> VarDictionary {
        let end = &told.end;
        let (gave, rank, torn_mm, grams, meal_ppm, why) = match end.fate {
            Fate::Gave {
                rank,
                torn_mm,
                grams,
                meal_ppm,
            } => (true, rank, torn_mm, grams, meal_ppm, -1),
            Fate::LetGo { mark, why } => (false, mark, 0, 0, 0, why as i64),
        };
        let mut out = vdict! {
            "eater" => i64::from(end.eater),
            "grip_no" => i64::from(end.grip_no),
            "refused" => end.is_refusal(),
            "gave" => gave,
            "rank" => rank.map_or(-1, i64::from),
            "why" => why,
            "tug" => i64::from(end.tug),
            "tugs" => i64::from(end.tugs),
            "layer" => end.layer as i64,
            "thick" => end.thick,
            "wide_mm" => i64::from(end.wide_mm),
            "long_mm" => i64::from(end.long_mm),
            "mouth" => i64::from(end.mouth.code()),
            "torn_mm" => i64::from(torn_mm),
            "grams" => grams as i64,
            "meal_ppm" => i64::from(meal_ppm),
            "eater_g" => told.eater_g as i64,
        };
        write_which(&mut out, end.on);
        write_place(&mut out, &end.place);
        if let Some((carcass, start_g)) = &told.carcass {
            write_carcass(&mut out, self.at, carcass, *start_g);
        }
        out
    }

    fn told_carcass(&self, hunt: &Hunt, carcass: &Carcass) -> VarDictionary {
        let on = carcass.which();
        let flesh = hunt.flesh(on);
        let mut out = vdict! {
            "heading" => f64::from(carcass.heading_mrad) / 1_000.0,
            "side" => i64::from(carcass.side),
            "seed" => carcass.seed as i64,
            "left_pm" => i64::from(hunt.left_pm(on)),
            "count" => flesh.map_or(0, |flesh| i64::from(flesh.count())),
        };
        write_which(&mut out, on);
        let start_g = flesh.map_or(carcass.grams, |flesh| flesh.start_g());
        write_carcass(&mut out, self.at, carcass, start_g);
        let lean = flesh.map_or(&[][..], |flesh| flesh.lean_pm());
        let lean: PackedInt32Array = lean.iter().map(|v| i32::from(*v)).collect();
        out.set("lean_pm", &lean);
        let bites = flesh.map_or(&[][..], |flesh| flesh.mouthfuls());
        let bites: Array<VarDictionary> = (bites.iter())
            .map(|bite| {
                let mut out = vdict! {
                    "wide_mm" => i64::from(bite.wide_mm),
                    "long_mm" => i64::from(bite.long_mm),
                    "tear_mm" => i64::from(bite.tear_mm),
                    "deep_mm" => i64::from(bite.deep_mm),
                    "mouth" => i64::from(bite.mouth.code()),
                    "layer" => bite.layer as i64,
                    "grip_no" => i64::from(bite.grip_no),
                };
                write_place(&mut out, &bite.place);
                out
            })
            .collect();
        out.set("bites", &bites);
        out
    }
}

/// Ce que `WildSim` lit et change de Rust à Rust ([`HerdSim`] n'appelle jamais `WildSim`).
impl HerdSim {
    /// Le repas de chair à proposer, par sa distance en millimètres.
    pub(crate) fn flesh_at_hand(&self) -> Option<i32> {
        self.over_ground(|herds, feast, terrain| feast.offer(herds.hunt(), terrain))?
    }

    /// Les prises du joueur qui ont cédé depuis le dernier appel, en millionièmes de repas.
    pub(crate) fn take_meals(&mut self) -> Vec<u32> {
        std::mem::take(&mut self.feast.meals)
    }

    /// Le joueur lâche sa prise, s'il en a une.
    pub(crate) fn drop_grip(&mut self) -> bool {
        (self.world.as_mut()).is_some_and(|world| world.herds.hunt_mut().let_go(PLAYER))
    }

    pub(crate) fn wait_for_place(&mut self, delta: f64, acting: bool, eating: bool) {
        if let Some(world) = &self.world {
            self.feast.wait(world.herds.hunt(), delta, acting, eating);
        }
    }

    /// Sa gueule est prête à mordre.
    pub(crate) fn is_ready(&self) -> bool {
        let world = self.world.as_ref();
        world.is_some_and(|world| world.herds.can_bite(PLAYER))
    }

    /// Le répit vient de finir : les bêtes le savent dans cette image. `wounded` : blessé ou boiteux, comme
    /// `set_prey` le reçoit d'`open_life.gd`.
    pub(crate) fn see_prey(&mut self, sheltered: bool, wounded: bool) {
        (self.prey.sheltered, self.prey.wounded) = (sheltered, wounded);
    }

    /// Avec le sol posé autour du joueur. Rien sans carte, sans bêtes, ou s'il n'y a aucune carcasse.
    fn over_ground<T>(&self, read: impl FnOnce(&Herds, &Feast, &mut Laid) -> T) -> Option<T> {
        let (ground, world) = (self.ground.as_ref()?.bind(), self.world.as_ref()?);
        world.herds.hunt().carcasses().next()?;
        let map = ground.known()?.map();
        let mut terrain = Laid::around(&ground, map, self.feast.at);
        Some(read(&world.herds, &self.feast, &mut terrain))
    }

    /// Une place pour le joueur sur cette carcasse, si elle n'est ni trop haut ni trop bas.
    fn placed(
        &self,
        on: Option<Which>,
        find: impl FnOnce(&Hunt, &Eater, Which) -> Result<Place, Why>,
    ) -> VarDictionary {
        let found = self.over_ground(|herds, feast, terrain| {
            let hunt = herds.hunt();
            let on = on.ok_or(Why::Gone)?;
            let (carcass, _) = lying(hunt, on).ok_or(Why::Gone)?;
            let eater = feast.eater(hunt).ok_or(Why::Unknown)?;
            if !feast.is_level(&carcass, terrain) {
                return Err(Why::Far);
            }
            find(hunt, &eater, on)
        });
        aimed(found.unwrap_or(Err(Why::Gone)))
    }
}

/// `place` et toute place rendue : `bone`, `along_pm`, `turn_pm`, `at_mm` et `way` (`Vector3i`), du corps au
/// repos (spec 054, annexe, § 1). `at` : mm du monde, toujours dans le tour du joueur.
#[godot_api(secondary)]
impl HerdSim {
    /// La peau de cette espèce est prête : sa bouche, et la chair de ses mortes. Juste après `embody`, pendant
    /// le chargement ; `body` : une peau prise par `take_skin`, demandée avec ses niveaux. Faux si elle ne
    /// laisse rien à manger : pas de table, ou refusée.
    #[func]
    fn set_body(&mut self, species: i64, body: Gd<CreatureBody>) -> bool {
        let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) else {
            return false;
        };
        let diet = world.fauna.species.get(number as usize).map(|s| s.diet);
        let (Some(diet), Some(mut carrion)) = (diet, body.bind().carrion()) else {
            return false;
        };
        let cover = world.body(number).map(|body| body.cover);
        if matches!(cover, Some(Cover::Scales | Cover::Plates)) {
            harden(&mut carrion);
        }
        let eats = eats_flesh(diet);
        (self.feast).set_kind(&mut world.herds, number, carrion, eats)
    }

    /// Le corps du joueur : sa bouche, sa masse, sa hanche et son régime. Après chaque `take_skin` d'une peau
    /// complète ; avant ou après `open`. Faux tant que ce corps n'a qu'une ébauche.
    #[func]
    fn set_player_body(&mut self, body: Gd<CreatureBody>) -> bool {
        let Some(carrion) = body.bind().carrion() else {
            return false;
        };
        let herds = self.world.as_mut().map(|world| &mut world.herds);
        self.feast.set_player(herds, carrion);
        true
    }

    /// Une seconde morsure tue-t-elle ? Faux au départ, et après un `open`.
    #[func]
    fn set_deadly(&mut self, on: bool) {
        if let Some(world) = &mut self.world {
            world.herds.hunt_mut().set_deadly(on);
        }
    }

    /// La gueule du joueur est prête à mordre. `WildSim.provoke` le vérifie déjà.
    #[func]
    fn can_bite(&self) -> bool {
        self.is_ready()
    }

    /// Le joueur mord : juste après un `WildSim.provoke()` vrai, dans la même image. Faux si sa gueule
    /// n'est pas prête. Ce qu'elle touche vient par `bites`. Il lâche la carcasse qu'il tenait.
    #[func]
    fn bite(&mut self) -> bool {
        (self.world.as_mut()).is_some_and(|world| world.herds.bite(PLAYER))
    }

    /// Les morsures finies depuis le dernier appel : `by` (le joueur : 4294967295), `on` (-1 : rien),
    /// `species` de la mordue (-1 : rien) et `outcome` (0 manqué, 1 glisse, 2 blesse, 3 tue, 4 se débat).
    #[func]
    fn bites(&mut self) -> Array<VarDictionary> {
        let Some(world) = &mut self.world else {
            return Array::new();
        };
        let bites = world.herds.bites();
        // Le numéro d'une morte d'un autre jour peut être celui d'une vivante : la vivante d'abord, sauf
        // pour celle que ce coup vient de tuer.
        let species = |on: u32, killed: bool| {
            let alive = world.herds.species_of(on);
            let dead = || {
                let all = world.herds.hunt().carcasses();
                let own = all.filter(|c| c.id == on).max_by_key(|c| c.day);
                own.map(|c| c.species)
            };
            if killed {
                dead().or(alive)
            } else {
                alive.or_else(dead)
            }
        };
        bites
            .iter()
            .map(|bite| {
                vdict! {
                    "by" => i64::from(bite.by),
                    "on" => bite.on.map_or(-1, i64::from),
                    "species" => bite.on.and_then(|on| species(on, bite.outcome == Outcome::Killed)).map_or(-1, i64::from),
                    "outcome" => bite.outcome as i64,
                }
            })
            .collect()
    }

    /// Bouge quand `carcasses` n'est plus la même ; ne fait que croître, même après un `open`. À lire à
    /// chaque image, après `step`.
    #[func]
    fn flesh_count(&mut self) -> i64 {
        let hunt = self.world.as_ref().map(|world| world.herds.hunt());
        hunt.map_or(self.feast.changes, |hunt| self.feast.shelf(hunt))
            .into()
    }

    /// Les carcasses : `id`, `day`, `species`, `at`, `heading` (radians), `side` (flanc au sol : -1 le gauche,
    /// 1 le droit), `seed`, `carcass_g` (grammes à la mort), `left_pm`, `lean_pm` (par os ; vide sans table),
    /// `count` (bouge avec sa chair) et `bites` : une place, avec `wide_mm`, `long_mm`, `tear_mm`, `deep_mm`
    /// (0 : des dents marquées), `mouth`, `layer` et `grip_no`. Rendue telle quelle, à ne pas modifier, tant
    /// que `flesh_count` n'a pas bougé.
    #[func]
    fn carcasses(&mut self) -> Array<VarDictionary> {
        let Some(world) = &self.world else {
            return Array::new();
        };
        let hunt = world.herds.hunt();
        let count = self.feast.shelf(hunt);
        if self.carcasses.0 != count {
            let told = hunt.carcasses().map(|c| self.feast.told_carcass(hunt, c));
            self.carcasses = (count, told.collect());
        }
        self.carcasses.1.clone()
    }

    /// La carcasse que le joueur mangerait, à `within` mètres au plus ; celle à portée d'abord. `id`, `day`,
    /// `species`, `at`, `heading`, `side`, `carcass_g`, `gap` (m, de lui au bord du corps couché, négatif
    /// dessus), `in_reach` (il peut prendre d'ici), `age` (s) et `lying_mm` (douze distances, tous les 30°
    /// depuis son cap, vers sa gauche d'animal debout). Vide sans rien de mangeable : ce corps n'en prend
    /// pas, pas de table, plus de place, trop haut ou trop bas.
    #[func]
    fn nearest_flesh(&self, within: f64) -> VarDictionary {
        let within = (within.clamp(0.0, 1_000.0) * 1_000.0) as i32;
        let found = self.over_ground(|herds, feast, terrain| {
            let hunt = herds.hunt();
            let (found, in_reach) = feast.nearest(hunt, within, terrain)?;
            let carcass = &found.carcass;
            let on = carcass.which();
            let mut out = vdict! {
                "heading" => f64::from(carcass.heading_mrad) / 1_000.0,
                "side" => i64::from(carcass.side),
                "gap" => hunt.edge_gap(feast.at, on).unwrap_or(0.0),
                "in_reach" => in_reach,
                "age" => f64::from(found.age) / f64::from(core_sim::TICK_HZ),
            };
            write_which(&mut out, on);
            let start_g = hunt.flesh(on).map_or(0, |flesh| flesh.start_g());
            write_carcass(&mut out, feast.at, carcass, start_g);
            let edge: PackedInt32Array = found.lying_mm.iter().map(|v| i32::from(*v)).collect();
            out.set("lying_mm", &edge);
            Some(out)
        });
        found.flatten().unwrap_or_default()
    }

    /// Où faire descendre la gueule du joueur : la place visée, glissée si elle est vidée ou contre le sol, et
    /// son `way`, que la tête doit suivre : sur de la peau neuve, il cède vers l'os, de 40° au plus. Ne commence
    /// rien et ne regarde ni distance ni cap. Une à deux millisecondes : une fois par gueule qui descend, et
    /// toujours depuis la place visée, pas depuis celle déjà rendue. `why` à -1 et la place ; sinon la raison
    /// seule (2 trop haut ou trop bas, 3 vidée, 4 plus de carcasse, 5 corps ou table inconnus, 6 régime,
    /// 8 place).
    #[func]
    fn aim(&self, id: i64, day: i64, place: VarDictionary) -> VarDictionary {
        let place = read_place(&place).ok_or(Why::Place);
        self.placed(which(id, day), |hunt, eater, on| {
            hunt.aim(eater, on, place?)
        })
    }

    /// La place la plus charnue du côté du joueur, quand sa gueule n'en trouve pas. Comme `aim`.
    #[func]
    fn any_place(&self, id: i64, day: i64) -> VarDictionary {
        self.placed(which(id, day), Hunt::any_place)
    }

    /// Le joueur peut prendre : il a fini de mordre, de mâcher et d'avaler, et ne tient rien.
    #[func]
    fn can_grip(&self) -> bool {
        let world = self.world.as_ref();
        world.is_some_and(|world| world.herds.hunt().can_grip(PLAYER))
    }

    /// Les dents touchent, à la place de `aim` ou `any_place`. Rend le numéro de la prise ; celui de la prise
    /// en cours s'il y en a une. Un refus a aussi son numéro : il vient par `ends`, `refused` vrai. 0 : rien
    /// n'est parti, et rien ne viendra (pas de corps, place illisible, trop haut ou trop bas).
    #[func]
    fn grip(&mut self, id: i64, day: i64, place: VarDictionary) -> i64 {
        let (Some(ground), Some(world)) = (&self.ground, &mut self.world) else {
            return 0;
        };
        let (Some(on), Some(place)) = (which(id, day), read_place(&place)) else {
            return 0;
        };
        let ground = ground.bind();
        let Some(known) = ground.known() else {
            return 0;
        };
        let mut terrain = Laid::around(&ground, known.map(), self.feast.at);
        let hunt = world.herds.hunt_mut();
        self.feast.grip(hunt, on, place, &mut terrain).into()
    }

    /// Le joueur relâche la touche. Vrai s'il tenait. Blessure, mort, vol, plongée et sommeil : `WildSim`
    /// s'en charge.
    #[func]
    fn let_go(&mut self) -> bool {
        self.drop_grip()
    }

    /// Les prises en cours, de tous les mangeurs, à lire à chaque image après `step` : `eater` (le joueur :
    /// 4294967295), `grip_no`, `id` et `day` de la carcasse, la place, `tug` (à partir de 0) sur `tugs`,
    /// `pull_pm` (0 à 1000 dans l'à-coup), et, fixés au départ, `layer` (0 peau, 1 chair, 2 os), `thick`,
    /// `wide_mm`, `long_mm` et `mouth` : l'empreinte que pose la gueule, bornée par l'os, centrée sur `at_mm`,
    /// tournée comme `way`, et sa forme, au même code que dans `carcasses`. C'est la peau à étirer. Dans un creux
    /// ouvert, l'empreinte de cette gueule, pas le creux. Puis `eater_g`, `species`, `at` et `carcass_g`.
    #[func]
    fn grips(&self) -> Array<VarDictionary> {
        let grips = self.world.iter().flat_map(|world| {
            let told = |grip| self.feast.told_grip(&world.herds, &grip);
            world.herds.hunt().grips().map(told)
        });
        grips.collect()
    }

    /// Les prises finies depuis le dernier appel, une fois chacune, les 64 dernières au plus. Les clés de
    /// `grips` sans `pull_pm`, et `refused` (elle n'a jamais commencé, son empreinte est nulle : ne rien jouer),
    /// `gave` (cédé, sinon lâché), `rank` (la bouchée, ou la marque de dents ; -1 : aucune), `torn_mm` (la
    /// lanière, 0 pour un trou), `grams`, `meal_ppm` et `why` (-1 si elle a cédé ; 0 relâché, 1 mordu, 2 trop
    /// loin, 3 vidée, 4 plus de carcasse, 5 table inconnue, 6 régime, 7 il avale, 8 place). `species`, `at` et
    /// `carcass_g` manquent si la carcasse est partie. Le joueur est déjà nourri par `WildSim`.
    #[func]
    fn ends(&mut self) -> Array<VarDictionary> {
        let ends = std::mem::take(&mut self.feast.ends);
        ends.iter().map(|told| self.feast.told_end(told)).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::one_world::slot;
    use core_sim::herds::{Bodies, Load, Player};
    use core_sim::hunt::{Shape, Sight};
    use core_sim::planet::{height::Ground, WIDTH_MM};
    use core_sim::shore::Temper;
    use creature_core::carrion::{three_bones, Mouth, MouthShape};
    use creature_core::{encode, Senses};
    use creature_mesh::families;
    use std::f32::consts::PI;

    const SPECIES: u32 = 3;
    const DEAD: Which = Which { id: 8, day: 1 };
    const FRAME: f32 = 1.0 / 60.0;

    /// Un sol plat, sauf sous la carcasse : `1` mm au nord du joueur.
    struct Ledge(i32);

    impl Terrain for Ledge {
        fn height_mm(&mut self, _: i64, y: i64) -> i32 {
            5_000 + if y < SOUTH.y.into() { self.0 } else { 0 }
        }

        fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
            -self.height_mm(x, y)
        }
    }

    const SOUTH: Vec2 = Vec2 {
        x: 30_000_000,
        y: 16_001_300,
    };

    fn carrion(flesh: bool) -> Carrion {
        Carrion {
            mouth: Mouth {
                jaw_mm: 60,
                mouth_mm: 90,
                gape_mm: 36,
                shape: MouthShape::Furrow,
            },
            mass_g: 60_000,
            hip_mm: 500,
            senses: Senses {
                diet: Some(creature_core::Diet::Omnivore),
                ..Senses::default()
            },
            flesh: flesh.then(|| Arc::new(three_bones())),
        }
    }

    /// Des bêtes, sans aucune d'éveillée.
    fn herds() -> Herds {
        world().herds
    }

    fn world() -> super::super::World {
        let world = slot(1);
        let ground = world.get_or_init(|| Ground::world(1));
        let player = encode(&families::slab().unwrap());
        let world = super::super::World::new(
            1,
            ground,
            "meltwater_pool",
            &player,
            false,
            &[],
            Temper::Brisk,
        );
        world.expect("a fauna")
    }

    /// Un joueur à 1,3 m au sud d'une carcasse, tourné vers elle : son museau la touche presque.
    struct Scene {
        herds: Herds,
        feast: Feast,
        bodies: Bodies,
        me: Body,
        ledge: i32,
    }

    fn lay(herds: &mut Herds, player: Vec2) {
        let at = Vec2 {
            x: player.x.rem_euclid(WIDTH_MM),
            y: player.y - 1_300,
        };
        let carcass = Carcass {
            id: DEAD.id,
            species: SPECIES,
            seed: 7,
            at,
            heading_mrad: 0,
            side: -1,
            grams: 180_000,
            day: DEAD.day,
            by: PLAYER,
        };
        let sight = Sight {
            players: &[at],
            reach_mm: Load::default().sleep_mm,
        };
        herds.hunt_mut().lay_down(carcass, sight);
    }

    impl Scene {
        fn at(player: Vec2) -> Self {
            let mut herds = herds();
            let mut feast = Feast::default();
            feast.set_player(Some(&mut herds), carrion(false));
            assert!(feast.set_kind(&mut herds, SPECIES, carrion(true), true));
            lay(&mut herds, player);
            let me = Body {
                id: PLAYER,
                at: player,
                heading: PI,
                speed: 0.0,
                drift: [0.0; 2],
                will: [0.0; 2],
                front: 0.6,
                back: 0.6,
                girth: 0.2,
                radius: 0.6,
                feet: 5.0,
                lift: 0.0,
                tall: 0.8,
                mass: 60.0,
                leg: 0.5,
                wall: [0.0; 2],
                aloft: false,
                fixed: false,
                housed: false,
            };
            feast.meet(&[me]);
            Self {
                herds,
                feast,
                bodies: Bodies::default(),
                me,
                ledge: 0,
            }
        }

        /// Une image, comme `HerdSim.part` puis `HerdSim.step`.
        fn frame(&mut self, present: bool) {
            let bodies = if present { &[self.me][..] } else { &[] };
            self.feast.meet(bodies);
            self.bodies.part(FRAME, bodies, &mut Ledge(self.ledge));
            self.herds.see(&self.bodies);
            let player = Player {
                at: self.me.at,
                day: 1,
                ..Player::default()
            };
            (self.herds).step(FRAME, &[player], &mut Ledge(self.ledge));
            self.feast.gather(&self.herds);
        }

        fn nearest(&self) -> Option<(Found, bool)> {
            (self.feast).nearest(self.herds.hunt(), 10_000, &mut Ledge(self.ledge))
        }

        fn grip(&mut self) -> u32 {
            let hunt = self.herds.hunt_mut();
            let eater = self.feast.eater(hunt).expect("a mouth");
            let place = hunt.any_place(&eater, DEAD).expect("a place");
            (self.feast).grip(hunt, DEAD, place, &mut Ledge(self.ledge))
        }

        fn run(&mut self, seconds: f32) {
            (0..(seconds / FRAME) as u32).for_each(|_| self.frame(true));
        }
    }

    #[test]
    fn across_the_seam_the_carcass_is_beside_the_player() {
        // Le joueur juste à l'ouest de la couture, dans son tour ou deux plus loin ; la carcasse à l'est.
        for x in [-150, WIDTH_MM - 150, WIDTH_MM + 150] {
            let mut scene = Scene::at(Vec2 { x, ..SOUTH });
            let player = scene.me.at;
            // La carcasse, de l'autre côté du trait.
            scene.me.at.x += if x > WIDTH_MM { -300 } else { 300 };
            scene.feast.meet(&[scene.me]);
            let (found, reached) = scene.nearest().expect("a carcass");
            assert!(reached, "{x}");
            let shown = beside(scene.feast.at, found.carcass.at);
            let [dx, dy] = [shown.x - scene.me.at.x, shown.y - scene.me.at.y];
            assert!(dx.abs() == 300 && dy.abs() < 2_000, "{x}: {dx} {dy}");
            assert_eq!(shown.x, player.x);
            assert!(scene.grip() > 0);
            scene.frame(true);
            assert!(scene.herds.hunt().grip_of(PLAYER).is_some(), "{x}");
            scene.feast.shelf(scene.herds.hunt());
            assert_eq!(scene.feast.shown.as_ref().unwrap().1, [shown]);
        }
    }

    #[test]
    fn a_carcass_on_a_ledge_or_in_a_hole_is_not_offered() {
        let mut scene = Scene::at(SOUTH);
        for (ledge, offered) in [
            (0, true),
            (900, true),
            (-900, true),
            (3_000, false),
            (-3_000, false),
        ] {
            scene.ledge = ledge;
            let found = scene.nearest();
            assert_eq!(found.is_some(), offered, "{ledge} mm");
            let mut terrain = Ledge(ledge);
            let offer = scene.feast.offer(scene.herds.hunt(), &mut terrain);
            assert_eq!(offer.is_some(), offered, "{ledge} mm");
        }
        assert_eq!(scene.grip(), 0);
        scene.frame(true);
        assert!(scene.feast.ends.is_empty());
    }

    #[test]
    fn a_grip_feeds_once_and_tells_its_strip() {
        let mut scene = Scene::at(SOUTH);
        let first = scene.grip();
        // Un second appui pendant la prise : le même numéro, et rien de plus.
        assert_eq!(scene.grip(), first);
        while scene.feast.ends.is_empty() && scene.herds.hunt().grip_of(PLAYER).is_some() {
            scene.frame(true);
        }
        // Relue dans la même image, ou après un pas que les bêtes n'ont pas joué : rien de neuf.
        assert_eq!(scene.herds.ends().len(), 1);
        scene.feast.gather(&scene.herds);
        scene.herds.step(FRAME, &[], &mut Ledge(0));
        assert!(scene.herds.ends().is_empty(), "a step with no one in it");
        scene.feast.gather(&scene.herds);
        let [told] = scene.feast.ends[..] else {
            panic!("{:?}", scene.feast.ends);
        };
        assert_eq!(told.end.grip_no, first);
        let Fate::Gave {
            torn_mm, meal_ppm, ..
        } = told.end.fate
        else {
            panic!("{told:?}");
        };
        assert!(torn_mm > 0 && meal_ppm > 0, "{told:?}");
        assert_eq!(told.eater_g, 60_000);
        assert_eq!(told.carcass.map(|(_, start_g)| start_g), Some(180_000));
        assert_eq!(scene.feast.meals, [meal_ppm]);
        // Il avale : un refus a un numéro, et ne nourrit pas.
        scene.run(3.1);
        let second = scene.grip();
        assert!(second > first && scene.herds.hunt().grip_of(PLAYER).is_some());
        scene.run(4.0);
        assert_eq!(scene.feast.meals.len(), 2);
        let refused = scene.grip();
        scene.frame(true);
        let last = scene.feast.ends.last().unwrap();
        assert!(last.end.is_refusal() && last.end.grip_no == refused);
        assert_eq!(scene.feast.meals.len(), 2);
    }

    #[test]
    fn a_grip_that_gives_without_a_bite_feeds_all_the_same_and_once() {
        let mut scene = Scene::at(SOUTH);
        scene.grip();
        while scene.herds.ends().is_empty() {
            scene.frame(true);
        }
        let mut end = scene.herds.ends()[0];
        end.grip_no += 1;
        end.fate = Fate::Gave {
            rank: None,
            torn_mm: 0,
            grams: 1,
            meal_ppm: 7,
        };
        scene.feast.meals.clear();
        for _ in 0..3 {
            scene.feast.take(&scene.herds, end);
        }
        assert_eq!(scene.feast.meals, [7]);
        assert_eq!(scene.feast.ends.len(), 2);
    }

    #[test]
    fn the_grip_of_a_beast_does_not_feed_the_player() {
        let mut scene = Scene::at(SOUTH);
        let hunt = scene.herds.hunt_mut();
        let mut eater = hunt.eater(&scene.me.shape(), 0).unwrap();
        eater.shape.id = 77;
        let place = hunt.any_place(&eater, DEAD).unwrap();
        assert!(hunt.grip(&eater, DEAD, place) > 0);
        scene.run(4.0);
        assert!(matches!(
            scene.feast.ends[..],
            [Told { end, .. }] if end.eater == 77 && matches!(end.fate, Fate::Gave { .. })
        ));
        assert!(scene.feast.meals.is_empty());
    }

    #[test]
    fn the_list_moves_only_with_the_flesh() {
        let mut scene = Scene::at(SOUTH);
        let shelf = |scene: &mut Scene| scene.feast.shelf(scene.herds.hunt());
        let first = shelf(&mut scene);
        scene.run(0.5);
        scene.me.at.x += 200;
        scene.grip();
        scene.run(0.5);
        assert_eq!(
            shelf(&mut scene),
            first,
            "a grip that starts changes nothing"
        );
        scene.run(4.0);
        let eaten = shelf(&mut scene);
        assert!(eaten > first);
        // Le joueur passe dans un autre tour : les places changent, sans que la chair bouge.
        scene.me.at.x += WIDTH_MM;
        scene.frame(true);
        let turned = shelf(&mut scene);
        assert!(turned > eaten);
        assert_eq!(shelf(&mut scene), turned);
        // Des bêtes neuves, sans carcasse : la liste est vide, et le compteur a bougé.
        scene.herds = herds();
        scene.feast.renew(&mut scene.herds);
        assert!(shelf(&mut scene) > turned);
        assert!(scene.feast.shown.as_ref().unwrap().1.is_empty());
    }

    #[test]
    fn new_herds_get_every_body_back_and_forget_the_old_meals() {
        let mut scene = Scene::at(SOUTH);
        for _ in 0..3 {
            scene.grip();
            scene.run(6.0);
        }
        assert_eq!(scene.feast.meals.len(), 3);
        scene.herds = herds();
        scene.feast.renew(&mut scene.herds);
        assert!(scene.feast.meals.is_empty() && scene.feast.ends.is_empty());
        lay(&mut scene.herds, SOUTH);
        scene.frame(true);
        // Les numéros repartent de bas : la première prise nourrit quand même.
        assert!(scene.nearest().is_some_and(|(_, reached)| reached));
        assert!(scene.grip() > 0);
        scene.run(6.0);
        assert_eq!(scene.feast.meals.len(), 1);
    }

    #[test]
    fn a_player_who_leaves_or_flies_has_no_mouth_here() {
        let mut scene = Scene::at(SOUTH);
        scene.grip();
        scene.frame(false);
        assert!(matches!(
            scene.feast.ends[..],
            [Told { end, .. }] if matches!(end.fate, Fate::LetGo { why: Why::Far, .. })
        ));
        assert!(scene.nearest().is_none());
        scene.me.aloft = true;
        scene.run(4.0);
        assert!(scene.nearest().is_none());
        scene.me.aloft = false;
        scene.frame(true);
        assert!(scene.nearest().is_some());
    }

    #[test]
    fn twelve_seconds_without_a_place_and_the_meal_is_no_longer_offered() {
        let mut scene = Scene::at(SOUTH);
        let wait = |scene: &mut Scene, seconds: u32, acting| {
            for _ in 0..seconds * 10 {
                (scene.feast).wait(scene.herds.hunt(), 0.1, acting, true);
            }
            let hunt = scene.herds.hunt();
            scene.feast.offer(hunt, &mut Ledge(0)).is_some()
        };
        assert!(wait(&mut scene, 11, true));
        assert!(!wait(&mut scene, 2, true));
        assert!(wait(&mut scene, 1, false), "the key is released");
        // Avaler ne compte pas : trois secondes après une prise, rien n'a couru.
        scene.grip();
        scene.run(4.0);
        assert!(wait(&mut scene, 20, true));
        assert_eq!(scene.feast.waited, 0);
    }

    #[test]
    fn a_place_from_the_screen_is_read_whole_or_not_at_all() {
        let place = place_of([2, -300, 999], [1, -2, 32_767], [0, -127, 127]).unwrap();
        assert_eq!((place.bone, place.along_pm, place.turn_pm), (2, -300, 999));
        for numbers in [[256, 0, 0], [0, 40_000, 0], [0, 0, 1_000], [0, 0, -1]] {
            assert!(place_of(numbers, [0; 3], [0; 3]).is_none(), "{numbers:?}");
        }
        assert!(place_of([0; 3], [40_000, 0, 0], [0; 3]).is_none());
        assert!(place_of([0; 3], [0; 3], [0, 200, 0]).is_none());
    }

    /// Mesure, sur les vraies tables de la graine 1 : le creux d'une première prise est-il plein, et combien
    /// de prises partent ensuite sur de la chair ouverte, donc en un à-coup de moins ?
    /// `cargo test --release -p godot_bridge how_often_open_flesh -- --ignored --nocapture`
    #[test]
    #[ignore = "a measure: grows every species"]
    fn how_often_open_flesh_goes_faster() {
        use crate::creature::carrion_of;
        use core_sim::hunt::Layer;

        let mut world = world();
        let count = world.fauna.species.len() as u32;
        let recipes: Vec<(u32, bool, creature_core::Recipe)> = (0..count)
            .filter_map(|k| {
                let eats = eats_flesh(world.fauna.species[k as usize].diet);
                Some((k, eats, world.body(k)?.recipe.clone()))
            })
            .collect();
        let bodies: Vec<(u32, bool, Carrion)> = std::thread::scope(|scope| {
            let grow = |part: &[(u32, bool, creature_core::Recipe)]| {
                let grown = part
                    .iter()
                    .map(|(k, eats, r)| Some((*k, *eats, carrion_of(r)?)));
                grown.collect::<Vec<_>>()
            };
            let parts: Vec<_> = (recipes.chunks(recipes.len().div_ceil(4)))
                .map(|part| scope.spawn(move || grow(part)))
                .collect();
            let grown = parts.into_iter().flat_map(|part| part.join().unwrap());
            grown.flatten().collect()
        });
        let mut dead: Vec<&(u32, bool, Carrion)> =
            bodies.iter().filter(|(.., b)| b.flesh.is_some()).collect();
        dead.sort_by_key(|(.., body)| body.mass_g);
        let dead: Vec<_> = (0..6).map(|k| dead[k * (dead.len() - 1) / 5]).collect();
        let eaters: Vec<_> = bodies.iter().filter(|(_, eats, _)| *eats).collect();
        println!("FLESH {count} species, {} eaters", eaters.len());
        for (species, _, body) in &dead {
            let cm3 = body.flesh.as_ref().unwrap().flesh_cm3();
            let kilos = body.mass_g as f64 / 1_000.0;
            println!(
                "FLESH carcass {species}: {kilos:.0} kg, {:.0} cm3/kg",
                cm3 as f64 / kilos
            );
        }
        let shape = |id| Shape {
            id,
            at: Vec2::default(),
            heading: 0.0,
            front: 0.6,
            back: 0.6,
            girth: 0.2,
            radius: 0.6,
            feet: 0.0,
            lift: 0.0,
            tall: 0.8,
        };
        let (mut all, mut all_full, mut all_open, mut meals) = (0, 0, 0, [0_u32; 3]);
        for (species, _, mouth) in &eaters {
            let (mut tried, mut full, mut open) = (0, 0, 0);
            let mut layers = [0_u32; 3];
            for (on, _, body) in &dead {
                let table = body.flesh.clone().unwrap();
                let laid = || {
                    let mut hunt = Hunt::new();
                    let herds = &world.herds;
                    let feeder = feeder(herds, mouth, true);
                    assert!(hunt.set_species(*on, feeder, Some(Arc::clone(&table))));
                    let carcass = Carcass {
                        id: DEAD.id,
                        species: *on,
                        seed: 7,
                        at: Vec2::default(),
                        heading_mrad: 0,
                        side: -1,
                        grams: body.mass_g,
                        day: 1,
                        by: 9,
                    };
                    let sight = Sight {
                        players: &[],
                        reach_mm: 0,
                    };
                    hunt.lay_down(carcass, sight);
                    let shape = shape(77);
                    (hunt, Eater { shape, feeder })
                };
                let bite = |hunt: &mut Hunt, eater: &Eater, place: Place| {
                    hunt.grip(eater, DEAD, place);
                    let layer = hunt.grip_of(77).map(|grip| grip.layer);
                    // De quoi céder, puis avaler.
                    (0..80).for_each(|_| hunt.pull(0.1, &[eater.shape]));
                    (layer, hunt.take_ends().pop())
                };
                // Une place neuve, partout où il y a de la peau et de la chair.
                for (bone, flesh) in table.bones.iter().enumerate() {
                    for (k, sector) in (0..5).flat_map(|k| (0..8).map(move |s| (k, s))) {
                        let spot = flesh.spots[k][sector];
                        if (k + sector) % 3 > 0 || !spot.has_skin || spot.grounded[0] {
                            continue;
                        }
                        let place = Place {
                            bone: bone as u8,
                            along_pm: flesh.along_of(k),
                            turn_pm: 125 * sector as u16,
                            at_mm: spot.at_mm,
                            way: [0; 3],
                        };
                        let (mut hunt, eater) = laid();
                        if hunt.aim(&eater, DEAD, place) != Ok(place)
                            && hunt.aim(&eater, DEAD, place).map(|p| p.at_mm) != Ok(place.at_mm)
                        {
                            continue;
                        }
                        let (_, end) = bite(&mut hunt, &eater, place);
                        let Some(Fate::Gave {
                            rank: Some(rank), ..
                        }) = end.map(|end| end.fate)
                        else {
                            continue;
                        };
                        tried += 1;
                        let hole = hunt.flesh(DEAD).unwrap().mouthfuls()[usize::from(rank)];
                        full += u32::from(hole.layer == Layer::Bone);
                        // La même place encore : la règle l'y laisse-t-elle, sur de la chair ouverte ?
                        let next = hunt.aim(&eater, DEAD, place);
                        if let Ok(next) = next {
                            let (layer, _) = bite(&mut hunt, &eater, next);
                            open += u32::from(layer == Some(Layer::Flesh));
                        }
                    }
                }
                // Jusqu'à la moitié de la carcasse, ou cinquante prises : sur quoi partent-elles ?
                let (mut hunt, eater) = laid();
                for _ in 0..50 {
                    let Ok(place) = hunt.any_place(&eater, DEAD) else {
                        break;
                    };
                    if hunt.left_pm(DEAD) < 500 {
                        break;
                    }
                    if let (Some(layer), _) = bite(&mut hunt, &eater, place) {
                        layers[layer as usize] += 1;
                    }
                }
            }
            let part = |n: u32| 100.0 * f64::from(n) / f64::from(tried.max(1));
            println!(
                "FLESH eater {species}: {:.0} kg {:?}, {tried} places, full at once {:.1} %, \
                 second bite on open flesh {:.1} %, long meal skin/flesh/bone {layers:?}",
                mouth.mass_g as f64 / 1_000.0,
                mouth.mouth.shape,
                part(full),
                part(open),
            );
            (all, all_full, all_open) = (all + tried, all_full + full, all_open + open);
            (0..3).for_each(|k| meals[k] += layers[k]);
        }
        println!("FLESH all: {all} places, {all_full} full, {all_open} open, meals {meals:?}");
    }

    #[test]
    fn plates_make_the_whole_hide_thick() {
        let mut body = carrion(true);
        let soft = Arc::clone(body.flesh.as_ref().unwrap());
        harden(&mut body);
        assert!(body.flesh.unwrap().bones.iter().all(|bone| bone.thick));
        assert!(soft.bones.iter().all(|bone| !bone.thick));
    }
}
