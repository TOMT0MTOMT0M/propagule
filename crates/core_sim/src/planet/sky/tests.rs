//! La météo du monde ouvert : règles 1 à 7 de la spec 028.
//!
//! Le passage ordinaire lit un petit échantillon de la graine 1, dont la carte sert déjà aux tests du
//! sol : il ne coûte presque rien. Les échantillons complets (`whole_…`), le tableau par biome sur dix
//! graines et le coût d'un appel :
//! `cargo test --release -p core_sim --lib planet::sky -- --ignored --nocapture`.

use super::*;
use crate::planet::grid::CELLS;
use crate::planet::height::tests::{world as planet, SEEDS};
use crate::planet::{Biome, PLANET_VERSION};
use std::sync::OnceLock;

const MONTH: i64 = 30 * DAWN as i64;

fn world(seed: u64) -> (&'static WorldMap, &'static Sky) {
    static SKIES: [OnceLock<Arc<Sky>>; 3] = [const { OnceLock::new() }; 3];
    let map = planet(seed).map();
    (
        map,
        SKIES[seed as usize - 1].get_or_init(|| Sky::shared(map)),
    )
}

/// La même chose sur dix planètes, une par fil.
fn on_ten<T: Send>(of: impl Fn(&WorldMap, &Sky) -> T + Sync) -> Vec<T> {
    std::thread::scope(|scope| {
        let hands: Vec<_> = (1..=10)
            .map(|seed| {
                let of = &of;
                scope.spawn(move || {
                    let map = WorldMap::generate(seed);
                    of(&map, &Sky::new(&map))
                })
            })
            .collect();
        hands.into_iter().map(|h| h.join().unwrap()).collect()
    })
}

fn anywhere(rng: &mut Rng) -> Vec2 {
    Vec2 {
        x: rng.range(0, WIDTH_MM - 1),
        y: rng.range(0, DEPTH_MM - 1),
    }
}

/// Une heure quelconque du premier mois.
fn some_time(rng: &mut Rng) -> Moment {
    Moment(rng.below(MONTH as u32).into())
}

/// À `away` mm de `at`, dans une direction quelconque.
fn beside(rng: &mut Rng, at: Vec2, away: i32) -> Vec2 {
    let turn = rng.below(1 << 16) as u16;
    let step = Vec2 { x: away, y: 0 }.rotated(turn);
    Vec2 {
        x: at.x + step.x,
        y: (at.y + step.y).clamp(0, DEPTH_MM - 1),
    }
}

/// Un nombre d'une suite FNV-1a.
fn add(hash: &mut u64, value: i32) {
    *hash = (*hash ^ u64::from(value as u32)).wrapping_mul(0x0000_0100_0000_01B3);
}

/// Empreintes : ce que donnent 100 lectures de la graine 1, puis 3 000 des graines 1 à 3. Les mêmes en
/// debug, où la grande n'en lit qu'une (passée une fois, le 27/12/2026). Si la carte change, elles
/// changent ; à carte égale, il faut monter `SKY_VERSION`.
const VERSIONS: (u32, u32) = (8, 1);
const PRINT: u64 = 0x1855_E1EC_42A9_A6FC;
const WHOLE_PRINTS: [u64; 3] = [
    0x640C_E6CF_26DF_3ADC,
    0x5B7A_855C_263C_B33D,
    0xE24E_1FD7_7180_95C9,
];

#[test]
fn sky_fingerprint_is_frozen() {
    let found = (PLANET_VERSION, SKY_VERSION, print_of(1, 100));
    assert_eq!(found, (VERSIONS.0, VERSIONS.1, PRINT), "{:#018x}", found.2);
}

#[test]
#[ignore = "whole sample: run in release"]
fn whole_sky_fingerprint_is_frozen() {
    let found: Vec<u64> = (1..=SEEDS).map(|seed| print_of(seed, 3_000)).collect();
    println!("{found:#018x?}");
    assert_eq!((PLANET_VERSION, SKY_VERSION), VERSIONS);
    assert_eq!(found, WHOLE_PRINTS[..SEEDS as usize]);
}

