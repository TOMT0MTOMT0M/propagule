//! Le temps qu'il fait sur la planète (spec 028) : une fonction de la graine, du lieu et de l'heure.
//!
//! Aucun état, aucun flottant. Trois ceintures de vent se partagent la carte ; dans chacune, trois
//! fronts au plus font le tour du monde. La pluie d'un front est une bande : le temps pluvieux d'un
//! lieu vaut donc sa largeur moyenne divisée par l'écart entre deux fronts, et une averse dure sa
//! largeur divisée par sa vitesse. Les règles 4 et 7 tiennent à ces deux divisions, sans correction.
//!
//! Calcul : parts en 65 536es ([`ONE`]) dans des `i64`. Le plus grand produit est le chemin d'un
//! front, 2 200 mm par pas : pour le dernier jour possible (2^32 jours de 18 000 pas, 7,8 × 10^13
//! pas), 1,8 × 10^17, cinquante fois sous la limite d'un `i64`. Les autres produits partent de restes
//! de division : sous 2^52.

use std::sync::{Arc, Mutex, PoisonError, Weak};

use super::grid::{curve, CELL_MM};
use super::map::blend_at;
use super::{cell_at, center_of, Water, WorldMap, DEPTH_MM, WIDTH_MM};
use crate::vitals::DAWN;
use crate::{Rng, Vec2, TICK_HZ};

/// Monte à chaque changement de cette règle. Elle n'entre pas dans la carte : `PLANET_VERSION` ne
/// bouge pas avec elle.
pub const SKY_VERSION: u32 = 1;

const ONE: i64 = 1 << 16;
const SECOND: i64 = TICK_HZ as i64;
/// Une heure du monde : un vingt-quatrième de jour, 25 s de jeu.
pub const HOUR: i64 = DAWN as i64 / 24;
const WIDTH: i64 = WIDTH_MM as i64;
const KM: i64 = 1_000_000;

/// Vitesse des fronts, en mm par pas, vers l'est ou vers l'ouest : 66 et 63 m/s. Les vents d'ouest
/// du nord, les alizés, les vents d'ouest du sud : ce sont les vents dominants de `climate.rs`.
const SPEED: [i64; 3] = [2_200, -2_100, 2_200];
/// Là où les alizés cèdent la place (32,5° nord et sud), et demi-largeur du passage.
const TURNS: [i64; 2] = [10_304_000, 21_952_000];
const TURN_HALF: i64 = 2_600_000;
/// Le passage serpente : écart de part et d'autre, pour 5 puis 12 méandres autour du monde. Leur
/// dessin change en quatre jours.
const MEANDERS: [(i64, i64); 2] = [(5, 2_400_000), (12, 600_000)];
const MEANDER_LIFE: i64 = 4 * DAWN as i64;
/// Au passage de deux vents, chacun a son tour : durée d'un tour complet.
const WATCH: i64 = 900 * SECOND;
/// Part de la garde sous laquelle un front ne donne plus de pluie. Au-dessus de la moitié : les deux
/// vents ne pleuvent jamais ensemble, et un temps sec les sépare.
const ON_WATCH: i64 = ONE * 6 / 10;
/// Garde où la pluie a toute sa force : elle faiblit avant de s'arrêter.
const FULL_WATCH: i64 = ONE * 95 / 100;

/// Écart entre deux fronts : un tiers du tour du monde, pour qu'il n'y ait pas de couture.
const SLOTS: i64 = 3;
const SLOT: i64 = WIDTH / SLOTS;
/// Largeur de la pluie d'un front, d'ouest en est.
const NARROW: i64 = 4 * KM;
const BROAD: i64 = 11 * KM;
/// Bande sèche garantie entre deux fronts. Un front est n'importe où dans le reste de sa place : plus
/// il est étroit, plus il a de jeu, et moins les averses se suivent à intervalles réguliers.
const GAP: i64 = 2 * KM;
/// Les nuages débordent de tant autour de la pluie : ils la précèdent d'une minute et demie.
const SHIELD: i64 = 6 * KM;
/// Un front change en deux jours du monde, et du nord au sud sur 8 km.
const LIFE: i64 = 2 * DAWN as i64;
const REACH: i64 = DEPTH_MM as i64 / 4;
/// Part des rangs où la pluie s'élargit, puis où il n'y a que des nuages.
const SWELL: i64 = ONE * 12 / 100;
const VEIL: i64 = ONE * 60 / 100;
/// Part des rangs où la pluie prend sa force, à partir de rien : au bord d'un pays sec, elle n'est
/// plus qu'une bruine, et son bord ne se voit pas.
const DRIZZLE: i64 = ONE / 2;

/// Part du temps où il pleut (dix-millièmes) selon l'eau du climat (centièmes). 3 270 au plus : au
/// delà, le rang voulu par [`odds`] dépasserait `ONE`.
const RAIN_SHARE: &[(i32, i32)] = &[
    (12, 0),
    (22, 40),
    (30, 150),
    (40, 900),
    (48, 3_000),
    (55, 3_270),
];
/// L'air froid porte peu d'eau : part gardée (dix-millièmes) selon la température (dixièmes de °C).
const COLD_SHARE: &[(i32, i32)] = &[(-150, 4_500), (-50, 7_500), (50, 10_000)];

