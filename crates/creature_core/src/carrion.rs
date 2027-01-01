//! Ce qu'une carcasse offre à une gueule, et ce qu'une gueule y prend (spec 054, annexe).
//!
//! En entiers : la règle lit ces nombres, l'image aussi. Le calcul vit dans `creature_mesh` et part de
//! la peau, qui n'est pas la même au bit près d'une machine à l'autre : la table de l'hôte fait foi.
//!
//! Repère de `Spot::at_mm` : celui de la peau au repos, les pieds sur `y = 0` ; X à gauche, Y en haut, Z
//! vers l'avant.

mod strip;

pub use strip::{Grip, Strip};

/// Places le long d'un os, et secteurs autour de lui.
pub const PLACES: usize = 5;
pub const SECTORS: usize = 8;
/// Directions de l'encombrement couché, une tous les 30°.
pub const BEARINGS: usize = 12;
/// Une bouchée écrit son os sur 0 à 79.
pub const MOST_BONES: usize = 80;

/// Un tour, en millièmes, puis en millionièmes de radian.
const TURN_PM: i64 = 1_000;
const TURN_URAD: i64 = 6_283_185;

/// La forme de l'empreinte. Codes figés : une forme s'ajoute au bout.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[repr(u8)]
pub enum MouthShape {
    /// Croissant : puma, hyène, blaireau, salamandre.
    Crescent = 0,
    /// Sillon : loup, lévrier, renard, roussette, ours, varan.
    Furrow = 1,
    /// Coupe d'incisives : brouteurs, rongeurs, trompes.
    Incisors = 2,
    /// Entaille : tous les becs.
    Notch = 3,
    /// Trou : tamanoir, tatou, échidné, étoile, bouche sans crâne.
    Hole = 4,
}

impl MouthShape {
    pub fn code(self) -> u8 {
        self as u8
    }

    pub fn from_code(code: u8) -> Option<Self> {
        let all = [
            Self::Crescent,
            Self::Furrow,
            Self::Incisors,
            Self::Notch,
            Self::Hole,
        ];
        all.get(usize::from(code)).copied()
    }
}

/// La bouche d'un mangeur : une espèce, ou le corps du joueur.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Mouth {
    /// Largeur de la mâchoire, sur la ligne des lèvres. 1 à 3 000.
    pub jaw_mm: u16,
    /// De la lèvre à la commissure, telle que la peau la montre. 1 à 3 000.
    pub mouth_mm: u16,
    /// Écart des lèvres, gueule ouverte. 1 à 3 000.
    pub gape_mm: u16,
    pub shape: MouthShape,
}

/// Un des 40 points d'un os.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Spot {
    /// Sur la peau au repos. ±20 000.
    pub at_mm: [i16; 3],
    /// Vers où la peau regarde ici, au repos, longueur 127. Nulle sans peau.
    pub way: [i8; 3],
    /// De la peau à l'os dessiné ; au flanc, aux côtes. 0 à 3 000.
    pub flesh_mm: u16,
    /// Cet os porte de la peau ici. Faux : tout le reste vaut 0 et ne se lit pas.
    pub has_skin: bool,
    /// Contre le sol, corps couché sur un sol plat : [flanc gauche posé, flanc droit posé]. Voir [`flank`].
    pub grounded: [bool; 2],
}

/// Un os de la carcasse. Son rang dans [`FleshTable::bones`] est celui de `Layout::segments`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BoneFlesh {
    /// Toujours plus petit que le rang de cet os. `None` : la racine seule.
    pub parent: Option<u8>,
    /// 1 et plus.
    pub length_mm: u16,
    /// Rayon de l'os dessiné, au milieu du fût. 1 et plus.
    pub bone_mm: u16,
    /// Bornes de `along_pm`, la basse strictement sous la haute. -8 000 à 8 000.
    pub along_pm: [i16; 2],
    /// Sa chair, sans double compte avec ses voisins. 0 : attache d'épaule ou de hanche, à traverser.
    pub flesh_cm3: u32,
    /// Écailles ou plaques, ou cuirasse de 3 mm ou plus à cet os.
    pub thick: bool,
    /// `spots[place][secteur]`. Place `p` : à `(2p + 1) / 10` entre les bornes ; secteur `s` : au tour
    /// `125 × s`.
    pub spots: [[Spot; SECTORS]; PLACES],
}

/// La peau entre les points de la table.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Near {
    pub at_mm: [i16; 3],
    pub flesh_mm: u16,
}

impl BoneFlesh {
    /// `along_pm` de la place `place`.
    pub fn along_of(&self, place: usize) -> i16 {
        let [low, high] = self.along_pm.map(i64::from);
        let part = 2 * place.min(PLACES - 1) as i64 + 1;
        (low + (high - low) * part / (2 * PLACES as i64)) as i16
    }

