//! Avants du corps partagés : par la faune tirée ([`crate::fauna`]) et par les corps de départ
//! ([`crate::families`]). Jamais de museau : la bouche est dessous, au bout d'une trompe ou au
//! milieu d'une étoile. Les proportions vivent ici ; chaque appelant y met son échelle.

use crate::samples::Draft;
use creature_core::part::{PART_SIZE_RANGE, UNDER};
use creature_core::tissue::Joint;
use creature_core::{Part, PartKind, Place, SegmentKind};

/// L'avant du corps : où vont la bouche et les yeux.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Front {
    /// Un dôme, des yeux en grappe.
    Dome,
    /// Des yeux au bout de pédoncules courts.
    Stalks,
    /// Pas de tête : les yeux sur le tronc, la bouche au bout d'une trompe.
    Siphon,
    /// Un bouclier en croissant, les yeux dessus, la bouche dessous.
    Shield,
    /// Pas de tête : une rangée d'yeux le long du tronc.
    Bare,
    /// Pas de tête : un mât court porte trois yeux qui font le tour de l'horizon.
    Turret,
    /// Des rayons charnus autour de la bouche.
    Star,
    // De vrais crânes, avec un museau : ceux des bâtis de la faune.
    /// Brouteur : longue tête, bout large.
    Wedge,
    /// Coureur de proies : long museau étroit.
    Snout,
    /// Tueur d'une morsure : crâne rond, mâchoire courte.
    Short,
    /// Rongeur : joues pleines, museau court.
    Gnaw,
    /// Tout-venant : gueule large d'un bout à l'autre.
    Broad,
    /// Fouille-insectes : museau en tube.
    Taper,
}

impl Front {
    /// Une tête ordinaire : un crâne, une mâchoire, rien qui pousse dessus.
    pub fn is_skull(self) -> bool {
        use Front::{Broad, Gnaw, Short, Snout, Taper, Wedge};
        matches!(self, Wedge | Snout | Short | Gnaw | Broad | Taper)
    }

    /// Longueur de la fente, en % de l'os du crâne : celle du type à la plus longue bouche de cet avant
    /// (`heads::measures`, `mouth` fois `reach`). Plus longue que la sienne, la peau l'arrête à la commissure.
    pub(crate) fn gape(self) -> Option<i32> {
        match self {
            // L'élan.
            Front::Wedge => Some(52),
            Front::Gnaw => Some(30),
            // L'ours.
            Front::Short => Some(62),
            // Le lévrier.
            Front::Snout | Front::Broad => Some(73),
            Front::Taper => Some(56),
            _ => None,
        }
    }
}

/// Attache des pédoncules sur l'os de la tête.
pub(crate) const STALK: i32 = 150;
/// Le mât de [`Front::Turret`] : direction, longueur et rayons en % du rayon du tronc.
pub(crate) const MAST: ([i32; 3], i32, (i32, i32)) = ([0, 1_000, 160], 135, (34, 46));
/// Attache des yeux sur le mât.
pub(crate) const MAST_EYES: i32 = 150;

/// De la chair soudée qui pousse sur la tête, des deux côtés.
pub(crate) struct Sprout {
    /// Attache sur la tête ; `None` : au bout de la pousse précédente.
    pub on: Option<u8>,
    pub way: [i32; 3],
    /// Dans l'unité du rayon `r` donné à [`sprouts`].
    pub length: i32,
    pub radii: (i32, i32),
}

/// Ce qui pousse sur une tête de rayon `r`, dont l'axe monte de `rise` millièmes. `stalk` : angle
/// des pédoncules depuis le dessus, portée en % de `r`. `count` : paires de rayons de l'étoile.
pub(crate) fn sprouts(
    front: Front,
    r: i32,
    rise: i32,
    stalk: (u8, i32),
    count: i32,
) -> Vec<Sprout> {
    // Dans le plan perpendiculaire à la tête : de côté, et vers le dessus.
    let across = |x: i32, y: i32, ahead: i32| [x, y, ahead - y * rise / 1_000];
    match front {
        Front::Stalks => {
            let up = match stalk.0 {
                56 => 199,
                48 => 414,
                32 => 1_000,
                _ => 1_870,
            };
            vec![Sprout {
                on: Some(STALK as u8),
                way: across(1_000, up, 0),
                length: r * stalk.1 / 100,
                radii: (r * 22 / 100, r * 31 / 100),
            }]
        }
        // Un seul croissant : le bras de côté, puis la corne qui file vers l'arrière.
        Front::Shield => vec![
            Sprout {
                on: Some(160),
                way: across(1_000, 0, 60),
                length: r * 150 / 100,
                radii: (r * 66 / 100, r * 46 / 100),
            },
            Sprout {
                on: None,
                way: [420, 60, -1_000],
                length: r * 170 / 100,
                radii: (r * 46 / 100, r * 14 / 100),
            },
        ],
        Front::Star => {
            let around: &[(i32, i32)] = match count {
                3 => &[(500, 866), (1_000, 0), (500, -866)],
                4 => &[(383, 924), (924, 383), (924, -383), (383, -924)],
                _ => &[(309, 951), (809, 588), (1_000, 0), (809, -588), (309, -951)],
            };
            let ray = |(x, y): &(i32, i32)| Sprout {
                on: Some(235),
                way: across(*x, *y, 750),
                length: r * 230 / 100,
                radii: (r * 24 / 100, r * 9 / 100),
            };
            around.iter().map(ray).collect()
        }
        _ => Vec::new(),
    }
}