/// Écart de l'air à la moyenne (millièmes de l'amplitude) et soleil (millièmes), selon l'heure en
/// secondes de jeu : le matin à 0, le crépuscule à 390, la nuit de 450 à 600.
const SWING: &[(i32, i32)] = &[
    (0, -900),
    (90, 100),
    (230, 1_000),
    (390, 350),
    (450, -100),
    (600, -900),
];
const SUN: &[(i32, i32)] = &[(0, 0), (60, 450), (195, 1_000), (330, 450), (420, 0)];
/// Heures du brouillard : il monte la nuit et se lève dans la matinée.
const MIST: &[(i32, i32)] = &[
    (0, 1_000),
    (50, 800),
    (130, 0),
    (450, 0),
    (540, 1_000),
    (600, 1_000),
];

/// Heures relues pour le sol : deux jours. Les plus vieilles comptent de moins en moins.
const MEMORY: i64 = 48;
const FADING: i64 = 12;
/// Neige la plus épaisse, en micromètres.
const DEEPEST: i64 = 450_000;

/// Maille de la carte du climat des fronts : 16 cases. Un front ne sent pas une case.
const MESH: i64 = 16 * CELL_MM as i64;
/// D'un nœud à l'autre, la part de pluie ne change pas de plus de `SPREAD`. Plus haut, le ciel saute au
/// bord des pays secs ; plus bas, les pays humides n'ont plus leur part (règle 4).
const SPREAD: i64 = ONE * 11 / 100;
/// Part de pluie d'un désert : c'est lui qui assèche ses voisins, et non l'inverse.
const PARCHED: i64 = ONE / 100;
const MESH_COLUMNS: usize = (WIDTH / MESH) as usize;
const MESH_ROWS: usize = (DEPTH_MM as i64 / MESH) as usize + 1;

/// Trêve de la naissance (règle 6) : ni pluie ni orage si longtemps, à cette distance.
const TRUCE: i64 = 180 * SECOND;
const TRUCE_REACH: (i64, i64) = (6 * KM, 10 * KM);

const _: () = assert!(WIDTH % SLOTS == 0 && WIDTH % MESH == 0 && DEPTH_MM as i64 % MESH == 0);
const _: () = assert!(TURN_HALF + MEANDERS[0].1 + MEANDERS[1].1 < TURNS[1] - DEPTH_MM as i64 / 2);
const _: () = assert!(BROAD + GAP < SLOT && SHIELD < SLOT / 2);

/// L'heure du monde : les pas écoulés depuis le premier matin, tous jours compris. Un type à part :
/// l'horloge du jour est aussi un entier en pas, et l'une ne doit pas passer pour l'autre.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub struct Moment(i64);

impl Moment {
    /// Du jour de partie, à partir de 1, et de l'heure de ce jour (`Wild::day`, `Wild::clock`).
    pub fn of(day: u32, clock: u32) -> Moment {
        debug_assert!(day > 0 && clock < DAWN, "day {day}, clock {clock}");
        Moment((i64::from(day) - 1) * i64::from(DAWN) + i64::from(clock))
    }

    /// `steps` pas plus tard ; plus tôt, si c'est négatif.
    pub fn after(self, steps: i64) -> Moment {
        Moment(self.0 + steps)
    }
}

/// Où et quand une lignée est née. Une par joueur : la règle prend la liste.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Birth {
    pub at: Vec2,
    pub moment: Moment,
}

/// Le temps d'un lieu. Sans autre mention, en millièmes.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Weather {
    pub cover: i32,
    /// Pluie et neige : les deux ensemble entre 0,5 et 1,5 °C, moitié-moitié à 1 °C.
    pub rain: i32,
    pub snowfall: i32,
    pub fog: i32,
    pub storm: i32,
    /// Vers où souffle le vent, en mm/s : x vers l'est, y vers le sud.
    pub wind: Vec2,
    /// Dixièmes de degré Celsius.
    pub temperature: i32,
}

/// Ce que les chutes ont laissé au sol. En millièmes, sauf la neige.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Soil {
    pub wet: i32,
    pub puddle: i32,
    pub snow_mm: i32,
    /// Gel des flaques et de l'eau.
    pub ice: i32,
}

/// Le ciel d'une planète. Ne garde que le climat de la carte, vu de loin : le même pour toute
/// l'éternité.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Sky {
    /// Graine de sa carte : la lire avec une autre donnerait un temps faux, sans erreur.
    map: u64,
    seed: u64,
    /// Par nœud, en 65 536es : part du temps pluvieux, eau du climat, part d'eau libre autour.
    mesh: Vec<[i64; 3]>,
}

/// Ce qui ne dépend pas de l'heure.
struct Place<'a> {
    x: i64,
    y: i64,
    /// Millièmes de degré, sans l'heure ni le ciel.
    warmth: i64,
    /// Demi-écart entre le jour et la nuit.
    swing: i64,
    /// Eau du climat, de 0 à `ONE`.
    water: i64,
    /// Eau libre proche : de quoi faire du brouillard.
    shore: i64,
    /// Vent d'ouest de cet hémisphère ; l'autre est l'alizé.
    outer: usize,
    /// Part du temps pluvieux.
    rain: i64,
    births: &'a [Birth],
}

