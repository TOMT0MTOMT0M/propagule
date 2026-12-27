//! Les têtes : ce que le régime et le corps font du dernier os de l'axe.
//!
//! Cinq familles de crânes, bâties sur des mesures de profil et de face : crâne, chanfrein, museau, mâchoire
//! et joue, orbites creusées, naseaux, ligne de bouche. Une tête se décrit dans son propre repère, en
//! parts de sa longueur : avancée depuis la nuque, hauteur au-dessus de l'axe, écart au plan médian.
//! Mesures et références : `docs/references/anatomie-mammiferes.md` ; règles : `docs/systemes/creatures-chair.md`.
//!
//! La recette n'écrit pas la famille : [`Face::read`] la lit sur le corps, à des valeurs que la croissance
//! ne change pas. Sans régime écrit, un corps garde la tête d'avant. Ni oreilles ni cornes ici : leur place
//! est derrière l'œil, sur le haut du crâne ([`Head::crown`]).

use crate::anatomy::Piece;
use crate::field::{Blend, Field, Section, Shape};
use crate::skeleton::Bone;
use creature_core::tissue::Foot;
use creature_core::{Diet, PartKind, Recipe, SegmentKind, Side};
use fast_surface_nets::glam::Vec3;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum HeadKind {
    /// Félin, wombat : front bombé, face courte et large, joues pleines.
    Short,
    /// Loup : cassure du front, long museau droit, bout net.
    Long,
    /// Fourmilier : un tube qui prolonge le crâne, une bouche minuscule au bout.
    Tube,
    /// Cheval, antilope : haute et carrée, grande ganache plate, bout large.
    Tall,
    /// Oiseau coureur, tortue : crâne rond, grand œil, bec.
    Beak,
}

impl HeadKind {
    pub const ALL: [Self; 5] = [Self::Short, Self::Long, Self::Tube, Self::Tall, Self::Beak];
}

/// Ce qui porte la tête, en plus du dernier os.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
pub enum Form {
    /// Un os effilé, sans rien qui y pousse.
    #[default]
    Plain,
    /// Le crâne, puis deux maillons qui prolongent le museau.
    Trunk,
    /// Des rayons charnus autour de la bouche, comme le condylure.
    Star,
    /// Salamandre géante : une pelle plate, la bouche fermée d'un bout à l'autre.
    Gape,
    /// Une collerette part de la nuque : devant elle, une tête courte.
    Frill,
}

/// La tête que porte un squelette. Tout ce dont sa chair dépend est ici : le pont s'en sert pour
/// garder un corps par tête.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Face {
    pub kind: HeadKind,
    pub form: Form,
    /// L'œil que la recette pose sur la tête : place le long de l'os, tour depuis le dessus en
    /// radians, rayon en mètres. L'orbite se creuse là.
    pub eye: Option<(f32, f32, f32)>,
    /// La recette a mis tous les yeux ailleurs, sur des pédoncules ou un mât : pas d'orbite ici.
    pub blind: bool,
    /// Un carnassier : son bec finit en crochet.
    pub hooked: bool,
    /// Ce qui distingue deux têtes d'une même famille : profil, force de la mâchoire, puis longueur du bec
    /// ou épaisseur du museau, de -1 à 1.
    pub turn: [f32; 3],
}

impl Face {
    /// La tête moyenne de cette famille.
    pub fn plain(kind: HeadKind) -> Self {
        Self {
            kind,
            form: Form::Plain,
            eye: None,
            blind: false,
            hooked: false,
            turn: [0.0; 3],
        }
    }

    /// Lit la famille sur le corps : l'avant, les pieds, le nombre d'appuis, les proportions du crâne, le
    /// régime. La recette n'écrit pas l'avant tiré : on le retrouve aux proportions que `fauna::frame` lui
    /// donne. Rien ici ne se compte en millimètres : le petit et l'adulte ont la même tête, aux arrondis près.
    pub(crate) fn read(recipe: &Recipe, diet: Diet, bones: &[Bone]) -> Option<Self> {
        let tip = tip_of(bones)?;
        let (crown, form) = crown_of(recipe, bones, tip);
        let bone = &bones[crown];
        let stout = bone.radius_head / bone.length();
        let taper = bone.radius_tail / bone.radius_head;
        // Des nombres que la taille ne change pas : d'où regarde l'œil, où va le nez.
        let looks = (recipe.parts().iter()).filter(|p| p.kind == PartKind::Eye);
        let way = recipe.segments()[bone.source].direction.components();
        let mut mark = 0x9E37_u32;
        let seen = looks.flat_map(|p| [p.place.attach, p.place.angle]);
        for byte in seen.chain(way.map(|c| c as u8)) {
            mark = (mark ^ u32::from(byte)).wrapping_mul(0x0100_0193);
            mark ^= mark >> 15;
        }
        let legs = Legs::read(bones);
        let narrow = NARROW + LONGER * (1.0 / stout - MIDDLING);
        let kind = match form {
            Form::Gape => HeadKind::Short,
            Form::Trunk | Form::Star => HeadKind::Tube,
            Form::Frill => HeadKind::Beak,
            Form::Plain if stout > STUBBY || legs.is_bird => HeadKind::Beak,
            // Le plan avant le museau : une bête à sabots n'a jamais la trompe d'un fourmilier.
            Form::Plain if legs.hoofed => HeadKind::Tall,
            // Un os effilé porte aussi un long museau ordinaire : sinon un monde n'aurait que des tubes.
            Form::Plain if taper < TAPERED && mark / 5 % 5 < 3 => HeadKind::Tube,
            Form::Plain if taper < TAPERED => HeadKind::Long,
            Form::Plain => match diet {
                // Un avant court est un félin : jamais un museau de loup.
                Diet::Omnivore if taper < narrow => HeadKind::Long,
                Diet::Omnivore => HeadKind::Short,
                Diet::Grazer if stout < SLENDER => HeadKind::Tall,
                Diet::Grazer => HeadKind::Short,
            },
        };
        let on_crown = |p: &&creature_core::Part| usize::from(p.place.segment) == bone.source;
        let mut eyes = (recipe.parts().iter())
            .filter(|p| p.kind == PartKind::Eye)
            .peekable();
        let part = |shift: u32| ((mark >> shift) & 0xFF) as f32 / 127.5 - 1.0;
        Some(Self {
            kind,
            form,
            eye: eye_on(recipe, bones, crown),
            blind: eyes.peek().is_some() && !eyes.any(|p| on_crown(&p)),
            hooked: diet == Diet::Omnivore,
            turn: [part(8), part(20), part(14)],
        })
    }
}