/// Une lecture sur trois près d'une naissance (0 à 10 km, d'une heure avant à quatre heures après),
/// une sur dix au dernier jour possible.
fn print_of(seed: u64, reads: i32) -> u64 {
    let (map, sky) = world(seed);
    let mut rng = Rng::new(28);
    let mut hash = 0xCBF2_9CE4_8422_2325u64;
    for k in 0..reads {
        let at = anywhere(&mut rng);
        let day = if k % 10 == 9 {
            u32::MAX
        } else {
            1 + rng.below(400)
        };
        let now = Moment::of(day, rng.below(DAWN));
        let births: Vec<Birth> = (0..if k % 3 == 0 { 1 + k % 2 } else { 0 })
            .map(|_| {
                let away = rng.range(0, 10_000_000);
                let since = i64::from(rng.range(-(HOUR as i32), 4 * HOUR as i32));
                Birth {
                    at: beside(&mut rng, at, away),
                    moment: now.after(-since),
                }
            })
            .collect();
        let w = sky.weather(map, at, now, &births);
        let soil = sky.soil(map, at, now, &births);
        for value in [
            [w.cover, w.rain, w.snowfall, w.fog],
            [w.storm, w.wind.x, w.wind.y, w.temperature],
            [soil.wet, soil.puddle, soil.snow_mm, soil.ice],
        ]
        .concat()
        {
            add(&mut hash, value);
        }
    }
    hash
}

/// Le dernier jour possible et la veille du premier, ciel et sol. Un débordement n'arrête le test
/// qu'en debug : c'est là qu'il compte, à chaque passage ordinaire. En release, il se verrait à
/// l'empreinte, qui lit aussi le dernier jour.
#[test]
fn the_longest_clock_does_not_overflow() {
    let (map, sky) = world(1);
    let mut rng = Rng::new(5);
    for now in [Moment::of(u32::MAX, DAWN - 1), Moment(-90 * HOUR)] {
        for _ in 0..500 {
            let at = anywhere(&mut rng);
            let births = [Birth {
                at: anywhere(&mut rng),
                moment: Moment::default(),
            }];
            let w = sky.weather(map, at, now, &births);
            let soil = sky.soil(map, at, now, &births);
            for part in [w.cover, w.rain, w.snowfall, w.fog, w.storm] {
                assert!((0..=1_000).contains(&part), "{w:?}");
            }
            for part in [soil.wet, soil.puddle, soil.ice] {
                assert!((0..=1_000).contains(&part), "{soil:?}");
            }
            assert!((0..=450).contains(&soil.snow_mm), "{soil:?}");
            assert!(w.wind.length() < 25_000, "{w:?}");
            assert!((-600..600).contains(&w.temperature), "{w:?}");
        }
    }
}

/// Un lieu hors du monde vaut le bord le plus proche, et l'autre côté du tour.
#[test]
fn a_place_off_the_map_is_brought_back() {
    let (map, sky) = world(1);
    let now = Moment::of(3, 9_000);
    let births = [Birth {
        at: Vec2 {
            x: i32::MIN,
            y: i32::MAX,
        },
        moment: now,
    }];
    for x in [i32::MIN, -1, 0, 40_000_000, i32::MAX] {
        for (y, edge) in [(i32::MIN, 0), (-1, 0), (i32::MAX, DEPTH_MM)] {
            let (off, on) = (
                Vec2 { x, y },
                Vec2 {
                    x: x.rem_euclid(WIDTH_MM),
                    y: edge,
                },
            );
            for births in [&births[..], &[]] {
                let weather = sky.weather(map, off, now, births);
                assert_eq!(weather, sky.weather(map, on, now, births));
                assert_eq!(
                    sky.soil(map, off, now, births),
                    sky.soil(map, on, now, births)
                );
            }
        }
    }
}

#[test]
fn one_sky_per_planet() {
    let (map, sky) = world(1);
    assert!(std::ptr::eq(&*Sky::shared(map), sky));
}

/// Règles 2 à 5, sur des lectures au hasard : la pluie et la neige selon l'air, l'orage selon la
/// chaleur et l'eau, le brouillard selon l'heure et l'eau proche, le vent de chaque ceinture, le gel.
#[test]
fn each_weather_has_its_cause() {
    causes(1, 3_000);
}

#[test]
#[ignore = "whole sample: run in release"]
fn whole_each_weather_has_its_cause() {
    (1..=SEEDS).for_each(|seed| causes(seed, 60_000));
}

