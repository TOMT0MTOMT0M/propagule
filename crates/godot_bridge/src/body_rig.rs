//! La pose d'une créature pour Godot : `creature_mesh::rig`, portage de `locomotion/rig.gd`. Le pont
//! ne fait que convertir ; aucune règle ici. Mètres, secondes, radians, Y vers le haut. Mode
//! d'emploi : `docs/systemes/creatures-pose-rust.md`, « Classe `BodyRig` ».
//!
//! Une entrée refusée rend une valeur vide (ou `false`), ne change rien au corps et prévient une
//! seule fois par instance.
//!
//! **Fil d'exécution : le fil principal seulement**, comme `VeilSolver`.

use std::cell::Cell;
use std::sync::Arc;

use creature_core::{Capabilities, Recipe};
use creature_mesh::glam::{Mat3, Vec2, Vec3};
use creature_mesh::rig::{
    self, Ability, BodyPlan, Capsule, Flesh, Fold, Frame, Glance, Motion, Reach, Rig, SoftFlesh,
};
use creature_mesh::Skeleton;
use godot::builtin::{Basis, Quaternion, Transform3D};
use godot::classes::{PhysicsDirectSpaceState3D, PhysicsRayQueryParameters3D, Skeleton3D};
use godot::prelude::*;

use crate::creature::CreatureBody;
use crate::walker::{Air, Walker};

/// Valeurs par pas dans `footfalls()`.
const FOOTFALL: usize = 8;
/// Valeurs lues par `lead` : deux de position, puis `MOTION` de `rig_trace.gd` jusqu'à `under`.
const LED: usize = 26;
/// Rang de `crest` dans `lead`, après la glissade et la pente.
const LED_CREST: usize = LED + 4;
/// Longueur de la liste courte : `crest` suit `under`, glissade et pente viennent du corps.
const LED_SHORT: usize = LED + 1;

/// Rangs de ce que rend `frame` : bouche (xyz), écart à sa cible, corps prêt (0 ou 1), racine du tronc
/// (xyz), os du regard (place xyz, axe y xyz, numéro) ; puis `TONES` tonus, puis les pas.
const TOLD: usize = 15;
/// Taille du tableau de tonus du shader de peau.
const TONES: usize = 80;
/// Valeurs par patte dans `feet_flat()`.
const FOOT: usize = 8;

/// La pose d'un corps. Une instance par corps.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct BodyRig {
    base: Base<RefCounted>,
    body: Option<Gd<CreatureBody>>,
    puppet: Option<Puppet>,
    /// Un seul rayon, réutilisé par toutes les pattes. Réglages par défaut, comme `_ray` de `rig.gd` :
    /// toutes les couches, corps solides seulement, aucune exclusion, pas d'impact de l'intérieur.
    ray: Option<Gd<PhysicsRayQueryParameters3D>>,
    warned: Cell<bool>,
    /// Mouvement donné par le script (`lead`), à la place de celui du corps.
    led: Option<Motion>,
}

#[godot_api]
impl BodyRig {
    /// Lit le corps, déjà chargé et dont la peau est déjà prise (`take_skin` donne l'os des yeux,
    /// d'où le mât). `thick`, `taper` : capsules de `flesh.gd`, une valeur par os ; vides tous les
    /// deux : rayons de la recette. Faux si le corps est refusé : garder alors `rig.gd`. Appeler
    /// `reset` ensuite.
    #[func]
    fn setup(
        &mut self,
        body: Option<Gd<CreatureBody>>,
        thick: PackedFloat32Array,
        taper: PackedFloat32Array,
    ) -> bool {
        self.puppet = None;
        self.body = None;
        let Some(body) = body else {
            return self.refuse("setup: no body");
        };
        let made = {
            let bound = body.bind();
            match bound.anatomy() {
                Some((recipe, skeleton, able)) => Puppet::new(
                    recipe,
                    skeleton,
                    able,
                    bound.eye_bones(),
                    [thick.as_slice(), taper.as_slice()],
                ),
                None => Err("no recipe loaded".to_owned()),
            }
        };
        match made {
            Ok(puppet) => {
                self.puppet = Some(puppet);
                self.body = Some(body);
                self.ray = Some(PhysicsRayQueryParameters3D::new_gd());
                true
            }
            Err(why) => self.refuse(&format!("setup: {why}")),
        }
    }

    /// Marche redressée (décision 325), entre `setup` et `reset` : `stands_tall` de `creature.gd`. Sans effet hors de
    /// quatre pattes dressées.
    #[func]
    fn stand_tall(&mut self, tall: bool) {
        if let Some(puppet) = &mut self.puppet {
            puppet.rig.stand_tall(tall);
        }
    }

    /// Genou et jarret arrière pliés ensemble (décision 351), entre `setup` et `reset` : `links_hocks` de `creature.gd`.
    #[func]
    fn link_hocks(&mut self, on: bool) {
        if let Some(puppet) = &mut self.puppet {
            puppet.rig.link_hocks(on);
        }
    }

