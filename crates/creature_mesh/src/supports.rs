//! Les appuis que le joueur choisit (la Trame, temps 1) : deux pattes ou quatre. En entiers.
//!
//! Même tête, même chair, mêmes voiles. Le bipède n'est pas un quadrupède à qui il manque des
//! pattes : ses hanches avancent sous son poids, comme chez l'oiseau, et sa croupe fait balancier.
//! Une paire porte ; la plus avancée des autres se replie en petits bras, sauf si le corps a des
//! ailes, qui en tiennent lieu ; le reste part. Ce que le choix change se lit dans
//! [`creature_core::Capabilities`] : aucun bonus n'est écrit ici.

use crate::brood::Parts;
use crate::shape::{axis_of, braced, choice_enum};
use creature_core::tissue::Joint;
use creature_core::{
    Body, Capabilities, Direction, Layout, Part, Place, Recipe, RecipeError, Segment, SegmentKind,
};

choice_enum!(
    /// Pattes qui portent le corps.
    Supports { Biped = 1, Quadruped = 2 }
);

impl Supports {
    pub fn legs(self) -> u32 {
        match self {
            Self::Biped => 2,
            Self::Quadruped => 4,
        }
    }
}

/// Places essayées pour les hanches du bipède, le long du tronc.
const HIP_STEPS: u32 = 40;

/// À régler. Relevé du tronc d'un bipède sans ailes, par pas de 5° : de la croupe, puis du dernier
/// os avant le cou. Un corps ailé reste couché : ses ailes repliées, bien plus longues que lui,
/// toucheraient le sol derrière.
const LIFT: [u32; 2] = [1, 5];
/// Sinus et cosinus de 5 en 5 degrés, en millièmes.
const TURNS: [[i32; 2]; 7] = [
    [0, 1_000],
    [87, 996],
    [174, 985],
    [259, 966],
    [342, 940],
    [423, 906],
    [500, 866],
];

/// Os d'une patte de bipède : cuisse vers l'avant, jambe vers l'arrière, pied devant ; avec ou sans
/// métapode.
const THIGH: [i32; 3] = [240, -1_000, 620];
const SHANK: [i32; 3] = [60, -1_000, -560];
/// Avec un métapode, il se penche vers l'avant : le pied a de quoi se poser devant le poids, et la
/// cuisse garde de quoi plier quand la bouche descend au sol.
const LONG_THIGH: [i32; 3] = [240, -1_000, 850];
const LONG_SHANK: [i32; 3] = [60, -1_000, -850];
const METAPOD: [i32; 3] = [0, -1_000, 850];
const TOES: [i32; 3] = [60, -90, 1_000];
const HIP: [i32; 3] = [1_000, -420, 0];
/// Hanche, en part du rayon du tronc qui la porte : assez pour en sortir, pas plus.
const HIP_PM: [u32; 2] = [800, 1_050];
/// Grosseur des os et longueur du pied, en part de ceux de la patte d'origine : deux pattes portent
/// ce que toutes portaient.
const STOUT_PM: u32 = 1_250;
const SOLE_PM: u32 = 1_450;

/// Hauteur de la hanche en part de ce que le corps avance devant elle. Penché à fond, un bipède pose
/// la bouche au sol jusqu'à 2 500 (mesuré dans la pose). Au-delà de `TALL_PM` les pattes ne gagnent
/// plus que [`TALL_SHARE_PM`] de ce qu'elles devraient : des longues restent plus longues.
const TALL_PM: i32 = 1_500;
const TALL_SHARE_PM: i32 = 500;

/// Un corps large sur des pattes courtes s'écraserait en course : sous cette hauteur, comptée en
/// rayons du tronc qui les porte, ses pattes gagnent la moitié de ce qui leur manque.
const SQUAT_PM: i32 = 4_600;