/// Bout sur nuque : au-dessous, l'os du crâne est un tube.
const TAPERED: f32 = 0.48;
/// Bout sur nuque : au-dessous, un museau étroit de coureur ; au-dessus, la mâchoire courte d'un félin ou
/// la gueule large d'un ours. Le seuil monte de `LONGER` par nuque de longueur au-delà de `MIDDLING`.
///
/// Les deux nuages se recouvrent : arrondis au millimètre, un avant court et un museau donnent parfois le
/// même os (31 mm à la nuque, 20 au bout), et rien d'autre dans la recette ne dit l'avant tiré. Le doute va
/// au félin : le seuil passe sous tous les avants courts mesurés, et un museau sur quatre prend une tête courte.
const NARROW: f32 = 0.631;
const LONGER: f32 = 0.02;
const MIDDLING: f32 = 4.8;
/// Nuque sur longueur : au-dessous, la longue tête d'un brouteur.
const SLENDER: f32 = 0.192;
/// Nuque sur longueur : au-dessus, la tête est trop courte pour un museau. C'est la tortue.
const STUBBY: f32 = 0.27;

/// Où la faune porte l'œil en moyenne, le long de la tête.
const MEAN_EYE: f32 = 0.3;

/// Le bout d'axe le plus en avant : même choix que l'anatomie.
fn tip_of(bones: &[Bone]) -> Option<usize> {
    let axis = |i: &usize| bones[*i].kind == SegmentKind::Axis;
    let leads = |i: usize| {
        bones
            .iter()
            .any(|b| b.parent == Some(i) && b.kind == SegmentKind::Axis)
    };
    let rank = |i: &usize| bones[*i].tail.z + 0.5 * bones[*i].tail.y;
    (0..bones.len())
        .filter(axis)
        .filter(|i| bones[*i].parent.is_some() && !leads(*i))
        .max_by(|a, b| rank(a).total_cmp(&rank(b)))
}

/// L'os du crâne, et ce qui en sort.
fn crown_of(recipe: &Recipe, bones: &[Bone], tip: usize) -> (usize, Form) {
    let sprouts = || bones.iter().filter(|b| b.parent == Some(tip));
    if sprouts().next().is_some() {
        let bone = &bones[tip];
        let long = bone.length();
        let limbs = || sprouts().all(|b| b.kind == SegmentKind::Limb);
        // Les joues d'une salamandre sont courtes et son os s'effile. Un pédoncule ou une corne sont longs, et
        // l'avant en croissant du joueur s'évase.
        let cheeks = limbs() && sprouts().all(|b| !b.petal);
        let tapers = bone.radius_tail < bone.radius_head;
        let form = if cheeks && tapers && long < 2.2 * bone.radius_head {
            Form::Gape
        } else if limbs() && sprouts().all(|b| b.head.distance(bone.head) < 0.45 * long) {
            Form::Frill
        } else if sprouts().count() >= 6 && sprouts().all(|b| b.petal) {
            Form::Star
        } else {
            Form::Plain
        };
        return (tip, form);
    }
    // Deux maillons au-delà de l'os qui porte les yeux : une trompe.
    let skull = bones[tip].parent.and_then(|p| bones[p].parent);
    let seen = |i: usize| {
        let eyes = recipe.parts().iter().filter(|p| p.kind == PartKind::Eye);
        eyes.clone().next().is_some()
            && (eyes.clone()).all(|p| usize::from(p.place.segment) == bones[i].source)
    };
    match skull {
        Some(i) if bones[i].kind == SegmentKind::Axis && seen(i) => (i, Form::Trunk),
        _ => (tip, Form::Plain),
    }
}

/// La place de la première paire d'yeux du crâne.
fn eye_on(recipe: &Recipe, bones: &[Bone], crown: usize) -> Option<(f32, f32, f32)> {
    let bone = &bones[crown];
    let part = (recipe.parts().iter()).find(|p| {
        p.kind == PartKind::Eye && p.mirrored && usize::from(p.place.segment) == bone.source
    })?;
    // Le bout arrondi compte dans la place, comme dans `creature_core::part`.
    let ends = !(bones.iter()).any(|b| b.parent == Some(crown) && b.kind == SegmentKind::Axis);
    let reach = bone.length() + if ends { bone.radius_tail } else { 0.0 };
    let along = f32::from(part.place.attach) / 255.0 * reach;
    let turn = f32::from(part.place.angle) / 256.0 * std::f32::consts::TAU;
    Some((along / bone.length(), turn, f32::from(part.size) * 0.0005))
}

/// Ce que les pattes disent de la famille.
struct Legs {
    hoofed: bool,
    /// Deux appuis, la cuisse presque couchée et le long tarse d'un oiseau.
    is_bird: bool,
}

impl Legs {
    fn read(bones: &[Bone]) -> Self {
        let bottom = |b: &Bone| b.tail.y - b.radius_tail;
        let ground = bones.iter().map(bottom).fold(f32::MAX, f32::min);
        let high = bones.iter().map(|b| b.head.y).fold(f32::MIN, f32::max) - ground;
        let leads = |i: usize| bones.iter().any(|b| b.parent == Some(i));
        let limb = |i: &usize| bones[*i].kind == SegmentKind::Limb;
        let feet: Vec<usize> = (0..bones.len())
            .filter(limb)
            .filter(|i| bones[*i].side == Side::Original && !leads(*i))
            .filter(|i| bottom(&bones[*i]) < ground + 0.12 * high)
            .collect();
        let bird = |foot: &usize| {
            let chain: Vec<usize> =
                std::iter::successors(Some(*foot), |i| bones[*i].parent.filter(limb)).collect();
            // Du pied à la hanche : pied, tarse, jambe, cuisse.
            let [_, _, _, thigh, ..] = chain[..] else {
                return false;
            };
            let hip = bones[thigh].head.y;
            (hip - bones[thigh].tail.y) < 0.26 * (hip - ground)
        };
        Self {
            hoofed: feet.iter().any(|i| bones[*i].foot == Foot::Unguligrade),
            is_bird: feet.len() == 1 && feet.iter().all(bird),
        }
    }
}

/// Une boule du profil : avancée, hauteur, rayon.
type Knob = [f32; 3];

