//! Ce que la peau de Godot lit par sommet : motif de réaction-diffusion calculé sur la surface,
//! dos-ventre, finesse des tissus, courbure ; et le visage : yeux, paupières, bouche, narines.
//!
//! Porté de `godot/creature/tools/bake_skin.py`, sans pose : les attributs restent au repos et le
//! squelette fait le reste.

use crate::field::{smoothstep, Grid, WORKERS};
use crate::heads::{Face, Head};
use crate::lod::Level;
use crate::markings::{self, Marks, Plan, Sown};
use crate::mesher::{rough, CreatureMesh, Stop};
use crate::refine::Neighbours;
use crate::skeleton::{Bone, Skeleton};
use crate::skin::{SkinWeights, INFLUENCES};
use crate::trame::{skin_spots, SkinSpot};
use creature_core::part::UNDER;
use creature_core::senses::{advance, gaze, on_skull};
use creature_core::tuning::{GAZE_TILT_PM, LOW_MOUTH_PM};
use creature_core::{
    trame_spot, Part, PartKind, Place, Recipe, SegmentKind, SplitMix64, TrameSpot,
};
use fast_surface_nets::glam::Vec3;
use std::f32::consts::TAU;
use std::ops::Range;
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};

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
    /// Des paupières fines, à fleur de peau ([`Head::has_thin_lids`]).
    pub thin_lids: bool,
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
    /// Ce que la fente entière descend en son milieu, en part de sa longueur ; puis la part d'elle qui est ouverte :
    /// 1 jusqu'à la commissure.
    pub smile: [f32; 2],
    /// Position (gauche) et rayon.
    pub nostril: [f32; 4],
    /// Niveaux de détail, du plus fin au plus grossier. Vide tant que [`Dressed::levelled`] n'est
    /// pas passé.
    pub levels: Vec<Level>,
}

/// Un corps et sa peau, sans visage : tout ce qui coûte cher, et qui ne dépend que des segments
/// de la recette, du motif et de la tête portée ([`face`]). Tant que ces trois-là ne changent pas,
/// garder ce corps et rappeler [`Grown::wear`].
#[derive(Clone, Debug)]
pub struct Grown {
    mesh: CreatureMesh,
    coat: Vec<Coat>,
}

/// Fait pousser la peau d'un maillage.
pub fn grow(mesh: CreatureMesh, pattern: &Pattern) -> Grown {
    grown(mesh, pattern, Marks::default(), &Stop::default())
}

/// [`grow`], qui rend `None` peu après que `stop` est levé.
pub fn grow_until(mesh: CreatureMesh, pattern: &Pattern, stop: &Stop) -> Option<Grown> {
    grow_marked(mesh, pattern, Marks::default(), stop)
}

/// [`grow_until`], sous le motif `marks`. Tout autre que [`Plan::Raw`] se passe de la réaction-diffusion :
/// de `pattern`, il ne lit que la graine.
pub fn grow_marked(
    mesh: CreatureMesh,
    pattern: &Pattern,
    marks: Marks,
    stop: &Stop,
) -> Option<Grown> {
    if stop.raised() {
        return None;
    }
    let grown = grown(mesh, pattern, marks, stop);
    (!stop.raised()).then_some(grown)
}

/// Ne vaut rien si `stop` a été levé en chemin.
fn grown(mesh: CreatureMesh, pattern: &Pattern, marks: Marks, stop: &Stop) -> Grown {
    let near = Neighbours::of(&mesh.indices, mesh.positions.len());
    let coat = attributes(&mesh, &near, (pattern, marks), stop);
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
        let (slit, smile) = mouth(&mesh, head);
        let mut dressed = Dressed {
            coat,
            head,
            eyes: eyes(&mesh, head),
            mouth: slit,
            smile,
            nostril: nostril(&mesh, head),
            levels: Vec::new(),
            mesh,
        };
        let eyes = dressed.eyes.clone();
        // Des paupières fines se posent sur la peau : rien à relever autour.
        let deep = eyes.iter().filter(|eye| !eye.thin_lids);
        deep.for_each(|eye| socket(&mut dressed, eye));
        eyes.iter().for_each(|eye| eyelid(&mut dressed, eye));
        dressed
    }
}

/// Habille un maillage : attributs de peau, puis orbites et paupières.
pub fn dress(mesh: CreatureMesh, pattern: &Pattern) -> Dressed {
    let parts = mesh.parts.clone();
    grow(mesh, pattern).worn(parts)
}