    /// Pour un corps que le script place lui-même (`beast_motor.gd`), sans `CreatureBody.advance` :
    /// le mouvement que liront `reset` et `advance` jusqu'au prochain `lead`. `values` : x et z du
    /// sol, puis les champs `MOTION` de `rig_trace.gd`, dans cet ordre ; cinq de plus, facultatives :
    /// vitesse de glissade (x, z), pente en tangente (x, z), cou relevé (radians). Une seule de plus :
    /// le cou relevé ; glissade et pente sont alors celles du dernier `CreatureBody.advance`. Faux si
    /// la liste est trop courte ; le mouvement du corps reste alors lu.
    #[func]
    fn lead(&mut self, values: PackedFloat64Array) -> bool {
        let v = values.as_slice();
        if v.len() < LED {
            return self.refuse("lead: too few values");
        }
        let short = v.len() == LED_SHORT;
        let (slide, lean) = match self.body.as_ref().filter(|_| short) {
            Some(body) => {
                let own = body.bind().motion();
                (own.slide, own.lean)
            }
            None => (led_pair(v, LED), led_pair(v, LED + 2)),
        };
        let crest = if short { LED } else { LED_CREST };
        self.led = Some(Motion {
            position: [v[0] as f32, v[1] as f32],
            heading: v[2],
            speed: v[3],
            turn_rate: v[4],
            acceleration: v[5],
            air: match v[6] as i32 {
                0 => rig::Air::Ground,
                1 => rig::Air::Coil,
                _ => rig::Air::Flight,
            },
            height: v[7],
            rise: v[8],
            floor_height: v[9],
            coil: v[10],
            breath: v[11],
            swimming: v[13] != 0.0,
            flying: v[14] != 0.0,
            bank: v[15],
            pitch: v[16],
            crest: v.get(crest).copied().unwrap_or(0.0),
            flap: v[19],
            beat: v[20],
            tuck: v[21],
            brake: v[22],
            load: v[23],
            altitude: v[24],
            under: v[25] != 0.0,
            slide,
            lean,
        });
        true
    }

    /// Valeurs que `lead` sait lire. Sa présence dit au script que `crest` en fait partie.
    #[func]
    fn led_size(&self) -> i64 {
        LED_CREST as i64 + 1
    }

    /// Longueur de la liste courte de `lead`. Sa présence dit au script que glissade et pente peuvent
    /// être tues.
    #[func]
    fn led_short_size(&self) -> i64 {
        LED_SHORT as i64
    }

    /// Repose le corps, immobile et sans mémoire, là où `CreatureBody.place_at` vient de le mettre
    /// (`rig.setup`, `move_to`).
    #[func]
    fn reset(&mut self, space: Option<Gd<PhysicsDirectSpaceState3D>>) {
        let done = self.with_world(space, |puppet, motion, ground| {
            puppet.reset(motion, ground);
        });
        if let Err(why) = done {
            self.refuse(&format!("reset: {why}"));
        }
    }

    /// L'origine du monde change : tout ce que la pose garde comme place bouge de `by`, mouvement
    /// donné par `lead` compris. À appeler entre deux images ; `CreatureBody.shift_to` déplace le
    /// corps lui-même.
    #[func]
    fn shift(&mut self, by: Vector3) {
        if !by.is_finite() {
            self.refuse("shift: the step is not finite");
            return;
        }
        if let Some(puppet) = &mut self.puppet {
            puppet.shift(vec3(by));
        }
        if let Some(led) = &mut self.led {
            led.shift(vec3(by));
        }
    }

    /// Où la bouche doit aller, avant `advance` et jusqu'au prochain appel. `rest` : sa place au
    /// repos, repère du corps ; `bone` : l'os qui la porte, -1 pour la tête ; `target` : point du
    /// monde, `Vector3.INF` sans cible ; `weight` : de 0, pose ordinaire, à 1, bouche sur la cible.
    #[func]
    fn reach(&mut self, rest: Vector3, bone: i64, target: Vector3, weight: f64) {
        if !rest.is_finite() {
            self.refuse("reach: the mouth place is not finite");
            return;
        }
        if let Some(puppet) = &mut self.puppet {
            puppet.reach(Reach {
                brace: puppet.order.brace,
                step: puppet.order.step,
                ..order(rest, bone, target, weight)
            });
        }
    }

    /// Après `reach`, et jusqu'au prochain appel. `brace` : prépare la descente (un corps haut perché
    /// écarte ses pattes avant ; `ready` dit quand il est prêt) ; sans cible, tient d'aplomb un corps sans
    /// cou dont le script mène la bouche. `step` : pas que le repas impose au
    /// corps sans changer son cap, en m/s (x, z du monde).
    #[func]
    fn stance(&mut self, brace: bool, step: Vector2) {
        if let Some(puppet) = &mut self.puppet {
            let step = Vec2::new(step.x, step.y);
            puppet.reach(Reach {
                brace,
                step,
                ..puppet.order
            });
        }
    }

    /// Le corps encaisse un coup, sans changer de place : il plie et bascule. Vitesses en rad/s,
    /// `pitch` baisse la tête, `roll` penche vers la gauche. Une fois par coup.
    #[func]
    fn take_blow(&mut self, pitch: f64, roll: f64) {
        if !(pitch.is_finite() && roll.is_finite()) {
            self.refuse("take_blow: the push is not finite");
        } else if let Some(puppet) = &mut self.puppet {
            puppet.rig.take_blow(pitch, roll);
        }
    }

    /// Vrai quand le corps qui se prépare (`stance`) peut descendre la bouche.
    #[func]
    fn ready(&self) -> bool {
        self.placed().is_some_and(|p| p.rig.braced())
    }

    /// Où irait la bouche pour cette cible, à poids 1, sans que rien ne bouge. `Vector3.INF` avant
    /// `reset`.
    #[func]
    fn foresee(&mut self, target: Vector3) -> Vector3 {
        self.ponder(target, Rig::foresee)
            .map_or(Vector3::INF, vector)
    }

    /// Ce corps écarterait-il ses pattes avant pour cette cible ? Même solution que `foresee`.
    #[func]
    fn would_spread(&mut self, target: Vector3) -> bool {
        self.ponder(target, Rig::would_spread).unwrap_or(false)
    }