/// Les mesures d'une tête, en parts de sa longueur.
#[derive(Clone, Copy)]
struct Spec {
    /// Rayon de la nuque pour lequel ces mesures sont écrites : une nuque plus forte grossit la tête.
    nape: f32,
    skull: Knob,
    skull_width: f32,
    /// Ce qui aplatit toute la tête : 1 pour un crâne ordinaire.
    flat: f32,
    /// Le haut du crâne, en arrière, qui surplombe l'encolure.
    poll: Knob,
    /// Racine et bout du museau, et leurs largeurs en part de leur hauteur.
    bridge: Knob,
    nose: Knob,
    muzzle_width: [f32; 2],
    /// Chanfrein bombé, ou creux s'il est négatif.
    hump: f32,
    /// Angle de la mâchoire et menton.
    jowl: Knob,
    chin: Knob,
    jaw_width: [f32; 2],
    /// Muscle de la joue : avancée, hauteur, écart, rayon.
    cheek: [f32; 4],
    /// Pommette : écart et rayon.
    zygoma: [f32; 2],
    /// Babines, de chaque côté du bout : avancée, hauteur, écart, rayon.
    lips: [f32; 4],
    /// Truffe : avancée, hauteur, rayon, largeur. Rayon nul : aucune.
    pad: [f32; 4],
    /// Le crochet d'un bec, du bout du museau à sa pointe. Rayon nul : aucun.
    hook: [Knob; 2],
    /// Œil : avancée, puis regard vers dehors, vers le haut, vers l'avant, et rayon du globe.
    eye: [f32; 5],
    /// Épaisseur de l'arcade, en rayons de l'œil.
    brow: f32,
    /// Commissure et lèvre du bout : avancée, hauteur.
    mouth: [[f32; 2]; 2],
    /// Demi-hauteur de la fente à la lèvre.
    slit: f32,
    /// Naseau : avancée, hauteur, tour vers le côté en radians, rayon.
    nostril: [f32; 4],
}

const NO_KNOB: Knob = [0.0; 3];

/// Puma : la hauteur vaut 0,65 de la longueur, l'œil est au milieu, le menton est sous le nez.
const SHORT: Spec = Spec {
    nape: 0.205,
    skull: [0.33, 0.075, 0.235],
    skull_width: 1.02,
    flat: 1.0,
    poll: [0.09, 0.07, 0.17],
    bridge: [0.68, 0.02, 0.175],
    nose: [0.885, -0.02, 0.143],
    muzzle_width: [1.05, 1.1],
    hump: 0.0,
    jowl: [0.38, -0.14, 0.17],
    chin: [0.85, -0.17, 0.095],
    jaw_width: [1.1, 1.15],
    cheek: [0.42, -0.07, 0.15, 0.16],
    zygoma: [0.2, 0.065],
    lips: [0.89, -0.08, 0.065, 0.09],
    pad: [0.96, 0.045, 0.05, 1.4],
    hook: [NO_KNOB; 2],
    eye: [0.52, 0.72, 0.55, 0.45, 0.062],
    brow: 0.75,
    mouth: [[0.64, -0.14], [0.96, -0.125]],
    slit: 0.013,
    nostril: [0.98, 0.05, 0.5, 0.016],
};

/// Loup : museau d'une demi-tête, moitié moins haut que le crâne.
const LONG: Spec = Spec {
    nape: 0.205,
    skull: [0.27, 0.065, 0.2],
    skull_width: 0.98,
    flat: 1.0,
    poll: [0.07, 0.085, 0.145],
    bridge: [0.55, 0.0, 0.125],
    nose: [0.91, -0.025, 0.088],
    muzzle_width: [0.9, 0.95],
    hump: -0.004,
    jowl: [0.34, -0.1, 0.13],
    chin: [0.9, -0.12, 0.058],
    jaw_width: [0.9, 0.9],
    cheek: [0.33, -0.04, 0.1, 0.13],
    zygoma: [0.16, 0.055],
    lips: [0.89, -0.065, 0.032, 0.058],
    pad: [0.98, 0.02, 0.04, 1.25],
    hook: [NO_KNOB; 2],
    eye: [0.46, 0.75, 0.55, 0.36, 0.05],
    brow: 0.75,
    mouth: [[0.48, -0.105], [0.96, -0.088]],
    slit: 0.011,
    nostril: [0.99, 0.02, 0.5, 0.013],
};

/// Cheval, gazelle : ganache au tiers arrière, haute de la moitié de la tête ; bout coupé droit.
const TALL: Spec = Spec {
    nape: 0.205,
    skull: [0.24, 0.055, 0.195],
    skull_width: 0.82,
    flat: 1.0,
    poll: [0.06, 0.08, 0.14],
    bridge: [0.53, 0.01, 0.17],
    nose: [0.87, -0.045, 0.14],
    muzzle_width: [0.64, 0.78],
    hump: 0.012,
    jowl: [0.31, -0.14, 0.18],
    chin: [0.86, -0.17, 0.08],
    jaw_width: [0.52, 0.95],
    cheek: [0.32, -0.11, 0.075, 0.18],
    zygoma: [0.125, 0.045],
    lips: [0.9, -0.09, 0.05, 0.085],
    pad: [0.945, -0.03, 0.09, 1.0],
    hook: [NO_KNOB; 2],
    eye: [0.4, 0.9, 0.5, 0.08, 0.052],
    brow: 0.7,
    mouth: [[0.72, -0.15], [0.99, -0.145]],
    slit: 0.013,
    nostril: [0.97, 0.0, 0.75, 0.027],
};

/// Fourmilier : pas de cassure du front, le crâne file dans le tube ; œil petit, au tiers.
const TUBE: Spec = Spec {
    nape: 0.18,
    skull: [0.2, 0.0, 0.16],
    skull_width: 1.0,
    flat: 1.0,
    poll: [0.07, 0.035, 0.14],
    bridge: [0.46, -0.002, 0.122],
    nose: [0.95, -0.025, 0.052],
    muzzle_width: [0.95, 1.0],
    hump: 0.018,
    jowl: [0.28, -0.06, 0.115],
    chin: [0.94, -0.058, 0.032],
    jaw_width: [0.9, 1.0],
    cheek: [0.27, -0.02, 0.075, 0.105],
    zygoma: [0.095, 0.035],
    lips: [0.0; 4],
    pad: [1.0, -0.018, 0.045, 1.1],
    hook: [NO_KNOB; 2],
    eye: [0.37, 0.85, 0.5, 0.15, 0.032],
    brow: 0.5,
    mouth: [[0.84, -0.062], [1.0, -0.055]],
    slit: 0.012,
    nostril: [1.0, -0.015, 0.5, 0.01],
};

/// Autruche, échassier : crâne rond tenu par l'œil, bec bas et plat dès la moitié, narine à mi-bec.
const BEAK: Spec = Spec {
    nape: 0.205,
    skull: [0.26, 0.05, 0.215],
    skull_width: 0.95,
    flat: 1.0,
    poll: [0.08, 0.05, 0.17],
    bridge: [0.52, 0.0, 0.115],
    nose: [0.98, -0.034, 0.054],
    muzzle_width: [1.0, 1.5],
    hump: 0.0,
    jowl: [0.3, -0.09, 0.12],
    chin: [0.95, -0.09, 0.036],
    jaw_width: [0.95, 1.5],
    cheek: [0.32, -0.05, 0.08, 0.1],
    zygoma: [0.12, 0.035],
    lips: [0.0; 4],
    pad: [0.0; 4],
    hook: [NO_KNOB; 2],
    eye: [0.38, 0.9, 0.4, 0.15, 0.075],
    brow: 0.55,
    mouth: [[0.42, -0.07], [0.98, -0.075]],
    slit: 0.011,
    nostril: [0.8, 0.0, 1.2, 0.014],
};

