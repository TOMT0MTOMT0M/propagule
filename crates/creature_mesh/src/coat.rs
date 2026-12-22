//! Ce que la peau de Godot lit par sommet : motif de réaction-diffusion calculé sur la surface,
//! dos-ventre, finesse des tissus, courbure ; et le visage : yeux, paupières, bouche, narines.
//!
//! Porté de `godot/creature/tools/bake_skin.py`, sans pose : les attributs restent au repos et le
//! squelette fait le reste.

use crate::field::{smoothstep, WORKERS};
use crate::mesher::CreatureMesh;
use crate::refine::Neighbours;
use crate::skeleton::Bone;
use crate::skin::{SkinWeights, INFLUENCES};
use creature_core::part::UNDER;
use creature_core::tuning::{GAZE_TILT_PM, LOW_MOUTH_PM};
use creature_core::{Part, PartKind, SegmentKind, SplitMix64};
use fast_surface_nets::glam::Vec3;
use std::ops::Range;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};

/// Réglages de Gray-Scott. `axis` > 1 allonge le motif en travers du corps (rayures).
#[derive(Clone, Copy, Debug)]
pub struct Pattern {
    pub feed: f32,
    pub kill: f32,
    pub axis: f32,
    pub steps: usize,
    pub seed: u64,
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Coat {
    pub pattern: f32,
    /// 0 au ventre, 1 sur le dos.
    pub dorsal: f32,
    /// 1 là où les tissus sont minces.
    pub thin: f32,
    /// 0,5 à plat, moins dans un creux.
    pub curve: f32,
    /// Part du souffle, sur la cage thoracique.
    pub breath: f32,
    /// Gonflement du muscle de l'os dominant, en mètres au tonus maximal.
    pub swell: f32,
}

#[derive(Clone, Copy, Debug)]
pub struct Eye {
    /// Os qui porte l'œil.
    pub bone: usize,
    pub center: Vec3,
    pub out: Vec3,
    pub up: Vec3,
    pub forward: Vec3,
    pub radius: f32,
}

#[derive(Clone, Debug)]
pub struct Dressed {
    pub mesh: CreatureMesh,
    pub coat: Vec<Coat>,
    /// Os de la tête, puis ses repères au repos.
    pub head: usize,
    pub eyes: Vec<Eye>,
    /// Z du museau, hauteur de la fente, longueur, pente.
    pub mouth: [f32; 4],
    /// Position (gauche) et rayon.
    pub nostril: [f32; 4],
}

/// Un corps et sa peau, sans visage : tout ce qui coûte cher, et qui ne dépend que des segments
/// de la recette et du motif. Changer la bouche, les yeux ou le régime n'en refait rien : garder
/// ce corps et rappeler [`Grown::wear`].
#[derive(Clone, Debug)]
pub struct Grown {
    mesh: CreatureMesh,
    coat: Vec<Coat>,
}

/// Fait pousser la peau d'un maillage.
pub fn grow(mesh: CreatureMesh, pattern: &Pattern) -> Grown {
    let near = Neighbours::of(&mesh.indices, mesh.positions.len());
    let coat = attributes(&mesh, &near, pattern);
    Grown { mesh, coat }
}

impl Grown {
    /// Pose un visage : `parts`, celles d'une recette aux mêmes segments. Même résultat, au bit
    /// près, que [`dress`] sur la recette entière.
    pub fn wear(&self, parts: &[Part]) -> Dressed {
        self.clone().worn(parts.to_vec())
    }