/// Le partage des vents en un lieu, à une heure.
struct Winds {
    /// Part du temps donnée au vent d'ouest ; le reste est aux alizés.
    share: i64,
    /// Sa garde en ce moment : `ONE` quand il est seul, 0 quand c'est l'alizé.
    west: i64,
}

/// Ce qu'un front fait en un point.
#[derive(Clone, Copy, Default)]
struct Front {
    /// Nuages.
    shield: i64,
    /// Ce qui tombe, et la part qui tonnerait s'il faisait chaud.
    fall: i64,
    thunder: i64,
    /// Ce qui est tombé, en heures de pleine averse : pour le sol.
    poured: i64,
    gale: i64,
}

impl Front {
    fn over(self, other: Front) -> Front {
        Front {
            shield: self.shield.max(other.shield),
            fall: self.fall.max(other.fall),
            thunder: self.thunder.max(other.thunder),
            poured: self.poured.max(other.poured),
            gale: self.gale.max(other.gale),
        }
    }
}

impl Sky {
    pub fn new(map: &WorldMap) -> Sky {
        let mut mesh: Vec<[i64; 3]> = (0..MESH_ROWS * MESH_COLUMNS)
            .map(|node| {
                let middle = (node % MESH_COLUMNS, node / MESH_COLUMNS);
                survey(map, middle.0 as i64 * MESH, middle.1 as i64 * MESH)
            })
            .collect();
        even_out(&mut mesh, SPREAD);
        Sky {
            map: map.seed(),
            seed: Rng::new(map.seed() ^ 0x5745_4154_4845_5200 ^ u64::from(SKY_VERSION)).next_u64(),
            mesh,
        }
    }

    /// Le ciel de cette carte, commun à tous ceux qui le tiennent : calculé une fois. À garder par
    /// l'appelant ; rendu à la mémoire quand plus personne ne le tient.
    pub fn shared(map: &WorldMap) -> Arc<Sky> {
        static OPEN: Mutex<Vec<Weak<Sky>>> = Mutex::new(Vec::new());
        let mut open = OPEN.lock().unwrap_or_else(PoisonError::into_inner);
        open.retain(|sky| sky.strong_count() > 0);
        let mut known = open.iter().filter_map(Weak::upgrade);
        if let Some(sky) = known.find(|sky| sky.map == map.seed()) {
            return sky;
        }
        let sky = Arc::new(Sky::new(map));
        open.push(Arc::downgrade(&sky));
        sky
    }

    /// Le temps en un lieu, à une heure. `map` : la planète de [`Sky::new`]. `births` : une par
    /// joueur, vide pour un monde sans joueur.
    pub fn weather(&self, map: &WorldMap, at: Vec2, moment: Moment, births: &[Birth]) -> Weather {
        let moment = moment.0;
        let place = self.place(map, at, births);
        let winds = self.winds(&place, moment);
        let front = self.front(&place, moment, [moment; 2]);
        let [haze, breeze, veer, mist] = self.breath(&place, winds.west, moment);
        let warm = air(&place, &front, moment);

        // Beau temps : de petits nuages, plus nombreux où l'air est humide.
        let usual = ONE / 20 + place.water * 45 / 100;
        let fair = (usual + mul(haze - ONE / 2, ONE / 3 + place.water)).clamp(0, ONE * 7 / 10);
        let cover = ONE - mul(ONE - fair, ONE - mul(front.shield, ONE * 95 / 100));

        let calm = 1_000 + 4_500 * breeze / ONE;
        let force = calm + 12_500 * front.gale / ONE;
        let snow = flakes(warm);
        let heat = mul(
            ramp(warm, 17_000, 23_000),
            ramp(place.water, ONE * 28 / 100, ONE / 2),
        );

        let night = i64::from(of_day(MIST, moment)) * ONE / 1_000;
        let still = mul(ONE - ramp(calm, 2_200, 4_000), ONE - front.shield);
        let patch = ramp(mist, ONE * 38 / 100, ONE * 62 / 100);
        let damp = mul(place.shore, ramp(place.water, ONE / 5, ONE * 45 / 100));
        let fog = mul(mul(night, still), mul(patch, damp));

        Weather {
            cover: thousandths(cover),
            rain: thousandths(mul(front.fall, ONE - snow)),
            snowfall: thousandths(mul(front.fall, snow)),
            fog: thousandths(fog),
            storm: thousandths(mul(front.thunder, heat)),
            wind: self.heading(&place, winds.west, veer, force),
            temperature: warm.div_euclid(100) as i32,
        }
    }