    /// Une image, après `CreatureBody.advance` : pose de chaque os dans le monde (`shown`). `look` :
    /// point regardé, `Vector3.INF` sans cible. Vide si l'entrée est refusée ou avant `reset`.
    #[func]
    fn advance(
        &mut self,
        delta: f64,
        look: Vector3,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
    ) -> Array<Transform3D> {
        let look = look.is_finite().then_some([look.x, look.y, look.z]);
        let posed = self.with_world(space, |puppet, motion, ground| {
            let pose = puppet.advance(motion, delta, look, ground)?;
            Some(pose.iter().map(transform).collect())
        });
        match posed {
            Ok(Some(pose)) => pose,
            Ok(None) => {
                self.refuse("advance: call reset first");
                Array::new()
            }
            Err(why) => {
                self.refuse(&format!("advance: {why}"));
                Array::new()
            }
        }
    }

    /// Une image en un seul appel : `lead` (si `led` n'est pas vide), `reach`, `stance`, puis `advance`.
    /// Rend, en nombres, ce que le jeu lit à chaque image (`TOLD`, puis `TONES` tonus complétés de
    /// zéros, puis neuf valeurs par pas : celles de `footfalls` et la patte). Les os restent ici :
    /// `pose` les donne à qui les demande. Vide si l'image est refusée.
    #[func]
    #[expect(clippy::too_many_arguments, reason = "one call per body and frame")]
    fn frame(
        &mut self,
        delta: f64,
        look: Vector3,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
        rest: Vector3,
        bone: i64,
        target: Vector3,
        weight: f64,
        brace: bool,
        step: Vector2,
        led: PackedFloat64Array,
    ) -> PackedFloat32Array {
        if !led.is_empty() {
            self.lead(led);
        }
        self.reach(rest, bone, target, weight);
        self.stance(brace, step);
        let look = look.is_finite().then_some([look.x, look.y, look.z]);
        let told = self.with_world(space, |puppet, motion, ground| {
            puppet.advance(motion, delta, look, ground)?;
            Some(told(&puppet.rig))
        });
        match told {
            Ok(Some(told)) => return told.as_slice().into(),
            Ok(None) => self.refuse("frame: call reset first"),
            Err(why) => self.refuse(&format!("frame: {why}")),
        };
        PackedFloat32Array::new()
    }

    /// Pose de chaque os dans le monde à la dernière image (`shown`) ; vide avant `reset`.
    #[func]
    fn pose(&self) -> Array<Transform3D> {
        let pose = self.placed().into_iter().flat_map(|p| p.rig.pose());
        pose.map(transform).collect()
    }

    /// Pose les os du plan, et eux seuls, dans `skeleton`, dont l'origine est en `at` (monde).
    #[func]
    fn write(&mut self, skeleton: Option<Gd<Skeleton3D>>, at: Vector3) {
        let (Some(mut skeleton), Some(puppet)) = (skeleton, self.placed()) else {
            self.refuse("write: no skeleton, or no pose yet");
            return;
        };
        let locals = local_poses(puppet.rig.plan(), puppet.rig.pose(), at);
        if (skeleton.get_bone_count() as usize) < locals.len() {
            self.refuse("write: the skeleton has fewer bones than the body");
            return;
        }
        for (i, (place, turn)) in locals.into_iter().enumerate() {
            skeleton.set_bone_pose_position(i as i32, place);
            skeleton.set_bone_pose_rotation(i as i32, turn);
        }
    }

    // --- Lectures de la dernière image, vides avant `reset` ---

    /// Tonus de 0 à 1 par os (`drive.tone`).
    #[func]
    fn tone(&self) -> PackedFloat32Array {
        self.placed()
            .map_or_else(PackedFloat32Array::new, |p| p.rig.tone().into())
    }

    /// La bouche à la dernière image : point xyz, puis distance à sa cible (infinie sans cible).
    #[func]
    fn mouth(&self) -> PackedFloat32Array {
        self.placed().map_or_else(PackedFloat32Array::new, |p| {
            let (at, gap) = p.rig.mouth();
            [at.x, at.y, at.z, gap as f32].as_slice().into()
        })
    }

    /// Pieds posés à la dernière image, huit valeurs chacun : point xyz, normale xyz, lacet, rayon
    /// (le signal `footfall` de `rig.gd`).
    #[func]
    fn footfalls(&self) -> PackedFloat32Array {
        self.placed().map_or_else(PackedFloat32Array::new, |p| {
            let falls = p.rig.footfalls().iter();
            falls.flat_map(footfall).collect()
        })
    }

    /// Rang de la patte de chaque pas de `footfalls()`, même ordre.
    #[func]
    fn footfall_legs(&self) -> PackedInt32Array {
        self.placed().map_or_else(PackedInt32Array::new, |p| {
            let falls = p.rig.footfalls().iter();
            falls.map(|fall| fall.leg as i32).collect()
        })
    }

    /// Par patte, dans l'ordre du plan : `planted`, `spot`, `load`, `normal`.
    #[func]
    fn feet(&self) -> Array<VarDictionary> {
        let feet = self.placed().into_iter().flat_map(|p| p.rig.feet());
        feet.map(|foot| {
            vdict! {
                "planted" => foot.planted,
                "spot" => vector(foot.spot),
                "load" => foot.load,
                "normal" => vector(foot.normal),
            }
        })
        .collect()
    }

    /// Les mêmes que `feet`, huit nombres par patte : posé (0 ou 1), `spot` xyz, `load`, `normal` xyz.
    #[func]
    fn feet_flat(&self) -> PackedFloat64Array {
        let feet = self.placed().into_iter().flat_map(|p| p.rig.feet());
        let flat: Vec<f64> = feet.flat_map(foot_numbers).collect();
        flat.as_slice().into()
    }

    /// Par aile, dans l'ordre de `wings.folds` : les variables de `Fold` (`wing_pose.gd`) qui changent
    /// d'une image à l'autre, mêmes noms et mêmes types. `wing` et `length`, fixes, n'y sont pas.
    #[func]
    fn folds(&self) -> Array<VarDictionary> {
        let folds = self.placed().into_iter().flat_map(|p| &p.rig.wings().folds);
        folds.map(fold_dictionary).collect()
    }

