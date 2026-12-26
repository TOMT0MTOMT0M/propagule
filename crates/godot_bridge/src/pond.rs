//! Le travail des nappes de lac sur les fils du pont : dans quel ordre elles se bâtissent, et leurs
//! sommets tels que Godot les dessine. Où est l'eau se décide dans `core_sim::planet::lakes`.

use std::collections::{BTreeSet, VecDeque};

use core_sim::planet::grid::CELL_MM;
use core_sim::planet::height::Ground;
use core_sim::planet::lakes::Lakes;
use core_sim::planet::{WorldMap, WIDTH_MM};
use godot::prelude::Vector3;

use crate::lakes::{sheet, Sheet, PITCH_M};

/// Ce qu'un fil doit faire d'une nappe.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Job {
    /// Godot l'attend : la bâtir et la rendre.
    Asked(usize),
    /// La bâtir d'avance, pour les bois et les bêtes ; puis `Pond::prepared`.
    Ahead(usize),
}

/// Les nappes à bâtir : celles que Godot demande, dans l'ordre reçu, puis les autres, de la plus
/// proche à la plus lointaine du joueur.
#[derive(Default)]
pub(crate) struct Pond {
    asked: VecDeque<usize>,
    ahead: BTreeSet<usize>,
    /// Celle que prépare le fil d'avance.
    busy: Option<usize>,
    /// Le joueur, ou sa naissance tant qu'il n'est nulle part (mm). Sans lui, l'ordre des numéros.
    near: Option<[i64; 2]>,
}

impl Pond {
    pub(crate) fn stand(&mut self, at: [i64; 2]) {
        self.near = Some(at);
    }

    pub(crate) fn near(&self) -> Option<[i64; 2]> {
        self.near
    }

    pub(crate) fn ask(&mut self, number: usize) {
        self.asked.push_back(number);
    }

    pub(crate) fn prepare(&mut self, numbers: impl Iterator<Item = usize>) {
        self.ahead.extend(numbers);
    }

    /// Le travail suivant. Une nappe demandée passe devant toute préparation, que seul le fil d'avance
    /// (`spare`) fait : l'autre reste libre pour la prochaine demande. `gap` : du lac à un point.
    pub(crate) fn next(
        &mut self,
        spare: bool,
        gap: impl Fn(usize, [i64; 2]) -> i64,
    ) -> Option<Job> {
        // Demandée pendant sa préparation, elle sera rendue par le fil qui la tient.
        let free = self.asked.iter().position(|n| Some(*n) != self.busy);
        if let Some(number) = free.and_then(|at| self.asked.remove(at)) {
            self.ahead.remove(&number);
            return Some(Job::Asked(number));
        }
        let far = |n: usize| self.near.map_or(0, |at| gap(n, at));
        let closest = self.ahead.iter().copied().min_by_key(|n| (far(*n), *n));
        let number = closest.filter(|_| spare)?;
        self.ahead.remove(&number);
        self.busy = Some(number);
        Some(Job::Ahead(number))
    }

    /// Le fil d'avance a fini. Vrai si Godot a demandé cette nappe entre-temps : à lui de la rendre.
    pub(crate) fn prepared(&mut self) -> bool {
        let number = self.busy.take();
        let at = self.asked.iter().position(|n| Some(*n) == number);
        at.and_then(|at| self.asked.remove(at)).is_some()
    }
}

/// Carré de la distance (mm²) d'un point au bord de l'étendue d'un lac, 0 dedans, par le côté le plus
/// court du tour du monde. `corner` et `size` en cases.
pub(crate) fn gap(corner: (i64, i64), size: (i64, i64), [x, y]: [i64; 2]) -> i64 {
    let (cell, turn) = (i64::from(CELL_MM), i64::from(WIDTH_MM));
    let (wide, tall) = (size.0 * cell, size.1 * cell);
    let from = (x - corner.0 * cell).rem_euclid(turn);
    let across = (from - wide).min(turn - from).max(0);
    let top = corner.1 * cell;
    let down = (top - y).max(y - top - tall).max(0);
    across * across + down * down
}

/// Une nappe prête à dessiner.
pub(crate) struct Water {
    /// Sommets par rangée de `surface`.
    pub(crate) wide: usize,
    /// Toute la grille, `lakes::NONE` hors de la nappe.
    pub(crate) surface: Vec<f32>,
    /// Les seuls sommets qu'un triangle porte, puis deux qui n'en portent aucun : les coins de la
    /// grille entière. Le moteur trie ce qui est transparent par le milieu de la boîte des sommets :
    /// elle ne doit pas changer.
    pub(crate) vertices: Vec<Vector3>,
    pub(crate) indices: Vec<i32>,
}

/// Le plus bas qu'un sommet sans eau descende (m).
const FLOOR: f32 = -100.0;

impl Water {
    /// Bâtit la nappe si nul ne l'a encore lue.
    pub(crate) fn new(lakes: &Lakes, ground: &Ground<WorldMap>, number: usize) -> Option<Self> {
        sheet(lakes, ground, number).map(Self::dress)
    }

