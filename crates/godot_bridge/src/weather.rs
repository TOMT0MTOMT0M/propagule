//! Le temps qu'il fait, pour Godot : `core_sim::planet::sky` lu en un lieu, à une heure. Deux portes, une
//! seule lecture : `WorldGround.weather` (le monde seul, à l'heure qu'on lui donne) et `WildSim.weather`
//! (l'heure et la naissance de la vie). Rien n'est décidé ici. Page : `docs/systemes/meteo-du-monde.md`.

use core_sim::planet::sky::{Birth, Moment, Sky, Soil, Weather};
use core_sim::planet::WorldMap;
use core_sim::vitals::DAWN;
use core_sim::{Vec2, TICK_HZ};
use godot::prelude::*;

/// La prochaine averse se cherche sur deux jours, une lecture toutes les quatre secondes de jeu.
pub(crate) const RAIN_SIGHT_S: i64 = 2 * (DAWN / TICK_HZ) as i64;
pub(crate) const RAIN_STEP_S: i64 = 4;

/// L'heure dite par Godot : jour à partir de 1, horloge en pas. Une horloge au-delà du jour passe au suivant.
pub(crate) fn moment_of(day: i64, clock: i64) -> Moment {
    let day = day.clamp(1, u32::MAX.into()) as u32;
    Moment::of(day, 0).after(clock.clamp(0, u32::MAX.into()))
}

/// La même heure, tant de secondes de jeu plus tard.
pub(crate) fn later(moment: Moment, seconds: i64) -> Moment {
    moment.after(seconds * i64::from(TICK_HZ))
}

/// Le ciel d'une carte et les naissances dont il tient compte (spec 028, règle 6).
pub(crate) struct View<'a> {
    pub(crate) map: &'a WorldMap,
    pub(crate) sky: &'a Sky,
    pub(crate) births: &'a [Birth],
}

impl View<'_> {
    /// Le ciel d'un lieu et ce qu'il a laissé au sol.
    pub(crate) fn read(&self, at: Vec2, moment: Moment) -> (Weather, Soil) {
        let (map, births) = (self.map, self.births);
        (
            self.sky.weather(map, at, moment, births),
            self.sky.soil(map, at, moment, births),
        )
    }

    /// Secondes jusqu'à la première goutte de la prochaine averse ; celle qui tombe déjà ne compte pas.
    pub(crate) fn next_rain(&self, at: Vec2, moment: Moment) -> Option<i64> {
        first_rise(RAIN_SIGHT_S, RAIN_STEP_S, |second| {
            let then = later(moment, second);
            self.sky.weather(self.map, at, then, self.births).rain > 0
        })
    }
}

/// La première seconde, de 1 à `sight`, où `rains` devient vrai. Lit une fois toutes les `step`
/// secondes, puis resserre : `sight / step` lectures, plus trois pour un pas de quatre. Une averse plus
/// courte que `step` peut passer entre deux lectures.
fn first_rise(sight: i64, step: i64, rains: impl Fn(i64) -> bool) -> Option<i64> {
    let mut raining = rains(0);
    for second in (step..=sight).step_by(step as usize) {
        let before = std::mem::replace(&mut raining, rains(second));
        if raining && !before {
            let (mut dry, mut wet) = (second - step, second);
            while wet - dry > 1 {
                let middle = (dry + wet) / 2;
                if rains(middle) {
                    wet = middle;
                } else {
                    dry = middle;
                }
            }
            return Some(wet);
        }
    }
    None
}

