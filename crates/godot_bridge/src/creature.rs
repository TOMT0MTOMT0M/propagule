//! Une créature pour Godot : recette → os, capacités, peau (calculée dans un fil), mouvement.
//! Longueurs en mètres, secondes, radians ; Y vers le haut, Z vers l'avant, pieds à `y = 0`.

use std::collections::VecDeque;
use std::ops::Deref;
use std::sync::{Arc, Mutex, OnceLock, PoisonError};
use std::thread::JoinHandle;

use creature_core::carrion::{FleshTable, Mouth};
use creature_core::{
    cell, decode, encode, Capabilities, Diet, Recipe, Segment, SegmentKind, Senses, Side,
};
use creature_mesh::{
    brood, build_until, families, glam, grow_marked, heads::Face, rig, samples, veil, Dressed,
    Grown, HeadForm, Marks, Pattern, Quality, Skeleton, Stop,
};
use godot::prelude::*;

use crate::aloft::Order;
use crate::body_rig;
use crate::walker::{Limits, Slope, Walker};
use crate::wing_bones::{for_shader, share_out, Ray};
use crate::world_ground::WorldGround;

type Skin = Option<Arc<Kept>>;

/// Une peau, et ce que la règle de la chair en lit (spec 054, annexe, § 2).
struct Kept {
    dressed: Dressed,
    /// Absente d'une ébauche.
    mouth: Option<Mouth>,
    /// Environ 70 ms : calculée une fois, dans le fil d'une peau de bête. Vide dedans : ce corps n'en a pas.
    flesh: OnceLock<Option<Arc<FleshTable>>>,
}

impl Kept {
    fn whole(dressed: Dressed) -> Self {
        Self {
            mouth: Some(rig::eater_mouth(&dressed)),
            dressed,
            flesh: OnceLock::new(),
        }
    }

    fn draft(dressed: Dressed) -> Self {
        Self {
            dressed,
            mouth: None,
            flesh: OnceLock::new(),
        }
    }

    /// Calcule la table de ce corps, si personne ne l'a fait. `recipe` : la sienne. Un calcul arrêté ne
    /// laisse rien : la prochaine bête de l'espèce le refait.
    fn read_flesh(&self, recipe: &Recipe, stop: &Stop) {
        if self.flesh.get().is_some() {
            return;
        }
        // Les écailles ne se lisent pas dans la recette : `HerdSim.set_body` les ajoute.
        let table = rig::body_flesh(recipe, &self.dressed, false, stop);
        if !stop.raised() {
            let _ = self.flesh.set(table.map(Arc::new));
        }
    }
}

impl Deref for Kept {
    type Target = Dressed;

    fn deref(&self) -> &Dressed {
        &self.dressed
    }
}

/// Ce qu'un corps donne à la règle de la chair.
#[derive(Clone)]
pub(crate) struct Carrion {
    pub mouth: Mouth,
    pub mass_g: u64,
    pub hip_mm: u16,
    pub senses: Senses,
    /// Rien pour le joueur : son corps ne se mange pas.
    pub flesh: Option<Arc<FleshTable>>,
}

/// Peaux gardées en mémoire : 9 espèces à portée au pire (`Herds::in_reach`, 6 000 lieux tirés sur
/// quatre mondes), le joueur, l'éditeur, et cinq de marge. Une peau et ses niveaux prennent 4,9 Mo en
/// moyenne, 8,9 au pire (47 corps) : environ 80 Mo en tout, 142 au pire.
const SKINS_KEPT: usize = 16;

/// Corps sans visage gardés en mémoire. Ils ne servent qu'à une peau absente des [`SKINS_KEPT`]
/// (visage retouché dans l'éditeur) : pas besoin d'une place par espèce vivante.
const BODIES_KEPT: usize = 10;

/// Tout ce qui change une peau : la recette, le motif et ses niveaux de détail (la qualité du
/// maillage est fixe).
#[derive(Clone, PartialEq, Eq)]
struct SkinKey {
    recipe: Vec<u8>,
    pattern: PatternKey,
    levels: bool,
}

impl SkinKey {
    fn of(recipe: &Recipe, pattern: &Worn, levels: bool) -> Self {
        Self {
            recipe: encode(recipe),
            pattern: PatternKey::of(pattern),
            levels,
        }
    }
}

/// La réaction-diffusion, et le motif posé sur le corps.
type Worn = (Pattern, Marks);

/// Le motif, comparable au bit près.
#[derive(Clone, PartialEq, Eq)]
struct PatternKey {
    feed: u32,
    kill: u32,
    axis: u32,
    steps: usize,
    seed: u64,
    marks: Marks,
}

impl PatternKey {
    fn of((pattern, marks): &Worn) -> Self {
        // Sans `..` : un champ ajouté au motif doit entrer dans la clé.
        let Pattern {
            feed,
            kill,
            axis,
            steps,
            seed,
        } = *pattern;
        Self {
            feed: feed.to_bits(),
            kill: kill.to_bits(),
            axis: axis.to_bits(),
            steps,
            seed,
            marks: *marks,
        }
    }
}

/// Ce qui change un corps sans visage : les segments, le motif et la tête à museau, qui dépend du
/// régime et de la place de l'œil. Sans museau, les pièces (bouche, yeux) et le régime n'y entrent
/// pas : deux recettes aux mêmes segments partagent le même corps.
#[derive(Clone, PartialEq)]
struct BodyKey {
    segments: Vec<Segment>,
    pattern: PatternKey,
    face: Option<Face>,
}

/// `places` valeurs au plus ; la moins récemment servie sort.
struct Cache<K, V> {
    /// De la moins récemment servie à la dernière servie.
    entries: Mutex<VecDeque<(K, Arc<V>)>>,
    places: usize,
}

impl<K: PartialEq, V> Cache<K, V> {
    fn new(places: usize) -> Self {
        Self {
            entries: Mutex::new(VecDeque::new()),
            places,
        }
    }

    /// Le calcul se fait hors verrou : deux demandes simultanées peuvent calculer deux fois, la
    /// première rangée sert aux deux. Un échec n'est pas gardé.
    fn get_or_compute(&self, key: K, compute: impl FnOnce() -> Option<V>) -> Option<Arc<V>> {
        let serve = |entries: &mut VecDeque<(K, Arc<V>)>| {
            let at = entries.iter().position(|(k, _)| *k == key)?;
            let hit = entries.remove(at)?;
            let value = Arc::clone(&hit.1);
            entries.push_back(hit);
            Some(value)
        };
        let lock = || self.entries.lock().unwrap_or_else(PoisonError::into_inner);
        if let Some(hit) = serve(&mut lock()) {
            return Some(hit);
        }
        let value = Arc::new(compute()?);
        let mut entries = lock();
        if let Some(first) = serve(&mut entries) {
            return Some(first);
        }
        if entries.len() >= self.places {
            entries.pop_front();
        }
        entries.push_back((key, Arc::clone(&value)));
        Some(value)
    }
}

/// Avec `levels`, la peau porte ses niveaux de détail. Rien n'est rendu ni gardé si `stop` est levé.
fn skin_of(recipe: &Recipe, pattern: &Worn, levels: bool, stop: &Stop) -> Skin {
    static SKINS: OnceLock<Cache<SkinKey, Kept>> = OnceLock::new();
    let skins = SKINS.get_or_init(|| Cache::new(SKINS_KEPT));
    skins.get_or_compute(SkinKey::of(recipe, pattern, levels), || {
        let skin = body_of(recipe, pattern, stop)?.wear(recipe.parts());
        let skin = if levels {
            skin.levelled_until(stop)?
        } else {
            skin
        };
        Some(Kept::whole(skin))
    })
}