fn part_size(mm: i32) -> u16 {
    (mm as u16).clamp(PART_SIZE_RANGE.0, PART_SIZE_RANGE.1)
}

impl Draft {
    /// De la chair portée par l'axe, sans articulation ni muscle. Un segment dont le parent est
    /// déjà dédoublé ne se dédouble pas.
    pub(crate) fn lobe(
        &mut self,
        on: (usize, u8),
        way: [i32; 3],
        length: u16,
        radii: (u16, u16),
    ) -> usize {
        let from_axis = self.segments[on.0].kind == SegmentKind::Axis;
        let i = self.add(SegmentKind::Limb, on, way, length, radii);
        self.segments[i].mirrored = from_axis;
        self.segments[i].tissue.joint = Joint::Fused;
        self.segments[i].tissue.push.bulk = 0;
        i
    }

    /// Un œil, ou une paire. `angle` : 0 le dessus, 64 le flanc ; sur ce qui se dresse, compté
    /// depuis l'avant. `big` : diamètre en % du rayon de ce qui le porte.
    pub(crate) fn eye(
        &self,
        (segment, attach): (usize, i32),
        angle: u8,
        big: i32,
        paired: bool,
    ) -> Part {
        let s = &self.segments[segment];
        // Sur ce qui se dresse, le « dessus » est la nuque.
        let [_, up, ahead] = s.direction.components().map(i8::unsigned_abs);
        let angle = if up > ahead { UNDER - angle } else { angle };
        let (start, end) = (i32::from(s.radius_start), i32::from(s.radius_end));
        let here = start + (end - start) * attach / 255;
        Part {
            kind: PartKind::Eye,
            place: Place {
                segment: segment as u8,
                attach: attach as u8,
                angle,
            },
            size: part_size(here * big / 100),
            mirrored: paired,
        }
    }

    /// La bouche, dessous. `wide` : longueur de la fente en % du plus fort rayon de l'os.
    pub(crate) fn mouth(&self, segment: usize, attach: u8, wide: i32) -> Part {
        let s = &self.segments[segment];
        let radius = i32::from(s.radius_start.max(s.radius_end));
        Part {
            kind: PartKind::Mouth,
            place: Place {
                segment: segment as u8,
                attach,
                angle: UNDER,
            },
            size: part_size(radius * wide / 100),
            mirrored: false,
        }
    }

    /// La bouche d'un crâne, dessous : `share`, longueur de la fente en % de l'os. Sur le rayon, une grosse bête au
    /// long museau n'aurait qu'une petite bouche au bout.
    pub(crate) fn jaws(&self, segment: usize, attach: u8, share: i32) -> Part {
        let long = i32::from(self.segments[segment].length);
        Part {
            size: part_size(long * share / 100),
            ..self.mouth(segment, attach, 100)
        }
    }

    /// Dresse un mât sur l'axe, à l'échelle du bout du segment qui le porte. `tall`,
    /// `thick` : hauteur et épaisseur en % de celles de [`MAST`], pour dépasser d'un tronc épais.
    pub(crate) fn mast(&mut self, on: (usize, u8), tall: i32, thick: i32) -> usize {
        let girth = i32::from(self.segments[on.0].radius_end);
        let size = |percent: i32, by: i32| (girth * percent * by / 10_000) as u16;
        let (way, length, (start, end)) = MAST;
        let radii = (size(start, thick), size(end, thick));
        self.add(SegmentKind::Axis, on, way, size(length, tall), radii)
    }

    /// Fait pousser cet avant sur la tête `head`, d'axe `[0, rise, 1000]`, à l'échelle de son bout.
    pub(crate) fn grow_front(
        &mut self,
        front: Front,
        head: usize,
        rise: i32,
        stalk: (u8, i32),
        count: i32,
    ) {
        let r = i32::from(self.segments[head].radius_end);
        let norm = (1_000_000 + rise * rise).isqrt();
        let mut last = head;
        // Écrit pour une tête droite, puis tourné avec elle : une tête peut plonger à pic.
        for s in sprouts(front, r, 0, stalk, count) {
            let [x, y, z] = s.way;
            let way = [x * norm / 1_000, y + z * rise / 1_000, z - y * rise / 1_000];
            let on = s.on.map_or((last, 255), |attach| (head, attach));
            let radii = (s.radii.0 as u16, s.radii.1 as u16);
            last = self.lobe(on, way, s.length as u16, radii);
        }
    }
}
