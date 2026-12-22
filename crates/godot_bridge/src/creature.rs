//! Une créature pour Godot : recette → os, capacités, peau (calculée dans un fil), mouvement.
//! Longueurs en mètres, secondes, radians ; Y vers le haut, Z vers l'avant, pieds à `y = 0`.

use std::thread::JoinHandle;

use creature_core::{cell, decode, encode, Capabilities, Recipe, SegmentKind, Side};
use creature_mesh::{build, dress, glam, samples, Dressed, Pattern, Quality, Skeleton};
use godot::prelude::*;

use crate::walker::{Limits, Walker};

type Skin = Option<Dressed>;

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct CreatureBody {
    base: Base<RefCounted>,
    recipe: Option<Recipe>,
    skeleton: Option<Skeleton>,
    capabilities: Option<Capabilities>,
    walker: Option<Walker>,
    lift: f32,
    work: Option<JoinHandle<Skin>>,
}

/// Quitter pendant la croissance : le fil finit avant que la bibliothèque ne soit déchargée.
impl Drop for CreatureBody {
    fn drop(&mut self) {
        if let Some(work) = self.work.take() {
            let _ = work.join();
        }
    }
}

#[godot_api]
impl CreatureBody {
    /// Recette d'exemple encodée : 0 quadrupède, 1 bipède, 2 six pattes. Vide sinon.
    #[func]
    fn sample(which: i64) -> PackedByteArray {
        let recipes = samples::all().ok();
        let recipe = recipes.and_then(|r| r.into_iter().nth(usize::try_from(which).ok()?));
        recipe.map_or_else(PackedByteArray::new, |r| {
            PackedByteArray::from(encode(&r).as_slice())
        })
    }

    /// Corps hérité d'une cellule (spec 008, « Héritage »). Une recette de cellule invalide donne
    /// le corps de la cellule de départ.
    #[func]
    fn heir(cell: PackedByteArray) -> PackedByteArray {
        let cell = cell::decode(cell.as_slice()).unwrap_or_else(|_| cell::presets::player());
        samples::heir(&cell).map_or_else(
            |_| PackedByteArray::new(),
            |r| PackedByteArray::from(encode(&r).as_slice()),
        )
    }

    /// La chasseuse de la première nuit.
    #[func]
    fn hunter() -> PackedByteArray {
        samples::hunter().map_or_else(
            |_| PackedByteArray::new(),
            |r| PackedByteArray::from(encode(&r).as_slice()),
        )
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
        true
    }

    /// Un tableau par champ, dans l'ordre des os : un parent précède ses enfants.
    #[func]
    fn bones(&self) -> VarDictionary {
        let bones = self.skeleton.iter().flat_map(|s| &s.bones);
        let (mut parent, mut side) = (PackedInt32Array::new(), PackedInt32Array::new());
        let (mut limb, mut fused) = (PackedByteArray::new(), PackedByteArray::new());
        let (mut head, mut tail) = (PackedVector3Array::new(), PackedVector3Array::new());
        let mut radius_head = PackedFloat32Array::new();
        let mut radius_tail = PackedFloat32Array::new();
        for b in bones {
            parent.push(b.parent.map_or(-1, |p| p as i32));
            side.push(match (b.kind, b.side) {
                (SegmentKind::Axis, _) => 0,
                (_, Side::Original) => 1,
                (_, Side::Mirror) => -1,
            });
            limb.push(u8::from(b.kind == SegmentKind::Limb));
            fused.push(u8::from(b.fused));
            head.push(self.place(b.head));
            tail.push(self.place(b.tail));
            radius_head.push(b.radius_head);
            radius_tail.push(b.radius_tail);
        }
        vdict! {
            "parent" => &parent,
            "side" => &side,
            "limb" => &limb,
            "fused" => &fused,
            "head" => &head,
            "tail" => &tail,
            "radius_head" => &radius_head,
            "radius_tail" => &radius_tail,
        }
    }

