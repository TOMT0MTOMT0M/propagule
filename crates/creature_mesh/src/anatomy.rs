//! De la pose de repos aux formes : ce module donne au squelette ses muscles, ses articulations,
//! son ventre, sa crête, sa tête et ses doigts.
//!
//! Rien n'est tiré au hasard : tout découle des proportions et de la place des segments dans la
//! recette, par des fonctions continues autant que possible. Allonger une patte dans l'éditeur
//! change donc le corps progressivement. Le format 1 de la recette n'a pas de gène de muscle ou
//! de crête ; s'il en gagne, c'est [`Build`] qu'il faudra remplir avec.

use crate::field::{smoothstep, Blend, Muscle, Section, Shape};
use crate::masses::{Limb, Zones};
use crate::skeleton::{Bone, Skeleton};
use creature_core::{SegmentKind, Side};
use fast_surface_nets::glam::{Quat, Vec3};

/// Une forme et son éventuelle jumelle de l'autre côté du plan de symétrie.
pub type Piece = (Shape, Option<Shape>);

/// Carrure générale, déduite des proportions.
#[derive(Clone, Copy, Debug)]
pub struct Build {
    /// 0 à 1, hauteur sur pattes : taille creusée, muscles marqués, crête haute.
    pub lean: f32,
    /// 0 à 1, corps posé au sol faute de pattes : aplati, queue en rame.
    pub crawling: f32,
    /// Rayon le plus fort de l'axe, en mètres.
    pub girth: f32,
    /// 0 à 1, d'une vingtaine de kilos à plus d'une tonne : bas de pattes en colonnes, tronc large.
    pub heavy: f32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Role {
    /// Tronc et cou, de la racine à la tête.
    Spine,
    Head,
    Tail,
    /// Bassin ou omoplate : segment soudé qui écarte la patte de la colonne.
    Girdle,
    /// Premier segment d'un membre charnu, puis les suivants.
    UpperLimb,
    LowerLimb,
    /// Métapode : os et tendons, presque pas de chair.
    Shank,
    Foot,
    Hand,
    /// Membre filiforme : antenne, barbillon.
    Feeler,
}

/// Cassure du poignet au bout d'un bras, en radians.
const WRIST_BEND: f32 = 0.7;

struct Anatomy<'a> {
    bones: &'a [Bone],
    children: Vec<Vec<usize>>,
    roles: Vec<Role>,
    /// Position le long de l'axe principal, de 0 (racine) à 1 (tête), aux deux bouts de l'os.
    progress: Vec<(f32, f32)>,
    /// Bassin, flanc, coffre et encolure, le long du même axe.
    zones: Zones,
    /// Membres d'appui montés sur un bassin ou une omoplate, par os de la cuisse ou du bras.
    limbs: Vec<Option<Limb>>,
    build: Build,
}