/// Petits bras : épaule, bras, avant-bras. Trois os, jamais quatre : la pose prendrait un membre
/// plus long pour une patte (`rig::plan`). L'épaule sort du poitrail, le bras pend, l'avant-bras se
/// replie devant.
const SHOULDER: [i32; 3] = [1_000, -260, 120];
const UPPER_ARM: [i32; 3] = [520, -1_000, -260];
const FOREARM: [i32; 3] = [-160, -720, 1_000];
/// Longueur de l'épaule en part du rayon du tronc, puis du bras et de l'avant-bras en part de la
/// cuisse et de la jambe, et leur grosseur en part de celle de la cuisse.
const SHOULDER_PM: u32 = 900;
const ARM_PM: u32 = 450;
const ARM_THICK_PM: u32 = 650;
/// L'avant-bras ne dépasse pas cette part du bras.
const FOREARM_PM: u32 = 900;
/// Du coude au poignet.
const WRIST_PM: u32 = 650;

/// Un os qui porterait plus grossit dans la chair, au plus tant de fois.
const LOAD_KPA: u64 = 1_800;
const THICKER_PM: u32 = 1_100;
const THICKER_TIMES: usize = 6;

/// Un corps sur ses nouveaux appuis, et pour chacun de ses os son rang dans le corps d'avant.
pub(crate) struct Stance {
    pub body: Recipe,
    pub ranks: Vec<u8>,
}

impl Stance {
    /// Place du corps d'avant, dite sur celui-ci. `None` : l'os n'y est plus.
    pub(crate) fn moved(&self, place: Place) -> Option<Place> {
        let segment = self.ranks.iter().position(|r| *r == place.segment)? as u8;
        Some(Place { segment, ..place })
    }
}

/// Une place de hanche sur tant est essayée d'abord ; un pied en couvre bien davantage.
const HIP_STRIDE: u32 = 4;

/// La meilleure façon de porter ce corps sur ces appuis. Où mettre les pattes dépend du poids, donc
/// de la tête et de la queue : `finish` mène chaque façon de se tenir jusqu'au corps fini, et la mieux
/// équilibrée reste ; à égalité, la première. Deux pattes : une façon par place de hanche ; quatre :
/// une seule.
///
/// Refusé ([`RecipeError::BadSupports`]) : un corps sans deux paires de pattes, ou qu'aucune ne porte.
/// Si `finish` refuse tout, son erreur.
pub(crate) fn balanced<T>(
    body: &Recipe,
    supports: Supports,
    bare: bool,
    finish: impl Fn(&Stance) -> Result<(Recipe, T), RecipeError>,
) -> Result<(Recipe, T), RecipeError> {
    let limbs = Limbs::of(body);
    if limbs.pairs.len() < 2 {
        return Err(RecipeError::BadSupports);
    }
    let mut refused = RecipeError::BadSupports;
    let mut best: Option<(u32, u32, (Recipe, T))> = None;
    let mut attempt = |at: u32, best: &mut Option<(u32, u32, (Recipe, T))>| {
        let stance = match supports {
            Supports::Biped => limbs.on_two(at, bare),
            Supports::Quadruped => limbs.on_four(),
        };
        let Some(stance) = stance else { return };
        match finish(&stance) {
            Ok(made) => {
                let off = off_balance(&made.0, supports);
                let least = best.as_ref().map(|(off, at, _)| (*off, *at));
                if let Some(off) = off.filter(|off| least.is_none_or(|l| (*off, at) < l)) {
                    *best = Some((off, at, made));
                }
            }
            Err(error) => refused = error,
        }
    };
    if supports == Supports::Quadruped {
        attempt(0, &mut best);
    } else {
        for at in (0..=HIP_STEPS).step_by(HIP_STRIDE as usize) {
            attempt(at, &mut best);
        }
        // Autour de la meilleure ; partout ailleurs si aucune ne tenait.
        let near = best.as_ref().map(|(_, at, _)| *at);
        for at in (0..=HIP_STEPS).filter(|at| at % HIP_STRIDE != 0) {
            if near.is_none_or(|near| at.abs_diff(near) < HIP_STRIDE) {
                attempt(at, &mut best);
            }
        }
    }
    best.map(|(_, _, made)| made).ok_or(refused)
}