fn causes(seed: u64, reads: i32) {
    let (map, sky) = world(seed);
    let mut rng = Rng::new(31);
    let mut seen = [0; 8];
    for _ in 0..reads {
        let (at, now) = (anywhere(&mut rng), some_time(&mut rng));
        let w = sky.weather(map, at, now, &[]);
        let clock = now.0 % i64::from(DAWN) / SECOND;
        if w.snowfall > 0 {
            assert!(w.temperature <= 15, "{w:?}");
            seen[0] += 1;
        }
        if w.rain > 0 {
            assert!(w.temperature >= 5, "{w:?}");
            seen[1] += 1;
        }
        if w.storm > 0 {
            let water = sky.place(map, at, &[]).water;
            assert!(w.temperature >= 170 && water > ONE * 28 / 100, "{w:?}");
            assert!(w.rain > 0, "{w:?}");
            seen[2] += 1;
        }
        if w.fog > 0 {
            assert!(!(130..450).contains(&clock), "{w:?} at {clock} s");
            assert!(near_water(map, at), "{w:?} {at:?}");
            seen[3] += 1;
        }
        // Hors des passages, le vent d'une ceinture garde son sens.
        let reach = TURN_HALF + MEANDERS[0].1 + MEANDERS[1].1;
        let [north, south] = TURNS;
        let y = i64::from(at.y);
        if y < north - reach || y > south + reach {
            assert!(w.wind.x > 0, "{w:?} {at:?}");
            seen[4] += 1;
        } else if y > north + reach && y < south - reach {
            assert!(w.wind.x < 0, "{w:?} {at:?}");
            seen[5] += 1;
        }
        // 12 °C et plus en moyenne : jamais de gel. −13 °C et moins : tout l'est.
        let climate = map.climate_at(at).temperature;
        if climate >= 40 || climate <= 9 {
            let ice = sky.soil(map, at, now, &[]).ice;
            assert_eq!(ice, if climate >= 40 { 0 } else { 1_000 }, "{climate}");
            seen[if climate >= 40 { 6 } else { 7 }] += 1;
        }
    }
    println!("snow, rain, storm, fog, west, trade, thawed, frozen: {seen:?}");
    assert!(seen.iter().all(|&count| count > reads / 400), "{seen:?}");
}

/// De l'eau libre à moins de 5 km, ou une rivière dans la case ou ses voisines.
fn near_water(map: &WorldMap, at: Vec2) -> bool {
    let step = CELL_MM * 4;
    (-25..=25).any(|j| {
        (-25..=25).any(|i| {
            let there = Vec2 {
                x: (at.x + i * step).rem_euclid(WIDTH_MM),
                y: (at.y + j * step).clamp(0, DEPTH_MM - 1),
            };
            let cell = cell_at(there);
            i * i + j * j <= 676
                && (map.waters()[cell] != Water::Land || map.fields().river_distance[cell] < 2_400)
        })
    })
}

/// Règle 2 : un front relu une minute plus tard est plus loin dans le sens du vent, pas derrière.
#[test]
fn fronts_travel_with_their_wind() {
    let (map, sky) = world(1);
    let mut rng = Rng::new(37);
    let mut met = [[0; 3]; 2];
    let later = 60 * SECOND;
    while met.iter().any(|belt| belt[0] < 150) {
        let (at, now) = (anywhere(&mut rng), some_time(&mut rng));
        let falls = |w: Weather| w.rain + w.snowfall > 0;
        let w = sky.weather(map, at, now, &[]);
        let trade = usize::from((14_000_000..18_000_000).contains(&at.y));
        if !falls(w) || trade == 0 && (5_000_000..28_000_000).contains(&at.y) {
            continue;
        }
        let way = w.wind.x.signum() * 63 * 60_000;
        met[trade][0] += 1;
        for (k, x) in [(1, at.x + way), (2, at.x - way)] {
            let there = Vec2 { x, y: at.y };
            met[trade][k] += i32::from(falls(sky.weather(map, there, now.after(later), &[])));
        }
    }
    println!("fronts met, found downwind, found upwind: {met:?}");
    for [all, down, up] in met {
        assert!(down * 10 > all * 8 && up * 10 < all * 6, "{met:?}");
    }
}

/// Le plus grand écart entre deux lectures de suite : une demi-seconde et 16 m, plus qu'aucun corps
/// n'en parcourt. Couverture, chute, brouillard en millièmes ; vent en mm/s ; mouillé et flaques.
#[derive(Clone, Copy, Debug, Default)]
struct Steps {
    cover: i32,
    fall: i32,
    fog: i32,
    wind: i32,
    wet: i32,
    puddle: i32,
    /// Au même instant, à 16 m : où il n'y a pas de neige, puis près d'elle.
    ground: [i32; 2],
}

impl Steps {
    fn read(&mut self, map: &WorldMap, sky: &Sky, [at, next]: [Vec2; 2], now: Moment) {
        let later = now.after(SECOND / 2);
        let (a, b) = (
            sky.weather(map, at, now, &[]),
            sky.weather(map, next, later, &[]),
        );
        let fall = |w: Weather| w.rain + w.snowfall;
        if fall(a) > 0 {
            assert!(a.cover >= 900, "rain under a clear sky: {a:?}");
        }
        self.cover = self.cover.max((a.cover - b.cover).abs());
        self.fall = self.fall.max((fall(a) - fall(b)).abs());
        self.fog = self.fog.max((a.fog - b.fog).abs());
        let turn = Vec2 {
            x: a.wind.x - b.wind.x,
            y: a.wind.y - b.wind.y,
        };
        self.wind = self.wind.max(turn.length());
    }