/// Formes de tous les os, puis détails. Les détails plus fins que `finest` sont omis : la grille
/// ne saurait pas les rendre.
pub fn pieces(skeleton: &Skeleton, finest: f32) -> Vec<Piece> {
    let bones = &skeleton.bones;
    let mut anatomy = Anatomy::of(bones);
    anatomy.find_limbs();
    let shapes: Vec<Shape> = (0..bones.len()).map(|i| anatomy.bone_shape(i)).collect();
    // La copie reflétée d'un os le suit immédiatement dans le squelette.
    let twin = |i: usize| {
        bones
            .get(i + 1)
            .filter(|b| b.side == Side::Mirror)
            .map(|_| i + 1)
    };
    let originals = || (0..bones.len()).filter(|i| bones[*i].side == Side::Original);

    let mut pieces: Vec<Piece> = originals()
        .map(|i| (shapes[i], twin(i).map(|t| shapes[t])))
        .collect();
    pieces.extend(
        originals()
            .filter_map(|i| anatomy.filler(i))
            .map(|s| (s, None)),
    );
    // Les masses à cheval sur le tronc, avant les détails : elles se fondent dans la chair des os.
    for i in originals() {
        let Some(limb) = &anatomy.limbs[i] else {
            continue;
        };
        let other = twin(i).and_then(|t| anatomy.limbs[t].as_ref());
        let others = other.map(|limb| limb.masses(&anatomy.build));
        for (k, shape) in limb.masses(&anatomy.build).into_iter().enumerate() {
            pieces.push((shape, others.as_ref().map(|o| o[k])));
        }
    }
    pieces.retain(|(shape, _)| shape.radius_a.max(shape.radius_b) > 0.0);
    let mut details: Vec<Piece> = Vec::new();
    for i in originals() {
        let own = anatomy.limb_details(i, &shapes[i]);
        match twin(i) {
            Some(t) => {
                let other = anatomy.limb_details(t, &shapes[t]);
                details.extend(own.into_iter().zip(other).map(|(a, b)| (a, Some(b))));
            }
            None => details.extend(own.into_iter().map(|a| (a, None))),
        }
        if anatomy.roles[i] == Role::Head {
            details.extend(anatomy.head_details(&shapes[i]));
        }
    }
    details.retain(|(shape, _)| shape.radius_a.max(shape.radius_b) >= finest);
    pieces.extend(details);
    pieces
}

fn axis_of(bone: &Bone) -> Vec3 {
    (bone.tail - bone.head).try_normalize().unwrap_or(Vec3::Z)
}

fn mix(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t.clamp(0.0, 1.0)
}

/// Pente du rayon trop forte pour porter des détails : l'os est une boule.
fn is_ball(shape: &Shape) -> bool {
    (shape.radius_b - shape.radius_a).abs() > 0.8 * shape.length
        || shape.length < 0.5 * shape.radius_a
}

/// Une tête aussi courte que large : un dôme, sans museau, mâchoire ni narines.
fn is_stubby(head: &Shape) -> bool {
    head.length < 1.5 * head.radius_a.max(head.radius_b)
}

