//! Un corps mort pour Godot : `creature_mesh::rig::Carcass` (spec 034). Le pont ne fait que convertir ;
//! aucune règle ici. Classe à part de `BodyRig` : une carcasse se couche sans corps qui marche, et la
//! pose vivante peut venir du pont comme de `rig.gd`. Mètres, secondes, radians, Y vers le haut.
//!
//! **Fil d'exécution : le fil principal seulement.** Une entrée refusée prévient et ne change rien.

use std::sync::Arc;

use creature_mesh::glam::{Mat3, Quat, Vec2, Vec3};
use creature_mesh::rig::{
    BodyPlan, Capsule, Carcass, Flesh, Fold, Frame, Hide, Hold, Hollow, Maw, Print, Rest, Ring,
    Touch, Tug,
};
use creature_mesh::SkinWeights;
use godot::builtin::{Basis, Transform3D};
use godot::classes::{PhysicsDirectSpaceState3D, PhysicsRayQueryParameters3D};
use godot::prelude::*;

use crate::creature::CreatureBody;

/// La carcasse d'un corps. Une instance par corps.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct BodyCarcass {
    base: Base<RefCounted>,
    plan: Option<Arc<BodyPlan>>,
    capsules: Vec<Capsule>,
    touch: Touch,
    dead: Option<Carcass>,
    /// La peau où l'on mord ([`Self::wear`]), les creux de la dernière liste, et ceux qui tirent.
    hide: Option<Hide>,
    hollows: Vec<(Print, Hollow)>,
    tug: Tug,
    /// La place que chacun tient, jusqu'à sa prise suivante.
    held: Vec<(u32, Hollow)>,
}

#[godot_api]
impl BodyCarcass {
    /// Lit le corps. `thick`, `taper` : capsules de `flesh.gd` ; `points`, `bones`, `weights` : la peau au
    /// repos (`feet_mesh` de `creature.gd`), autant d'os par point que de poids. Peau vide : le corps se
    /// pose sur ses capsules, un peu trop haut. Faux si le corps est refusé.
    #[func]
    fn setup(
        &mut self,
        body: Option<Gd<CreatureBody>>,
        thick: PackedFloat32Array,
        taper: PackedFloat32Array,
        points: PackedVector3Array,
        bones: PackedInt32Array,
        weights: PackedFloat32Array,
    ) -> bool {
        let Some(body) = body else {
            return refuse("setup: no body");
        };
        let bound = body.bind();
        let Some((recipe, skeleton, _)) = bound.anatomy() else {
            return refuse("setup: no recipe loaded");
        };
        let mut plan = match BodyPlan::read(recipe, skeleton) {
            Ok(plan) => plan,
            Err(why) => return refuse(&format!("setup: {why}")),
        };
        plan.find_mast(bound.eye_bones());
        let count = plan.bones.len();
        let pairs = thick.as_slice().iter().zip(taper.as_slice());
        let measured: Vec<Capsule> = pairs
            .map(|(&thick, &taper)| Capsule { thick, taper })
            .filter(|c| c.thick.is_finite() && c.taper.is_finite())
            .collect();
        self.capsules = if measured.len() == count {
            measured
        } else {
            Flesh::bare(&plan)
        };
        let held = main_bones(points.len(), bones.as_slice(), weights.as_slice());
        let skin = points.as_slice().iter().map(|p| vec3(*p)).zip(held);
        self.touch = Touch::of(&plan, skin.filter(|(p, _)| p.is_finite()));
        self.plan = Some(Arc::new(plan));
        self.dead = None;
        self.hide = None;
        self.hollows.clear();
        self.tug = Tug::default();
        self.held.clear();
        true
    }

    /// Couche le corps tout de suite. `rest` : milieu du corps, au sol ; `side` : flanc au sol, −1 le
    /// gauche, 1 le droit. Sans effet, et vrai, si ce corps est déjà mort.
    #[func]
    fn lie_dead(
        &mut self,
        rest: Vector3,
        heading: f64,
        side: i64,
        seed: i64,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
    ) -> bool {
        if self.dead.is_some() {
            return true;
        }
        let Some(plan) = self.plan.clone() else {
            return refuse("lie_dead: call setup first");
        };
        let Some(space) = space else {
            return refuse("lie_dead: no physics space");
        };
        if !rest.is_finite() || !heading.is_finite() {
            return refuse("lie_dead: the place is not finite");
        }
        let rest = Rest {
            at: vec3(rest),
            heading,
            side: if side < 0 { -1.0 } else { 1.0 },
            seed: seed as u64,
        };
        let capsules = self.capsules.clone();
        self.dead = Some(Carcass::lying(
            plan,
            capsules,
            &self.touch,
            rest,
            &mut ground(space),
        ));
        true
    }