/// La tête qui entre dans la chair de ce corps : elle change avec le régime et la place de l'œil.
/// `None` quand l'avant n'a pas de museau, comme sur les corps du joueur.
pub fn face(recipe: &Recipe) -> Option<Face> {
    let skeleton = Skeleton::of(recipe);
    crate::anatomy::head(&skeleton).and(skeleton.head)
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

/// 0 au ventre, 1 sur le dos.
fn dorsal_of(mesh: &CreatureMesh, near: &Neighbours) -> Vec<f32> {
    let mut dorsal: Vec<f32> = mesh.normals.iter().map(|n| n.y).collect();
    smooth(near, &mut dorsal, 40);
    dorsal
        .iter_mut()
        .for_each(|d| *d = (*d * 0.62 + 0.5).clamp(0.0, 1.0));
    dorsal
}

/// Les taches d'un corps, semées sur son ébauche quelle que soit la finesse de `mesh` : sinon chaque maillage
/// aurait les siennes, et elles sauteraient quand le corps complet remplace l'ébauche. `None` : motif sans taches.
fn sown(
    mesh: &CreatureMesh,
    dorsal: &[f32],
    (marks, seed): (Marks, u64),
    stop: &Stop,
) -> Option<Sown> {
    if !marks.plan.is_dotted() {
        return None;
    }
    let head = head_bone(&mesh.skeleton.bones);
    // Une erreur ici est un arrêt demandé : ce qui suit ne servira pas.
    match rough(mesh, stop).ok()? {
        None => Some(markings::sow(mesh, dorsal, (marks, seed), head)),
        Some(draft) => {
            let near = Neighbours::of(&draft.indices, draft.positions.len());
            let dorsal = dorsal_of(&draft, &near);
            Some(markings::sow(&draft, &dorsal, (marks, seed), head))
        }
    }
}

/// Le milieu de chaque tache.
#[cfg(test)]
pub(crate) fn centres(mesh: &CreatureMesh, marks: Marks, seed: u64) -> Vec<Vec3> {
    let near = Neighbours::of(&mesh.indices, mesh.positions.len());
    let dorsal = dorsal_of(mesh, &near);
    let sown = sown(mesh, &dorsal, (marks, seed), &Stop::default());
    sown.map_or_else(Vec::new, |sown| sown.centres().collect())
}

fn attributes(
    mesh: &CreatureMesh,
    near: &Neighbours,
    (pattern, marks): (&Pattern, Marks),
    stop: &Stop,
) -> Vec<Coat> {
    let bones = &mesh.skeleton.bones;
    let count = mesh.positions.len();
    let (lo, hi) = extent(&mesh.positions);
    let size = hi.z - lo.z;

    // Épaisseur locale : rayon des os qui portent le sommet, là où il se trouve sur eux.
    let along = |bone: &Bone, p: Vec3| {
        let axis = bone.tail - bone.head;
        ((p - bone.head).dot(axis) / axis.length_squared()).clamp(0.0, 1.0)
    };
    let radius = |bone: &Bone, p: Vec3| {
        bone.radius_head + (bone.radius_tail - bone.radius_head) * along(bone, p)
    };
    let thin = || {
        let mut thin: Vec<f32> = mesh
            .positions
            .iter()
            .zip(&mesh.weights)
            .map(|(p, w)| w.iter().map(|(b, k)| radius(&bones[b], *p) * k).sum())
            .collect();
        smooth(near, &mut thin, 8);
        thin
    };

    let curve = || {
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
        curve
    };

    // Un fil par lissage, pas par tranche : les trois ne prenaient ensemble qu'une vingtaine de
    // millisecondes, en une soixantaine de passes trop courtes pour ouvrir des fils à chacune.
    // Aucun des trois ne lit les autres.
    let (dorsal, thin, curve) = std::thread::scope(|scope| {
        let (thin, curve) = (scope.spawn(thin), scope.spawn(curve));
        (dorsal_of(mesh, near), joined(thin), joined(curve))
    });

    let motif = match marks.plan {
        Plan::Raw => gray_scott(mesh, near, &dorsal, pattern, (WORKERS, stop)),
        _ => {
            let sown = sown(mesh, &dorsal, (marks, pattern.seed), stop);
            let head = head_bone(bones);
            markings::paint(mesh, &dorsal, (marks, pattern.seed), head, sown, stop)
        }
    };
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

/// Ce qu'un fil a calculé ; sa panique, s'il en a eu une, passe à celui qui l'attendait.
fn joined<T>(thread: std::thread::ScopedJoinHandle<'_, T>) -> T {
    thread
        .join()
        .unwrap_or_else(|panic| std::panic::resume_unwind(panic))
}

fn extent(points: &[Vec3]) -> (Vec3, Vec3) {
    points.iter().fold(
        (Vec3::splat(f32::MAX), Vec3::splat(f32::MIN)),
        |(lo, hi), p| (lo.min(*p), hi.max(*p)),
    )
}

/// Point de rendez-vous des fils, à chaque itération du motif : une attente active, bien plus
/// courte que le sommeil d'un fil.
struct Rendezvous<'a> {
    workers: usize,
    stop: &'a Stop,
    /// Le drapeau, lu une seule fois par tour : tous les fils quittent au même tour, ou aucun.
    over: AtomicBool,
    arrived: AtomicUsize,
    round: AtomicUsize,
}

impl Rendezvous<'_> {
    /// Rend `false` s'il faut s'arrêter là.
    fn wait(&self) -> bool {
        let round = self.round.load(Ordering::Acquire);
        if self.arrived.fetch_add(1, Ordering::AcqRel) + 1 == self.workers {
            self.arrived.store(0, Ordering::Relaxed);
            let over = self.stop.raised();
            self.over.store(over, Ordering::Relaxed);
            self.round.store(round.wrapping_add(1), Ordering::Release);
            return !over;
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
        !self.over.load(Ordering::Relaxed)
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
    (workers, stop): (usize, &Stop),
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
        stop,
        over: AtomicBool::new(false),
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
                    if !meet.wait() {
                        return;
                    }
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

/// Jusqu'où chercher la peau d'abord, en rayons de l'os qui porte la pièce.
const NEAR_SKIN: f32 = 2.5;
/// Écarts permis entre l'œil posé et sa place sur la peau, en mètres et en radians.
const EYE_SLIP: f32 = 0.0045;
const EYE_LEAN: f32 = 0.157;
/// Écart permis entre l'œil affiché et le regard des sens, en radians. Large sur la tête (65°) :
/// l'œil y suit la peau, et les corps existants gardent le leur ; étroit ailleurs (15°).
const SKULL_SLACK: f32 = 1.134;
const BODY_SLACK: f32 = 0.262;
/// Écart, en mètres, à partir duquel la moyenne des sommets mêle deux peaux et ne compte plus ; elle
/// s'efface dès la moitié.
const TORN: f32 = 0.02;

/// Point de la peau le plus loin dans une direction, près du rayon qui part de `from`.
fn skin_along(mesh: &CreatureMesh, from: Vec3, way: Vec3, width: f32) -> Option<(Vec3, Vec3)> {
    let mut sum = (Vec3::ZERO, Vec3::ZERO, 0.0);
    let skin = (mesh.positions.iter().zip(&mesh.normals).enumerate())
        .filter(|(i, _)| !mesh.horn.contains(i));
    for (_, (p, n)) in skin {
        let rel = *p - from;
        let along = rel.dot(way);
        if along <= 0.0 || along >= width * 12.0 {
            continue;
        }
        let off = (rel - way * along).length();
        if off < width && n.dot(way) > 0.2 {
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
    /// Vers la peau, perpendiculaire à l'os ; sur un bout arrondi, la peau se referme en
    /// demi-sphère.
    way: Vec3,
}

fn seat(mesh: &CreatureMesh, part: &Part) -> Option<Seat> {
    let bones = &mesh.skeleton.bones;
    let index = (bones.iter()).position(|b| b.source == usize::from(part.place.segment))?;
    let bone = &bones[index];
    let tip = !(bones.iter()).any(|b| b.parent == Some(index) && b.kind == SegmentKind::Axis);
    let reach = bone.length() + if tip { bone.radius_tail } else { 0.0 };
    let along = reach * f32::from(part.place.attach) / 255.0;
    let t = (along / bone.length()).min(1.0);
    let over = ((along - bone.length()) / bone.radius_tail).clamp(0.0, 1.0);
    let (axis, up, side) = frame(bone);
    let (sin, cos) = (f32::from(part.place.angle) / 256.0 * TAU).sin_cos();
    Some(Seat {
        bone: index,
        from: bone.head.lerp(bone.tail, t),
        ahead: 1.0 - along / reach,
        radius: bone.radius_head + (bone.radius_tail - bone.radius_head) * t,
        way: (side * sin + up * cos) * (1.0 - over * over).sqrt() + axis * over,
    })
}

/// La peau à une place.
struct Landing {
    /// Celle que [`skin_spots`] a montrée au joueur ; `None` si une patte ou un pétale la couvre.
    offered: Option<SkinSpot>,
    /// La même, ou la peau de ce qui couvre la place.
    outer: Option<SkinSpot>,
}

/// Une peau par place, dans le même ordre ; les places sont des os de ce corps.
fn landed(mesh: &CreatureMesh, places: &[Place]) -> Vec<Landing> {
    let spots: Vec<TrameSpot> = (places.iter())
        .filter_map(|place| trame_spot(&mesh.layout, *place))
        .collect();
    if spots.is_empty() {
        return Vec::new();
    }
    let ray = |spot: &TrameSpot| {
        let [core, end] =
            [spot.core, spot.position].map(|p| Vec3::from(p.map(|c| c as f32 * 0.001)));
        (core, end - core)
    };
    let (mut lo, mut hi) = (Vec3::MAX, Vec3::MIN);
    for (core, out) in spots.iter().map(ray) {
        let far = core + out * NEAR_SKIN + out.normalize_or_zero() * mesh.grid.step;
        (lo, hi) = (lo.min(core).min(far), hi.max(core).max(far));
    }
    // Le champ seul compte ; le chercher près des places suffit presque toujours, et l'index de
    // tout le corps coûterait autant que le visage.
    let mut field = CreatureMesh {
        positions: Vec::new(),
        normals: Vec::new(),
        weights: Vec::new(),
        indices: Vec::new(),
        horn: 0..0,
        gape_mm: None,
        skeleton: mesh.skeleton.clone(),
        layout: mesh.layout.clone(),
        grid: Grid::covering((lo, hi), mesh.grid.step),
        parts: Vec::new(),
    };
    let near = land(&field, &spots);
    // La marche ne recule pas : arrivée dans la boîte, elle n'en est pas sortie.
    let inside = |(spot, landing): (&TrameSpot, &Landing)| {
        let (core, out) = ray(spot);
        let skin = landing.outer;
        skin.is_some_and(|s| s.position.distance(core) < out.length() * NEAR_SKIN)
    };
    if spots.iter().zip(&near).all(inside) {
        return near;
    }
    field.grid = mesh.grid;
    land(&field, &spots)
}

fn land(field: &CreatureMesh, spots: &[TrameSpot]) -> Vec<Landing> {
    let offered = skin_spots(field, spots);
    // Une place cachée se cherche encore, comme si rien n'interdisait de la proposer.
    let hidden = spots
        .iter()
        .zip(&offered)
        .filter(|(_, skin)| skin.is_none());
    let open: Vec<TrameSpot> = hidden
        .map(|(spot, _)| TrameSpot {
            median: true,
            ..*spot
        })
        .collect();
    let mut open = if open.is_empty() {
        Vec::new().into_iter()
    } else {
        skin_spots(field, &open).into_iter()
    };
    (offered.into_iter())
        .map(|offered| Landing {
            offered,
            outer: offered.or_else(|| open.next().flatten()),
        })
        .collect()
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
        thin_lids: false,
    }
}

/// Peau et normale sous l'œil : sa place dans le champ, celle que l'écran a montrée. La moyenne des
/// sommets, qui a toujours posé les yeux des corps existants, la nuance de [`EYE_SLIP`] au plus.
fn eye_skin(mesh: &CreatureMesh, seat: &Seat, landing: &Landing, radius: f32) -> (Vec3, Vec3) {
    // Un petit œil ne trouve parfois aucun sommet dans son rayon : on élargit.
    let mean = [radius * 0.8, seat.radius * 0.5]
        .into_iter()
        .find_map(|width| skin_along(mesh, seat.from, seat.way, width));
    let Some(spot) = landing.offered else {
        // Une place que l'écran ne propose pas. La moyenne vaut si elle tombe sur la peau.
        let on_skin = |(p, _): &(Vec3, Vec3)| {
            let reach = mesh.grid.step.max(radius).powi(2);
            mesh.positions
                .iter()
                .any(|v| v.distance_squared(*p) < reach)
        };
        return (mean.filter(on_skin))
            .or_else(|| landing.outer.map(|s| (s.position, s.normal)))
            .unwrap_or((seat.from + seat.way * seat.radius, seat.way));
    };
    let Some((hit, normal)) = mean else {
        return (spot.position, spot.normal);
    };
    let (slip, lean) = (
        hit.distance(spot.position),
        normal.angle_between(spot.normal),
    );
    if slip <= EYE_SLIP && lean <= EYE_LEAN {
        return (hit, normal);
    }
    let trust = 1.0 - smoothstep(2.0 * slip / TORN - 1.0);
    let part = |gap: f32, most: f32| trust * (most / gap.max(1e-6)).min(1.0);
    (
        spot.position.lerp(hit, part(slip, EYE_SLIP)),
        (spot.normal.lerp(normal, part(lean, EYE_LEAN))).normalize_or(spot.normal),
    )
}

/// Le fond de l'orbite d'un crâne : la peau, le regard, le rayon du globe. Sur une petite tête à la grille
/// grossière, aucun sommet n'est assez près : on élargit, plutôt que de poser l'œil hors de l'orbite.
fn orbit(mesh: &CreatureMesh, head: &Head) -> Option<(Vec3, Vec3, f32)> {
    let (from, way, radius) = head.eye();
    let (hit, _) = [0.8, 1.6, 3.2, 6.4]
        .into_iter()
        .find_map(|wide| skin_along(mesh, from, way, wide * radius))?;
    // La moyenne d'un large cylindre glisse de côté : seule sa profondeur compte.
    Some((from + way * (hit - from).dot(way), way, radius))
}

/// L'œil que la recette pose : l'orbite s'ouvre vers l'avant à mesure qu'elle avance sur la tête, et
/// sur la tête seulement, comme dans `creature_core::senses`.
fn placed_eyes(
    mesh: &CreatureMesh,
    part: &Part,
    landing: &Landing,
    skull: Option<&Head>,
) -> Vec<Eye> {
    let Some(seat) = seat(mesh, part) else {
        return Vec::new();
    };
    let (axis, up, _) = frame(&mesh.skeleton.bones[seat.bone]);
    // Une seule amande par corps : le shader n'en ferme qu'une.
    let thin_lids = skull.is_some_and(Head::has_thin_lids);
    // Sur un crâne, le globe est dans l'orbite, à son échelle ; les sens lisent toujours la recette.
    let mut pairs = parts(mesh, PartKind::Eye).filter(|p| p.mirrored);
    let main = if skull.is_some_and(Head::is_written) {
        // La plus grande paire du crâne, comme `creature_core::head::main_eye` : une paire ajoutée plus en
        // arrière passe avant elle dans la recette.
        let near = pairs.filter(|p| p.place.segment == part.place.segment);
        near.reduce(|best, p| if p.size > best.size { p } else { best })
    } else {
        pairs.next()
    };
    let skull = skull.filter(|h| h.bone() == seat.bone && main == Some(part));
    let set = skull.and_then(|head| orbit(mesh, head));
    let (hit, normal, radius) = set.unwrap_or_else(|| {
        let radius = f32::from(part.size) * 0.0005;
        let (hit, normal) = eye_skin(mesh, &seat, landing, radius);
        (hit, normal, radius)
    });
    let ahead = Vec3::new(axis.x, 0.0, axis.z).normalize_or(Vec3::Z);
    let advance = advance(&mesh.layout, part.place);
    let cube = (f32::from(advance) / 255.0).powi(3);
    let tilt = (GAZE_TILT_PM.0 as f32
        + GAZE_TILT_PM.1 as f32 * cube
        + GAZE_TILT_PM.2 as f32 * cube * cube)
        * 0.001;
    let out = (normal + ahead * tilt).normalize_or(seat.way);
    // Là où les sens disent que l'œil regarde, à l'inclinaison de la peau près.
    let look = Vec3::from(gaze(&mesh.layout, part.place).map(|c| c as f32));
    let slack = if on_skull(&mesh.layout, part.place) {
        SKULL_SLACK
    } else {
        BODY_SLACK
    };
    let out = match look.try_normalize() {
        Some(look) if look.angle_between(out) > slack => {
            let off = (out - look * out.dot(look)).normalize_or(look.any_orthonormal_vector());
            look * slack.cos() + off * slack.sin()
        }
        _ => out,
    };
    let mut eye = globe(seat.bone, axis, up, hit, out, radius);
    if thin_lids {
        eye.thin_lids = true;
        eye.center = hit - eye.out * (THIN_LIDS.0 * radius);
    }
    globes(eye, part.mirrored)
}

fn eyes(mesh: &CreatureMesh, head: usize) -> Vec<Eye> {
    let written: Vec<&Part> = parts(mesh, PartKind::Eye).collect();
    if !written.is_empty() {
        let places: Vec<Place> = written.iter().map(|p| p.place).collect();
        let placed = written.into_iter().zip(landed(mesh, &places));
        let skull = crate::anatomy::head(&mesh.skeleton);
        return placed
            .flat_map(|(p, l)| placed_eyes(mesh, p, &l, skull.as_ref()))
            .collect();
    }
    let bone = &mesh.skeleton.bones[head];
    let (axis, up, side) = frame(bone);
    if let Some(skull) = crate::anatomy::head(&mesh.skeleton) {
        let Some((hit, way, radius)) = orbit(mesh, &skull) else {
            return Vec::new();
        };
        // Au fond de l'orbite, la peau ne dit plus où l'œil regarde.
        return globes(globe(head, axis, up, hit, way, radius), true);
    }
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

fn mouth(mesh: &CreatureMesh, head: usize) -> ([f32; 4], [f32; 2]) {
    const STRAIGHT: [f32; 2] = [0.0, 1.0];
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
    // Sur le cou et le tronc, aucun corps existant n'a de bouche : la fente passe par sa place.
    if let Some((part, _)) = placed
        .as_ref()
        .filter(|(p, _)| !on_skull(&mesh.layout, p.place))
    {
        if let Some(skin) = landed(mesh, &[part.place]).pop().and_then(|l| l.outer) {
            let long = f32::from(part.size) * 0.001 * axis.z.max(0.3);
            return ([skin.position.z, skin.position.y, long, slope], STRAIGHT);
        }
    }
    // Une tête de mammifère a sa ligne de bouche ; la recette n'en règle que la longueur.
    let near = LOW_MOUTH_PM as f32 * 0.001;
    let front = placed.as_ref().is_none_or(|(_, seat)| seat.ahead < near);
    let skull = crate::anatomy::head(&mesh.skeleton).filter(|_| front);
    if let Some([lip, corner]) = skull.map(|skull| skull.mouth()) {
        let run = (lip.z - corner.z).max(1e-4);
        let long = placed.map_or(run, |(part, _)| match mesh.gape_mm {
            // Un type écrit : la part que comptent les sens est la part dessinée.
            Some(full) => run * (f32::from(part.size) / f32::from(full.max(1))).min(1.0),
            None => (f32::from(part.size) * 0.001 * axis.z.max(0.3)).min(run),
        });
        let sag = mesh.skeleton.head.map_or(0.0, |face| face.smile());
        let slit = [lip.z, lip.y, long, (corner.y - lip.y) / run];
        return (slit, [sag, long / run]);
    }
    let Some((part, seat)) = placed else {
        let lip = bone.tail - up * (0.22 * bone.radius_tail);
        let long = 0.62 * bone.length() * axis.z.max(0.3);
        let slit = [snout, lip.y - slope * (snout - lip.z), long, slope];
        return (slit, STRAIGHT);
    };
    // En reculant, la fente passe du bout du museau au dessous de la tête.
    let under = (seat.ahead * 1000.0 / LOW_MOUTH_PM as f32).min(1.0);
    let way = if part.place.angle == UNDER { -up } else { up };
    let lip = seat.from + way * ((0.22 + 0.6 * under) * seat.radius);
    let front = snout - seat.ahead * bone.length() * axis.z.max(0.3);
    let long = f32::from(part.size) * 0.001 * axis.z.max(0.3);
    let slit = [front, lip.y - slope * (front - lip.z), long, slope];
    (slit, STRAIGHT)
}

fn nostril(mesh: &CreatureMesh, head: usize) -> [f32; 4] {
    let bone = &mesh.skeleton.bones[head];
    let (axis, up, side) = frame(bone);
    if let Some((p, r)) = crate::anatomy::head(&mesh.skeleton).map(|skull| skull.nostril()) {
        return [p.x.abs(), p.y, p.z, r];
    }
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
    let lid = eye.radius * LID_THICK;
    let k = eye.radius * 1.5;
    let mut touched = Vec::new();
    let mut moved = vec![false; mesh.positions.len()];
    let reach = lid + k * 1.6;
    for i in 0..mesh.positions.len() {
        // Rejet rapide : ce sommet est loin de l'œil.
        if (mesh.positions[i] - eye.center).abs().max_element() > reach {
            continue;
        }
        let gap = mesh.positions[i].distance(eye.center) - lid;
        if gap.abs() < k * 1.6 {
            touched.push(i);
            moved[i] = true;
            let push = (k - gap.abs()).max(0.0).powi(2) / (4.0 * k);
            mesh.positions[i] += mesh.normals[i] * push;
        }
    }
    // Normales géométriques autour de l'orbite : le champ n'a pas de bourrelet.
    let mut fresh = vec![Vec3::ZERO; mesh.positions.len()];
    for t in mesh.indices.as_chunks::<3>().0 {
        // Sans court-circuit : cette boucle passe sur tout le corps, pour chaque œil.
        let [a, b, c] = t.map(|i| moved[i as usize]);
        if !(a | b | c) {
            continue;
        }
        let [a, b, c] = t.map(|i| mesh.positions[i as usize]);
        let area = (b - a).cross(c - a);
        t.iter().for_each(|i| fresh[*i as usize] += area);
    }
    for i in touched {
        mesh.normals[i] = fresh[i].normalize_or(mesh.normals[i]);
    }
}

/// L'amande ouverte, en radians depuis l'axe de l'œil : au coin, puis en haut et en bas, où la paupière du haut
/// est plus lourde. `lid_open` (`skin_body.gdshaderinc`) en porte les sinus : la peau s'y ferme.
const LID_ANGLES: [f32; 3] = [0.98, 0.80 * 0.58, 0.58];
/// Celle des paupières fines : presque ronde.
const THIN_ANGLES: [f32; 3] = [0.80, 0.66, 0.70];

/// Les sinus de l'amande de ces yeux, pour le shader : coin, haut, bas.
pub fn lid_open(eyes: &[Eye]) -> [f32; 3] {
    let thin = eyes.iter().any(|eye| eye.thin_lids);
    let angles = if thin { THIN_ANGLES } else { LID_ANGLES };
    angles.map(f32::sin)
}

/// Le dehors d'une paupière, en rayons du globe.
const LID_THICK: f32 = 1.17;
/// Des paupières fines : de combien le globe s'enfonce sous la peau, leur dehors, en rayons du globe, et de combien
/// le coin du museau dépasse ; puis le rayon où la paupière rejoint la peau.
const THIN_LIDS: (f32, f32, f32, f32) = (0.55, 1.05, 0.07, 1.65);

/// La peau autour d'un œil, vue dans l'axe de son regard.
struct Patch {
    /// Les triangles : leurs coins, comptés du centre de l'œil, leurs normales, leur peau.
    faces: Vec<([Vec3; 3], [Vec3; 3], [Coat; 3])>,
    out: Vec3,
}

impl Patch {
    fn around(dressed: &Dressed, eye: &Eye) -> Self {
        let mesh = &dressed.mesh;
        let reach = (THIN_LIDS.3 + 1.0) * eye.radius;
        let near = |i: &u32| mesh.positions[*i as usize].distance(eye.center) < reach;
        let faces = (mesh.indices.as_chunks::<3>().0.iter())
            .filter(|t| t.iter().any(near))
            .map(|t| t.map(|i| i as usize))
            .filter(|t| t.iter().any(|i| mesh.normals[*i].dot(eye.out) > 0.0))
            .map(|t| {
                (
                    t.map(|i| mesh.positions[i] - eye.center),
                    t.map(|i| mesh.normals[i]),
                    t.map(|i| dressed.coat[i]),
                )
            })
            .collect();
        Self {
            faces,
            out: eye.out,
        }
    }

    /// La peau ne mord ni sur l'œil ni sur sa paupière : ce qui les couvrait passe dessous.
    fn clear(&self, mesh: &mut CreatureMesh, eye: &Eye) {
        let (r, wide) = (eye.radius, THIN_LIDS.3 * eye.radius);
        for i in 0..mesh.positions.len() {
            let off = mesh.positions[i] - eye.center;
            let high = off.dot(eye.out);
            let flat = off - eye.out * high;
            let far = flat.length();
            if far > wide || high.abs() > 1.6 * r || mesh.normals[i].dot(eye.out) < 0.0 {
                continue;
            }
            let way = flat / far.max(1e-6);
            let open = almond(way.dot(eye.up), way.dot(eye.forward), true);
            let [near, lip] = rim(open, r);
            let most = if far < near {
                // Derrière le globe ou sa paupière.
                (r * r - far * far).max(0.0).sqrt().min(lip) - 0.15 * r
            } else {
                let Some((foot, ..)) = self.at(way * near) else {
                    continue;
                };
                let back = (far - near) / (wide - near);
                high + (lip - foot).min(0.0) * (1.0 - back).powi(2) - 0.05 * r * (1.0 - back * back)
            };
            mesh.positions[i] -= eye.out * (high - most).max(0.0);
        }
    }

    /// Sous ce point, compté du centre de l'œil : la hauteur de la peau, sa normale et ce qu'elle porte.
    fn at(&self, point: Vec3) -> Option<(f32, Vec3, Coat)> {
        let mut best: Option<(f32, Vec3, Coat)> = None;
        for (p, normals, coats) in &self.faces {
            let flat = |a: Vec3, b: Vec3| (a - point).cross(b - point).dot(self.out);
            let w = [flat(p[1], p[2]), flat(p[2], p[0]), flat(p[0], p[1])];
            let area: f32 = w.iter().sum();
            if area.abs() < 1e-12 || w.iter().any(|w| w / area < -0.02) {
                continue;
            }
            let w = w.map(|w| w / area);
            let high: f32 = (0..3).map(|k| w[k] * p[k].dot(self.out)).sum();
            if best.as_ref().is_some_and(|(b, ..)| *b >= high) {
                continue;
            }
            let mix = |read: fn(&Coat) -> f32| (0..3).map(|k| w[k] * read(&coats[k])).sum::<f32>();
            let coat = Coat {
                pattern: mix(|c| c.pattern),
                dorsal: mix(|c| c.dorsal),
                thin: mix(|c| c.thin),
                curve: mix(|c| c.curve),
                breath: 0.0,
                swell: 0.0,
            };
            let normal: Vec3 = (0..3).map(|k| normals[k] * w[k]).sum();
            best = Some((high, normal.normalize_or(self.out), coat));
        }
        best
    }
}

/// L'angle où s'ouvre la paupière, depuis l'axe de l'œil, dans cette direction autour de lui.
fn almond(sin: f32, cos: f32, thin: bool) -> f32 {
    let [corner, top, low] = if thin { THIN_ANGLES } else { LID_ANGLES };
    let half = if sin > 0.0 { top } else { low };
    let open = 1.0 / ((cos / corner).powi(2) + (sin / half).powi(2)).sqrt();
    if thin && cos > 0.0 {
        // Un tout petit coin, vers le museau.
        return open * (1.0 + THIN_LIDS.2 * (-(sin / 0.45).powi(2)).exp());
    }
    open
}

/// Le dehors du bord d'une paupière fine : à quelle distance de l'axe de l'œil, et à quelle hauteur sur lui.
fn rim(open: f32, radius: f32) -> [f32; 2] {
    let edge = open + 0.07;
    [edge.sin(), edge.cos()].map(|v| v * radius * THIN_LIDS.1)
}

/// Ce dont la paupière dépasse la peau à son bord. Sous le flanc du museau, elle passe dessous : la peau s'y creuse.
fn thin_rise(gap: f32, radius: f32) -> f32 {
    if gap < 0.0 {
        gap
    } else {
        gap.max(0.02 * radius)
    }
}

/// Capuchon ouvert en amande autour de l'œil, porté par le même os que lui.
fn eyelid(dressed: &mut Dressed, eye: &Eye) {
    const SEGMENTS: usize = 40;
    const RINGS: usize = 12;
    let thick = if eye.thin_lids {
        THIN_LIDS.1
    } else {
        LID_THICK
    };
    let pole = eye.center + eye.out * eye.radius;
    let mut nearest = 0;
    let mut least = f32::MAX;
    for (i, p) in dressed.mesh.positions.iter().enumerate() {
        let gap = p.distance_squared(pole);
        if gap < least {
            (nearest, least) = (i, gap);
        }
    }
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
    let skin = eye.thin_lids.then(|| Patch::around(dressed, eye));
    let mesh = &mut dressed.mesh;
    if let Some(skin) = &skin {
        skin.clear(mesh, eye);
    }
    let base = mesh.positions.len() as u32;
    for ring in 0..RINGS {
        let lip = (ring as f32 / 4.0).min(1.0);
        let back = ((ring as f32 - 4.0) / (RINGS as f32 - 5.0)).clamp(0.0, 1.0);
        for segment in 0..SEGMENTS {
            let phi = segment as f32 / SEGMENTS as f32 * std::f32::consts::TAU;
            let (sin, cos) = phi.sin_cos();
            let open = almond(sin, cos, eye.thin_lids);
            let quarter = lip * std::f32::consts::FRAC_PI_2;
            let theta = open + (1.75 - open) * back.powf(1.2) + 0.10 * (1.0 - quarter.cos()) - 0.03;
            let around = eye.up * sin + eye.forward * cos;
            let way = eye.out * theta.cos() + around * theta.sin();
            let radius = eye.radius * (0.97 + (thick - 0.97) * quarter.sin());
            let tilt = (1.0 - lip) * 0.9;
            if let Some(skin) = skin.as_ref().filter(|_| ring > 4) {
                // Du bord de la paupière à la peau, une seule pente : rien ne fait un anneau autour de l'œil.
                let [near, high] = rim(open, eye.radius);
                let wide = THIN_LIDS.3 * eye.radius - near;
                let out = near + wide * back;
                let (floor, normal, own) = skin.at(around * out).unwrap_or((0.0, eye.out, coat));
                let (foot, ..) = skin.at(around * near).unwrap_or((0.0, eye.out, coat));
                let rise = thin_rise(high - foot, eye.radius);
                // Elle arrive à plat sur la peau, et passe dessous tout au bord : aucun cercle ne se voit.
                let over = rise * (1.0 - back).powi(3) - 0.005 * eye.radius * back.powi(8);
                let slope = 3.0 * rise * (1.0 - back).powi(2) / wide;
                // Jamais sous le globe, qui affleurerait.
                let globe = ((1.03 * eye.radius).powi(2) - out * out).max(0.0).sqrt();
                let high = if out < 1.03 * eye.radius {
                    (floor + over).max(globe)
                } else {
                    floor + over
                };
                mesh.positions
                    .push(eye.center + around * out + eye.out * high);
                mesh.normals.push((normal + around * slope).normalize());
                mesh.weights.push(weights);
                dressed.coat.push(own);
                continue;
            }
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
    use crate::shape::shaped;
    use crate::{build, compose, families, Legs, Quality, Shape, Size, TrameChoices};
    use creature_core::cell::{presets, random_cell, CellRecipe};
    use creature_core::trame_spots;

    const PATTERN: Pattern = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.7,
        steps: 401,
        seed: 9,
    };

    /// La peau se ferme sur l'amande que le maillage a laissée ouverte.
    #[test]
    fn the_shader_closes_the_almond_the_mesh_opens() {
        let shader = include_str!("../../../godot/creature/shaders/skin_body.gdshaderinc");
        let told = shader.split("lid_open = vec3(").nth(1).unwrap();
        let told = told.split(')').next().unwrap().split(',');
        let told: Vec<f32> = told.map(|v| v.trim().parse().unwrap()).collect();
        let cut = LID_ANGLES.map(f32::sin);
        for (told, cut) in told.iter().zip(cut) {
            assert!((told - cut).abs() < 0.002, "{told} {cut}");
        }
    }

    #[test]
    fn pattern_ignores_the_number_of_workers() {
        let mesh = build(&families::stilts().unwrap(), Quality::Preview).unwrap();
        let near = Neighbours::of(&mesh.indices, mesh.positions.len());
        let dorsal = vec![0.4; mesh.positions.len()];
        let bits = |workers| -> Vec<u32> {
            let motif = gray_scott(&mesh, &near, &dorsal, &PATTERN, (workers, &Stop::default()));
            motif.iter().map(|v| v.to_bits()).collect()
        };
        let alone = bits(1);
        assert!([2, 3, 4, 7].iter().all(|n| bits(*n) == alone));
    }

    /// Un nouveau visage sur un corps gardé vaut le corps refait en entier.
    #[test]
    fn a_kept_body_wears_a_new_face_exactly() {
        let family = |cell: &CellRecipe| families::heir(cell).unwrap().0;
        let bare = (0..60).map(random_cell).find(|c| family(c) == 1).unwrap();
        for cell in [presets::player(), bare] {
            let first = compose(&cell, &TrameChoices::default()).unwrap();
            let choices = TrameChoices {
                // Sur un crâne, la taille des yeux change l'orbite, donc la tête : le corps se refait.
                eyes_size: if first.head().is_some() { 100 } else { 130 },
                eye_pairs: 2,
                mouth_size: 140,
                ..TrameChoices::default()
            };
            let second = compose(&cell, &choices).unwrap();
            assert_eq!(first.segments(), second.segments());
            let kept = grow(build(&first, Quality::Preview).unwrap(), &PATTERN);
            let whole = dress(build(&second, Quality::Preview).unwrap(), &PATTERN);
            let told = format!("{:?}", kept.wear(second.parts()));
            assert!(told == format!("{whole:?}"));
            assert!(told != format!("{:?}", kept.wear(first.parts())));
        }
    }

    /// Un œil se pose à la place montrée, à moins de 5 mm et 10°, même derrière une patte.
    #[test]
    fn eyes_lie_on_the_skin_they_were_shown() {
        for family in families::all().unwrap() {
            let slim = Shape {
                size: Size::from_code(1),
                legs: Legs::from_code(3),
                ..Shape::default()
            };
            for body in [shaped(&family, &slim).unwrap(), family] {
                let spots = trame_spots(&body, PartKind::Eye);
                let mesh = build(&body, Quality::Preview).unwrap();
                let shown = skin_spots(&mesh, &spots);
                let offered = spots.iter().zip(shown).filter_map(|(s, k)| Some((s, k?)));
                for (k, (spot, skin)) in offered.step_by(7).enumerate() {
                    let part = Part {
                        kind: PartKind::Eye,
                        place: spot.place,
                        size: [12, 40, 90][k % 3],
                        mirrored: !spot.median,
                    };
                    let landing = landed(&mesh, &[spot.place]).pop().unwrap();
                    let radius = f32::from(part.size) * 0.0005;
                    let (hit, normal) =
                        eye_skin(&mesh, &seat(&mesh, &part).unwrap(), &landing, radius);
                    let slip = hit.distance(skin.position);
                    let lean = normal.angle_between(skin.normal).to_degrees();
                    assert!(slip < 0.005 && lean < 10.0, "{part:?}: {slip} m, {lean}");
                }
            }
        }
    }
}