    fn read_soil(&mut self, map: &WorldMap, sky: &Sky, [at, next]: [Vec2; 2], now: Moment) {
        let a = sky.soil(map, at, now, &[]);
        let b = sky.soil(map, at, now.after(SECOND / 2), &[]);
        let c = sky.soil(map, next, now, &[]);
        let snowy = usize::from(map.climate_at(at).temperature < 40);
        let apart = (a.wet - c.wet).abs().max((a.puddle - c.puddle).abs());
        self.ground[snowy] = self.ground[snowy].max(apart);
        self.wet = self.wet.max((a.wet - b.wet).abs());
        self.puddle = self.puddle.max((a.puddle - b.puddle).abs());
    }

    /// 5 % pour le ciel et le brouillard, 10 % pour la chute, 0,6 m/s pour le vent. Sur place, le sol
    /// suit : 16 % pour le mouillé, trempé en quatre secondes d'averse, 3 % pour les flaques. D'un lieu
    /// à l'autre, il garde l'écart de toutes les averses passées, et la fonte l'accroît.
    fn check(self) {
        println!("worst steps: {self:?}");
        assert!(self.cover <= 50 && self.fog <= 50, "{self:?}");
        // Une averse prend toute sa force en vingt-cinq secondes : 20 millièmes par demi-seconde. Le reste
        // est de la marche : au bord d'un pays sec, la bande de pluie se resserre en 16 m autant qu'en une
        // ou deux secondes d'averse (77 mesurés, à 32 m/s, plus vite qu'aucun corps).
        assert!(self.fall <= 100 && self.wind <= 600, "{self:?}");
        assert!(self.wet <= 160 && self.puddle <= 30, "{self:?}");
        // Au même instant, à 16 m : l'écart de chaque averse, quelques centièmes, s'ajoute à celui des
        // averses des deux jours relus (28 % mesurés). Près de la neige, un dixième de degré de plus
        // décide de ce qui fond pendant ces deux jours (35 à 46 % selon les réglages essayés).
        assert!(self.ground[0] <= 300 && self.ground[1] <= 500, "{self:?}");
    }
}

#[test]
fn the_sky_never_jumps_nor_shows_a_seam() {
    smooth_and_round(1, 3_000);
}

#[test]
#[ignore = "whole sample: run in release"]
fn whole_the_sky_never_jumps_nor_shows_a_seam() {
    (1..=SEEDS).for_each(|seed| smooth_and_round(seed, 40_000));
}

fn smooth_and_round(seed: u64, reads: i32) {
    let (map, sky) = world(seed);
    let mut rng = Rng::new(7);
    let mut worst = Steps::default();
    for round in 0..reads {
        let mut at = anywhere(&mut rng);
        if round % 4 == 0 {
            at.x = rng.range(-16_000, 0);
        }
        let now = some_time(&mut rng);
        let turned = Vec2 {
            x: at.x + WIDTH_MM,
            y: at.y,
        };
        let here = sky.weather(map, at, now, &[]);
        assert_eq!(here, sky.weather(map, turned, now, &[]));
        let next = beside(&mut rng, at, 16_000);
        worst.read(map, sky, [at, next], now);
        if round % 10 == 0 {
            worst.read_soil(map, sky, [at, next], now);
        }
    }
    worst.check();
}

/// La même borne là où elle est la plus dure : sur dix planètes, les trois cents lieux où la part de
/// pluie change le plus vite, donc les bords des pays secs, en marchant droit vers le sec ou l'humide.
#[test]
#[ignore = "ten maps: run in release"]
fn the_sky_never_jumps_at_a_dry_border() {
    let all = on_ten(|map, sky| {
        let rain = |x: i32, y: i32| sky.place(map, Vec2 { x, y }, &[]).rain;
        let mut edges: Vec<(i64, Vec2, Vec2)> = (0..CELLS)
            .step_by(23)
            .map(|cell| {
                let at = center_of(cell);
                let east = rain(at.x + 200_000, at.y) - rain(at.x - 200_000, at.y);
                let (up, down) = ((at.y - 200_000).max(0), (at.y + 200_000).min(DEPTH_MM - 1));
                let south = rain(at.x, down) - rain(at.x, up);
                let steep = (east * east + south * south).isqrt().max(1);
                let step = Vec2 {
                    x: (16_000 * east / steep) as i32,
                    y: (16_000 * south / steep) as i32,
                };
                (steep, at, step)
            })
            .collect();
        edges.sort_unstable_by_key(|(steep, at, _)| (-steep, at.x, at.y));
        let mut rng = Rng::new(41);
        let mut worst = Steps::default();
        for (_, at, step) in &edges[..300] {
            for k in 0..400 {
                let way = if k % 2 == 0 { 1 } else { -1 };
                let next = Vec2 {
                    x: at.x + way * step.x,
                    y: (at.y + way * step.y).clamp(0, DEPTH_MM - 1),
                };
                worst.read(map, sky, [*at, next], some_time(&mut rng));
            }
        }
        worst
    });
    println!("{all:#?}");
    all.into_iter().for_each(Steps::check);
}

