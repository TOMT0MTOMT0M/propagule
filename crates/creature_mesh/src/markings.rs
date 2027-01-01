//! Le motif d'une robe, posé sur le corps : rayures en travers du tronc, anneaux aux pattes et à la
//! queue, taches qui rapetissent vers les bouts, selle, masque, chaussettes. Il suit le squelette, au
//! lieu de semer partout la même pastille.
//!
//! Rend par sommet la valeur que lisent les shaders de peau, de poil et de paupière : 0 le fond, 1 la
//! marque, le bord à 0,5. [`crate::robe`] choisit le motif et ses teintes ; ici, seulement la place.
//!
//! Réel (`docs/references/robes-et-raccords.md`) : un tacheté peut avoir la queue annelée, un rayé n'a
//! jamais la queue tachetée ; gorge, ventre et dedans des pattes sans marque ; taches plus petites en
//! descendant.

use crate::field::smoothstep;
use crate::looks::Far;
use crate::mesher::{CreatureMesh, Stop};
use crate::skeleton::Bone;
use creature_core::SegmentKind;
use fast_surface_nets::glam::Vec3;
use std::f32::consts::TAU;

/// Ce qui couvre le tronc.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
#[repr(u8)]
pub enum Plan {
    /// La réaction-diffusion de [`crate::coat`], telle quelle : seulement un motif choisi dans l'éditeur.
    #[default]
    Raw = 0,
    /// Uni : la contre-ombre suffit, c'est le cas courant.
    Plain = 1,
    /// Rayures sombres en travers, effilées vers le ventre.
    Stripes = 2,
    /// Quelques traits clairs en travers des flancs, comme le koudou.
    Lines = 3,
    /// Taches pleines, allongées dans le sens du corps.
    Spots = 4,
    /// Mouchetures claires, comme l'axis.
    Flecks = 5,
    /// Rosaces ouvertes, pleines sur les pattes et la tête.
    Rosettes = 6,
    /// Un manteau sombre sur le dos.
    Saddle = 7,
    /// De grandes taches jointives, comme la girafe.
    Patches = 8,
    /// Une bande sombre le long du flanc, entre le dos fauve et le ventre clair, comme la gazelle.
    Side = 9,
    /// Une large ceinture autour du tronc, comme le tapir de Malaisie.
    Belt = 10,
    /// Un manteau clair de la nuque à la queue sur un corps sombre, comme la mouffette et le ratel.
    Cape = 11,
    /// Un filet clair entre de grandes plaques sombres, comme le python réticulé.
    Net = 12,
}

impl Plan {
    const ALL: [Self; 13] = [
        Self::Raw,
        Self::Plain,
        Self::Stripes,
        Self::Lines,
        Self::Spots,
        Self::Flecks,
        Self::Rosettes,
        Self::Saddle,
        Self::Patches,
        Self::Side,
        Self::Belt,
        Self::Cape,
        Self::Net,
    ];

    /// Un motif plus clair que le fond.
    pub fn is_pale(self) -> bool {
        matches!(self, Self::Lines | Self::Flecks | Self::Belt | Self::Cape)
    }

    /// D'une seule masse : il se lit de loin, et supporte la marque la plus franche.
    pub fn is_bold(self) -> bool {
        matches!(self, Self::Side | Self::Belt | Self::Cape | Self::Saddle)
    }

    /// Ce qu'on en lit à cinquante mètres.
    pub fn far(self) -> Far {
        match self {
            Self::Raw | Self::Plain => Far::Plain,
            Self::Stripes | Self::Lines | Self::Side | Self::Belt => Far::Banded,
            Self::Spots | Self::Flecks | Self::Rosettes | Self::Patches | Self::Net => Far::Dotted,
            Self::Saddle | Self::Cape => Far::Mantled,
        }
    }

    /// Fait de taches qu'on sème ([`sow`]).
    pub(crate) fn is_dotted(self) -> bool {
        matches!(
            self,
            Self::Spots | Self::Flecks | Self::Rosettes | Self::Patches | Self::Net
        )
    }
}