    /// Ce qui reste au sol : les [`MEMORY`] dernières heures, rejouées de la plus vieille à celle-ci.
    ///
    /// Les heures sont celles de l'horloge, pas des reculs depuis l'instant lu : le passé rejoué est
    /// le même d'une lecture à l'autre, seule l'heure en cours avance, et le sol ne palpite pas.
    ///
    /// Six fois le prix de [`Sky::weather`] : une lecture par lieu ou par troupeau, une ou deux fois
    /// par seconde, jamais par bête et par pas.
    pub fn soil(&self, map: &WorldMap, at: Vec2, moment: Moment, births: &[Birth]) -> Soil {
        let moment = moment.0;
        let place = self.place(map, at, births);
        let (mut wet, mut puddle, mut ice, mut snow) = (0i64, 0i64, 0i64, 0i64);
        for age in (0..=MEMORY).rev() {
            let start = (moment.div_euclid(HOUR) - age) * HOUR;
            let then = (start + HOUR).min(moment);
            let span = then - start;
            // Le front et l'air du milieu de l'heure, même quand elle n'est pas finie : relue plus
            // tard, elle donne la même pluie, et une flaque ne monte pas une fois l'averse passée.
            let middle = start + HOUR / 2;
            let front = self.front(&place, middle, [start, then]);
            let warm = air(&place, &front, middle);
            // Les heures qui sortent de la mémoire s'effacent, elles ne tombent pas d'un coup.
            let kept = ramp(moment - then, (MEMORY - FADING) * HOUR, MEMORY * HOUR);
            let fall = mul(front.poured, ONE - kept);
            let flakes = mul(fall, flakes(warm));
            let rain = fall - flakes;
            let sun = i64::from(of_day(SUN, middle)) * ONE / 1_000;
            let sun = mul(sun, ONE - front.shield * 8 / 10);
            // Les taux de la rive (`weather/director.gd`), pour une heure, puis pour `span`.
            let hourly = |rate: i64| rate * span / HOUR;
            let thaw = hourly(warm.max(0) * 72 / 10 * (ONE + 2 * sun + 3 * rain) / ONE);
            snow += flakes * 90_000 / ONE;
            let melted = thaw.min(snow);
            snow = (snow - melted).min(DEEPEST);
            let heat = (warm * ONE / 20_000).clamp(ONE / 10, 2 * ONE);
            let drying = hourly(mul(mul(ONE * 4 / 10 + 2 * sun, heat), ONE - rain));
            wet += rain * 72 / 10 + melted * 2 - drying * 24 / 100;
            wet = wet.clamp(0, ONE);
            puddle += rain * 12 / 10 + melted / 5 - drying * 72 / 1_000;
            puddle = puddle.clamp(0, ONE);
            let freezing = ONE - ramp(warm, -1_500, 500);
            ice = (ice + hourly((2 * freezing - ONE) * 2 / 3)).clamp(0, ONE);
        }
        Soil {
            wet: thousandths(wet),
            puddle: thousandths(puddle),
            snow_mm: (snow / 1_000) as i32,
            ice: thousandths(ice),
        }
    }