/// Durées des averses puis des temps secs d'un lieu, en secondes, lues toutes les `step` secondes.
/// L'averse en cours à la fin compte ; les temps secs du début et de la fin, tronqués, non.
fn spells(map: &WorldMap, sky: &Sky, at: Vec2, long: i64, step: i64) -> [Vec<i64>; 2] {
    let (mut wet, mut dry) = (Vec::new(), Vec::new());
    let (mut run, mut gap) = (0, None);
    for now in (0..long).step_by((step * SECOND) as usize) {
        let w = sky.weather(map, at, Moment(now), &[]);
        if w.rain + w.snowfall > 0 {
            run += step;
            dry.extend(gap.take());
        } else {
            if run > 0 {
                wet.push(std::mem::take(&mut run));
                gap = Some(0);
            }
            gap = gap.map(|gap| gap + step);
        }
    }
    wet.extend((run > 0).then_some(run));
    [wet, dry]
}

/// Règle 7. Aucune exception n'est prise pour la mousson ni le blizzard.
#[test]
fn no_rain_lasts_more_than_six_minutes() {
    rains(1, 8, 10 * DAWN as i64, 4);
}

/// Trente jours, cent lieux.
#[test]
#[ignore = "whole sample: run in release"]
fn whole_no_rain_lasts_more_than_six_minutes() {
    (1..=SEEDS).for_each(|seed| rains(seed, 100, MONTH, 2));
}

fn rains(seed: u64, places: usize, long: i64, step: i64) {
    let (map, sky) = world(seed);
    let mut rng = Rng::new(11);
    let of = |at| spells(map, sky, at, long, step)[0].clone();
    let mut all: Vec<i64> = (0..places).flat_map(|_| of(anywhere(&mut rng))).collect();
    all.sort_unstable();
    println!("{} showers, longest {:?} s", all.len(), all.last());
    assert!(all.len() > places * 5 && all[all.len() - 1] <= 360);
}

/// Règle 6 : la trêve tient autour de la naissance, à l'heure donnée, et nulle part ailleurs. Avec
/// plusieurs joueurs, chacun a la sienne, quel que soit l'ordre de la liste.
#[test]
fn a_birth_has_three_dry_minutes() {
    dry_births(400);
}

#[test]
#[ignore = "whole sample: run in release"]
fn whole_a_birth_has_three_dry_minutes() {
    dry_births(5_000);
}

fn dry_births(reads: i32) {
    let (map, sky) = world(1);
    let mut rng = Rng::new(13);
    let (mut spared, mut far) = (0, 0);
    for _ in 0..reads {
        let home = anywhere(&mut rng);
        let born = some_time(&mut rng);
        let birth = Birth {
            at: home,
            moment: born,
        };
        let now = born.after(rng.below(180 * TICK_HZ).into());
        let away = rng.range(0, 5_990_000);
        let at = beside(&mut rng, home, away);
        // Un autre joueur, né loin ou depuis longtemps, n'ôte rien à cette trêve.
        let other = Birth {
            at: anywhere(&mut rng),
            moment: born.after(-i64::from(rng.below(MONTH as u32))),
        };
        for births in [&[birth][..], &[birth, other], &[other, birth]] {
            let w = sky.weather(map, at, now, births);
            assert_eq!((w.rain, w.snowfall, w.storm), (0, 0, 0));
        }
        let free = sky.weather(map, at, now, &[]);
        spared += i32::from(free.rain + free.snowfall > 0);
        let away = Vec2 {
            x: home.x + 12_000_000,
            y: home.y,
        };
        let there = sky.weather(map, away, now, &[birth]);
        assert_eq!(there, sky.weather(map, away, now, &[]));
        far += i32::from(there.rain > 0);
        // Une heure et trois minutes après, elle est finie, même au gîte.
        let over = born.after(TRUCE + HOUR);
        let w = sky.weather(map, home, over, &[birth]);
        assert_eq!(w, sky.weather(map, home, over, &[]));
    }
    println!("{spared} spared, {far} far");
    assert!(spared > reads / 60 && far > reads / 60, "{spared} {far}");
}

