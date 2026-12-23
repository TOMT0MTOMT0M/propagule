//! Assemblage : recette → champ → grille → surface nets → affinage → poids.

use crate::anatomy::{self, Piece};
use crate::field::{Field, Grid};
use crate::refine::{self, Neighbours};
use crate::skeleton::Skeleton;
use crate::skin::{skin_weights, SkinWeights};
use creature_core::{Layout, Part, Recipe};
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
            Quality::Preview => 12_000.0,
            Quality::Baked => 60_000.0,
        }
    }

    /// Passes de lissage tangentiel et de projection sur le champ.
    fn passes(self) -> usize {
        match self {
            Quality::Preview => 2,
            Quality::Baked => 4,
        }
    }

    /// Tours de subdivision des membres fins.
    fn subdivisions(self) -> usize {
        match self {
            Quality::Preview => 0,
            Quality::Baked => 2,
        }
    }

    /// Passes de diffusion des poids. Les arêtes de l'aperçu sont deux fois plus longues.
    fn diffusion(self) -> usize {
        match self {
            Quality::Preview => 6,
            Quality::Baked => 24,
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
    /// La pose de repos dont vient le squelette, en entiers.
    pub layout: Layout,
    pub grid: Grid,
    /// Pièces écrites dans la recette, posées par [`crate::dress`].
    pub parts: Vec<Part>,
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
    let skeleton = Skeleton::of(recipe);
    let (pieces, field, grid) = fit_grid(&skeleton, quality);
    let values = field.sample(&grid);

    let mut buffer = SurfaceNetsBuffer::default();
    let last = grid.size.map(|s| s - 1);
    let shape = RuntimeShape::<u32, 3>::new(grid.size);
    surface_nets(&values, &shape, [0; 3], last, &mut buffer);
    if buffer.indices.is_empty() {
        return Err(MeshError::EmptySurface);
    }

    let mut positions: Vec<Vec3> = buffer
        .positions
        .iter()
        .map(|p| grid.origin + Vec3::from(*p) * grid.step)
        .collect();
    let mut indices = buffer.indices;
    // La grille a vu des membres épaissis à sa finesse ; la peau se pose sur les vrais.
    let exact = Field::new(&pieces, 0.0);
    let index = exact.index(&grid);
    let mut neighbours = Neighbours::of(&indices, positions.len());
    refine::settle(
        &index,
        &mut positions,
        &neighbours,
        grid.step,
        quality.passes(),
    );
    for _ in 0..quality.subdivisions() {
        if !refine::subdivide(&index, &mut positions, &mut indices) {
            break;
        }
        neighbours = Neighbours::of(&indices, positions.len());
        refine::settle(&index, &mut positions, &neighbours, grid.step, 2);
    }
    let normals = refine::normals(&index, &positions, &indices, grid.step);
    let weights = skin_weights(
        &skeleton,
        &index,
        &positions,
        &neighbours,
        quality.diffusion(),
    );
    Ok(CreatureMesh {
        positions,
        normals,
        weights,
        indices,
        skeleton,
        layout: Layout::of(recipe),
        grid,
        parts: recipe.parts().to_vec(),
    })
}

/// Choisit le pas : le plus fin qui respecte le nombre de triangles visé et le plafond de points.
/// Agrandir le pas épaissit les os trop fins, donc l'aire et la boîte : on recalcule à chaque tour.
fn fit_grid(skeleton: &Skeleton, quality: Quality) -> (Vec<Piece>, Field, Grid) {
    // Une peau d'aire A traverse environ 1,5 A / pas² cellules, soit deux triangles chacune.
    let ideal_step = |field: &Field| (3.0 * field.skin_area() / quality.target_triangles()).sqrt();
    let mut step = ideal_step(&Field::new(&anatomy::pieces(skeleton, f32::MAX), 0.0));
    loop {
        let pieces = anatomy::pieces(skeleton, step * 0.35);
        // Tout point de l'axe d'un os est à moins de √3/2 pas d'un point de grille : au-delà de
        // ce rayon, l'os est toujours vu par la grille.
        let field = Field::new(&pieces, step * 0.9);
        let grid = Grid::covering(field.bounds(), step);
        if grid.len() <= quality.max_grid_points() && ideal_step(&field) <= step * 1.05 {
            return (pieces, field, grid);
        }
        step *= 1.05;
    }
}
