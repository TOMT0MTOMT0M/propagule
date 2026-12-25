//! La corne : griffes, ongles, sabots, et plus tard cornes et défenses.
//!
//! La grille du corps ne sait rendre ni une griffe de trois millimètres ni l'arête d'un sabot. Chaque
//! pièce de corne est donc un tube fermé, courbe et effilé, cousu au maillage après la peau. Sa base
//! s'enfonce sous la chair de l'os qui la porte : aucun jour au raccord, au repos comme en marche.

use crate::skin::{SkinWeights, INFLUENCES};
use fast_surface_nets::glam::Vec3;
use std::f32::consts::{FRAC_PI_2, TAU};
use std::ops::Range;

/// Une coupe du tube : son centre et ses deux demi-axes.
#[derive(Clone, Copy, Debug)]
pub struct Ring {
    pub at: Vec3,
    pub wide: Vec3,
    pub high: Vec3,
    /// 0 : une ovale. Vers 1, elle se pince du côté `high` : la pince d'un sabot.
    pub point: f32,
}

/// Une pièce de corne, de la base enfouie au bout.
#[derive(Clone, Debug)]
pub struct Horn {
    /// Os qui la porte, seul : la corne ne plie pas.
    pub bone: usize,
    pub rings: Vec<Ring>,
}

/// Ce que mesure une griffe.
#[derive(Clone, Copy, Debug)]
pub struct Claw {
    pub long: f32,
    /// Demi-épaisseur à la base.
    pub thick: f32,
    /// Ouverture de l'arc, en radians.
    pub arc: f32,
    /// Pente de la corde vers le bas, en radians.
    pub slope: f32,
    /// Longueur enfouie, en plus.
    pub sunk: f32,
}

impl Horn {
    /// Un arc effilé qui sort en `root` vers `way` et se courbe à l'opposé de `up`.
    pub fn claw(bone: usize, root: Vec3, way: Vec3, up: Vec3, claw: Claw) -> Self {
        const STEPS: usize = 7;
        let across = up.cross(way).normalize_or(Vec3::X);
        let dipped = |angle: f32| way * angle.cos() - up * angle.sin();
        let start = claw.slope - 0.5 * claw.arc;
        let first = dipped(start);
        let mut rings = vec![Ring {
            at: root - first * claw.sunk,
            wide: across * (0.7 * claw.thick),
            high: first.cross(across) * (0.9 * claw.thick),
            point: 0.0,
        }];
        let mut at = root;
        for k in 0..STEPS {
            let t = k as f32 / (STEPS - 1) as f32;
            let tangent = dipped(start + t * claw.arc);
            // Plus haute que large, et qui ne s'affine vraiment qu'au bout.
            let size = claw.thick * (1.0 - 0.9 * t.powf(1.6));
            rings.push(Ring {
                at,
                wide: across * (0.78 * size),
                high: tangent.cross(across) * (1.15 * size),
                point: 0.0,
            });
            let next = dipped(start + (t + 0.5 / (STEPS - 1) as f32) * claw.arc);
            at += next * (claw.long / (STEPS - 1) as f32);
        }
        Self { bone, rings }
    }

    /// Ajoute la pièce au maillage : `sides` sommets par coupe, un bouchon à chaque bout.
    fn sew(&self, sides: usize, mesh: Skin) {
        let base = mesh.positions.len();
        let mut points = Vec::with_capacity(self.rings.len() * sides + 2);
        for ring in &self.rings {
            for k in 0..sides {
                // Un sommet tombe toujours sur `high`, là où la coupe se pince.
                let (high, wide) = (FRAC_PI_2 + TAU * k as f32 / sides as f32).sin_cos();
                let pinch = 1.0 - ring.point * high.max(0.0).powi(2);
                points.push(ring.at + ring.wide * (wide * pinch) + ring.high * high);
            }
        }
        let (Some(first), Some(last)) = (self.rings.first(), self.rings.last()) else {
            return;
        };
        points.extend([first.at, last.at]);
        // Sens antihoraire vu de dehors, que la pièce soit d'un côté du corps ou de l'autre.
        let run = last.at - first.at;
        let flip = first.wide.cross(first.high).dot(run) < 0.0;
        let caps = [self.rings.len() * sides, self.rings.len() * sides + 1];
        let mut faces: Vec<[usize; 3]> = Vec::new();
        for k in 0..sides {
            let next = (k + 1) % sides;
            for ring in 0..self.rings.len() - 1 {
                let (a, b) = (ring * sides + k, ring * sides + next);
                let (c, d) = (a + sides, b + sides);
                faces.extend([[a, b, c], [b, d, c]]);
            }
            let end = (self.rings.len() - 1) * sides;
            faces.extend([[caps[0], next, k], [caps[1], end + k, end + next]]);
        }
        let mut normals = vec![Vec3::ZERO; points.len()];
        for face in &mut faces {
            if flip {
                face.swap(1, 2);
            }
            let [a, b, c] = face.map(|i| points[i]);
            let area = (b - a).cross(c - a);
            face.iter().for_each(|i| normals[*i] += area);
        }
        let mut weights = SkinWeights {
            bones: [self.bone as u16; INFLUENCES],
            weights: [0.0; INFLUENCES],
        };
        weights.weights[0] = 1.0;
        mesh.weights.resize(base + points.len(), weights);
        let out = normals.iter().map(|n| n.normalize_or(Vec3::Y));
        mesh.normals.extend(out);
        mesh.positions.extend(points);
        let faces = faces.into_iter().flatten();
        mesh.indices.extend(faces.map(|i| (base + i) as u32));
    }
}

/// Les tableaux du maillage que la corne allonge.
pub(crate) struct Skin<'a> {
    pub positions: &'a mut Vec<Vec3>,
    pub normals: &'a mut Vec<Vec3>,
    pub weights: &'a mut Vec<SkinWeights>,
    pub indices: &'a mut Vec<u32>,
}

/// Coud toutes les pièces à la suite de la peau, et rend la plage de leurs sommets.
pub(crate) fn sew(horns: &[Horn], sides: usize, mesh: Skin) -> Range<usize> {
    let start = mesh.positions.len();
    for horn in horns {
        horn.sew(
            sides,
            Skin {
                positions: &mut *mesh.positions,
                normals: &mut *mesh.normals,
                weights: &mut *mesh.weights,
                indices: &mut *mesh.indices,
            },
        );
    }
    start..mesh.positions.len()
}
