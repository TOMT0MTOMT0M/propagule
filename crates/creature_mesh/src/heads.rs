//! Les têtes : ce que le régime et le corps font du dernier os de l'axe.
//!
//! Cinq familles de crânes ([`measures`]) : crâne, chanfrein, museau, mâchoire et joue. Six repères durs se
//! lisent à travers la peau ([`Marks`]) : arcade, pommette, angle de la mâchoire, chanfrein, nuque, articulation
//! de la mâchoire. L'œil est logé sous l'arcade, la lèvre du haut recouvre celle du bas, un bec est une gaine.
//! Une tête se décrit dans son propre repère, en parts de sa longueur.
//! Règles : `docs/systemes/creatures-chair.md`.
//!
//! La recette n'écrit pas la famille : [`Face::read`] la lit sur le corps, à des valeurs que la croissance
//! ne change pas. Sans régime écrit, un corps garde la tête d'avant. Ni oreilles ni cornes ici : leur place
//! est derrière l'œil, sur le haut du crâne ([`Head::crown`]).

mod bite;
mod measures;

use crate::anatomy::Piece;
use crate::field::{Blend, Field, Section, Shape};
use crate::skeleton::Bone;
use creature_core::head::{main_eye, HeadGene, HeadType};
use creature_core::tissue::Foot;
use creature_core::{Body, Diet, PartKind, Recipe, SegmentKind, Side};
use fast_surface_nets::glam::Vec3;
use measures::{
    Bill, Knob, Spec, Tip, BEAKS, FLYING_FOX, GAPE, GNAWS, LONGS, RAPTORS, SHORTS, STAR, STUB,
    TALLS, TRUNK, TUBES,
};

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
    /// Le rayon du globe, en mètres, que veut la masse du corps. Absent sur une tête de banc.
    pub globe: Option<f32>,
    /// Le rayon du globe que la recette écrit, en mètres, sur une tête au type écrit : le maillage et les
    /// sens lisent le même nombre.
    pub orb: Option<f32>,
    /// Le type vient de la recette, pas de la forme de l'os.
    pub written: bool,
    /// Ce qui distingue deux têtes d'une même famille, de -1 à 1 : profil du chanfrein, force de la mâchoire,
    /// longueur du bec ou épaisseur du museau, hauteur du crâne, chute du nez.
    pub turn: [f32; 5],
    /// Le type dans sa famille, au modulo près : cheval, bélier, élan. C'est lui qui fait la silhouette ; `turn`
    /// ne fait que la nuancer.
    pub mould: u8,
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
            globe: None,
            orb: None,
            written: false,
            turn: [0.0; 5],
            mould: 0,
        }
    }

    /// Un type de cette famille, chez un carné ou un brouteur.
    pub fn typed(kind: HeadKind, hooked: bool, mould: u8) -> Self {
        Self {
            hooked,
            mould,
            ..Self::plain(kind)
        }
    }

    /// Les types entre lesquels cette tête ordinaire est tirée.
    fn moulds(&self) -> &'static [Spec] {
        match self.kind {
            HeadKind::Short if !self.hooked => &GNAWS,
            HeadKind::Short => &SHORTS,
            HeadKind::Long => &LONGS,
            HeadKind::Tube => &TUBES,
            HeadKind::Tall => &TALLS,
            HeadKind::Beak if self.hooked => &RAPTORS,
            HeadKind::Beak => &BEAKS,
        }
    }

    /// Le renard d'une recette est une roussette ; la faune, qui n'écrit pas son type, garde le sien.
    fn is_flying_fox(&self) -> bool {
        self.written && self.kind == HeadKind::Long && self.mould == FOX
    }

    /// Ce que la fente de la bouche descend sous sa corde en son milieu, en part de sa longueur : les coins
    /// remontent. Nul : droite.
    pub fn smile(&self) -> f32 {
        if self.is_flying_fox() {
            SMILE
        } else {
            0.0
        }
    }

    /// Les mesures de cette tête ordinaire.
    fn spec(&self) -> &'static Spec {
        if self.is_flying_fox() {
            return &FLYING_FOX;
        }
        &self.moulds()[usize::from(self.mould % self.types())]
    }

    /// Combien de types a cette famille.
    pub fn types(&self) -> u8 {
        self.moulds().len() as u8
    }

    /// La tête que la recette écrit. Le type et la nuance font tout le profil : ni les yeux, ni la pente de
    /// l'os, ni le nombre de pattes n'y touchent. Seul l'avant (une étoile) se lit encore sur le corps.
    pub(crate) fn written(recipe: &Recipe, gene: HeadGene, bones: &[Bone]) -> Option<Self> {
        let tip = tip_of(bones)?;
        let (_, form) = crown_of(recipe, bones, tip);
        let (kind, hooked, mould) = match gene.kind {
            HeadType::Hare => (HeadKind::Short, false, 0),
            HeadType::Marmot => (HeadKind::Short, false, 1),
            HeadType::Gerbil => (HeadKind::Short, false, 2),
            HeadType::Draught => (HeadKind::Tall, false, 0),
            HeadType::Courser => (HeadKind::Tall, false, 1),
            HeadType::Ram => (HeadKind::Tall, false, 2),
            HeadType::Moose => (HeadKind::Tall, false, 3),
            HeadType::Gazelle => (HeadKind::Tall, false, 4),
            HeadType::Ox => (HeadKind::Tall, false, 5),
            HeadType::Cat => (HeadKind::Short, true, 0),
            HeadType::Bear => (HeadKind::Short, true, 1),
            HeadType::Hyena => (HeadKind::Short, true, 2),
            HeadType::Badger => (HeadKind::Short, true, 3),
            HeadType::Wolf => (HeadKind::Long, true, 0),
            HeadType::Hound => (HeadKind::Long, true, 1),
            HeadType::Fox => (HeadKind::Long, true, FOX),
            HeadType::Monitor => (HeadKind::Long, true, 3),
        };
        let mut mark = 0x9E37_u32 ^ u32::from(gene.nuance);
        let mut next = || {
            mark = mark.wrapping_mul(0x0100_0193);
            mark ^= mark >> 15;
            ((mark >> 8) & 0xFF) as f32 / 127.5 - 1.0
        };
        let turn = match gene.nuance {
            0 => [0.0; 5],
            _ => std::array::from_fn(|_| next()),
        };
        let main = main_eye(recipe);
        let eyed = recipe.parts().iter().any(|p| p.kind == PartKind::Eye);
        Some(Self {
            // Une trompe ou une collerette ne s'écrit pas encore : leurs os gardent leur chair.
            form: if form == Form::Star {
                form
            } else {
                Form::Plain
            },
            blind: eyed && main.is_none(),
            written: true,
            orb: main.map(|i| f32::from(recipe.parts()[i].size) * 0.0005),
            turn,
            ..Self::typed(kind, hooked, mould)
        })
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
            globe: Some(globe_of(Body::of(recipe).mass_g)),
            orb: None,
            written: false,
            turn: [part(8), part(20), part(14), part(0), part(24)],
            mould: (mark / MOULDS % 60) as u8,
        })
    }
}

impl From<HeadKind> for Face {
    fn from(kind: HeadKind) -> Self {
        Self::plain(kind)
    }
}

