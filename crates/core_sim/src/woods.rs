//! Les arbres et les arbustes du monde ouvert, tirés de la carte (spec 022).
//!
//! Fonction pure de (graine, carte, place) : présence, essence, port et tirage se décident en
//! entiers. Deux strates, chacune sur sa grille mondiale : une graine par case, posée au hasard. Une
//! graine prend selon la densité que la carte donne à sa place, puis cède à une voisine trop proche.
//! Cela ne lit que la carte, donc deux morceaux voisins tranchent pareil de part et d'autre de leur
//! bord. Le sol du morceau (pente, eau, paroi) ne fait ensuite que retirer des plantes.
//!
//! Page : `docs/systemes/arbres-du-monde.md`.

mod draw;
mod grid;
mod kinds;
mod site;
#[cfg(test)]
mod tests;

use grid::{Seed, Stratum};
pub use kinds::{Port, Species};

use crate::planet::height::POINTS;
use crate::planet::{Biome, WorldMap, DEPTH_MM, WIDTH_MM};
use crate::Vec2;
use draw::{draw, mul, ramp, salt, Cover, Wave, ONE};
use kinds::{flora_of, Flora, Layer, FLORAS, LOW_FROM};
use site::{Site, SIDE_MM};

/// Monte à chaque changement du semis.
pub const WOODS_VERSION: u32 = 2;

/// Rien plus bas que cela au-dessus de la mer (mm).
const DRY_MM: i64 = 1_200;
/// Part des bois en clairière, puis en clairière ou en ourlet (`ONE` = 4 096) : 11 et 17 %.
const GLADE: i64 = 450;
const HEM: i64 = 700;
/// Demi-largeur ouverte sur le chemin garanti, et ce qu'un bruit y ajoute (mm).
const TRAIL_MM: (i64, i64) = (2_500, 1_200);
/// Cercle libre autour de la naissance (mm).
const BIRTH_MM: i64 = 25_000;
/// Pentes en millièmes : 30, 38, 42 et 48°.
const LEAN: [i64; 4] = [577, 781, 900, 1_110];
/// Températures de 0 à 100, × 16 (voir `Climate`) : la dernière bande avant la toundra, de +0,5 à
/// −1,5 °C, puis le seuil des côtes chaudes, 11,5 °C.
const CHILL: (i64, i64) = (410, 370);
const WARM: i64 = 630;
/// Taille moyenne d'une pièce de fourré du maquis (mm).
const ROOM_MM: i64 = 36_000;
/// Un arbuste ne pousse pas plus près d'un tronc que cela (mm).
const FOOT_MM: i64 = 1_200;

/// Les deux grilles : côté d'une case (mm) et premier domaine de tirage, arbres puis arbustes.
const TREES: (i64, u64) = (3_000, 800);
const SHRUBS: (i64, u64) = (1_500, 810);
/// Plus gros tronc de chaque strate, à la plus grande taille, et ce qu'on laisse autour (mm).
const ROOM_AROUND: [i64; 2] = [420 + 350, 60 + 100];

/// Où tombe la graine d'une case, le long d'un axe (mm).
fn placed(cell: i64, k: i64, bits: u64) -> i64 {
    k * cell + (((bits & 0xFFFF) as i64 * cell) >> 16)
}

/// Aucun tronc ne peut toucher ce point du monde, arbre ou arbuste : aucune case voisine n'y a sa
/// graine. Prudent, car une graine sur deux ou plus ne prend pas ; mais cela ne lit ni la carte ni le
/// sol, et vaut pour tout ce que [`Woods::sow`] peut faire pousser.
pub fn is_open(seed: u64, at: Vec2) -> bool {
    let (x, y) = (
        i64::from(at.x).rem_euclid(i64::from(WIDTH_MM)),
        i64::from(at.y),
    );
    [TREES, SHRUBS]
        .into_iter()
        .zip(ROOM_AROUND)
        .all(|((cell, domain), room)| {
            let salt = salt(seed, domain);
            let around = i64::from(WIDTH_MM) / cell;
            let (i, j) = (x / cell, y.div_euclid(cell));
            (-1..=1).all(|dj| {
                (-1..=1).all(|di| {
                    let spot = draw(salt, (i + di).rem_euclid(around), j + dj);
                    let dx = placed(cell, i + di, spot) - x;
                    let dy = placed(cell, j + dj, spot >> 16) - y;
                    dx * dx + dy * dy >= room * room
                })
            })
        })
}