    fn worn(self, parts: Vec<Part>) -> Dressed {
        let Self { mut mesh, coat } = self;
        mesh.parts = parts;
        let head = head_bone(&mesh.skeleton.bones);
        let mut dressed = Dressed {
            coat,
            head,
            eyes: eyes(&mesh, head),
            mouth: mouth(&mesh, head),
            nostril: nostril(&mesh, head),
            mesh,
        };
        let eyes = dressed.eyes.clone();
        eyes.iter().for_each(|eye| socket(&mut dressed, eye));
        eyes.iter().for_each(|eye| eyelid(&mut dressed, eye));
        dressed
    }
}

/// Habille un maillage : attributs de peau, puis orbites et paupières.
pub fn dress(mesh: CreatureMesh, pattern: &Pattern) -> Dressed {
    let parts = mesh.parts.clone();
    grow(mesh, pattern).worn(parts)
}

/// Même choix que l'anatomie : le bout d'axe le plus en avant.
fn head_bone(bones: &[Bone]) -> usize {
    let has_axis_child =
        |i: usize| (bones.iter()).any(|b| b.parent == Some(i) && b.kind == SegmentKind::Axis);
    let rank = |i: &usize| bones[*i].tail.z + 0.5 * bones[*i].tail.y;
    (0..bones.len())
        .filter(|i| bones[*i].kind == SegmentKind::Axis && !has_axis_child(*i))
        .max_by(|a, b| rank(a).total_cmp(&rank(b)))
        .unwrap_or(0)
}

fn smooth(near: &Neighbours, values: &mut Vec<f32>, passes: usize) {
    for _ in 0..passes {
        let next = (0..values.len()).map(|i| {
            let ring = near.get(i);
            let sum: f32 = ring.iter().map(|j| values[*j as usize]).sum();
            0.5 * values[i] + 0.5 * sum / ring.len().max(1) as f32
        });
        *values = next.collect();
    }
}

fn attributes(mesh: &CreatureMesh, near: &Neighbours, pattern: &Pattern) -> Vec<Coat> {
    let bones = &mesh.skeleton.bones;
    let count = mesh.positions.len();
    let (lo, hi) = extent(&mesh.positions);
    let size = hi.z - lo.z;

    let mut dorsal: Vec<f32> = mesh.normals.iter().map(|n| n.y).collect();
    smooth(near, &mut dorsal, 40);
    dorsal
        .iter_mut()
        .for_each(|d| *d = (*d * 0.62 + 0.5).clamp(0.0, 1.0));

    // Épaisseur locale : rayon des os qui portent le sommet, là où il se trouve sur eux.
    let along = |bone: &Bone, p: Vec3| {
        let axis = bone.tail - bone.head;
        ((p - bone.head).dot(axis) / axis.length_squared()).clamp(0.0, 1.0)
    };
    let radius = |bone: &Bone, p: Vec3| {
        bone.radius_head + (bone.radius_tail - bone.radius_head) * along(bone, p)
    };
    let mut thin: Vec<f32> = mesh
        .positions
        .iter()
        .zip(&mesh.weights)
        .map(|(p, w)| w.iter().map(|(b, k)| radius(&bones[b], *p) * k).sum())
        .collect();
    smooth(near, &mut thin, 8);

    let mut flat = mesh.positions.clone();
    for _ in 0..12 {
        let next = (0..count).map(|i| {
            let ring = near.get(i);
            let sum: Vec3 = ring.iter().map(|j| flat[*j as usize]).sum();
            flat[i] * 0.5 + sum * (0.5 / ring.len().max(1) as f32)
        });
        flat = next.collect();
    }
    let edge = mesh.grid.step;
    let mut curve: Vec<f32> = (0..count)
        .map(|i| (mesh.positions[i] - flat[i]).dot(mesh.normals[i]) / edge)
        .collect();
    smooth(near, &mut curve, 3);

    let motif = gray_scott(mesh, near, &dorsal, pattern, WORKERS);
    let girth = bones
        .iter()
        .filter(|b| b.kind == SegmentKind::Axis)
        .map(|b| b.radius_head.max(b.radius_tail))
        .fold(0.0, f32::max);
    (0..count)
        .map(|i| {
            let (p, w) = (mesh.positions[i], &mesh.weights[i]);
            let main = &bones[usize::from(w.bones[0])];
            let trunk: f32 = w
                .iter()
                .filter(|(b, _)| bones[*b].kind == SegmentKind::Axis)
                .map(|(b, k)| k * smoothstep((radius(&bones[b], p) / girth - 0.7) / 0.25))
                .sum();
            // Le ventre du muscle est au premier tiers de l'os ; rien aux articulations.
            let belly = (std::f32::consts::PI * along(main, p).sqrt())
                .sin()
                .max(0.0);
            let sure = smoothstep((w.weights[0] - w.weights[1]) * 1.5);
            let flesh = if main.kind == SegmentKind::Limb {
                0.10
            } else {
                0.0
            };
            Coat {
                pattern: motif[i],
                dorsal: dorsal[i],
                thin: (1.0 - thin[i] / (size * 0.055)).clamp(0.0, 1.0),
                curve: (0.5 + 0.30 * curve[i]).clamp(0.0, 1.0),
                breath: trunk,
                swell: flesh * belly * sure * radius(main, p),
            }
        })
        .collect()
}

fn extent(points: &[Vec3]) -> (Vec3, Vec3) {
    points.iter().fold(
        (Vec3::splat(f32::MAX), Vec3::splat(f32::MIN)),
        |(lo, hi), p| (lo.min(*p), hi.max(*p)),
    )
}

/// Point de rendez-vous des fils, à chaque itération du motif : une attente active, bien plus
/// courte que le sommeil d'un fil.
struct Rendezvous {
    workers: usize,
    arrived: AtomicUsize,
    round: AtomicUsize,
}

impl Rendezvous {
    fn wait(&self) {
        let round = self.round.load(Ordering::Acquire);
        if self.arrived.fetch_add(1, Ordering::AcqRel) + 1 == self.workers {
            self.arrived.store(0, Ordering::Relaxed);
            self.round.store(round.wrapping_add(1), Ordering::Release);
            return;
        }
        let mut spins = 0u32;
        while self.round.load(Ordering::Acquire) == round {
            if spins < 2_000 {
                spins += 1;
                std::hint::spin_loop();
            } else {
                // Moins de cœurs libres que de fils.
                std::thread::yield_now();
            }
        }
    }
}

/// Les deux réactifs d'un sommet dans un seul mot, que les fils partagent sans verrou.
fn pack([u, w]: [f32; 2]) -> u64 {
    (u64::from(u.to_bits()) << 32) | u64::from(w.to_bits())
}

fn unpack(word: u64) -> [f32; 2] {
    [
        f32::from_bits((word >> 32) as u32),
        f32::from_bits(word as u32),
    ]
}

/// Réaction-diffusion de Gray-Scott sur le graphe des arêtes : ni UV, ni couture. Chaque sommet ne
/// lit que l'itération d'avant : le résultat ne dépend pas du nombre de fils, au bit près.
fn gray_scott(
    mesh: &CreatureMesh,
    near: &Neighbours,
    dorsal: &[f32],
    pattern: &Pattern,
    workers: usize,
) -> Vec<f32> {
    let count = mesh.positions.len();
    let mut starts = Vec::with_capacity(count + 1);
    let mut links: Vec<(u32, f32)> = Vec::with_capacity(count * 6);
    for i in 0..count {
        starts.push(links.len());
        let first = links.len();
        for j in near.get(i) {
            let way = (mesh.positions[*j as usize] - mesh.positions[i]).normalize_or_zero();
            links.push((*j, 1.0 - way.z * way.z * (1.0 - 1.0 / pattern.axis)));
        }
        let sum: f32 = links[first..].iter().map(|l| l.1).sum();
        links[first..].iter_mut().for_each(|l| l.1 /= sum.max(1e-6));
    }
    starts.push(links.len());

    let mut rng = SplitMix64::new(pattern.seed);
    let mut noise: Vec<f32> = (0..count).map(|_| rng.range(0, 1000) as f32).collect();
    smooth(near, &mut noise, 6);
    let mut sorted = noise.clone();
    sorted.sort_unstable_by(f32::total_cmp);
    let level = sorted[count * 88 / 100];
    let mut now: Vec<AtomicU64> = noise
        .iter()
        .map(|n| if *n > level { [0.5, 0.3] } else { [1.0, 0.0] })
        .map(|v| AtomicU64::new(pack(v)))
        .collect();
    let mut next: Vec<AtomicU64> = (0..count).map(|_| AtomicU64::new(0)).collect();
    let loss: Vec<f32> = dorsal
        .iter()
        .map(|d| pattern.feed + pattern.kill + 0.0016 * (0.5 - d))
        .collect();
    let step = |from: &[AtomicU64], to: &[AtomicU64], range: Range<usize>| {
        for i in range {
            let (mut a, mut b) = (0.0, 0.0);
            for (j, k) in &links[starts[i]..starts[i + 1]] {
                let other = unpack(from[*j as usize].load(Ordering::Relaxed));
                a += other[0] * k;
                b += other[1] * k;
            }
            let [u, w] = unpack(from[i].load(Ordering::Relaxed));
            let r = u * w * w;
            let out = [
                u + 0.62 * (a - u) - r + pattern.feed * (1.0 - u),
                w + 0.31 * (b - w) + r - loss[i] * w,
            ];
            to[i].store(pack(out), Ordering::Relaxed);
        }
    };
    let meet = Rendezvous {
        workers,
        arrived: AtomicUsize::new(0),
        round: AtomicUsize::new(0),
    };
    std::thread::scope(|scope| {
        for worker in 0..workers {
            let (step, meet, now, next) = (&step, &meet, &now, &next);
            scope.spawn(move || {
                let mine = count * worker / workers..count * (worker + 1) / workers;
                for turn in 0..pattern.steps {
                    let (from, to) = if turn % 2 == 0 {
                        (now, next)
                    } else {
                        (next, now)
                    };
                    step(from, to, mine.clone());
                    meet.wait();
                }
            });
        }
    });
    if pattern.steps % 2 == 1 {
        std::mem::swap(&mut now, &mut next);
    }
    let now: Vec<[f32; 2]> = now.into_iter().map(|v| unpack(v.into_inner())).collect();
    let mut sorted: Vec<f32> = now.iter().map(|v| v[1]).collect();
    sorted.sort_unstable_by(f32::total_cmp);
    let (lo, hi) = (sorted[count * 3 / 100], sorted[count * 97 / 100]);
    now.iter()
        .map(|v| ((v[1] - lo) / (hi - lo).max(1e-6)).clamp(0.0, 1.0))
        .collect()
}

/// Repère de la tête : axe, dessus, côté gauche.
fn frame(bone: &Bone) -> (Vec3, Vec3, Vec3) {
    let axis = (bone.tail - bone.head).normalize_or(Vec3::Z);
    // Tête à la verticale : le dessus est la nuque, comme dans `creature_core::part`.
    let up = (Vec3::Y - axis * axis.y).normalize_or(-Vec3::Z * axis.y.signum());
    (axis, up, up.cross(axis))
}

/// Point de la peau le plus loin dans une direction, près du rayon qui part de `from`.
fn skin_along(mesh: &CreatureMesh, from: Vec3, way: Vec3, width: f32) -> Option<(Vec3, Vec3)> {
    let mut sum = (Vec3::ZERO, Vec3::ZERO, 0.0);
    for (p, n) in mesh.positions.iter().zip(&mesh.normals) {
        let rel = *p - from;
        let along = rel.dot(way);
        let off = (rel - way * along).length();
        if along > 0.0 && along < width * 12.0 && off < width && n.dot(way) > 0.2 {
            let k = 1.0 - off / width;
            sum = (sum.0 + *p * k, sum.1 + *n * k, sum.2 + k);
        }
    }
    (sum.2 > 0.0).then(|| (sum.0 / sum.2, sum.1.normalize_or(way)))
}

fn parts(mesh: &CreatureMesh, kind: PartKind) -> impl Iterator<Item = &Part> {
    mesh.parts.iter().filter(move |p| p.kind == kind)
}

/// Où une pièce tombe sur son os. Même règle que `creature_core::part::Spot`.
struct Seat {
    bone: usize,
    /// Point de l'axe de l'os.
    from: Vec3,
    /// Ce qui reste de l'os devant la pièce, bout arrondi compris, en part de sa longueur.
    ahead: f32,
    radius: f32,
    /// Part du bout arrondi déjà parcourue : 0 sur l'os, 1 à la pointe.
    over: f32,
}

fn seat(mesh: &CreatureMesh, part: &Part) -> Option<Seat> {
    let bones = &mesh.skeleton.bones;
    let index = (bones.iter()).position(|b| b.source == usize::from(part.place.segment))?;
    let bone = &bones[index];
    let tip = !(bones.iter()).any(|b| b.parent == Some(index) && b.kind == SegmentKind::Axis);
    let reach = bone.length() + if tip { bone.radius_tail } else { 0.0 };
    let along = reach * f32::from(part.place.attach) / 255.0;
    let t = (along / bone.length()).min(1.0);
    Some(Seat {
        bone: index,
        from: bone.head.lerp(bone.tail, t),
        ahead: 1.0 - along / reach,
        radius: bone.radius_head + (bone.radius_tail - bone.radius_head) * t,
        over: ((along - bone.length()) / bone.radius_tail).clamp(0.0, 1.0),
    })
}

/// Un œil et, s'il est `mirrored`, son jumeau de l'autre côté du plan de symétrie.
fn globes(eye: Eye, mirrored: bool) -> Vec<Eye> {
    let mirror = Vec3::new(-1.0, 1.0, 1.0);
    let twin = mirrored.then(|| Eye {
        center: eye.center * mirror,
        out: eye.out * mirror,
        up: eye.up * mirror,
        forward: eye.forward * mirror,
        ..eye
    });
    std::iter::once(eye).chain(twin).collect()
}

fn globe(bone: usize, axis: Vec3, up: Vec3, hit: Vec3, out: Vec3, radius: f32) -> Eye {
    let forward = (axis - out * out.dot(axis)).normalize_or(axis);
    let above = forward.cross(out).normalize_or(up);
    Eye {
        bone,
        center: hit - out * radius * 0.35,
        out,
        up: if above.y < 0.0 { -above } else { above },
        forward,
        radius,
    }
}

/// L'œil que la recette pose : l'orbite s'ouvre vers l'avant à mesure qu'elle avance sur la tête,
/// comme dans `creature_core::senses`.
fn placed_eyes(mesh: &CreatureMesh, part: &Part) -> Vec<Eye> {
    let Some(seat) = seat(mesh, part) else {
        return Vec::new();
    };
    let (axis, up, side) = frame(&mesh.skeleton.bones[seat.bone]);
    let radius = f32::from(part.size) * 0.0005;
    let (sin, cos) = (f32::from(part.place.angle) / 256.0 * std::f32::consts::TAU).sin_cos();
    // Sur le bout arrondi, la peau se referme en demi-sphère.
    let way = (side * sin + up * cos) * (1.0 - seat.over * seat.over).sqrt() + axis * seat.over;
    // Un petit œil ne trouve parfois aucun sommet dans son rayon : on élargit, puis on se
    // contente de la capsule.
    let (hit, normal) = [radius * 0.8, seat.radius * 0.5]
        .into_iter()
        .find_map(|width| skin_along(mesh, seat.from, way, width))
        .unwrap_or((seat.from + way * seat.radius, way));
    let ahead = Vec3::new(axis.x, 0.0, axis.z).normalize_or(Vec3::Z);
    let cube = (f32::from(part.place.attach) / 255.0).powi(3);
    let tilt = (GAZE_TILT_PM.0 as f32
        + GAZE_TILT_PM.1 as f32 * cube
        + GAZE_TILT_PM.2 as f32 * cube * cube)
        * 0.001;
    let out = (normal + ahead * tilt).normalize_or(way);
    globes(globe(seat.bone, axis, up, hit, out, radius), part.mirrored)
}

fn eyes(mesh: &CreatureMesh, head: usize) -> Vec<Eye> {
    if parts(mesh, PartKind::Eye).next().is_some() {
        let placed = parts(mesh, PartKind::Eye).flat_map(|p| placed_eyes(mesh, p));
        return placed.collect();
    }
    let bone = &mesh.skeleton.bones[head];
    let (axis, up, side) = frame(bone);
    let t = 0.40;
    let from = bone.head.lerp(bone.tail, t);
    let r = bone.radius_head + (bone.radius_tail - bone.radius_head) * t;
    let radius = 0.25 * r;
    let way = (side + up * 0.40 + axis * 0.16).normalize();
    let Some((hit, normal)) = skin_along(mesh, from, way, radius * 0.8) else {
        return Vec::new();
    };
    globes(globe(head, axis, up, hit, normal, radius), true)
}

fn mouth(mesh: &CreatureMesh, head: usize) -> [f32; 4] {
    let placed = parts(mesh, PartKind::Mouth)
        .next()
        .and_then(|p| Some((p, seat(mesh, p)?)));
    // Au bout du museau, sauf si la recette en dit plus.
    let head = placed.as_ref().map_or(head, |(_, seat)| seat.bone);
    let bone = &mesh.skeleton.bones[head];
    let (axis, up, _) = frame(bone);
    let snout = mesh
        .positions
        .iter()
        .zip(&mesh.weights)
        .filter(|(_, w)| usize::from(w.bones[0]) == head)
        .map(|(p, _)| p.z)
        .fold(f32::MIN, f32::max);
    let slope = -axis.y / axis.z.max(0.3);
    let Some((part, seat)) = placed else {
        let lip = bone.tail - up * (0.22 * bone.radius_tail);
        return [
            snout,
            lip.y - slope * (snout - lip.z),
            0.62 * bone.length() * axis.z.max(0.3),
            slope,
        ];
    };
    // En reculant, la fente passe du bout du museau au dessous de la tête.
    let under = (seat.ahead * 1000.0 / LOW_MOUTH_PM as f32).min(1.0);
    let way = if part.place.angle == UNDER { -up } else { up };
    let lip = seat.from + way * ((0.22 + 0.6 * under) * seat.radius);
    let front = snout - seat.ahead * bone.length() * axis.z.max(0.3);
    [
        front,
        lip.y - slope * (front - lip.z),
        f32::from(part.size) * 0.001 * axis.z.max(0.3),
        slope,
    ]
}

fn nostril(mesh: &CreatureMesh, head: usize) -> [f32; 4] {
    let bone = &mesh.skeleton.bones[head];
    let (axis, up, side) = frame(bone);
    let r = bone.radius_tail;
    let way = (axis + side * 0.62 + up * 0.55).normalize();
    match skin_along(mesh, bone.tail, way, r * 0.35) {
        Some((p, _)) => [p.x.abs(), p.y, p.z, 0.17 * r],
        None => [0.0; 4],
    }
}

/// La peau se relève en bourrelet autour de l'œil, comme une union lissée avec la paupière.
fn socket(dressed: &mut Dressed, eye: &Eye) {
    let mesh = &mut dressed.mesh;
    let k = eye.radius * 1.5;
    let mut touched = Vec::new();
    for i in 0..mesh.positions.len() {
        let gap = mesh.positions[i].distance(eye.center) - eye.radius * 1.17;
        if gap.abs() < k * 1.6 {
            touched.push(i);
            let push = (k - gap.abs()).max(0.0).powi(2) / (4.0 * k);
            mesh.positions[i] += mesh.normals[i] * push;
        }
    }
    // Normales géométriques autour de l'orbite : le champ n'a pas de bourrelet.
    let mut fresh = vec![Vec3::ZERO; mesh.positions.len()];
    for t in mesh.indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| mesh.positions[i as usize]);
        let area = (b - a).cross(c - a);
        t.iter().for_each(|i| fresh[*i as usize] += area);
    }
    for i in touched {
        mesh.normals[i] = fresh[i].normalize_or(mesh.normals[i]);
    }
}