    /// Le corps tombe de `living` (la pose montrée, os par os, dans le monde) et finit en `rest`, comme
    /// `lie_dead`. `folds` : ses ailes, dictionnaires de `BodyRig.folds` ; `pace` : son élan au sol, en
    /// m/s (x, z).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn die(
        &mut self,
        living: Array<Transform3D>,
        folds: Array<VarDictionary>,
        pace: Vector2,
        rest: Vector3,
        heading: f64,
        side: i64,
        seed: i64,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
    ) -> bool {
        if self.dead.is_some() {
            return true;
        }
        if !self.lie_dead(rest, heading, side, seed, space.clone()) {
            return false;
        }
        let (Some(dead), Some(space)) = (self.dead.take(), space) else {
            return false;
        };
        let living: Vec<Frame> = living.iter_shared().map(frame).collect();
        let folds: Vec<Fold> = folds.iter_shared().map(|read| fold(&read)).collect();
        let pace = Vec2::new(pace.x, pace.y);
        self.dead = Some(dead.fall(&living, &folds, pace, &mut ground(space)));
        true
    }

    /// Une image de chute : pose de chaque os dans le monde. Une fois couché, rien ne se calcule.
    #[func]
    fn advance(
        &mut self,
        delta: f64,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
    ) -> Array<Transform3D> {
        let (Some(dead), Some(space)) = (&mut self.dead, space) else {
            return Array::new();
        };
        let pose = dead.advance(delta, &mut ground(space));
        pose.iter().map(transform).collect()
    }

    #[func]
    fn is_dead(&self) -> bool {
        self.dead.is_some()
    }

    #[func]
    fn is_settled(&self) -> bool {
        self.dead.as_ref().is_some_and(Carcass::is_settled)
    }

    /// Où poser la gueule ; `from` : sa place. `Vector3.INF` sur un corps vivant.
    #[func]
    fn feeding_point(&self, from: Vector3) -> Vector3 {
        let dead = self.dead.as_ref().filter(|_| from.is_finite());
        dead.map_or(Vector3::INF, |d| vector(d.feeding_point(vec3(from))))
    }

    /// `front`, `back`, `girth`, `tall` du corps couché, en mètres, depuis sa place. Vide s'il vit.
    #[func]
    fn lying_frame(&self) -> VarDictionary {
        let Some(dead) = &self.dead else {
            return VarDictionary::new();
        };
        let [front, back, girth, tall] = dead.frame();
        vdict! { "front" => front, "back" => back, "girth" => girth, "tall" => tall }
    }

    /// Les ailes, mêmes clés que `BodyRig.folds`.
    #[func]
    fn folds(&self) -> Array<VarDictionary> {
        let folds = self.dead.iter().flat_map(Carcass::folds);
        folds.map(fold_dictionary).collect()
    }

    /// L'origine du monde change : la carcasse reste à sa place.
    #[func]
    fn shift(&mut self, by: Vector3) {
        if let Some(dead) = self.dead.as_mut().filter(|_| by.is_finite()) {
            dead.shift(vec3(by));
            self.tug.shift(vec3(by));
        }
    }

    // --- La carcasse entamée (spec 054). Une place a les clés de `HerdSim` : `bone`, `along_pm`, `turn_pm`,
    // --- `at_mm`, `way`. `docs/systemes/creatures-mort.md`, « Mordre et tirer ».

    /// La peau où l'on mord, une fois, avant tout ce qui suit : celle de `setup`, ses normales, ses triangles
    /// (sens de Godot ; ceux des voiles sont écartés) et son premier sommet de corne.
    #[func]
    fn wear(
        &mut self,
        points: PackedVector3Array,
        normals: PackedVector3Array,
        triangles: PackedInt32Array,
        horn: i64,
        bones: PackedInt32Array,
        weights: PackedFloat32Array,
    ) -> bool {
        let Some(plan) = &self.plan else {
            return refuse("wear: call setup first");
        };
        let count = points.len();
        let Some(weights) = skin_weights(bones.as_slice(), weights.as_slice(), plan.bones.len())
        else {
            return refuse("wear: bad weights");
        };
        let finite = points.as_slice().iter().all(|p| p.is_finite());
        if count == 0 || normals.len() != count || weights.len() != count || !finite {
            return refuse("wear: the lists do not go together");
        }
        let all = |list: &PackedVector3Array| list.as_slice().iter().map(|p| vec3(*p)).collect();
        // Godot tourne dans l'autre sens.
        let triangles = triangles.as_slice().as_chunks::<3>().0.iter();
        let triangles = triangles.map(|t| [t[0], t[2], t[1]].map(|i| i as u32));
        let horn = usize::try_from(horn).unwrap_or(count).min(count);
        self.hide = Some(Hide::worn(
            all(&points),
            all(&normals),
            weights,
            triangles,
            horn..count,
        ));
        self.hollows.clear();
        true
    }

    /// La place de peau sous une gueule : `at`, le milieu de la bouche ; `ahead`, vers où va le museau ; `up`,
    /// l'axe où s'ouvre la mâchoire. Rend la place, et `point`, `normal` : où elle est, dans le monde. Vide :
    /// pas de carcasse couchée, ou rien que du sol. Balaie toute la peau : au geste, pas à chaque image.
    #[func]
    fn under(
        &self,
        at: Vector3,
        ahead: Vector3,
        up: Vector3,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
    ) -> VarDictionary {
        let none = VarDictionary::new();
        let (Some((plan, hide, dead)), Some(space)) = (self.bitten(), space) else {
            return none;
        };
        if !(at.is_finite() && ahead.is_finite() && up.is_finite()) {
            return none;
        }
        let maw = Maw {
            at: vec3(at),
            ahead: vec3(ahead),
            up: vec3(up),
        };
        let mut ground = ground(space);
        let reach = Vec3::Y * 2.0 * plan.hip_height as f32;
        let height =
            |p: Vec3| ground(p + reach, p - reach).map_or(f32::NEG_INFINITY, |hit| hit.0.y);
        let posed = hide.posed(plan, dead.pose());
        let Some(place) = hide.under(plan, &posed, maw, height) else {
            return none;
        };
        vdict! {
            "bone" => place.bone as i64,
            "along_pm" => i64::from(place.along_pm),
            "turn_pm" => i64::from(place.turn_pm),
            "at_mm" => whole(place.at_mm.map(i32::from)),
            "way" => whole(place.way.map(i32::from)),
            "point" => vector(place.point),
            "normal" => vector(place.normal),
        }
    }

    /// Où est une place, sur le corps tel qu'il est posé : `point`, `normal`, et `ahead`, le sens que suit la
    /// tête. Après `HerdSim.aim`, qui peut avoir tourné ce sens. Vide si rien ne la porte.
    #[func]
    fn shown(&self, place: VarDictionary) -> VarDictionary {
        let Some((plan, hide, dead)) = self.bitten() else {
            return VarDictionary::new();
        };
        let Some(hollow) = print(&place, [1, 1, 0]).and_then(|p| hide.hollow(plan, p)) else {
            return VarDictionary::new();
        };
        let (turn, at) = hide.carried(plan, dead.pose(), &hollow);
        vdict! {
            "point" => vector(at),
            "normal" => vector(turn * hollow.away),
            "ahead" => vector(turn * hollow.ahead),
        }
    }

    /// La liste `bites` de `HerdSim.carcasses()`, telle que `wounds.gd` la veut pour `mark`. Une bouchée que
    /// la peau ne porte pas n'y est pas. Seules les neuves et les agrandies se calculent.
    #[func]
    fn hollows(&mut self, bites: Array<VarDictionary>) -> Array<VarDictionary> {
        let was = std::mem::take(&mut self.hollows);
        let Some((plan, hide, _)) = self.bitten() else {
            return Array::new();
        };
        let mut made = Vec::new();
        let mut told = Array::new();
        for bite in bites.iter_shared() {
            let wide = ["wide_mm", "long_mm", "tear_mm"].map(|key| mm(&bite, key));
            let Some(print) = print(&bite, wide) else {
                continue;
            };
            let kept = was.iter().find(|old| old.0 == print).map(|old| old.1);
            let Some(hollow) = kept.or_else(|| hide.hollow(plan, print)) else {
                continue;
            };
            let ring = Ring::of(plan, print.bone);
            let axis = ring.point(ring.read(hollow.at).0);
            made.push((print, hollow));
            told.push(&vdict! {
                "at" => vector(hollow.at),
                "away" => vector(hollow.away),
                "ahead" => vector(hollow.ahead),
                "wide" => hollow.wide,
                "long" => hollow.long,
                "tear" => hollow.tear,
                "deep" => f32::from(mm(&bite, "deep_mm")) * 0.001,
                "sag" => vector(Vec3::from(hollow.sag)),
                "fibre" => vector(hollow.fibre),
                "edge" => hollow.edge,
                "mouth" => number(&bite, "mouth"),
                "layer" => number(&bite, "layer"),
                "thick" => hollow.at.distance(axis),
            });
        }
        self.hollows = made;
        told
    }

    /// Du repos à la pose, la rotation de chacun des creux de `hollows`, dans le même ordre : pour
    /// `wounds.carry`. `skeleton` : la place du squelette dans le monde.
    #[func]
    fn turns(&self, skeleton: Transform3D) -> Array<Quaternion> {
        let Some((plan, hide, dead)) = self.bitten() else {
            return Array::new();
        };
        let skeleton = frame(skeleton);
        let hollows = self.hollows.iter();
        hollows
            .map(|(_, hollow)| turned(hide.carried(plan, dead.pose(), hollow).0, &skeleton))
            .collect()
    }

    /// Une gueule prend la peau en `place` et tirera vers `toward` (monde). `mass` : celle du mangeur, en
    /// kilos ; `wide` : la largeur de son empreinte, en mètres. À chaque prise et à chaque reprise. Faux : rien
    /// ne bougera (pas de peau là, ou quatre gueules tirent déjà).
    #[func]
    fn grip(
        &mut self,
        eater: i64,
        place: VarDictionary,
        toward: Vector3,
        mass: f64,
        wide: f64,
    ) -> bool {
        let (Some((plan, hide, dead)), Ok(eater)) = (self.bitten(), u32::try_from(eater)) else {
            return false;
        };
        let Some(print) = print(&place, [1, 1, 0]) else {
            return false;
        };
        let Some(hollow) = hide.hollow(plan, print) else {
            return false;
        };
        let hold = Hold {
            eater,
            bone: print.bone,
            at_rest: hollow.at,
            at: hide.carried(plan, &dead.laid().pose, &hollow).1,
            toward: vec3(toward),
            mass,
            wide,
        };
        let mut tug = std::mem::take(&mut self.tug);
        let held = self.dead.as_ref().is_some_and(|dead| tug.grip(dead, hold));
        self.tug = tug;
        if held {
            self.held.retain(|other| other.0 != eater);
            self.held.push((eater, hollow));
        }
        held
    }

    /// À quel point ce mangeur tire : `pull_pm` de `HerdSim.grips()`, de 0 à 1000.
    #[func]
    fn pull(&mut self, eater: i64, pull_pm: i64) {
        if let Ok(eater) = u32::try_from(eater) {
            self.tug.pull(eater, pull_pm as f64 * 0.001);
        }
    }

    /// Ce mangeur ne tient plus rien : la chair a cédé, ou il lâche. Le corps revient tout seul.
    #[func]
    fn let_go(&mut self, eater: i64) {
        if let Ok(eater) = u32::try_from(eater) {
            self.tug.let_go(eater);
        }
    }

    /// Vrai quand plus personne ne tire et que tout est revenu : `stir` n'a plus rien à faire.
    #[func]
    fn is_still(&self) -> bool {
        self.tug.is_still()
    }

    /// Une image d'un corps couché qu'on tire : la pose de chaque os, comme `advance`.
    #[func]
    fn stir(
        &mut self,
        delta: f64,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
    ) -> Array<Transform3D> {
        let (Some(dead), Some(space)) = (&mut self.dead, space) else {
            return Array::new();
        };
        let pose = dead.stir(&mut self.tug, delta, &mut ground(space));
        pose.iter().map(transform).collect()
    }

    /// La peau que tire ce mangeur, pour `wounds.tug`, dans le repère de `skeleton` : `at` au repos, `on` posé,
    /// `by` l'étirement, `across` le travers de la gueule au repos, `turn` du repos à la pose. Vide quand elle
    /// est revenue.
    #[func]
    fn strain(&self, eater: i64, skeleton: Transform3D) -> VarDictionary {
        let none = VarDictionary::new();
        let (Some((plan, hide, dead)), Ok(eater)) = (self.bitten(), u32::try_from(eater)) else {
            return none;
        };
        let skeleton = frame(skeleton);
        let held = self.held.iter().find(|held| held.0 == eater);
        let (Some(pulled), Some((_, hollow))) = (self.tug.strain(eater, &skeleton), held) else {
            return none;
        };
        let turn = turned(hide.carried(plan, dead.pose(), hollow).0, &skeleton);
        vdict! {
            "at" => vector(pulled.at_rest),
            "on" => vector(pulled.posed),
            "by" => vector(pulled.by),
            "across" => vector(hollow.away.cross(hollow.ahead)),
            "turn" => turn,
        }
    }

    /// Les os du tronc qui portent des côtes : la seule source, pour la table de chair comme pour l'image.
    #[func]
    fn ribbed(body: Option<Gd<CreatureBody>>) -> PackedInt32Array {
        let Some(body) = body else {
            return PackedInt32Array::new();
        };
        let bound = body.bind();
        let plan = bound
            .anatomy()
            .and_then(|(recipe, skeleton, _)| BodyPlan::read(recipe, skeleton).ok());
        let bones = plan.iter().flat_map(|plan| plan.ribbed());
        bones.map(|bone| *bone as i32).collect()
    }
}