/// Le motif d'un corps entier.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
pub struct Marks {
    pub plan: Plan,
    /// D'un élément au suivant, en millièmes de la longueur du tronc.
    pub scale_pm: u32,
    /// Queue annelée, et pattes de même chez un rayé.
    pub rings: bool,
    /// Bas des pattes et bout de la queue marqués.
    pub socks: bool,
    /// Devant de la face marqué.
    pub face: bool,
    /// Raie du dos.
    pub line: bool,
    /// Un bandeau en travers des yeux, comme le raton laveur.
    pub mask: bool,
    /// Le croupion et l'arrière des cuisses marqués, comme le chevreuil et l'antilope d'Amérique.
    pub rump: bool,
}

/// Échelle d'un motif sans la sienne.
const PLAIN_SCALE: u32 = 110;

impl Marks {
    /// En un entier : le motif, ce qui l'accompagne, puis l'échelle.
    pub fn code(self) -> u32 {
        let flags = [self.rings, self.socks, self.face, self.line];
        let flags = (0..4).fold(0, |sum, k| sum | u32::from(flags[k]) << k);
        let signs = u32::from(self.mask) << 24 | u32::from(self.rump) << 25;
        self.plan as u32 | flags << 4 | self.scale_pm.min(0xFFFF) << 8 | signs
    }

    /// Un code inconnu rend le motif d'origine.
    pub fn from_code(code: u32) -> Self {
        let bit = |k: u32| code >> k & 1 == 1;
        let flag = |k: u32| bit(4 + k);
        Self {
            plan: (Plan::ALL.get((code & 15) as usize).copied()).unwrap_or_default(),
            scale_pm: code >> 8 & 0xFFFF,
            rings: flag(0),
            socks: flag(1),
            face: flag(2),
            line: flag(3),
            mask: bit(24),
            rump: bit(25),
        }
    }
}