/// Ce que [`CreatureBody::carrion`] rendrait d'une bête, sans moteur.
#[cfg(test)]
pub(crate) fn carrion_of(recipe: &Recipe) -> Option<Carrion> {
    let pattern = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 40,
        seed: 7,
    };
    let stop = Stop::default();
    let skin = skin_of(recipe, &(pattern, Marks::default()), false, &stop)?;
    skin.read_flesh(recipe, &stop);
    let skeleton = Skeleton::of(recipe);
    let able = Capabilities::of(recipe);
    let plan = rig::BodyPlan::read(recipe, &skeleton).ok()?;
    Some(Carrion {
        mouth: skin.mouth?,
        mass_g: able.mass_g,
        hip_mm: (plan.hip_height * 1_000.0).round() as u16,
        senses: able.senses,
        flesh: skin.flesh.get()?.clone(),
    })
}

/// L'ébauche d'une peau : maillage d'aperçu, habillé d'un trait. Rapide, donc sans cache.
fn draft_of(recipe: &Recipe, pattern: &Worn, stop: &Stop) -> Skin {
    let mesh = build_until(recipe, Quality::Preview, stop).ok()?;
    let body = grow_marked(mesh, &pattern.0, pattern.1, stop)?;
    Some(Arc::new(Kept::draft(body.wear(recipe.parts()))))
}

/// Ce corps a-t-il des ailes ? Leurs os de rendu réécrivent des sommets de la peau après coup
/// (`wing_bones`) : l'écart mesuré des niveaux ne vaudrait plus.
fn winged(recipe: &Recipe, skeleton: &Skeleton) -> bool {
    // `panel` : 0 en second pour une voile de vol, 1 pour une palmure, 2 pour une nageoire.
    let panels = veil::sheet(recipe, skeleton).panel;
    panels.iter().any(|p| p[1] == 0.0)
}

/// Le corps habillé sans visage (maillage, poids, motif : tout ce qui coûte), gardé en mémoire.
/// Un nouveau visage sur un corps gardé ne refait que les pièces (demande P19).
fn body_of(recipe: &Recipe, pattern: &Worn, stop: &Stop) -> Option<Arc<Grown>> {
    static BODIES: OnceLock<Cache<BodyKey, Grown>> = OnceLock::new();
    let key = BodyKey {
        segments: recipe.segments().to_vec(),
        pattern: PatternKey::of(pattern),
        face: creature_mesh::face(recipe),
    };
    let bodies = BODIES.get_or_init(|| Cache::new(BODIES_KEPT));
    bodies.get_or_compute(key, || {
        let mesh = build_until(recipe, Quality::Baked, stop).ok()?;
        grow_marked(mesh, &pattern.0, pattern.1, stop)
    })
}

/// Ce que la mère a fait de sa vie.
fn life(habits: &VarDictionary) -> brood::Habits {
    let use_of = |key: &str| {
        let value = habits.get(key).unwrap_or_default();
        value.try_to::<i64>().unwrap_or(0).clamp(0, 1 << 30) as u32
    };
    brood::Habits {
        run: use_of("run"),
        swim: use_of("swim"),
        jump: use_of("jump"),
        fly: use_of("fly"),
    }
}