impl BodyCarcass {
    /// Un corps couché, avec sa peau. Rien pendant la chute : aucune gueule ne suit un corps qui tombe.
    fn bitten(&self) -> Option<(&BodyPlan, &Hide, &Carcass)> {
        let dead = self.dead.as_ref().filter(|dead| dead.is_settled())?;
        Some((self.plan.as_deref()?, self.hide.as_ref()?, dead))
    }
}

/// Cette rotation du monde, lue depuis le squelette.
fn turned(world: Quat, skeleton: &Frame) -> Quaternion {
    let q = Quat::from_mat3(&(skeleton.basis.transpose() * Mat3::from_quat(world))).normalize();
    Quaternion::new(q.x, q.y, q.z, q.w)
}

/// Une place écrite, et l'étendue de la gueule : large, long, lanière.
fn print(told: &VarDictionary, [wide_mm, long_mm, tear_mm]: [u16; 3]) -> Option<Print> {
    let three = |key: &str| told.get(key)?.try_to::<Vector3i>().ok();
    let (at, way) = (three("at_mm")?, three("way").unwrap_or_default());
    let short = |v: i32| i16::try_from(v).ok();
    let byte = |v: i32| i8::try_from(v).ok();
    Some(Print {
        bone: usize::try_from(told.get("bone")?.try_to::<i64>().ok()?).ok()?,
        at_mm: [short(at.x)?, short(at.y)?, short(at.z)?],
        way: [byte(way.x)?, byte(way.y)?, byte(way.z)?],
        wide_mm,
        long_mm,
        tear_mm,
    })
}