/// Écart du centre de masse au milieu des appuis, en mm. `None` : ce corps ne tient pas sur ces
/// pattes.
pub fn off_balance(body: &Recipe, supports: Supports) -> Option<u32> {
    let measured = Body::of(body);
    let (rear, front) = measured.stance_z_mm;
    let z = measured.center_of_mass_mm[2];
    let sound = measured.leg_count == supports.legs()
        && !Capabilities::from_body(&measured).ground.fragile
        && (rear..=front).contains(&z);
    sound.then(|| (2 * z - rear - front).unsigned_abs() / 2)
}

fn way(v: [i32; 3], or: Direction) -> Direction {
    Direction::from_vector(v).unwrap_or(or)
}

fn by(v: u16, pm: u32, low: u16) -> u16 {
    ((u32::from(v) * pm + 500) / 1_000).clamp(low.into(), 4_000) as u16
}

/// D'un bout à l'autre de l'os, en mm.
fn run(s: &Segment) -> [i32; 3] {
    let way = s.direction.components().map(i32::from);
    let norm = (way.iter().map(|c| c * c).sum::<i32>() * 10_000).isqrt();
    way.map(|c| c * i32::from(s.length) * 100 / norm.max(1))
}

/// Rayon de l'os à cette attache.
fn girth(s: &Segment, attach: u32) -> u32 {
    (u32::from(s.radius_start) * (255 - attach) + u32::from(s.radius_end) * attach) / 255
}

/// Un os en cours de pose : son rang d'avant, et ses gènes. Le parent se compte dans la liste.
type Bones = Vec<(usize, Segment)>;

/// Ce qu'il faut savoir du corps d'avant.
struct Limbs<'a> {
    body: &'a Recipe,
    layout: Layout,
    /// De la racine à la tête, tête comprise.
    spine: Vec<usize>,
    /// Pattes d'appui, de l'arrière vers l'avant ; chacune de l'os soudé au pied.
    pairs: Vec<Vec<usize>>,
    winged: bool,
}

impl<'a> Limbs<'a> {
    fn of(body: &'a Recipe) -> Self {
        let segments = body.segments();
        let layout = Layout::of(body);
        let parts = Parts::of(segments);
        let up = |i: &usize| {
            let parent = segments[*i].parent.map(usize::from);
            parent.filter(|p| segments[*p].kind == SegmentKind::Limb)
        };
        let limb = |foot: usize| {
            let mut chain: Vec<usize> = std::iter::successors(Some(foot), up).collect();
            chain.reverse();
            chain
        };
        let feet = (0..segments.len()).filter(|i| parts.foot[*i]);
        let mut pairs: Vec<Vec<usize>> = feet
            .map(limb)
            .filter(|chain| segments[chain[0]].mirrored && chain.len() >= 4)
            .collect();
        let hip = |chain: &Vec<usize>| {
            let placed = layout.segments().iter().find(|s| s.source == chain[0]);
            placed.map_or(0, |s| s.start[2])
        };
        pairs.sort_by_key(hip);
        Self {
            body,
            spine: axis_of(body).0,
            pairs,
            winged: parts.wing.contains(&true),
            layout,
        }
    }

    /// Les deuxièmes paires en partant des bouts portent, assez grosses pour toutes ; le corps
    /// dépasse devant et derrière. Pas de bras : tout ce qui ne porte pas part.
    fn on_four(&self) -> Option<Stance> {
        let count = self.pairs.len();
        let inset = (count - 1) / 4;
        let kept = [inset, count - 1 - inset];
        let gone: Vec<usize> = (0..count)
            .filter(|k| !kept.contains(k))
            .flat_map(|k| self.pairs[k].iter().copied())
            .collect();
        let stout = (1_000_000 * count as u32 / 2).isqrt();
        let mut bones = self.without(&gone);
        for (own, s) in &mut bones {
            if kept.iter().any(|k| self.pairs[*k].contains(own)) {
                s.radius_start = by(s.radius_start, stout, 3);
                s.radius_end = by(s.radius_end, stout, 3);
            }
        }
        self.settled(bones, Supports::Quadruped)
    }