/// Une portée telle que Godot la lit : voir `CreatureBody.litter`.
fn told_litter(young: Vec<brood::Hatchling>) -> Array<VarDictionary> {
    let told = |c: &Option<brood::Change>| {
        let Some(c) = c else {
            return VarDictionary::new();
        };
        vdict! {
            "measure" => c.measure as i64,
            "before" => c.before as f64 / 1_000.0,
            "after" => c.after as f64 / 1_000.0,
            "share" => c.share_pm() as f64 / 1_000.0,
        }
    };
    let mut out = Array::new();
    for h in young {
        let shown: Array<VarDictionary> = (h.shown.iter())
            .map(|s| {
                vdict! {
                    "feature" => s.feature as i64,
                    "before" => f64::from(s.before_mm) / 1_000.0,
                    "after" => f64::from(s.after_mm) / 1_000.0,
                }
            })
            .collect();
        out.push(&vdict! {
            "nature" => h.nature as i64,
            "recipe" => &packed(Some(h.recipe)),
            "gain" => &told(&h.gain),
            "cost" => &told(&h.cost),
            "shown" => &shown,
            "shade" => (h.shade.unwrap_or(0) >> 1) as i64,
        });
    }
    out
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub(crate) struct CreatureBody {
    base: Base<RefCounted>,
    recipe: Option<Recipe>,
    skeleton: Option<Skeleton>,
    capabilities: Option<Capabilities>,
    walker: Option<Walker>,
    /// Le sol qui impose la règle de pente, et l'origine de Godot en pas de 1 536 m.
    terrain: Option<(Gd<WorldGround>, Vector2i)>,
    lift: f32,
    work: Option<JoinHandle<Skin>>,
    /// La portée en cours, et ce que lit son fil.
    laid: Option<JoinHandle<Option<Vec<brood::Hatchling>>>>,
    laid_stop: Stop,
    /// Ce que lit le fil de `work` : levé quand plus personne n'attend cette peau.
    stop: Stop,
    /// Os de chaque œil de la dernière peau prise.
    eyes: Vec<usize>,
    /// La dernière peau complète prise : sa bouche et sa chair ([`Self::carrion`]).
    mouth: Option<Mouth>,
    flesh: Option<Arc<FleshTable>>,
    /// État rendu par le dernier `advance`, ou corps immobile depuis `place_at` : pour `BodyRig`.
    motion: rig::Motion,
}

/// Ce que lit `BodyRig`.
impl CreatureBody {
    /// Arrête la peau en cours, s'il y en a une, et attend son fil : il s'arrête à l'étape d'après.
    fn give_up(&mut self) {
        self.stop.raise();
        if let Some(work) = self.work.take() {
            let _ = work.join();
        }
    }

    /// De même pour la portée : son fil s'arrête au cran suivant.
    fn leave_litter(&mut self) {
        self.laid_stop.raise();
        if let Some(work) = self.laid.take() {
            let _ = work.join();
        }
    }

    pub(crate) fn anatomy(&self) -> Option<(&Recipe, &Skeleton, &Capabilities)> {
        Some((
            self.recipe.as_ref()?,
            self.skeleton.as_ref()?,
            self.capabilities.as_ref()?,
        ))
    }

    pub(crate) fn eye_bones(&self) -> &[usize] {
        &self.eyes
    }

    /// Ce que la règle de la chair lit de ce corps. Rien avant une peau complète (`take_skin`) : une ébauche
    /// n'en dit rien.
    pub(crate) fn carrion(&self) -> Option<Carrion> {
        let (recipe, skeleton, able) = self.anatomy()?;
        let hip = rig::BodyPlan::read(recipe, skeleton).map_or(0.0, |plan| plan.hip_height);
        Some(Carrion {
            mouth: self.mouth?,
            mass_g: able.mass_g,
            hip_mm: (hip * 1_000.0).round() as u16,
            senses: able.senses,
            flesh: self.flesh.clone(),
        })
    }

    pub(crate) fn motion(&self) -> rig::Motion {
        self.motion
    }
}

/// Quitter pendant la croissance : le fil s'arrête avant que la bibliothèque ne soit déchargée.
impl Drop for CreatureBody {
    fn drop(&mut self) {
        self.give_up();
        self.leave_litter();
    }
}

#[godot_api]
impl CreatureBody {
    /// Recette d'exemple encodée : 0 quadrupède, 1 bipède, 2 six pattes, 3 éventail (il vole),
    /// 4 dalle, 5 échasses, 6 chapelet. Vide sinon.
    #[func]
    fn sample(which: i64) -> PackedByteArray {
        let recipes = samples::all().ok().zip(families::all().ok());
        let mut recipes = recipes
            .into_iter()
            .flat_map(|(a, b)| a.into_iter().chain(b));
        let recipe = usize::try_from(which).ok().and_then(|i| recipes.nth(i));
        recipe.map_or_else(PackedByteArray::new, |r| {
            PackedByteArray::from(encode(&r).as_slice())
        })
    }

    /// Corps hérité d'une cellule (spec 008, « Héritage »). Une recette de cellule invalide donne
    /// le corps de la cellule de départ.
    #[func]
    fn heir(cell: PackedByteArray) -> PackedByteArray {
        let cell = cell::decode(cell.as_slice()).unwrap_or_else(|_| cell::presets::player());
        families::heir(&cell).map_or_else(
            |_| PackedByteArray::new(),
            |(_, r)| PackedByteArray::from(encode(&r).as_slice()),
        )
    }

    /// Plan de corps de cette héritière : 0 éventail, 1 dalle, 2 échasses, 3 chapelet.
    #[func]
    fn heir_family(cell: PackedByteArray) -> i64 {
        let cell = cell::decode(cell.as_slice()).unwrap_or_else(|_| cell::presets::player());
        families::heir(&cell).map_or(0, |(family, _)| family as i64)
    }

    /// Taille de ce plan de corps chez une héritière (1,0 : le modèle), pour l'échelle des motifs de sa
    /// peau. 1,0 et une erreur au journal pour un plan inconnu.
    #[func]
    fn heir_size(family: i64) -> f64 {
        let size = usize::try_from(family)
            .ok()
            .and_then(|i| families::HEIR_SIZES.get(i));
        if size.is_none() {
            godot_error!("CreatureBody.heir_size: no body family {family}");
        }
        size.map_or(1.0, |pm| f64::from(*pm) / 1_000.0)
    }

    /// La chasseuse de la première nuit.
    #[func]
    fn hunter() -> PackedByteArray {
        families::hunter().map_or_else(
            |_| PackedByteArray::new(),
            |r| PackedByteArray::from(encode(&r).as_slice()),
        )
    }

    /// L'Affût : la dalle, large et basse, à la taille d'une bête qui tient une berge.
    #[func]
    fn ambusher() -> PackedByteArray {
        packed(families::ambusher().ok())
    }

    /// L'Aplomb : l'éventail, plus grand que l'héritière qui vole.
    #[func]
    fn plunger() -> PackedByteArray {
        packed(families::plunger().ok())
    }

    /// La portée : toujours trois petits de ce corps. `habits` : `run`, `swim`, `jump`, `fly` (voir
    /// `ShoreSim.habits`). Par petit : `nature` (0 pattes, 1 palmures, 2 bond, 3 torse, 4 voiles,
    /// 5 vessie, 6 lame, 7 griffes, 8 corps affiné, 9 fidèle à sa mère), `recipe`, puis `gain` et
    /// `cost` : `measure` (0 pointe m/s, 1 durée du sprint s, 2 bond m, 3 nage m/s, 4 sous l'eau m/s,
    /// 5 vol battu s, 6 finesse, 7 creuser m/s, 8 frugalité), `before`, `after`, `share` (écart,
    /// 0,1 = 10 %). Les durées s'arrêtent à quatre minutes, « sans limite ». `gain` est vide pour un
    /// fidèle, `cost` si rien ne perd. `shown` : ce qui se voit d'abord, le plus grand écart en tête :
    /// `feature` (0 pattes, 1 cou, 2 queue, 3 lame,
    /// 4 tronc, 5 poitrail, 6 ventre, 7 taille, 8 cuisse, 9 épaule, 10 main, 11 pied, 12 bas de patte,
    /// 13 aile, 14 tête), `before`, `after` (m). `shade` : graine de la nuance de robe d'un fidèle, 0
    /// pour les autres. Même parent, même graine : même portée.
    ///
    /// Bloque de 0,1 à 1 s : en jeu, `lay_litter`. Jamais depuis un autre fil de Godot.
    #[func]
    fn litter(recipe: PackedByteArray, habits: VarDictionary, seed: i64) -> Array<VarDictionary> {
        let young =
            decode(recipe.as_slice()).map(|m| brood::litter(&m, life(&habits), seed as u64));
        told_litter(young.unwrap_or_default())
    }

    /// Lance le calcul de `litter` sur un fil. Une portée encore en cours est abandonnée.
    #[func]
    fn lay_litter(&mut self, recipe: PackedByteArray, habits: VarDictionary, seed: i64) {
        self.leave_litter();
        let (mother, habits) = (decode(recipe.as_slice()), life(&habits));
        let stop = Stop::default();
        self.laid_stop = stop.clone();
        self.laid = Some(std::thread::spawn(move || {
            let rules = brood::Rules::default();
            brood::litter_until(&mother.ok()?, habits, seed as u64, &rules, &stop)
        }));
    }

    /// La portée de `lay_litter`, une seule fois : `null` tant qu'elle n'est pas prête ou si rien n'est
    /// lancé, vide si la recette est illisible. N'attend jamais.
    #[func]
    fn litter_ready(&mut self) -> Variant {
        match self.laid.take_if(|work| work.is_finished()) {
            Some(work) => {
                let young = work.join().ok().flatten();
                told_litter(young.unwrap_or_default()).to_variant()
            }
            None => Variant::nil(),
        }
    }

    /// La même recette à une autre taille : toutes les longueurs et tous les rayons à `permille`
    /// pour mille (250 à 4000), la masse et les capacités en découlent. Vide si la recette est
    /// invalide ou si le corps n'est pas possible à cette taille. Pour le monde ouvert de debug.
    #[func]
    fn resized(recipe: PackedByteArray, permille: i64) -> PackedByteArray {
        let size = permille.clamp(250, 4_000) as u32;
        let made = (decode(recipe.as_slice()).ok())
            .and_then(|r| samples::rebuilt(&r, &samples::Build::uniform(size)).ok());
        packed(made)
    }

    /// Faux si la recette est invalide ; l'ancien corps est alors gardé.
    #[func]
    fn load(&mut self, recipe: PackedByteArray) -> bool {
        let Ok(recipe) = decode(recipe.as_slice()) else {
            return false;
        };
        let skeleton = Skeleton::of(&recipe);
        let capabilities = Capabilities::of(&recipe);
        self.lift = skeleton.ground_lift();
        self.walker = Some(Walker::new(Limits::of(&capabilities)));
        self.skeleton = Some(skeleton);
        self.capabilities = Some(capabilities);
        self.recipe = Some(recipe);
        self.eyes.clear();
        (self.mouth, self.flesh) = (None, None);
        self.motion = body_rig::standing([0.0; 2], 0.0);
        true
    }

    /// Un tableau par champ, dans l'ordre des os : un parent précède ses enfants. `petal` : l'os s'écarte
    /// de la bouche pour mordre ; `shelled`, pour le corps entier : pattes articulées, en éventail ; `muzzle` : où
    /// finirait l'os de tête si sa chair finissait avec lui (le bout de cet os, ou plus loin sur un long museau) ;
    /// `skull` : le corps porte un vrai crâne.
    #[func]
    fn bones(&self) -> VarDictionary {
        let bones = self.skeleton.iter().flat_map(|s| &s.bones);
        let (mut parent, mut side) = (PackedInt32Array::new(), PackedInt32Array::new());
        let (mut limb, mut fused) = (PackedByteArray::new(), PackedByteArray::new());
        let mut petal = PackedByteArray::new();
        let (mut head, mut tail) = (PackedVector3Array::new(), PackedVector3Array::new());
        let mut radius_head = PackedFloat32Array::new();
        let mut radius_tail = PackedFloat32Array::new();
        let mut veil = PackedByteArray::new();
        for b in bones {
            let tissue = self.recipe.as_ref().map(|r| r.segments()[b.source].tissue);
            veil.push(tissue.and_then(|t| t.veil).map_or(0, |v| v.kind.code()));
            parent.push(b.parent.map_or(-1, |p| p as i32));
            side.push(match (b.kind, b.side) {
                (SegmentKind::Axis, _) => 0,
                (_, Side::Original) => 1,
                (_, Side::Mirror) => -1,
            });
            limb.push(u8::from(b.kind == SegmentKind::Limb));
            fused.push(u8::from(b.fused));
            petal.push(u8::from(b.petal));
            head.push(self.place(b.head));
            tail.push(self.place(b.tail));
            radius_head.push(b.radius_head);
            radius_tail.push(b.radius_tail);
        }
        let muzzle = self.skeleton.as_ref().and_then(Skeleton::muzzle);
        vdict! {
            "parent" => &parent,
            "side" => &side,
            "limb" => &limb,
            "fused" => &fused,
            "petal" => &petal,
            "shelled" => self.skeleton.as_ref().is_some_and(|s| s.shelled),
            "muzzle" => self.place(muzzle.unwrap_or_default()),
            "skull" => self.skeleton.as_ref().is_some_and(Skeleton::has_skull),
            "head" => &head,
            "tail" => &tail,
            "radius_head" => &radius_head,
            "radius_tail" => &radius_tail,
            // 0 rien, 1 membrane, 2 plumage, 3 palmure, 4 nageoire.
            "veil" => &veil,
        }
    }

    /// Ce que ce corps sait faire. `gallop_from` et `sprint_time` valent `INF` s'ils n'existent
    /// pas (corps qui ne galope pas, sprint sans limite).
    ///
    /// `senses` : `field`, `overlap`, `blind_rear` (radians d'horizon), `eye_height` (m, au
    /// repos), `night` (portée de nuit, part de celle de jour), `mouth_reach` (m, devant
    /// l'épaule), `bite` (part de la masse du corps), `head_down`, `diet` (0 aucun, 1 brouteur,
    /// 2 mêle-tout).
    #[func]
    fn capabilities(&self) -> VarDictionary {
        self.capabilities
            .as_ref()
            .map_or_else(VarDictionary::new, capabilities_dictionary)
    }

    // --- Peau ---

    /// Lance le calcul de la peau. `pattern` : `feed`, `kill`, `axis`, `steps`, `seed` du motif ;
    /// `marks` : le code d'un motif posé sur le corps (`FaunaSim`, `hide`), qui les remplace.
    /// Avec `draft` vrai : une ébauche (maillage d'aperçu, motif plus gros, environ dix fois plus
    /// vite, jamais gardée en mémoire) à montrer en attendant ; rappeler ensuite sans `draft` pour
    /// le corps complet. Mêmes os dans les deux cas. Avec `levels` vrai, `take_skin` rend aussi des
    /// niveaux de détail (`lods`), pour un corps vu de loin ; jamais sur une ébauche ni sur un corps
    /// ailé. `levels` demande aussi la table de chair de ce corps, ailé ou non (`HerdSim.set_body`) :
    /// dans le même fil, une fois par peau gardée. Un calcul encore en cours est abandonné.
    #[func]
    fn grow_skin(&mut self, pattern: VarDictionary) {
        let Some(recipe) = self.recipe.clone() else {
            return;
        };
        let number = |key: &str, default: f64| {
            let value = pattern.get(key).unwrap_or_default();
            let whole = value.try_to::<i64>().map(|v| v as f64);
            value.try_to::<f64>().or(whole).unwrap_or(default)
        };
        let told = |key: &str| pattern.get(key).and_then(|v| v.try_to::<bool>().ok());
        let (draft, asked) = (told("draft"), told("levels"));
        let pattern = Pattern {
            feed: number("feed", 0.037) as f32,
            kill: number("kill", 0.0605) as f32,
            axis: number("axis", 1.0).max(1.0) as f32,
            steps: number("steps", 3_000.0).clamp(0.0, 20_000.0) as usize,
            seed: number("seed", 1.0) as u64,
        };
        let marks = Marks::from_code(number("marks", 0.0) as u32);
        let pattern = (pattern, marks);
        let draft = draft.unwrap_or(false);
        let asked = asked.unwrap_or(false);
        let levels = asked && !self.skeleton.as_ref().is_some_and(|s| winged(&recipe, s));
        self.give_up();
        let stop = Stop::default();
        self.stop = stop.clone();
        self.work = Some(std::thread::spawn(move || {
            if draft {
                draft_of(&recipe, &pattern, &stop)
            } else {
                let skin = skin_of(&recipe, &pattern, levels, &stop)?;
                if asked {
                    skin.read_flesh(&recipe, &stop);
                }
                Some(skin)
            }
        }));
    }

    #[func]
    fn skin_ready(&self) -> bool {
        self.work.as_ref().is_some_and(JoinHandle::is_finished)
    }

    /// Les voiles du corps (membranes, nageoires, palmures), prêtes pour un maillage. Vide si
    /// aucune.
    #[func]
    fn veils(&self) -> VarDictionary {
        let (Some(recipe), Some(skeleton)) = (&self.recipe, &self.skeleton) else {
            return VarDictionary::new();
        };
        let sheet = veil::sheet(recipe, skeleton);
        if sheet.is_empty() {
            return VarDictionary::new();
        }
        let vertices: PackedVector3Array = sheet.positions.iter().map(|p| self.place(*p)).collect();
        let normals: PackedVector3Array = (sheet.normals.iter())
            .map(|n| Vector3::new(n.x, n.y, n.z))
            .collect();
        let pair = |v: &[[f32; 2]]| -> PackedVector2Array {
            v.iter().map(|u| Vector2::new(u[0], u[1])).collect()
        };
        let (uv, panel) = (pair(&sheet.uv), pair(&sheet.panel));
        let bones: PackedInt32Array = (sheet.weights.iter())
            .flat_map(|w| w.bones.map(i32::from))
            .collect();
        let weights: PackedFloat32Array = sheet.weights.iter().flat_map(|w| w.weights).collect();
        let indices: PackedInt32Array = sheet.indices.iter().map(|i| *i as i32).collect();
        vdict! {
            "vertices" => &vertices,
            "normals" => &normals,
            "uv" => &uv,
            "panel" => &panel,
            "bones" => &bones,
            "weights" => &weights,
            "indices" => &indices,
        }
    }

    /// La peau, une seule fois ; attend le calcul s'il n'est pas fini. Vide en cas d'échec.
    #[func]
    fn take_skin(&mut self) -> VarDictionary {
        let skin = self.work.take().and_then(|work| work.join().ok().flatten());
        let Some(skin) = skin else {
            return VarDictionary::new();
        };
        self.eyes = skin.eyes.iter().map(|eye| eye.bone).collect();
        if skin.mouth.is_some() {
            self.mouth = skin.mouth;
            self.flesh = skin.flesh.get().cloned().flatten();
        }
        self.skin_dictionary(&skin)
    }

    /// Les os de la peau une fois les rayons d'aile confiés à leurs os de rendu : ce que calcule la
    /// boucle par sommet de `veil_rig.gd` (`add_bones`), au bit près. `points`, `bones`, `weights` : la
    /// peau de `take_skin`, quatre places par sommet. `heads`, `tails` : tous les os du corps. Par
    /// rayon : `rays` (ses os, de la racine au bout), `firsts` (son premier os de rendu), `lengths`.
    /// `joints` : les rangs où un rayon ploie, le dernier au bout. Vide si une entrée ne va pas avec
    /// les autres.
    #[func]
    #[expect(
        clippy::too_many_arguments,
        reason = "un tableau par champ, comme `bones`"
    )]
    fn wing_bones(
        points: PackedVector3Array,
        bones: PackedInt32Array,
        weights: PackedFloat32Array,
        heads: PackedVector3Array,
        tails: PackedVector3Array,
        rays: Array<PackedInt32Array>,
        firsts: PackedInt32Array,
        lengths: PackedFloat32Array,
        joints: PackedInt32Array,
    ) -> PackedInt32Array {
        let slots = points.len() * 4;
        let sizes = [firsts.len(), lengths.len()] == [rays.len(); 2]
            && [bones.len(), weights.len()] == [slots; 2]
            && joints.len() >= 2;
        let made = rays
            .iter_shared()
            .zip(firsts.as_slice())
            .zip(lengths.as_slice());
        let made = made.map(|((chain, first), length)| {
            let chain = chain.to_vec();
            let ray = Ray::new(&chain, heads.as_slice(), tails.as_slice(), *first, *length)?;
            Some((chain, ray))
        });
        let Some(made) = made.collect::<Option<Vec<_>>>().filter(|_| sizes) else {
            godot_error!("CreatureBody.wing_bones : des tableaux ne vont pas ensemble");
            return PackedInt32Array::new();
        };
        let mut out = bones;
        share_out(
            points.as_slice(),
            out.as_mut_slice(),
            weights.as_slice(),
            &made,
            joints.as_slice(),
        );
        out
    }

    /// Os et poids tels que le shader de peau les lit : `held` et `pull`, quatre par sommet. Un os de
    /// rang `limit` ou plus (os de rendu d'un voile) y vaut 0 avec un poids nul. À appeler après
    /// `wing_bones`. C'est la boucle de `living_skin.gd` (`_surface`), aux mêmes valeurs.
    #[func]
    fn shader_bones(
        bones: PackedInt32Array,
        weights: PackedFloat32Array,
        limit: i64,
    ) -> VarDictionary {
        let limit = i32::try_from(limit).unwrap_or(i32::MAX);
        let (held, pull) = for_shader(bones.as_slice(), weights.as_slice(), limit);
        vdict! {
            "held" => &PackedFloat32Array::from(held),
            "pull" => &PackedFloat32Array::from(pull),
        }
    }

    // --- Mouvement ---

    #[func]
    fn place_at(&mut self, position: Vector2, heading: f64) {
        if let Some(w) = &mut self.walker {
            if self.terrain.is_some() {
                // Rien de l'élan ni de l'appui d'avant : ils valaient pour une autre pente.
                *w = Walker::new(w.limits);
            }
            w.position = [position.x, position.y];
            w.heading = heading as f32;
            self.motion = body_rig::standing(w.position, heading);
        }
    }

    /// Eau sous le corps, en mètres : au-delà du ventre, il nage.
    #[func]
    fn set_water(&mut self, depth: f64) {
        if let Some(w) = &mut self.walker {
            w.depth = (depth as f32).max(0.0);
        }
    }

    /// Hauteur de la surface et du fond sous le corps : elles permettent de flotter, de plonger et
    /// de se poser sur l'eau, et remplacent `set_water`. `-INF` en surface : pas d'eau.
    #[func]
    fn set_pool(&mut self, surface: f64, bed: f64) {
        if let Some(w) = &mut self.walker {
            let known = surface.is_finite() && bed.is_finite();
            w.water = known.then_some([surface as f32, bed as f32]);
            if !known {
                w.depth = 0.0;
            }
        }
    }

    /// Profondeur des pieds d'un corps qui flotte. Règle aussi d'où l'on perd pied.
    #[func]
    fn set_draft(&mut self, depth: f64) {
        if let Some(w) = &mut self.walker {
            w.limits.draft = depth.max(0.05) as f32;
        }
    }

    /// Un obstacle retient le corps au sol : ses pattes ne vont pas plus vite que `most`, en m/s.
    /// Rend leur allure. Souffle, place et cap ne changent pas, au contraire de `place_at`.
    #[func]
    fn hold_back(&mut self, most: f64) -> f64 {
        self.walker.as_mut().map_or(0.0, |w| {
            w.hold_back(most as f32);
            f64::from(w.true_speed())
        })
    }

    /// Port de la nage en surface, en radians : nez levé, puis cou relevé par-dessus.
    #[func]
    fn set_trim(&mut self, trim: f64, crest: f64) {
        if let Some(w) = &mut self.walker {
            w.limits.trim = trim.clamp(0.0, 0.6) as f32;
            w.limits.crest = crest.clamp(0.0, 1.2) as f32;
        }
    }

    /// Ordres de vol et de plongée, gardés jusqu'au prochain appel. `climb` : 1 monter, -1 piquer.
    /// `flap` ouvre les voiles en l'air, puis bat ; relâché, le corps plane.
    #[func]
    fn steer(&mut self, climb: f64, flap: bool, brake: bool) {
        if let Some(w) = &mut self.walker {
            let climb = climb.clamp(-1.0, 1.0) as f32;
            w.order = Order { climb, flap, brake };
        }
    }

    /// Vitesse verticale de l'air (thermique, vent de pente), en m/s.
    #[func]
    fn set_updraft(&mut self, rise: f64) {
        if let Some(w) = &mut self.walker {
            w.updraft = rise as f32;
        }
    }

    /// Gêne du temps en vol (0 à 1).
    #[func]
    fn set_burden(&mut self, burden: f64) {
        if let Some(w) = &mut self.walker {
            w.burden = (burden as f32).clamp(0.0, 1.0);
        }
    }

    /// Choc en vol : `keep` est la part de vitesse gardée, `floor` le sol à ne pas traverser.
    #[func]
    fn bump(&mut self, keep: f64, floor: f64) {
        if let Some(w) = &mut self.walker {
            w.bump(keep as f32, floor as f32);
        }
    }

    /// Courant (m/s, plan x, z) subi pendant `delta` secondes.
    #[func]
    fn drift(&mut self, flow: Vector2, delta: f64) {
        if let Some(w) = &mut self.walker {
            w.drift([flow.x, flow.y], (delta as f32).clamp(0.0, 0.1));
        }
    }

    /// Repousse le corps (obstacle, bord) sans toucher à son élan.
    #[func]
    fn shift_to(&mut self, position: Vector2) {
        if let Some(w) = &mut self.walker {
            w.position = [position.x, position.y];
        }
    }

    /// Hauteur dont le dernier choc au sol vaut la chute, en mètres ; 0 s'il n'y en a pas eu depuis
    /// le dernier appel.
    #[func]
    fn take_fall(&mut self) -> f64 {
        self.walker
            .as_mut()
            .map_or(0.0, |w| f64::from(w.take_fall()))
    }

    #[func]
    fn jump(&mut self) -> bool {
        self.walker.as_mut().is_some_and(Walker::jump)
    }

    /// Dès lors, la règle de pente et d'élan mène le corps au sol (`docs/systemes/pentes.md`), sur
    /// les hauteurs de `ground` ; le `floor` d'`advance` ne sert plus. `anchor` : origine de Godot
    /// dans le monde, en pas de 1 536 m, à redonner après chaque recentrage. Sans cet appel, ou avec
    /// `null`, rien ne change.
    #[func]
    fn walk_on(&mut self, ground: Option<Gd<WorldGround>>, anchor: Vector2i) {
        self.terrain = ground.map(|ground| (ground, anchor));
        if let (None, Some(w)) = (&self.terrain, &mut self.walker) {
            w.slope = Slope::default();
        }
    }

    /// Le corps face à la pente, après `advance` : `sliding`, `wobble` (0 à 1, plein il trébuche),
    /// `drive` (l'élan, m/s), `kept` (part du pas que la pente a laissée), `effort`, `slide` (vitesse
    /// de glissade, plan x, z) et `lean` (pente du terrain en tangente, x, z). Vide sans `walk_on`.
    #[func]
    fn footing(&self) -> VarDictionary {
        let (Some(w), Some(_)) = (&self.walker, &self.terrain) else {
            return VarDictionary::new();
        };
        let slope = &w.slope;
        let [x, z] = slope.footing.slide;
        vdict! {
            "sliding" => slope.sliding,
            "wobble" => slope.wobble,
            "drive" => w.speed,
            "kept" => 1.0 - slope.held,
            "effort" => slope.effort,
            "slide" => Vector2::new(x, z),
            "lean" => Vector2::new(slope.lean[0], slope.lean[1]),
        }
    }

    /// Avance puis rend l'état : `position` (x, z), `heading`, `speed`, `turn_rate`,
    /// `acceleration`, `air` (0 sol, 1 armement, 2 vol), `height`, `rise`, `coil`, `breath`
    /// (0 à 1), `winded`, `swimming`, `crest` (cou relevé à la nage). En vol porté :
    /// `flying`, `bank`, `pitch`, `airspeed`, `stall`, `flap`, `beat` (en tours), `tuck`, `brake`, `load`. Partout : `altitude`, `under` (sous
    /// l'eau), `lungs`, `stumble`.
    #[func]
    fn advance(&mut self, wish: Vector2, speed: f64, floor: f64, delta: f64) -> VarDictionary {
        let Some(w) = &mut self.walker else {
            return VarDictionary::new();
        };
        let delta = (delta as f32).clamp(1e-4, 0.1);
        let (way, speed) = ([wish.x, wish.y], speed as f32);
        let floor = if let Some((ground, anchor)) = &self.terrain {
            let ground = ground.bind();
            let mut seen = ground.seen_from([anchor.x, anchor.y]);
            w.advance_on(way, speed, delta, |x, z| seen.height(x, z));
            f64::from(w.floor)
        } else {
            w.advance(way, speed, floor as f32, delta);
            floor
        };
        self.motion = body_rig::motion_of(w, floor);
        let aloft = w.aloft.unwrap_or_default();
        vdict! {
            "position" => Vector2::new(w.position[0], w.position[1]),
            "heading" => w.heading,
            "speed" => w.true_speed(),
            "turn_rate" => w.turn_rate,
            "acceleration" => w.acceleration,
            "air" => w.air as i64,
            "height" => w.height,
            "rise" => w.rise,
            "coil" => w.coil,
            "breath" => w.breath,
            "winded" => w.winded,
            "swimming" => w.swimming(),
            "flying" => w.aloft.is_some(),
            "bank" => aloft.bank,
            "pitch" => self.motion.pitch,
            "crest" => self.motion.crest,
            "airspeed" => aloft.airspeed,
            "stall" => aloft.stall,
            "flap" => aloft.flap,
            "beat" => aloft.phase,
            "tuck" => aloft.tuck,
            "brake" => aloft.brake,
            "load" => aloft.load,
            "altitude" => w.altitude(),
            "under" => w.under,
            "lungs" => w.lungs,
            "stumble" => w.stumble,
        }
    }

    fn place(&self, p: glam::Vec3) -> Vector3 {
        Vector3::new(p.x, p.y + self.lift, p.z)
    }

    fn skin_dictionary(&self, skin: &Dressed) -> VarDictionary {
        let mesh = &skin.mesh;
        let way = |v: glam::Vec3| Vector3::new(v.x, v.y, v.z);
        let vertices: PackedVector3Array = mesh.positions.iter().map(|p| self.place(*p)).collect();
        let rest: PackedFloat32Array = (mesh.positions.iter())
            .flat_map(|p| [p.x, p.y + self.lift, p.z])
            .collect();
        let normals: PackedVector3Array = mesh.normals.iter().map(|n| way(*n)).collect();
        let coat: PackedFloat32Array = (skin.coat.iter())
            .flat_map(|c| [c.pattern, c.dorsal, c.thin, c.curve])
            .collect();
        let bones: PackedInt32Array = (mesh.weights.iter())
            .flat_map(|w| w.bones.map(i32::from))
            .collect();
        let weights: PackedFloat32Array = mesh.weights.iter().flat_map(|w| w.weights).collect();
        // Souffle, puis os dominant et gonflement de son muscle.
        let life: PackedVector2Array = (skin.coat.iter())
            .map(|c| Vector2::new(c.breath, 0.0))
            .collect();
        let muscle: PackedVector2Array = (skin.coat.iter().zip(&mesh.weights))
            .map(|(c, w)| Vector2::new(f32::from(w.bones[0]), c.swell))
            .collect();
        // Godot attend le sens horaire vu de l'extérieur.
        let indices: PackedInt32Array = (mesh.indices.as_chunks::<3>().0.iter())
            .flat_map(|t| [t[0] as i32, t[2] as i32, t[1] as i32])
            .collect();
        // Les niveaux, sur les mêmes sommets : clé, l'écart en mètres que le moteur compare au pixel.
        let mut lods = VarDictionary::new();
        for level in &skin.levels {
            let faces: PackedInt32Array = (level.indices.as_chunks::<3>().0.iter())
                .flat_map(|t| [t[0] as i32, t[2] as i32, t[1] as i32])
                .collect();
            lods.set(level.reach, &faces);
        }
        let mut eyes = Array::<VarDictionary>::new();
        for eye in &skin.eyes {
            eyes.push(&vdict! {
                // Os qui porte l'œil, dans l'ordre de `bones()`.
                "bone" => eye.bone as i64,
                "center" => self.place(eye.center),
                "out" => way(eye.out),
                "up" => way(eye.up),
                "forward" => way(eye.forward),
                "radius" => eye.radius,
            });
        }
        let [snout, slit, length, slope] = skin.mouth;
        let [x, y, z, r] = skin.nostril;
        let horn = match &mesh.horn {
            horn if horn.is_empty() => mesh.positions.len(),
            horn => horn.start,
        };
        // Une tête modelée par la faune : sa bouche est dans le maillage.
        let face = self.recipe.as_ref().and_then(creature_mesh::face);
        let [corner, top, low] = creature_mesh::coat::lid_open(&skin.eyes);
        let beaked = face.is_some_and(|f| f.kind == creature_mesh::HeadKind::Beak);
        let trunked = face.is_some_and(|f| has_trunk(&f));
        vdict! {
            "sculpted" => face.is_some(),
            "smile" => Vector2::new(skin.smile[0], skin.smile[1]),
            "lid_open" => Vector3::new(corner, top, low),
            "beaked" => beaked,
            "trunked" => trunked,
            "vertices" => &vertices,
            "normals" => &normals,
            "rest" => &rest,
            "coat" => &coat,
            "bones" => &bones,
            "weights" => &weights,
            "life" => &life,
            "muscle" => &muscle,
            "indices" => &indices,
            // Le premier sommet de corne : la corne finit la liste (`BodyCarcass.wear`).
            "horn" => horn as i64,
            "lods" => &lods,
            "head" => skin.head as i64,
            "eyes" => &eyes,
            "mouth" => Vector4::new(snout, slit + self.lift, length, slope),
            "nostril" => Vector4::new(x, y + self.lift, z, r),
        }
    }
}