/// Règle 5 : la pluie mouille, puis cela sèche ; la neige couvre les pays froids, jamais les chauds.
#[test]
fn the_ground_keeps_what_fell() {
    ground(1, 400);
}

#[test]
#[ignore = "whole sample: run in release"]
fn whole_the_ground_keeps_what_fell() {
    (1..=SEEDS).for_each(|seed| ground(seed, 4_000));
}

fn ground(seed: u64, reads: i32) {
    let (map, sky) = world(seed);
    let mut rng = Rng::new(17);
    let (mut soaked, mut dry, mut cold, mut white) = (0, 0, 0, 0);
    for _ in 0..reads {
        let (at, now) = (anywhere(&mut rng), some_time(&mut rng));
        let w = sky.weather(map, at, now, &[]);
        let soil = sky.soil(map, at, now, &[]);
        if w.rain > 300 {
            // Deux secondes plus tard : une averse peut tout juste commencer.
            let soil = sky.soil(map, at, now.after(2 * SECOND), &[]);
            assert!(soil.wet > 250, "{w:?} {soil:?}");
            soaked += 1;
        }
        let climate = map.climate_at(at).temperature;
        // 12 °C et plus en moyenne.
        if climate >= 40 {
            assert_eq!(soil.snow_mm, 0, "{w:?} {soil:?}");
            dry += i32::from(soil.wet == 0);
        }
        // −8 °C et moins, à terre, là où il tombe quelque chose un dixième du temps. Un front vit deux
        // jours, autant que la mémoire du sol : un lieu sur huit environ n'a rien reçu depuis.
        let place = sky.place(map, at, &[]);
        if climate <= 15 && place.rain > ONE / 10 && map.waters()[cell_at(at)] != Water::Sea {
            cold += 1;
            white += i32::from(soil.snow_mm >= 20);
            if soil.snow_mm < 20 {
                // Sans neige au sol, c'est qu'il n'est rien tombé : 90 mm par heure de pleine chute.
                let fallen: i32 = (0..36 * 5)
                    .map(|k| sky.weather(map, at, now.after(-k * HOUR / 5), &[]).snowfall)
                    .sum();
                assert!(fallen * 90 / 5_000 < 25, "{fallen} {soil:?}");
            }
        }
    }
    println!("{soaked} soaked, {dry} dry, {white} white of {cold} cold");
    assert!(soaked > reads / 80 && dry > reads / 20);
    // Huit sur dix, et non tous : les autres n'ont rien reçu depuis un jour et demi, ce qu'on vient de
    // vérifier pour chacun. 83 à 89 % mesurés sur les graines 1 à 3.
    assert!(cold > reads / 100 && white * 10 > cold * 8);
}

/// Sans pluie, une flaque ne remonte pas : la relecture des heures passées ne se voit pas. Comparée au
/// plus bas depuis la fin de la pluie, pour qu'une remontée lente compte aussi. La neige qui fond la
/// remplit : on attend qu'il n'en reste rien, et son dernier millimètre donne trois millièmes.
#[test]
fn puddles_never_rise_without_rain() {
    puddles(1, 12);
}

#[test]
#[ignore = "whole sample: run in release"]
fn whole_puddles_never_rise_without_rain() {
    (1..=SEEDS).for_each(|seed| puddles(seed, 150));
}

fn puddles(seed: u64, places: i32) {
    let (map, sky) = world(seed);
    let mut rng = Rng::new(23);
    let (mut seen, mut worst) = ([0; 2], [0; 2]);
    for _ in 0..places {
        let (at, from) = (anywhere(&mut rng), some_time(&mut rng));
        let warm = usize::from(map.climate_at(at).temperature >= 40);
        let mut low = None;
        for second in (0..600).step_by(2) {
            let now = from.after(second * SECOND);
            let soil = sky.soil(map, at, now, &[]);
            let w = sky.weather(map, at, now, &[]);
            if w.rain + w.snowfall + soil.snow_mm > 0 {
                low = None;
                continue;
            }
            let lowest = low.unwrap_or(soil.puddle).min(soil.puddle);
            worst[warm] = worst[warm].max(soil.puddle - lowest);
            seen[warm] += i32::from(lowest > 0);
            low = Some(lowest);
        }
    }
    println!("puddles, cold then warm countries: {seen:?} read, rise {worst:?} at most");
    assert!(seen.iter().sum::<i32>() > places * 20, "{seen:?}");
    assert!(worst.iter().all(|&rise| rise <= 5), "{worst:?}");
}

