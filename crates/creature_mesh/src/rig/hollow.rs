//! Un creux tel que l'image le creuse (spec 054) : d'une bouchée écrite en entiers, le repère de la peau au
//! repos, son galbe, et de quoi passer du repos à la pose. Le balayage des sommets se fait ici, une fois par
//! bouchée neuve ou agrandie ; le shader ne lit que des uniformes.
//!
//! Comme `carcass_bites_bench.gd` (banc E0), à un point près : la lanière est celle de la règle, jamais
//! raccourcie ici.

use super::math::unit;
use super::place::{Hide, Touched};
use super::{BodyPlan, Frame};
use fast_surface_nets::glam::{Mat3, Quat, Vec3, Vec4};

/// Ce que le galbe lit autour de l'empreinte, en demi-largeurs et en demi-longueurs.
const BESIDE: f32 = 1.4;
const BEYOND: f32 = 1.3;
/// La peau qui regarde ailleurs est celle d'une autre face.
const SAME_SIDE: f32 = 0.25;
/// Plus loin que cela du plan, en plus grandes moitiés de la bouche : un autre membre.
const APART: f32 = 1.5;
/// Moins de sommets : aucun galbe ne s'en lit.
const FEWEST: usize = 6;

/// L'empreinte d'une bouchée, telle que la règle l'écrit.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Print {
    pub bone: usize,
    pub at_mm: [i16; 3],
    pub way: [i8; 3],
    pub wide_mm: u16,
    pub long_mm: u16,
    pub tear_mm: u16,
}

/// Un creux sur la peau au repos, en mètres.
#[derive(Clone, Copy, Debug)]
pub struct Hollow {
    /// Le centre de l'empreinte, sur la peau.
    pub at: Vec3,
    /// La normale de la peau, même au bout d'un os ; puis où pointe la gueule, à plat.
    pub away: Vec3,
    pub ahead: Vec3,
    /// Demi-largeur, demi-longueur, lanière au-delà.
    pub wide: f32,
    pub long: f32,
    pub tear: f32,
    /// Ce que la peau tombe sous le plan : en travers, en long, croisé (par mètre).
    pub sag: [f32; 3],
    /// Le sens des fibres : l'os. L'arête moyenne du maillage, là.
    pub fibre: Vec3,
    pub edge: f32,
    touched: Touched,
}

impl Hide {
    /// Le creux de cette empreinte. `None` : sans étendue, sans os, ou sans peau.
    pub fn hollow(&self, plan: &BodyPlan, print: Print) -> Option<Hollow> {
        let bone = plan.bones.get(print.bone)?;
        let half = |mm: u16| f32::from(mm) * 0.000_5;
        let (wide, long) = (half(print.wide_mm), half(print.long_mm));
        if wide <= 0.0 || long <= 0.0 {
            return None;
        }
        let touched = self.at_rest(print.at_mm)?;
        let at = self.at(touched, &self.points);
        let away = self.smooth_normal(touched);
        let flat = |way: Vec3| way - away * way.dot(away);
        let way = Vec3::from(print.way.map(f32::from));
        let ahead = [way, bone.direction, Vec3::Y, Vec3::X].map(flat);
        let ahead = ahead.into_iter().find(|w| w.length_squared() > 0.01)?;
        let mut made = Hollow {
            at,
            away,
            ahead: unit(ahead),
            wide,
            long,
            tear: f32::from(print.tear_mm) * 0.001,
            sag: [0.0; 3],
            fibre: bone.direction,
            edge: 0.0,
            touched,
        };
        made.sag = self.sag(&made);
        made.edge = self.edge(at, wide.max(long));
        Some(made)
    }

    /// Du repos à la pose : la rotation de la peau sous ce creux, et où est son centre. Les poids s'y mêlent
    /// comme dans la peau. À refaire quand le corps bouge, sans rien balayer.
    pub fn carried(&self, plan: &BodyPlan, pose: &[Frame], hollow: &Hollow) -> (Quat, Vec3) {
        let corners = self.faces[hollow.touched.face].corners;
        let (mut turn, mut at) = (Vec4::ZERO, Vec3::ZERO);
        for (corner, part) in corners.iter().zip(hollow.touched.parts) {
            for (bone, weight) in self.weights[*corner as usize].iter() {
                let (Some(rest), Some(frame)) = (plan.bones.get(bone), pose.get(bone)) else {
                    continue;
                };
                let weight = weight * part;
                let turned: Mat3 = frame.basis * rest.rest.basis.transpose();
                at += (frame.origin + turned * (hollow.at - rest.head)) * weight;
                let own = Vec4::from(Quat::from_mat3(&turned));
                // Un quaternion et son opposé tournent pareil : ils ne doivent pas s'annuler.
                turn += own * if turn.dot(own) < 0.0 { -weight } else { weight };
            }
        }
        let turn = turn.try_normalize().unwrap_or(Vec4::W);
        (Quat::from_vec4(turn), at)
    }

    pub(super) fn smooth_normal(&self, touched: Touched) -> Vec3 {
        let corners = self.faces[touched.face].corners;
        let held = corners.iter().zip(touched.parts);
        let sum: Vec3 = held.map(|(i, part)| self.normals[*i as usize] * part).sum();
        sum.try_normalize()
            .unwrap_or_else(|| self.normal(touched.face, &self.points))
    }

    /// Le galbe de la peau sous le creux et sa lanière : trois nombres, par moindres carrés.
    fn sag(&self, hollow: &Hollow) -> [f32; 3] {
        let Hollow {
            at,
            away,
            ahead,
            wide,
            long,
            tear,
            ..
        } = *hollow;
        let across = away.cross(ahead);
        let reach = (BEYOND * long + tear).max(BESIDE * wide);
        let far = APART * wide.max(long);
        let (mut square, mut right) = (Mat3::ZERO, Vec3::ZERO);
        let mut seen = 0;
        for (point, normal) in self.points.iter().zip(&self.normals) {
            let off = *point - at;
            if off.abs().max_element() > reach + far {
                continue;
            }
            let (x, y, high) = (off.dot(across), off.dot(ahead), off.dot(away));
            let inside =
                x.abs() <= BESIDE * wide && y <= BEYOND * long && y >= -BEYOND * long - tear;
            if !inside || high.abs() > far || normal.dot(away) < SAME_SIDE {
                continue;
            }
            // En moitiés de la bouche : les puissances quatrièmes restent près de un.
            let (x, y) = (x / wide, y / long);
            let row = Vec3::new(x * x, y * y, x * y);
            square += Mat3::from_cols(row * row.x, row * row.y, row * row.z);
            right -= row * high;
            seen += 1;
        }
        if seen < FEWEST || square.determinant().abs() < 1e-6 {
            return [0.0; 3];
        }
        let [a, b, c] = (square.inverse() * right).to_array();
        [a / (wide * wide), b / (long * long), c / (wide * long)]
    }

    /// L'arête moyenne du maillage autour de ce point.
    fn edge(&self, at: Vec3, reach: f32) -> f32 {
        let reach = 1.2 * reach.max(0.07);
        let near = (0..self.faces.len())
            .map(|k| self.corners(k, &self.points))
            .filter(|[a, ..]| a.distance_squared(at) < reach * reach);
        let (mut total, mut count) = (0.0, 0);
        for [a, b, c] in near {
            total += a.distance(b) + b.distance(c) + c.distance(a);
            count += 3;
        }
        total / count.max(1) as f32
    }
}