    fn place<'a>(&self, map: &WorldMap, at: Vec2, births: &'a [Birth]) -> Place<'a> {
        debug_assert_eq!(map.seed(), self.map, "the sky of another planet");
        let x = i64::from(at.x).rem_euclid(WIDTH);
        let y = i64::from(at.y).clamp(0, DEPTH_MM.into());
        // Ramené sur la carte avant tout calcul : un lieu hors du monde ne déborde pas.
        let (left, top) = (x as i32, y as i32);
        let at = Vec2 { x: left, y: top };
        let [rain, water, open] = self.far_climate(x, y);
        let index = |cell: usize| map.climate_at(center_of(cell)).temperature * 800;
        // Le climat va par degrés entiers, case par case : sa moyenne sur 200 m n'a plus de marches, et
        // la limite de la neige non plus.
        let near = [(-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)].map(|(i, j)| {
            let there = Vec2 {
                x: (left + i * 80_000).rem_euclid(WIDTH_MM),
                y: (top + j * 80_000).clamp(0, DEPTH_MM),
            };
            i64::from(blend_at(there, &index))
        });
        let warmth = near.iter().sum::<i64>() / 5 - 20_000;
        let rivers = &map.fields().river_distance;
        let river = i64::from(blend_at(at, &|cell| rivers[cell].min(4_000)));

        let south = y > i64::from(DEPTH_MM) / 2;
        Place {
            x,
            y,
            warmth,
            swing: 8_000 - 5_000 * water / ONE,
            water,
            shore: (ONE - ramp(river, 200, 2_400)).max(ramp(open, ONE / 10, ONE / 2)),
            outer: if south { 2 } else { 0 },
            rain,
            births,
        }
    }

    /// Climat vu par un front : une surface lisse sur les seize nœuds voisins (B-spline cubique), sans
    /// angle ni dépassement.
    fn far_climate(&self, x: i64, y: i64) -> [i64; 3] {
        let (left, top) = ((x / MESH) as usize, y / MESH);
        let across = bell(x % MESH * ONE / MESH);
        let along = bell(y % MESH * ONE / MESH);
        let mut sum = [0i64; 3];
        for (j, weight_y) in along.into_iter().enumerate() {
            let row = (top + j as i64 - 1).clamp(0, MESH_ROWS as i64 - 1) as usize;
            for (i, weight_x) in across.into_iter().enumerate() {
                let column = (left + i + MESH_COLUMNS - 1) % MESH_COLUMNS;
                let node = self.mesh[row * MESH_COLUMNS + column];
                for (total, value) in sum.iter_mut().zip(node) {
                    *total += value * mul(weight_x, weight_y);
                }
            }
        }
        sum.map(|total| total >> 16)
    }

    /// Le vent qui a la main. Hors du passage entre les deux, toujours le même.
    ///
    /// La garde passe sans saut d'un vent à l'autre, aussi vite que le passage serpente : entre leurs
    /// deux pluies vient donc toujours le temps sec de la mi-garde ([`ON_WATCH`]), et la règle 7 tient.
    fn winds(&self, place: &Place, moment: i64) -> Winds {
        let south = place.outer == 2;
        let mut turn = TURNS[usize::from(south)];
        let reach = TURN_HALF + MEANDERS[0].1 + MEANDERS[1].1;
        if (place.y - turn).abs() < reach {
            for (scale, (across, swing)) in MEANDERS.into_iter().enumerate() {
                let cell = WIDTH / across;
                let left = place.x / cell;
                let t = smooth(place.x % cell * ONE / cell);
                let age = moment.div_euclid(MEANDER_LIFE);
                let tz = smooth(moment.rem_euclid(MEANDER_LIFE) * ONE / MEANDER_LIFE);
                let bend = |node: i64| {
                    let key = [20 + scale as i64, node % across, i64::from(south)];
                    let (old, new) = (self.draw(key, age), self.draw(key, age + 1));
                    level(old[0], new[0], tz)
                };
                // Un tirage à parts égales : le passage est aussi souvent au loin qu'au milieu.
                turn += mul(swing, 2 * level(bend(left), bend(left + 1), t) - ONE);
            }
        }
        let past = ramp(place.y, turn - TURN_HALF, turn + TURN_HALF);
        let share = if south { past } else { ONE - past };
        let round = moment.rem_euclid(WATCH) * ONE / WATCH + place.x * ONE / WIDTH;
        let round = round % ONE;
        let wave = 2 * round.min(ONE - round);
        Winds {
            share,
            west: (2 * share - wave).clamp(0, ONE),
        }
    }

    /// `hour` : début et fin du temps dont on veut la pluie tombée (`Front::poured`).
    fn front(&self, place: &Place, moment: i64, hour: [i64; 2]) -> Front {
        let Winds { share, west } = self.winds(place, moment);
        let odds = odds(place.rain, share);
        let mut sum = Front::default();
        for (belt, watch) in [(place.outer, west), (1, ONE - west)] {
            if watch == 0 {
                continue;
            }
            let front = self.belt_front(place, belt, odds, moment, hour);
            // Les deux ciels se rejoignent à mi-garde ; les deux pluies, jamais.
            let clouds = ramp(watch, 0, ONE / 2);
            let rains = ramp(watch, ON_WATCH, FULL_WATCH);
            sum = sum.over(Front {
                shield: mul(front.shield, clouds),
                fall: mul(front.fall, rains),
                thunder: mul(front.thunder, rains),
                poured: mul(front.poured, rains),
                gale: mul(front.gale, clouds),
            });
        }
        let open = ONE - truce(place, moment);
        for part in [&mut sum.fall, &mut sum.thunder, &mut sum.poured] {
            *part = mul(*part, open);
        }
        sum
    }

    /// Le front de cette place, et le bord du voisin quand il déborde jusqu'ici.
    fn belt_front(
        &self,
        place: &Place,
        belt: usize,
        odds: i64,
        moment: i64,
        hour: [i64; 2],
    ) -> Front {
        let drift = (place.x - SPEED[belt] * moment).rem_euclid(WIDTH);
        let (slot, inside) = (drift / SLOT, drift % SLOT);
        let bank = |slot: i64, inside: i64| {
            let key = [belt as i64, slot.rem_euclid(SLOTS)];
            self.bank(place.y, key, inside, odds, moment, hour)
        };
        let front = bank(slot, inside);
        let spill = SHIELD - GAP / 2;
        if inside < spill {
            front.over(bank(slot - 1, inside + SLOT))
        } else if inside > SLOT - spill {
            front.over(bank(slot + 1, inside - SLOT))
        } else {
            front
        }
    }

    /// Un front, à `inside` mm du bord ouest de sa place. Son rang est tiré à parts égales entre 0
    /// et `ONE` en tout lieu et à toute heure ([`level`]) : c'est ce qui rend la part de pluie juste.
    ///
    /// `odds` : rang au-dessous duquel il pleut ici. `hour` : voir [`Sky::front`].
    fn bank(
        &self,
        y: i64,
        key: [i64; 2],
        inside: i64,
        odds: i64,
        moment: i64,
        hour: [i64; 2],
    ) -> Front {
        let speed = SPEED[key[0] as usize];
        let [rank, vigor, broad, middle] = self.shape(y, key, moment);
        if rank >= odds + VEIL {
            return Front::default();
        }

        let half = mul(broad, ramp(odds - rank, 0, SWELL)) / 2;
        // Les nuages s'étalent bien plus doucement que la pluie : sinon le ciel sauterait à son bord.
        let veil = ramp(odds + VEIL - rank, 0, VEIL);
        let away = (inside - middle).abs();
        let shield = mul(veil, ramp(mul(broad, veil) / 2 + SHIELD - away, 0, SHIELD));
        // Une heure de chemin entre la première goutte et le plein de l'averse.
        let rise = speed.abs() * HOUR;
        let depth = ramp(half - away, 0, rise);
        let force = ONE * 35 / 100 + vigor * 65 / 100;
        let heart = ramp(odds - rank, 0, DRIZZLE);
        let force = mul(force, heart);
        let fall = mul(depth, force);
        let fury = ramp(vigor, ONE / 4, ONE);
        // D'où à où ce point a traversé la pluie pendant l'heure, le front ayant bougé dans sa place.
        let [start, end] = hour;
        let poured = if start < end && half > 0 && away < half + rise {
            let off = |then: i64| inside - speed * (then - moment) - self.shape(y, key, then)[3];
            poured(half, [off(start), off(end)], end - start, rise)
        } else {
            0
        };
        Front {
            shield,
            // Une première goutte reste une goutte, si fine soit-elle.
            fall: if away < half {
                fall.max(ONE / 1_000 + 1)
            } else {
                0
            },
            poured: mul(poured, force),
            thunder: mul(mul(depth, heart), ramp(vigor, ONE / 2, ONE * 3 / 4)),
            gale: mul(shield, ONE / 10 + mul(fury, fury) * 9 / 10),
        }
    }

    /// La forme d'un front : rang, vigueur, largeur de sa pluie et place de son milieu, en mm du bord
    /// ouest de sa place. La pluie ne sort jamais de sa place, moins [`GAP`] : c'est la règle 7.
    fn shape(&self, y: i64, [belt, slot]: [i64; 2], moment: i64) -> [i64; 4] {
        let row = y / REACH;
        let ty = smooth(y % REACH * ONE / REACH);
        let node = |row: i64| {
            let shift = (slot * 4 + row * 7 + belt * 2) % 12 * LIFE / 12;
            let (age, rest) = (
                (moment + shift).div_euclid(LIFE),
                (moment + shift).rem_euclid(LIFE),
            );
            let t = smooth(rest * ONE / LIFE);
            let key = [belt, slot, row];
            let (old, new) = (self.draw(key, age), self.draw(key, age + 1));
            std::array::from_fn::<i64, 4, _>(|k| level(old[k], new[k], t))
        };
        let (north, south) = (node(row), node(row + 1));
        let broad = NARROW + mul(BROAD - NARROW, mix(north[2], south[2], ty));
        let play = SLOT - GAP - broad;
        [
            level(north[0], south[0], ty),
            level(north[1], south[1], ty),
            broad,
            SLOT / 2 + mul(play, level(north[3], south[3], ty) - ONE / 2),
        ]
    }

    /// Le souffle du beau temps : nuages, force et sens du vent, nappes de brume. Trois mailles, de
    /// 10,8 à 2,7 km, qui dérivent deux fois moins vite que les fronts.
    fn breath(&self, place: &Place, west: i64, moment: i64) -> [i64; 4] {
        let mut sum = [0i64; 4];
        for (belt, watch) in [(place.outer, west), (1, ONE - west)] {
            if watch == 0 {
                continue;
            }
            let drift = (place.x - SPEED[belt] / 2 * moment).rem_euclid(WIDTH);
            for (scale, (across, weight)) in [(6, 50), (12, 30), (24, 20)].into_iter().enumerate() {
                let cell = WIDTH / across;
                let (left, top) = (drift / cell, place.y / cell);
                let tx = smooth(drift % cell * ONE / cell);
                let ty = smooth(place.y % cell * ONE / cell);
                let day = i64::from(DAWN);
                let (age, tz) = (
                    moment.div_euclid(day),
                    smooth(moment.rem_euclid(day) * ONE / day),
                );
                let corner = |i: i64, j: i64| {
                    let key = [
                        10 + belt as i64 * 3 + scale as i64,
                        (left + i) % across,
                        top + j,
                    ];
                    let (old, new) = (self.draw(key, age), self.draw(key, age + 1));
                    std::array::from_fn::<i64, 4, _>(|k| mix(old[k], new[k], tz))
                };
                let (a, b, c, d) = (corner(0, 0), corner(1, 0), corner(0, 1), corner(1, 1));
                for k in 0..4 {
                    let value = mix(mix(a[k], b[k], tx), mix(c[k], d[k], tx), ty);
                    sum[k] += mul(value, watch) * weight / 100;
                }
            }
        }
        sum
    }

    /// Le vent d'ouest file vers son pôle, l'alizé vers l'équateur ; chacun tourne un peu.
    fn heading(&self, place: &Place, west: i64, veer: i64, force: i64) -> Vec2 {
        let equator = i64::from(DEPTH_MM) / 2;
        let poleward = if place.outer == 0 { -300 } else { 300 };
        let inward = 300 * (equator - place.y).clamp(-2 * KM, 2 * KM) / (2 * KM);
        let toward = |far: i64, near: i64| mix(near, far, west) * force / 1_000;
        let straight = Vec2 {
            x: toward(954, -954) as i32,
            y: toward(poleward, inward) as i32,
        };
        // Un huitième de tour au plus de chaque côté.
        straight.rotated((((veer - ONE / 2) / 4) & 0xFFFF) as u16)
    }

    /// Quatre tirages de 0 à `ONE`, propres à une maille et à un âge.
    fn draw(&self, [kind, across, along]: [i64; 3], age: i64) -> [i64; 4] {
        // Champs disjoints : `kind` sous 32, `across` sous 32, `along` sous 64.
        let key = (kind << 11 | across << 6 | along) as u64;
        let mixed = Rng::new(self.seed ^ key.wrapping_mul(0x9E37_79B9_7F4A_7C15)).next_u64();
        let bits = Rng::new(mixed ^ age as u64).next_u64();
        std::array::from_fn(|k| (bits >> (16 * k) & 0xFFFF) as i64)
    }
}