/// Hasard d'un point entier : même graine, même valeur, sans état.
fn chance(seed: u64, [x, y, z]: [i32; 3]) -> f32 {
    let mut h = seed ^ 0x9E37_79B9_7F4A_7C15;
    for v in [x, y, z] {
        h = (h ^ u64::from(v as u32)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        h ^= h >> 29;
    }
    h = h.wrapping_mul(0x94D0_49BB_1331_11EB);
    ((h ^ (h >> 31)) >> 40) as f32 / (1u32 << 24) as f32
}

/// Bruit doux, de −1 à 1, dont une bosse mesure environ une unité.
fn noise(seed: u64, p: Vec3) -> f32 {
    let base = p.floor();
    let at = (p - base).to_array().map(smoothstep);
    let cell = base.to_array().map(|v| v as i32);
    let mut sum = 0.0;
    for corner in 0..8 {
        let own = [corner & 1, corner >> 1 & 1, corner >> 2 & 1];
        let weight: f32 = (0..3)
            .map(|k| if own[k] == 1 { at[k] } else { 1.0 - at[k] })
            .product();
        sum += weight * chance(seed, [0, 1, 2].map(|k| cell[k] + own[k]));
    }
    sum * 2.0 - 1.0
}

/// La partie du corps que porte un os.
#[derive(Clone, Copy, PartialEq)]
enum Part {
    Trunk,
    Head,
    Tail,
    Limb,
    /// Un os sans suite planté dans le tronc : il ne fait qu'élargir le flanc.
    Side,
}

/// Un os vu par le motif : sa partie, l'abscisse de son début, la longueur de toute la chaîne.
#[derive(Clone, Copy)]
struct Reach {
    part: Part,
    start: f32,
    whole: f32,
}

/// Le long d'un os, 0 au début et 1 au bout ; dépasse un peu, pour passer sans palier d'un os à l'autre.
fn along(bone: &Bone, p: Vec3) -> f32 {
    let axis = bone.tail - bone.head;
    ((p - bone.head).dot(axis) / axis.length_squared().max(1e-9)).clamp(-0.5, 1.5)
}

/// Chaque os, puis la longueur du tronc et son plus gros rayon.
fn reaches(bones: &[Bone], head: usize) -> (Vec<Reach>, f32, f32) {
    let is_axis = |i: usize| bones[i].kind == SegmentKind::Axis;
    let mut spine: Vec<usize> = std::iter::successors(Some(head), |i| bones[*i].parent).collect();
    spine.reverse();
    let girth = (0..bones.len())
        .filter(|i| is_axis(*i))
        .map(|i| bones[i].radius_head.max(bones[i].radius_tail))
        .fold(0.0, f32::max);
    // La plus longue chaîne au bout de chaque os : la patte entière, la queue entière.
    let mut after = vec![0.0_f32; bones.len()];
    for i in (0..bones.len()).rev() {
        if let Some(p) = bones[i].parent {
            after[p] = after[p].max(after[i] + bones[i].length());
        }
    }
    let mut out: Vec<Reach> = Vec::with_capacity(bones.len());
    for (i, bone) in bones.iter().enumerate() {
        let part = match spine.iter().position(|k| *k == i) {
            Some(_) if i == head && spine.len() > 1 => Part::Head,
            Some(_) => Part::Trunk,
            None if is_axis(i) => Part::Tail,
            None => {
                let leaf = !bones.iter().any(|b| b.parent == Some(i));
                let on_trunk = bone.parent.is_some_and(|p| out[p].part == Part::Trunk);
                if leaf && on_trunk {
                    Part::Side
                } else {
                    Part::Limb
                }
            }
        };
        let before = bone.parent.filter(|p| out[*p].part == part);
        let start = before.map_or(0.0, |p| out[p].start + bones[p].length());
        let whole = before.map_or(bone.length() + after[i], |p| out[p].whole);
        out.push(Reach { part, start, whole });
    }
    let thick = |i: &&usize| bones[**i].radius_head.max(bones[**i].radius_tail) >= 0.55 * girth;
    let trunk = (spine.iter().filter(thick).map(|i| bones[*i].length())).sum::<f32>();
    (out, trunk.max(girth * 2.0), girth)
}

/// Où se trouve un sommet : ses parts de tronc, de tête, de queue et de patte, et sa place sur chacune.
#[derive(Clone, Copy, Default)]
struct Spot {
    trunk: f32,
    head: f32,
    tail: f32,
    limb: f32,
    /// Abscisse le long de la colonne, de la queue et de la patte, en mètres.
    on_spine: f32,
    on_tail: f32,
    on_limb: f32,
    /// Part de la queue, de la patte et de la tête déjà parcourue.
    tail_u: f32,
    limb_u: f32,
    head_u: f32,
    /// Sens du corps à cet endroit.
    way: Vec3,
}

/// Abscisse du tronc à la hauteur de ce point, et le sens du tronc.
fn beside(bones: &[Bone], reach: &[Reach], p: Vec3) -> (f32, Vec3) {
    let mut found = (f32::MAX, 0.0, Vec3::Z);
    for (bone, r) in bones.iter().zip(reach) {
        if r.part == Part::Trunk {
            let axis = bone.tail - bone.head;
            let u = along(bone, p).clamp(0.0, 1.0);
            let off = p.distance_squared(bone.head + axis * u);
            if off < found.0 {
                found = (off, r.start + u * bone.length(), axis.normalize_or_zero());
            }
        }
    }
    (found.1, found.2)
}

fn spots(mesh: &CreatureMesh, reach: &[Reach]) -> Vec<Spot> {
    let bones = &mesh.skeleton.bones;
    let one = |(p, w): (&Vec3, &crate::skin::SkinWeights)| {
        let mut s = Spot::default();
        for (b, k) in w.iter().filter(|(_, k)| *k > 0.0) {
            let (bone, r) = (&bones[b], &reach[b]);
            let u = along(bone, *p);
            let at = r.start + u * bone.length();
            s.way += (bone.tail - bone.head).normalize_or_zero() * k;
            match r.part {
                Part::Trunk => (s.trunk, s.on_spine) = (s.trunk + k, s.on_spine + k * at),
                Part::Head => {
                    // Le crâne continue la colonne : son abscisse part du bout du cou.
                    let neck = bone
                        .parent
                        .map_or(0.0, |p| reach[p].start + bones[p].length());
                    s.head += k;
                    s.on_spine += k * (neck + u * bone.length());
                    s.head_u += k * u;
                }
                Part::Tail => {
                    s.tail += k;
                    s.on_tail += k * at;
                    s.tail_u += k * at / r.whole.max(1e-6);
                }
                Part::Side => {
                    let (beside, way) = beside(bones, reach, *p);
                    s.trunk += k;
                    s.on_spine += k * beside;
                    s.way += way * k;
                }
                Part::Limb => {
                    // Le haut d'une patte, et la peau loin de son os, sont du flanc : sur un corps rond,
                    // la cuisse est noyée dedans.
                    let u = u.clamp(0.0, 1.0);
                    let wide = bone.radius_head + (bone.radius_tail - bone.radius_head) * u;
                    let off = p.distance(bone.head + (bone.tail - bone.head) * u);
                    let far = smoothstep((off / wide.max(1e-6) - 1.35) / 0.8);
                    let high = 1.0 - smoothstep((at / r.whole.max(1e-6) - 0.05) / 0.17);
                    let flank = far.max(high);
                    if flank > 0.0 {
                        let (beside, way) = beside(bones, reach, *p);
                        s.trunk += k * flank;
                        s.on_spine += k * flank * beside;
                        s.way += way * k * flank;
                    }
                    let k = k * (1.0 - flank);
                    s.limb += k;
                    s.on_limb += k * at;
                    s.limb_u += k * at / r.whole.max(1e-6);
                }
            }
        }
        let share = |v: f32, of: f32| if of > 0.02 { v / of } else { 0.0 };
        s.on_spine = share(s.on_spine, s.trunk + s.head);
        s.head_u = share(s.head_u, s.head);
        (s.on_tail, s.tail_u) = (share(s.on_tail, s.tail), share(s.tail_u, s.tail));
        (s.on_limb, s.limb_u) = (share(s.on_limb, s.limb), share(s.limb_u, s.limb));
        s.way = s.way.normalize_or(Vec3::Z);
        s
    };
    mesh.positions.iter().zip(&mesh.weights).map(one).collect()
}

/// Une tache : son milieu, l'écart à ses voisines, sa taille, le sens où elle s'allonge.
struct Dot {
    place: Vec3,
    normal: Vec3,
    gap: f32,
    size: f32,
    /// Combien de fois plus longue que large.
    long: f32,
    way: Vec3,
    /// 1 sur la tête et le bas des pattes : une rosace s'y referme.
    small: f32,
}

/// Les taches d'un corps, et le pas de son motif.
pub(crate) struct Sown {
    pitch: f32,
    dots: Vec<Dot>,
}

impl Sown {
    #[cfg(test)]
    pub(crate) fn centres(&self) -> impl Iterator<Item = Vec3> + '_ {
        self.dots.iter().map(|dot| dot.place)
    }
}