/// Une trompe pend devant la lèvre : la fente peinte par la peau s'arrête avant elle.
fn has_trunk(face: &Face) -> bool {
    face.form == HeadForm::Trunk
}

/// Les clés de `CreatureBody.capabilities()`.
pub(crate) fn capabilities_dictionary(c: &Capabilities) -> VarDictionary {
    let si = |v: u64| v as f64 / 1_000.0;
    let or_inf = |v: Option<u64>| v.map_or(f64::INFINITY, si);
    vdict! {
        "mass" => si(c.mass_g),
        "legs" => i64::from(c.ground.legs),
        "leg_length" => si(c.ground.leg_length_mm),
        "walk" => si(c.ground.walk_mm_s),
        "run_from" => si(c.ground.run_from_mm_s),
        "gallop_from" => or_inf(c.ground.gallop_from_mm_s),
        "cruise" => si(c.ground.cruise_mm_s),
        "sprint" => si(c.ground.sprint_mm_s),
        "sprint_time" => or_inf(c.ground.sprint_ms),
        "jump_speed" => si(c.jump.speed_mm_s),
        "jump_height" => si(c.jump.height_mm),
        "jump_length" => si(c.jump.running_length_mm),
        "can_fly" => c.flight.mode != creature_core::capabilities::Flight::None,
        "flight" => format!("{:?}", c.flight.mode),
        "flight_limit" => format!("{:?}", c.flight.limit),
        "wing_area" => c.wings.area_mm2 as f64 * 1e-6,
        "wing_span" => si(c.wings.span_mm),
        "stall_speed" => si(c.flight.min_mm_s),
        "fly_speed" => si(c.flight.cruise_mm_s),
        "glide_ratio" => si(c.wings.soar_ratio_pm),
        "beat" => si(c.wings.beat_mhz),
        "flap_time" => or_inf(c.wings.flap_ms),
        "swim" => si(c.swim.surface_mm_s),
        "swim_mode" => format!("{:?}", c.swim.mode),
        "dive" => si(c.swim.dive_mm_s),
        "breath_hold" => or_inf(c.swim.breath_hold_ms),
        "dig" => si(c.dig.speed_mm_s[1]),
        "climb" => si(c.climb.speed_mm_s),
        "safe_fall" => si(c.safe_fall_mm()),
        "dig_soft" => si(c.dig.speed_mm_s[0]),
        "senses" => &senses_dictionary(&c.senses),
    }
}

