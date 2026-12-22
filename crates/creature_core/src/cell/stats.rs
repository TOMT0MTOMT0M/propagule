//! Ce que la forme d'une cellule implique, pour un rayon unité. La simulation met à l'échelle.
//!
//! Tout est en [`UNIT`] (4096 = 1). Repères : un disque parfait a une aire de π, une traînée de
//! 1 dans toutes les directions et une traînée de rotation de 1.

use super::angle::{cos, sin, UNIT};
use super::{size_units, widen, CellRecipe, OrganelleKind};

const SAMPLES: u16 = 128;
/// Un organite est plus dense que le corps de la cellule.
const ORGANELLE_DENSITY: i64 = 5;

/// Poussée d'un battant à pleine activité.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Beater {
    /// Direction de la poussée, vecteur de longueur 1.
    pub push: (i32, i32),
    /// Carré de la taille.
    pub strength: i32,
    /// Couple autour du centre de la recette ; positif = de +X vers +Y.
    pub torque: i32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CellStats {
    pub area: i32,
    pub perimeter: i32,
    /// Corps et organites.
    pub mass: i32,
    /// Résistance à la mise en rotation.
    pub inertia: i32,
    /// Traînée le long de l'axe : largeur opposée au milieu, plus frottement de la surface.
    pub drag_forward: i32,
    /// Traînée de côté.
    pub drag_side: i32,
    pub drag_turn: i32,
    pub beaters: Vec<Beater>,
    /// Somme des carrés des tailles, par rôle puis tous rôles confondus.
    pub digestion: i32,
    pub reserve: i32,
    pub ember: i32,
    pub organelles: i32,
}

impl CellStats {
    pub fn of(recipe: &CellRecipe) -> Self {
        let unit = i64::from(UNIT);
        let angles = (0..SAMPLES).map(|i| i * (u16::MAX / SAMPLES + 1));
        let rim: Vec<(i64, i64)> = angles
            .clone()
            .map(|a| recipe.rim_point(a))
            .map(|(x, y)| (i64::from(x), i64::from(y)))
            .collect();
        let (mut twice_area, mut perimeter) = (0, 0);
        for (i, a) in rim.iter().enumerate() {
            let b = rim[(i + 1) % rim.len()];
            twice_area += a.0 * b.1 - a.1 * b.0;
            perimeter += ((b.0 - a.0).pow(2) + (b.1 - a.1).pow(2)).isqrt();
        }
        let area = twice_area / (2 * unit);
        let (mut squares, mut cubes) = (0, 0);
        for a in angles {
            let r = i64::from(recipe.radius_at(a));
            squares += r * r / unit;
            cubes += r * r / unit * r / unit;
        }
        let count = i64::from(SAMPLES);
        let half_extent = |axis: fn(&(i64, i64)) -> i64| {
            let max = rim.iter().map(axis).max().unwrap_or(0);
            let min = rim.iter().map(axis).min().unwrap_or(0);
            (max - min) / 2
        };
        // 2π en millièmes : le frottement vaut 1/4 pour un disque.
        let friction = perimeter * 1000 / 6283 / 4;

        let mut stats = Self {
            area: area as i32,
            perimeter: perimeter as i32,
            mass: 0,
            inertia: 0,
            drag_forward: (half_extent(|p| p.1) * 3 / 4 + friction) as i32,
            drag_side: (half_extent(|p| p.0) * 3 / 4 + friction) as i32,
            drag_turn: (cubes / count) as i32,
            beaters: Vec::new(),
            digestion: 0,
            reserve: 0,
            ember: 0,
            organelles: 0,
        };
        let mut mass = area;
        let mut inertia = area * (squares / count) / (2 * unit);
        for o in recipe.organelles() {
            let (x, y) = recipe.position(o);
            let square = size_units(o) * size_units(o) / UNIT;
            let weight = i64::from(square) * ORGANELLE_DENSITY;
            mass += weight;
            inertia += weight * i64::from((x * x + y * y) / UNIT) / unit;
            stats.organelles += square;
            match o.kind {
                OrganelleKind::Beater => {
                    let angle = widen(o.angle);
                    let push = (-cos(angle), -sin(angle));
                    let lever = (x * push.1 - y * push.0) / UNIT;
                    stats.beaters.push(Beater {
                        push,
                        strength: square,
                        torque: lever * square / UNIT,
                    });
                }
                OrganelleKind::Retort => stats.digestion += square,
                OrganelleKind::Garner => stats.reserve += square,
                OrganelleKind::Ember => stats.ember += square,
            }
        }
        stats.mass = mass as i32;
        stats.inertia = inertia as i32;
        stats
    }
}