/// Grand oiseau carnassier : même crâne, bec haut, pointe qui retombe.
const RAPTOR: Spec = Spec {
    nape: 0.205,
    skull: [0.26, 0.05, 0.215],
    skull_width: 0.95,
    flat: 1.0,
    poll: [0.08, 0.05, 0.17],
    bridge: [0.52, 0.0, 0.13],
    nose: [0.945, -0.025, 0.07],
    muzzle_width: [0.8, 0.62],
    hump: 0.012,
    jowl: [0.3, -0.1, 0.13],
    chin: [0.92, -0.115, 0.036],
    jaw_width: [0.95, 0.9],
    cheek: [0.32, -0.05, 0.08, 0.1],
    zygoma: [0.12, 0.035],
    lips: [0.0; 4],
    pad: [0.0; 4],
    hook: [[0.94, -0.025, 0.07], [1.04, -0.13, 0.02]],
    eye: [0.38, 0.9, 0.4, 0.15, 0.075],
    brow: 0.55,
    mouth: [[0.44, -0.08], [0.86, -0.095]],
    slit: 0.011,
    nostril: [0.66, 0.03, 1.2, 0.014],
};

/// Tortue : tête presque aussi haute que longue, bec court et tranchant, œil en avant.
const STUB: Spec = Spec {
    nape: 0.37,
    skull: [0.34, 0.03, 0.33],
    skull_width: 1.0,
    flat: 1.0,
    poll: [0.1, 0.0, 0.33],
    bridge: [0.72, 0.05, 0.2],
    nose: [0.88, -0.01, 0.15],
    muzzle_width: [0.95, 0.75],
    hump: 0.0,
    jowl: [0.36, -0.15, 0.24],
    chin: [0.88, -0.2, 0.09],
    jaw_width: [1.05, 0.9],
    cheek: [0.42, -0.06, 0.19, 0.17],
    zygoma: [0.22, 0.07],
    lips: [0.0; 4],
    pad: [0.0; 4],
    hook: [[0.9, -0.01, 0.13], [1.04, -0.17, 0.03]],
    eye: [0.52, 0.85, 0.45, 0.25, 0.09],
    brow: 0.6,
    mouth: [[0.5, -0.16], [0.86, -0.15]],
    slit: 0.018,
    nostril: [1.0, 0.04, 0.35, 0.016],
};

/// Tapir : le crâne seul ; sa lèvre se prolonge dans les deux maillons.
const TRUNK: Spec = Spec {
    nape: 0.37,
    skull: [0.33, 0.12, 0.32],
    skull_width: 0.96,
    flat: 1.0,
    poll: [0.08, 0.14, 0.26],
    // Le bout suit le premier maillon : voir `Head::snout`.
    bridge: [0.7, 0.07, 0.235],
    nose: [1.0, 0.0, 0.19],
    muzzle_width: [0.8, 0.95],
    hump: 0.0,
    jowl: [0.4, -0.2, 0.25],
    chin: [0.98, -0.2, 0.12],
    jaw_width: [0.75, 0.85],
    cheek: [0.42, -0.12, 0.12, 0.21],
    zygoma: [0.2, 0.06],
    lips: [0.0; 4],
    pad: [0.0; 4],
    hook: [NO_KNOB; 2],
    eye: [0.44, 0.9, 0.45, 0.15, 0.085],
    brow: 0.35,
    mouth: [[0.66, -0.17], [0.94, -0.175]],
    slit: 0.02,
    nostril: [1.0, 0.0, 0.5, 0.02],
};

/// Condylure : un cône de taupe, puis un disque charnu d'où sortent les rayons.
const STAR: Spec = Spec {
    nape: 0.36,
    skull: [0.3, 0.05, 0.33],
    skull_width: 0.98,
    flat: 1.0,
    poll: [0.08, 0.05, 0.28],
    bridge: [0.66, -0.01, 0.2],
    nose: [0.9, -0.03, 0.15],
    muzzle_width: [0.95, 1.05],
    hump: -0.01,
    jowl: [0.38, -0.13, 0.22],
    chin: [0.84, -0.12, 0.09],
    jaw_width: [0.95, 1.0],
    cheek: [0.4, -0.08, 0.16, 0.2],
    zygoma: [0.2, 0.06],
    lips: [0.0; 4],
    pad: [0.0; 4],
    hook: [NO_KNOB; 2],
    eye: [0.42, 0.85, 0.5, 0.2, 0.06],
    brow: 0.6,
    mouth: [[0.9, -0.03], [1.0, -0.03]],
    slit: 0.0,
    nostril: [1.0, 0.0, 0.5, 0.0],
};

/// Salamandre géante : une pelle deux fois plus large que haute, sans cou ni joue ; la bouche, fermée, fait
/// tout le tour.
const GAPE: Spec = Spec {
    nape: 0.55,
    skull: [0.42, 0.0, 0.44],
    skull_width: 1.35,
    flat: 0.55,
    poll: NO_KNOB,
    bridge: [0.75, -0.03, 0.35],
    nose: [0.95, -0.06, 0.24],
    muzzle_width: [1.55, 1.9],
    hump: 0.0,
    jowl: [0.38, -0.08, 0.38],
    chin: [0.95, -0.13, 0.2],
    jaw_width: [1.45, 2.0],
    cheek: [0.4, -0.05, 0.36, 0.15],
    zygoma: [0.35, 0.06],
    lips: [0.0; 4],
    pad: [0.0; 4],
    hook: [NO_KNOB; 2],
    eye: [0.66, 0.6, 0.85, 0.2, 0.05],
    brow: 0.6,
    mouth: [[0.6, -0.12], [1.15, -0.12]],
    slit: 0.03,
    nostril: [0.98, 0.02, 0.3, 0.02],
};

/// Rayons montrés d'une étoile, au plus.
const MOST_RAYS: usize = 8;
/// Écart au plan médian des yeux et des narines d'une tête en pelle.
const FLAT_APART: [f32; 2] = [0.26, 0.2];

/// Un maillon de trompe, au repos.
#[derive(Clone, Copy)]
struct Link {
    bone: usize,
    head: Vec3,
    tail: Vec3,
    radius: f32,
}