/// Une plante. Longueurs en mètres, `x` et `z` depuis le coin nord-ouest du morceau, `y` absolu ;
/// `yaw` en radians ; `kind` = essence × 16 + port × 4 + tirage (0 à 3).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Plant {
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub yaw: f32,
    pub scale: f32,
    pub kind: u16,
}

impl Plant {
    pub fn species(&self) -> Species {
        Species::ALL[usize::from(self.kind >> 4) % 16]
    }

    pub fn port(&self) -> Port {
        Port::ALL[usize::from(self.kind >> 2 & 3)]
    }

    /// Rayon de l'obstacle à 1 m de haut, en mètres (règle 10). Aucune collision ne s'en sert encore.
    pub fn trunk(&self) -> f32 {
        let young = if self.port() == Port::Young {
            0.35
        } else {
            1.0
        };
        self.species().girth_mm().1 as f32 / 1_000.0 * self.scale * young
    }
}

/// Graines semées selon la densité voulue, toutes deux fois l'aire du disque libre d'une plante
/// (en `ONE`). Mesuré sur un tirage uniforme de 48 000 cases.
const YIELD: [(i64, i64); 10] = [
    (0, 0),
    (594, 635),
    (1_147, 1_270),
    (2_089, 2_580),
    (2_908, 3_850),
    (3_809, 5_775),
    (4_506, 7_700),
    (5_202, 10_281),
    (5_734, 12_861),
    (6_308, 20_111),
];

/// Ce que la carte donne à une place, avant de regarder le sol.
struct Offer {
    flora: &'static Flora,
    /// Plantes à l'hectare, en centièmes.
    per_ha: i64,
    cold: i64,
    young: i64,
    edge: bool,
    /// Maquis : essences hautes ou basses seulement.
    only: Option<std::ops::Range<usize>>,
}

impl Offer {
    fn scale(&mut self, part: i64) {
        self.per_ha = mul(self.per_ha, part);
    }

    fn layer(&self, shrub: bool) -> &'static Layer {
        self.flora.layer(shrub)
    }

    fn mix(&self, shrub: bool) -> &'static [(Species, i64)] {
        let mix = self.layer(shrub).mix;
        self.only.clone().map_or(mix, |range| &mix[range])
    }

    /// Chance qu'une case de `cell` mm de côté porte une graine, en 65 536es : de quoi garder la
    /// densité voulue une fois les voisines trop proches écartées.
    fn odds(&self, cell: i64, shrub: bool) -> i64 {
        let per_ha = self.per_ha.min(self.flora.most(shrub));
        odds(self.flora, self.mix(shrub), per_ha, cell, shrub)
    }
}

/// Voir [`Offer::odds`].
fn odds(flora: &Flora, mix: &[(Species, i64)], per_ha: i64, cell: i64, shrub: bool) -> i64 {
    let total: i64 = mix.iter().map(|(_, share)| share).sum();
    let gaps: i64 = mix.iter().map(|(s, share)| s.girth_mm().0 * share).sum();
    let layer = flora.layer(shrub);
    let gap = gaps / total * layer.pack / 100;
    // Aire du disque libre autour d'une plante, en centièmes de mm².
    let disc = gap * gap * 314;
    let climb = if shrub { flora.climb } else { 100 };
    // Un hectare fait 10^10 mm².
    let want = (disc / 1_000 * per_ha / 1_000 * climb / 100 * ONE / 100_000_000).min(6_300);
    let k = YIELD.partition_point(|(kept, _)| *kept <= want);
    let ((a, from), (b, to)) = (YIELD[k - 1], YIELD[k]);
    let sown = from + (want - a) * (to - from) / (b - a);
    sown * 1_600 * cell * cell / disc
}

/// Le semis d'une graine de monde.
#[derive(Clone, Debug)]
pub struct Woods {
    seed: u64,
    birth: Option<Vec2>,
    /// Écart du biome lu, vers l'est puis vers le sud : 150 m, puis 26 m.
    drift: [Wave; 2],
    fray: [Wave; 2],
    /// Clairières, bosquets, plaques d'essences, bois clairs ou serrés.
    glades: Cover,
    groves: Cover,
    patches: Cover,
    stock: Cover,
}