/// Les sens dans les unités de Godot : radians, mètres, parts.
#[derive(Clone, Copy, Debug, PartialEq)]
struct SensesValues {
    field: f64,
    overlap: f64,
    blind_rear: f64,
    eye_height: f64,
    night: f64,
    mouth_reach: f64,
    bite: f64,
    head_down: bool,
    diet: i64,
}

impl SensesValues {
    fn of(s: &Senses) -> Self {
        let angle = |degrees: u64| (degrees as f64).to_radians();
        let si = |v: u64| v as f64 / 1_000.0;
        Self {
            field: angle(s.field_deg),
            overlap: angle(s.overlap_deg),
            blind_rear: angle(s.blind_rear),
            eye_height: si(s.eye_height_mm),
            night: si(s.night_pm),
            mouth_reach: si(s.mouth_reach_mm),
            bite: si(s.bite_pm),
            head_down: s.head_down,
            diet: diet_code(s.diet),
        }
    }

    /// `None` si une valeur est négative, infinie ou si le régime est inconnu.
    fn senses(&self) -> Option<Senses> {
        let whole = |v: f64| (v.is_finite() && v >= 0.0).then(|| v.round() as u64);
        let degrees = |v: f64| whole(v.to_degrees());
        let milli = |v: f64| whole(v * 1_000.0);
        Some(Senses {
            field_deg: degrees(self.field)?,
            overlap_deg: degrees(self.overlap)?,
            blind_rear: degrees(self.blind_rear)?,
            eye_height_mm: milli(self.eye_height)?,
            night_pm: milli(self.night)?,
            mouth_reach_mm: milli(self.mouth_reach)?,
            bite_pm: milli(self.bite)?,
            head_down: self.head_down,
            diet: match self.diet {
                0 => None,
                code => Some(Diet::from_code(u8::try_from(code).ok()?)?),
            },
        })
    }
}