/// Une tête posée sur son os.
pub struct Head {
    face: Face,
    spec: &'static Spec,
    bone: usize,
    base: Vec3,
    axis: Vec3,
    up: Vec3,
    side: Vec3,
    long: f32,
    /// Ce que la nuque ajoute ou retire à la hauteur et à la largeur.
    girth: f32,
    nape: f32,
    tail: f32,
    /// Le dernier maillon d'une trompe.
    link: Option<Link>,
    /// Les rayons d'une étoile, des deux côtés.
    rays: usize,
    /// Les joues d'une salamandre : elles débordent du crâne.
    cheeks: Vec<Link>,
}

fn oval(width: f32, height: f32) -> Section {
    Section {
        width,
        height,
        ..Section::ROUND
    }
}

impl Head {
    /// `None` si l'os n'a pas les proportions d'une tête : trop court, trop fin, évasé ou dressé
    /// comme un mât. Les avants sans museau gardent leur forme.
    pub fn of(face: Face, bone: usize, b: &Bone) -> Option<Self> {
        let long = b.length();
        let axis = (b.tail - b.head).try_normalize()?;
        let nape = b.radius_head;
        let fits = match face.form {
            Form::Plain | Form::Frill => {
                long > 1.9 * nape && nape > 0.14 * long && b.radius_tail < 0.76 * nape
            }
            Form::Trunk | Form::Star => long > 1.6 * nape && b.radius_tail < 0.85 * nape,
            Form::Gape => long > 1.2 * nape,
        };
        // Un mât se dresse ; une trompe peut plonger.
        let steep = if face.form == Form::Trunk { 0.94 } else { 0.85 };
        if !fits || axis.y.abs() > steep {
            return None;
        }
        let up = (Vec3::Y - axis * axis.y).try_normalize()?;
        let spec = match (face.form, face.kind) {
            (Form::Trunk, _) => &TRUNK,
            (Form::Star, _) => &STAR,
            (Form::Gape, _) => &GAPE,
            (Form::Frill, _) => &STUB,
            (Form::Plain, HeadKind::Short) => &SHORT,
            (Form::Plain, HeadKind::Long) => &LONG,
            (Form::Plain, HeadKind::Tube) => &TUBE,
            (Form::Plain, HeadKind::Tall) => &TALL,
            (Form::Plain, HeadKind::Beak) if nape > STUBBY * long => &STUB,
            (Form::Plain, HeadKind::Beak) if face.hooked => &RAPTOR,
            (Form::Plain, HeadKind::Beak) => &BEAK,
        };
        Some(Self {
            face,
            spec,
            bone,
            base: b.head,
            axis,
            up,
            side: up.cross(axis),
            long,
            girth: (nape / (spec.nape * long)).clamp(0.85, 1.3),
            nape,
            tail: b.radius_tail,
            link: None,
            rays: 0,
            cheeks: Vec::new(),
        })
    }

    /// La tête que porte cet os dans ce squelette : `None` si un autre os la porte.
    pub(crate) fn on(face: Face, bone: usize, bones: &[Bone]) -> Option<Self> {
        let tip = tip_of(bones)?;
        let above = |i: usize| bones[i].parent;
        let crown = match face.form {
            Form::Trunk => above(tip).and_then(above)?,
            _ => tip,
        };
        let bare = !bones.iter().any(|b| b.parent == Some(tip));
        if bone != crown || (face.form == Form::Plain && !bare) {
            return None;
        }
        let mut head = Self::of(face, bone, &bones[bone])?;
        head.rays = bones.iter().filter(|b| b.parent == Some(bone)).count();
        let link = |i: usize| Link {
            bone: i,
            head: bones[i].head,
            tail: bones[i].tail,
            radius: bones[i].radius_tail,
        };
        match face.form {
            Form::Trunk => head.link = Some(link(tip)),
            Form::Gape => {
                let grown = (0..bones.len()).filter(|i| bones[*i].parent == Some(bone));
                head.cheeks = grown.map(link).collect();
            }
            _ => {}
        }
        Some(head)
    }

    pub(crate) fn bone(&self) -> usize {
        self.bone
    }

    /// Des rayons charnus sortent du bout.
    pub(crate) fn is_star(&self) -> bool {
        self.face.form == Form::Star
    }

    /// Le museau finit au bout d'une trompe : son dernier maillon n'est pas une tête.
    pub(crate) fn has_trunk(&self) -> bool {
        self.link.is_some()
    }

    /// Où l'œil se montre le long de la tête : la place de la famille, nuancée par celle de la recette.
    fn eye_ahead(&self) -> f32 {
        let written = self.face.eye.map_or(MEAN_EYE, |(t, ..)| t);
        self.spec.eye[0] + (0.4 * (written - MEAN_EYE)).clamp(-0.05, 0.05)
    }

    /// Une avancée des mesures, calée sur l'œil. Un bec d'oiseau est plus ou moins long.
    fn ahead(&self, part: f32) -> f32 {
        let (mean, t) = (self.spec.eye[0], self.eye_ahead());
        let bird = self.face.form == Form::Plain
            && self.face.kind == HeadKind::Beak
            && self.nape <= STUBBY * self.long;
        if bird && part > 0.5 {
            let long = 0.14 * (1.0 + self.face.turn[2]);
            return self.placed(part, mean, t) + (part - 0.5) * long;
        }
        self.placed(part, mean, t)
    }

    fn placed(&self, part: f32, mean: f32, t: f32) -> f32 {
        if !(0.0..=1.0).contains(&part) {
            part
        } else if part < mean {
            part * t / mean
        } else {
            t + (part - mean) * (1.0 - t) / (1.0 - mean)
        }
    }

    /// Un point de la tête : avancée, hauteur, écart à gauche.
    fn at(&self, ahead: f32, high: f32, out: f32) -> Vec3 {
        let across = self.up * high + self.side * out;
        self.base + (self.axis * self.ahead(ahead) + across * self.girth) * self.long
    }

    /// Une épaisseur, en mètres.
    fn thick(&self, part: f32) -> f32 {
        part * self.long * self.girth
    }

    fn between(&self, a: Knob, b: Knob, k: f32) -> Shape {
        Shape::cone(
            self.bone,
            self.at(a[0], a[1], 0.0),
            self.at(b[0], b[1], 0.0),
            (self.thick(a[2]), self.thick(b[2])),
            self.up,
            self.thick(k),
        )
    }

    /// La même forme de chaque côté.
    fn pair(&self, build: impl Fn(f32) -> Shape) -> Piece {
        (build(1.0), Some(build(-1.0)))
    }

    /// La pelle d'une salamandre.
    pub(crate) fn is_shovel(&self) -> bool {
        self.face.form == Form::Gape
    }

