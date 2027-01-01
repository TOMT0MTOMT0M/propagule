//! La queue que le joueur choisit (la Trame, temps 1) : sa longueur et son port. En entiers.
//!
//! Elle part du bassin, dans son axe, et remplace celle du corps hérité : elle en garde le profil,
//! la chair et les nageoires, étirés ou tassés. Ce qu'elle change se lit dans
//! [`creature_core::Capabilities`] ; aucun bonus n'est écrit ici.

use crate::brood::Parts;
use crate::shape::{axis_of, braced, choice_enum};
use creature_core::tissue::{Joint, Veil, VeilKind};
use creature_core::{
    Body, Capabilities, Direction, Layout, Part, Place, PlacedSegment, Recipe, RecipeError,
    Segment, SegmentKind,
};

choice_enum!(
    /// Longueur de la queue.
    Tail { Absent = 1, Short = 2, Long = 3 }
);
choice_enum!(
    /// Port de la queue.
    Carriage { Low = 1, Level = 2, Raised = 3 }
);

/// À régler. Longueur en millièmes du tronc sans la tête ; la courte se compte hors du bassin, qui en
/// cache la base, et dépasse de [`SHOWN_PM`] le bout des ailes repliées ; la longue vaut au moins
/// [`LONGER_PM`] de la queue héritée.
pub const SHORT_PM: u32 = 300;
const SHOWN_PM: u32 = 100;
pub const LONG_PM: u32 = 1_100;
pub const LONGER_PM: u32 = 1_350;
/// Une queue étirée s'épaissit d'autant, dans ces bornes : sa part de l'héritée, celle du bassin.
const THICKER_PM: u32 = 1_300;
const RUMP_PM: u32 = 850;
const SHORT_BONES: usize = 2;
const LONG_BONES: usize = 8;
/// Queue d'un corps qui n'en a pas : rayon de la base et de la pointe, en millièmes de celui du
/// bassin.
const NEW_RADII_PM: [u32; 2] = [RUMP_PM, 150];

/// Pentes de 5 en 5 degrés, en millièmes.
const SLOPES: [i32; 15] = [
    0, 87, 176, 268, 364, 466, 577, 700, 839, 1_000, 1_192, 1_428, 1_732, 2_145, 2_747,
];
/// Une queue dressée part à 30° et se relève de 5° par os : la pose n'en plie pas davantage
/// (`rig::ends`). Une queue basse part au plus à 35°, un peu plus si elle a beaucoup d'os, et se
/// redresse d'autant, jusqu'à l'horizontale : son bout ne remonte jamais.
const RAISED_FROM: i32 = 6;
const LOW_FROM: i32 = 7;
/// Si la garde manque, une queue basse raccourcit : ce qu'il en reste, en millièmes.
const LOW_CUTS_PM: [u32; 4] = [1_000, 800, 700, 600];
/// Ce dont son bout descend sous sa base, pour se lire basse : en millièmes de la hauteur du bassin,
/// ou de sa propre longueur si elle est trop courte pour cela. Pas plus que [`LOW_MOST_PM`] : en
/// montée, elle toucherait.
const LOW_DROP_PM: i32 = 150;
const LOW_MOST_PM: i32 = 350;
const LOW_DROP_OWN_PM: i32 = 400;
/// Ce qu'une queue basse laisse sous elle, en millièmes de la hauteur du bassin : la marge, et ce
/// que la croupe descend quand la marche démarre ; puis ce que le bout plonge de plus, en millièmes
/// de la queue, davantage si elle est trop courte pour se courber. Un corps haut sur des appuis
/// rapprochés bascule davantage : [`LOW_TIP_PM`] et le plongeon du bout se multiplient par sa hauteur
/// sur l'écart de ses appuis, 1 au plus. Calé sur 150 queues mesurées au pas.
const LOW_MARGIN_PM: i32 = 120;
const LOW_DIP_PM: i32 = 310;
const LOW_TIP_PM: i32 = 110;
const LOW_SWING_PM: i32 = 160;
const LOW_STIFF_SWING_PM: i32 = 240;