/// Le rayon du globe d'un mammifère de cette masse, en mètres : longueur du globe 14,7·M^0,16 mm, droite passant
/// par le lapin et le cheval (`anatomie-mammiferes`, étude du 31/12, § 2.3).
fn globe_of(mass_g: u64) -> f32 {
    0.5 * 0.0147 * (mass_g as f32 * 0.001).powf(0.16)
}

/// De combien le sommet du crâne dépasse la nuque, en parts de la tête.
const CLEAR: f32 = 0.03;

/// Rayon du plus petit globe qui se voit encore à quinze mètres, en mètres : trois points de haut sur 1080 lignes,
/// pour un champ de 60°. `MOST_EYE` passe devant sur une petite tête.
const SEEN_EYE: f32 = 0.023;

/// Le regard le plus haut d'une tête sans trompe ni pelle, en radians depuis la verticale.
const HIGHEST_EYE: f32 = 0.85;

/// Le plus gros globe, en part du rayon du crâne : au-delà, une tête fine n'est plus que deux yeux.
const MOST_EYE: f32 = 0.4;

/// Le plus gros œil que la joue et la pommette suivent, en part de l'œil normal : plus gros, elles passeraient sous un
/// crâne étroit et y feraient une bosse. À régler.
const CHEEK_EYE: f32 = 1.35;
/// Le rayon de l'orbite à fleur de peau, en rayons de l'œil.
const OPEN: f32 = 1.15;

/// Le creux d'un profil sous sa corde, au plus, en parts de la tête.
const DISH: f32 = 0.004;

/// Flèche d'un chanfrein bombé, en part de la longueur du museau, au plus.
const MOST_BOW: f32 = 0.2;

/// Le tirage du type. Choisi pour que les bêtes hautes de la planche (S01, S04, S08, S12, S41, S42) aient chacune
/// le leur et que S42 garde sa tête : le changer redistribue les types de toutes les espèces.
const MOULDS: u32 = 3101;
/// Rang du renard parmi les museaux longs.
const FOX: u8 = 2;
const SMILE: f32 = 0.045;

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

/// Où la lèvre se cherche sur le flanc, de la commissure au bout.
const FLANK: [f32; 5] = [0.0, 0.22, 0.44, 0.66, 0.86];
/// Rayons montrés d'une étoile, au plus.
const MOST_RAYS: usize = 8;
/// Écart au plan médian des yeux et des narines d'une tête en pelle.
const FLAT_APART: [f32; 2] = [0.26, 0.2];

/// Un maillon de trompe, au repos.
/// Les trois nez mous : la longue trompe ridée ne revient qu'une fois sur quatre.
#[derive(Clone, Copy, PartialEq, Eq)]
enum Proboscis {
    Long,
    Tapir,
    Saiga,
}

#[derive(Clone, Copy)]
struct Link {
    bone: usize,
    head: Vec3,
    tail: Vec3,
    /// Au départ, puis au bout.
    first: f32,
    radius: f32,
}

/// Les repères durs d'un crâne, à gauche, en mètres : ce que la peau doit laisser lire.
#[derive(Clone, Copy, Debug)]
pub struct Marks {
    /// La crête de l'arcade, au-dessus du globe.
    pub brow: Vec3,
    /// Le milieu de la pommette.
    pub cheekbone: Vec3,
    /// L'articulation de la mâchoire, où la pommette finit : l'oreille est derrière.
    pub joint: Vec3,
    /// L'angle de la mâchoire.
    pub jaw: Vec3,
    /// La commissure de la bouche.
    pub corner: Vec3,
    /// Le sommet du crâne en arrière, au-dessus de l'attache du cou.
    pub poll: Vec3,
}

/// L'œil sur la peau : sa place, le regard, la peau vers le haut et vers l'avant, le rayon du globe, puis
/// l'échelle des os autour. Un gros crâne a une grosse arcade, même autour d'un petit œil.
struct Seat {
    hit: Vec3,
    way: Vec3,
    up: Vec3,
    ahead: Vec3,
    r: f32,
    e: f32,
    /// Le rayon que suivent la joue et la pommette.
    c: f32,
}

/// Une tête posée sur son os.
pub struct Head {
    face: Face,
    /// Les mesures de cette bête : celles de sa famille, à ses variations près.
    spec: Spec,
    bone: usize,
    base: Vec3,
    axis: Vec3,
    up: Vec3,
    side: Vec3,
    long: f32,
    /// Une tête de tortue, presque aussi haute que longue.
    stub: bool,
    /// Ce que la nuque ajoute ou retire à la hauteur et à la largeur.
    girth: f32,
    /// Ce qui remonte le crâne au-dessus de la nuque, et s'efface vers elle et vers le bout.
    lift: f32,
    nape: f32,
    tail: f32,
    /// D'où vient le cou, depuis la nuque.
    neck: Option<Vec3>,
    /// Les maillons d'une trompe, de la lèvre au bout.
    links: Vec<Link>,
    /// Les rayons d'une étoile, des deux côtés.
    rays: usize,
    /// Les joues d'une salamandre : elles débordent du crâne.
    cheeks: Vec<Link>,
}

/// Les mesures de cette bête. Deux têtes d'une même famille se distinguent en silhouette : chanfrein, mâchoire,
/// museau, hauteur du crâne, chute du nez. Aucun repère ne bouge le long de la tête.
fn varied(family: &Spec, face: &Face, stub: bool) -> Spec {
    let mut s = *family;
    let [bow, brawn, thick, dome, drop] = face.turn;
    if face.form == Form::Gape {
        return s;
    }
    s.jowl[2] *= 1.0 + 0.12 * brawn;
    s.angle[3] *= 1.0 + 0.2 * brawn;
    s.angle[1] -= 0.018 * brawn;
    s.cheek[3] *= 1.0 + 0.14 * brawn;
    s.zygoma[2] += 0.012 * brawn;
    s.skull[1] += 0.028 * dome;
    s.poll[1] += 0.012 * dome;
    if let Some(bill) = &mut s.bill {
        bill.arch += 0.018 * bow;
        let fall = if stub { 0.015 } else { 0.02 } * drop;
        for knob in [&mut bill.upper[1], &mut bill.lower[1], &mut bill.hook] {
            knob[1] -= fall;
        }
        s.mouth[1][1] -= fall;
        bill.upper[0][2] *= 1.0 + 0.1 * thick;
        return s;
    }
    s.hump += 0.028 * bow;
    for knob in [&mut s.bridge, &mut s.nose, &mut s.chin] {
        knob[2] *= 1.0 + 0.13 * thick;
    }
    if face.form == Form::Plain {
        let fall = 0.03 * drop;
        for high in [&mut s.nose[1], &mut s.chin[1], &mut s.pad[1]] {
            *high -= fall;
        }
        s.nostril[1] -= fall;
        s.tip = s.tip.fallen(fall);
        s.mouth[1][1] -= fall;
        s.mouth[0][1] -= 0.4 * fall;
    }
    s
}