    /// Les mesures de cette bête : le museau de sa famille, plus ou moins épais.
    fn varied(&self) -> Spec {
        let mut spec = *self.spec;
        if self.face.form == Form::Plain && self.face.kind != HeadKind::Beak {
            let thick = 1.0 + 0.09 * self.face.turn[2];
            for knob in [&mut spec.bridge, &mut spec.nose, &mut spec.chin] {
                knob[2] *= thick;
            }
        }
        spec
    }

    /// La forme de l'os : de la nuque au crâne.
    pub fn skull(&self, blend: Blend) -> Shape {
        let s = self.spec;
        let mut skull = self.between([0.0, 0.0, 0.0], s.skull, 0.0);
        skull.radius_a = 0.94 * self.nape;
        let nape = if self.is_shovel() {
            oval(1.15, 0.7)
        } else {
            oval(0.92, 1.0)
        };
        skull.sections = [nape, oval(s.skull_width, s.flat)];
        skull.blend = blend;
        skull
    }

    /// Le bout du museau. Sous une trompe, il finit dans le premier maillon.
    fn snout(&self) -> Knob {
        let mut nose = self.spec.nose;
        if self.has_trunk() {
            nose[2] = 0.86 * self.tail / (self.long * self.girth);
        }
        nose
    }

    fn flesh(&self) -> Vec<Piece> {
        let s = &self.varied();
        let [bow, brawn, _] = self.face.turn;
        let brawn = 1.0 + 0.08 * brawn;
        // Une épaisseur nulle : cette tête n'a pas cette pièce.
        let mut pieces: Vec<Piece> = Vec::new();
        if s.poll[2] > 0.0 {
            let mut poll = self.between(s.poll, s.skull, 0.06);
            poll.sections = [oval(0.85 * s.skull_width, 1.0), oval(s.skull_width, 1.0)];
            pieces.push((poll, None));
        }
        // Le front descend du crâne à la racine du museau.
        let mut brow = self.between(s.skull, s.bridge, 0.06);
        brow.sections = [oval(s.skull_width, s.flat), oval(s.muzzle_width[0], s.flat)];
        pieces.push((brow, None));
        let mut muzzle = self.between(s.bridge, self.snout(), 0.05);
        muzzle.sections = s.muzzle_width.map(|w| oval(w, s.flat));
        let bend = self.up * (4.0 * self.thick(s.hump + 0.018 * bow));
        muzzle.bend = [bend, -bend].map(|b| b - muzzle.axis * b.dot(muzzle.axis));
        pieces.push((muzzle, None));
        if s.hook[1][2] > 0.0 {
            let mut hook = self.between(s.hook[0], s.hook[1], 0.02);
            hook.sections = [oval(s.muzzle_width[1], 1.0), oval(1.0, 1.0)];
            let bend = self.up * (2.2 * self.thick(s.hook[0][1] - s.hook[1][1]));
            hook.bend = [bend * 0.5, -bend * 0.5].map(|b| b - hook.axis * b.dot(hook.axis));
            pieces.push((hook, None));
        }
        // La mâchoire se raccorde court : le sillon qui reste est la ligne de la bouche.
        let mut jowl = s.jowl;
        jowl[2] *= brawn;
        let mut jaw = self.between(jowl, s.chin, 0.022);
        jaw.sections = s.jaw_width.map(|w| oval(w, s.flat));
        jaw.blend = Blend {
            base: self.thick(0.12),
            tip: self.thick(0.03),
            from: 0.0,
            to: 0.6 * jaw.length,
        };
        pieces.push((jaw, None));
        let [ahead, high, out, r] = s.cheek;
        let r = r * brawn;
        pieces.push(self.pair(|side| {
            // Le masséter, de la pommette à l'angle de la mâchoire.
            let top = self.at(ahead + 0.07, high + 0.6 * r, side * out);
            let low = self.at(ahead - 0.03, high - 0.4 * r, side * out * 0.85);
            let radii = (self.thick(0.7 * r), self.thick(r));
            let mut cheek = Shape::cone(self.bone, top, low, radii, self.axis, self.thick(0.09));
            cheek.sections = [oval(0.62, 1.0); 2];
            cheek
        }));
        let [out, r] = s.zygoma;
        pieces.push(self.pair(|side| {
            // L'arcade, de sous l'œil vers l'oreille.
            let eye = s.eye[0];
            let front = self.at(eye + 0.08, -0.02, side * out * 0.7);
            let back = self.at((eye - 0.22).max(0.1), 0.0, side * out);
            let radii = (self.thick(0.7 * r), self.thick(r));
            Shape::cone(self.bone, front, back, radii, self.up, self.thick(0.06))
        }));
        let [ahead, high, out, r] = s.lips;
        if r > 0.0 {
            pieces.push(self.pair(|side| {
                let back = self.at(ahead - 0.1, high + 0.01, side * out);
                let front = self.at(ahead, high, side * out);
                let radii = (self.thick(0.8 * r), self.thick(r));
                Shape::cone(self.bone, back, front, radii, self.up, self.thick(0.035))
            }));
        }
        let [ahead, high, r, wide] = s.pad;
        if r > 0.0 {
            let mut pad = self.between([ahead - 0.03, high, r], [ahead, high, r * 0.92], 0.02);
            pad.sections = [oval(wide, 1.0); 2];
            pieces.push((pad, None));
        }
        if self.is_star() {
            // Le disque d'où sortent les rayons, un bourrelet autour de la bouche.
            let end = self.base + self.axis * self.long;
            let (from, to) = (
                end - self.axis * (0.6 * self.tail),
                end + self.axis * (0.35 * self.tail),
            );
            let radii = (1.05 * self.tail, 1.2 * self.tail);
            let mut disc = Shape::cone(self.bone, from, to, radii, self.up, 0.4 * self.tail);
            disc.sections = [oval(1.05, 1.0); 2];
            pieces.push((disc, None));
        }
        pieces
    }

    /// Le rayon du globe : celui de la recette, ramené à ce que cette famille porte.
    pub fn eye_radius(&self) -> f32 {
        let mean = self.spec.eye[4] * self.long;
        self.face
            .eye
            .map_or(mean, |(.., r)| r.clamp(0.85 * mean, 1.35 * mean))
    }

    /// Où l'œil se cherche : départ, direction, rayon du globe.
    pub fn eye(&self) -> (Vec3, Vec3, f32) {
        let [mean, out, high, forward, _] = self.spec.eye;
        // De côté, l'œil suit la recette ; vers l'avant, la famille.
        let (high, out) = match self.face.eye {
            Some((_, turn, _)) => (turn.cos(), turn.sin()),
            None => (high, out),
        };
        let way = self.side * out + self.up * high + self.axis * forward;
        let way = way.normalize();
        // Assez près de la peau pour que la recherche du maillage l'atteigne, sur une tête large aussi.
        let deep = self.thick(0.55 * self.spec.skull[2] * self.spec.flat);
        let apart = if self.is_shovel() { FLAT_APART[0] } else { 0.0 };
        let from = self.at(mean, 0.0, apart) + way * deep - self.axis * (forward * deep);
        (from, way, self.eye_radius())
    }