fn number(told: &VarDictionary, key: &str) -> i64 {
    let value = told.get(key).and_then(|v| v.try_to::<i64>().ok());
    value.unwrap_or(0)
}

fn mm(told: &VarDictionary, key: &str) -> u16 {
    number(told, key).clamp(0, i64::from(u16::MAX)) as u16
}

fn whole([x, y, z]: [i32; 3]) -> Vector3i {
    Vector3i::new(x, y, z)
}

/// Quatre os et quatre poids par point. Rien si les listes ne vont pas ensemble, ou si un os n'existe pas.
fn skin_weights(bones: &[i32], weights: &[f32], count: usize) -> Option<Vec<SkinWeights>> {
    let (bones, rest) = bones.as_chunks::<4>();
    let (weights, over) = weights.as_chunks::<4>();
    if bones.len() != weights.len() || !rest.is_empty() || !over.is_empty() {
        return None;
    }
    let known = |bone: &i32| usize::try_from(*bone).is_ok_and(|bone| bone < count);
    let made = bones.iter().zip(weights).map(|(bones, weights)| {
        bones.iter().all(known).then(|| SkinWeights {
            bones: bones.map(|bone| bone as u16),
            weights: *weights,
        })
    });
    made.collect()
}

fn refuse(why: &str) -> bool {
    godot_warn!("BodyCarcass.{why}");
    false
}