    /// Départ de la capsule de chaque os (`flesh.from`). Suivi seulement chez un corps ailé.
    #[func]
    fn flesh_from(&self) -> PackedVector3Array {
        self.placed()
            .map_or_else(PackedVector3Array::new, |p| packed(&p.rig.flesh().from))
    }

    /// Axe de la capsule de chaque os (`flesh.axis`). Suivi seulement chez un corps ailé.
    #[func]
    fn flesh_axis(&self) -> PackedVector3Array {
        self.placed()
            .map_or_else(PackedVector3Array::new, |p| packed(&p.rig.flesh().axis))
    }

    /// `name`, `cycle`, `stride`, `frequency`, `run`.
    #[func]
    fn gait(&self) -> VarDictionary {
        self.placed().map_or_else(VarDictionary::new, |p| {
            let gait = p.rig.gait();
            vdict! {
                "name" => gait.name(),
                "cycle" => gait.cycle,
                "stride" => gait.stride,
                "frequency" => gait.frequency,
                "run" => gait.run,
            }
        })
    }

    /// Part de vol porté, de 0 à 1, en fondu.
    #[func]
    fn soaring(&self) -> f64 {
        self.placed().map_or(0.0, |p| p.rig.soaring())
    }

    /// Os du plan ; 0 avant un `setup` réussi.
    #[func]
    fn bone_count(&self) -> i64 {
        self.puppet
            .as_ref()
            .map_or(0, |p| p.rig.plan().bones.len() as i64)
    }

    /// Le corps, s'il a déjà une pose.
    fn placed(&self) -> Option<&Puppet> {
        self.puppet.as_ref().filter(|p| p.placed)
    }

    /// Prévient une fois par instance ; toujours faux.
    fn refuse(&self, why: &str) -> bool {
        if !self.warned.replace(true) {
            godot_warn!("BodyRig.{why}");
        }
        false
    }

    /// Une question posée au corps, qui ne le bouge pas. Rien avant `reset`.
    fn ponder<T>(
        &mut self,
        target: Vector3,
        ask: impl FnOnce(&mut Rig, &Motion, Vec3) -> T,
    ) -> Option<T> {
        let motion = match (&self.led, &self.body) {
            (Some(led), _) => *led,
            (None, body) => body.as_ref()?.bind().motion(),
        };
        let puppet = self.puppet.as_mut().filter(|p| p.placed)?;
        (target.is_finite() && is_sound(&motion))
            .then(|| ask(&mut puppet.rig, &motion, vec3(target)))
    }

    /// Donne à `act` le corps, son mouvement et le sol de `space`.
    fn with_world<T>(
        &mut self,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
        act: impl FnOnce(&mut Puppet, &Motion, &mut rig::Ground) -> T,
    ) -> Result<T, &'static str> {
        let (Some(puppet), Some(body), Some(ray)) = (&mut self.puppet, &self.body, &mut self.ray)
        else {
            return Err("no body, call setup first");
        };
        let mut space = space.ok_or("no physics space")?;
        let motion = self.led.unwrap_or_else(|| body.bind().motion());
        if !is_sound(&motion) {
            return Err("the motion is not finite");
        }
        let mut ground = |from: Vec3, to: Vec3| {
            ray.set_from(vector(from));
            ray.set_to(vector(to));
            let hit = space.intersect_ray(&*ray);
            let read = |key: &str| hit.get(key)?.try_to::<Vector3>().ok();
            // Une normale nulle est admise : `Rig` la remplace.
            Some((vec3(read("position")?), vec3(read("normal")?)))
        };
        Ok(act(puppet, &motion, &mut ground))
    }
}

/// Les chairs molles d'un corps (`creature_mesh::rig::SoftFlesh`), tenues par `soft_flesh.gd`. À part de
/// `BodyRig` : elles gardent leur élan quand la pose repart de zéro (`move_to`) et à la mort.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct BodySoftFlesh {
    base: Base<RefCounted>,
    soft: Option<SoftFlesh>,
}

#[godot_api]
impl BodySoftFlesh {
    /// Lit le corps, déjà chargé. Faux s'il est refusé : garder alors le calcul de `soft_flesh.gd`.
    #[func]
    fn setup(&mut self, body: Option<Gd<CreatureBody>>) -> bool {
        self.soft = body.and_then(|body| {
            let bound = body.bind();
            let (recipe, skeleton, _) = bound.anatomy()?;
            let plan = BodyPlan::read(recipe, skeleton).ok()?;
            Some(SoftFlesh::new(&plan))
        });
        self.soft.is_some()
    }

    /// Une image, après `BodyRig.frame`, sur la pose que `rig` tient déjà : retard des chairs, puis
    /// pli de tête et pli de queue de chaque os, trois tableaux de 80 pour le shader. Vide si refusé.
    #[func]
    fn follow(&mut self, rig: Option<Gd<BodyRig>>, delta: f64) -> Array<PackedVector4Array> {
        let Some(rig) = rig else {
            return Array::new();
        };
        let bound = rig.bind();
        match bound.placed() {
            Some(puppet) => self.step(puppet.rig.pose(), delta),
            None => Array::new(),
        }
    }

    /// La même image, sur une pose venue d'ailleurs (`rig.gd`, un mort).
    #[func]
    fn follow_pose(&mut self, pose: Array<Transform3D>, delta: f64) -> Array<PackedVector4Array> {
        let pose: Vec<Frame> = pose.iter_shared().map(|t| frame_of(&t)).collect();
        self.step(&pose, delta)
    }