/// Le profil sans creux marqué : la racine du museau ou du bec ne descend pas de plus de [`DISH`] sous la corde qui
/// va du front au bout, ni celle de la mandibule au-dessus de la corde qui va de la mâchoire à sa pointe.
fn smooth(s: &mut Spec) {
    let fill = |knob: &mut Knob, from: [f32; 2], to: [f32; 2], way: f32, dish: f32| {
        let part = (knob[0] - from[0]) / (to[0] - from[0]);
        let chord = from[1] + (to[1] - from[1]) * part;
        let lack = way * chord - dish - (way * knob[1] + knob[2]);
        if lack > 0.0 {
            knob[1] += way * 0.5 * lack;
            knob[2] += 0.5 * lack;
        }
    };
    let top = |k: &Knob| [k[0], k[1] + k[2]];
    let low = |k: &Knob| [k[0], k[1] - k[2]];
    let front = top(&s.skull);
    let Some(bill) = &mut s.bill else {
        s.hump = s.hump.max(-0.4 * DISH);
        fill(&mut s.bridge, front, top(&s.nose), 1.0, DISH);
        return;
    };
    let tip = top(&bill.upper[1]);
    fill(&mut s.bridge, front, tip, 1.0, 0.7 * DISH);
    fill(&mut bill.upper[0], front, tip, 1.0, 0.7 * DISH);
    let (jaw, point) = (low(&s.jowl), low(&bill.lower[1]));
    fill(&mut bill.lower[0], jaw, point, -1.0, 0.0);
}