impl Woods {
    pub fn new(seed: u64) -> Self {
        let wave = |domain, turn, cell| Wave::new(salt(seed, domain), turn, cell);
        Self {
            seed,
            birth: None,
            drift: [wave(300, (3, 4), 768_000), wave(301, (4, 3), 768_000)],
            fray: [wave(310, (5, 12), 336_000), wave(311, (12, 5), 336_000)],
            glades: Cover::new(
                seed,
                400,
                &[
                    ((4, 3), 336_000, 100),
                    ((12, 5), 504_000, 30),
                    ((8, 15), 168_000, 9),
                ],
            ),
            groves: Cover::new(seed, 500, &[((12, 5), 768_000, 100), ((4, 3), 144_000, 45)]),
            patches: Cover::new(seed, 600, &[((3, 4), 384_000, 100), ((5, 12), 448_000, 55)]),
            stock: Cover::new(seed, 700, &[((15, 8), 2_016_000, 1)]),
        }
    }

    /// Le même semis, avec un cercle de 25 m libre autour de la naissance (mm dans le monde).
    pub fn around_birth(mut self, at: Vec2) -> Self {
        self.birth = Some(at);
        self
    }

    /// Les plantes dont le pied est dans le morceau moyen (`cx`, `cy`) ; `cx` croît sans fin vers
    /// l'est. `heights` : ses 513 × 513 hauteurs en mètres, au pas de 1,5 m, ligne par ligne vers le
    /// sud. `beyond` : la hauteur (mm) d'un point du monde (mm, `x` peut sortir du tour), la même que
    /// celle des morceaux ; elle n'est lue que près des parois, jusqu'à 15 m hors du morceau. `lake` :
    /// le niveau de l'eau d'un lac en un point du monde (`Lakes::level_mm`). Les arbres d'abord.
    pub fn sow(
        &self,
        map: &WorldMap,
        cx: i64,
        cy: i64,
        heights: &[f32],
        beyond: impl Fn(i64, i64) -> i32,
        lake: impl Fn(i64, i64) -> Option<i32>,
    ) -> Vec<Plant> {
        let corner = (cx * SIDE_MM, cy * SIDE_MM);
        let [mut trees, shrubs] = self.strata(map, corner, heights, &beyond, &lake);
        trees.extend(shrubs);
        trees
    }

    /// `left`, `top` : coin du carré de 768 m (mm), sur le pas des cases de la carte.
    fn strata(
        &self,
        map: &WorldMap,
        (left, top): (i64, i64),
        heights: &[f32],
        beyond: &dyn Fn(i64, i64) -> i32,
        lake: &dyn Fn(i64, i64) -> Option<i32>,
    ) -> [Vec<Plant>; 2] {
        assert_eq!(
            heights.len(),
            POINTS * POINTS,
            "hauteurs d'un morceau moyen"
        );
        let left = left.rem_euclid(i64::from(WIDTH_MM));
        if !(0..i64::from(DEPTH_MM)).contains(&top) {
            return Default::default();
        }
        let site = Site::read(map, left, top, heights, beyond, lake);
        if site.drowned(DRY_MM) {
            return Default::default();
        }
        let grid = |(cell, domain): (i64, u64), margin, shrub| Stratum {
            cell,
            margin,
            salts: std::array::from_fn(|k| salt(self.seed, domain + k as u64)),
            shrub,
            most: std::array::from_fn(|k| {
                let flora = &FLORAS[k];
                let mix = flora.layer(shrub).mix;
                // Les essences hautes du maquis, plus larges, demandent plus de graines que toutes.
                let mix = if flora.shrubs.pack < 100 && shrub {
                    &mix[..LOW_FROM]
                } else {
                    mix
                };
                odds(flora, mix, flora.most(shrub), cell, shrub)
            }),
        };
        // Un arbuste regarde les troncs jusqu'à une case hors du morceau : une marge de plus.
        let trees = grid(TREES, 8, false);
        let kept = self.settle(&site, &trees);
        let shrubs = grid(SHRUBS, 7, true);
        let low = self.settle(&site, &shrubs);
        let grown = trees
            .inside(&kept)
            .filter_map(|seed| self.grow(&site, seed));
        let bushes = shrubs
            .inside(&low)
            .filter(|seed| !trees.any_within(&kept, seed, FOOT_MM))
            .filter_map(|seed| self.grow(&site, seed));
        [grown.collect(), bushes.collect()]
    }