    /// Entre les quatre points voisins. Le long de l'os, rien au-delà de la première et de la dernière
    /// place ; autour, le secteur 7 rejoint le 0. Un point sans peau ne pèse rien : `None` si aucun de
    /// ceux qui pèsent ici n'en a. Arrondi au plus proche, moitié vers le haut. `along_pm` hors bornes :
    /// ramené dedans.
    pub fn near(&self, along_pm: i16, turn_pm: u16) -> Option<Near> {
        let [low, high] = self.along_pm.map(i64::from);
        // En dixièmes de la longueur entre les bornes : deux par place, la première à un dixième.
        let wide = 2 * (high - low).max(1);
        let most = (PLACES as i64 - 1) * wide;
        let far = (i64::from(along_pm) - low) * 2 * PLACES as i64 - wide / 2;
        let far = far.clamp(0, most);
        let (place, ahead) = ((far / wide) as usize, far % wide);
        let sector = TURN_PM / SECTORS as i64;
        let turn = i64::from(turn_pm) % TURN_PM;
        let (left, round) = ((turn / sector) as usize, turn % sector);
        let (mut total, mut sum) = (0, [0; 4]);
        for (p, along) in [(place, wide - ahead), (place + 1, ahead)] {
            for (s, across) in [(left, sector - round), (left + 1, round)] {
                let weight = along * across;
                let Some(row) = self.spots.get(p).filter(|_| weight > 0) else {
                    continue;
                };
                let spot = row[s % SECTORS];
                if spot.has_skin {
                    let [x, y, z] = spot.at_mm.map(i64::from);
                    for (sum, value) in sum.iter_mut().zip([x, y, z, i64::from(spot.flesh_mm)]) {
                        *sum += weight * value;
                    }
                    total += weight;
                }
            }
        }
        if total == 0 {
            return None;
        }
        // Une moyenne ne sort pas des bornes de ce qu'elle mêle.
        let [x, y, z, flesh] = sum.map(|s| rounded(s, total));
        Some(Near {
            at_mm: [x, y, z].map(|v| v as i16),
            flesh_mm: flesh as u16,
        })
    }

    /// Épaisseur du corps ici, d'une peau à l'autre : distance entre ce point et celui d'en face. Point
    /// d'en face sans peau : deux fois la chair et l'os.
    pub fn across_mm(&self, along_pm: i16, turn_pm: u16) -> Option<u16> {
        let here = self.near(along_pm, turn_pm)?;
        let across = match self.near(along_pm, turn_pm % 1_000 + 500) {
            Some(there) => {
                let pairs = here.at_mm.iter().zip(there.at_mm);
                let square: i64 = pairs
                    .map(|(a, b)| (i64::from(*a) - i64::from(b)).pow(2))
                    .sum();
                // Racine arrondie au plus proche.
                ((4 * square).isqrt() + 1) / 2
            }
            None => 2 * (i64::from(here.flesh_mm) + i64::from(self.bone_mm)),
        };
        Some(across.min(i64::from(u16::MAX)) as u16)
    }

    fn is_sound(&self, rank: usize) -> bool {
        let [low, high] = self.along_pm;
        let parent = self.parent.map(usize::from);
        let spots = self.spots.iter().flatten();
        parent.map_or(rank == 0, |p| p < rank)
            && self.length_mm > 0
            && self.bone_mm > 0
            && -8_000 <= low
            && low < high
            && high <= 8_000
            && spots.copied().all(Spot::is_sound)
    }
}

impl Spot {
    fn is_sound(self) -> bool {
        let near = self.at_mm.iter().all(|v| (-20_000..=20_000).contains(v));
        let long: i32 = self.way.iter().map(|v| i32::from(*v).pow(2)).sum();
        let known = if self.has_skin {
            (125 * 125..=129 * 129).contains(&long)
        } else {
            self == Self::default()
        };
        near && known && self.flesh_mm <= 3_000
    }
}

/// Une espèce, corps au repos.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FleshTable {
    /// 1 à [`MOST_BONES`] os, un par segment placé. Les os de rendu des voiles n'y sont pas.
    pub bones: Vec<BoneFlesh>,
    /// Encombrement couché, pattes et queue comprises : `lying_mm[flanc][direction]`, depuis la place de
    /// la carcasse. Direction `k` : 30° × `k` depuis son cap, vers sa gauche d'animal debout. 0 à 30 000.
    pub lying_mm: [[u16; BEARINGS]; 2],
}