    /// La chair de la tête, sans les creux.
    fn solid(&self, pieces: &[Piece]) -> Field {
        let mut whole = vec![(self.skull(Blend::constant(self.thick(0.05))), None)];
        whole.extend(pieces.iter().copied());
        if let Some(link) = self.link {
            let radii = (link.radius, link.radius);
            let tip = Shape::cone(link.bone, link.head, link.tail, radii, self.up, 0.01);
            whole.push((tip, None));
        }
        for cheek in &self.cheeks {
            let radii = (1.4 * cheek.radius, cheek.radius);
            let k = 0.9 * cheek.radius;
            let mut lobe = Shape::cone(cheek.bone, cheek.head, cheek.tail, radii, self.up, k);
            self.dress_cheek(&mut lobe);
            whole.push((lobe, None));
        }
        Field::new(&whole, 0.0)
    }

    /// La peau de la tête le long d'un rayon.
    fn skin(&self, solid: &Field, from: Vec3, way: Vec3) -> Vec3 {
        let step = 0.01 * self.long;
        // Une pelle est bien plus large que longue.
        let reach = if self.is_shovel() { 1.5 } else { 0.7 } * self.long;
        let mut out = 0.0;
        while out < reach && solid.value(from + way * out) < 0.0 {
            out += step;
        }
        let (mut lo, mut hi) = (out - step, out);
        for _ in 0..12 {
            let middle = 0.5 * (lo + hi);
            if solid.value(from + way * middle) < 0.0 {
                lo = middle;
            } else {
                hi = middle;
            }
        }
        from + way * hi
    }

    /// Une forme et son reflet de l'autre côté du plan médian.
    fn both(&self, shape: Shape) -> Piece {
        let mirrored = |v: Vec3| v - self.side * (2.0 * v.dot(self.side));
        let mut other = shape;
        other.start = self.base + mirrored(shape.start - self.base);
        other.axis = mirrored(shape.axis);
        other.up = mirrored(shape.up);
        other.bend = shape.bend.map(mirrored);
        (shape, Some(other))
    }

    /// Tout ce qui s'ajoute au crâne, puis ce qui s'y creuse. `finest` : la plus petite forme que la grille
    /// voit ; une narine ne descend pas au-dessous.
    pub fn pieces(&self, finest: f32) -> Vec<Piece> {
        let mut pieces = self.flesh();
        let solid = self.solid(&pieces);
        // L'œil d'une salamandre est à fleur de peau : ni orbite, ni arcade.
        if !self.face.blind && self.face.form != Form::Gape {
            self.set_orbit(&solid, &mut pieces);
        }
        if self.is_star() {
            // Une bouche ronde au milieu des rayons, comme celle d'une lamproie.
            let end = self.base + self.axis * self.long;
            // Un museau à dix rayons est fin : une bouche profonde en percerait la paroi.
            let (deep, wide) = if self.rays > MOST_RAYS {
                (-0.12, 0.36)
            } else {
                (0.1, 0.45)
            };
            let (from, to) = (
                end - self.axis * (deep * self.tail),
                end + self.axis * (2.0 * self.tail),
            );
            let radii = (wide * self.tail, 1.1 * self.tail);
            let mut hole = Shape::cone(self.bone, from, to, radii, self.up, 0.25 * self.tail);
            hole.carve = true;
            pieces.push((hole, None));
            return pieces;
        }
        let (nostril, r) = self.nostril_on(&solid);
        let r = r.max((2.6 * finest).min(self.widest_nostril() * r));
        let bone = self.link.map_or(self.bone, |link| link.bone);
        let inner = nostril - self.axis * (0.6 * r);
        let outer = nostril + self.axis * (0.7 * r) + self.side * (0.7 * r);
        let mut hole = Shape::cone(bone, inner, outer, (0.8 * r, r), self.up, 0.5 * r);
        hole.sections = [oval(0.8, 1.3); 2];
        hole.carve = true;
        pieces.push(self.both(hole));
        if self.is_shovel() {
            pieces.extend(self.furrow(&solid, finest));
            return pieces;
        }
        // La fente suit la peau, de la commissure au milieu de la lèvre.
        let path = self.lips(&solid);
        let last = (path.len() - 1) as f32;
        for (k, ends) in path.windows(2).enumerate() {
            let wide = |k: usize| self.thick(self.spec.slit) * (0.7 + 0.3 * k as f32 / last);
            let radii = (wide(k), wide(k + 1));
            let mut slit = Shape::cone(self.bone, ends[0], ends[1], radii, self.up, 0.8 * radii.1);
            slit.carve = true;
            pieces.push(self.both(slit));
        }
        pieces
    }

    /// La bouche fermée d'une salamandre : un sillon peu profond, plus large que la maille, qui s'efface avant
    /// les coins.
    fn furrow(&self, solid: &Field, finest: f32) -> Vec<Piece> {
        const STEPS: usize = 9;
        let [corner, lip] = self.spec.mouth;
        let r = self
            .thick(self.spec.slit)
            .max(4.5 * finest.min(self.thick(0.015)));
        let from = self.at(corner[0], lip[1], 0.0);
        let path: Vec<Vec3> = (0..STEPS)
            .map(|k| {
                // De 80° sur le côté au plan médian.
                let part = 1.0 - k as f32 / (STEPS - 1) as f32;
                let (sin, cos) = (1.4 * part).sin_cos();
                let way = self.side * sin + self.axis * cos;
                // Le creux sort de la peau en approchant du coin.
                let out = 0.72 + 0.85 * (part * part);
                self.skin(solid, from, way) + way * (out * r)
            })
            .collect();
        (path.windows(2))
            .map(|ends| {
                let mut slit = Shape::cone(self.bone, ends[0], ends[1], (r, r), self.up, 0.7 * r);
                slit.carve = true;
                self.both(slit)
            })
            .collect()
    }