    /// Réception d'un saut ou d'un vol, `speed` en m/s vers le bas.
    #[func]
    fn impact(&mut self, speed: f64) {
        if let Some(soft) = &mut self.soft {
            soft.impact(speed);
        }
    }

    /// Le corps n'a pas été suivi un moment : ni vitesse ni secousse à la prochaine image.
    #[func]
    fn skip(&mut self) {
        if let Some(soft) = &mut self.soft {
            soft.skip();
        }
    }

    /// L'origine du monde change, comme `BodyRig.shift`.
    #[func]
    fn shift(&mut self, by: Vector3) {
        if let Some(soft) = self.soft.as_mut().filter(|_| by.is_finite()) {
            soft.shift(vec3(by));
        }
    }

    fn step(&mut self, pose: &[Frame], delta: f64) -> Array<PackedVector4Array> {
        let Some(soft) = &mut self.soft else {
            return Array::new();
        };
        if !soft.follow(pose, delta) {
            return Array::new();
        }
        [soft.lag(), soft.near(), soft.far()]
            .into_iter()
            .map(|slots| -> PackedVector4Array {
                let slots = slots.iter().map(|v| Vector4::new(v.x, v.y, v.z, v.w));
                slots.collect()
            })
            .collect()
    }
}

/// Ce que fait `BodyRig`, sans le moteur.
struct Puppet {
    rig: Rig,
    whims: Whims,
    placed: bool,
    /// Le dernier ordre donné à la bouche.
    order: Reach,
}

impl Puppet {
    /// `flesh` : `thick` et `taper`, vides ou une valeur par os.
    fn new(
        recipe: &Recipe,
        skeleton: &Skeleton,
        able: &Capabilities,
        eyes: &[usize],
        flesh: [&[f32]; 2],
    ) -> Result<Self, String> {
        let mut plan = BodyPlan::read(recipe, skeleton).map_err(|e| e.to_string())?;
        plan.find_mast(eyes);
        let [thick, taper] = flesh;
        if thick.len() != taper.len() {
            return Err("thick and taper differ in size".to_owned());
        }
        if !thick.iter().chain(taper).all(|x| x.is_finite()) {
            return Err("thick or taper is not finite".to_owned());
        }
        let capsules = if thick.is_empty() {
            Flesh::bare(&plan)
        } else {
            let pairs = thick.iter().zip(taper);
            pairs
                .map(|(&thick, &taper)| Capsule { thick, taper })
                .collect()
        };
        let whims = Whims::of(&plan);
        let rig = Rig::new(Arc::new(plan), Ability::of(able), capsules);
        Ok(Self {
            rig: rig.map_err(|e| e.to_string())?,
            whims,
            placed: false,
            order: Reach::default(),
        })
    }

    fn shift(&mut self, by: Vec3) {
        self.rig.shift(by);
        self.order.shift(by);
    }

    fn reach(&mut self, order: Reach) {
        self.order = order;
        self.rig.reach(order);
    }

    fn reset(&mut self, motion: &Motion, ground: &mut rig::Ground) {
        self.whims = Whims::of(self.rig.plan());
        self.rig.reset(motion, ground);
        self.placed = true;
    }

    /// `None` avant le premier `reset`.
    fn advance(
        &mut self,
        motion: &Motion,
        delta: f64,
        look: Option<[f32; 3]>,
        ground: &mut rig::Ground,
    ) -> Option<&[Frame]> {
        let Self {
            rig, whims, placed, ..
        } = self;
        placed.then(|| rig.advance(motion, delta, look, ground, &mut || whims.glance()))
    }
}

/// Les coups d'œil d'un corps : mêmes lois et même ordre de tirage que `_advance_gaze` de `rig.gd`,
/// mais pas la même suite que le générateur de Godot. `SplitMix64`.
struct Whims(u64);

impl Whims {
    fn of(plan: &BodyPlan) -> Self {
        Self((plan.bones.len() * 7919 + plan.legs.len()) as u64)
    }

    fn between(&mut self, low: f64, high: f64) -> f64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^= z >> 31;
        low + (high - low) * ((z >> 11) as f64 / (1u64 << 53) as f64)
    }

    fn glance(&mut self) -> Glance {
        let pause = self.between(0.7, 3.2);
        let wide = if self.between(0.0, 1.0) < 0.3 {
            0.55
        } else {
            0.22
        };
        let to = [self.between(-wide, wide), self.between(-0.16, 0.12)];
        Glance {
            pause,
            to: to.map(|x| x as f32),
        }
    }
}

fn order(rest: Vector3, bone: i64, target: Vector3, weight: f64) -> Reach {
    Reach {
        rest: vec3(rest),
        bone: usize::try_from(bone).ok(),
        target: target.is_finite().then(|| vec3(target)),
        weight,
        ..Reach::default()
    }
}

/// Un corps qu'on vient de poser : ce que vaut `Motor.new()` après `setup`.
pub(crate) fn standing(position: [f32; 2], heading: f64) -> Motion {
    Motion {
        position,
        heading,
        breath: 1.0,
        ..Motion::default()
    }
}