    /// Les hanches à `at / HIP_STEPS` du tronc. `bare` : le corps fini n'aura pas de queue.
    fn on_two(&self, at: u32, bare: bool) -> Option<Stance> {
        let segments = self.body.segments();
        let trunk = &self.spine[..self.spine.len() - 1];
        let own = |i: &usize| u32::from(segments[*i].length);
        let mut along = trunk.iter().map(own).sum::<u32>() * at / HIP_STEPS;
        let mut on = 0;
        while on + 1 < trunk.len() && along > own(&trunk[on]) {
            along -= own(&trunk[on]);
            on += 1;
        }
        let bearer = &segments[trunk[on]];
        let attach = (along * 255 / u32::from(bearer.length).max(1)).min(255);
        let girth = girth(bearer, attach);

        let gone: Vec<usize> = self.pairs.iter().flatten().copied().collect();
        let mut bones = self.without(&gone);
        if !self.winged {
            self.lift(&mut bones);
        }
        let legs = self.bearing();
        self.add_leg(&mut bones, legs, (trunk[on], attach as u8), girth);
        self.settle_height(&mut bones, legs, (on, attach as i32), girth as i32);
        if bare {
            self.tuck_lobes(&mut bones, (trunk[on], attach as u8));
        }
        if !self.winged {
            // Jamais vide : il y a au moins deux paires.
            let spare = (0..self.pairs.len()).rev().find(|k| *k != legs)?;
            self.add_arm(&mut bones, spare, legs);
        }
        self.settled(bones, Supports::Biped)
    }

    /// La paire la plus proche du centre de masse, en arrière de lui : celle qui porte déjà le plus.
    fn bearing(&self) -> usize {
        let weight = Body::of(self.body).center_of_mass_mm[2];
        let behind = |chain: &Vec<usize>| {
            let mut placed = self.layout.segments().iter();
            placed.any(|s| s.source == chain[0] && s.start[2] <= weight)
        };
        self.pairs.iter().rposition(behind).unwrap_or(0)
    }

    /// Tous les os sauf ceux-ci, dans l'ordre d'avant ; les parents se comptent dans cette liste.
    fn without(&self, gone: &[usize]) -> Bones {
        let segments = self.body.segments();
        let own: Vec<usize> = (0..segments.len()).filter(|i| !gone.contains(i)).collect();
        let moved = |p: u8| own.iter().position(|i| *i == usize::from(p));
        own.iter()
            .map(|i| {
                let parent = segments[*i].parent.and_then(moved).map(|p| p as u8);
                let s = Segment {
                    parent,
                    ..segments[*i]
                };
                (*i, s)
            })
            .collect()
    }

    /// Relève le tronc, de plus en plus vers l'avant. La tête garde son assiette, comme les ailes.
    fn lift(&self, bones: &mut Bones) {
        let trunk = &self.spine[..self.spine.len() - 1];
        let last = (trunk.len() as u32 - 1).max(1);
        for (k, i) in (0..).zip(trunk) {
            let [sin, cos] = TURNS[((LIFT[0] * (last - k) + LIFT[1] * k) / last) as usize];
            let Some((_, s)) = bones.iter_mut().find(|(own, _)| own == i) else {
                continue;
            };
            let [x, y, z] = s.direction.components().map(i32::from);
            let turned = [x * 1_000, y * cos + z * sin, z * cos - y * sin];
            s.direction = way(turned, s.direction);
        }
    }

    fn add(
        &self,
        bones: &mut Bones,
        own: usize,
        on: usize,
        change: impl Fn(&mut Segment),
    ) -> usize {
        let mut s = self.body.segments()[own];
        change(&mut s);
        s.parent = Some(on as u8);
        bones.push((own, s));
        bones.len() - 1
    }