impl<'a> Anatomy<'a> {
    fn of(bones: &'a [Bone]) -> Self {
        let mut children = vec![Vec::new(); bones.len()];
        for (i, bone) in bones.iter().enumerate() {
            if let Some(p) = bone.parent {
                children[p].push(i);
            }
        }
        let is_axis = |i: usize| bones[i].kind == SegmentKind::Axis;
        let axes = || (0..bones.len()).filter(|i| is_axis(*i));

        // La tête est le bout d'axe le plus en avant, à défaut le plus haut.
        let rank = |i: &usize| bones[*i].tail.z + 0.5 * bones[*i].tail.y;
        let head = axes()
            .filter(|i| bones[*i].parent.is_some() && !children[*i].iter().any(|c| is_axis(*c)))
            .max_by(|a, b| rank(a).total_cmp(&rank(b)));
        let mut main = Vec::new();
        let mut at = head.or(Some(0));
        while let Some(i) = at {
            main.push(i);
            at = bones[i].parent;
        }
        main.reverse();
        let total: f32 = main.iter().map(|i| bones[*i].length()).sum();
        let mut progress = vec![(0.0, 0.0); bones.len()];
        let mut done = 0.0;
        for i in &main {
            let next = done + bones[*i].length();
            progress[*i] = (done / total, next / total);
            done = next;
        }

        // Garde au sol : de combien les membres descendent sous le corps.
        let bottom = |i: usize| {
            let b = &bones[i];
            (b.head.y - b.radius_head).min(b.tail.y - b.radius_tail)
        };
        let ground = (0..bones.len()).map(bottom).fold(f32::MAX, f32::min);
        let belly = main.iter().map(|i| bottom(*i)).fold(f32::MAX, f32::min);
        let girth = axes()
            .map(|i| bones[i].radius_head.max(bones[i].radius_tail))
            .fold(0.0, f32::max);
        let clearance = (belly - ground) / girth;
        // Le poids, d'après les capsules de la recette, à la densité de l'eau.
        let capsule = |b: &Bone| {
            let (a, c) = (b.radius_head, b.radius_tail);
            std::f32::consts::PI / 3.0 * b.length() * (a * a + a * c + c * c)
        };
        let kilos = 1_000.0 * bones.iter().map(capsule).sum::<f32>();
        let build = Build {
            heavy: smoothstep((kilos.max(0.01).log10() - 1.3) / 1.8),
            lean: smoothstep((clearance - 0.4) / 2.4),
            crawling: 1.0 - smoothstep(clearance / 0.8),
            girth,
        };

        let role = |i: usize| {
            let bone = &bones[i];
            if is_axis(i) {
                return if Some(i) == head {
                    Role::Head
                } else if main.contains(&i) {
                    Role::Spine
                } else {
                    Role::Tail
                };
            }
            let on_limb = bone.parent.is_some_and(|p| !is_axis(p));
            let thickness = bone.radius_head.max(bone.radius_tail);
            if thickness < 0.14 * girth && thickness < 0.15 * bone.length() {
                return Role::Feeler;
            }
            if !on_limb {
                return if bone.fused {
                    Role::Girdle
                } else {
                    Role::UpperLimb
                };
            }
            let upper = |p: usize| bones[p].parent.is_some_and(is_axis) && !bones[p].fused;
            let on_girdle = |p: usize| bones[p].parent.is_some_and(is_axis) && bones[p].fused;
            if bone.parent.is_some_and(on_girdle) {
                return Role::UpperLimb;
            }
            if !children[i].is_empty() {
                let lower = |p: usize| bones[p].parent.is_some_and(on_girdle) || upper(p);
                return if bone.parent.is_some_and(lower) {
                    Role::LowerLimb
                } else {
                    Role::Shank
                };
            }
            let low = bone.tail.y - bone.radius_tail < ground + 0.25 * girth;
            match (low, axis_of(bone).y.abs() < 0.6) {
                (true, true) => Role::Foot,
                (true, false) => Role::LowerLimb,
                (false, _) => Role::Hand,
            }
        };
        let roles = (0..bones.len()).map(role).collect();
        Self {
            bones,
            children,
            roles,
            progress,
            zones: Zones::default(),
            limbs: vec![None; bones.len()],
            build,
        }
    }

    /// Les membres qui portent le corps, et les zones du tronc que leurs attaches délimitent.
    fn find_limbs(&mut self) {
        let bones = self.bones;
        let ground = bones
            .iter()
            .map(|b| b.tail.y - b.radius_tail)
            .fold(f32::MAX, f32::min);
        // Bassin ou omoplate, cuisse, jambe, puis la suite, jusqu'à un pied qui touche le sol.
        let chains: Vec<Vec<usize>> = (0..bones.len())
            .filter(|i| self.roles[*i] == Role::Girdle)
            .map(|i| {
                std::iter::successors(Some(i), |i| self.children[*i].first().copied()).collect()
            })
            .filter(|chain: &Vec<usize>| {
                let tip = &bones[chain[chain.len() - 1]];
                let low = tip.tail.y - tip.radius_tail < ground + 0.25 * self.build.girth;
                chain.len() >= 4 && low
            })
            .collect();
        let on_axis = |chain: &Vec<usize>| {
            let trunk = bones[chain[0]].parent?;
            let bone = &bones[trunk];
            let t = (bones[chain[0]].head - bone.head).dot(axis_of(bone)) / bone.length();
            let (from, to) = self.progress[trunk];
            Some(mix(from, to, t))
        };
        self.zones = Zones::between(chains.iter().filter_map(on_axis));
        let main: Vec<usize> = (0..bones.len())
            .filter(|i| self.roles[*i] == Role::Spine)
            .collect();
        let barrel = main.iter().map(|i| {
            let (from, to) = self.progress[*i];
            let ends = [
                self.trunk_section(*i, from, 0),
                self.trunk_section(*i, to, 1),
            ];
            (&bones[*i], ends)
        });
        let barrel: Vec<_> = barrel.collect();
        for chain in &chains {
            self.limbs[chain[1]] = Some(Limb::of(bones, chain, &barrel));
        }
    }