/// Le temps d'un lieu dans les unités de Godot, sous les clés de `WorldGround.weather` ; le vent est à part.
fn measures(weather: &Weather, soil: &Soil) -> [(&'static str, f64); 10] {
    let part = |thousandths: i32| f64::from(thousandths) / 1_000.0;
    [
        ("cover", part(weather.cover)),
        ("rain", part(weather.rain)),
        ("snowfall", part(weather.snowfall)),
        ("fog", part(weather.fog)),
        ("storm", part(weather.storm)),
        ("wet", part(soil.wet)),
        ("puddle", part(soil.puddle)),
        ("ice", part(soil.ice)),
        ("snow_depth", f64::from(soil.snow_mm) / 1_000.0),
        ("temperature", f64::from(weather.temperature) / 10.0),
    ]
}

fn wind(weather: &Weather) -> Vector2 {
    Vector2::new(weather.wind.x as f32, weather.wind.y as f32) / 1_000.0
}

/// Ce que Godot reçoit ; vide sans lecture, quand la carte n'est pas prête.
pub(crate) fn told(read: Option<(Weather, Soil)>) -> VarDictionary {
    let mut out = VarDictionary::new();
    if let Some((weather, soil)) = read {
        for (key, value) in measures(&weather, &soil) {
            out.set(key, value);
        }
        out.set("wind", wind(&weather));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::one_world::slot;
    use core_sim::planet::height::Ground;
    use core_sim::planet::{DEPTH_MM, WIDTH_MM};
    use core_sim::Rng;
    use std::cell::Cell;

    fn anywhere(rng: &mut Rng) -> Vec2 {
        Vec2 {
            x: rng.range(0, WIDTH_MM - 1),
            y: rng.range(0, DEPTH_MM - 1),
        }
    }

    #[test]
    fn the_weather_is_told_in_the_units_of_godot() {
        let weather = Weather {
            cover: 1_000,
            rain: 250,
            snowfall: 125,
            fog: 500,
            storm: 750,
            wind: Vec2 {
                x: 2_500,
                y: -1_500,
            },
            temperature: -35,
        };
        let soil = Soil {
            wet: 375,
            puddle: 625,
            snow_mm: 450,
            ice: 875,
        };
        let expected = [
            ("cover", 1.0),
            ("rain", 0.25),
            ("snowfall", 0.125),
            ("fog", 0.5),
            ("storm", 0.75),
            ("wet", 0.375),
            ("puddle", 0.625),
            ("ice", 0.875),
            ("snow_depth", 0.45),
            ("temperature", -3.5),
        ];
        assert_eq!(measures(&weather, &soil), expected);
        assert_eq!(wind(&weather), Vector2::new(2.5, -1.5));
    }

    /// `next_rain` d'accord avec la lecture : sec à la seconde d'avant, la goutte à la seconde dite, et
    /// aucune averse de plus de quatre secondes oubliée entre-temps.
    #[test]
    fn the_next_rain_is_the_first_one_the_weather_shows() {
        let world = slot(1);
        let map = world.get_or_init(|| Ground::world(1)).map();
        let sky = Sky::shared(map);
        let view = View {
            map,
            sky: &sky,
            births: &[],
        };
        let mut rng = Rng::new(29);
        let (mut found, mut none) = (0, 0);
        for _ in 0..40 {
            let now = moment_of(i64::from(1 + rng.below(9)), rng.below(DAWN).into());
            let at = anywhere(&mut rng);
            let rain = |second: i64| sky.weather(map, at, later(now, second), &[]).rain > 0;
            let next = view.next_rain(at, now);
            if let Some(next) = next {
                assert!((1..=RAIN_SIGHT_S).contains(&next));
                assert!(view.read(at, later(now, next)).0.rain > 0);
                assert_eq!(view.read(at, later(now, next - 1)).0.rain, 0);
                found += 1;
            } else {
                none += 1;
            }
            // Relu seconde par seconde, une fois l'averse en cours passée.
            let end = next.unwrap_or(RAIN_SIGHT_S);
            let mut run = 0;
            for second in (0..end).skip_while(|second| rain(*second)) {
                run = if rain(second) { run + 1 } else { 0 };
                assert!(run < RAIN_STEP_S, "{at:?}: missed at {second} s");
            }
        }
        assert!(found > 10 && none > 0, "{found} found, {none} without");
    }

    #[test]
    fn a_rise_is_found_to_the_second_and_within_its_reads() {
        for start in 1..=40 {
            let reads = Cell::new(0);
            let rains = |second: i64| {
                reads.set(reads.get() + 1);
                (start..start + 9).contains(&second)
            };
            assert_eq!(first_rise(40, 4, rains), Some(start));
            assert!(reads.get() <= 13, "{}", reads.get());
        }
        // L'averse en cours ne compte pas, la suivante oui.
        let two = |second: i64| second < 10 || (21..30).contains(&second);
        assert_eq!(first_rise(40, 4, two), Some(21));
        assert_eq!(first_rise(40, 4, |second| second < 10), None);
    }
}