    /// La patte d'origine, os pour os, redressée sous le corps.
    fn add_leg(&self, bones: &mut Bones, pair: usize, (on, attach): (usize, u8), girth: u32) {
        let chain = &self.pairs[pair];
        let Some(mut at) = bones.iter().position(|(own, _)| *own == on) else {
            return;
        };
        for (k, own) in chain.iter().enumerate() {
            at = self.add(bones, *own, at, |s| {
                let left = chain.len() - 1 - k;
                let long = chain.len() > 4;
                let aim = match (k, left) {
                    (0, _) => HIP,
                    (1, _) if long => LONG_THIGH,
                    (1, _) => THIGH,
                    (_, 0) => TOES,
                    (2, _) if long => LONG_SHANK,
                    (2, _) => SHANK,
                    _ => METAPOD,
                };
                s.direction = way(aim, s.direction);
                s.radius_start = by(s.radius_start, STOUT_PM, 3);
                s.radius_end = by(s.radius_end, STOUT_PM, 3);
                if k == 0 {
                    let [low, high] = HIP_PM.map(|pm| girth * pm / 1_000);
                    s.attach = attach;
                    s.length = u32::from(s.length).clamp(low.max(20), high.max(20)) as u16;
                } else if left == 0 {
                    s.length = by(s.length, SOLE_PM, 20);
                }
            });
        }
    }

    /// Un corps court perché trop haut ne mangerait plus : ses pattes, dernières posées, se tassent.
    /// Trop bas pour sa largeur, elles s'allongent.
    fn settle_height(
        &self,
        bones: &mut Bones,
        pair: usize,
        (on, attach): (usize, i32),
        girth: i32,
    ) {
        let along = |own: usize, axis: usize| {
            let s = bones.iter().find(|(i, _)| *i == own).map(|(_, s)| s);
            s.map_or(0, |s| run(s)[axis])
        };
        let ahead = self.spine[on + 1..]
            .iter()
            .map(|i| along(*i, 2))
            .sum::<i32>()
            + along(self.spine[on], 2) * (255 - attach) / 255;
        let count = self.pairs[pair].len();
        let first = bones.len() - count;
        let high = -(bones[first + 1..].iter().map(|(_, s)| run(s)[1])).sum::<i32>();
        let plain = ahead.max(1) * TALL_PM / 1_000;
        let least = girth * SQUAT_PM / 1_000;
        let goal = if high > plain {
            plain + (high - plain) * TALL_SHARE_PM / 1_000
        } else if high < least {
            (high + least) / 2
        } else {
            return;
        };
        let pm = goal * 1_000 / high;
        // Le pied garde sa longueur.
        for (_, s) in &mut bones[first + 1..first + count - 1] {
            s.length = by(s.length, pm as u32, 20);
        }
    }

    /// Un lobe du flanc resté derrière les hanches se lirait comme un moignon : il passe au-dessus
    /// d'elles.
    fn tuck_lobes(&self, bones: &mut Bones, (on, attach): (usize, u8)) {
        let place = |of: usize, attach: u8| {
            self.spine
                .iter()
                .position(|i| *i == of)
                .map(|k| (k, attach))
        };
        let Some(seat) = bones.iter().position(|(own, _)| *own == on) else {
            return;
        };
        for i in self.lobes(bones) {
            let from = bones[i].1.parent.map(|p| bones[usize::from(p)].0);
            if from.and_then(|of| place(of, bones[i].1.attach)) < place(on, attach) {
                (bones[i].1.parent, bones[i].1.attach) = (Some(seat as u8), attach);
            }
        }
    }

    /// Lobes du flanc : os soudés au tronc, sans rien au bout.
    fn lobes(&self, bones: &Bones) -> Vec<usize> {
        let trunk = &self.spine[..self.spine.len() - 1];
        let on = |s: &Segment| {
            s.parent
                .is_some_and(|p| trunk.contains(&bones[usize::from(p)].0))
        };
        let bare = |i: usize| bones.iter().all(|(_, s)| s.parent != Some(i as u8));
        let lobe = |i: &usize| {
            let s = &bones[*i].1;
            s.mirrored && s.tissue.joint == Joint::Fused && on(s) && bare(*i)
        };
        (0..bones.len()).filter(lobe).collect()
    }