/// Une arête de l'ébauche vaut √5 arêtes du corps complet : cinq fois moins de triangles pour la même peau.
const COARSER: f32 = 2.236_068;

fn scale(marks: Marks) -> f32 {
    let scale = if marks.scale_pm == 0 {
        PLAIN_SCALE
    } else {
        marks.scale_pm
    };
    scale as f32 * 0.001
}

/// Un endroit de la peau où une tache peut naître.
struct Site {
    place: Vec3,
    normal: Vec3,
    way: Vec3,
    gap: f32,
    trunk: f32,
    dorsal: f32,
    small: f32,
}

/// Deux endroits au hasard dans chaque triangle : sur les seuls sommets de l'ébauche, les taches seraient moins
/// serrées que sur le corps complet.
fn sites(draft: &CreatureMesh, dorsal: &[f32], pitch: f32, head: usize, seed: u64) -> Vec<Site> {
    let (reach, ..) = reaches(&draft.skeleton.bones, head);
    let spots = spots(draft, &reach);
    // Plus petit vers les bouts : les pattes, la tête, la queue.
    let gap = |s: &Spot| {
        let less = 0.45 * s.limb * (0.35 + 0.65 * s.limb_u) + 0.45 * s.head + 0.35 * s.tail;
        (pitch * (1.0 - less)).max(draft.grid.step / COARSER * 5.0)
    };
    let small = |s: &Spot| (s.limb * smoothstep((s.limb_u - 0.15) / 0.25)).max(s.head);
    let one = |(k, three): (usize, &[u32; 3])| {
        let own = |turn: i32| chance(seed ^ 0xD076, [k as i32, turn, 0]);
        let (mut u, mut v) = (own(0), own(1));
        if u + v > 1.0 {
            (u, v) = (1.0 - u, 1.0 - v);
        }
        let share = [1.0 - u - v, u, v];
        let at = three.map(|i| i as usize);
        let mix = |of: &dyn Fn(usize) -> f32| (0..3).map(|c| of(at[c]) * share[c]).sum::<f32>();
        let blend = |of: &dyn Fn(usize) -> Vec3| (0..3).map(|c| of(at[c]) * share[c]).sum::<Vec3>();
        Site {
            place: blend(&|i| draft.positions[i]),
            normal: blend(&|i| draft.normals[i]).normalize_or(Vec3::Y),
            way: blend(&|i| spots[i].way).normalize_or(Vec3::Z),
            gap: mix(&|i| gap(&spots[i])),
            trunk: mix(&|i| spots[i].trunk),
            dorsal: mix(&|i| dorsal[i]),
            small: mix(&|i| small(&spots[i])),
        }
    };
    let triangles = draft.indices.as_chunks::<3>().0;
    (triangles.iter().chain(triangles).enumerate())
        .map(one)
        .collect()
}

