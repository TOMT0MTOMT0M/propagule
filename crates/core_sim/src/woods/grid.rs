//! La grille d'une strate, et les graines qui s'y écartent quand elles sont trop proches.

use super::kinds::{Species, FLORAS};
use super::site::SIDE_MM;

/// La grille d'une strate.
pub struct Stratum {
    /// Côté d'une case (mm) ; divise le tour du monde et le côté d'un morceau.
    pub cell: i64,
    /// Cases en plus autour du morceau : cinq fois la plus grande distance entre voisines, ce dont
    /// dépend le sort d'une graine après `ROUNDS` tours.
    pub margin: i64,
    pub salts: [u64; 3],
    pub shrub: bool,
    /// Chance la plus forte qu'une graine prenne, par rang de `FLORAS`.
    pub most: [i64; FLORAS.len()],
}

const ROUNDS: usize = 3;

/// Une graine qui a pris.
#[derive(Clone, Copy)]
pub struct Seed {
    pub x: i32,
    pub y: i32,
    /// La plus petite l'emporte.
    pub rank: u64,
    pub fate: u64,
    pub gap: i32,
    pub species: Species,
    /// 0 loin de la toundra, `ONE` dedans.
    pub cold: i16,
    /// Chance d'être jeune, en `ONE`.
    pub young: i16,
    pub edge: bool,
    /// Ce que les arbustes gagnent en pente, en centièmes ; 0 pour un arbre.
    pub climb: u8,
}

impl Stratum {
    pub fn wide(&self) -> i64 {
        SIDE_MM / self.cell + 2 * self.margin
    }

    /// Ceux dont le pied est dans le morceau.
    pub fn inside<'a>(&self, seeds: &'a [Option<Seed>]) -> impl Iterator<Item = &'a Seed> {
        let side = 0..SIDE_MM as i32;
        seeds
            .iter()
            .flatten()
            .filter(move |seed| side.contains(&seed.x) && side.contains(&seed.y))
    }

    /// Écarte les voisines trop proches. À chaque tour, une graine de plus petit rang que toutes ses
    /// rivales reste, et ses rivales partent : au troisième, le bois est presque plein, sans qu'une
    /// graine dépende d'une autre à plus de cinq fois l'écart.
    pub fn thin(&self, seeds: &mut [Option<Seed>]) {
        let wide = self.wide();
        let mut waiting: Vec<u32> = (0..seeds.len() as u32)
            .filter(|k| seeds[*k as usize].is_some())
            .collect();
        let mut settled = vec![false; seeds.len()];
        for _ in 0..ROUNDS {
            let mut winners = Vec::new();
            for &k in &waiting {
                let Some(seed) = seeds[k as usize] else {
                    continue;
                };
                let beaten = self
                    .rivals(seeds, wide, k)
                    .any(|(other, rival)| !settled[other] && rival.rank < seed.rank);
                if !beaten {
                    winners.push(k);
                }
            }
            for &k in &winners {
                settled[k as usize] = true;
            }
            let lost: Vec<usize> = winners
                .iter()
                .flat_map(|k| self.rivals(seeds, wide, *k).map(|(other, _)| other))
                .collect();
            for k in lost {
                seeds[k] = None;
            }
            waiting.retain(|k| seeds[*k as usize].is_some() && !settled[*k as usize]);
        }
        for k in waiting {
            seeds[k as usize] = None;
        }
    }

    /// Les graines plus proches que la moyenne des deux écarts. Deux cases suffisent : aucun écart
    /// ne dépasse le double du côté d'une case.
    fn rivals<'a>(
        &self,
        seeds: &'a [Option<Seed>],
        wide: i64,
        k: u32,
    ) -> impl Iterator<Item = (usize, Seed)> + 'a {
        let (i, j) = (i64::from(k) % wide, i64::from(k) / wide);
        let me = seeds[k as usize];
        let around = move |at: i64| (at - 2).max(0)..(at + 3).min(wide);
        around(j)
            .flat_map(move |row| around(i).map(move |column| (row * wide + column) as usize))
            .filter(move |other| *other != k as usize)
            .filter_map(move |other| {
                let (me, rival) = (me?, seeds[other]?);
                (me.apart(&rival) < i64::from(me.gap + rival.gap).pow(2) / 4)
                    .then_some((other, rival))
            })
    }

    /// Une plante de cette strate est-elle à moins de `reach` mm (au plus une case) ?
    pub fn any_within(&self, seeds: &[Option<Seed>], of: &Seed, reach: i64) -> bool {
        let cell = |at: i32| i64::from(at).div_euclid(self.cell) + self.margin;
        (cell(of.y) - 1..=cell(of.y) + 1).any(|row| {
            let from = (row * self.wide() + cell(of.x) - 1) as usize;
            let near = seeds[from..from + 3].iter().flatten();
            near.into_iter().any(|seed| seed.apart(of) < reach * reach)
        })
    }
}

impl Seed {
    /// Carré de la distance (mm²).
    fn apart(&self, other: &Seed) -> i64 {
        let (dx, dy) = (self.x - other.x, self.y - other.y);
        i64::from(dx).pow(2) + i64::from(dy).pow(2)
    }
}