    /// Où commence cet os du tronc, le long du corps : (rang dans `bones`, départ, avance).
    fn trunk_run(&self, bones: &Bones) -> Vec<(usize, i32, i32)> {
        let mut z = 0;
        let mut out = Vec::new();
        for own in &self.spine[..self.spine.len() - 1] {
            if let Some(i) = bones.iter().position(|(o, _)| o == own) {
                let ahead = run(&bones[i].1)[2];
                out.push((i, z, ahead));
                z += ahead;
            }
        }
        out
    }

    /// Bras replié devant la poitrine, à la place de la patte `pair` : son épaule, sa cuisse et son
    /// pied, à la mesure de la patte `like`.
    fn add_arm(&self, bones: &mut Bones, pair: usize, like: usize) {
        let segments = self.body.segments();
        let chain = &self.pairs[pair];
        let (root, thigh, hand) = (chain[0], chain[1], chain[chain.len() - 1]);
        let [upper, lower] = [1, 2].map(|k| segments[self.pairs[like][k]].length);
        let thick = [segments[thigh].radius_start, segments[thigh].radius_end];
        let [top, elbow] = thick.map(|r| by(r, ARM_THICK_PM, 3));
        let wrist = by(elbow, WRIST_PM, 3);
        // L'épaule juste devant le genou, pour que le bras ne sorte pas de la cuisse.
        let trunk = self.trunk_run(bones);
        let z_of = |s: &Segment| {
            let on = trunk.iter().find(|(i, ..)| s.parent == Some(*i as u8));
            on.map_or(0, |(_, z, ahead)| z + ahead * i32::from(s.attach) / 255)
        };
        let hip = bones.len() - self.pairs[like].len();
        let knee = &bones[hip + 1].1;
        let z = z_of(&bones[hip].1) + run(knee)[2] + i32::from(knee.radius_end) + i32::from(top);
        let Some(&(at, from, ahead)) = trunk.iter().rfind(|(_, from, _)| *from <= z) else {
            return;
        };
        let attach = ((z - from) * 255 / ahead.max(1)).clamp(0, 230) as u8;
        // Elle sort du flanc, lobes compris.
        let beside = |i: &usize| {
            let s = &bones[*i].1;
            (z_of(s) - z).abs() < i32::from(s.radius_start)
        };
        let lobes = self.lobes(bones).into_iter().filter(beside);
        let wide = lobes.map(|i| bones[i].1.length).max().unwrap_or(0);
        let shoulder = by(girth(&bones[at].1, attach.into()) as u16, SHOULDER_PM, 20).max(wide);
        let upper_arm = by(upper, ARM_PM, 20);
        let forearm = by(lower, ARM_PM, 20).min(by(upper_arm, FOREARM_PM, 20));
        let mut at = at;
        for (own, aim, length, (start, end)) in [
            (root, SHOULDER, shoulder, (top, top)),
            (thigh, UPPER_ARM, upper_arm, (top, elbow)),
            (hand, FOREARM, forearm, (elbow, wrist)),
        ] {
            at = self.add(bones, own, at, |s| {
                s.direction = way(aim, s.direction);
                s.length = length;
                if own == root {
                    s.attach = attach;
                }
                (s.radius_start, s.radius_end) = (start, end);
                if let Some(veil) = &mut s.tissue.veil {
                    veil.width_start = by(veil.width_start, ARM_PM, 0);
                    veil.width_end = by(veil.width_end, ARM_PM, 0);
                }
            });
        }
    }