/// Sème les taches sur l'ébauche du corps : des milieux répartis sur la peau, jamais plus près que leur écart, ni
/// grille, ni paquet. Le corps complet lit les mêmes.
pub(crate) fn sow(
    draft: &CreatureMesh,
    dorsal: &[f32],
    (marks, seed): (Marks, u64),
    head: usize,
) -> Sown {
    let (plan, (_, body, girth)) = (marks.plan, reaches(&draft.skeleton.bones, head));
    let pitch = (body * scale(marks)).max(draft.grid.step / COARSER * 7.0);
    let mut sites = sites(draft, dorsal, pitch, head, seed);
    if plan == Plan::Flecks {
        // Le faon et l'axis : des rangées le long du flanc, rien sur la tête, la queue ni les pattes.
        sites.retain(|s| {
            let wave = 0.035 * noise(seed ^ 0x53, s.place / (girth * 1.2));
            let at = (s.dorsal + wave - 0.46) / 0.14;
            s.trunk > 0.7 && at > -0.3 && (at - at.round()).abs() < 0.16
        });
        for s in &mut sites {
            // Plus serrées sur le dos, et l'écart change d'un endroit à l'autre.
            let own = noise(seed ^ 0x54, s.place / (pitch * 1.7));
            let low = 1.0 - smoothstep((s.dorsal - 0.40) / 0.45);
            s.gap *= 0.72 + 0.55 * low + 0.28 * own;
        }
    }
    let mut order: Vec<(u32, usize)> = (0..sites.len())
        .map(|i| {
            let key = chance(seed ^ 0xD075, [i as i32, 0, 0]);
            ((key * 16_777_216.0) as u32, i)
        })
        .collect();
    order.sort_unstable();
    let mut dots: Vec<Dot> = Vec::new();
    for (key, i) in order {
        let s = &sites[i];
        let near = |d: &Dot| {
            // Réglé pour autant de taches que semées sur le corps complet.
            let least = 0.5 * (s.gap + d.gap) * 0.89;
            s.place.distance_squared(d.place) < least * least
        };
        if dots.len() >= MOST_DOTS {
            break;
        }
        if dots.iter().any(near) {
            continue;
        }
        // Jamais deux taches égales : un semis de pastilles pareilles se lit comme un tissu imprimé.
        let own = |k: i32| chance(seed ^ 0x512E, [key as i32, k, 0]);
        let mut dot = Dot {
            place: s.place,
            normal: s.normal,
            gap: s.gap,
            size: 0.62 + 0.72 * own(1),
            long: match plan {
                Plan::Spots => 1.45,
                Plan::Rosettes => 1.15,
                _ => 1.0,
            },
            way: s.way,
            small: s.small,
        };
        if plan == Plan::Flecks {
            // Un faon : des gouttes et des traits courts, plus ou moins de travers, jamais des pois égaux.
            dot.size = 0.55 + 0.95 * own(1) * own(1);
            dot.long = 1.0 + 1.1 * own(2);
            let aside = Vec3::new(own(3), own(4), own(5)) - Vec3::splat(0.5);
            dot.way = (dot.way + 0.9 * aside).normalize_or(dot.way);
        }
        dots.push(dot);
    }
    Sown { pitch, dots }
}