    fn dress(sheet: Sheet) -> Self {
        let Sheet {
            wide,
            surface,
            triangles,
        } = sheet;
        let place =
            |i: usize, y: f32, j: usize| Vector3::new(i as f32 * PITCH_M, y, j as f32 * PITCH_M);
        let mut vertices = Vec::new();
        let mut ranks = vec![-1; surface.len()];
        let indices = (triangles.iter())
            .map(|at| {
                let at = *at as usize;
                if ranks[at] < 0 {
                    ranks[at] = vertices.len() as i32;
                    vertices.push(place(at % wide, surface[at].max(FLOOR), at / wide));
                }
                ranks[at]
            })
            .collect();
        let heights = surface.iter().map(|y| y.max(FLOOR));
        let low = heights.clone().fold(f32::INFINITY, f32::min);
        let high = heights.fold(f32::NEG_INFINITY, f32::max);
        vertices.push(place(0, low, 0));
        vertices.push(place(wide - 1, high, surface.len() / wide - 1));
        Self {
            wide,
            surface,
            vertices,
            indices,
        }
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use crate::lakes::NONE;

    /// Ce que `poll_lake` calculait lui-même : toute la grille.
    fn whole(sheet: &Sheet) -> Vec<Vector3> {
        (sheet.surface.iter().enumerate())
            .map(|(at, y)| {
                let (i, j) = ((at % sheet.wide) as f32, (at / sheet.wide) as f32);
                Vector3::new(i * PITCH_M, y.max(-100.0), j * PITCH_M)
            })
            .collect()
    }

    fn bounds(vertices: &[Vector3]) -> (Vector3, Vector3) {
        let first = vertices[0];
        (vertices.iter()).fold((first, first), |(low, high), v| {
            (low.coord_min(*v), high.coord_max(*v))
        })
    }

    /// Mêmes triangles, dans le même ordre, et même boîte, au bit près.
    pub(crate) fn check(water: &Water, sheet: &Sheet) {
        let before = whole(sheet);
        assert_eq!(water.wide, sheet.wide);
        assert_eq!(water.surface, sheet.surface);
        assert_eq!(water.indices.len(), sheet.triangles.len());
        for (now, old) in water.indices.iter().zip(&sheet.triangles) {
            assert_eq!(water.vertices[*now as usize], before[*old as usize]);
        }
        assert_eq!(bounds(&water.vertices), bounds(&before));
        assert!(water.vertices.len() <= before.len() + 2);
    }

    #[test]
    fn only_the_corners_of_triangles_are_kept() {
        // Deux carrés de nappe dans une grille de 5 × 3, le reste à sec.
        let sheet = || {
            let mut surface = vec![NONE; 15];
            for at in [1, 2, 3, 6, 7, 8] {
                surface[at] = -(at as f32) / 10.0;
            }
            Sheet {
                wide: 5,
                surface,
                triangles: vec![1, 2, 6, 2, 7, 6, 2, 3, 7, 3, 8, 7],
            }
        };
        let water = Water::dress(sheet());
        assert_eq!(water.vertices.len(), 6 + 2);
        check(&water, &sheet());
    }

    #[test]
    fn asked_first_then_closest_first() {
        // Des lacs d'une case, tous les dix cases ; le joueur est au troisième.
        let gap = |n: usize, at| gap((n as i64 * 10, 0), (1, 1), at);
        let mut pond = Pond::default();
        pond.prepare(0..6);
        assert_eq!(pond.next(false, gap), None, "ce fil reste libre");
        assert_eq!(pond.next(true, gap), Some(Job::Ahead(0)), "place inconnue");
        assert!(!pond.prepared());
        pond.stand([30 * i64::from(CELL_MM), 0]);
        pond.ask(4);
        pond.ask(1);
        assert_eq!(pond.next(false, gap), Some(Job::Asked(4)), "l'ordre reçu");
        assert_eq!(pond.next(true, gap), Some(Job::Asked(1)));
        assert_eq!(pond.next(true, gap), Some(Job::Ahead(3)));
        // Demandée pendant qu'elle se prépare : rendue une fois, par qui la tient.
        pond.ask(3);
        pond.ask(5);
        assert_eq!(pond.next(false, gap), Some(Job::Asked(5)));
        assert_eq!(pond.next(false, gap), None);
        assert!(pond.prepared());
        assert_eq!(pond.next(true, gap), Some(Job::Ahead(2)));
        assert!(!pond.prepared());
        assert_eq!(pond.next(true, gap), None);
    }

    #[test]
    fn the_gap_goes_around_the_world() {
        let cell = i64::from(CELL_MM);
        let turn = i64::from(WIDTH_MM);
        // De deux cases à l'ouest de la couture à deux cases à l'est.
        let gap = |x, y| gap((-2, 10), (4, 3), [x, y]);
        assert_eq!(gap(0, 11 * cell), 0);
        assert_eq!(gap(turn - cell, 11 * cell), 0);
        assert_eq!(gap(5 * cell, 11 * cell), 9 * cell * cell);
        assert_eq!(gap(turn - 5 * cell, 11 * cell), 9 * cell * cell);
        assert_eq!(gap(3 * turn, 9 * cell), cell * cell);
        assert_eq!(gap(5 * cell, 17 * cell), 25 * cell * cell);
    }
}
