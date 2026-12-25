//! Où essayer le ruban sur la carte telle qu'elle est : autour des dix lieux de naissance, le
//! meilleur endroit selon un critère écrit. Aucune position n'est fixe, chaque graine a sa planète.
//! Sert aux pilotes `--ribbon=…` ; rien du jeu n'en dépend.

use core_sim::planet::height::Ground;
use core_sim::planet::WorldMap;

/// Demi-largeur de la mesure de pente : la portée d'une patte de 1 m (mm).
const REACH: f64 = 750.0;
/// Pas de la recherche (mm). Descentes et plats, longs, se cherchent quatre fois moins serré.
const GRID: f64 = 8_000.0;
const METRE: f64 = 1_000.0;
/// Rien n'est retenu plus bas que cela au-dessus de la mer (mm).
const DRY: f64 = 1_500.0;

/// Un versant : plus raide que cela sur toute sa hauteur et sur 8 m de large (degrés).
const WALL: f64 = 41.0;
/// L'approche, 15 m tout droit, reste marchable (degrés).
const APPROACH: f64 = 30.0;
/// Du départ au pied (m).
const RUN_UP: f64 = 18.0;
/// Hauteur sous laquelle ce n'est qu'un ressaut (m).
const RISE: f64 = 3.0;
/// Une descente douce : pente moyenne (degrés), et longueur (m).
const DESCENT: std::ops::Range<f64> = 11.0..15.0;
const DESCENT_FOR: usize = 90;
const FLAT_FOR: usize = 120;
/// Un ressaut : sous le corps, juste assez doux pour porter (degrés), sur un versant trop raide.
const BUMP: std::ops::Range<f64> = 36.0..40.0;

/// Une ligne droite : hauteur gardée au-dessus de la mer (mm), pas de lecture (m), caps essayés.
const CLEAR: f64 = 2_000.0;
const LINE_STEP: usize = 24;
const TURNS: usize = 72;

/// Un endroit retenu. `score` : le plus grand l'emporte.
#[derive(Clone, Debug)]
pub struct Place {
    pub score: f64,
    /// Place dans le monde, en millimètres, et cap, en radians depuis l'est vers le sud.
    pub at: [f64; 2],
    pub course: f64,
    /// Pente (degrés) : au milieu du versant, moyenne de la descente, la pire du plat.
    pub slope: f64,
    /// Hauteur du versant, ou dénivelé du trajet, en mètres.
    pub rise: f64,
}

#[derive(Clone, Debug, Default)]
pub struct Places {
    /// Départ au pied d'un versant, face à lui.
    pub wall: Option<Place>,
    /// Le point le plus raide du même versant.
    pub slide: Option<Place>,
    /// Un ressaut de moins de 3 m au milieu d'un versant trop raide : il ne doit pas porter.
    pub bump: Option<Place>,
    pub down: Option<Place>,
    pub flat: Option<Place>,
    /// La pente la plus raide rencontrée, en degrés, et la part du sol sec à plus de 40°.
    pub steepest: f64,
    pub over: f64,
}

/// Départ et cap de la plus longue ligne droite au sec depuis un lieu de naissance, `metres` au plus ;
/// à longueur égale, la moins raide. `rise` : sa longueur, en mètres ; `slope` : sa pire pente.
pub fn dry_line(ground: &Ground<WorldMap>, metres: usize) -> Option<Place> {
    let land = Land(ground);
    let mut best = None;
    for (_, near) in ground.map().birthplaces() {
        let home = ground.landing(near);
        let at = [f64::from(home.x), f64::from(home.y)];
        for turn in 0..TURNS {
            let course = turn as f64 / TURNS as f64 * std::f64::consts::TAU;
            let way = [course.cos(), course.sin()];
            let dry: Vec<f64> = (0..=metres)
                .step_by(LINE_STEP)
                .map(|k| land.height(along(at, way, k as f64 * METRE)))
                .take_while(|height| *height > CLEAR)
                .collect();
            let long = dry.len().saturating_sub(1) * LINE_STEP;
            let worst = dry
                .windows(2)
                .map(|pair| (pair[1] - pair[0]).abs() / (LINE_STEP as f64 * METRE))
                .fold(0.0, f64::max);
            let place = Place {
                score: long as f64 - worst,
                at,
                course,
                slope: worst.atan().to_degrees(),
                rise: long as f64,
            };
            keep(&mut best, Some(place));
        }
    }
    best
}