    /// L'orbite et son arcade.
    fn set_orbit(&self, solid: &Field, pieces: &mut Vec<Piece>) {
        let (from, way, r) = self.eye();
        let hit = self.skin(solid, from, way);
        // L'arcade sourcilière, un toit au-dessus de l'orbite, de l'avant vers la tempe.
        let roof = self.spec.brow * r;
        let over = hit + self.up * (1.15 * r) - way * (0.35 * r);
        let (a, b) = (
            over + self.axis * (0.9 * r) - self.up * (0.15 * r),
            over - self.axis * (1.5 * r) - self.up * (0.2 * r),
        );
        let brow = Shape::cone(self.bone, a, b, (roof, 0.85 * roof), self.up, 1.1 * r);
        pieces.push(self.both(brow));
        // L'orbite, une coupe large et peu profonde : le globe y affleure, sous l'arcade.
        let (inner, outer) = (hit + way * (0.9 * r), hit + way * (1.6 * r));
        let radii = (1.3 * r, 1.5 * r);
        let mut orbit = Shape::cone(self.bone, inner, outer, radii, self.up, 0.9 * r);
        orbit.carve = true;
        pieces.push(self.both(orbit));
    }

    /// La ligne de la bouche sur le flanc gauche, de la commissure au plan médian.
    fn lips(&self, solid: &Field) -> Vec<Vec3> {
        const STEPS: usize = 5;
        let [corner, lip] = self.spec.mouth;
        let mut path: Vec<Vec3> = (0..STEPS)
            .map(|k| {
                let s = 0.94 * k as f32 / (STEPS - 1) as f32;
                let part = |i: usize| corner[i] + (lip[i] - corner[i]) * s;
                self.skin(solid, self.at(part(0), part(1), 0.0), self.side)
            })
            .collect();
        if self.has_trunk() || self.spec.hook[1][2] > 0.0 {
            // La trompe ou le crochet du bec couvre le milieu de la lèvre.
            return path;
        }
        // Le bout du museau, vu de face.
        let from = self.at(lip[0] - 0.2, lip[1], 0.0);
        path.push(self.skin(solid, from, self.axis));
        path
    }

    fn nostril_on(&self, solid: &Field) -> (Vec3, f32) {
        let [ahead, high, turn, r] = self.spec.nostril;
        if let Some(link) = self.link {
            let way = (link.tail - link.head).normalize_or(self.axis);
            let up = (self.up - way * way.dot(self.up)).normalize_or(self.up);
            let out = (way * 0.8 + self.side * 0.45 + up * 0.35).normalize();
            return (link.tail + out * link.radius, 0.2 * link.radius);
        }
        let mut way = self.axis * turn.cos() + self.side * turn.sin();
        if self.is_shovel() {
            // Sur le dessus du bout, loin de la lèvre.
            way = (way + self.up * 0.6).normalize();
        }
        let apart = if self.is_shovel() { FLAT_APART[1] } else { 0.0 };
        let from = self.at(ahead - 0.1, high, apart);
        (self.skin(solid, from, way), r * self.long * self.girth)
    }

    /// De combien une narine grossit au plus pour que la grille la montre. Au bout d'une trompe, d'un bec de
    /// tortue ou d'une lèvre plate, elle mordrait le bord.
    fn widest_nostril(&self) -> f32 {
        let stub = self.nape > STUBBY * self.long && self.face.kind == HeadKind::Beak;
        match self.face.form {
            Form::Plain if !stub => 2.5,
            Form::Gape => 1.4,
            _ => 1.0,
        }
    }

    /// Un naseau, à gauche : son centre sur la peau et son rayon.
    pub fn nostril(&self) -> (Vec3, f32) {
        self.nostril_on(&self.solid(&self.flesh()))
    }

    /// La bouche : la lèvre du bout, puis la commissure, dans le plan médian.
    pub fn mouth(&self) -> [Vec3; 2] {
        let [corner, lip] = self.spec.mouth;
        [lip, corner].map(|p| self.at(p[0], p[1], 0.0))
    }

    /// Où pousseront oreilles et cornes : le haut du crâne, à gauche, et la direction de la peau.
    pub fn crown(&self) -> (Vec3, Vec3) {
        let [ahead, high, r] = self.spec.skull;
        let way = (self.up * 0.75 + self.side * 0.6 - self.axis * 0.25).normalize();
        let centre = self.at(ahead - 0.03, high, 0.0);
        (centre + way * self.thick(0.95 * r), way)
    }

    /// Un maillon de trompe : rond, sans le museau ni le creux d'une tête ordinaire.
    pub(crate) fn dress_link(&self, shape: &mut Shape) {
        shape.sections = [oval(0.96, 1.0); 2];
        shape.muscles = Default::default();
    }

    /// Une joue de salamandre : couchée, pour que la tête reste plate.
    pub(crate) fn dress_cheek(&self, shape: &mut Shape) {
        shape.up = (self.up - shape.axis * self.up.dot(shape.axis))
            .try_normalize()
            .unwrap_or(shape.up);
        shape.sections = [oval(1.0, 0.5); 2];
    }

    /// Le cou s'aplatit en approchant d'une tête en pelle.
    pub(crate) fn dress_neck(&self, shape: &mut Shape) {
        shape.sections[1] = oval(1.15, 0.7);
    }

    /// Un rayon de l'étoile : la même longueur d'os, une base charnue fondue dans le disque, un bout
    /// rond.
    pub(crate) fn dress_ray(&self, shape: &mut Shape) {
        if self.rays > MOST_RAYS && !self.spread(shape) {
            // Noyé dans le disque.
            shape.length = 0.1 * self.tail;
            (shape.radius_a, shape.radius_b) = (0.3 * self.tail, 0.3 * self.tail);
            return;
        }
        shape.radius_a = 0.42 * self.tail;
        shape.radius_b = 0.19 * self.tail;
        shape.sections = [oval(1.0, 0.85); 2];
        shape.blend = Blend {
            base: 0.45 * self.tail,
            tip: 0.06 * self.tail,
            from: 0.7 * self.tail,
            to: 1.6 * self.tail,
        };
    }

    /// Dix rayons se touchent à la base et la peau s'y déchire : on en montre six, également écartés. Faux
    /// pour les deux paires de trop.
    fn spread(&self, shape: &mut Shape) -> bool {
        let (up, side) = (shape.axis.dot(self.up), shape.axis.dot(self.side));
        let turn = side.abs().atan2(up);
        let away = turn - std::f32::consts::FRAC_PI_2;
        if (0.3..0.95).contains(&away.abs()) {
            return false;
        }
        // 18, 90 et 162 degrés deviennent 30, 90 et 150.
        let goal = std::f32::consts::FRAC_PI_2 + away * 5.0 / 6.0;
        let flat = up.hypot(side);
        let along = shape.axis.dot(self.axis);
        shape.axis = self.axis * along
            + self.up * (flat * goal.cos())
            + self.side * (flat * goal.sin() * side.signum());
        shape.up = (shape.up - shape.axis * shape.up.dot(shape.axis))
            .try_normalize()
            .unwrap_or_else(|| shape.axis.any_orthonormal_vector());
        true
    }
}