    /// Les graines qui prennent et ne se gênent pas, une place par case de la grille.
    fn settle(&self, site: &Site, grid: &Stratum) -> Vec<Option<Seed>> {
        let shrub = grid.shrub;
        // Ce qu'aucune case lue ici ne peut faire prendre ne se regarde pas.
        let most = site
            .cells()
            .iter()
            .filter_map(|cell| flora_of(cell.biome, true).max(flora_of(cell.biome, false)))
            .map(|k| grid.most[k])
            .max()
            .unwrap_or(0);
        let around = i64::from(WIDTH_MM) / grid.cell;
        let (first, top) = (site.left / grid.cell, site.top / grid.cell);
        let rows = 0..i64::from(DEPTH_MM) / grid.cell;
        let range = -grid.margin..SIDE_MM / grid.cell + grid.margin;
        let mut seeds = Vec::with_capacity((grid.wide() * grid.wide()) as usize);
        for j in range.clone() {
            for i in range.clone() {
                let (column, row) = ((first + i).rem_euclid(around), top + j);
                let spot = draw(grid.salts[0], column, row);
                let (x, y) = (placed(grid.cell, i, spot), placed(grid.cell, j, spot >> 16));
                let sprout = || {
                    let chance = (spot >> 32 & 0xFFFF) as i64;
                    if chance >= most {
                        return None;
                    }
                    let offer = self.offer(site, grid, (x, y), spot)?;
                    if chance >= offer.odds(grid.cell, shrub) {
                        return None;
                    }
                    let fate = draw(grid.salts[1], column, row);
                    let species = self.choose(&offer, site.world(x, y), fate, shrub);
                    let layer = offer.layer(shrub);
                    Some(Seed {
                        x: x as i32,
                        y: y as i32,
                        rank: draw(grid.salts[2], column, row),
                        fate,
                        gap: (species.girth_mm().0 * layer.pack / 100) as i32,
                        species,
                        cold: offer.cold as i16,
                        young: offer.young as i16,
                        edge: offer.edge,
                        climb: if shrub { offer.flora.climb as u8 } else { 0 },
                    })
                };
                seeds.push(rows.contains(&row).then(sprout).flatten());
            }
        }
        grid.thin(&mut seeds);
        seeds
    }

    /// Ce que la carte permet en un point du morceau ou de sa marge. `None` : rien.
    fn offer(&self, site: &Site, grid: &Stratum, (x, y): (i64, i64), spot: u64) -> Option<Offer> {
        let shrub = grid.shrub;
        let (wx, wy) = site.world(x, y);
        if let Some(birth) = self.birth {
            let turn = i64::from(WIDTH_MM);
            let dx = (wx - i64::from(birth.x) + turn / 2).rem_euclid(turn) - turn / 2;
            let dy = wy - i64::from(birth.y);
            if dx * dx + dy * dy < BIRTH_MM * BIRTH_MM {
                return None;
            }
        }
        let fray = [0, 1].map(|k| self.fray[k].at(wx, wy));
        let corners = site.corners(x, y);
        let blend = |read: fn(&site::Cell) -> i64| {
            corners.iter().map(|(cell, w)| read(cell) * w).sum::<i64>() / ONE
        };
        // Le biome est lu à côté : une grande dérive, un bord effiloché, puis un tirage par graine,
        // qui mêle les deux côtés sur une trentaine de mètres.
        let drift =
            [0, 1].map(|k| self.drift[k].at(wx, wy) * 160_000 / ONE + fray[k] * 14_000 / ONE);
        let shake = [spot >> 48 & 0xFF, spot >> 56].map(|b| (b as i64 - 128) * 110);
        let warmth = blend(|cell| cell.warmth);
        let read = |x: i64, y: i64| {
            let biome = site.cell_at(x, y).biome;
            (biome, flora_of(biome, warmth >= WARM))
        };
        let (biome, flora) = read(x + drift[0] + shake[0], y + drift[1] + shake[1]);
        let flora = flora?;
        if (spot >> 32 & 0xFFFF) as i64 >= grid.most[flora] {
            return None;
        }
        let flora = &FLORAS[flora];

        // Aucune plante dans une case d'eau ; autour, une berge nue de 0 à 18 m, que le bruit ondule.
        let water = blend(|cell| cell.water);
        let bank = (1_150 + fray[0] * 2 / 5).clamp(300, 2_000);
        if water >= bank || site.cell_at(x, y).water > 0 {
            return None;
        }
        let trail = blend(|cell| cell.trail);
        let mut beside = water > 60;
        if trail < 130 {
            let far = site.trail_mm(x, y);
            if trail < 7 || far < TRAIL_MM.0 + TRAIL_MM.1 * fray[1].abs() / ONE {
                return None;
            }
            beside |= far < 7_000;
        }

        let (middle, _) = read(x + drift[0], y + drift[1]);
        let mut offer = Offer {
            flora,
            per_ha: flora.layer(shrub).per_ha,
            cold: 0,
            young: 570,
            edge: beside || middle != biome || !flora.is_wood(),
            only: None,
        };

        // Bois clairs et bois serrés, terrain humide, bord de l'eau.
        offer.scale(3_480 + self.stock.at(wx, wy) * 3 / 10);
        offer.scale(3_890 + blend(|cell| cell.wet) / 4);
        let shore = ramp(300, 90, blend(|cell| cell.river));
        let gain = match (flora.is_wood(), biome) {
            (true, _) | (_, Biome::Maquis | Biome::Marsh) => shore / 5,
            _ if shrub => shore,
            _ => 2 * shore,
        };
        offer.scale(ONE + gain);

        let grove = self.groves.at(wx, wy);
        if biome == Biome::Maquis {
            self.thicket(&mut offer, (wx, wy), fray, spot, shrub)?;
        }
        if flora.is_wood() {
            let glade = self.glades.at(wx, wy);
            if glade < GLADE {
                // Une clairière reste une clairière : quelques buissons bas.
                offer.scale(if shrub { 500 } else { 0 });
            } else if glade < HEM {
                offer.edge = true;
                offer.young = 1_700;
                offer.scale(if shrub { 8_600 } else { 2_600 });
            } else if glade < HEM + 130 {
                offer.edge = true;
            }
        } else if !(shrub && biome == Biome::Maquis) {
            let (ground, share) = flora.groves;
            let share = if shrub { share / 3 } else { share };
            let inside = ramp(ground * ONE / 100 + 160, ground * ONE / 100 - 160, grove);
            let open = (100 - share) * ONE / 100;
            offer.scale(open + inside * share / ground);
            if shrub {
                offer.young = 900;
            } else if inside > 0 {
                offer.young = 800;
            }
        }

        // La limite froide : une part du terrain qui se réduit, en bosquets de plus en plus rares.
        offer.cold = match biome {
            Biome::Tundra => ONE,
            Biome::Taiga | Biome::TemperateForest | Biome::Marsh => {
                let near = blend(|cell| cell.cold) * 2;
                near.max(ramp(CHILL.0, CHILL.1, warmth) * 3 / 4).min(ONE)
            }
            _ => 0,
        };
        let cold = offer.cold;
        if cold > 0 && biome != Biome::Tundra {
            if shrub {
                offer.scale(ONE + cold / 2);
            } else {
                let holds = ONE - cold;
                let inside = ramp(holds + 200, holds - 200, grove);
                offer.scale(mul(inside, ONE - cold / 2));
                offer.edge |= cold > 1_000;
                offer.young += cold * 2 / 5;
            }
        }
        (offer.per_ha > 0).then_some(offer)
    }

