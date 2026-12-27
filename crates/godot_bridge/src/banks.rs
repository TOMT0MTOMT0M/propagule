//! Ce qui pousse au bord d'une vasque : des joncs dans l'eau du bord, des touffes sur la terre mouillée,
//! un ou deux arbustes derrière. En pays sec, ce vert se voit avant l'eau. Tout tient en face de la berge
//! douce (`Basin::bank`), qui reste ouverte : on y descend boire. Rien ne bloque un corps.
//!
//! Le contour est celui que `pools.rs` relit sur le sol creusé. Le tirage vient de la place de la vasque
//! et de la graine du monde : le même bord à chaque passage.

use crate::pools::Pool;
use core_sim::planet::height::{Ground, Ring, Zone};
use core_sim::planet::{Biome, WorldMap, DEPTH_MM, WIDTH_MM};
use core_sim::woods::{Port, Species};
use core_sim::{Rng, Vec2};
use std::f32::consts::TAU;

/// Nombres par touffe : les douze d'une transformation, ligne par ligne, puis les quatre du tirage. Tels
/// quels dans une `MultiMesh`.
pub(crate) const TUFT: usize = 16;
/// Part du tour qui verdit, au moins et au plus.
const ARC: (f32, f32) = (0.33, 0.5);
/// Un paquet déborde de cet arc d'autant, au plus (radians).
const STRAY: f32 = 0.2;
/// Un jonc a le pied sous l'eau de tant au plus (m) ; plus profond, rien ne pousse.
const WADE: f32 = 0.16;
/// Plus haut que cela au-dessus de l'eau (m), la terre est sèche.
const HIGH: f32 = 1.4;
/// Du bord de l'eau à la dernière touffe (m).
const REACH: f32 = 3.0;

/// Ce que porte le bord d'une vasque selon le pays : combien de touffes, et quels arbustes.
struct Growth {
    tufts: u32,
    shrubs: &'static [(Species, Port)],
}

fn growth(biome: Biome) -> Growth {
    use Port::{Edge, Young};
    use Species::*;
    let (tufts, shrubs): (_, &[_]) = match biome {
        Biome::Ice => (0, &[]),
        Biome::Desert | Biome::Volcanic => (130, &[(Lentisk, Edge), (Lentisk, Young)]),
        Biome::Savanna | Biome::Coast => (130, &[(Lentisk, Edge), (Arbutus, Young)]),
        Biome::Maquis => (100, &[(Arbutus, Young), (Lentisk, Young)]),
        Biome::Tundra => (70, &[]),
        // Le pré et le sous-bois sont déjà verts : quelques joncs, pour dire l'eau.
        Biome::Grassland
        | Biome::Marsh
        | Biome::Taiga
        | Biome::TemperateForest
        | Biome::Rainforest => (30, &[]),
    };
    Growth { tufts, shrubs }
}

/// La végétation des vasques d'un morceau moyen.
#[derive(Default)]
pub(crate) struct Banks {
    /// `TUFT` nombres par touffe, depuis le milieu de sa vasque, à la hauteur de l'eau.
    pub(crate) tufts: Vec<f32>,
    /// Où finissent, en touffes, celles de chaque vasque : le rang des `Sheets::places`.
    pub(crate) ends: Vec<i32>,
    /// Six nombres par plante, comme `core_sim::woods::Plant`.
    pub(crate) shrubs: Vec<f32>,
}

/// `pools` : celles du morceau, dans l'ordre des `Sheets::places`.
pub(crate) fn grow<'a>(
    ground: &Ground<WorldMap>,
    (cx, cy): (i64, i64),
    pools: impl Iterator<Item = &'a Pool>,
) -> Banks {
    let mut out = Banks::default();
    for pool in pools {
        Shore::read(ground, (cx, cy), pool).plant(&mut out);
        out.ends.push((out.tufts.len() / TUFT) as i32);
    }
    out
}

/// Une vasque et son tirage.
struct Shore<'a> {
    pool: &'a Pool,
    zone: Zone<'a, WorldMap>,
    /// Le milieu dans le monde (mm).
    home: (i64, i64),
    growth: Growth,
    rng: Rng,
}