/// La forme `senses` de `CreatureBody.capabilities()`.
pub(crate) fn senses_dictionary(s: &Senses) -> VarDictionary {
    let v = SensesValues::of(s);
    vdict! {
        "field" => v.field,
        "overlap" => v.overlap,
        "blind_rear" => v.blind_rear,
        "eye_height" => v.eye_height,
        "night" => v.night,
        "mouth_reach" => v.mouth_reach,
        "bite" => v.bite,
        "head_down" => v.head_down,
        "diet" => v.diet,
    }
}

/// L'inverse de [`senses_dictionary`] ; toutes les clés sont attendues.
pub(crate) fn senses_in(dict: &VarDictionary) -> Option<Senses> {
    let number = |key: &str| dict.get(key)?.try_to::<f64>().ok();
    SensesValues {
        field: number("field")?,
        overlap: number("overlap")?,
        blind_rear: number("blind_rear")?,
        eye_height: number("eye_height")?,
        night: number("night")?,
        mouth_reach: number("mouth_reach")?,
        bite: number("bite")?,
        head_down: dict.get("head_down")?.try_to::<bool>().ok()?,
        diet: dict.get("diet")?.try_to::<i64>().ok()?,
    }
    .senses()
}

/// 0 : la recette n'en dit rien.
pub(crate) fn diet_code(diet: Option<Diet>) -> i64 {
    diet.map_or(0, |d| i64::from(d.code()))
}