/// Le mouvement que la pose lit, avec les mêmes valeurs que le dictionnaire de
/// `CreatureBody.advance` ; `floor` : le sol donné à cet appel (`motor.floor_height`).
pub(crate) fn motion_of(w: &Walker, floor: f64) -> Motion {
    let aloft = w.aloft.unwrap_or_default();
    Motion {
        position: w.position,
        heading: w.heading.into(),
        speed: w.true_speed().into(),
        turn_rate: w.turn_rate.into(),
        acceleration: w.acceleration.into(),
        air: match w.air {
            Air::Ground => rig::Air::Ground,
            Air::Coil => rig::Air::Coil,
            Air::Flight => rig::Air::Flight,
        },
        height: w.height.into(),
        rise: w.rise.into(),
        floor_height: floor,
        coil: w.coil.into(),
        breath: w.breath.into(),
        swimming: w.swimming(),
        under: w.under,
        flying: w.aloft.is_some(),
        bank: aloft.bank.into(),
        pitch: if w.under {
            w.tilt
        } else if w.swimming() {
            w.limits.trim
        } else {
            aloft.pitch
        }
        .into(),
        crest: if w.afloat_on_top() {
            w.limits.crest.into()
        } else {
            0.0
        },
        flap: aloft.flap.into(),
        beat: aloft.phase.into(),
        tuck: aloft.tuck.into(),
        brake: aloft.brake.into(),
        load: aloft.load.into(),
        altitude: w.altitude().into(),
        slide: if w.slope.sliding {
            w.slope.footing.slide
        } else {
            [0.0; 2]
        },
        lean: w.slope.lean,
    }
}

/// Deux valeurs de `lead`, nulles si la liste s'arrête avant.
fn led_pair(values: &[f64], from: usize) -> [f32; 2] {
    match values.get(from..from + 2) {
        Some(pair) => [pair[0] as f32, pair[1] as f32],
        None => [0.0; 2],
    }
}

fn is_sound(m: &Motion) -> bool {
    let [x, z] = m.position.map(f64::from);
    let all = [
        x,
        z,
        m.heading,
        m.speed,
        m.turn_rate,
        m.acceleration,
        m.height,
        m.rise,
        m.floor_height,
        m.coil,
        m.breath,
        m.bank,
        m.pitch,
        m.crest,
        m.flap,
        m.beat,
        m.tuck,
        m.brake,
        m.load,
        m.altitude,
    ];
    let slope = m.slide.iter().chain(&m.lean);
    all.iter().all(|v| v.is_finite()) && slope.into_iter().all(|v| v.is_finite())
}

/// Place et rotation de chaque os depuis son parent (`_write_pose` de `creature.gd`).
fn local_poses(plan: &BodyPlan, pose: &[Frame], at: Vector3) -> Vec<(Vector3, Quaternion)> {
    let mut inverses: Vec<Transform3D> = Vec::with_capacity(pose.len());
    let mut out = Vec::with_capacity(pose.len());
    for (bone, frame) in plan.bones.iter().zip(pose) {
        let mut whole = transform(frame);
        whole.origin -= at;
        inverses.push(whole.affine_inverse());
        // Un parent précède ses enfants.
        let parent = bone.parent.and_then(|p| inverses.get(p));
        let local = parent.map_or(whole, |inverse| *inverse * whole);
        out.push((local.origin, rotation(&local.basis)));
    }
    out
}

/// `Basis.get_rotation_quaternion()`, sans la panique de gdext sur un repère écrasé.
fn rotation(basis: &Basis) -> Quaternion {
    let size = basis.determinant();
    if size.is_finite() && size.abs() > 1e-4 {
        basis.get_quaternion()
    } else {
        Quaternion::IDENTITY
    }
}

/// Ce que rend `BodyRig::frame` : voir `TOLD`.
fn told(rig: &Rig) -> Vec<f32> {
    let (plan, pose) = (rig.plan(), rig.pose());
    let (at, gap) = rig.mouth();
    let eye = plan.mast.unwrap_or(plan.head);
    let (root, gaze) = (pose[0].origin, &pose[eye]);
    let up = gaze.basis.y_axis;
    let mut out = Vec::with_capacity(TOLD + TONES + rig.footfalls().len() * (FOOTFALL + 1));
    out.extend([at.x, at.y, at.z, gap as f32, f32::from(rig.braced())]);
    out.extend([root.x, root.y, root.z]);
    out.extend([gaze.origin.x, gaze.origin.y, gaze.origin.z]);
    out.extend([up.x, up.y, up.z, eye as f32]);
    out.extend(rig.tone().iter().take(TONES));
    out.resize(TOLD + TONES, 0.0);
    for fall in rig.footfalls() {
        out.extend(footfall(fall));
        out.push(fall.leg as f32);
    }
    out
}

fn foot_numbers(foot: &rig::Foot) -> [f64; FOOT] {
    let (at, up) = (foot.spot.as_dvec3(), foot.normal.as_dvec3());
    let planted = f64::from(u8::from(foot.planted));
    [planted, at.x, at.y, at.z, foot.load, up.x, up.y, up.z]
}

fn footfall(fall: &rig::Footfall) -> [f32; FOOTFALL] {
    let (at, normal) = (fall.at, fall.normal);
    [
        at.x,
        at.y,
        at.z,
        normal.x,
        normal.y,
        normal.z,
        fall.yaw as f32,
        fall.radius as f32,
    ]
}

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

fn frame_of(place: &Transform3D) -> Frame {
    let axes = [
        place.basis.col_a(),
        place.basis.col_b(),
        place.basis.col_c(),
    ];
    let [x, y, z] = axes.map(vec3);
    Frame {
        origin: vec3(place.origin),
        basis: Mat3::from_cols(x, y, z),
    }
}