impl FleshTable {
    /// Toute la chair : ce que l'on divise par les grammes de départ.
    pub fn flesh_cm3(&self) -> u64 {
        self.bones.iter().map(|b| u64::from(b.flesh_cm3)).sum()
    }

    /// Bord du corps couché sur le flanc `side`, entre les deux directions voisines. `bearing_mrad` :
    /// depuis le cap, vers la gauche de l'animal debout ; tout entier est admis.
    pub fn edge_mm(&self, side: i8, bearing_mrad: i32) -> u16 {
        let count = BEARINGS as i64;
        let far = (i64::from(bearing_mrad) * 1_000).rem_euclid(TURN_URAD) * count;
        let (k, part) = ((far / TURN_URAD) as usize, far % TURN_URAD);
        let edges = self.lying_mm[flank(side)].map(i64::from);
        let sum = edges[k] * (TURN_URAD - part) + edges[(k + 1) % BEARINGS] * part;
        rounded(sum, TURN_URAD) as u16
    }

    /// Toutes les bornes tiennent, et il y a de la chair. Le calcul ne rend jamais une table fausse.
    pub fn is_sound(&self) -> bool {
        let mut bones = self.bones.iter().enumerate();
        (1..=MOST_BONES).contains(&self.bones.len())
            && self.flesh_cm3() > 0
            && self.lying_mm.iter().flatten().all(|far| *far <= 30_000)
            && bones.all(|(rank, bone)| bone.is_sound(rank))
    }
}

/// Rang du flanc posé au sol, d'après le côté d'une carcasse : 0 pour -1 (le gauche), 1 pour 1 (le droit).
pub fn flank(side: i8) -> usize {
    usize::from(side > 0)
}

/// `sum / over` au plus proche, moitié vers le haut. `over` : 1 ou plus.
fn rounded(sum: i64, over: i64) -> i64 {
    (2 * sum + over).div_euclid(2 * over)
}

/// Trois os **inventés**, pour les essais d'ici et des autres crates : un tronc horizontal, une attache
/// de hanche sans peau, une cuisse gauche verticale. Le corps est à peu près un tube de 20 cm de rayon,
/// puis un de 8 cm.
#[doc(hidden)]
pub fn three_bones() -> FleshTable {
    // Couché sur le flanc gauche : 600 devant et derrière, 250 du côté du dos, qui est à sa gauche
    // (direction 3), 700 du côté des pattes.
    let left: [u16; BEARINGS] = [600, 450, 300, 250, 300, 450, 600, 680, 700, 700, 700, 680];
    let right = std::array::from_fn(|k| left[(BEARINGS - k) % BEARINGS]);
    FleshTable {
        bones: vec![
            // Tronc : de z = -400 à z = 400, à 700 mm du sol. Secteur 0 au dos, 2 au flanc gauche. Les
            // côtes sont à 0,62 du rayon : 76 mm de chair.
            BoneFlesh {
                parent: None,
                length_mm: 800,
                bone_mm: 44,
                along_pm: [0, 1_000],
                flesh_cm3: 62_000,
                thick: false,
                spots: tube(
                    800,
                    (200, 124),
                    |z, left, up| [left, 700 + up, z - 400],
                    |s| [s == 2, s == 6],
                ),
            },
            // L'attache de la hanche : aucune peau, aucune chair. On la traverse.
            BoneFlesh {
                parent: Some(0),
                length_mm: 120,
                bone_mm: 20,
                along_pm: [0, 1_000],
                flesh_cm3: 0,
                thick: false,
                spots: [[Spot::default(); SECTORS]; PLACES],
            },
            // Cuisse gauche : de y = 650 à y = 250. Secteur 0 vers l'avant, 2 vers la gauche.
            BoneFlesh {
                parent: Some(1),
                length_mm: 400,
                bone_mm: 18,
                along_pm: [0, 1_000],
                flesh_cm3: 7_600,
                thick: false,
                spots: tube(
                    400,
                    (80, 18),
                    |down, left, ahead| [160 + left, 650 - down, -300 + ahead],
                    |s| [s == 2, false],
                ),
            },
        ],
        lying_mm: [left, right],
    }
}