    /// Le membre dont cet os est le bassin ou l'omoplate, la cuisse, la jambe ou le canon.
    fn limb_of(&self, i: usize) -> Option<&Limb> {
        self.limbs
            .iter()
            .flatten()
            .find(|limb| limb.chain.contains(&i))
    }

    /// L'enfant qui prolonge cet os bout à bout, s'il y en a un.
    fn continuation(&self, i: usize) -> Option<usize> {
        let bone = &self.bones[i];
        let cos = |c: &usize| axis_of(&self.bones[*c]).dot(axis_of(bone));
        self.children[i]
            .iter()
            .copied()
            .filter(|c| {
                let child = &self.bones[*c];
                child.kind == bone.kind
                    && child.head.distance(bone.tail) < 0.02 * bone.length()
                    && cos(c) > 0.3
            })
            .max_by(|a, b| cos(a).total_cmp(&cos(b)))
    }

    /// La queue qui part de l'arrière de la racine.
    fn rear(&self, i: usize) -> Option<usize> {
        let bone = &self.bones[i];
        if bone.parent.is_some() {
            return None;
        }
        self.children[i].iter().copied().find(|c| {
            let child = &self.bones[*c];
            child.kind == SegmentKind::Axis
                && child.head.distance(bone.head) < 0.1 * bone.length()
                && axis_of(child).dot(axis_of(bone)) < -0.3
        })
    }

    /// Tangente et pente du rayon à chaque bout, partagées avec l'os voisin : l'axe et la
    /// silhouette passent les articulations sans angle. Rend l'angle (tangente) qui reste au départ
    /// de l'os quand il est trop trapu pour se courber autant.
    fn curve(&self, i: usize, shape: &mut Shape) -> f32 {
        let bone = &self.bones[i];
        let axis = shape.axis;
        // (tangente, pente) partagées ; `sign` vaut -1 si le voisin pointe en sens inverse.
        let share =
            |other: &Bone, r_self: f32, r_other: f32, far_self: f32, far_other: f32, sign: f32| {
                let tangent = (axis + axis_of(other) * sign)
                    .try_normalize()
                    .unwrap_or(axis);
                let matched = (r_self - r_other).abs() < 0.25 * r_self.max(r_other);
                let slope =
                    matched.then(|| (far_other - far_self) / (bone.length() + other.length()));
                (tangent, slope)
            };
        let start = match bone.parent {
            Some(p) if self.continuation(p) == Some(i) => {
                let o = &self.bones[p];
                let (t, s) = share(
                    o,
                    bone.radius_head,
                    o.radius_tail,
                    bone.radius_tail,
                    o.radius_head,
                    1.0,
                );
                Some((t, s.map(|s| -s)))
            }
            Some(p) if self.rear(p) == Some(i) => {
                let o = &self.bones[p];
                let (t, s) = share(
                    o,
                    bone.radius_head,
                    o.radius_head,
                    bone.radius_tail,
                    o.radius_tail,
                    -1.0,
                );
                Some((t, s.map(|s| -s)))
            }
            None => self.rear(i).map(|c| {
                let o = &self.bones[c];
                let (t, s) = share(
                    o,
                    bone.radius_head,
                    o.radius_head,
                    bone.radius_tail,
                    o.radius_tail,
                    -1.0,
                );
                (t, s.map(|s| -s))
            }),
            _ => None,
        };
        let end = self.continuation(i).map(|c| {
            let o = &self.bones[c];
            share(
                o,
                bone.radius_tail,
                o.radius_head,
                bone.radius_head,
                o.radius_tail,
                1.0,
            )
        });
        // Un genou garde un angle ; une colonne, non.
        let softness = if bone.kind == SegmentKind::Axis {
            1.0
        } else if self.roles[i] == Role::Shank || self.roles[i] == Role::LowerLimb {
            // Le jarret et le poignet gardent un angle plus net que le genou.
            0.3
        } else {
            0.45
        };
        let thick = shape.radius_a.max(shape.radius_b);
        // Au-delà de cette courbure, l'intérieur du virage se replie sur lui-même.
        let supple = shape.length * shape.length / (6.0 * thick);
        let limit = (0.6 * shape.radius_a.min(shape.radius_b)).min(supple);
        let mut stiff = 0.0;
        let straight = shape.radius_b - shape.radius_a;
        for (k, joint) in [start, end].into_iter().enumerate() {
            let Some((tangent, slope)) = joint else {
                continue;
            };
            let forward = tangent.dot(axis).max(0.5);
            shape.bend[k] = (tangent / forward - axis) * (shape.length * softness);
            shape.bend[k] -= axis * shape.bend[k].dot(axis);
            let wanted = shape.bend[k].length();
            shape.bend[k] = shape.bend[k].clamp_length_max(supple);
            if k == 0 {
                stiff = (wanted - supple).max(0.0) / shape.length;
            }
            if let Some(slope) = slope {
                shape.swell[k] = (slope * shape.length - straight).clamp(-limit, limit);
            }
        }
        stiff
    }

