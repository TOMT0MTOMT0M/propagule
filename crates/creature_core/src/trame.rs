//! Lignes de trame : les courbes de la peau où une bouche ou un œil peut glisser (spec 011).
//!
//! Les lignes ne sont que des guides. Une pièce se pose partout dans sa zone : [`seat`] dit si une
//! place y est, [`trame_spots`] en donne une grille dense, où l'écran vise.
//!
//! Tout suit les capsules de la pose de repos, pas le maillage. Chaque point porte sa coordonnée de
//! recette, à renvoyer telle quelle dans les choix du joueur.

use crate::fixed::UNIT;
use crate::head::normal_eye_mm;
use crate::layout::{Layout, PlacedSegment};
use crate::part::{dot, unit, Frame, PartKind, Place, Spot, UNDER};
use crate::recipe::{Recipe, SegmentKind};
use crate::tuning::{CROWN_ANGLE, IMPLIED_EYE_ANGLE};

/// Intervalles d'une ligne sur chaque segment.
const STEPS: u32 = 16;
/// Jusqu'où un œil avance sur le bout arrondi de la tête, en % de son rayon.
const EYES_ON_CAP_PC: i32 = 65;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum LineKind {
    /// Milieu du dessus de la tête, de la nuque au museau.
    Dorsal,
    /// Haut de la tête, à gauche de la ligne médiane.
    Crown,
    /// Flanc gauche de la tête.
    Flank,
    /// Milieu du dessous : le cou, le menton, jusqu'au bout du museau.
    Ventral,
}