    /// Le corps tel qu'il sera écrit, ses os d'appui assez gros, et d'où vient chacun. `None` : il
    /// n'est pas valide, ou n'a pas ces pattes.
    fn settled(&self, bones: Bones, supports: Supports) -> Option<Stance> {
        let own: Vec<usize> = bones.iter().map(|(own, _)| *own).collect();
        let mut segments: Vec<Segment> = bones.into_iter().map(|(_, s)| s).collect();
        let parts: Vec<Part> = (self.body.parts().iter())
            .map(|p| {
                let segment = own
                    .iter()
                    .position(|i| *i == usize::from(p.place.segment))?
                    as u8;
                let place = Place { segment, ..p.place };
                Some(Part { place, ..*p })
            })
            .collect::<Option<_>>()?;
        let bearing = |segments: &[Segment]| {
            let parts = Parts::of(segments);
            let mut list = Vec::new();
            for foot in (0..segments.len()).filter(|i| parts.foot[*i]) {
                let up = |i: &usize| segments[*i].parent.map(usize::from);
                let limb = |i: &usize| segments[*i].kind == SegmentKind::Limb;
                let chain = std::iter::successors(Some(foot), up).take_while(limb);
                let chain: Vec<usize> = chain.collect();
                // Un bras n'a que trois os.
                if chain.len() >= 4 {
                    list.extend(chain);
                }
            }
            list
        };
        let legs = bearing(&segments);
        for _ in 0..=THICKER_TIMES {
            let made = Recipe::with_parts(segments.clone(), parts.clone(), self.body.diet());
            let made = braced(made.ok()?).ok()?;
            let measured = Body::of(&made);
            if measured.leg_count != supports.legs() {
                return None;
            }
            if measured.bone_stress_kpa <= LOAD_KPA {
                let ranks = ranks(&segments, &made)?.into_iter();
                let ranks = ranks.map(|i| own[i] as u8).collect();
                return Some(Stance { body: made, ranks });
            }
            for i in &legs {
                let s = &mut segments[*i];
                s.radius_start = by(s.radius_start, THICKER_PM, 3);
                s.radius_end = by(s.radius_end, THICKER_PM, 3);
            }
        }
        None
    }
}

/// Rang dans `list` de chaque os de `made`, qui en est la recette. L'ordre canonique trie les
/// branches par leur contenu : ôter ou tourner un os le change. On descend donc les deux arbres
/// ensemble ; deux branches égales sont interchangeables. La grosseur de l'os, que [`braced`]
/// change, ne compte pas.
fn ranks(list: &[Segment], made: &Recipe) -> Option<Vec<usize>> {
    fn children(of: &[Segment], i: usize) -> impl Iterator<Item = usize> + '_ {
        (0..of.len()).filter(move |k| of[*k].parent == Some(i as u8))
    }
    fn alike(a: &Segment, b: &Segment) -> bool {
        let mut b = Segment {
            parent: a.parent,
            ..*b
        };
        b.tissue.bone = a.tissue.bone;
        *a == b
    }
    /// Couples (os de `made`, os de `list`) de deux branches égales.
    fn pair(made: &[Segment], i: usize, list: &[Segment], k: usize) -> Option<Vec<(usize, usize)>> {
        if !alike(&made[i], &list[k]) {
            return None;
        }
        let mut found = vec![(i, k)];
        let mut free: Vec<usize> = children(list, k).collect();
        for child in children(made, i) {
            let fit = |(at, k): (usize, &usize)| Some((at, pair(made, child, list, *k)?));
            let (at, own) = free.iter().enumerate().find_map(fit)?;
            free.remove(at);
            found.extend(own);
        }
        free.is_empty().then_some(found)
    }
    let made = made.segments();
    let root = |of: &[Segment]| of.iter().position(|s| s.parent.is_none()).unwrap_or(0);
    let mut out: Vec<usize> = (0..made.len()).collect();
    for (i, k) in pair(made, root(made), list, root(list))? {
        out[i] = k;
    }
    Some(out)
}

/// Vrai si le corps est déjà sur ces appuis : le choix le rend tel quel.
pub(crate) fn already(body: &Recipe, supports: Supports) -> bool {
    Body::of(body).leg_count == supports.legs()
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Deux pattes et des bras n'en font pas quatre : refusé, jamais deviné.
    #[test]
    fn a_body_without_two_pairs_is_refused() {
        let runner = crate::samples::biped().unwrap();
        let four = balanced(&runner, Supports::Quadruped, false, |s| {
            Ok((s.body.clone(), ()))
        });
        assert_eq!(four.err(), Some(RecipeError::BadSupports));
    }
}