    fn bone_shape(&self, i: usize) -> Shape {
        let bone = &self.bones[i];
        let axis = axis_of(bone);
        let up = match (bone.kind, self.roles[i]) {
            (SegmentKind::Axis, _) => Vec3::Y - Vec3::Z * (axis.y * 0.5),
            (_, Role::Foot) => Vec3::Y,
            // Le devant d'un membre vertical, le dessus d'un membre couché.
            _ => Vec3::Z.lerp(Vec3::Y, smoothstep((axis.z.abs() - 0.5) / 0.4)),
        };
        let radii = (bone.radius_head, bone.radius_tail);
        let mut shape = Shape::cone(i, bone.head, bone.tail, radii, up, 0.01);
        let stiff = self.curve(i, &mut shape);
        shape.blend = self.blend(i, stiff);
        match self.roles[i] {
            Role::Spine | Role::Tail | Role::Head => self.dress_axis(i, &mut shape),
            role => {
                self.dress_limb(role, &mut shape);
                if let Some(limb) = self.limb_of(i) {
                    limb.dress(i, &mut shape, &self.build);
                }
            }
        }
        shape
    }

    fn blend(&self, i: usize, stiff: f32) -> Blend {
        let bone = &self.bones[i];
        let Some(p) = bone.parent else {
            return Blend::constant(0.1 * bone.radius_head);
        };
        let parent = &self.bones[p];
        let thin = bone.radius_head.min(bone.radius_tail);
        let tip = 0.3 * thin;
        if self.continuation(p) == Some(i) || self.rear(p) == Some(i) {
            // Dans le prolongement, les surfaces se raccordent déjà : un raccord large gonflerait
            // l'articulation. Une différence de rayon demande quand même un fondu.
            let near = if self.rear(p) == Some(i) {
                parent.radius_head
            } else {
                parent.radius_tail
            };
            let small = bone.radius_head.min(near);
            let step = (bone.radius_head - near).abs() / small;
            let base = small * (0.02 + 0.9 * step + 1.2 * stiff).min(0.9);
            return Blend {
                base,
                tip,
                from: small,
                to: 2.5 * small,
            };
        }
        // En travers : large jusqu'à la sortie du parent, puis de plus en plus discret.
        let t = ((bone.head - parent.head).dot(axis_of(parent)) / parent.length()).clamp(0.0, 1.0);
        let around = mix(parent.radius_head, parent.radius_tail, t);
        let cos = axis_of(bone).dot(axis_of(parent));
        let buried = around * (1.0 - cos * cos).max(0.0).sqrt();
        let small = bone.radius_head.min(around);
        // La cuisse sort du corps à travers le bassin : même fondu large que sur le tronc.
        let from_body = bone.kind != parent.kind || parent.fused;
        let base = small * if from_body { 1.0 } else { 0.55 };
        if bone.kind == parent.kind && parent.fused {
            // Cuisse ou bras : la peau du flanc descend jusqu'au genou, sans arête où il en sort.
            return Blend {
                base: base.max(tip),
                tip: 0.8 * thin,
                from: buried,
                to: bone.length().max(1.5 * buried),
            };
        }
        Blend {
            base: base.max(tip),
            tip,
            from: buried,
            to: buried + 2.5 * small,
        }
    }