/// Taches d'un corps au plus : il y en a de cent à quatre cents.
const MOST_DOTS: usize = 1_500;

/// Le motif d'un corps, par sommet. `dorsal` : 0 au ventre, 1 sur le dos. `sown` : ses taches, s'il en a.
pub(crate) fn paint(
    mesh: &CreatureMesh,
    dorsal: &[f32],
    (marks, seed): (Marks, u64),
    head: usize,
    sown: Option<Sown>,
    stop: &Stop,
) -> Vec<f32> {
    let bones = &mesh.skeleton.bones;
    let (reach, body, girth) = reaches(bones, head);
    // En dessous, un élément n'a plus assez de sommets pour garder sa forme.
    let edge = mesh.grid.step;
    let (pitch, dots) = match sown {
        Some(Sown { pitch, dots }) => (pitch, dots),
        None => ((body * scale(marks)).max(edge * 7.0), Vec::new()),
    };
    let spots = spots(mesh, &reach);
    let value = |i: usize| {
        let (p, n, s, d) = (mesh.positions[i], mesh.normals[i], &spots[i], dorsal[i]);
        let slow = noise(seed, p / (pitch * 2.3));
        let plain = noise(seed ^ 0x51, p / (pitch * 0.55));
        let fine = noise(seed ^ 0x52, p / (pitch * 0.3));
        // Un bord vivant est rongé : à toute marque, de petites dents par-dessus les grandes ondes.
        let quick = plain + 0.75 * fine;
        // Ni le ventre, ni la gorge, ni le dedans des pattes.
        let under = 1.0 - smoothstep((d - 0.16) / 0.24);
        let inside = smoothstep((-n.x * p.x.signum() - 0.25) / 0.5) * s.limb;
        let bare = 1.5 * (under * (1.0 - s.limb)).max(inside);
        // La face reste calme : le motif s'arrête à la nuque et à la joue.
        let snout = 1.6 * s.head * smoothstep((s.head_u - 0.12) / 0.4);
        let across = |at: f32, pitch: f32, warp: f32| (TAU * (at / pitch + warp)).cos();
        // Large au dos, effilée vers le bas.
        let taper = 0.95 * (1.0 - smoothstep((d - 0.2) / 0.55));
        let rings = {
            let fine = (pitch * 0.62).max(edge * 5.0);
            let own = across(s.on_tail, fine, 0.10 * quick) * 1.6 + 0.1;
            own.max((s.tail_u - 0.86) * 12.0)
        };
        let bands = {
            // Serrées en descendant, larges à la cuisse.
            let fine = (pitch * 0.66).max(edge * 5.0);
            across(s.on_limb, fine, 0.16 * slow + 0.08 * quick) * 1.4 - 0.25
        };
        let cover = match marks.plan {
            Plan::Raw | Plan::Plain => -1.0,
            Plan::Stripes => {
                let wave = across(s.on_spine, pitch, 0.30 * slow + 0.10 * quick);
                let trunk = wave * 1.5 - 0.35 - taper + 0.35 * quick;
                let on_tail = if marks.rings { rings } else { trunk };
                (s.trunk + s.head) * trunk + s.tail * on_tail + s.limb * bands
            }
            Plan::Lines => {
                let wave = across(s.on_spine, pitch, 0.16 * slow + 0.06 * quick);
                // Interrompus par endroits, et seulement sur les flancs.
                let trunk = wave * 3.2 - 2.5 - 0.6 * taper + 0.5 * quick;
                let on_tail = if marks.rings { rings } else { -1.6 };
                s.trunk * trunk - s.head * 1.6 + s.tail * on_tail + s.limb * (bands - 0.25)
            }
            Plan::Saddle => {
                let t = s.on_spine / body;
                let ends = (t - 0.45).abs() - 0.34;
                let mantle = (d - 0.60 - ends.max(0.0) * 1.8) * 5.0 + 0.55 * slow + 0.35 * quick;
                s.trunk * mantle + s.tail * ((d - 0.5) * 4.0 - s.tail_u) - (s.limb + s.head) * 1.2
            }
            Plan::Side => {
                // De l'épaule à la cuisse, au milieu du flanc : plus bas, les pattes la couperaient en taches.
                let t = s.on_spine / body;
                let ends = ((t - 0.46).abs() - 0.42).max(0.0) * 9.0;
                let band = 1.0 - (d - 0.60 + 0.03 * slow).abs() / 0.10 + 0.15 * quick - ends;
                s.trunk * band * 1.8 - (0.6 * s.limb + s.tail + s.head) * 1.6
            }
            Plan::Belt => {
                let t = s.on_spine / body + 0.03 * slow;
                let band = (0.16 - (t - 0.46).abs()) * 15.0 + 0.3 * quick;
                s.trunk * band - (s.limb + s.tail + s.head) * 1.6
            }
            Plan::Cape => {
                let mantle = (d - 0.74) * 7.0 + 0.45 * slow + 0.3 * quick;
                (s.trunk + s.head) * mantle + s.tail * (1.0 + 0.3 * quick) - s.limb * 1.6
            }
            Plan::Flecks => {
                dotted((p, n, s), marks.plan, &dots, [plain, fine])
                    - (s.head + s.limb + s.tail) * 2.0
            }
            _ => dotted((p, n, s), marks.plan, &dots, [plain, fine]),
        };
        let cover = if marks.rings && marks.plan != Plan::Stripes {
            // Tacheté devant, annelé au bout.
            let end = s.tail * smoothstep((s.tail_u - 0.15) / 0.25);
            cover + (rings - cover) * end
        } else {
            cover
        };
        // La ceinture fait le tour du ventre ; la queue d'une mouffette est claire partout.
        let bare = match marks.plan {
            Plan::Belt => 0.0,
            Plan::Cape => bare * (1.0 - s.tail),
            _ => bare,
        };
        let mut found = cover - bare - snout;
        if marks.socks {
            let low = (s.limb_u - 0.56) * 5.5 + 0.45 * quick;
            let tip = (s.tail_u - 0.62) * 5.0 + 0.4 * quick;
            found = found.max(low - (1.0 - s.limb) * 3.0);
            found = found.max(tip - (1.0 - s.tail) * 3.0);
        }
        if marks.face {
            let front = (s.head_u - 0.42) * 4.0 + 0.35 * quick;
            found = found.max(front - (1.0 - s.head) * 3.0);
        }
        if marks.mask {
            // Un bandeau qui descend sur la joue, sans rejoindre la gorge.
            let band = (0.17 - (s.head_u - 0.40).abs()) * 11.0 + 0.3 * quick;
            let low = smoothstep((0.42 - d) / 0.2) * 1.6;
            found = found.max(band - low - (1.0 - s.head) * 3.0);
        }
        if marks.rump {
            let back = ((-n.z - 0.30) * 4.0).min((0.24 - s.on_spine / body) * 9.0);
            let low = smoothstep((0.30 - d) / 0.2) * 1.2;
            found = found.max(back - low + 0.25 * quick - (s.head + s.limb + 0.5 * s.tail) * 2.0);
        }
        if marks.line {
            let half = (girth * 0.11).max(edge * 1.6) * (1.0 + 0.35 * quick);
            let back = (1.0 - p.x.abs() / half) * 1.4 - 8.0 * (0.72 - d).max(0.0);
            found = found.max(back - (s.limb + 0.6 * s.head) * 3.0);
        }
        found
    };
    let found: Vec<f32> = (0..mesh.positions.len())
        .map(|i| {
            if i % 256 == 0 && stop.raised() {
                return -1.0;
            }
            value(i)
        })
        .collect();
    let more = match marks.plan {
        Plan::Raw | Plan::Plain => 0.0,
        plan if plan.far() == Far::Banded => growth(mesh, &found, MOST_BANDED),
        _ => growth(mesh, &found, MOST_MASSED),
    };
    let shown = |v: f32| 0.5 + 0.5 * (v + more).clamp(-1.0, 1.0);
    found.into_iter().map(shown).collect()
}