/// De combien enfoncer un creux pour qu'il ait cette profondeur, au plus un quart de son raccord : le raccord
/// creuse déjà la peau à lui seul.
fn sunk(deep: f32, k: f32) -> f32 {
    k * ((4.0 * deep / k).clamp(0.0, 1.0).sqrt() - 1.0)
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
        let bone_long = b.length();
        let axis = (b.tail - b.head).try_normalize()?;
        let nape = b.radius_head;
        let fits = match face.form {
            Form::Plain | Form::Frill => {
                bone_long > 1.9 * nape && nape > 0.14 * bone_long && b.radius_tail < 0.76 * nape
            }
            Form::Trunk | Form::Star => bone_long > 1.6 * nape && b.radius_tail < 0.85 * nape,
            Form::Gape => bone_long > 1.2 * nape,
        };
        // Un mât se dresse ; une trompe peut plonger.
        let steep = if face.form == Form::Trunk { 0.94 } else { 0.85 };
        if !fits || axis.y.abs() > steep {
            return None;
        }
        let up = (Vec3::Y - axis * axis.y).try_normalize()?;
        let spec = match (face.form, face.kind) {
            (Form::Trunk, _) => &TRUNK,
            // Un type écrit garde son crâne sous ses rayons.
            (Form::Star, _) if !face.written => &STAR,
            (Form::Gape, _) => &GAPE,
            (Form::Frill, _) => &STUB,
            (Form::Plain, HeadKind::Beak) if nape > STUBBY * bone_long => &STUB,
            (Form::Plain | Form::Star, _) => face.spec(),
        };
        let stub = nape > STUBBY * bone_long;
        let long = bone_long * spec.reach;
        let girth = (nape / (spec.nape * bone_long)).clamp(0.85, 1.3) * spec.bulk / spec.reach;
        let mut own = varied(spec, &face, stub);
        // Une tête fine ou plate monte vers la nuque : son sommet reste plus haut que l'attache du cou.
        let mut lift = 0.0;
        if face.form == Form::Plain && !stub {
            smooth(&mut own);
            let lack = (nape / long + CLEAR) / girth - own.skull[1] - own.skull[2];
            lift = lack.max(0.0);
        }
        if own.bill.is_none() && matches!(face.form, Form::Plain | Form::Frill) {
            // Un nez mince ou tombant va quand même jusqu'au bout de l'os.
            let [ahead, high, r] = own.nose;
            let reach = girth * (r * r - high * high).max(0.0).sqrt();
            own.nose[0] = ahead.max(1.015 - reach);
        }
        Some(Self {
            face,
            spec: own,
            bone,
            base: b.head,
            axis,
            up,
            side: up.cross(axis),
            long,
            stub,
            girth,
            lift,
            nape,
            tail: b.radius_tail,
            neck: None,
            links: Vec::new(),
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
        head.neck = above(bone)
            .filter(|p| bones[*p].kind == SegmentKind::Axis)
            .and_then(|p| (bones[p].head - bones[p].tail).try_normalize());
        head.rays = bones.iter().filter(|b| b.parent == Some(bone)).count();
        let link = |i: usize| Link {
            bone: i,
            head: bones[i].head,
            tail: bones[i].tail,
            first: bones[i].radius_head,
            radius: bones[i].radius_tail,
        };
        match face.form {
            Form::Trunk => {
                head.links = above(tip).into_iter().chain([tip]).map(link).collect();
                head.shape_trunk();
            }
            Form::Gape => {
                let grown = (0..bones.len()).filter(|i| bones[*i].parent == Some(bone));
                head.cheeks = grown.map(link).collect();
            }
            _ => {}
        }
        Some(head)
    }

    fn proboscis(&self) -> Proboscis {
        match self.face.mould {
            0..15 => Proboscis::Long,
            15..38 => Proboscis::Tapir,
            _ => Proboscis::Saiga,
        }
    }

    /// Trois trompes : la chair s'arrête avant le bout des os chez les deux courtes.
    fn shape_trunk(&mut self) {
        let kind = self.proboscis();
        let (axis, up) = (self.axis, self.up);
        let [near, far] = self.links.as_mut_slice() else {
            return;
        };
        let (span, r) = (near.tail - near.head, near.first);
        let long = span.length();
        let (first, second) = match kind {
            Proboscis::Long => {
                far.tail += (far.tail - far.head) * 0.2;
                far.radius *= 0.85;
                return;
            }
            // Court et charnu, à peine tombant.
            Proboscis::Tapir => (
                (span * 0.45, 0.8 * r),
                ((axis * 0.8 - up * 0.6) * (0.28 * long), 0.62 * r),
            ),
            // Une cloche gonflée, qui tombe devant la bouche.
            Proboscis::Saiga => (
                (span * 0.5, 1.16 * r),
                ((axis * 0.42 - up * 0.9) * (0.42 * long), 0.92 * r),
            ),
        };
        if kind == Proboscis::Saiga {
            // Le nez enfle dès le front : mince à sa racine, il finirait en massue.
            near.first = 1.12 * r;
        }
        (near.tail, near.radius) = (near.head + first.0, first.1);
        (far.head, far.first) = (near.tail, near.radius);
        (far.tail, far.radius) = (far.head + second.0, second.1);
    }

    pub(crate) fn bone(&self) -> usize {
        self.bone
    }

    /// La recette a écrit ce type de tête.
    pub(crate) fn is_written(&self) -> bool {
        self.face.written
    }

    /// Des rayons charnus sortent du bout.
    pub(crate) fn is_star(&self) -> bool {
        self.face.form == Form::Star
    }

    /// Le museau finit au bout d'une trompe : son dernier maillon n'est pas une tête.
    pub(crate) fn has_trunk(&self) -> bool {
        !self.links.is_empty()
    }

    /// Où l'œil se montre le long de la tête : la place de la famille, nuancée par celle de la recette.
    fn eye_ahead(&self) -> f32 {
        let written = self.face.eye.map_or(MEAN_EYE, |(t, ..)| t);
        self.spec.eye[0] + (0.4 * (written - MEAN_EYE)).clamp(-0.05, 0.05)
    }

    /// Une avancée des mesures, calée sur l'œil. Un bec d'oiseau est plus ou moins long.
    fn ahead(&self, part: f32) -> f32 {
        let (mean, t) = (self.spec.eye[0], self.eye_ahead());
        let bird = self.face.form == Form::Plain && self.face.kind == HeadKind::Beak && !self.stub;
        if bird && part > 0.5 {
            let long = 0.185 + 0.095 * self.face.turn[2];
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
        let crown = self.spec.skull[0];
        let rise = (ahead / crown).min((1.0 - ahead) / (1.0 - crown));
        let high = high + self.lift * rise.clamp(0.0, 1.0);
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

    /// Des paupières fines, presque à fleur de peau, au lieu d'un capuchon posé dans une orbite creuse.
    pub(crate) fn has_thin_lids(&self) -> bool {
        self.face.is_flying_fox()
    }

    /// La forme de l'os : de la nuque au crâne.
    pub fn skull(&self, blend: Blend) -> Shape {
        let s = &self.spec;
        let mut skull = self.between([0.0, 0.0, 0.0], s.skull, 0.0);
        // Sous une roussette, la nuque est mince : le crâne redescend d'une seule courbe jusqu'au cou.
        let hold = if self.face.is_flying_fox() { 0.7 } else { 0.94 };
        skull.radius_a = hold * self.nape;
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
            let swell = if self.proboscis() == Proboscis::Saiga {
                1.1
            } else {
                0.86
            };
            nose[2] = swell * self.tail / (self.long * self.girth);
        }
        nose
    }

    /// Une forme qui se courbe vers le haut, de `high` en son milieu. La hauteur suit la largeur de la tête, pas sa
    /// longueur : sur une tête courte et large, l'arc se replierait en marche au milieu du museau.
    fn bowed(&self, shape: &mut Shape, high: f32) {
        let bend = self.up * (4.0 * self.thick(high).min(MOST_BOW * shape.length));
        shape.bend = [bend, -bend].map(|b| b - shape.axis * b.dot(shape.axis));
    }

    fn flesh(&self) -> Vec<Piece> {
        let s = &self.spec;
        // Une épaisseur nulle : cette tête n'a pas cette pièce.
        let mut pieces: Vec<Piece> = Vec::new();
        if s.poll[2] > 0.0 {
            let mut poll = self.between(s.poll, s.skull, 0.05);
            poll.sections = [oval(0.85 * s.skull_width, 1.0), oval(s.skull_width, 1.0)];
            pieces.push((poll, None));
        }
        // Le front descend du crâne à la racine du museau.
        let mut front = self.between(s.skull, s.bridge, 0.05);
        front.sections = [oval(s.skull_width, s.flat), oval(s.muzzle_width[0], s.flat)];
        pieces.push((front, None));
        if s.bill.is_none() {
            let mut muzzle = self.between(s.bridge, self.snout(), 0.05);
            muzzle.sections = s.muzzle_width.map(|w| oval(w, s.flat));
            self.bowed(&mut muzzle, s.hump);
            pieces.push((muzzle, None));
        }
        // La mâchoire se raccorde court : la lèvre du haut la recouvre.
        let mut jaw = self.between(s.jowl, s.chin, 0.045);
        jaw.sections = s.jaw_width.map(|w| oval(w, s.flat));
        jaw.blend = Blend {
            base: self.thick(0.1),
            tip: self.thick(0.045),
            from: 0.0,
            to: 0.9 * jaw.length,
        };
        pieces.push((jaw, None));
        let [ahead, high, out, r] = s.angle;
        if r > 0.0 {
            // L'angle, puis le bord de l'os qui file vers le menton.
            let along = 0.5 * (s.chin[0] - ahead);
            // Juste au-dessus de la corde tendue sous la mâchoire : plus bas, il y ferait une bosse.
            let low = 0.5 * (high - r + s.chin[1] - s.chin[2]) + 1.1 * r;
            pieces.push(self.pair(|side| {
                let back = self.at(ahead, high, side * out);
                let front = self.at(ahead + along, low, side * 0.75 * out);
                let radii = (self.thick(r), self.thick(0.4 * r));
                Shape::cone(self.bone, back, front, radii, self.up, self.thick(0.1))
            }));
        }
        let [ahead, high, out, r, thick] = s.cheek;
        pieces.push(self.pair(|side| {
            // Le masséter, de la pommette à l'angle de la mâchoire.
            let top = self.at(ahead + 0.06, high + 0.72 * r, side * out);
            let low = self.at(ahead - 0.05, high - 0.4 * r, side * out * 0.9);
            let radii = (self.thick(0.7 * r), self.thick(r));
            let mut cheek = Shape::cone(self.bone, top, low, radii, self.axis, self.thick(0.1));
            cheek.sections = [oval(thick, 1.0); 2];
            cheek
        }));
        let [ahead, high, r, wide] = s.pad;
        if r > 0.0 {
            let mut pad = self.between([ahead - 0.03, high, r], [ahead, high, r * 0.92], 0.014);
            pad.sections = [oval(wide, 1.0); 2];
            pieces.push((pad, None));
        }
        self.tip(&s.tip, &mut pieces);
        if let Some(bill) = &s.bill {
            self.bill(bill, &mut pieces);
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

    /// Le bout du museau, qui dit ce que la bête mange.
    fn tip(&self, tip: &Tip, pieces: &mut Vec<Piece>) {
        match *tip {
            Tip::Round => {}
            Tip::Square([ahead, high, r], out) => pieces.push(self.pair(|side| {
                let (a, b) = (self.at(ahead, high, 0.0), self.at(ahead, high, side * out));
                let r = self.thick(r);
                Shape::cone(self.bone, a, b, (r, r), self.up, 0.5 * r)
            })),
            Tip::Point(root, end) => pieces.push((self.between(root, end, 0.03), None)),
            Tip::Disc([ahead, high, r], wide, cut) => {
                let mut disc = self.between([ahead - 0.05, high, r], [ahead, high, r], 0.03);
                disc.sections = [oval(wide, 1.0); 2];
                pieces.push((disc, None));
                // Une sphère bien plus grosse que lui le coupe presque à plat.
                let big = self.thick(8.0 * r);
                let from = self.at(cut, high, 0.0) + self.axis * big;
                let to = from + self.axis * (0.2 * big);
                let blend = self.thick(0.25 * r);
                let mut flat = Shape::cone(self.bone, from, to, (big, big), self.up, blend);
                flat.carve = true;
                pieces.push((flat, None));
            }
        }
    }

    /// Deux mandibules posées sur la face sans s'y fondre : la base du bec est une marche.
    fn bill(&self, bill: &Bill, pieces: &mut Vec<Piece>) {
        let edge = 0.022;
        let [root, tip] = bill.upper;
        let mut upper = self.between(root, tip, edge);
        upper.sections = bill.width.map(|width| Section {
            width,
            ridge: bill.ridge,
            ..Section::ROUND
        });
        self.bowed(&mut upper, bill.arch);
        pieces.push((upper, None));
        let mut lower = self.between(bill.lower[0], bill.lower[1], edge);
        lower.sections = [oval(bill.lower_width, 1.0); 2];
        pieces.push((lower, None));
        if bill.hook[2] > 0.0 {
            let mut hook = self.between(tip, bill.hook, 0.03);
            hook.sections = [oval(bill.width[1], 1.0), oval(1.0, 1.0)];
            let fall = self.up * (1.1 * self.thick(tip[1] - bill.hook[1]));
            hook.bend = [fall, -fall].map(|b| b - hook.axis * b.dot(hook.axis));
            pieces.push((hook, None));
        }
    }

    /// Les plis d'une trompe, serrés sur le dessus, et le bourrelet de son bout, coupé net.
    fn trunk(&self, pieces: &mut Vec<Piece>) {
        let ridged = self.proboscis() == Proboscis::Long;
        for link in self.links.iter().filter(|_| ridged) {
            let span = link.tail - link.head;
            let long = span.length();
            let up = self.link_up(link);
            let gap = 0.62 * (link.first + link.radius) * 0.5;
            let folds = (0.8 * long / gap) as usize;
            for k in 0..folds {
                let t = 0.14 + 0.72 * (k as f32 + 0.5) / folds as f32;
                let r = link.first + (link.radius - link.first) * t;
                let at = link.head + span * t + up * (0.05 * r);
                let turn = span * (0.02 * r / long);
                let radii = (1.05 * r, 1.05 * r);
                let mut fold = Shape::cone(link.bone, at - turn, at + turn, radii, up, 0.07 * r);
                fold.sections = [oval(0.98, 0.98); 2];
                pieces.push((fold, None));
            }
        }
        let Some(link) = self.links.last() else {
            return;
        };
        // Un bout rond, plus large que haut, un peu renflé.
        let (way, r) = (self.link_way(link), link.radius);
        let (from, to) = (link.tail - way * (0.25 * r), link.tail + way * (0.12 * r));
        let radii = (1.08 * r, 1.0 * r);
        let mut rim = Shape::cone(link.bone, from, to, radii, self.link_up(link), 0.35 * r);
        rim.sections = [oval(1.2, 0.98); 2];
        pieces.push((rim, None));
    }

    fn link_way(&self, link: &Link) -> Vec3 {
        (link.tail - link.head).normalize_or(self.axis)
    }

    /// Où regarde le devant du bout : au-delà de lui et vers le dessus.
    fn link_face(&self, link: &Link) -> Vec3 {
        (self.link_way(link) * 0.66 + self.link_up(link) * 0.75).normalize()
    }

    fn link_up(&self, link: &Link) -> Vec3 {
        let way = self.link_way(link);
        (self.up - way * way.dot(self.up)).normalize_or(self.up)
    }

    /// Le rayon du globe : la masse le donne, la famille le nuance, et la tête doit pouvoir le loger.
    pub fn eye_radius(&self) -> f32 {
        self.face.orb.unwrap_or_else(|| self.normal_eye())
    }

    /// Le globe que la tête aurait sans celui que la recette écrit.
    fn normal_eye(&self) -> f32 {
        let scale = self.spec.eye[4];
        let globe = self.face.globe.unwrap_or(0.044 * self.long);
        let bone = self.long / self.spec.reach;
        (globe * scale)
            .max(SEEN_EYE)
            .clamp(self.spec.least_eye * bone, 0.095 * bone)
            .min(self.thick(MOST_EYE * self.spec.skull[2] * self.spec.flat))
    }

    /// Où l'œil se cherche : départ, direction, rayon du globe.
    pub fn eye(&self) -> (Vec3, Vec3, f32) {
        let [mean, out, high, forward, _] = self.spec.eye;
        // De côté, l'œil suit la recette ; vers l'avant, la famille.
        let (high, out) = match self.face.eye {
            Some((_, turn, _)) => {
                // Trop haut, il perce le profil d'une tête fine : il y ferait une bosse.
                let turn = (turn + self.spec.gaze).clamp(HIGHEST_EYE, 1.9);
                (turn.cos(), turn.sin())
            }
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
        if let Some(link) = self.links.last() {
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
        if !self.is_shovel() {
            self.notch(&mut pieces);
            self.set_face(&solid, &mut pieces);
        }
        if self.has_trunk() {
            self.trunk(&mut pieces);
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
        if self.is_shovel() {
            pieces.push(self.nostril_hole(&solid, finest));
            pieces.extend(self.furrow(&solid, finest));
            return pieces;
        }
        self.set_mouth(&solid, &mut pieces);
        pieces.extend(self.nostril_rim(&solid, finest));
        pieces.push(self.nostril_hole(&solid, finest));
        pieces
    }

    /// Le rayon d'une narine que la grille montre, sans percer le dessus d'un bout fin.
    fn hole(&self, r: f32, finest: f32) -> f32 {
        let r = r.max((2.6 * finest).min(self.widest_nostril() * r));
        if self.links.is_empty() && !self.is_shovel() && self.spec.bill.is_none() {
            // Un bout plat est plein derrière elle.
            let most = if matches!(self.spec.tip, Tip::Disc(..)) {
                0.5
            } else {
                0.34
            };
            r.min(self.thick(most * self.spec.nose[2]))
        } else {
            r
        }
    }

    /// Le bord du naseau, un bourrelet que le trou perce.
    fn nostril_rim(&self, solid: &Field, finest: f32) -> Option<Piece> {
        if self.has_trunk() || self.is_shovel() || self.spec.bill.is_some() {
            return None;
        }
        let (nostril, r) = self.nostril_on(solid);
        let r = 1.7 * self.hole(r, finest);
        let turn = self.spec.nostril[2];
        let way = self.axis * turn.cos() + self.side * turn.sin();
        let (a, b) = (nostril - way * (0.9 * r), nostril - way * (0.72 * r));
        Some(self.both(Shape::cone(self.bone, a, b, (r, r), self.up, 0.6 * r)))
    }

    fn nostril_hole(&self, solid: &Field, finest: f32) -> Piece {
        let (nostril, r) = self.nostril_on(solid);
        let r = self.hole(r, finest);
        let (bone, way) = match self.links.last() {
            Some(link) => (link.bone, self.link_face(link)),
            None => (self.bone, self.axis),
        };
        let apart = if self.has_trunk() { 0.4 } else { 0.7 };
        if let Some(bill) = &self.spec.bill {
            // Une fente couchée le long du bec. Plus large, elle en trancherait l'arête.
            let r = r.min(self.thick(0.2 * bill.upper[0][2]));
            let long = self.axis * self.thick(0.045);
            let out = nostril + self.side * (0.2 * r);
            let radii = (0.75 * r, r);
            let mut slot = Shape::cone(bone, out + long, out - long, radii, self.up, 0.5 * r);
            slot.carve = true;
            return self.both(slot);
        }
        let inner = nostril - way * (0.9 * r);
        let outer = nostril + way * (0.7 * r) + self.side * (apart * r);
        let mut hole = Shape::cone(bone, inner, outer, (0.8 * r, r), self.up, 0.5 * r);
        hole.sections = [oval(0.8, 1.3); 2];
        hole.carve = true;
        self.both(hole)
    }

    /// La gorge et la nuque, là où le cou s'attache : le crâne en déborde, dessus et dessous. Un cou qui fait un
    /// angle avec la tête marque déjà le raccord.
    fn notch(&self, pieces: &mut Vec<Piece>) {
        let straight = |neck: Vec3| 1.0 - (neck.dot(self.up).abs() / 0.45);
        let part = self.neck.map_or(0.0, straight);
        if part <= 0.0 {
            return;
        }
        let nape = self.nape / (self.long * self.girth);
        for (way, deep) in [(-1.0, 0.012), (1.0, 0.022)] {
            let r = 0.5 * nape;
            let high = way * (nape + r - sunk(deep * part, 0.14));
            let mut cut = self.between([-0.05, high, r], [0.05, high, r], 0.14);
            cut.sections = [oval(2.0, 1.0); 2];
            cut.carve = true;
            pieces.push((cut, None));
        }
    }

    /// L'arcade, la pommette, les creux entre elles et l'orbite, calés sur l'œil de cette bête.
    fn set_face(&self, solid: &Field, pieces: &mut Vec<Piece>) {
        let s = &self.spec;
        let seat = self.seat(solid);
        let Seat {
            hit,
            way,
            up,
            ahead,
            r,
            e,
            c,
        } = seat;
        // La tempe se creuse derrière l'œil, la joue devant son muscle.
        let [temple, cheek] = s.hollows;
        if temple > 0.0 {
            let from = hit - ahead * (3.0 * e) + up * (0.9 * e);
            let to = hit - ahead * (4.2 * e) + up * (1.1 * e);
            pieces.push(self.dent(solid, [from, to], way, 1.9 * e, temple));
        }
        if cheek > 0.0 {
            let [corner, lip] = s.mouth;
            let eye = self.spec.eye[0];
            let high = 0.35 * (corner[1] + lip[1]);
            let ends = [eye + 0.1, eye + 0.24].map(|a| self.at(a, high, 0.0));
            pieces.push(self.dent(solid, ends, self.side, self.thick(0.1), cheek));
        }
        let [front, middle, joint] = self.arch(solid, &seat);
        let thick = self.thick(1.3 * s.zygoma[3]);
        let mut bone = Shape::cone(
            self.bone,
            front,
            joint,
            (thick, thick),
            self.up,
            1.7 * thick,
        );
        let bend = (middle - 0.5 * (front + joint)) * 4.0;
        bone.bend = [bend, -bend].map(|b| b - bone.axis * b.dot(bone.axis));
        pieces.push(self.both(bone));
        if self.face.blind {
            return;
        }
        // L'arcade, un toit cintré au-dessus de l'orbite, de l'avant vers la tempe.
        let [roof, jut] = s.brow.map(|part| part * e);
        let over = hit + way * (jut - roof);
        let (a, b) = (
            over + ahead * (1.35 * r) + up * (0.95 * r) - way * (0.25 * e),
            over - ahead * (1.6 * r) + up * (0.8 * r) - way * (0.1 * e),
        );
        if roof > 0.0 {
            let radii = (0.8 * roof, 0.85 * roof);
            let mut brow = Shape::cone(self.bone, a, b, radii, self.up, 0.8 * e);
            let rise = up * (1.9 * r) + way * (0.6 * e);
            brow.bend = [rise, -rise].map(|b| b - brow.axis * b.dot(brow.axis));
            pieces.push(self.both(brow));
        }
        // La joue remplit le bas et l'arrière de l'orbite ; devant, le larmier reste ouvert.
        if s.bill.is_none() {
            let under = |along: f32| {
                let inside = hit - up * (1.5 * c) + ahead * (along * c) - way * (2.0 * c);
                self.skin(solid, inside, way) - way * (0.42 * c)
            };
            let (a, b) = (under(0.1), under(-1.3));
            let lid = Shape::cone(self.bone, a, b, (0.5 * c, 0.5 * c), self.up, 0.9 * c);
            pieces.push(self.both(lid));
        }
        let [deep, tear] = s.socket;
        // Le larmier se creuse sur le flanc, au-dessus de la lèvre : dans le sens du regard, il percerait le museau
        // d'une bête qui regarde devant elle.
        let eye = hit - self.base;
        let lip = (self.mouth_at(0.0) - self.base).dot(self.up) + 1.6 * r;
        let ends = [(1.2, 0.6), (2.6, 1.2)].map(|(a, low)| {
            let high = (eye.dot(self.up) - low * r).max(lip);
            self.base + self.axis * (eye.dot(self.axis) + a * r) + self.up * high
        });
        let wide = |p: &Vec3| (self.skin(solid, *p, self.side) - self.base).dot(self.side);
        if tear > 0.0 && ends.iter().all(|p| wide(p) > 1.5 * r) {
            let deep = tear * r / self.thick(1.0);
            pieces.push(self.dent(solid, ends, self.side, 1.9 * r, deep));
        }
        if deep == 0.0 {
            return;
        }
        // L'orbite : le globe s'y enfonce, l'arcade le couvre. Une sphère large la garde peu profonde ; décalée vers
        // l'avant et le bas, elle n'entame pas l'arcade et ne fait plus un rond autour de l'œil.
        let big = (OPEN * OPEN + deep * deep) / (2.0 * deep);
        let middle = hit + ahead * (0.25 * r) - up * (0.35 * r);
        let (inner, outer) = (
            middle + way * ((big - deep) * r),
            middle + way * ((big - deep + 0.8) * r),
        );
        let radii = (big * r, 1.1 * big * r);
        let mut orbit = Shape::cone(self.bone, inner, outer, radii, self.up, 0.4 * r);
        orbit.carve = true;
        pieces.push(self.both(orbit));
    }

    /// Un creux de cette profondeur, bords compris, qui s'efface loin autour.
    fn dent(&self, solid: &Field, ends: [Vec3; 2], way: Vec3, r: f32, deep: f32) -> Piece {
        let k = 0.8 * r;
        let shift = sunk(self.thick(deep), k);
        let [a, b] = ends.map(|end| {
            // On part de l'intérieur : la peau se cherche en sortant.
            let inside = end - way * way.dot(end - self.base).max(0.0) * 0.8;
            self.skin(solid, inside, way) + way * (r - shift)
        });
        let mut dent = Shape::cone(self.bone, a, b, (r, 0.85 * r), self.up, k);
        dent.carve = true;
        self.both(dent)
    }

    /// L'axe de la pommette : sous l'œil, au plus large, puis à l'articulation de la mâchoire.
    fn arch(&self, solid: &Field, seat: &Seat) -> [Vec3; 3] {
        let [ahead, hinge, out, r] = self.spec.zygoma;
        // Un os large et bien enfoui : fin, il tiendrait à peine dans la maille.
        let sunk = self.thick(1.1 * r);
        // Son avant se cherche sur le flanc, à hauteur du bas de l'œil : cherché sous un gros œil, il passait sous la
        // tête et y faisait un goitre.
        let eye = seat.hit - self.base;
        let jaw = self.at(0.5, self.spec.jowl[1] - self.spec.jowl[2], 0.0) - self.base;
        let floor = jaw.dot(self.up) + 2.2 * self.thick(1.3 * r);
        let high = eye.dot(self.up);
        let low = (high - 0.9 * seat.c - 0.7 * sunk).max(floor.min(high - 1.2 * seat.c));
        let from = self.base + self.axis * (eye.dot(self.axis) + 0.4 * seat.e) + self.up * low;
        let front = self.skin(solid, from, self.side) - self.side * (1.3 * sunk);
        let joint =
            self.skin(solid, self.at(ahead, hinge, 0.0), self.side) - self.side * (1.16 * sunk);
        let middle = 0.5 * (front + joint);
        let flat = middle - self.side * (middle - self.base).dot(self.side);
        let skin = self.skin(solid, flat, self.side);
        [front, skin + self.side * (self.thick(out) - sunk), joint]
    }

    fn seat(&self, solid: &Field) -> Seat {
        let (from, way, r) = self.eye();
        let up = (self.up - way * self.up.dot(way)).normalize_or(self.up);
        let ahead =
            (self.axis - way * self.axis.dot(way) - up * self.axis.dot(up)).normalize_or(self.axis);
        Seat {
            hit: self.skin(solid, from, way),
            way,
            up,
            ahead,
            r,
            // Bien plus gros que l'œil, l'os ferait un puits autour de lui.
            e: r.max(self.thick(0.05)).min(1.4 * r),
            c: r.min(CHEEK_EYE * self.normal_eye()),
        }
    }

    /// Les repères de cette tête, à gauche.
    pub fn marks(&self) -> Marks {
        let solid = self.solid(&self.flesh());
        let seat = self.seat(&solid);
        let [_, cheekbone, joint] = self.arch(&solid, &seat);
        let s = &self.spec;
        let [ahead, high, out, _] = s.angle;
        let [corner, _] = s.mouth;
        Marks {
            brow: seat.hit + seat.up * (1.5 * seat.r) + seat.way * (s.brow[1] * seat.e),
            cheekbone,
            joint,
            jaw: self.at(ahead, high, out),
            corner: self.skin(&solid, self.at(corner[0], corner[1], 0.0), self.side),
            poll: self.at(s.poll[0], s.poll[1] + s.poll[2], 0.0),
        }
    }

    /// La bouche fermée : la lèvre du haut déborde de celle du bas, et la peau peint l'ombre sous elle. Une fente
    /// creusée bâille ou se déchire à cette maille. Sur un bec, le pli des deux mandibules suffit.
    fn set_mouth(&self, solid: &Field, pieces: &mut Vec<Piece>) {
        let path = self.lips(solid);
        let last = (path.len() - 1) as f32;
        let [corner, front] = self.spec.lips.map(|r| self.thick(1.7 * r));
        // Elle naît de la joue sans bourrelet, puis s'épaissit vers le bout.
        let corner = 0.55 * corner;
        if front <= 0.0 {
            return;
        }
        for (k, ends) in path.windows(2).enumerate() {
            let wide = |k: usize| corner + (front - corner) * (k as f32 / last).powf(0.7);
            let radii = (wide(k).max(1e-4), wide(k + 1));
            let set = |(p, way): (Vec3, Vec3), r: f32| p + self.up * (0.85 * r) - way * (0.62 * r);
            let (a, b) = (set(ends[0], radii.0), set(ends[1], radii.1));
            let lip = Shape::cone(self.bone, a, b, radii, self.up, 0.8 * radii.1);
            pieces.push(self.both(lip));
        }
        // La lèvre du bas, un bourrelet plus mince et en retrait, sur le devant seulement.
        let r = 0.7 * front;
        let under = |(p, way): (Vec3, Vec3)| p - self.up * (0.75 * r) - way * (1.12 * r);
        // Sous le museau d'une roussette, la mâchoire est si courte qu'il pendrait en deux boules.
        let rolls = if self.face.is_flying_fox() {
            0
        } else {
            path.len()
        };
        for ends in path[FLANK.len() - 2..].windows(2).take(rolls) {
            let (a, b) = (under(ends[0]), under(ends[1]));
            let lip = Shape::cone(self.bone, a, b, (r, r), self.up, 0.7 * r);
            pieces.push(self.both(lip));
        }
        // Le menton, en léger relief sous elle.
        let [ahead, high, r] = self.spec.chin;
        let at = |ahead: f32| [ahead, high - 0.14 * r, 0.82 * r];
        pieces.push((
            self.between(at(ahead - 0.03), at(ahead + 0.015), 0.35 * r),
            None,
        ));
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

    /// La ligne de la bouche dans le plan médian, de la commissure (0) à la lèvre (1) : celle que la peau peint au
    /// fond de la fente. Droite, sauf [`Face::smile`].
    fn mouth_at(&self, part: f32) -> Vec3 {
        let [corner, lip] = self.spec.mouth;
        let at = |i: usize| corner[i] + (lip[i] - corner[i]) * part;
        let sag = self.face.smile() * (lip[0] - corner[0]) * 4.0 * part * (1.0 - part);
        self.at(at(0), at(1) - sag / self.girth, 0.0)
    }

    /// La fente sur la peau du flanc gauche, de la commissure au plan médian, et vers où la peau y regarde.
    fn lips(&self, solid: &Field) -> Vec<(Vec3, Vec3)> {
        let on_skin = |from: Vec3, way: Vec3| (self.skin(solid, from, way), way);
        let mut path: Vec<_> = (FLANK.iter())
            .map(|part| on_skin(self.mouth_at(*part), self.side))
            .collect();
        if self.has_trunk() || self.spec.bill.is_some() {
            // La trompe couvre le milieu de la lèvre ; un bec se ferme sur ses côtés.
            return path;
        }
        // Ni la joue ni le muscle ne font onduler la lèvre : le flanc se lisse dans le plan de la fente.
        for _ in 0..3 {
            let out = |k: usize| (path[k].0 - self.base).dot(self.side);
            let even: Vec<f32> = (1..path.len() - 1)
                .map(|k| 0.25 * out(k - 1) + 0.5 * out(k) + 0.25 * out(k + 1) - out(k))
                .collect();
            for (k, shift) in even.into_iter().enumerate() {
                path[k + 1].0 += self.side * shift;
            }
        }
        // Le bout du museau, du côté à la face.
        let wide = self.thick(self.spec.nose[2] * self.spec.muzzle_width[1]);
        let from = self.mouth_at(1.0) - self.axis * wide;
        path.extend([1.0f32, 0.5, 0.0].map(|turn| {
            let (sin, cos) = turn.sin_cos();
            on_skin(from, self.side * sin + self.axis * cos)
        }));
        path
    }

    fn nostril_on(&self, solid: &Field) -> (Vec3, f32) {
        let [ahead, high, turn, r] = self.spec.nostril;
        if let Some(link) = self.links.last() {
            // Deux trous sur le devant du bout, bien écartés : ils se voient de face et de trois-quarts.
            let across = self.link_face(link) * 0.86 + self.side * 0.5;
            return (link.tail + across * link.radius, 0.3 * link.radius);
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
        if self.spec.bill.is_some() {
            return 2.5;
        }
        match self.face.form {
            Form::Plain if self.face.kind == HeadKind::Short => 1.7,
            Form::Plain => 2.5,
            Form::Gape => 1.4,
            _ => 1.0,
        }
    }

    /// Un naseau, à gauche : son centre sur la peau et son rayon.
    pub fn nostril(&self) -> (Vec3, f32) {
        self.nostril_on(&self.solid(&self.flesh()))
    }

    /// La longueur de la tête, qui dépasse souvent celle de son os.
    pub fn long(&self) -> f32 {
        self.long
    }

    /// Où finirait l'os `tip`, de rang `i`, pour que son bout rond touche l'avant de cette chair (spec 047, règle 13).
    /// `None` si ce bout rond couvre déjà la chair, ou si un autre os porte le bout. Une trompe rend toujours son
    /// dernier maillon de chair : il s'arrête avant l'os chez le tapir et le saïga, au-delà chez la longue trompe.
    /// Les rayons d'une étoile ne comptent pas.
    pub(crate) fn front(&self, i: usize, tip: &Bone) -> Option<Vec3> {
        /// Lectures le long de chaque forme.
        const STEPS: usize = 8;
        if let Some(link) = self.links.last() {
            // Le bourrelet du bout : voir `trunk`.
            let way = self.link_way(link);
            return (link.bone == i)
                .then(|| link.tail + way * (1.12 * link.radius - tip.radius_tail));
        }
        if self.bone != i {
            return None;
        }
        let along = |p: Vec3| (p - self.base).dot(self.axis);
        let mut far = (f32::MIN, self.base);
        for (shape, _) in self.flesh().iter().filter(|(shape, _)| !shape.carve) {
            for k in 0..=STEPS {
                let (centre, r) = shape.spine(k as f32 / STEPS as f32);
                if along(centre) + r > far.0 {
                    far = (along(centre) + r, centre);
                }
            }
        }
        let (mut reach, ball) = far;
        if let Tip::Disc(_, _, cut) = self.spec.tip {
            reach = reach.min(self.ahead(cut) * self.long);
        }
        if reach <= along(tip.tail) + tip.radius_tail {
            return None;
        }
        // Dans le plan médian, à la hauteur du nez, et non sur la ligne de l'os.
        let middle = ball - self.side * (ball - self.base).dot(self.side);
        Some(middle + self.axis * (reach - tip.radius_tail - along(middle)))
    }

    /// La bouche : la lèvre du bout, puis la commissure, dans le plan médian. Sous une trompe, elle s'arrête
    /// avant elle : la peau peint sa ligne un peu en avant de la lèvre, en travers de la trompe sinon.
    pub fn mouth(&self) -> [Vec3; 2] {
        let lip = if self.has_trunk() { 0.5 } else { 1.0 };
        [self.mouth_at(lip), self.mouth_at(0.0)]
    }

    /// Où pousseront oreilles et cornes : le haut du crâne, à gauche, en arrière de l'articulation de la
    /// mâchoire, et la direction de la peau.
    pub fn crown(&self) -> (Vec3, Vec3) {
        let s = &self.spec;
        let way = (self.up * 0.75 + self.side * 0.6 - self.axis * 0.25).normalize();
        let centre = self.at((s.zygoma[0] - 0.05).max(0.04), s.poll[1], 0.0);
        (centre + way * self.thick(0.95 * s.poll[2]), way)
    }

    /// Un maillon de trompe : il s'aplatit vers le bout, coupé net par la face des narines.
    pub(crate) fn dress_link(&self, shape: &mut Shape) {
        if let Some(link) = self.links.iter().find(|link| link.bone == shape.bone) {
            let blend = shape.blend;
            let radii = (link.first, link.radius);
            *shape = Shape::cone(
                link.bone,
                link.head,
                link.tail,
                radii,
                self.link_up(link),
                0.0,
            );
            shape.blend = blend;
        }
        shape.sections = [oval(1.0, 1.0), oval(1.12, 0.92)];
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

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{anatomy, compose, families, Skeleton, TrameChoices};
    use creature_core::cell::{presets, random_cell};

    /// `creature_core` ne voit pas les mesures des têtes : sa copie doit les suivre.
    #[test]
    fn the_written_orbits_are_the_measured_ones() {
        let body = families::fan_wing().unwrap();
        let bones = Skeleton::of(&body).bones;
        for kind in HeadType::ALL {
            let gene = HeadGene {
                kind: *kind,
                nuance: 0,
            };
            let face = Face::written(&body, gene, &bones).unwrap();
            let spec = face.spec();
            let skull = spec.skull[2] * spec.flat * spec.bulk / spec.nape;
            let wanted = [
                spec.eye[4] * 100.0,
                spec.least_eye * 2_000.0,
                skull * 1_000.0,
                spec.eye[0] * spec.reach * 1_000.0,
            ];
            let orbit = kind.orbit();
            let turn = spec.eye[1].atan2(spec.eye[2]) * 128.0 / std::f32::consts::PI;
            assert!(
                (f32::from(orbit.turn) - turn).abs() <= 1.0,
                "{kind:?}: {turn}"
            );
            let told = [
                orbit.globe_pc,
                orbit.least_pm,
                orbit.skull_pm,
                orbit.along_pm,
            ];
            for (told, wanted) in told.iter().zip(wanted) {
                let gap = (*told as f32 - wanted).abs();
                assert!(gap <= 0.01 * wanted, "{kind:?}: {orbit:?}, not {wanted}");
            }
        }
    }

    /// Décision 330 : un seul plafond de bouche par type, rapporté à la fente mesurée.
    #[test]
    fn the_written_gapes_follow_the_measured_mouths() {
        let body = families::fan_wing().unwrap();
        let bones = Skeleton::of(&body).bones;
        let slit = |kind| {
            let gene = HeadGene { kind, nuance: 0 };
            let spec = Face::written(&body, gene, &bones).unwrap().spec();
            (spec.mouth[1][0] - spec.mouth[0][0]) * spec.reach
        };
        for kind in HeadType::ALL {
            let share = slit(*kind) / slit(HeadType::Fox);
            let wanted = HeadType::Fox.gape_pm() as f32 * share;
            let gap = (kind.gape_pm() as f32 - wanted).abs();
            assert!(gap <= 0.01 * wanted, "{kind:?}: not {wanted}");
        }
    }

    /// Spec 047, règle 9 : l'œil du maillage a le diamètre que la recette écrit, et que les sens lisent.
    #[test]
    fn the_eye_paid_for_is_the_eye_seen() {
        for cell in std::iter::once(presets::player()).chain((0..12).map(random_cell)) {
            let mut last = 0.0;
            for eyes_size in [80, 100, 130] {
                let choices = TrameChoices {
                    eyes_size,
                    ..TrameChoices::default()
                };
                let body = compose(&cell, &choices).unwrap();
                let Some(main) = main_eye(&body) else {
                    continue;
                };
                let head = anatomy::head(&Skeleton::of(&body)).unwrap();
                let paid = f32::from(body.parts()[main].size) * 0.0005;
                assert_eq!(head.eye_radius(), paid);
                assert!(paid > last, "{eyes_size}: {paid}");
                last = paid;
            }
        }
    }
}
