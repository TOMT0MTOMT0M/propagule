//! Assemblage : recette → champ → grille → surface nets → affinage → poids.

use crate::anatomy::{self, Piece};
use crate::field::{Field, Grid};
use crate::heads::Face;
use crate::horn;
use crate::refine::{self, Neighbours};
use crate::skeleton::Skeleton;
use crate::skin::{skin_weights, SkinWeights};
use creature_core::head::gape_mm;
use creature_core::{Layout, Part, Recipe};
use fast_surface_nets::glam::{Affine3A, Vec3};
use fast_surface_nets::ndshape::RuntimeShape;
use fast_surface_nets::{surface_nets, SurfaceNetsBuffer};
use std::fmt;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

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

    /// Sommets autour d'une griffe ou d'un sabot.
    fn horn_sides(self) -> usize {
        match self {
            Quality::Preview => 6,
            Quality::Baked => 14,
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
    /// Plus personne n'attend cette peau ([`Stop`]).
    Stopped,
}

impl fmt::Display for MeshError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            MeshError::EmptySurface => write!(f, "the implicit field produced no surface"),
            MeshError::Stopped => write!(f, "the mesh was stopped"),
        }
    }
}

impl std::error::Error for MeshError {}

/// Un drapeau que lève celui qui n'attend plus une peau. Le calcul le lit entre deux étapes et rend
/// la main sans résultat : une peau arrêtée n'existe pas, elle ne peut entrer dans aucun cache.
/// Les copies partagent le même drapeau, qui ne redescend jamais.
#[derive(Clone, Debug, Default)]
pub struct Stop(Arc<AtomicBool>);

impl Stop {
    pub fn raise(&self) {
        self.0.store(true, Ordering::Relaxed);
    }

    pub fn raised(&self) -> bool {
        self.0.load(Ordering::Relaxed)
    }

    fn check(&self) -> Result<(), MeshError> {
        if self.raised() {
            Err(MeshError::Stopped)
        } else {
            Ok(())
        }
    }
}

/// La plus longue arête sur un crâne dont la recette écrit le type, en part de la tête.
const FACE_EDGE: f32 = 0.022;

#[derive(Clone, Debug)]
pub struct CreatureMesh {
    pub positions: Vec<Vec3>,
    /// Normales unitaires, vers l'extérieur.
    pub normals: Vec<Vec3>,
    pub weights: Vec<SkinWeights>,
    pub indices: Vec<u32>,
    /// Sommets de corne (griffes, ongles, sabots), cousus à la suite de la peau.
    pub horn: std::ops::Range<usize>,
    /// La plus grande bouche que montre un crâne écrit, en mm ([`creature_core::head::gape_mm`]).
    pub gape_mm: Option<u16>,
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
    build_until(recipe, quality, &Stop::default())
}

/// [`build`], qui rend [`MeshError::Stopped`] peu après que `stop` est levé.
pub fn build_until(
    recipe: &Recipe,
    quality: Quality,
    stop: &Stop,
) -> Result<CreatureMesh, MeshError> {
    build_on(recipe, Skeleton::of(recipe), quality, stop)
}

/// La même créature avec une famille ou un type de tête imposé, pour le banc et les tests : en jeu, `Face::read` choisit.
pub fn build_with_head(
    recipe: &Recipe,
    head: impl Into<Face>,
    quality: Quality,
) -> Result<CreatureMesh, MeshError> {
    let mut skeleton = Skeleton::of(recipe);
    skeleton.set_head(recipe, head.into());
    build_on(recipe, skeleton, quality, &Stop::default())
}

fn build_on(
    recipe: &Recipe,
    skeleton: Skeleton,
    quality: Quality,
    stop: &Stop,
) -> Result<CreatureMesh, MeshError> {
    let worn = (Layout::of(recipe), recipe.parts().to_vec());
    let skin = skin_on(skeleton, worn, quality, stop)?;
    Ok(CreatureMesh {
        gape_mm: gape_mm(recipe),
        ..skin
    })
}