impl<'a> Shore<'a> {
    fn read(ground: &'a Ground<WorldMap>, (cx, cy): (i64, i64), pool: &'a Pool) -> Self {
        let side = Ring::Middle.side_mm();
        let mm = |at: f32| (f64::from(at) * 1_000.0).round() as i64;
        let home = (
            (cx * side + mm(pool.x)).rem_euclid(WIDTH_MM.into()),
            cy * side + mm(pool.z),
        );
        let out = mm(pool.radius + REACH);
        let at = Vec2 {
            x: home.0 as i32,
            y: home.1.clamp(0, i64::from(DEPTH_MM) - 1) as i32,
        };
        let place = (home.0 as u64) << 32 ^ home.1 as u64;
        Self {
            pool,
            zone: ground.zone((home.0 - out, home.1 - out), (home.0 + out, home.1 + out)),
            home,
            growth: growth(ground.map().climate_at(at).biome),
            rng: Rng::new(ground.map().seed() ^ place.wrapping_mul(0x9E37_79B9_7F4A_7C15)),
        }
    }

    /// Du sol au niveau de l'eau (m), à `far` du milieu.
    fn over(&mut self, turn: f32, far: f32) -> f32 {
        let mm = |part: f32| (part * far * 1_000.0) as i64;
        let (x, y) = (self.home.0 + mm(turn.cos()), self.home.1 + mm(turn.sin()));
        self.zone.height_mm(x, y) as f32 / 1_000.0 - self.pool.level
    }

    /// De 0 à 1.
    fn draw(&mut self) -> f32 {
        self.rng.below(1 << 20) as f32 / (1 << 20) as f32
    }

    fn between(&mut self, (least, most): (f32, f32)) -> f32 {
        least + (most - least) * self.draw()
    }

    /// Autour de zéro, rarement loin : de -1 à 1.
    fn spread(&mut self) -> f32 {
        (self.draw() + self.draw() + self.draw()) * 2.0 / 3.0 - 1.0
    }

    fn plant(&mut self, out: &mut Banks) {
        if self.growth.tufts == 0 {
            return;
        }
        let half = self.between(ARC) * TAU / 2.0;
        let middle = self.pool.gentle + TAU / 2.0;
        // Trois ou quatre paquets, chacun sa part de l'arc, sa largeur et son nombre.
        let packs = 3 + self.rng.below(2);
        let mut centres = Vec::new();
        for n in 0..packs {
            let slot = (n as f32 + self.between((0.25, 0.75))) / packs as f32;
            let turn = middle + (slot * 2.0 - 1.0) * half;
            let wide = self.between((0.9, 2.4));
            let share = self.between((0.35, 1.5));
            centres.push(turn);
            let count = self.growth.tufts as f32 / packs as f32 * share;
            for _ in 0..count as u32 {
                self.tuft(out, turn, wide);
            }
        }
        for &(species, port) in self.growth.shrubs {
            let at = self.rng.below(packs) as usize;
            self.shrub(out, centres[at], species, port);
        }
    }

    /// En face de la berge douce.
    fn is_far_side(&self, turn: f32) -> bool {
        apart(turn, self.pool.gentle) > TAU / 2.0 * (1.0 - ARC.1) - STRAY
    }

    /// Un jonc au bord, ou une touffe plus basse derrière.
    fn tuft(&mut self, out: &mut Banks, turn: f32, wide: f32) {
        // Un paquet s'abaisse et s'éclaircit vers ses bouts.
        let aside = self.spread();
        let turn = turn + aside * wide / self.pool.edge_at(turn);
        if !self.is_far_side(turn) {
            return;
        }
        let rush = self.draw() < 0.28;
        let past = if rush {
            self.between((-0.4, 0.5))
        } else {
            0.05 + (REACH - 0.05) * self.draw().powi(2)
        };
        let far = self.pool.edge_at(turn) + past;
        let over = self.over(turn, far);
        if !(-WADE..HIGH).contains(&over) {
            return;
        }
        // Les plus éloignées de l'eau sont les plus basses.
        let low = (1.0 - 0.55 * (past / REACH).max(0.0)) * (1.0 - 0.5 * aside * aside);
        let (broad, tall) = if rush {
            (self.between((0.8, 1.2)), self.between((0.8, 1.45)))
        } else {
            (self.between((1.0, 1.7)), self.between((0.3, 0.75)))
        };
        let tall = tall * low;
        let (sin, cos) = (self.draw() * TAU).sin_cos();
        let (east, south) = (turn.cos() * far, turn.sin() * far);
        // Le premier nombre du tirage décide si l'herbe pousse ici : zéro, toujours.
        let fate = [0.0, self.draw(), self.draw(), self.draw()];
        let rows = [
            [cos * broad, 0.0, sin * broad, east],
            [0.0, tall, 0.0, over],
            [-sin * broad, 0.0, cos * broad, south],
        ];
        out.tufts.extend(rows.into_iter().flatten().chain(fate));
    }