impl LineKind {
    /// Une paire d'yeux posée sur une ligne médiane devient un œil unique.
    pub fn carries(self, kind: PartKind) -> bool {
        match kind {
            PartKind::Mouth => self == Self::Ventral,
            PartKind::Eye => self != Self::Ventral,
            PartKind::Nostril | PartKind::Ear => false,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct LinePoint {
    /// En mm, repère de la créature au repos (celui de [`Layout`]).
    pub position: [i32; 3],
    pub place: Place,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Line {
    pub kind: LineKind,
    /// De l'arrière vers l'avant.
    pub points: Vec<LinePoint>,
}

/// Écart permis au bord d'une zone, en pas d'attache et d'angle.
const SLACK: u8 = 1;
/// Où commence l'avant du tronc, sur l'os qui porte les pattes de devant. À régler.
const CHEST_FROM: u8 = 96;
/// Angle le plus bas d'un œil : au-delà, c'est le ventre. À régler.
const EYE_LOWEST_ANGLE: u8 = 96;
/// Plus près du dessus, les deux yeux d'une paire se toucheraient. À régler.
const EYE_PAIR_ANGLE: u8 = 14;

/// Un os où l'on peut poser une pièce.
struct Bearer {
    /// Indice dans [`Layout::segments`].
    index: usize,
    source: u8,
    /// Attache la plus reculée.
    from: u8,
}

/// Sur un crâne, du centre de l'orbite à une autre pièce, en % de l'œil normal : plus près, le globe de l'orbite, à sa
/// plus grande taille, touche ou recouvre l'œil de la seconde paire. Derrière l'orbite et au-dessus, puis vers le museau,
/// où la peau rentre loin sous la capsule de l'os. Mesuré sur les 17 têtes (spec 047, règle 9).
const ORBIT_ROOM_PC: (i32, i32) = (165, 220);
/// Les places proposées s'en tiennent un peu plus loin : l'œil normal suit la masse, donc les autres choix, et une
/// place montrée reste permise. En %.
const SHOWN_ROOM_PC: i32 = 110;

/// L'orbite gauche d'un crâne.
struct Hollow {
    /// Sur la capsule, en mm.
    center: [i32; 3],
    attach: u8,
    /// La place qu'elle prend derrière elle, puis vers le museau, en mm.
    room: (i32, i32),
}

/// Où une bouche et des yeux peuvent se poser sur ce corps : la tête, le cou et l'avant du tronc.
struct Zones<'a> {
    layout: &'a Layout,
    /// De l'arrière vers l'avant ; la tête en dernier.
    bearers: Vec<Bearer>,
    head: u8,
    /// Attache la plus avancée d'une paire d'yeux sur la tête.
    bridge: u8,
    /// `None` sans crâne.
    orbit: Option<Hollow>,
}

impl<'a> Zones<'a> {
    fn of(recipe: &Recipe, layout: &'a Layout) -> Self {
        let placed = layout.segments();
        let (throat, chest) = throat(recipe, layout);
        let bearer = |index: usize, from| Bearer {
            index,
            source: placed[index].source as u8,
            from,
        };
        let chest = chest.map(|i| bearer(i, CHEST_FROM));
        Self {
            bearers: (chest.into_iter())
                .chain(throat.into_iter().map(|i| bearer(i, 0)))
                .collect(),
            head: placed[layout.head()].source as u8,
            bridge: bridge(layout),
            orbit: orbit(recipe, layout),
            layout,
        }
    }

    /// Cette place est dans l'orbite ou contre elle. `room_pc` : part de la place qu'elle prend.
    fn in_orbit(&self, place: Place, room_pc: i32) -> bool {
        let near = || {
            let orbit = (self.orbit.as_ref()).filter(|_| place.segment == self.head)?;
            let (behind, ahead) = orbit.room;
            let room = if place.attach > orbit.attach {
                ahead
            } else {
                behind
            };
            let at = Spot::of(self.layout, place)?.position;
            let gap: [i64; 3] = std::array::from_fn(|k| i64::from(at[k] - orbit.center[k]));
            Some(dot(gap, gap) < i64::from(room * room_pc / 100).pow(2))
        };
        near().unwrap_or(false)
    }

    /// [`Self::seat`], pour une place à montrer : elle le reste quand les autres choix changent la masse.
    fn shows(&self, kind: PartKind, place: Place) -> bool {
        self.seat(kind, place) == Some(place)
            && (kind != PartKind::Eye || !self.in_orbit(place, SHOWN_ROOM_PC))
    }

    /// La règle, la seule : tout ce qui pose ou propose une place passe par ici.
    fn seat(&self, kind: PartKind, place: Place) -> Option<Place> {
        let bearer = self.bearers.iter().find(|b| b.source == place.segment)?;
        let left = place.angle.min(place.angle.wrapping_neg());
        let angle = match kind {
            PartKind::Mouth if left >= UNDER - SLACK => UNDER,
            PartKind::Eye if left < EYE_PAIR_ANGLE / 2 => 0,
            PartKind::Eye if left <= EYE_LOWEST_ANGLE + SLACK => {
                left.clamp(EYE_PAIR_ANGLE, EYE_LOWEST_ANGLE)
            }
            _ => return None,
        };
        let pair_on_head = place.segment == self.head && !angle.is_multiple_of(UNDER);
        let last = if pair_on_head { self.bridge } else { u8::MAX };
        let along = bearer.from.saturating_sub(SLACK)..=last.saturating_add(SLACK);
        let seated = along.contains(&place.attach).then_some(Place {
            attach: place.attach.clamp(bearer.from, last),
            angle,
            ..place
        })?;
        let taken = kind == PartKind::Eye && self.in_orbit(seated, 100);
        (!taken).then_some(seated)
    }
}

/// L'orbite gauche que le type de tête écrit donne à ce crâne.
fn orbit(recipe: &Recipe, layout: &Layout) -> Option<Hollow> {
    let orbit = recipe.head()?.kind.orbit();
    let skull = &layout.segments()[layout.head()];
    let reach = skull.length + skull.radius_end;
    let along = skull.length * orbit.along_pm as i32 / 1_000;
    let center = Place {
        segment: skull.source as u8,
        attach: (along * 255 / reach.max(1)).clamp(0, 255) as u8,
        angle: orbit.turn,
    };
    let eye = i32::from(normal_eye_mm(recipe)?);
    let (behind, ahead) = ORBIT_ROOM_PC;
    Some(Hollow {
        center: Spot::of(layout, center)?.position,
        attach: center.attach,
        room: (eye * behind / 100, eye * ahead / 100),
    })
}

/// La place, ramenée dans la zone de ce corps faite pour ce genre de pièce ; `None` si elle en est
/// dehors. Yeux : tête, cou et avant du tronc, partout sauf le ventre. Bouche : le milieu du
/// dessous, jusqu'au bout du museau. Un œil droit vaut l'œil gauche dont il est l'image ; trop près
/// du dessus pour une paire, il devient un œil unique. Sur un crâne, l'orbite est prise : une place d'œil qui la touche
/// est refusée.
pub fn seat(recipe: &Recipe, kind: PartKind, place: Place) -> Option<Place> {
    Zones::of(recipe, &Layout::of(recipe)).seat(kind, place)
}

/// Pas de la grille sur la tête, en millièmes de sa longueur, bout arrondi compris ; et sur le cou
/// et le tronc. À régler.
const HEAD_PITCH_PM: i32 = 28;
const BODY_PITCH_PM: i32 = 60;

/// Une place permise, à montrer au joueur.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TrameSpot {
    /// En mm, repère de la créature au repos (celui de [`Layout`]), sur la capsule de l'os.
    pub position: [i32; 3],
    /// Vers l'extérieur, de longueur 1 000.
    pub normal: [i32; 3],
    /// Point de l'axe de l'os d'où la peau se cherche, vers `position`. En mm.
    pub core: [i32; 3],
    pub place: Place,
    /// Sur la ligne médiane : un œil y est unique. Sinon la place vaut pour une paire, et l'œil
    /// droit est l'image de celui-ci par le plan `x = 0`.
    pub median: bool,
}

/// Grille dense des places permises, du côté gauche et sur la ligne médiane, sans celles qu'une
/// autre chair recouvre. Toujours dans le même ordre : de la tête vers le tronc, puis de l'arrière
/// vers l'avant de chaque os, puis du dessus vers le dessous.
pub fn trame_spots(recipe: &Recipe, kind: PartKind) -> Vec<TrameSpot> {
    let layout = Layout::of(recipe);
    let zones = Zones::of(recipe, &layout);
    let placed = layout.segments();
    let head = &placed[layout.head()];
    let mut spots = Vec::new();
    for bearer in zones.bearers.iter().rev() {
        let s = &placed[bearer.index];
        let frame = Frame::of(s);
        let on_head = bearer.source == zones.head;
        let pitch_pm = if on_head {
            HEAD_PITCH_PM
        } else {
            BODY_PITCH_PM
        };
        // En millièmes de mm.
        let pitch = (head.length + head.radius_end) * pitch_pm;
        let reach = s.length + if on_head { s.radius_end } else { 0 };
        let span = i32::from(u8::MAX - bearer.from);
        let rings = (reach * span / 255 * 1_000 / pitch).max(1);
        // Le dernier anneau d'un os est le premier du suivant.
        for ring in 0..rings + i32::from(on_head) {
            let attach = bearer.from + (span * ring / rings) as u8;
            let at = |angle| Place {
                segment: bearer.source,
                attach,
                angle,
            };
            let Some(top) = Spot::of(&layout, at(0)) else {
                continue;
            };
            for angle in around(kind, s, &top, pitch) {
                let place = at(angle);
                if !zones.shows(kind, place) {
                    continue;
                }
                let Some(spot) = Spot::of(&layout, place) else {
                    continue;
                };
                if !covered(placed, bearer.index, &spot) {
                    spots.push(on_skin(s, &frame, place, &spot));
                }
            }
        }
    }
    spots
}

/// Cette place sur sa capsule, permise ou non : le point de la grille s'il y en a un là. `None` si
/// le segment n'existe pas.
pub fn trame_spot(layout: &Layout, place: Place) -> Option<TrameSpot> {
    let source = usize::from(place.segment);
    let s = layout.segments().iter().find(|s| s.source == source)?;
    let spot = Spot::of(layout, place)?;
    Some(on_skin(s, &Frame::of(s), place, &spot))
}

/// Angles d'un anneau, à un pas l'un de l'autre sur la peau.
fn around(kind: PartKind, s: &PlacedSegment, top: &Spot, pitch: i32) -> Vec<u8> {
    if kind != PartKind::Eye {
        return vec![UNDER];
    }
    // L'anneau se referme sur le bout arrondi.
    let over = (top.along - s.length).max(0);
    let round = (top.radius * top.radius - over * over).max(0).isqrt();
    let span = i32::from(EYE_LOWEST_ANGLE - EYE_PAIR_ANGLE);
    // Un pas d'angle vaut 2 pi / 256, soit 201 / 8 192.
    let count = (round * span * 201 / 8_192 * 1_000 / pitch).max(1);
    let pairs = (0..=count).map(|k| EYE_PAIR_ANGLE + (span * k / count) as u8);
    std::iter::once(0).chain(pairs).collect()
}

fn on_skin(s: &PlacedSegment, frame: &Frame, place: Place, spot: &Spot) -> TrameSpot {
    let body = spot.along.min(s.length);
    let core: [i32; 3] =
        std::array::from_fn(|k| s.start[k] + (frame.axis[k] * i64::from(body) / UNIT) as i32);
    let radial = frame.radial(place.angle);
    let normal = if spot.along > s.length {
        std::array::from_fn(|k| i64::from(spot.position[k] - core[k]))
    } else {
        // La peau d'un os qui s'évase regarde vers son bout fin.
        let (long, taper) = (
            i64::from(s.length),
            i64::from(s.radius_start - s.radius_end),
        );
        std::array::from_fn(|k| radial[k] * long + frame.axis[k] * taper)
    };
    TrameSpot {
        position: spot.position,
        normal: unit(normal).map(|c| (c * 1_000 / UNIT) as i32),
        core,
        place,
        median: place.angle.is_multiple_of(UNDER),
    }
}

/// Ce point est dans la chair d'un autre os. Les os d'axe voisins se fondent l'un dans l'autre : là,
/// la peau n'est qu'un peu plus loin sur le même rayon. Un pédoncule ou un pétale, bien plus fin que
/// l'os qui porte la place, ne la cache pas : il porte l'œil au lieu de le recouvrir.
fn covered(placed: &[PlacedSegment], own: usize, spot: &Spot) -> bool {
    let p = spot.position.map(i64::from);
    placed.iter().enumerate().any(|(i, s)| {
        let next = s.parent == Some(own) || placed[own].parent == Some(i);
        let joined = i == own || (next && s.kind == SegmentKind::Axis);
        if joined || s.radius_start.max(s.radius_end) * 2 < spot.radius {
            return false;
        }
        let way: [i64; 3] = std::array::from_fn(|k| i64::from(s.end[k] - s.start[k]));
        let from: [i64; 3] = std::array::from_fn(|k| p[k] - i64::from(s.start[k]));
        let long = dot(way, way).max(1);
        let along = dot(from, way).clamp(0, long);
        let off: [i64; 3] = std::array::from_fn(|k| from[k] - way[k] * along / long);
        let flare = i64::from(s.radius_end - s.radius_start);
        let radius = i64::from(s.radius_start) + flare * along / long;
        // Au ras de la peau, l'arrondi au mm ne compte pas.
        dot(off, off) < (radius - 2).max(0).pow(2)
    })
}

/// Le cou, de l'arrière vers l'avant, tête comprise ; puis l'os du tronc d'où il part, le premier
/// qui porte un membre dédoublé.
fn throat(recipe: &Recipe, layout: &Layout) -> (Vec<usize>, Option<usize>) {
    let placed = layout.segments();
    let head = layout.head();
    let carries_limbs = |i: usize| {
        let limb = |s: &crate::Segment| s.mirrored && s.parent == Some(placed[i].source as u8);
        recipe.segments().iter().any(limb)
    };
    let mut throat = vec![head];
    let mut at = placed[head].parent;
    while let Some(i) = at.filter(|i| !carries_limbs(*i)) {
        throat.insert(0, i);
        at = placed[i].parent;
    }
    (throat, at)
}

/// Les yeux avancent sur l'arrondi du bout de la tête, mais s'arrêtent avant qu'une paire se touche.
fn bridge(layout: &Layout) -> u8 {
    let head = &layout.segments()[layout.head()];
    let (length, round) = (head.length, head.radius_end);
    ((length + round * EYES_ON_CAP_PC / 100) * 255 / (length + round)) as u8
}

/// Sur un crâne, une ligne d'yeux s'interrompt à l'orbite : elle revient alors en deux morceaux de même genre.
pub fn trame_lines(recipe: &Recipe) -> Vec<Line> {
    let layout = Layout::of(recipe);
    let zones = Zones::of(recipe, &layout);
    let placed = layout.segments();
    let head = layout.head();
    let (throat, _) = throat(recipe, &layout);
    let bridge = bridge(&layout);
    let line = |kind: LineKind, segments: &[usize], angle: u8, last: u8| Line {
        kind,
        points: (segments.iter())
            .flat_map(|i| (0..=STEPS).map(move |step| (*i, step)))
            .filter_map(|(i, step)| {
                let place = Place {
                    segment: placed[i].source as u8,
                    attach: (u32::from(last) * step / STEPS) as u8,
                    angle,
                };
                let position = Spot::of(&layout, place)?.position;
                Some(LinePoint { position, place })
            })
            .collect(),
    };
    let whole = [
        line(LineKind::Dorsal, &[head], 0, u8::MAX),
        line(LineKind::Crown, &[head], CROWN_ANGLE, bridge),
        line(LineKind::Flank, &[head], IMPLIED_EYE_ANGLE, bridge),
        line(LineKind::Ventral, &throat, UNDER, u8::MAX),
    ];
    let free = |line: &Line, point: &LinePoint| {
        !line.kind.carries(PartKind::Eye) || !zones.in_orbit(point.place, SHOWN_ROOM_PC)
    };
    (whole.iter())
        .flat_map(|line| {
            let runs = (line.points).chunk_by(|a, b| free(line, a) == free(line, b));
            runs.filter(|run| free(line, &run[0])).map(|run| Line {
                kind: line.kind,
                points: run.to_vec(),
            })
        })
        .collect()
}