/// Un nœud de [`Sky::mesh`]. Un climat de terre ne compte que les terres : la mer qui borde un désert
/// ne l'arrose pas.
fn survey(map: &WorldMap, x: i64, y: i64) -> [i64; 3] {
    let (mut land, mut sea, mut open, mut whole) = ([0i64; 3], [0i64; 3], 0i64, 0i64);
    for j in -3..=3i64 {
        for i in -3..=3i64 {
            let weight = (4 - i.abs()) * (4 - j.abs());
            let at = Vec2 {
                x: (x + i * MESH / 4).rem_euclid(WIDTH) as i32,
                y: (y + j * MESH / 4).clamp(0, i64::from(DEPTH_MM) - 1) as i32,
            };
            let climate = map.climate_at(at);
            let kind = map.waters()[cell_at(at)];
            let side = if kind == Water::Sea {
                &mut sea
            } else {
                &mut land
            };
            side[0] += i64::from(climate.water) * weight;
            side[1] += i64::from(climate.temperature) * weight;
            side[2] += weight;
            open += if kind == Water::Land { 0 } else { weight };
            whole += weight;
        }
    }
    let [water, warmth, count] = if land[2] > 0 { land } else { sea };
    // En centièmes d'eau, et en dixièmes de degré.
    let share = i64::from(curve(RAIN_SHARE, (water / count) as i32));
    let mild = (warmth * 8 / count - 200) as i32;
    let cold = i64::from(curve(COLD_SHARE, mild));
    [
        share * cold * ONE / 100_000_000,
        water * ONE / (count * 100),
        open * ONE / whole,
    ]
}