/// Part du corps, vu de flanc, que couvre un motif : en dessous on ne le lit pas à cinquante mètres, au-dessus
/// c'est le fond qui devient la marque.
const LEAST_SHOWN: f32 = 0.22;
const MOST_BANDED: f32 = 0.54;
/// Une masse ou des taches : claires, elles couvrent un tiers du corps au plus, dos et ventre compris.
const MOST_MASSED: f32 = 0.40;

/// Ce que chaque sommet pèse dans la silhouette vue de flanc.
fn flank(mesh: &CreatureMesh) -> Vec<f32> {
    let mut seen = vec![0.0; mesh.positions.len()];
    for t in mesh.indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| mesh.positions[i as usize]);
        let area = (b - a).cross(c - a).x.abs();
        t.iter().for_each(|i| seen[*i as usize] += area);
    }
    seen
}

/// De combien élargir (ou resserrer) toutes les marques pour que leur part du flanc tienne dans ses bornes.
/// Le motif reste le même : seule la place de son bord change.
fn growth(mesh: &CreatureMesh, found: &[f32], most: f32) -> f32 {
    let seen = flank(mesh);
    let whole: f32 = seen.iter().sum();
    let share = (found.iter().zip(&seen))
        .filter(|(v, _)| **v > 0.0)
        .map(|(_, w)| w)
        .sum::<f32>()
        / whole.max(1e-9);
    if (LEAST_SHOWN..=most).contains(&share) {
        return 0.0;
    }
    // Du plus marqué au moins marqué, jusqu'à la part voulue.
    let mut order: Vec<usize> = (0..found.len()).collect();
    order.sort_by(|a, b| found[*b].total_cmp(&found[*a]).then(a.cmp(b)));
    let mut left = share.clamp(LEAST_SHOWN, most) * whole;
    for i in order {
        left -= seen[i];
        if left <= 0.0 {
            return -found[i];
        }
    }
    0.0
}