    fn shrub(&mut self, out: &mut Banks, turn: f32, species: Species, port: Port) {
        let turn = turn + self.spread() * 1.2 / self.pool.edge_at(turn);
        if !self.is_far_side(turn) {
            return;
        }
        let past = self.between((1.3, 2.6));
        let far = self.pool.edge_at(turn) + past;
        let over = self.over(turn, far);
        let (x, z) = (
            self.pool.x + turn.cos() * far,
            self.pool.z + turn.sin() * far,
        );
        // Un arbuste tombé dans le morceau voisin n'a personne pour le poser.
        let side = Ring::Middle.side_mm() as f32 / 1_000.0;
        let inside = [x, z].iter().all(|at| (0.0..side).contains(at));
        if !inside || !(0.1..HIGH).contains(&over) {
            return;
        }
        let kind = (species as u16) << 4 | (port as u16) << 2 | self.rng.below(4) as u16;
        let yaw = self.draw() * TAU;
        let scale = self.between((0.85, 1.12));
        let y = self.pool.level + over;
        (out.shrubs).extend([x, y, z, yaw, scale, f32::from(kind)]);
    }
}

/// Entre deux directions, de zéro à un demi-tour.
fn apart(a: f32, b: f32) -> f32 {
    let gap = (a - b).rem_euclid(TAU);
    gap.min(TAU - gap)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::pools::around;
    use core_sim::planet::basins_near;

    /// Les bords de vingt vasques : le même semis deux fois, un côté ouvert, rien dans l'eau profonde.
    #[test]
    fn one_side_stays_open_and_nothing_stands_in_deep_water() {
        let ground = Ground::world(1);
        let (_, birth) = ground.map().birthplaces()[0];
        let mut green = 0;
        for basin in basins_near(&ground, birth, 4_000_000).iter().take(20) {
            let key = [basin.at.x, basin.at.y].map(|mm| i64::from(mm) / Ring::Middle.side_mm());
            let near = around(&ground, Ring::Middle, key[0], key[1]);
            let pools: Vec<_> = near.iter().filter(|pool| pool.is_own()).collect();
            let grown = || grow(&ground, (key[0], key[1]), pools.iter().copied());
            let banks = grown();
            assert_eq!(banks.tufts, grown().tufts);
            assert_eq!(banks.shrubs, grown().shrubs);
            assert_eq!(banks.ends.len(), pools.len());
            assert_eq!(banks.shrubs.len() % 6, 0);
            let mut from = 0;
            for (pool, &end) in pools.iter().zip(&banks.ends) {
                let own = &banks.tufts[from * TUFT..end as usize * TUFT];
                from = end as usize;
                for tuft in own.as_chunks::<TUFT>().0 {
                    let (east, over, south) = (tuft[3], tuft[7], tuft[11]);
                    assert!((-WADE..HIGH).contains(&over), "{over}");
                    let gap = apart(south.atan2(east), pool.gentle);
                    assert!(gap > 1.3, "à {gap} rad de la berge douce");
                }
                green += usize::from(!own.is_empty());
            }
        }
        assert!(green > 0);
    }

    /// Où regarder : par biome, la vasque la plus proche d'une naissance, en millimètres. Une ligne
    /// `VASQUE` chacune, pour les vues (`--lake-eye`, docs/systemes/sol-du-monde.md).
    #[test]
    #[ignore = "one world: run in release"]
    fn one_place_per_biome() {
        let ground = Ground::world(137_488);
        let mut near: Vec<_> = (ground.map().birthplaces().into_iter())
            .flat_map(|(_, birth)| {
                let far = move |at: Vec2| {
                    let gap = |a: i32, b: i32| f64::from(a) - f64::from(b);
                    gap(at.x, birth.x).hypot(gap(at.y, birth.y))
                };
                let found = basins_near(&ground, birth, 4_000_000);
                found.into_iter().map(move |basin| (far(basin.at), basin))
            })
            .collect();
        near.sort_by(|a, b| a.0.total_cmp(&b.0));
        for biome in Biome::ALL {
            let here = |at| ground.map().climate_at(at).biome == biome;
            if let Some((_, basin)) = near.iter().find(|(_, basin)| here(basin.at)) {
                let (at, bank) = (basin.at, basin.bank);
                println!("VASQUE {biome:?} {} {} {} {}", at.x, at.y, bank.x, bank.y);
            }
        }
    }
}