/// Capuchon ouvert en amande autour de l'œil, porté par le même os que lui.
fn eyelid(dressed: &mut Dressed, eye: &Eye) {
    const SEGMENTS: usize = 40;
    const RINGS: usize = 12;
    const OPENING: f32 = 0.58;
    const THICK: f32 = 1.17;
    let nearest = dressed
        .mesh
        .positions
        .iter()
        .enumerate()
        .min_by(|a, b| {
            let d = |p: &Vec3| p.distance_squared(eye.center + eye.out * eye.radius);
            d(a.1).total_cmp(&d(b.1))
        })
        .map_or(0, |(i, _)| i);
    let coat = Coat {
        breath: 0.0,
        swell: 0.0,
        ..dressed.coat[nearest]
    };
    let mut weights = SkinWeights {
        bones: [eye.bone as u16; INFLUENCES],
        weights: [0.0; INFLUENCES],
    };
    weights.weights[0] = 1.0;
    let mesh = &mut dressed.mesh;
    let base = mesh.positions.len() as u32;
    for ring in 0..RINGS {
        let lip = (ring as f32 / 4.0).min(1.0);
        let back = ((ring as f32 - 4.0) / (RINGS as f32 - 5.0)).clamp(0.0, 1.0);
        for segment in 0..SEGMENTS {
            let phi = segment as f32 / SEGMENTS as f32 * std::f32::consts::TAU;
            let (sin, cos) = phi.sin_cos();
            // Paupière du haut plus lourde.
            let half = if sin > 0.0 { 0.80 } else { 1.0 } * OPENING;
            let open = 1.0 / ((cos / 0.98).powi(2) + (sin / half).powi(2)).sqrt();
            let quarter = lip * std::f32::consts::FRAC_PI_2;
            let theta = open + (1.75 - open) * back.powf(1.2) + 0.10 * (1.0 - quarter.cos()) - 0.03;
            let around = eye.up * sin + eye.forward * cos;
            let way = eye.out * theta.cos() + around * theta.sin();
            let radius = eye.radius * (0.97 + (THICK - 0.97) * quarter.sin());
            let tilt = (1.0 - lip) * 0.9;
            mesh.positions.push(eye.center + way * radius);
            mesh.normals
                .push((way * (1.0 - tilt) - around * tilt).normalize());
            mesh.weights.push(weights);
            dressed.coat.push(coat);
        }
    }
    let grid = |ring: u32, segment: u32| base + ring * SEGMENTS as u32 + segment % SEGMENTS as u32;
    // Sens antihoraire vu de l'extérieur, quel que soit le côté.
    let last = RINGS as u32 - 1;
    let [a, b, c] =
        [grid(last, 0), grid(last, 1), grid(last - 1, 0)].map(|i| mesh.positions[i as usize]);
    let flip = (b - a).cross(c - a).dot(a - eye.center) > 0.0;
    for ring in 0..last {
        for segment in 0..SEGMENTS as u32 {
            let (a, b) = (grid(ring, segment), grid(ring, segment + 1));
            let (c, d) = (grid(ring + 1, segment), grid(ring + 1, segment + 1));
            if flip {
                mesh.indices.extend([c, d, a, a, d, b]);
            } else {
                mesh.indices.extend([c, a, d, a, b, d]);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{build, compose, families, Quality, TrameChoices};
    use creature_core::cell::presets;

    const PATTERN: Pattern = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.7,
        steps: 401,
        seed: 9,
    };

    #[test]
    fn pattern_ignores_the_number_of_workers() {
        let mesh = build(&families::stilts().unwrap(), Quality::Preview).unwrap();
        let near = Neighbours::of(&mesh.indices, mesh.positions.len());
        let dorsal = vec![0.4; mesh.positions.len()];
        let bits = |workers| -> Vec<u32> {
            let motif = gray_scott(&mesh, &near, &dorsal, &PATTERN, workers);
            motif.iter().map(|v| v.to_bits()).collect()
        };
        let alone = bits(1);
        assert!([2, 3, 4, 7].iter().all(|n| bits(*n) == alone));
    }

    /// Un nouveau visage sur un corps gardé vaut le corps refait en entier.
    #[test]
    fn a_kept_body_wears_a_new_face_exactly() {
        let choices = TrameChoices {
            eyes_size: 160,
            eye_pairs: 2,
            mouth_size: 140,
            ..TrameChoices::default()
        };
        let cell = presets::player();
        let first = compose(&cell, &TrameChoices::default()).unwrap();
        let second = compose(&cell, &choices).unwrap();
        assert_eq!(first.segments(), second.segments());
        let kept = grow(build(&first, Quality::Preview).unwrap(), &PATTERN);
        let whole = dress(build(&second, Quality::Preview).unwrap(), &PATTERN);
        let told = format!("{:?}", kept.wear(second.parts()));
        assert!(told == format!("{whole:?}"));
        assert!(told != format!("{:?}", kept.wear(first.parts())));
    }
}