/// Cherche à `metres` à la ronde des dix lieux. Compter une seconde par kilomètre carré et par fil.
pub fn search(ground: &Ground<WorldMap>, metres: f64) -> Places {
    let land = Land(ground);
    let threads = std::thread::available_parallelism().map_or(1, usize::from);
    let found: Vec<Scout> = std::thread::scope(|scope| {
        let hands: Vec<_> = (0..threads)
            .map(|k| scope.spawn(move || Scout::sweep(land, metres * METRE, k, threads)))
            .collect();
        hands.into_iter().filter_map(|h| h.join().ok()).collect()
    });
    let mut all = Scout::default();
    for one in found {
        keep(&mut all.places.wall, one.places.wall);
        keep(&mut all.places.bump, one.places.bump);
        keep(&mut all.places.down, one.places.down);
        keep(&mut all.places.flat, one.places.flat);
        all.places.steepest = all.places.steepest.max(one.places.steepest);
        all.dry += one.dry;
        all.steep += one.steep;
    }
    let mut places = all.places;
    places.over = f64::from(all.steep) / f64::from(all.dry.max(1));
    places.slide = places.wall.as_ref().map(|wall| {
        let way = [wall.course.cos(), wall.course.sin()];
        let foot = along(wall.at, way, RUN_UP * METRE);
        // Le point le plus raide du versant, à plus de 3 m de son pied.
        let last = (land.face(foot, way) / METRE).max(4.0) as i32;
        let spots = (3..last).map(|k| along(foot, way, f64::from(k) * METRE));
        let steepest = spots.max_by(|a, b| land.steep(*a).total_cmp(&land.steep(*b)));
        let at = steepest.unwrap_or(foot);
        Place {
            at,
            slope: land.steep(at),
            ..wall.clone()
        }
    });
    places
}

fn keep(best: &mut Option<Place>, new: Option<Place>) {
    let Some(new) = new else {
        return;
    };
    // À égalité, la place départage : le résultat ne dépend pas du nombre de fils.
    let order = |p: &Place| (p.score, p.at[0], p.at[1]);
    if best.as_ref().is_none_or(|old| order(&new) > order(old)) {
        *best = Some(new);
    }
}

fn along([x, y]: [f64; 2], way: [f64; 2], far: f64) -> [f64; 2] {
    [x + way[0] * far, y + way[1] * far]
}

#[derive(Clone, Copy)]
struct Land<'a>(&'a Ground<WorldMap>);

impl Land<'_> {
    fn height(&self, [x, y]: [f64; 2]) -> f64 {
        f64::from(self.0.height_mm(x as i64, y as i64))
    }

    /// Pente (tangente) vers l'est et vers le sud.
    fn lean(&self, at: [f64; 2]) -> [f64; 2] {
        [[1.0, 0.0], [0.0, 1.0]].map(|way| {
            let rise = self.height(along(at, way, REACH)) - self.height(along(at, way, -REACH));
            rise / (2.0 * REACH)
        })
    }

    fn steep(&self, at: [f64; 2]) -> f64 {
        let [x, y] = self.lean(at);
        x.hypot(y).atan().to_degrees()
    }

    /// Longueur (mm) de versant trop raide devant `at`, sur 8 m de large.
    fn face(&self, at: [f64; 2], way: [f64; 2]) -> f64 {
        let side = [-way[1], way[0]];
        let held = (1..80).take_while(|k| {
            let spot = along(at, way, f64::from(*k) * 0.5 * METRE);
            [-4.0, 0.0, 4.0]
                .iter()
                .all(|aside| self.steep(along(spot, side, aside * METRE)) > WALL)
        });
        held.count() as f64 * 0.5 * METRE
    }

    /// Pente le long de `way` (degrés), tous les `step` mètres.
    fn line(&self, at: [f64; 2], way: [f64; 2], metres: usize, step: usize) -> Vec<f64> {
        let one = |k: usize| {
            let [x, y] = self.lean(along(at, way, k as f64 * METRE));
            (x * way[0] + y * way[1]).atan().to_degrees()
        };
        (0..metres).step_by(step).map(one).collect()
    }

    fn wall(&self, at: [f64; 2], up: [f64; 2]) -> Option<Place> {
        let below = self.face(at, up.map(|v| -v));
        let foot = along(at, up, -below);
        let long = below + self.face(at, up);
        let rise = (self.height(along(foot, up, long)) - self.height(foot)) / METRE;
        let start = along(foot, up, -RUN_UP * METRE);
        let walkable = |k: i32| self.steep(along(foot, up, f64::from(-k) * METRE)) < APPROACH;
        if rise < RISE || self.height(start) < DRY || !(3..RUN_UP as i32).all(walkable) {
            return None;
        }
        Some(Place {
            score: rise,
            at: start,
            course: up[1].atan2(up[0]),
            slope: self.steep(along(foot, up, 0.5 * long)),
            rise,
        })
    }

    /// Un ressaut de versant : porte sous le corps, trop raide à 1,5 et 3 m, dessus comme dessous.
    fn bump(&self, at: [f64; 2], up: [f64; 2], steep: f64) -> Option<Place> {
        // Mesuré dans le sens de la montée : une crête ou un creux n'est pas un ressaut.
        let around = [-3.0, -1.5, 1.5, 3.0].map(|k| {
            let [x, y] = self.lean(along(at, up, k * METRE));
            (x * up[0] + y * up[1]).atan().to_degrees()
        });
        let least = around.into_iter().fold(f64::MAX, f64::min);
        let foot = along(at, up, -3.0 * METRE);
        if least < WALL || self.height(foot) < DRY {
            return None;
        }
        Some(Place {
            score: least,
            at,
            course: up[1].atan2(up[0]),
            slope: steep,
            rise: (self.height(along(at, up, 3.0 * METRE)) - self.height(foot)) / METRE,
        })
    }

    /// La descente la plus régulière.
    fn down(&self, at: [f64; 2], way: [f64; 2]) -> Option<Place> {
        let mean = |slopes: &[f64]| slopes.iter().sum::<f64>() / slopes.len() as f64;
        if !DESCENT.contains(&-mean(&self.line(at, way, DESCENT_FOR, 15))) {
            return None;
        }
        let slopes = self.line(at, way, DESCENT_FOR, 1);
        let slope = mean(&slopes);
        let end = self.height(along(at, way, (DESCENT_FOR as f64 + 10.0) * METRE));
        if !DESCENT.contains(&-slope) || end < DRY {
            return None;
        }
        let spread = slopes.iter().map(|s| (s - slope).powi(2)).sum::<f64>();
        Some(Place {
            score: -(spread / slopes.len() as f64).sqrt(),
            at,
            course: way[1].atan2(way[0]),
            slope: -slope,
            rise: (end - self.height(at)) / METRE,
        })
    }

    /// Le trajet le plus plat, dans le meilleur de huit caps.
    fn flat(&self, at: [f64; 2]) -> Option<Place> {
        let mut best = None;
        for turn in 0..8 {
            let course = f64::from(turn) * std::f64::consts::FRAC_PI_4;
            let way = [course.cos(), course.sin()];
            let worst = |slopes: Vec<f64>| slopes.iter().fold(0.0_f64, |w, s| w.max(s.abs()));
            if worst(self.line(at, way, FLAT_FOR, 20)) > 4.0 {
                continue;
            }
            let end = self.height(along(at, way, FLAT_FOR as f64 * METRE));
            let (slope, rise) = (
                worst(self.line(at, way, FLAT_FOR, 1)),
                (end - self.height(at)) / METRE,
            );
            if end > DRY {
                let place = Place {
                    score: -slope - rise.abs(),
                    at,
                    course,
                    slope,
                    rise,
                };
                keep(&mut best, Some(place));
            }
        }
        best
    }
}