/// L'ébauche de ce corps, sans ses pièces ; `None` si c'en est déjà une. Ce qui se sème sur elle tombe au même
/// endroit à toutes les finesses.
pub(crate) fn rough(mesh: &CreatureMesh, stop: &Stop) -> Result<Option<CreatureMesh>, MeshError> {
    let own = fit_grid(&mesh.skeleton, Quality::Preview).2.step;
    if own == mesh.grid.step {
        return Ok(None);
    }
    let bare = (mesh.layout.clone(), Vec::new());
    skin_on(mesh.skeleton.clone(), bare, Quality::Preview, stop).map(Some)
}

fn skin_on(
    skeleton: Skeleton,
    (layout, parts): (Layout, Vec<Part>),
    quality: Quality,
    stop: &Stop,
) -> Result<CreatureMesh, MeshError> {
    stop.check()?;
    let (pieces, mut field, grid) = fit_grid(&skeleton, quality);
    let mut buffer = surface(&field, &grid, stop)?;
    if !in_one_piece(&buffer) {
        // Mieux vaut deux pattes soudées qu'une patte tranchée.
        field = field.joined();
        buffer = surface(&field, &grid, stop)?;
    }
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
    let exact = Field::new(&pieces, 0.0).apart_like(&field);
    let index = exact.index(&grid);
    let mut neighbours = Neighbours::of(&indices, positions.len());
    refine::settle(
        &index,
        &mut positions,
        &neighbours,
        grid.step,
        quality.passes(),
        stop,
    );
    stop.check()?;
    // Le visage d'un corps de départ : c'est lui que le joueur regarde.
    let face = anatomy::head(&skeleton).filter(|head| head.is_written());
    let fine = face.map(|head| (head.bone(), FACE_EDGE * head.long()));
    for _ in 0..quality.subdivisions() {
        if !refine::subdivide(&index, &mut positions, &mut indices, fine) {
            break;
        }
        neighbours = Neighbours::of(&indices, positions.len());
        refine::settle(&index, &mut positions, &neighbours, grid.step, 2, stop);
        stop.check()?;
    }
    let mut normals = refine::normals(&index, &positions, &indices, grid.step);
    stop.check()?;
    let mut weights = skin_weights(
        &skeleton,
        &index,
        &positions,
        &neighbours,
        quality.diffusion(),
    );
    stop.check()?;
    let horn = horn::sew(
        &anatomy::horns(&skeleton),
        quality.horn_sides(),
        horn::Skin {
            positions: &mut positions,
            normals: &mut normals,
            weights: &mut weights,
            indices: &mut indices,
        },
    );
    Ok(CreatureMesh {
        positions,
        normals,
        weights,
        indices,
        horn,
        gape_mm: None,
        skeleton,
        layout,
        grid,
        parts,
    })
}

/// Choisit le pas : le plus fin qui respecte le nombre de triangles visé et le plafond de points.
/// Agrandir le pas épaissit les os trop fins, donc l'aire et la boîte : on recalcule à chaque tour.
/// La peau brute, telle que la grille voit le champ.
fn surface(field: &Field, grid: &Grid, stop: &Stop) -> Result<SurfaceNetsBuffer, MeshError> {
    let values = field.sample_until(grid, stop);
    stop.check()?;
    let mut buffer = SurfaceNetsBuffer::default();
    let last = grid.size.map(|s| s - 1);
    let shape = RuntimeShape::<u32, 3>::new(grid.size);
    surface_nets(&values, &shape, [0; 3], last, &mut buffer);
    Ok(buffer)
}

/// Tous les sommets se rejoignent-ils par des arêtes ?
fn in_one_piece(buffer: &SurfaceNetsBuffer) -> bool {
    let mut root: Vec<usize> = (0..buffer.positions.len()).collect();
    let find = |root: &mut Vec<usize>, mut i: usize| {
        while root[i] != i {
            root[i] = root[root[i]];
            i = root[i];
        }
        i
    };
    let mut count = root.len();
    for t in buffer.indices.as_chunks::<3>().0 {
        let a = find(&mut root, t[0] as usize);
        for v in &t[1..] {
            let b = find(&mut root, *v as usize);
            if a != b {
                root[b] = a;
                count -= 1;
            }
        }
    }
    count <= 1
}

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
            return (pieces, field.apart(step), grid);
        }
        step *= 1.05;
    }
}