    /// Ce que ce corps sait faire. `gallop_from` et `sprint_time` valent `INF` s'ils n'existent
    /// pas (corps qui ne galope pas, sprint sans limite).
    #[func]
    fn capabilities(&self) -> VarDictionary {
        let Some(c) = &self.capabilities else {
            return VarDictionary::new();
        };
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
            "swim" => si(c.swim.surface_mm_s),
            "dig" => si(c.dig.speed_mm_s[1]),
            "climb" => si(c.climb.speed_mm_s),
        }
    }

    // --- Peau ---

    /// Lance le calcul de la peau. `pattern` : `feed`, `kill`, `axis`, `steps`, `seed` du motif.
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
        let pattern = Pattern {
            feed: number("feed", 0.037) as f32,
            kill: number("kill", 0.0605) as f32,
            axis: number("axis", 1.0).max(1.0) as f32,
            steps: number("steps", 3_000.0).clamp(0.0, 20_000.0) as usize,
            seed: number("seed", 1.0) as u64,
        };
        self.work = Some(std::thread::spawn(move || {
            let mesh = build(&recipe, Quality::Baked).ok()?;
            Some(dress(mesh, &pattern))
        }));
    }

    #[func]
    fn skin_ready(&self) -> bool {
        self.work.as_ref().is_some_and(JoinHandle::is_finished)
    }

    /// La peau, une seule fois ; attend le calcul s'il n'est pas fini. Vide en cas d'échec.
    #[func]
    fn take_skin(&mut self) -> VarDictionary {
        let skin = self.work.take().and_then(|work| work.join().ok().flatten());
        skin.map_or_else(VarDictionary::new, |skin| self.skin_dictionary(&skin))
    }

    // --- Mouvement ---

    #[func]
    fn place_at(&mut self, position: Vector2, heading: f64) {
        if let Some(w) = &mut self.walker {
            w.position = [position.x, position.y];
            w.heading = heading as f32;
        }
    }

    /// Eau sous le corps, en mètres : au-delà du ventre, il nage.
    #[func]
    fn set_water(&mut self, depth: f64) {
        if let Some(w) = &mut self.walker {
            w.depth = (depth as f32).max(0.0);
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

    #[func]
    fn jump(&mut self) -> bool {
        self.walker.as_mut().is_some_and(Walker::jump)
    }

    /// Avance puis rend l'état : `position` (x, z), `heading`, `speed`, `turn_rate`,
    /// `acceleration`, `air` (0 sol, 1 armement, 2 vol), `height`, `rise`, `coil`, `breath`
    /// (0 à 1), `winded`.
    #[func]
    fn advance(&mut self, wish: Vector2, speed: f64, floor: f64, delta: f64) -> VarDictionary {
        let Some(w) = &mut self.walker else {
            return VarDictionary::new();
        };
        let delta = (delta as f32).clamp(1e-4, 0.1);
        w.advance([wish.x, wish.y], speed as f32, floor as f32, delta);
        vdict! {
            "position" => Vector2::new(w.position[0], w.position[1]),
            "heading" => w.heading,
            "speed" => w.speed,
            "turn_rate" => w.turn_rate,
            "acceleration" => w.acceleration,
            "air" => w.air as i64,
            "height" => w.height,
            "rise" => w.rise,
            "coil" => w.coil,
            "breath" => w.breath,
            "winded" => w.winded,
            "swimming" => w.swimming(),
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
        let mut eyes = Array::<VarDictionary>::new();
        for eye in &skin.eyes {
            eyes.push(&vdict! {
                "center" => self.place(eye.center),
                "out" => way(eye.out),
                "up" => way(eye.up),
                "forward" => way(eye.forward),
                "radius" => eye.radius,
            });
        }
        let [snout, slit, length, slope] = skin.mouth;
        let [x, y, z, r] = skin.nostril;
        vdict! {
            "vertices" => &vertices,
            "normals" => &normals,
            "rest" => &rest,
            "coat" => &coat,
            "bones" => &bones,
            "weights" => &weights,
            "life" => &life,
            "muscle" => &muscle,
            "indices" => &indices,
            "head" => skin.head as i64,
            "eyes" => &eyes,
            "mouth" => Vector4::new(snout, slit + self.lift, length, slope),
            "nostril" => Vector4::new(x, y + self.lift, z, r),
        }
    }
}