/// La pluie que le sol compte pour une heure est celle qu'on a vue tomber pendant cette heure.
#[test]
fn the_ground_counts_the_rain_that_was_seen() {
    let (map, sky) = world(1);
    let mut rng = Rng::new(43);
    let (mut all_seen, mut all_counted, mut worst, mut wet) = (0, 0, 0, 0);
    for _ in 0..1_500 {
        let place = sky.place(map, anywhere(&mut rng), &[]);
        let start = i64::from(rng.below(MONTH as u32)) / HOUR * HOUR;
        let seen: i64 = (0..50)
            .map(|k| start + k * 15 + 7)
            .map(|now| sky.front(&place, now, [now; 2]).fall)
            .sum::<i64>()
            / 50;
        let hour = [start, start + HOUR];
        let counted = sky.front(&place, start + HOUR / 2, hour).poured;
        all_seen += seen;
        all_counted += counted;
        wet += i32::from(seen > ONE / 100);
        worst = worst.max((seen - counted).abs() * 1_000 / ONE);
    }
    let share = all_counted * 1_000 / all_seen;
    println!("{wet} wet hours, {share} thousandths counted, worst {worst}");
    assert!(wet > 100 && (980..=1_020).contains(&share), "{share}");
    assert!(worst <= 60, "{worst}");
}

/// Ce qu'un biome reçoit, en millièmes du temps.
#[derive(Default)]
struct Tally {
    read: i64,
    rain: i64,
    snow: i64,
    /// Chute d'un cinquième au moins : plus qu'une bruine.
    real: i64,
    fog: i64,
    storm: i64,
    gale: i64,
    showers: Vec<i64>,
    gaps: Vec<i64>,
    per_place: Vec<i64>,
}

/// Des lieux de ce biome, trente jours, toutes les deux secondes.
fn tally(map: &WorldMap, sky: &Sky, biome: Biome) -> Tally {
    let mut rng = Rng::new(map.seed() * 100 + biome as u64);
    let mut out = Tally::default();
    // Les deux biomes que la règle 4 nomme sont tenus graine par graine : trois fois plus de lieux.
    let named = matches!(biome, Biome::Desert | Biome::Rainforest);
    for _ in 0..if named { 48 } else { 16 } {
        let cell = loop {
            let cell = rng.below(CELLS as u32) as usize;
            if map.biomes()[cell] == biome && map.waters()[cell] != Water::Sea {
                break cell;
            }
        };
        let mut wet = 0;
        for now in (0..MONTH).step_by(2 * SECOND as usize) {
            let w = sky.weather(map, center_of(cell), Moment(now), &[]);
            out.read += 1;
            let falls = w.rain + w.snowfall > 0;
            wet += i64::from(falls);
            out.rain += i64::from(falls && w.rain >= w.snowfall);
            out.snow += i64::from(falls && w.rain < w.snowfall);
            out.real += i64::from(w.rain + w.snowfall >= 200);
            out.fog += i64::from(w.fog >= 200);
            out.storm += i64::from(w.storm >= 200);
            out.gale += i64::from(w.wind.length() >= 9_000);
        }
        let [showers, gaps] = spells(map, sky, center_of(cell), MONTH, 2);
        out.showers.extend(showers);
        out.gaps.extend(gaps);
        out.per_place.push(wet * 1_000 / (MONTH / (2 * SECOND)));
    }
    out
}

/// Règle 4, graine par graine, et le tableau des biomes.
#[test]
#[ignore = "ten maps: run in release"]
fn sky_gives_each_biome_its_share_of_rain() {
    let tables = on_ten(|map, sky| Biome::ALL.map(|biome| tally(map, sky, biome)));
    println!("biome | pluie ‰ | neige ‰ | plus qu'une bruine ‰ | brume ‰ | orage ‰ | vent fort ‰ | par graine ‰ | lieu le plus sec, le plus arrosé ‰ | averse médiane, max s | temps sec, déciles 1, 3, 5, 7 et 9 s");
    let mut wet = Vec::new();
    for biome in Biome::ALL {
        let seeds = || tables.iter().map(|table| &table[biome as usize]);
        let of = |pick: fn(&Tally) -> i64| {
            let (sum, read) = seeds().fold((0, 0), |(s, r), t| (s + pick(t), r + t.read));
            sum * 1_000 / read
        };
        let each: Vec<i64> = seeds()
            .map(|t| (t.rain + t.snow) * 1_000 / t.read)
            .collect();
        let sorted = |pick: fn(&Tally) -> &Vec<i64>| {
            let mut all: Vec<i64> = seeds().flat_map(|t| pick(t).clone()).collect();
            all.sort_unstable();
            all
        };
        let showers = sorted(|t| &t.showers);
        let (gaps, places) = (sorted(|t| &t.gaps), sorted(|t| &t.per_place));
        let tenths = [1, 3, 5, 7, 9].map(|k| gaps.get(gaps.len() * k / 10).unwrap_or(&0));
        println!(
            "{biome:?} | {} | {} | {} | {} | {} | {} | {}-{} | {}, {} | {}, {} | {tenths:?}",
            of(|t| t.rain),
            of(|t| t.snow),
            of(|t| t.real),
            of(|t| t.fog),
            of(|t| t.storm),
            of(|t| t.gale),
            each.iter().min().unwrap(),
            each.iter().max().unwrap(),
            places[0],
            places[places.len() - 1],
            showers.get(showers.len() / 2).unwrap_or(&0),
            showers.last().unwrap_or(&0),
        );
        wet.push((of(|t| t.rain + t.snow), each, showers.last().copied()));
    }
    let desert = &wet[Biome::Desert as usize];
    assert!(desert.1.iter().all(|&share| share < 20), "{:?}", desert.1);
    let jungle = &wet[Biome::Rainforest as usize];
    let fair = |share: &i64| (250..=330).contains(share);
    assert!(jungle.1.iter().all(fair), "{:?}", jungle.1);
    for (share, _, longest) in &wet {
        assert!((desert.0..=330).contains(share), "{share}");
        assert!(longest.unwrap_or(0) <= 360);
    }
}