/// Le corps, avec cette queue. Refusé ([`RecipeError::BadTail`]) : un port sans queue, une queue
/// qui porte un membre, ou qui toucherait le sol, briserait les pattes ou ferait basculer le corps.
pub fn retailed(
    body: &Recipe,
    tail: Option<Tail>,
    carriage: Option<Carriage>,
) -> Result<Recipe, RecipeError> {
    if (tail, carriage) == (None, None) {
        return Ok(body.clone());
    }
    let segments = body.segments();
    let (spine, old) = axis_of(body);
    let grown = match tail {
        Some(Tail::Absent) => Vec::new(),
        None => old.iter().map(|i| segments[*i]).collect(),
        Some(length) => {
            let trunk = long(segments, &spine[..trunk_bones(body, &spine)]);
            let hidden = wings_behind(body, spine[0]);
            stretched(&segments[spine[0]], &old, segments, (trunk, hidden), length)
        }
    };
    if grown.is_empty() && carriage.is_some() {
        return Err(RecipeError::BadTail);
    }
    let Some(way) = carriage else {
        return seated(body, &old, grown);
    };
    let carried = |bones: &[Segment], from: i32, step: i32, to: i32| {
        let bend = |(k, s): (usize, &Segment)| {
            let turn = (from + step * k as i32).min(to);
            let slope = SLOPES[(turn.unsigned_abs() as usize).min(SLOPES.len() - 1)];
            let direction = Direction::from_vector([0, slope * turn.signum(), -1_000]);
            let direction = direction.unwrap_or(s.direction);
            Segment { direction, ..*s }
        };
        seated(body, &old, bones.iter().enumerate().map(bend).collect())
    };
    match way {
        Carriage::Level => carried(&grown, 0, 0, 0),
        Carriage::Raised => carried(&grown, RAISED_FROM, 1, i32::MAX),
        // Aussi longue, puis aussi basse, que les pattes le permettent.
        Carriage::Low => {
            let steepest = LOW_FROM + (grown.len() as i32 - SHORT_BONES as i32).max(0) / 2;
            for cut in LOW_CUTS_PM {
                let bones: Vec<Segment> = grown.iter().map(|s| shortened(s, cut)).collect();
                for from in (1..=steepest).rev() {
                    let made = carried(&bones, -from, 1, 0);
                    if made.as_ref().is_ok_and(|m| hangs_clear(m) && hangs_low(m)) {
                        return made;
                    }
                }
            }
            Err(RecipeError::BadTail)
        }
    }
}

/// Combien d'os de `spine` font le tronc, qui donne sa longueur à la queue : tous sauf la tête. Sous un crâne
/// écrit, le cou n'en est pas non plus : il allongerait la queue jusqu'à terre.
fn trunk_bones(body: &Recipe, spine: &[usize]) -> usize {
    let limbed = |i: &usize| {
        let on = |s: &Segment| s.kind == SegmentKind::Limb && s.parent.map(usize::from) == Some(*i);
        body.segments().iter().any(on)
    };
    let chest = spine
        .iter()
        .rposition(limbed)
        .filter(|_| body.head().is_some());
    chest.map_or(spine.len() - 1, |i| (i + 1).min(spine.len() - 1))
}

/// Le même os, plus court ; sa nageoire se tasse deux fois plus, c'est elle qui toucherait.
fn shortened(s: &Segment, pm: u32) -> Segment {
    let of = |v: u16| (u32::from(v) * pm / 1_000) as u16;
    let mut s = *s;
    s.length = of(s.length).max(20);
    if let Some(veil) = &mut s.tissue.veil {
        (veil.width_start, veil.width_end) = (of(of(veil.width_start)), of(of(veil.width_end)));
    }
    s
}

/// De combien les ailes au repos dépassent derrière le bassin, en mm.
fn wings_behind(body: &Recipe, rump: usize) -> u32 {
    let segments = body.segments();
    let winged = |i: usize| {
        let up = |i: &usize| segments[*i].parent.map(usize::from);
        std::iter::successors(Some(i), up)
            .take_while(|i| segments[*i].kind == SegmentKind::Limb)
            .filter_map(|i| segments[i].tissue.veil)
            .any(|v| matches!(v.kind, VeilKind::Membrane | VeilKind::Plumage))
    };
    let layout = Layout::of(body);
    let placed = || layout.segments().iter();
    let tips = placed().filter(|s| winged(s.source)).map(|s| s.end[2]);
    let from = placed().find(|s| s.source == rump).map(|s| s.start[2]);
    let behind = from.zip(tips.min()).map_or(0, |(from, tip)| from - tip);
    behind.max(0) as u32
}

/// Rang, dans `before`, de chaque segment de `after`, qui en est le même corps à la queue près.
/// `None` : un os de queue. L'ordre canonique range la queue parmi les branches du bassin, sans
/// changer celui des autres.
pub(crate) fn kept(before: &Recipe, after: &Recipe) -> Vec<Option<u8>> {
    let tail = axis_of(before).1;
    let mut own = (0..before.segments().len()).filter(|i| !tail.contains(i));
    let tail = axis_of(after).1;
    (0..after.segments().len())
        .map(|i| if tail.contains(&i) { None } else { own.next() })
        .map(|i| i.map(|i| i as u8))
        .collect()
}