fn packed(recipe: Option<Recipe>) -> PackedByteArray {
    recipe.map_or_else(PackedByteArray::new, |r| {
        PackedByteArray::from(encode(&r).as_slice())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Vraie pour une trompe, fausse pour toute autre tête et pour les corps de départ, qui n'en ont pas.
    #[test]
    fn only_a_trunk_stops_the_mouth_line() {
        for kind in creature_mesh::HeadKind::ALL {
            let plain = Face::plain(kind);
            assert!(!has_trunk(&plain), "{kind:?}");
            let form = HeadForm::Trunk;
            assert!(has_trunk(&Face { form, ..plain }), "{kind:?}");
            let form = HeadForm::Star;
            assert!(!has_trunk(&Face { form, ..plain }), "{kind:?}");
        }
        for recipe in families::all().unwrap() {
            let face = creature_mesh::face(&recipe);
            assert!(!face.is_some_and(|f| has_trunk(&f)));
        }
    }

    #[test]
    fn senses_survive_the_trip_to_godot_and_back() {
        for degrees in 0..=360 {
            let senses = Senses {
                field_deg: degrees,
                overlap_deg: degrees / 3,
                blind_rear: 360 - degrees,
                eye_height_mm: 437,
                night_pm: 575,
                mouth_reach_mm: 351,
                bite_pm: 24,
                head_down: true,
                diet: Some(Diet::Omnivore),
            };
            assert_eq!(SensesValues::of(&senses).senses(), Some(senses));
        }
        let broken = SensesValues {
            night: f64::NAN,
            ..SensesValues::of(&Senses::default())
        };
        assert!(broken.senses().is_none());
    }

    /// La bouche vient avec toute peau complète ; la table, une fois par peau gardée, et jamais d'un calcul
    /// arrêté. Une ébauche n'a ni l'une ni l'autre.
    #[test]
    fn a_whole_skin_brings_its_mouth_and_its_flesh_once() {
        let pattern = Pattern {
            feed: 0.037,
            kill: 0.0605,
            axis: 1.0,
            steps: 40,
            seed: 9,
        };
        let worn = (pattern, Marks::default());
        let recipe =
            creature_mesh::fauna::hunter_body(creature_mesh::fauna::HunterKind::Runner, 4, 0, 0);
        let (go, halt) = (Stop::default(), Stop::default());
        halt.raise();
        assert!(draft_of(&recipe, &worn, &go).unwrap().mouth.is_none());
        let skin = skin_of(&recipe, &worn, false, &go).unwrap();
        assert!(skin.mouth.is_some() && skin.flesh.get().is_none());
        skin.read_flesh(&recipe, &halt);
        assert!(skin.flesh.get().is_none(), "a stopped table is not kept");
        skin.read_flesh(&recipe, &go);
        let table = skin.flesh.get().unwrap().clone().expect("a table");
        assert!(table.is_sound());
        // La même peau pour la bête suivante : la même table.
        let again = skin_of(&recipe, &worn, false, &go).unwrap();
        again.read_flesh(&recipe, &go);
        assert!(Arc::ptr_eq(
            &table,
            again.flesh.get().unwrap().as_ref().unwrap()
        ));
    }

    #[test]
    fn a_new_face_on_a_kept_body_matches_a_full_dress() {
        let pattern = Pattern {
            feed: 0.037,
            kill: 0.0605,
            axis: 1.0,
            steps: 40,
            seed: 7,
        };
        let worn = (pattern, Marks::default());
        let full =
            creature_mesh::fauna::hunter_body(creature_mesh::fauna::HunterKind::Runner, 3, 0, 0);
        assert!(!full.parts().is_empty());
        let bare = Recipe::with_parts(full.segments().to_vec(), Vec::new(), None).unwrap();
        // Le corps sans visage d'abord : la recette entière reprend ensuite le corps gardé.
        for recipe in [&bare, &full] {
            let skin = skin_of(recipe, &worn, false, &Stop::default()).unwrap();
            let mesh = creature_mesh::build(recipe, Quality::Baked).unwrap();
            let whole = creature_mesh::dress(mesh, &pattern);
            assert_eq!(skin.mesh.positions, whole.mesh.positions);
            assert_eq!(skin.mesh.parts, whole.mesh.parts);
            assert_eq!(format!("{:?}", skin.coat), format!("{:?}", whole.coat));
            assert_eq!(format!("{:?}", skin.eyes), format!("{:?}", whole.eyes));
        }
        // L'ébauche : mêmes os, moins de sommets.
        let (draft, whole) = (
            draft_of(&full, &worn, &Stop::default()).unwrap(),
            skin_of(&full, &worn, false, &Stop::default()).unwrap(),
        );
        assert_eq!(
            draft.mesh.skeleton.bones.len(),
            whole.mesh.skeleton.bones.len()
        );
        assert!(draft.mesh.positions.len() < whole.mesh.positions.len());
    }

    /// Une peau arrêtée ne laisse rien en mémoire ; avec et sans niveaux, deux peaux gardées à part.
    #[test]
    fn a_stopped_skin_is_not_kept_and_levels_are_asked_for() {
        let pattern = Pattern {
            feed: 0.037,
            kill: 0.0605,
            axis: 1.0,
            steps: 40,
            seed: 8,
        };
        let pattern = (pattern, Marks::default());
        let recipe = families::slab().unwrap();
        let (halted, idle) = (Stop::default(), Stop::default());
        halted.raise();
        assert!(skin_of(&recipe, &pattern, true, &halted).is_none());
        assert!(draft_of(&recipe, &pattern, &halted).is_none());
        let plain = skin_of(&recipe, &pattern, false, &idle).unwrap();
        let far = skin_of(&recipe, &pattern, true, &idle).unwrap();
        assert!(plain.levels.is_empty() && !far.levels.is_empty());
        assert_eq!(plain.mesh.positions, far.mesh.positions);
        // Même corps, autre robe : une autre peau, jamais celle qu'on a gardée.
        let striped = (pattern.0, Marks::from_code(2 | 120 << 8));
        let striped = skin_of(&recipe, &striped, false, &idle).unwrap();
        assert!(format!("{:?}", striped.coat) != format!("{:?}", plain.coat));
        // L'éventail vole, la dalle non.
        let wing = |r: &Recipe| winged(r, &Skeleton::of(r));
        assert!(wing(&families::fan_wing().unwrap()) && !wing(&recipe));
    }

    #[test]
    fn cache_shares_values_and_drops_the_oldest() {
        let cache = Cache::<usize, usize>::new(4);
        assert!(cache.get_or_compute(0, || None).is_none());
        let first = cache.get_or_compute(0, || Some(0)).unwrap();
        let again = cache.get_or_compute(0, || unreachable!()).unwrap();
        assert!(Arc::ptr_eq(&first, &again));
        for key in 1..=4 {
            cache.get_or_compute(key, || Some(key));
        }
        let rebuilt = cache.get_or_compute(0, || Some(0)).unwrap();
        assert!(!Arc::ptr_eq(&first, &rebuilt));
    }

    /// Resservie, la plus ancienne reste ; celle que personne n'a redemandée sort à sa place.
    #[test]
    fn a_value_served_again_outlives_an_older_one_never_served_again() {
        let cache = Cache::<usize, usize>::new(3);
        let first = cache.get_or_compute(0, || Some(0)).unwrap();
        for key in 1..3 {
            cache.get_or_compute(key, || Some(key));
        }
        cache.get_or_compute(0, || unreachable!()).unwrap();
        cache.get_or_compute(3, || Some(3)).unwrap();
        for key in [0, 2, 3] {
            let kept = cache.get_or_compute(key, || unreachable!()).unwrap();
            assert_eq!(*kept, key);
        }
        assert!(cache.get_or_compute(1, || None).is_none());
        let again = cache.get_or_compute(0, || unreachable!()).unwrap();
        assert!(Arc::ptr_eq(&first, &again));
    }
}