/// Borne à `spread` l'écart de pluie entre deux nœuds voisins. Entre pays arrosés, le plus humide
/// arrose l'autre ; autour d'un désert, c'est le désert qui l'emporte. La plus petite de deux surfaces
/// douces est douce aussi.
fn even_out(mesh: &mut [[i64; 3]], spread: i64) {
    let mut wet: Vec<i64> = mesh.iter().map(|node| node[0]).collect();
    let mut dry: Vec<i64> = (wet.iter())
        .map(|&rain| if rain <= PARCHED { rain } else { ONE })
        .collect();
    relax(&mut wet, |here, next, step| {
        here.max(next - spread * step / 10)
    });
    relax(&mut dry, |here, next, step| {
        here.min(next + spread * step / 10)
    });
    for (node, (wet, dry)) in mesh.iter_mut().zip(wet.into_iter().zip(dry)) {
        node[0] = wet.min(dry);
    }
}

/// Passe chaque nœud contre ses huit voisins, à 10 ou 14 dixièmes de maille, jusqu'à ce que rien ne
/// bouge. Une passe porte d'un nœud : il n'en faut jamais plus que de colonnes.
fn relax(values: &mut [i64], pull: impl Fn(i64, i64, i64) -> i64) {
    for _ in 0..MESH_COLUMNS {
        let before = values.to_vec();
        for (node, value) in values.iter_mut().enumerate() {
            let (column, row) = (node % MESH_COLUMNS, node / MESH_COLUMNS);
            for (i, j, step) in [(1, 0, 10), (0, 1, 10), (1, 1, 14)] {
                for (i, j) in [(i, j), (-i, j), (i, -j), (-i, -j)] {
                    let row = row as i64 + j;
                    if !(0..MESH_ROWS as i64).contains(&row) {
                        continue;
                    }
                    let column = (column as i64 + i).rem_euclid(MESH_COLUMNS as i64);
                    let next = before[row as usize * MESH_COLUMNS + column as usize];
                    *value = pull(*value, next, step);
                }
            }
        }
        if before == values {
            return;
        }
    }
}

