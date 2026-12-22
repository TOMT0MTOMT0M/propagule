use crate::{Vec2, UNITS_PER_UM};

const MIN_TILE: i32 = 64 * UNITS_PER_UM;
const MAX_COLUMNS: i32 = 64;

/// Index spatial reconstruit à chaque usage. Rend des indices dans la liste d'origine, dans un
/// ordre qui ne dépend que des positions : le déterminisme est conservé.
pub struct Grid {
    tile: i32,
    columns: i32,
    /// Début de chaque case dans `items`, plus une fin.
    starts: Vec<u32>,
    items: Vec<u32>,
}

impl Grid {
    /// `size` : côté du monde. Les positions doivent être dans `0..size`.
    pub fn new(size: i32, positions: impl Iterator<Item = Vec2> + Clone) -> Self {
        let tile = MIN_TILE.max(size / MAX_COLUMNS + 1);
        let columns = (size - 1) / tile + 1;
        let slot = |p: Vec2| (p.y / tile * columns + p.x / tile) as usize;
        let mut starts = vec![0u32; (columns * columns) as usize + 1];
        for p in positions.clone() {
            starts[slot(p) + 1] += 1;
        }
        for i in 1..starts.len() {
            starts[i] += starts[i - 1];
        }
        let mut next = starts.clone();
        let mut items = vec![0; starts[starts.len() - 1] as usize];
        for (i, p) in positions.enumerate() {
            let at = &mut next[slot(p)];
            items[*at as usize] = i as u32;
            *at += 1;
        }
        Self {
            tile,
            columns,
            starts,
            items,
        }
    }

    /// Candidats à `reach` ou moins de `center` : la case entière, à filtrer par distance.
    pub fn near(&self, center: Vec2, reach: i32) -> impl Iterator<Item = usize> + '_ {
        let tiles = |v: i32| {
            let last = self.columns - 1;
            let low = ((v - reach).max(0) / self.tile).min(last);
            let high = (v.saturating_add(reach).max(0) / self.tile).min(last);
            low..=high
        };
        let columns = tiles(center.x);
        tiles(center.y).flat_map(move |row| {
            let first = (row * self.columns + columns.start()) as usize;
            let end = (row * self.columns + columns.end()) as usize + 1;
            let range = self.starts[first] as usize..self.starts[end] as usize;
            self.items[range].iter().map(|&i| i as usize)
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Rng;

    #[test]
    fn finds_everything_within_reach_exactly_once() {
        let mut rng = Rng::new(3);
        let size = 700 * UNITS_PER_UM;
        let points: Vec<Vec2> = (0..500)
            .map(|_| Vec2 {
                x: rng.range(0, size - 1),
                y: rng.range(0, size - 1),
            })
            .collect();
        let grid = Grid::new(size, points.iter().copied());
        for &center in &points {
            let reach = rng.range(0, size);
            let close = |i: &usize| points[*i].dist_sq(center) <= i64::from(reach).pow(2);
            let mut found: Vec<_> = grid.near(center, reach).filter(close).collect();
            found.sort_unstable();
            assert_eq!(found, (0..500).filter(close).collect::<Vec<_>>());
        }
    }
}