    /// Tronc, cou, queue et tête.
    fn dress_axis(&self, i: usize, shape: &mut Shape) {
        let Build {
            crawling, girth, ..
        } = self.build;
        let bone = &self.bones[i];
        let (from, to) = self.progress[i];
        match self.roles[i] {
            Role::Tail => {
                let tail = |radius: f32| {
                    let far = 1.0 - smoothstep((radius / girth - 0.1) / 0.6);
                    Section {
                        width: mix(0.95, 0.72, far),
                        height: mix(1.0, 1.05 + 0.4 * crawling, far),
                        ridge: 0.1 + 0.12 * far,
                        belly: 0.0,
                    }
                };
                shape.sections = [tail(bone.radius_head), tail(bone.radius_tail)];
            }
            Role::Head => {
                shape.sections = [
                    Section {
                        width: 0.98,
                        height: 0.95,
                        ridge: 0.04,
                        belly: 0.0,
                    },
                    Section {
                        width: 0.88,
                        height: 0.7,
                        ridge: 0.05,
                        belly: 0.0,
                    },
                ];
                if is_stubby(shape) {
                    return;
                }
                // Le museau se creuse derrière le nez.
                shape.muscles[0] = Muscle {
                    at: 0.62,
                    reach: 0.38,
                    around: -0.03,
                    front: -0.07,
                    back: 0.0,
                };
            }
            _ => {
                shape.sections = [self.trunk_section(i, from, 0), self.trunk_section(i, to, 1)];
            }
        }
    }

    /// Entre deux vertèbres renflées, la peau ne suit pas l'étranglement jusqu'au fond : ce fourreau
    /// en garde les trois quarts.
    fn filler(&self, i: usize) -> Option<Shape> {
        let next = self.continuation(i)?;
        if self.roles[i] != Role::Spine || self.roles[next] != Role::Spine {
            return None;
        }
        let (a, b) = (&self.bones[i], &self.bones[next]);
        let radius = 0.75 * a.radius_head.min(b.radius_tail);
        if radius <= a.radius_tail.min(b.radius_head) {
            return None;
        }
        let (from, to) = (a.head.lerp(a.tail, 0.3), b.head.lerp(b.tail, 0.7));
        let up = Vec3::Y - Vec3::Z * (axis_of(a).y * 0.5);
        let mut shape = Shape::cone(i, from, to, (radius, radius), up, 0.6 * radius);
        let section = self.zones.section(&self.build, radius, self.progress[i].1);
        shape.sections = [section; 2];
        Some(shape)
    }

    /// Section du tronc ou du cou à un bout de l'os `i`, à la place `at` de l'axe.
    fn trunk_section(&self, i: usize, at: f32, end: usize) -> Section {
        let bone = &self.bones[i];
        let radius = [bone.radius_head, bone.radius_tail][end];
        self.zones.section(&self.build, radius, at)
    }