    /// Le maquis : pièces de fourré haut séparées par des passages de 1,5 à 5 m qui se rejoignent,
    /// ourlets et clairières de buissons bas (`docs/monde/arbres/semis.md`).
    fn thicket(
        &self,
        offer: &mut Offer,
        (x, y): (i64, i64),
        fray: [i64; 2],
        spot: u64,
        shrub: bool,
    ) -> Option<()> {
        let inside = self.room_mm(x, y, fray);
        if !shrub {
            // Un arbre tient dans le fourré, jamais sur un passage.
            offer.young = 800;
            return (inside > 300).then_some(());
        }
        offer.edge = inside < 2_600;
        offer.young = 500;
        let (low, part) = match inside {
            2_200.. => (false, ONE),
            800.. => (spot >> 20 & 1 == 0, 4_600),
            0.. => (true, 3_700),
            -1_500..0 => return None,
            _ => (true, 900),
        };
        offer.per_ha = mul(offer.per_ha, part);
        let count = offer.flora.shrubs.mix.len();
        offer.only = Some(if low { LOW_FROM..count } else { 0..LOW_FROM });
        Some(())
    }

    /// Distance au bord du fourré, en millimètres : positive dedans, négative sur un passage, sous
    /// −1,5 m au milieu d'une clairière.
    fn room_mm(&self, x: i64, y: i64, fray: [i64; 2]) -> i64 {
        let salt = salt(self.seed, 820);
        let around = i64::from(WIDTH_MM) / ROOM_MM;
        let (x, y) = (x + fray[0] * 9_000 / ONE, y + fray[1] * 9_000 / ONE);
        let (i, j) = (x.div_euclid(ROOM_MM), y.div_euclid(ROOM_MM));
        // Les deux graines de pièce les plus proches.
        let mut best = [(i64::MAX, 0, 0, 0u64); 2];
        for dj in -1..=1 {
            for di in -1..=1 {
                let node = draw(salt, (i + di).rem_euclid(around), j + dj);
                let place = |k: i64, bits: u64| {
                    k * ROOM_MM + ROOM_MM / 10 + (bits & 0xFFFF) as i64 * (ROOM_MM * 4 / 5) / 65_536
                };
                let (px, py) = (place(i + di, node), place(j + dj, node >> 16));
                let far = (x - px).pow(2) + (y - py).pow(2);
                if far < best[0].0 {
                    best = [(far, px, py, node), best[0]];
                } else if far < best[1].0 {
                    best[1] = (far, px, py, node);
                }
            }
        }
        let [a, b] = best;
        let apart = ((a.1 - b.1).pow(2) + (a.2 - b.2).pow(2)).isqrt().max(1);
        let border = (b.0 - a.0) / (2 * apart);
        // Chaque passage a sa largeur ; un sur six est bouché.
        let pass = (a.3 ^ b.3) >> 32;
        let half = if pass.is_multiple_of(6) {
            -3_000
        } else {
            750 + (pass >> 8 & 0x3FF) as i64 * 1_700 / 1_024 + fray[0] * 700 / ONE
        };
        let glade = (self.glades.at(x, y) - 300) * 20;
        (border - half).min(glade)
    }