/// Taches, mouchetures, rosaces et grandes plaques : la distance au milieu le plus proche.
fn dotted(
    (p, n, spot): (Vec3, Vec3, &Spot),
    plan: Plan,
    dots: &[Dot],
    [quick, fine]: [f32; 2],
) -> f32 {
    let (mut first, mut second, mut of) = (f32::MAX, f32::MAX, 0);
    for (k, dot) in dots.iter().enumerate() {
        let off = p - dot.place;
        // De l'autre côté du corps ; un bout fin, lui, en est ceint.
        let thin = spot.limb + spot.tail > 0.6;
        if !thin && n.dot(dot.normal) < -0.2 {
            continue;
        }
        let long = off.dot(dot.way);
        let stretch = dot.long;
        let far = (off.length_squared() - long * long * (1.0 - 1.0 / (stretch * stretch))).max(0.0);
        let far = far.sqrt() / (dot.gap * dot.size);
        if far < first {
            (second, first, of) = (first, far, k);
        } else if far < second {
            second = far;
        }
    }
    if first == f32::MAX {
        return -1.0;
    }
    // Ni cercle, ni deux taches pareilles.
    let first = first * (1.0 + 0.22 * quick + 0.24 * fine);
    let ragged = 0.22 * quick;
    match plan {
        Plan::Patches => ((second.min(4.0) - first) / 0.13 - 1.0 + ragged).min(1.2),
        Plan::Net => (1.0 - (second.min(4.0) - first) / 0.15 + ragged).min(1.2),
        Plan::Flecks => 1.0 - first / 0.25 + 0.5 * ragged,
        Plan::Rosettes => {
            // Ouverte par endroits : deux ou trois traits, pas un anneau.
            let gapped = 1.25 - (first - 0.31).abs() / 0.085 + 4.0 * (fine + 0.05).min(0.0);
            let solid = 1.0 - first / 0.28;
            gapped + (solid - gapped) * dots[of].small
        }
        _ => 1.0 - first / 0.28 + ragged,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_code_reads_back() {
        for code in 0..4_096u32 {
            let marks = Marks::from_code((code << 4) | (code % 13) | (code % 4) << 24);
            assert_eq!(Marks::from_code(marks.code()), marks);
        }
        assert_eq!(Marks::from_code(15).plan, Plan::Raw);
        assert_eq!(Marks::default().code(), 0);
    }
}