    fn dress_limb(&self, role: Role, shape: &mut Shape) {
        // Les muscles saillent davantage sur un animal haut sur pattes.
        let tone = mix(0.75, 1.15, self.build.lean);
        let muscle = |at, reach, around: f32, front: f32, back: f32| Muscle {
            at,
            reach,
            around: around * tone,
            front: front * tone,
            back: back * tone,
        };
        let round = Section::ROUND;
        match role {
            Role::Shank => {}
            Role::Girdle => {
                // Un lobe court et couché n'est pas une boule posée sur le flanc : il s'étale et
                // s'y fond.
                let stubby = 1.0 - smoothstep(shape.length / shape.radius_a - 1.8);
                let lobe = stubby * smoothstep((shape.axis.x.abs() - 0.6) / 0.3);
                let wide = Section {
                    width: 0.85,
                    height: 1.45,
                    ..round
                };
                shape.sections = [round.mix(&wide, lobe); 2];
                shape.blend.base *= 1.0 + 0.6 * lobe;
                shape.blend.tip = mix(shape.blend.tip, shape.blend.base, lobe);
            }
            Role::UpperLimb => {
                shape.sections = [
                    Section {
                        width: 0.85,
                        height: 1.4,
                        ..round
                    },
                    round,
                ];
                shape.muscles = [
                    muscle(0.42, 0.4, 0.14, 0.16, 0.2),
                    muscle(0.8, 0.2, -0.05, 0.0, -0.05),
                    // Rotule : à peine un relief, sinon le genou fait une boule.
                    muscle(1.0, 0.2, 0.0, 0.04, 0.0),
                ];
            }
            Role::LowerLimb => {
                shape.sections = [
                    round,
                    Section {
                        width: 0.9,
                        height: 1.1,
                        ..round
                    },
                ];
                shape.muscles = [
                    muscle(0.27, 0.27, 0.06, 0.0, 0.42),
                    muscle(0.72, 0.3, -0.16, 0.0, 0.0),
                    muscle(0.0, 0.16, 0.0, 0.04, 0.0),
                ];
            }
            Role::Foot => {
                let flat = Section {
                    width: 1.25,
                    height: 0.72,
                    ..round
                };
                shape.sections = [round, flat];
                // Aplatir ne doit pas décoller le pied du sol.
                shape.bend[1] = Vec3::ZERO;
                let sink = 0.28 * shape.radius_b;
                *shape = Shape {
                    sections: shape.sections,
                    blend: shape.blend,
                    ..Shape::cone(
                        shape.bone,
                        shape.start,
                        shape.end() - Vec3::Y * sink,
                        (shape.radius_a, shape.radius_b),
                        shape.up,
                        0.0,
                    )
                };
            }
            Role::Hand => {
                shape.sections = [
                    Section {
                        width: 0.95,
                        height: 1.05,
                        ..round
                    },
                    Section {
                        width: 1.2,
                        height: 0.8,
                        ..round
                    },
                ];
                shape.muscles = [
                    muscle(0.28, 0.28, 0.12, 0.14, 0.14),
                    muscle(0.75, 0.2, -0.12, 0.0, 0.0),
                    Muscle::default(),
                ];
            }
            _ => {
                // Une massue discrète au bout d'une antenne.
                if shape.radius_b < shape.radius_a {
                    shape.muscles[0] = muscle(0.95, 0.12, 0.35, 0.0, 0.0);
                }
            }
        }
    }