/// La pluie des dix lieux de naissance, sur dix planètes : un désert doit y rester sec.
#[test]
#[ignore = "ten maps: run in release"]
fn a_birthplace_in_a_desert_is_dry() {
    let all = on_ten(|map, sky| {
        map.birthplaces().map(|(key, at)| {
            let share = sky.place(map, at, &[]).rain * 1_000 / ONE;
            (key, map.biomes()[cell_at(at)], share)
        })
    });
    for rank in 0..10 {
        let of: Vec<_> = all.iter().map(|places| places[rank]).collect();
        let shares: Vec<_> = of.iter().map(|(_, biome, share)| (biome, share)).collect();
        println!("{}: {shares:?}", of[0].0);
    }
    for (key, biome, share) in all.into_iter().flatten() {
        assert!(biome != Biome::Desert || share <= 50, "{key}: {share}");
    }
}

/// Coût d'un appel, à lire avec `--nocapture`. Aucune borne : la machine est partagée.
#[test]
#[ignore = "a measure: run alone"]
fn sky_cost() {
    let (map, sky) = world(1);
    let start = std::time::Instant::now();
    let again = Sky::new(map);
    println!("Sky::new {:?}", start.elapsed());
    assert_eq!(again, *sky);
    let mut rng = Rng::new(19);
    let asks: Vec<(Vec2, Moment)> = (0..2_000)
        .map(|_| (anywhere(&mut rng), some_time(&mut rng)))
        .collect();
    let start = std::time::Instant::now();
    let sum: i32 = (asks.iter())
        .map(|&(at, now)| sky.weather(map, at, now, &[]).cover)
        .sum();
    println!("weather {:?} ({sum})", start.elapsed() / 2_000);
    let start = std::time::Instant::now();
    let sum: i32 = (asks.iter())
        .map(|&(at, now)| sky.soil(map, at, now, &[]).wet)
        .sum();
    println!("soil {:?} ({sum})", start.elapsed() / 2_000);
}

/// La part de pluie repose là-dessus : un rang sous `q` arrive `q` fois, où que l'on soit entre
/// deux tirages.
#[test]
fn a_blend_of_two_draws_stays_fair() {
    const STEPS: i64 = 256;
    for t in [0, 7, ONE / 5, ONE / 2, ONE * 9 / 10, ONE] {
        let mut below = [0i64; 4];
        for a in 0..STEPS {
            for b in 0..STEPS {
                let half = ONE / STEPS / 2;
                let rank = level(a * ONE / STEPS + half, b * ONE / STEPS + half, t);
                assert!((0..=ONE).contains(&rank));
                for (k, count) in below.iter_mut().enumerate() {
                    *count += i64::from(rank < ONE * [2, 10, 50, 90][k] / 100);
                }
            }
        }
        for (count, wanted) in below.into_iter().zip([2, 10, 50, 90]) {
            let found = count * 1_000 / (STEPS * STEPS);
            assert!(
                (found - wanted * 10).abs() <= 5,
                "{t}: {found} for {wanted}"
            );
        }
    }
}

/// Règle 7, par le calcul : la pluie d'un front reste dans sa place, moins la bande sèche, quoi que
/// fasse sa forme ; un lieu ne la reçoit donc pas plus longtemps que la place ne met à passer.
#[test]
fn the_longest_rain_is_bounded_by_construction() {
    let slowest = SPEED.iter().map(|speed| speed.abs()).min().unwrap();
    assert!((SLOT - GAP) / slowest < 360 * SECOND);
}
