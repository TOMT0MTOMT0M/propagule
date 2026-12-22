//! Assemblage : recette → champ → grille → surface nets → normales → poids.

use crate::field::{Field, Grid};
use crate::skeleton::Skeleton;
use crate::skin::{skin_weights, SkinWeights};
use creature_core::{Layout, Recipe};
use fast_surface_nets::glam::{Affine3A, Vec3};
use fast_surface_nets::ndshape::RuntimeShape;
use fast_surface_nets::{surface_nets, SurfaceNetsBuffer};
use std::fmt;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Quality {
    /// Grille grossière, pour l'éditeur pendant un geste.
    Preview,
    /// Grille fine, à calculer en tâche de fond.
    Baked,
}

impl Quality {
    /// Nombre de triangles visé (le résultat est plutôt en dessous : l'aire estimée compte les
    /// parties de membres noyées dans le tronc) ; le pas de grille en découle, selon l'aire de peau.
    fn target_triangles(self) -> f32 {
        match self {
            Quality::Preview => 15_000.0,
            Quality::Baked => 60_000.0,
        }
    }

    /// Plafond de points de grille : borne mémoire et temps pour les corps filiformes.
    fn max_grid_points(self) -> usize {
        match self {
            Quality::Preview => 1_000_000,
            Quality::Baked => 16_000_000,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MeshError {
    /// La grille n'a rencontré aucune surface.
    EmptySurface,
}

impl fmt::Display for MeshError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            MeshError::EmptySurface => write!(f, "the implicit field produced no surface"),
        }
    }
}

impl std::error::Error for MeshError {}

#[derive(Clone, Debug)]
pub struct CreatureMesh {
    pub positions: Vec<Vec3>,
    /// Normales unitaires, vers l'extérieur.
    pub normals: Vec<Vec3>,
    pub weights: Vec<SkinWeights>,
    pub indices: Vec<u32>,
    pub skeleton: Skeleton,
    pub grid: Grid,
}

impl CreatureMesh {
    pub fn triangle_count(&self) -> usize {
        self.indices.len() / 3
    }

    /// Positions déformées par skinning linéaire. Sert aux tests et à l'inspection : en jeu,
    /// c'est le GPU qui le fait.
    pub fn deform(&self, matrices: &[Affine3A]) -> Vec<Vec3> {
        let skinned = |(p, w): (&Vec3, &SkinWeights)| {
            w.iter()
                .map(|(bone, weight)| matrices[bone].transform_point3(*p) * weight)
                .sum()
        };
        self.positions
            .iter()
            .zip(&self.weights)
            .map(skinned)
            .collect()
    }
}

pub fn build(recipe: &Recipe, quality: Quality) -> Result<CreatureMesh, MeshError> {
    let skeleton = Skeleton::of(&Layout::of(recipe));
    let (field, grid) = fit_grid(&skeleton, quality);
    let values = field.sample(&grid);

    let mut buffer = SurfaceNetsBuffer::default();
    let last = grid.size.map(|s| s - 1);
    let shape = RuntimeShape::<u32, 3>::new(grid.size);
    surface_nets(&values, &shape, [0; 3], last, &mut buffer);
    if buffer.indices.is_empty() {
        return Err(MeshError::EmptySurface);
    }

    let positions: Vec<Vec3> = buffer
        .positions
        .iter()
        .map(|p| grid.origin + Vec3::from(*p) * grid.step)
        .collect();
    let normals = unit_normals(&buffer, &positions);
    let weights = skin_weights(&field, &positions);
    Ok(CreatureMesh {
        positions,
        normals,
        weights,
        indices: buffer.indices,
        skeleton,
        grid,
    })
}

/// Choisit le pas : le plus fin qui respecte le nombre de triangles visé et le plafond de points.
/// Agrandir le pas épaissit les os trop fins, donc l'aire et la boîte : on recalcule à chaque tour.
fn fit_grid(skeleton: &Skeleton, quality: Quality) -> (Field, Grid) {
    // Une peau d'aire A traverse environ 1,5 A / pas² cellules, soit deux triangles chacune.
    let ideal_step = |field: &Field| (3.0 * field.skin_area() / quality.target_triangles()).sqrt();
    let mut step = ideal_step(&Field::of(skeleton, 0.0));
    loop {
        // Tout point de l'axe d'un os est à moins de √3/2 pas d'un point de grille : au-delà de
        // ce rayon, l'os est toujours vu par la grille.
        let field = Field::of(skeleton, step * 0.9);
        let grid = Grid::covering(field.bounds(), step);
        if grid.len() <= quality.max_grid_points() && ideal_step(&field) <= step * 1.05 {
            return (field, grid);
        }
        step *= 1.05;
    }
}

/// Normales tirées du gradient du champ, ou des triangles voisins là où il s'annule.
fn unit_normals(buffer: &SurfaceNetsBuffer, positions: &[Vec3]) -> Vec<Vec3> {
    let mut faces = vec![Vec3::ZERO; positions.len()];
    for t in buffer.indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| positions[i as usize]);
        let area = (b - a).cross(c - a);
        for i in t {
            faces[*i as usize] += area;
        }
    }
    let pick = |(gradient, face): (&[f32; 3], &Vec3)| {
        Vec3::from(*gradient)
            .try_normalize()
            .or_else(|| face.try_normalize())
            .unwrap_or(Vec3::Y)
    };
    buffer.normals.iter().zip(&faces).map(pick).collect()
}