    /// Doigts, griffes et talon d'un membre. Même ordre et miroir exact pour la copie reflétée.
    fn limb_details(&self, i: usize, shape: &Shape) -> Vec<Shape> {
        let role = self.roles[i];
        if !matches!(role, Role::Foot | Role::Hand) || is_ball(shape) {
            return Vec::new();
        }
        let bone = &self.bones[i];
        let outward = match bone.side {
            Side::Original => 1.0,
            Side::Mirror => -1.0,
        };
        let r = shape.radius_b;
        let lateral = shape.up.cross(shape.axis) * outward;
        let foot = role == Role::Foot;
        let (spread, reach, thickness) = if foot {
            (0.42, 1.7, 0.5)
        } else {
            (0.5, 2.4, 0.4)
        };
        // Au bout d'un bras à épaule, la main casse vers le bas.
        let up = |p: usize| self.bones[p].parent;
        let shoulder = bone.parent.and_then(up);
        let arm = !foot && shoulder.is_some_and(|p| self.roles[p] == Role::Girdle);
        let bent = if arm { WRIST_BEND } else { 0.0 };
        // Un gros corps porte sur des doigts courts, aux ongles plats.
        let heavy = if foot { self.build.heavy } else { 0.0 };
        let (reach, nail) = (reach * mix(1.0, 0.5, heavy), mix(1.7, 0.8, heavy));
        let mut details = Vec::new();
        for finger in [-1.0f32, 0.0, 1.0] {
            // Une rotation autour du « haut » s'inverse par symétrie.
            let turn = Quat::from_axis_angle(shape.up, finger * spread * outward);
            let direction = turn * (shape.axis * bent.cos() - shape.up * bent.sin());
            let thick = r * thickness;
            let sole = if foot { 0.72 * r - thick } else { 0.0 };
            let root = shape.end() + lateral * (finger * 0.6 * r) - shape.up * sole;
            let length = r * reach * if finger == 0.0 { 1.12 } else { 0.95 };
            let tip = root + direction * length;
            let mut toe = Shape::cone(i, root, tip, (thick, thick * 0.72), shape.up, 0.4 * thick);
            // Phalange : creux au milieu, coussinet au bout.
            toe.muscles[0] = Muscle {
                at: 0.45,
                reach: 0.3,
                around: -0.12,
                front: 0.0,
                back: 0.0,
            };
            toe.bend = [shape.up * (0.5 * length), -shape.up * (0.5 * length)];
            details.push(toe);
            let claw_tip = tip + direction * (nail * thick) - shape.up * (0.5 * thick);
            let claw_root = tip + shape.up * (0.15 * thick);
            details.push(Shape::cone(
                i,
                claw_root,
                claw_tip,
                (0.5 * thick, 0.1 * thick),
                shape.up,
                0.12 * thick,
            ));
        }
        if foot {
            // Sous une colonne, le talon est un coussin qui ne dépasse pas.
            let heel = shape.start - shape.axis * (mix(0.55, 0.2, heavy) * shape.radius_a);
            let size = 0.75 * shape.radius_a;
            let low = heel - Vec3::Y * (0.2 * shape.radius_a);
            details.push(Shape::cone(
                i,
                heel,
                low,
                (size * 0.9, size),
                shape.axis,
                0.5 * size,
            ));
        }
        details
    }

    /// Mâchoire, arcades et narines.
    fn head_details(&self, head: &Shape) -> Vec<Piece> {
        if is_ball(head) || is_stubby(head) {
            return Vec::new();
        }
        let up = head.up;
        let side = up.cross(head.axis);
        let bone = head.bone;
        let mut pieces = Vec::new();
        let at = |t: f32| head.spine(t);

        let (hinge, r0) = at(0.12);
        let (chin, r1) = at(0.93);
        let mut jaw = Shape::cone(
            bone,
            hinge - up * (0.42 * r0),
            chin - up * (0.62 * r1),
            (0.62 * r0, 0.5 * r1),
            up,
            0.12 * r1,
        );
        jaw.sections = [
            Section {
                width: 1.25,
                height: 0.9,
                ..Section::ROUND
            },
            Section {
                width: 1.45,
                height: 0.72,
                ..Section::ROUND
            },
        ];
        pieces.push((jaw, None));

        let mut pair = |t: f32, out: f32, lift: f32, size: f32, run: f32, k: f32| {
            let (centre, r) = at(t);
            let build = |sign: f32| {
                let a = centre + side * (sign * out * r) + up * (lift * r);
                let b = a + head.axis * (run * r) - side * (sign * 0.25 * run * r);
                Shape::cone(bone, a, b, (size * r, size * 0.8 * r), up, k * r)
            };
            pieces.push((build(1.0), Some(build(-1.0))));
        };
        // Arcades sourcilières, pommettes, narines.
        pair(0.3, 0.6, 0.56, 0.24, 0.5, 0.3);
        pair(0.22, 0.72, -0.12, 0.3, 0.55, 0.4);
        pair(1.0, 0.42, 0.36, 0.2, 0.35, 0.22);
        pieces
    }
}