#[derive(Default)]
struct Scout {
    places: Places,
    dry: u32,
    steep: u32,
}

impl Scout {
    /// Une rangée sur `threads`, à partir de la `k`-ième.
    fn sweep(land: Land, radius: f64, k: usize, threads: usize) -> Self {
        let mut out = Self::default();
        let side = (radius / GRID) as i64;
        for (_, home) in &land.0.map().birthplaces() {
            for j in (-side..=side).skip(k).step_by(threads) {
                for i in -side..=side {
                    let at = [
                        f64::from(home.x) + i as f64 * GRID,
                        f64::from(home.y) + j as f64 * GRID,
                    ];
                    out.look(land, at, i % 4 == 0 && j % 4 == 0);
                }
            }
        }
        out
    }

    fn look(&mut self, land: Land, at: [f64; 2], long: bool) {
        if land.height(at) < DRY {
            return;
        }
        let [x, y] = land.lean(at);
        let tan = x.hypot(y);
        let steep = tan.atan().to_degrees();
        let up = [x, y].map(|v| v / tan.max(1e-9));
        self.dry += 1;
        self.steep += u32::from(steep > 40.0);
        self.places.steepest = self.places.steepest.max(steep);
        if steep > WALL {
            keep(&mut self.places.wall, land.wall(at, up));
        }
        if BUMP.contains(&steep) {
            keep(&mut self.places.bump, land.bump(at, up, steep));
        }
        if long && (4.0..22.0).contains(&steep) {
            keep(&mut self.places.down, land.down(at, up.map(|v| -v)));
        }
        if long && steep < 4.0 {
            keep(&mut self.places.flat, land.flat(at));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Une minute sans optimisation : `cargo test --release -p godot_bridge places -- --ignored
    /// --nocapture`. Imprime aussi le coût des deux lectures de hauteur.
    #[test]
    #[ignore = "lent, à lancer à la main"]
    fn the_first_map_has_its_places() {
        let ground = Ground::world(1);
        let start = std::time::Instant::now();
        let places = search(&ground, 700.0);
        println!("{:.1} s : {places:#?}", start.elapsed().as_secs_f32());
        let start = std::time::Instant::now();
        let line = dry_line(&ground, 4_000);
        println!("{:.1} s : {line:?}", start.elapsed().as_secs_f32());
        let (start, mut sum) = (std::time::Instant::now(), 0);
        let home = ground.map().birthplaces()[0].1;
        for k in 0..100_000_i64 {
            let (x, y) = (k / 25 * 90 + k % 5 * 500, k / 5 % 5 * 500);
            sum += i64::from(ground.height_mm(i64::from(home.x) + x, i64::from(home.y) + y));
        }
        let each = start.elapsed().as_secs_f64() * 1e6 / 4_000.0;
        println!("25 hauteurs recalculées : {each:.1} µs ({sum})");
        assert!(places.flat.is_some() && places.down.is_some() && places.wall.is_some());
        // De 3 m dessous à 3 m dessus, on monte bien d'un versant.
        assert!(places.bump.is_none_or(|bump| bump.rise > 4.0));
        assert!(line.is_some_and(|line| line.rise > 1_000.0));
    }
}