/// Le sol de `space` : un rayon par question, mêmes réglages que les pieds de `BodyRig`.
fn ground(
    mut space: Gd<PhysicsDirectSpaceState3D>,
) -> impl FnMut(Vec3, Vec3) -> Option<(Vec3, Vec3)> {
    let mut ray = PhysicsRayQueryParameters3D::new_gd();
    move |from, to| {
        ray.set_from(vector(from));
        ray.set_to(vector(to));
        let hit = space.intersect_ray(&ray);
        let read = |key: &str| hit.get(key)?.try_to::<Vector3>().ok();
        Some((vec3(read("position")?), vec3(read("normal")?)))
    }
}

/// L'os que chaque point de peau suit le plus. Vide si les listes ne vont pas ensemble.
fn main_bones(points: usize, bones: &[i32], weights: &[f32]) -> Vec<usize> {
    if points == 0
        || bones.len() != weights.len()
        || !bones.len().is_multiple_of(points)
        || bones.is_empty()
    {
        return Vec::new();
    }
    let slots = bones.len() / points;
    let held = bones.chunks(slots).zip(weights.chunks(slots));
    held.map(|(bones, weights)| {
        let most = (0..slots).max_by(|a, b| weights[*a].total_cmp(&weights[*b]));
        most.map_or(0, |k| bones[k].max(0) as usize)
    })
    .collect()
}