fn packed(points: &[Vec3]) -> PackedVector3Array {
    points.iter().copied().map(vector).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::walker::Limits;
    use creature_mesh::{families, samples};

    const STEP: f32 = 1.0 / 60.0;

    fn puppet(recipe: &Recipe, flesh: [&[f32]; 2]) -> Result<Puppet, String> {
        let able = Capabilities::of(recipe);
        Puppet::new(recipe, &Skeleton::of(recipe), &able, &[], flesh)
    }

    fn flat(from: Vec3, _to: Vec3) -> Option<(Vec3, Vec3)> {
        Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y))
    }

    #[test]
    fn whims_follow_the_script_and_repeat() {
        let twin = || Whims(7919 * 20 + 4);
        let (mut a, mut b) = (twin(), twin());
        let mut far = 0;
        for _ in 0..4_000 {
            let glance = a.glance();
            assert_eq!(glance, b.glance());
            let [x, y] = glance.to;
            assert!((0.7..3.2).contains(&glance.pause));
            assert!(x.abs() <= 0.55 && (-0.16..=0.12).contains(&y));
            far += usize::from(x.abs() > 0.22);
        }
        // Écart large trois fois sur dix, dont 60 % dépassent l'écart étroit.
        assert!((600..840).contains(&far), "{far}");
    }

    /// Les nombres du tirage de `rig.gd` (`_advance_gaze`) : un coup d'œil toutes les 1,95 s, cap de
    /// 0,16 rad en moyenne (0,3 × 0,275 + 0,7 × 0,11), hauteur de -0,02.
    #[test]
    fn whims_are_as_frequent_and_as_wide_as_the_script() {
        const DRAWS: usize = 200_000;
        for seed in [20 * 7919 + 4, 31 * 7919 + 2, 44 * 7919 + 4] {
            let mut whims = Whims(seed);
            let mut sums = [0.0_f64; 3];
            for _ in 0..DRAWS {
                let glance = whims.glance();
                let [x, y] = glance.to.map(f64::from);
                for (sum, v) in sums.iter_mut().zip([glance.pause, x.abs(), y]) {
                    *sum += v / DRAWS as f64;
                }
            }
            println!(
                "COUPS {seed} : {:.2} par minute, {sums:.4?}",
                60.0 / sums[0]
            );
            for (mean, law) in sums.into_iter().zip([1.95, 0.1595, -0.02]) {
                assert!((mean - law).abs() < 0.005, "{seed}: {mean} for {law}");
            }
        }
    }

    #[test]
    fn motion_carries_what_the_walker_did() {
        let able = Capabilities::of(&families::fan_wing().unwrap());
        let mut w = Walker::new(Limits::of(&able));
        for _ in 0..360 {
            w.advance([0.0, 1.0], 100.0, 0.25, STEP);
        }
        let m = motion_of(&w, 0.25);
        assert!(m.speed > 1.0 && m.air == rig::Air::Ground && !m.flying);
        assert_eq!((m.floor_height, m.position), (0.25, w.position));
        assert_eq!(m.altitude, f64::from(w.altitude()));

        assert!(w.jump());
        w.order.flap = true;
        w.order.climb = 1.0;
        for _ in 0..240 {
            w.advance([0.0, 1.0], 100.0, 0.25, STEP);
        }
        let (m, aloft) = (motion_of(&w, 0.25), w.aloft.unwrap());
        assert!(m.flying && m.air == rig::Air::Flight && is_sound(&m));
        assert_eq!(m.beat, f64::from(aloft.phase));
        assert_eq!(m.pitch, f64::from(aloft.pitch));

        // Sous l'eau, l'assiette est celle du marcheur.
        (w.under, w.tilt) = (true, -0.4);
        assert_eq!(motion_of(&w, 0.0).pitch, f64::from(-0.4f32));
        assert!(!is_sound(&motion_of(&w, f64::NAN)));
    }

    /// Posé sur une pente de 50°, le marcheur glisse et la pose le sait ; à plat, elle ne reçoit rien.
    #[test]
    fn a_slide_reaches_the_pose() {
        let able = Capabilities::of(&samples::all().unwrap()[0]);
        let steep = 50.0_f32.to_radians().tan();
        for (tan, slides) in [(steep, true), (0.0, false)] {
            let mut w = Walker::new(Limits::of(&able));
            for _ in 0..60 {
                w.advance_on([0.0; 2], 0.0, STEP, |_, z| -tan * z);
            }
            let m = motion_of(&w, 0.0);
            assert_eq!(m.slide[1] > 1.0, slides, "{:?}", m.slide);
            assert!((m.lean[1] + tan).abs() < 0.01 && is_sound(&m));
        }
    }

    #[test]
    fn local_poses_rebuild_the_world_pose() {
        let at = Vector3::new(3.0, 0.5, -2.0);
        for recipe in samples::all().unwrap() {
            let able = Capabilities::of(&recipe);
            let mut w = Walker::new(Limits::of(&able));
            let mut puppet = puppet(&recipe, [&[], &[]]).unwrap();
            assert!(puppet
                .advance(&standing([0.0; 2], 0.0), 0.016, None, &mut flat)
                .is_none());
            puppet.reset(&standing([0.0; 2], 0.0), &mut flat);
            for _ in 0..90 {
                w.advance([0.6, 1.0], 100.0, 0.0, STEP);
                let motion = motion_of(&w, 0.0);
                puppet
                    .advance(&motion, STEP.into(), Some([1.0, 1.0, 9.0]), &mut flat)
                    .unwrap();
            }
            let (plan, pose) = (puppet.rig.plan(), puppet.rig.pose());
            let locals = local_poses(plan, pose, at);
            assert_eq!(locals.len(), plan.bones.len());
            let mut whole: Vec<Transform3D> = Vec::new();
            for (i, (place, turn)) in locals.iter().enumerate() {
                let local = Transform3D::new(Basis::from_quaternion(*turn), *place);
                whole.push(match plan.bones[i].parent {
                    Some(p) => whole[p] * local,
                    None => local,
                });
                let back = whole[i].origin + at;
                assert!((back - vector(pose[i].origin)).length() < 1e-3, "{i}");
                let along = whole[i].basis.col_b() - vector(pose[i].basis.y_axis);
                assert!(along.length() < 1e-2, "{i}");
            }
        }
    }

    /// L'origine change entre deux images : même pose, cible de la bouche comprise.
    #[test]
    fn a_new_origin_moves_the_pose_and_the_mouth_order() {
        let by = Vec3::new(-1_536.0, 0.0, 1_536.0);
        let mut puppets = [0, 1].map(|_| puppet(&samples::all().unwrap()[0], [&[], &[]]).unwrap());
        let mut motion = standing([768.0, -768.0], 0.0);
        for p in &mut puppets {
            p.reset(&motion, &mut flat);
            let rest = vector(p.rig.plan().bones[p.rig.plan().head].tail);
            let target = p.rig.motor_point(&motion, vec3(rest)) - Vec3::new(0.0, 0.2, 0.1);
            p.reach(order(rest, -1, vector(target), 1.0));
            p.advance(&motion, 0.016, None, &mut flat).unwrap();
        }
        let [still, moved] = &mut puppets;
        moved.shift(by);
        let mut away = motion;
        away.shift(by);
        assert_eq!(away.position, [-768.0, 768.0]);
        for _ in 0..30 {
            motion.beat += 0.1;
            away.beat = motion.beat;
            // `stance` repart du dernier ordre gardé.
            moved.reach(moved.order);
            still.advance(&motion, 0.016, None, &mut flat).unwrap();
            moved.advance(&away, 0.016, None, &mut flat).unwrap();
            for (a, b) in still.rig.pose().iter().zip(moved.rig.pose()) {
                assert!((a.origin + by).distance(b.origin) < 0.002);
            }
        }
        assert!(still.rig.mouth().1 < 0.05);
    }

    #[test]
    fn a_mouth_order_reaches_the_rig() {
        let mut puppet = puppet(&samples::all().unwrap()[0], [&[], &[]]).unwrap();
        let still = standing([0.0; 2], 0.0);
        puppet.reset(&still, &mut flat);
        let plan = puppet.rig.plan();
        let rest = vector(plan.bones[plan.head].tail);
        puppet.rig.reach(order(rest, -1, Vector3::INF, 1.0));
        puppet.advance(&still, 0.016, None, &mut flat).unwrap();
        assert_eq!(puppet.rig.mouth().1, f64::INFINITY);
        // La tête qui descend revient vers le corps.
        let target = vector(puppet.rig.motor_point(&still, vec3(rest)));
        let target = Vector3::new(0.0, 0.0, target.z - 0.2);
        puppet.rig.reach(order(rest, -1, target, 1.0));
        puppet.advance(&still, 0.016, None, &mut flat).unwrap();
        let (at, gap) = puppet.rig.mouth();
        assert!(gap < 0.03 && (vector(at) - target).length() < 0.03, "{gap}");
    }

    /// L'image en nombres dit la même chose que les lectures séparées, à leurs rangs.
    #[test]
    fn a_frame_in_numbers_says_what_the_rig_does() {
        let mut steps = 0;
        for recipe in samples::all().unwrap() {
            let able = Capabilities::of(&recipe);
            let mut w = Walker::new(Limits::of(&able));
            let mut puppet = puppet(&recipe, [&[], &[]]).unwrap();
            puppet.reset(&standing([0.0; 2], 0.0), &mut flat);
            for _ in 0..120 {
                w.advance([0.6, 1.0], 100.0, 0.0, STEP);
                let motion = motion_of(&w, 0.0);
                puppet
                    .advance(&motion, STEP.into(), None, &mut flat)
                    .unwrap();
                let (rig, told) = (&puppet.rig, told(&puppet.rig));
                let (mouth, gap) = rig.mouth();
                assert_eq!(told[..3], mouth.to_array());
                assert_eq!((told[3], told[4] != 0.0), (gap as f32, rig.braced()));
                assert_eq!(told[5..8], rig.pose()[0].origin.to_array());
                let eye = rig.pose()[told[14] as usize];
                assert_eq!(told[8..11], eye.origin.to_array());
                assert_eq!(told[11..14], eye.basis.y_axis.to_array());
                let bones = rig.tone().len().min(TONES);
                assert_eq!(told[TOLD..TOLD + bones], rig.tone()[..bones]);
                assert!(told[TOLD + bones..TOLD + TONES].iter().all(|t| *t == 0.0));
                let falls = told[TOLD + TONES..].chunks(FOOTFALL + 1);
                assert_eq!(falls.len(), rig.footfalls().len());
                for (read, fall) in falls.zip(rig.footfalls()) {
                    assert_eq!(read[..FOOTFALL], footfall(fall));
                    assert_eq!(read[FOOTFALL] as usize, fall.leg);
                    steps += 1;
                }
            }
        }
        assert!(steps > 10, "{steps}");
    }

    /// Les colonnes de glam restent les axes x, y, z de Godot.
    #[test]
    fn frames_keep_their_axes() {
        let turned = Mat3::from_rotation_y(0.7) * Mat3::from_rotation_x(0.3);
        let there = transform(&Frame {
            origin: Vec3::new(1.0, 2.0, 3.0),
            basis: turned,
        });
        let point = Vec3::new(0.2, -0.4, 0.9);
        let (ours, theirs) = (turned * point, there.basis * vector(point));
        assert!((vector(ours) - theirs).length() < 1e-6);
        assert_eq!(there.basis.col_b(), vector(turned.y_axis));
        assert_eq!(
            rotation(&Basis::from_scale(Vector3::ZERO)),
            Quaternion::IDENTITY
        );
    }

    #[test]
    fn bad_flesh_is_refused() {
        let recipe = &samples::all().unwrap()[0];
        let bones = Skeleton::of(recipe).bones.len();
        let good = vec![0.1; bones];
        assert!(puppet(recipe, [&good, &good]).is_ok());
        assert!(puppet(recipe, [&good, &[]]).is_err());
        assert!(puppet(recipe, [&good[1..], &good[1..]]).is_err());
        let mut broken = good.clone();
        broken[2] = f32::NAN;
        assert!(puppet(recipe, [&broken, &good]).is_err());
    }
}