fn long(segments: &[Segment], own: &[usize]) -> u32 {
    own.iter().map(|i| u32::from(segments[*i].length)).sum()
}

/// Les os de la nouvelle queue, au port de l'ancienne ; droits s'il n'y en avait pas.
fn stretched(
    rump: &Segment,
    old: &[usize],
    segments: &[Segment],
    (trunk, hidden): (u32, u32),
    tail: Tail,
) -> Vec<Segment> {
    let of = |v: u32, pm: u32| v * pm / 1_000;
    let model: Vec<Segment> = if old.is_empty() {
        vec![bare(rump)]
    } else {
        old.iter().map(|i| segments[*i]).collect()
    };
    let was = long(segments, old);
    let (length, bones) = match tail {
        Tail::Long => (of(trunk, LONG_PM).max(of(was, LONGER_PM)), LONG_BONES),
        _ => {
            let bare = of(trunk, SHORT_PM) + u32::from(rump.radius_start);
            let past_wings = if hidden > 0 {
                hidden + of(trunk, SHOWN_PM)
            } else {
                0
            };
            (bare.max(past_wings), SHORT_BONES)
        }
    };
    let widest = of(u32::from(rump.radius_start) * 1_000, RUMP_PM);
    let thick_pm = (length * 1_000 / was.max(1))
        .min(THICKER_PM)
        .min(widest / u32::from(model[0].radius_start).max(1))
        .max(1_000);
    // Une queue tassée tasse aussi ses nageoires.
    let fin_pm = (length * 1_000 / was.max(1)).clamp(500, 1_000);
    let (n, m) = (model.len(), bones);
    // Positions en `1 / (n · m)` de la queue : l'os `j` du modèle va de `j · m` à `(j + 1) · m`.
    let between = |at: usize, j: usize, from: u16, to: u16| {
        let step = at.clamp(j * m, (j + 1) * m) - j * m;
        let (from, to) = (u32::from(from), u32::from(to));
        ((from * (m - step) as u32 + to * step as u32) / m as u32) as u16
    };
    let radius = |at: usize| {
        let j = (at / m).min(n - 1);
        let own = between(at, j, model[j].radius_start, model[j].radius_end);
        of(own.into(), thick_pm) as u16
    };
    let fin = |at: usize| {
        let away = |j: &usize| (j * m).saturating_sub(at) + at.saturating_sub((j + 1) * m);
        let finned = (0..n).filter(|j| model[*j].tissue.veil.is_some());
        let width = finned.min_by_key(away).and_then(|j| {
            let veil = model[j].tissue.veil?;
            Some(between(at, j, veil.width_start, veil.width_end))
        });
        of(width.unwrap_or(0).into(), fin_pm) as u16
    };
    (0..m)
        .map(|k| {
            let (start, end) = (k * n, (k + 1) * n);
            let mut s = model[(start + end) / 2 / m];
            s.length = (length / m as u32).clamp(20, 4_000) as u16;
            (s.radius_start, s.radius_end) = (radius(start).max(3), radius(end).max(3));
            if let Some(veil) = &mut s.tissue.veil {
                *veil = Veil {
                    width_start: fin(start),
                    width_end: fin(end),
                    ..*veil
                };
            }
            s
        })
        .collect()
}

/// La queue d'un corps qui n'en a pas : la chair du bassin, qui s'affine.
fn bare(rump: &Segment) -> Segment {
    let of = |pm: u32| (u32::from(rump.radius_start) * pm / 1_000).max(3) as u16;
    let mut s = *rump;
    s.direction = Direction::from_vector([0, 0, -1]).unwrap_or(s.direction);
    (s.radius_start, s.radius_end) = (of(NEW_RADII_PM[0]), of(NEW_RADII_PM[1]));
    s.tissue.joint = Joint::Ball;
    (s.tissue.veil, s.tissue.claws, s.tissue.organ) = (None, None, None);
    s
}