/// Un tube de peau autour d'un os. `place` : d'une avancée et d'un tour (sinus, cosinus, rayon compris),
/// le point au repos. `down` : contre le sol, flanc gauche puis droit, par secteur.
fn tube(
    length_mm: i32,
    (skin, bone): (i32, i32),
    place: impl Fn(i32, i32, i32) -> [i32; 3],
    down: impl Fn(usize) -> [bool; 2],
) -> [[Spot; SECTORS]; PLACES] {
    /// Sinus et cosinus des huit secteurs, en millièmes.
    const ROUND: [[i32; 2]; SECTORS] = [
        [0, 1_000],
        [707, 707],
        [1_000, 0],
        [707, -707],
        [0, -1_000],
        [-707, -707],
        [-1_000, 0],
        [-707, 707],
    ];
    std::array::from_fn(|p| {
        let along = length_mm * (2 * p as i32 + 1) / 10;
        std::array::from_fn(|s| {
            let at = |far: i32| {
                let [sin, cos] = ROUND[s].map(|v| v * far / 1_000);
                place(along, sin, cos)
            };
            let (out, middle) = (at(127), at(0));
            Spot {
                at_mm: at(skin).map(|v| v as i16),
                way: std::array::from_fn(|k| (out[k] - middle[k]) as i8),
                flesh_mm: (skin - bone) as u16,
                has_skin: true,
                grounded: down(s),
            }
        })
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_three_bones_read_as_written() {
        let table = three_bones();
        assert!(table.is_sound());
        assert_eq!(table.flesh_cm3(), 69_600);
        let [trunk, hip, thigh] = table.bones.as_slice() else {
            panic!("three bones");
        };
        let flank = Near {
            at_mm: [200, 700, 0],
            flesh_mm: 76,
        };
        assert_eq!(trunk.near(500, 250), Some(flank));
        assert_eq!(trunk.across_mm(500, 250), Some(400));
        assert_eq!((hip.near(500, 0), hip.across_mm(500, 0)), (None, None));
        assert_eq!(thigh.near(500, 0).unwrap().at_mm, [160, 450, -220]);
        assert_eq!(table.edge_mm(-1, 0), 600);
    }

    #[test]
    fn a_reading_between_spots_is_even_and_closes_the_turn() {
        let mut trunk = three_bones().bones.swap_remove(0);
        // À mi-chemin des places 2 et 3, puis au-delà de la dernière, puis hors des bornes.
        let z = |along: i16| trunk.near(along, 250).unwrap().at_mm[2];
        assert_eq!([z(600), z(900), z(1_000), z(i16::MAX)], [80, 320, 320, 320]);
        assert_eq!([z(0), z(i16::MIN)], [-320, -320]);
        // Entre le secteur 7 et le 0 : la corde, des deux côtés du dos.
        let across = |turn: u16| trunk.near(500, turn).unwrap().at_mm;
        assert_eq!(across(1_000), across(0));
        assert_eq!(across(938)[0], -70);
        assert_eq!(across(62)[0], 70);
        for place in 0..PLACES {
            let at = trunk.near(trunk.along_of(place), 125).unwrap();
            assert_eq!(at.at_mm, trunk.spots[place][1].at_mm);
        }
        // Sans peau à gauche du dos : le dos seul compte, et l'épaisseur retombe sur la chair.
        trunk.spots.iter_mut().for_each(|row| {
            row[1] = Spot::default();
            row[4] = Spot::default();
        });
        assert_eq!(trunk.near(500, 60).unwrap().at_mm, [0, 900, 0]);
        assert_eq!(trunk.near(500, 125), None);
        assert_eq!(trunk.across_mm(500, 0), Some(240));
    }

    #[test]
    fn the_lying_edge_turns_toward_its_left() {
        let table = three_bones();
        let quarter = 1_571;
        assert_eq!(table.edge_mm(-1, quarter), 250);
        assert_eq!(table.edge_mm(-1, -quarter), 700);
        assert_eq!(table.edge_mm(1, quarter), 700);
        // À mi-chemin de 600 et 450.
        assert_eq!(table.edge_mm(-1, 262), 525);
        for far in [i32::MIN, i32::MAX] {
            assert!((250..=700).contains(&table.edge_mm(1, far)));
        }
    }

    #[test]
    fn a_wrong_table_or_shape_is_refused() {
        for code in 0..=u8::MAX {
            let shape = MouthShape::from_code(code);
            assert_eq!(shape.map(MouthShape::code), (code < 5).then_some(code));
        }
        let wrong: [fn(&mut FleshTable); 8] = [
            |t| t.bones.clear(),
            |t| t.bones.iter_mut().for_each(|b| b.flesh_cm3 = 0),
            |t| t.bones[1].parent = Some(1),
            |t| t.bones[2].parent = None,
            |t| t.bones[0].along_pm = [500, 500],
            |t| t.bones[1].spots[0][0].flesh_mm = 5,
            |t| t.bones[0].spots[0][0].way = [0; 3],
            |t| t.lying_mm[1][3] = 30_001,
        ];
        for (n, change) in wrong.into_iter().enumerate() {
            let mut table = three_bones();
            change(&mut table);
            assert!(!table.is_sound(), "case {n}");
        }
    }
}