    /// L'essence d'une place : par plaques, sans changer les parts.
    fn choose(&self, offer: &Offer, (x, y): (i64, i64), fate: u64, shrub: bool) -> Species {
        let mix = offer.mix(shrub);
        let total: i64 = mix.iter().map(|(_, share)| share).sum();
        // Une valeur uniforme plus un tirage, modulo 1, reste uniforme.
        let turn = self.patches.at(x, y) + (fate >> 38 & 0xFFF) as i64 * 2 / 5;
        let turn = (turn + if shrub { 1_500 } else { 0 }) % ONE;
        let mut left = turn * total / ONE;
        for (species, share) in mix {
            left -= share;
            if left < 0 {
                return *species;
            }
        }
        mix[mix.len() - 1].0
    }

    /// Rayon du pied d'un arbre, qui s'évase : deux fois celui du tronc, à la plus grande taille (mm).
    const fn foot_mm(species: Species) -> i64 {
        species.girth_mm().1 * 23 / 10
    }

    /// Le sol a le dernier mot : pente, eau, parois. Puis le port et la taille.
    fn grow(&self, site: &Site, seed: &Seed) -> Option<Plant> {
        let shrub = seed.climb > 0;
        let (x, y) = (i64::from(seed.x), i64::from(seed.y));
        let stand = site.stand(x, y, DRY_MM)?;
        let bits = |from: u32| (seed.fate >> from & 0xFFF) as i64;
        let [mild, steep, last, sheer] = LEAN;
        let keep = if shrub {
            let climb = i64::from(seed.climb);
            let gain = 100 + (climb - 100) * ramp(mild, steep, stand.slope) / ONE;
            ramp(sheer, last, stand.slope) * gain / climb
        } else if stand.slope <= steep {
            ONE - ramp(mild, steep, stand.slope) * 7 / 10
        } else {
            ramp(last, steep, stand.slope) * 3 / 10
        };
        let keep = match (stand.scree, shrub) {
            (true, false) => keep / 3,
            (true, true) => keep * 3 / 4,
            _ => keep,
        };
        let foot = Self::foot_mm(seed.species);
        if bits(50) >= keep || !shrub && site.floods(x, y, foot) {
            return None;
        }
        let young = i64::from(seed.young) + if stand.scree { 2_000 } else { 0 };
        let age = bits(0);
        let port = if !shrub && age < ONE / 15 {
            Port::Dead
        } else if age > ONE - young {
            Port::Young
        } else if seed.edge || stand.scree {
            Port::Edge
        } else {
            Port::Forest
        };
        let size = 3_482 + bits(26) * 1_228 / ONE;
        let size = if shrub {
            size
        } else {
            mul(size, ONE - i64::from(seed.cold) / 2)
        };
        let metres = |mm: i64| mm as f32 / 1_000.0;
        Some(Plant {
            x: metres(x),
            y: metres(stand.height),
            z: metres(y),
            yaw: bits(14) as f32 * (std::f32::consts::TAU / ONE as f32),
            scale: size as f32 / ONE as f32,
            kind: seed.species as u16 * 16 + port as u16 * 4 + (seed.fate >> 12 & 3) as u16,
        })
    }
}