/// Le corps sans ses os de queue `old`, puis avec ceux-ci, bout à bout depuis le bassin.
fn seated(body: &Recipe, old: &[usize], tail: Vec<Segment>) -> Result<Recipe, RecipeError> {
    let own: Vec<usize> = (0..body.segments().len())
        .filter(|i| !old.contains(i))
        .collect();
    // Un os, une pièce ou un membre porté par l'ancienne queue n'a plus de place.
    let moved = |of: u8| own.iter().position(|i| *i == usize::from(of));
    let moved = |of: u8| moved(of).map(|i| i as u8).ok_or(RecipeError::BadTail);
    let mut segments = Vec::new();
    for i in &own {
        let s = body.segments()[*i];
        let parent = s.parent.map(moved).transpose()?;
        segments.push(Segment { parent, ..s });
    }
    let root = segments.iter().position(|s| s.parent.is_none());
    let mut on = (root.unwrap_or(0), 0);
    for s in tail {
        segments.push(Segment {
            parent: Some(on.0 as u8),
            kind: SegmentKind::Axis,
            mirrored: false,
            attach: on.1,
            ..s
        });
        on = (segments.len() - 1, 255);
    }
    let parts = body.parts().iter().map(|p| {
        let segment = moved(p.place.segment)?;
        let place = Place { segment, ..p.place };
        Ok(Part { place, ..*p })
    });
    let parts = parts.collect::<Result<Vec<_>, _>>()?;
    let made = braced(body.remade(segments, parts)?)?;
    let legs = Body::of(body).leg_count;
    stands(&made, legs)
        .then_some(made)
        .ok_or(RecipeError::BadTail)
}

/// Les mêmes pattes, des os qui tiennent, le poids entre les appuis, et rien de la queue sous les
/// pieds.
fn stands(body: &Recipe, legs: u32) -> bool {
    let measured = Body::of(body);
    let (rear, front) = measured.stance_z_mm;
    measured.leg_count == legs
        && !Capabilities::from_body(&measured).ground.fragile
        && (rear..=front).contains(&measured.center_of_mass_mm[2])
        && clearance(body).is_none_or(|(tail, _)| tail.iter().all(|low| *low >= 0))
}

/// Une queue basse garde sous elle de quoi marcher, de plus en plus vers le bout.
fn hangs_clear(body: &Recipe) -> bool {
    let Some((tail, rump)) = clearance(body) else {
        return true;
    };
    let (rear, front) = Body::of(body).stance_z_mm;
    let tips = (rump * 1_000 / (front - rear).max(1)).min(1_000);
    let bones = tail.len() as i32;
    let length = long(body.segments(), &axis_of(body).1) as i32;
    let sinks = rump * (LOW_MARGIN_PM + LOW_DIP_PM + LOW_TIP_PM * tips / 1_000) / 1_000;
    let swing_pm = if tail.len() > SHORT_BONES {
        LOW_SWING_PM
    } else {
        LOW_STIFF_SWING_PM
    };
    let swings = length * swing_pm / 1_000 * tips / 1_000;
    let wants = |k: i32| sinks + swings * k / bones;
    tail.iter().zip(1..).all(|(low, k)| *low >= wants(k))
}

/// Son bout est nettement sous sa base, donc sous celui d'une queue droite.
fn hangs_low(body: &Recipe) -> bool {
    let layout = Layout::of(body);
    let placed = |i: &usize| layout.segments().iter().find(|s| s.source == *i);
    let (_, tail) = axis_of(body);
    let ends = (tail.first().and_then(placed), tail.last().and_then(placed));
    let (Some(first), Some(last), Some((_, rump))) = (ends.0, ends.1, clearance(body)) else {
        return true;
    };
    let length = long(body.segments(), &tail) as i32;
    let wants = (rump * LOW_DROP_PM).min(length * LOW_DROP_OWN_PM) / 1_000;
    (wants..=rump * LOW_MOST_PM / 1_000).contains(&(first.start[1] - last.end[1]))
}

/// Hauteurs au-dessus des pieds, en mm : sous le bout de chaque os de la queue, nageoires comprises,
/// et au milieu du bassin. `None` sans queue ou sans patte.
fn clearance(body: &Recipe) -> Option<(Vec<i32>, i32)> {
    let layout = Layout::of(body);
    let feet = Parts::of(body.segments()).foot;
    let placed = || layout.segments().iter();
    let soles = placed().filter(|s| feet[s.source]);
    let sole = soles.map(|s| s.end[1] - s.radius_end).min()?;
    let (spine, tail) = axis_of(body);
    let below = |s: &PlacedSegment| {
        let veil = body.segments()[s.source].tissue.veil;
        s.radius_end
            .max(veil.map_or(0, |v| i32::from(v.width_end) / 2))
    };
    let lows = tail.iter().filter_map(|i| {
        let s = placed().find(|s| s.source == *i)?;
        Some(s.end[1] - below(s) - sole)
    });
    let lows: Vec<i32> = lows.collect();
    let rump = placed().find(|s| s.source == spine[0])?;
    (!lows.is_empty()).then_some((lows, rump.start[1] - sole))
}