// Copies de `body_rig.rs`, privées là-bas : à mettre en commun quand il sera libre.

fn fold_dictionary(fold: &Fold) -> VarDictionary {
    vdict! {
        "open" => fold.open,
        "rate" => fold.rate,
        "spar" => &packed(&fold.spar),
        "inner" => &packed(&fold.inner),
        "outer" => &packed(&fold.outer),
        "fan" => fold.fan,
        "arm" => fold.arm,
        "frame" => basis(&fold.frame),
    }
}

/// Ce que la chute lit d'une aile vivante : son ouverture seulement.
fn fold(read: &VarDictionary) -> Fold {
    let share = |key: &str| {
        let value = read.get(key).and_then(|v| v.try_to::<f64>().ok());
        value.filter(|v| v.is_finite()).unwrap_or(0.0)
    };
    Fold {
        open: share("open"),
        fan: share("fan"),
        arm: share("arm"),
        ..Fold::default()
    }
}

fn vector(v: Vec3) -> Vector3 {
    Vector3::new(v.x, v.y, v.z)
}

fn vec3(v: Vector3) -> Vec3 {
    Vec3::new(v.x, v.y, v.z)
}

fn basis(m: &Mat3) -> Basis {
    Basis::from_cols(vector(m.x_axis), vector(m.y_axis), vector(m.z_axis))
}

fn transform(frame: &Frame) -> Transform3D {
    Transform3D::new(basis(&frame.basis), vector(frame.origin))
}

fn frame(read: Transform3D) -> Frame {
    let [x, y, z] = [read.basis.col_a(), read.basis.col_b(), read.basis.col_c()];
    Frame {
        origin: vec3(read.origin),
        basis: Mat3::from_cols(vec3(x), vec3(y), vec3(z)),
    }
}

fn packed(points: &[Vec3]) -> PackedVector3Array {
    points.iter().copied().map(vector).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_point_follows_its_heaviest_bone() {
        let bones = [3, 5, 0, 7, 1, 0];
        let weights = [0.4, 0.6, 0.0, 0.2, 0.1, 0.7];
        assert_eq!(main_bones(2, &bones, &weights), vec![5, 0]);
        assert!(main_bones(2, &bones[..5], &weights[..5]).is_empty());
        assert!(main_bones(0, &[], &[]).is_empty());
    }

    #[test]
    fn weights_go_by_four_and_know_their_bones() {
        let made = skin_weights(&[1, 0, 2, 0], &[0.5, 0.3, 0.2, 0.0], 3).unwrap();
        assert_eq!(made[0].bones, [1, 0, 2, 0]);
        assert!(skin_weights(&[3, 0, 0, 0], &[1.0, 0.0, 0.0, 0.0], 3).is_none());
        assert!(skin_weights(&[-1, 0, 0, 0], &[1.0, 0.0, 0.0, 0.0], 3).is_none());
        assert!(skin_weights(&[0, 0, 0], &[1.0, 0.0, 0.0], 3).is_none());
    }
}