/// La trêve la plus forte des naissances (règle 6), de 0 à `ONE`.
fn truce(place: &Place, moment: i64) -> i64 {
    let of = |birth: &Birth| {
        let since = moment - birth.moment.0;
        let lasts = mul(
            ramp(since, -HOUR, 0),
            ONE - ramp(since, TRUCE, TRUCE + HOUR),
        );
        if lasts == 0 {
            return 0;
        }
        let across = (place.x - i64::from(birth.at.x)).rem_euclid(WIDTH);
        let across = across.min(WIDTH - across);
        let along = place.y - i64::from(birth.at.y);
        let away = (across * across + along * along).isqrt();
        mul(lasts, ONE - ramp(away, TRUCE_REACH.0, TRUCE_REACH.1))
    };
    place.births.iter().map(of).max().unwrap_or(0)
}

/// Rang sous lequel un front pleut, pour une part de temps voulue.
///
/// Largeur moyenne de pluie = largeur moyenne d'un front × part `m` ; `m` = rang − `SWELL` / 2, ou
/// rang² / (2 `SWELL`) quand le rang est sous `SWELL`. Au passage de deux vents, la pluie n'a que
/// `open` du temps : elle est rendue plus fréquente d'autant.
fn odds(rain: i64, share: i64) -> i64 {
    let open =
        (2 * share - ON_WATCH).clamp(0, ONE) + (2 * ONE - ON_WATCH - 2 * share).clamp(0, ONE);
    let mean = (NARROW + BROAD) / 2;
    let part = rain * (SLOT / 1_000) / (mean / 1_000) * ONE / open;
    if part >= SWELL / 2 {
        (part + SWELL / 2).min(ONE)
    } else {
        (2 * SWELL * part).isqrt()
    }
}

/// Air du moment, en millièmes de degré : au dixième, la neige au sol avancerait par marches.
fn air(place: &Place, front: &Front, moment: i64) -> i64 {
    let hour = i64::from(of_day(SWING, moment));
    place.warmth + place.swing * hour / 1_000 - 3_000 * front.shield / ONE
}

/// Heures de pleine averse reçues en `span` pas par un point qui va de `off[0]` à `off[1]` mm du milieu
/// d'une pluie de demi-largeur `half`, qui monte sur `rise` mm.
fn poured(half: i64, off: [i64; 2], span: i64, rise: i64) -> i64 {
    let flat = (half - rise).max(0);
    // Pluie du milieu jusqu'à `far`, en mm de pleine averse : 5,5 × 10^6 au plus, carrés sous 2^46.
    let sum = |far: i64| {
        let end = far.abs().min(half);
        let slope = (half - flat).pow(2) - (half - end.max(flat)).pow(2);
        (end.min(flat) + slope / (2 * rise)) * far.signum()
    };
    // Un front n'arrête jamais le point : sa place va plus vite qu'il ne bouge dedans.
    let path = (off[1] - off[0]).abs().max(1);
    (sum(off[1]) - sum(off[0])).abs() * ONE / path * span / HOUR
}

/// Part de neige dans ce qui tombe : le seuil de 1 °C, étalé sur un degré.
fn flakes(warm: i64) -> i64 {
    ONE - ramp(warm, 500, 1_500)
}

/// Courbe de l'heure, lue au pas près et non à la seconde.
fn of_day(points: &[(i32, i32)], moment: i64) -> i32 {
    let clock = moment.rem_euclid(DAWN.into());
    let (second, rest) = ((clock / SECOND) as i32, (clock % SECOND) as i32);
    let (now, next) = (curve(points, second), curve(points, second + 1));
    now + (next - now) * rest / SECOND as i32
}

/// Mélange de deux tirages à parts égales, ramené à un tirage à parts égales : la répartition exacte
/// de (1 − t) U + t V. Sans elle, il pleuvrait moins entre deux nœuds que dessus.
fn level(a: i64, b: i64, t: i64) -> i64 {
    let z = mix(a, b, t);
    let low = t.min(ONE - t);
    let high = ONE - low;
    if z < low {
        z * z * ONE / (2 * low * high)
    } else if z < high || low == 0 {
        (z - low / 2) * ONE / high
    } else {
        ONE - (ONE - z) * (ONE - z) * ONE / (2 * low * high)
    }
}

/// 0 sous `low`, `ONE` au-dessus de `high`.
fn ramp(value: i64, low: i64, high: i64) -> i64 {
    (value - low).clamp(0, high - low) * ONE / (high - low)
}

fn mul(a: i64, b: i64) -> i64 {
    (a * b) >> 16
}

fn mix(a: i64, b: i64, t: i64) -> i64 {
    a + (((b - a) * t) >> 16)
}

/// Poids des quatre nœuds voisins, le point étant à `t` entre les deux du milieu. Leur somme est
/// exacte.
fn bell(t: i64) -> [i64; 4] {
    let cube = |t: i64| mul(mul(t, t), t);
    let hill = |t: i64| (3 * cube(t) - 6 * mul(t, t) + 4 * ONE) / 6;
    let (first, second, last) = (cube(ONE - t) / 6, hill(t), cube(t) / 6);
    [first, second, ONE - first - second - last, last]
}

fn smooth(t: i64) -> i64 {
    (((t * t) >> 16) * (3 * ONE - 2 * t)) >> 16
}

fn thousandths(part: i64) -> i32 {
    ((part * 1_000 + ONE - 1) >> 16) as i32
}

#[cfg(test)]
mod tests;
