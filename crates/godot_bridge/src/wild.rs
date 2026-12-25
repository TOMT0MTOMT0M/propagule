//! La vie dans le monde ouvert pour Godot : `core_sim::wild` à pas fixe, avec ce qui pousse et l'eau
//! de la carte. Godot dit où est le corps, lit l'état et l'affiche ; aucune règle de son côté. L'état
//! a les clés de celui de la rive (`shore.rs`) : le même affichage le lit. Page :
//! `docs/systemes/vivre-dans-le-monde.md`.

use std::collections::BTreeMap;

use core_sim::planet::height::Ground;
use core_sim::planet::{WorldMap, WIDTH_MM};
use core_sim::shore::Temper;
use core_sim::vitals::{Body, DAWN, DUSK, FULL, NIGHT};
use core_sim::wild::forage::{self, Plant};
use core_sim::wild::water::{Fresh, Springs};
use core_sim::wild::{Blow, Senses, Wild, WildConfig, WildEvent};
use core_sim::{Vec2, TICK_HZ};
use godot::prelude::*;

use crate::creature::senses_in;
use crate::world_ground::WorldGround;

/// Pas joués au plus en un appel : après un gel, le jeu reprend au lieu de rattraper.
const MAX_STEPS: u32 = 10;
/// Une plante à portée de bouche est à moins de tant (mm).
const NEAR_MM: i32 = 8_000;

/// La vie d'une partie, l'eau de sa carte et les plantes déjà semées.
struct Life {
    wild: Wild,
    springs: Springs,
    squares: BTreeMap<u32, Vec<Plant>>,
}

impl Life {
    /// Ce que la bouche et le corps trouvent là, d'après la carte. Un carré que Godot n'a pas encore
    /// demandé (`plants`) n'offre rien : le semer ici figerait l'image.
    fn look_around(&self, ground: &Ground<WorldMap>, s: &mut Senses) {
        let near = forage::squares_around(s.player, NEAR_MM);
        let plants = near
            .iter()
            .filter_map(|square| self.squares.get(square))
            .flatten();
        s.meal = forage::at_hand(plants, &self.wild, s.player);
        let reach = self.wild.vitals().body().mouth_reach();
        s.water = self.springs.at_hand(ground, s.player, reach);
        // Air du lieu, en dixièmes de degré ; la rigueur du froid s'en tire comme sur la rive.
        s.warmth = ground.map().climate_at(on_map(s.player)).temperature * 8 - 200;
        s.cold = (100 + (120 - s.warmth) / 4).clamp(70, 150);
    }
}

/// La même place, dans le premier tour.
fn on_map(at: Vec2) -> Vec2 {
    Vec2 {
        x: at.x.rem_euclid(WIDTH_MM),
        y: at.y,
    }
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct WildSim {
    base: Base<RefCounted>,
    ground: Option<Gd<WorldGround>>,
    life: Option<Life>,
    backlog: f64,
    /// Chute vue entre deux pas de la règle : elle compte une fois, au pas suivant.
    fall: i32,
    /// Debug : ni besoins ni coups.
    untouchable: bool,
    /// Debug : part de pas que `hasten` n'a pas encore rendue.
    ahead: f64,
}

#[godot_api]
impl WildSim {
    // `type` des événements : ceux de `ShoreSim`, aux mêmes numéros, puis ceux d'ici.
    #[constant]
    const ATE: i64 = 0;
    #[constant]
    const DRANK: i64 = 1;
    #[constant]
    const BITTEN: i64 = 5;
    #[constant]
    const DUSK: i64 = 6;
    #[constant]
    const NIGHT: i64 = 7;
    #[constant]
    const SHELTERED: i64 = 8;
    #[constant]
    const DIED: i64 = 9;
    #[constant]
    const DAWN: i64 = 10;
    #[constant]
    const SPARED: i64 = 11;
    #[constant]
    const FELL: i64 = 12;
    #[constant]
    const SCORCHED: i64 = 13;
    #[constant]
    const FOUL: i64 = 14;
    #[constant]
    const SICKENED: i64 = 15;
    #[constant]
    const CURED: i64 = 16;
    #[constant]
    const WASHED: i64 = 17;
    #[constant]
    const EMPTIED: i64 = 19;
    #[constant]
    const SALTED: i64 = 20;
    #[constant]
    const SETTLED: i64 = 21;

    /// Ouvre une vie dans le monde de `ground`, dont la carte doit être prête. `place` : `home`
    /// (Vector2i, mm : le gîte de naissance), `walk`, `cruise` (m/s), `safe_fall` (m). Facultatifs :
    /// `temper` (0 calme, 1 vive, 2 rude ; 1 par défaut), `mercy` (première mort offerte ; vrai par
    /// défaut), `hardy`, `senses` (`capabilities.senses`), `upkeep` (% de faim en plus). `saved` :
    /// octets de `save()`, ou vide. Rend faux si la carte manque (`is_open` est alors faux), ou si ces
    /// octets sont abîmés ou d'une version plus récente : une vie neuve est alors commencée, à
    /// l'appelant de garder les anciens à part.
    #[func]
    fn open(
        &mut self,
        ground: Gd<WorldGround>,
        place: VarDictionary,
        saved: PackedByteArray,
    ) -> bool {
        let length = |key: &str| {
            let value = place.get(key).unwrap_or_default();
            (value.try_to::<f64>().unwrap_or(0.0) * 1_000.0) as i32
        };
        let flag = |key: &str, usual: bool| {
            let value = place.get(key).unwrap_or_default();
            value.try_to::<bool>().unwrap_or(usual)
        };
        let whole = |key: &str, usual: i64| {
            let value = place.get(key).unwrap_or_default();
            value.try_to::<i64>().unwrap_or(usual)
        };
        let home = place.get("home").unwrap_or_default();
        let senses = place.get("senses").unwrap_or_default();
        let config = WildConfig {
            home: millimetres(home.try_to::<Vector2i>().unwrap_or_default()),
            temper: match whole("temper", 1) {
                0 => Temper::Calm,
                2 => Temper::Harsh,
                _ => Temper::Brisk,
            },
            mercy: flag("mercy", true),
            body: Body {
                walk: length("walk"),
                cruise: length("cruise"),
                safe_fall: length("safe_fall"),
                hardy: flag("hardy", false),
                senses: (senses.try_to::<VarDictionary>().ok()).and_then(|s| senses_in(&s)),
                upkeep: whole("upkeep", 0).clamp(0, 100) as i32,
            },
        };
        (self.backlog, self.fall) = (0.0, 0);
        let springs =
            (ground.bind().known()).map(|known| Springs::read(known.map(), Fresh::LakesAndRivers));
        self.ground = Some(ground);
        let Some(springs) = springs else {
            self.life = None;
            return false;
        };
        let old = (!saved.is_empty())
            .then(|| Wild::load(config.clone(), saved.as_slice()))
            .flatten();
        let sound = saved.is_empty() || old.is_some();
        self.life = Some(Life {
            wild: old.unwrap_or_else(|| Wild::new(config)),
            springs,
            squares: BTreeMap::new(),
        });
        sound
    }

    #[func]
    fn is_open(&self) -> bool {
        self.life.is_some()
    }

    /// Où poser un gîte près de `near` (mm) : le sol sec le plus plat entre 7 et 25 m. `at` (mm), et
    /// `mouth` : le cap de l'entrée vers `near`, en radians de l'est vers le sud. Toujours la même
    /// réponse pour un même monde.
    #[func]
    fn den_site(ground: Gd<WorldGround>, near: Vector2i) -> VarDictionary {
        let ground = ground.bind();
        let near = millimetres(near);
        let at = ground.known().map_or(near, |known| flattest(known, near));
        let mouth = f64::from(near.y - at.y).atan2(f64::from(near.x - at.x));
        vdict! { "at" => Vector2i::new(at.x, at.y), "mouth" => mouth }
    }

    /// Avance avec la place d'aujourd'hui : `player` (Vector2i, mm du monde), `speed` (m/s), `depth`,
    /// `fall` (m), `sun` (0 à 1), et les drapeaux `running`, `airborne`, `flying`, `crouching`,
    /// `swimming`, `winded`, `acting`, `raining`, `cover`. La nourriture, l'eau et l'air du lieu sont
    /// lus ici, sur la carte. Rend l'état (voir `state`), avec `target`, `gait`, `noise` et `safe`
    /// (aucune bête ne le chasse).
    #[func]
    fn tick(&mut self, senses: VarDictionary, delta: f64) -> VarDictionary {
        let flag = |key: &str| {
            let value = senses.get(key).unwrap_or_default();
            value.try_to::<bool>().unwrap_or(false)
        };
        let thousandths = |key: &str| {
            let value = senses.get(key).unwrap_or_default();
            (value.try_to::<f64>().unwrap_or(0.0) * 1_000.0) as i32
        };
        let (Some(ground), Some(life)) = (&self.ground, &mut self.life) else {
            return VarDictionary::new();
        };
        let ground = ground.bind();
        let Some(known) = ground.known() else {
            return VarDictionary::new();
        };
        let player = senses.get("player").unwrap_or_default();
        self.fall = self.fall.max(thousandths("fall"));
        let mut s = Senses {
            player: millimetres(player.try_to::<Vector2i>().unwrap_or_default()),
            speed: thousandths("speed"),
            running: flag("running"),
            airborne: flag("airborne"),
            flying: flag("flying"),
            crouching: flag("crouching"),
            depth: thousandths("depth"),
            swimming: flag("swimming"),
            winded: flag("winded"),
            acting: flag("acting"),
            raining: flag("raining"),
            cover: flag("cover"),
            fall: self.fall,
            sun: thousandths("sun"),
            ..Senses::default()
        };
        life.look_around(known, &mut s);
        if delta.is_finite() && delta > 0.0 {
            self.backlog += delta * f64::from(TICK_HZ);
        }
        for _ in 0..MAX_STEPS {
            if self.backlog < 1.0 {
                break;
            }
            self.backlog -= 1.0;
            if self.untouchable {
                life.wild.refill();
                s.fall = 0;
            }
            life.wild.step(&s);
            (s.fall, self.fall) = (0, 0);
            // Une bouchée a pu vider la plante.
            life.look_around(known, &mut s);
        }
        self.backlog = self.backlog.min(1.0);
        let mut state = describe(&life.wild);
        let gait = life.wild.gait(&s);
        state.set("target", life.wild.target(&s) as i64);
        state.set("gait", gait as i64);
        state.set("noise", gait.noise(s.crouching) as f32 / 1_000.0);
        state.set("safe", life.wild.prey(&s, 0).sheltered);
        state
    }

    /// Une bête vient de toucher le joueur : son espèce et son écart (`HerdSim.body`, `gap`).
    #[func]
    fn strike(&mut self, species: i64, gap: i64) {
        if self.untouchable {
            return;
        }
        if let (Some(life), Ok(species)) = (&mut self.life, u32::try_from(species)) {
            let gap = gap.clamp(-2, 2) as i32;
            life.wild.strike(Blow { species, gap });
        }
    }

    /// Clés de `ShoreSim.state` : `hunger`, `thirst`, `heat` (0 à 1), `hour` (0 à l'aube, 1 au
    /// crépuscule, 2 à la nuit, jusqu'à 3), `sheltered`, `resting`, `wet`, `drowning`, `wounded`,
    /// `pace`, `over`, `cause` (-1, codes de `ShoreSim.state`, 10 une bête), `stew`, `sick`, `illness`,
    /// `unwashed`, `mercy`. En plus : `day`, `night`, `limping`, `salted`, `respite` (s) et `killer`
    /// (espèce, ou -1).
    #[func]
    fn state(&self) -> VarDictionary {
        (self.life.as_ref()).map_or_else(VarDictionary::new, |life| describe(&life.wild))
    }

    /// Événements depuis le dernier appel : `type` (constantes), `detail` (sorte de plante, cause,
    /// source du mal, espèce qui a mordu, numéro du jour ou de la plante) et `by` (l'espèce qui a
    /// tué, ou -1).
    #[func]
    fn events(&mut self) -> Array<VarDictionary> {
        let events = self.life.as_mut().map(|life| life.wild.drain_events());
        let mut out = Array::new();
        for event in events.into_iter().flatten() {
            let (code, detail, by) = match event {
                WildEvent::Ate { kind } => (Self::ATE, i64::from(kind), None),
                WildEvent::Emptied { plant } => (Self::EMPTIED, i64::from(plant), None),
                WildEvent::Drank => (Self::DRANK, 0, None),
                WildEvent::Salted => (Self::SALTED, 0, None),
                WildEvent::Dusk => (Self::DUSK, 0, None),
                WildEvent::Night => (Self::NIGHT, 0, None),
                WildEvent::Dawn { day } => (Self::DAWN, i64::from(day), None),
                WildEvent::Sheltered => (Self::SHELTERED, 0, None),
                WildEvent::Settled => (Self::SETTLED, 0, None),
                WildEvent::Bitten { by } => (Self::BITTEN, i64::from(by.species), None),
                WildEvent::Died { cause, by } => (Self::DIED, cause as i64, by),
                WildEvent::Spared { cause, by } => (Self::SPARED, cause as i64, by),
                WildEvent::Fell => (Self::FELL, 0, None),
                WildEvent::Scorched => (Self::SCORCHED, 0, None),
                WildEvent::Foul => (Self::FOUL, 0, None),
                WildEvent::Sickened { from } => (Self::SICKENED, from as i64, None),
                WildEvent::Cured => (Self::CURED, 0, None),
                WildEvent::Washed => (Self::WASHED, 0, None),
            };
            out.push(&vdict! {
                "type" => code,
                "detail" => detail,
                "by" => by.map_or(-1, i64::from),
            });
        }
        out
    }

    /// Les carrés de 32 m à moins de `radius` (m) d'une place (mm), du plus proche au plus lointain.
    #[func]
    fn squares(around: Vector2i, radius: f64) -> PackedInt32Array {
        let radius = (radius.clamp(0.0, 1_000.0) * 1_000.0) as i32;
        let near = forage::squares_around(millimetres(around), radius);
        near.into_iter().map(|square| square as i32).collect()
    }

    /// Les plantes d'un carré, deux au plus : `id`, `kind` (0 baies, 1 pousses, 2 champignons,
    /// 5 racines) et `at` (Vector2i, mm du monde). Elles ne se mangent qu'une fois demandées ici.
    /// Un dixième de milliseconde d'ordinaire, jusqu'à 50 ms relevées : un carré par image au plus.
    #[func]
    fn plants(&mut self, square: i64) -> Array<VarDictionary> {
        let (Some(ground), Some(life)) = (&self.ground, &mut self.life) else {
            return Array::new();
        };
        let ground = ground.bind();
        let (Some(known), Ok(square)) = (ground.known(), u32::try_from(square)) else {
            return Array::new();
        };
        let sown = life.squares.entry(square);
        let plants = sown.or_insert_with(|| forage::sow(known, square)).iter();
        plants
            .map(|plant| {
                vdict! {
                    "id" => i64::from(plant.id),
                    "kind" => i64::from(plant.kind),
                    "at" => Vector2i::new(plant.at.x, plant.at.y),
                }
            })
            .collect()
    }

    /// Bouchées qui restent à cette plante ; 0 : vide. Change à une bouchée et à l'aube.
    #[func]
    fn bites_left(&self, plant: i64) -> i64 {
        let known = self.life.as_ref().zip(u32::try_from(plant).ok());
        known.map_or(0, |(life, plant)| life.wild.bites_left(plant).into())
    }

    /// Portée de la bouche autour du corps, en m. 0 sans partie.
    #[func]
    fn mouth_reach(&self) -> f64 {
        (self.life.as_ref()).map_or(0.0, |l| {
            f64::from(l.wild.vitals().body().mouth_reach()) / 1_000.0
        })
    }

    /// L'eau douce la plus proche, à `limit` mètres au plus (8 000) : `gap` (m) et `at` (mm). Vide s'il
    /// n'y en a pas.
    #[func]
    fn nearest_water(&self, around: Vector2i, limit: f64) -> VarDictionary {
        let (Some(ground), Some(life)) = (&self.ground, &self.life) else {
            return VarDictionary::new();
        };
        let ground = ground.bind();
        let limit = (limit.clamp(0.0, 8_000.0) * 1_000.0) as i32;
        let found = ground.known().and_then(|known| {
            (life.springs).nearest(known.map(), on_map(millimetres(around)), limit)
        });
        found.map_or_else(VarDictionary::new, |(gap, at)| {
            vdict! { "gap" => f64::from(gap) / 1_000.0, "at" => Vector2i::new(at.x, at.y) }
        })
    }

    /// Jour de partie, à partir de 1 : à dire à `HerdSim.set_day` à l'ouverture et à chaque aube.
    #[func]
    fn day(&self) -> i64 {
        (self.life.as_ref()).map_or(1, |l| l.wild.day().into())
    }

    /// Le gîte où l'on se relèverait (mm).
    #[func]
    fn den(&self) -> Vector2i {
        let den = self.life.as_ref().map(|l| l.wild.den()).unwrap_or_default();
        Vector2i::new(den.x, den.y)
    }

    /// Reprise après une mort : le corps est à reposer à `den()`. Faux s'il n'y a rien à reprendre.
    #[func]
    fn retry(&mut self) -> bool {
        (self.life.as_mut()).is_some_and(|life| life.wild.retry().is_some())
    }

    /// Debug : les besoins à plein et le corps soigné. Rien une fois mort.
    #[func]
    fn refill(&mut self) {
        if let Some(life) = &mut self.life {
            life.wild.refill();
        }
    }

    /// Debug : plus aucun besoin ne baisse, aucun coup ni aucune chute ne compte, jusqu'au prochain
    /// appel.
    #[func]
    fn set_untouchable(&mut self, on: bool) {
        self.untouchable = on;
    }

    /// Debug : avance l'heure de tant de secondes de jeu. L'aube vient au pas suivant.
    #[func]
    fn hasten(&mut self, seconds: f64) {
        if let Some(life) = &mut self.life {
            self.ahead += seconds.clamp(0.0, 600.0) * f64::from(TICK_HZ);
            let more = self.ahead as u32;
            self.ahead -= f64::from(more);
            life.wild.force_clock(life.wild.clock() + more);
        }
    }

    #[func]
    fn save(&self) -> PackedByteArray {
        let bytes = self.life.as_ref().map(|l| l.wild.save());
        PackedByteArray::from(bytes.unwrap_or_default().as_slice())
    }

    /// Avance l'heure (même échelle que `hour`), pour les captures et les preuves.
    #[func]
    fn force_hour(&mut self, hour: f64) {
        if let Some(life) = &mut self.life {
            life.wild.force_clock(clock_at(hour));
        }
    }
}

const MARKS: [u32; 4] = [0, DUSK, NIGHT, DAWN];

/// L'heure affichée, de 0 à 3, d'une horloge en pas ; et l'inverse.
fn hour_of(clock: u32) -> f32 {
    let mark = (0..3).rev().find(|k| clock >= MARKS[*k]).unwrap_or(0);
    let (from, to) = (MARKS[mark], MARKS[mark + 1]);
    mark as f32 + (clock - from) as f32 / (to - from) as f32
}

fn clock_at(hour: f64) -> u32 {
    let hour = hour.clamp(0.0, 2.999);
    let (from, to) = (MARKS[hour as usize], MARKS[hour as usize + 1]);
    from + (f64::from(to - from) * hour.fract()) as u32
}

fn describe(wild: &Wild) -> VarDictionary {
    let body = wild.vitals();
    let [hunger, thirst, heat] = body.reserves().map(|v| v as f32 / FULL as f32);
    let death = wild.death();
    vdict! {
        "hunger" => hunger,
        "thirst" => thirst,
        "heat" => heat,
        "hour" => hour_of(wild.clock()),
        "day" => i64::from(wild.day()),
        "night" => wild.clock() >= NIGHT,
        "sheltered" => wild.sheltered(),
        "resting" => wild.resting(),
        "wet" => body.soaked(),
        "drowning" => body.drowning() as f32 / 1_000.0,
        "wounded" => body.wounded(),
        "limping" => wild.limping(),
        "salted" => wild.salted(),
        "respite" => wild.respite() as f32 / TICK_HZ as f32,
        "pace" => wild.pace() as f32 / 100.0,
        "over" => death.is_some(),
        "cause" => death.map_or(-1, |(cause, _)| cause as i64),
        "killer" => death.and_then(|(_, by)| by).map_or(-1, i64::from),
        "stew" => body.stew() as f32 / 1_000.0,
        "sick" => body.sick(),
        "illness" => body.illness() as f32 / 1_000.0,
        "unwashed" => body.unwashed(),
        "mercy" => body.mercy(),
    }
}

/// Le sol le plus plat autour de `near`, à portée de vue mais pas sous le corps ; à pente égale, le
/// plus proche.
fn flattest(ground: &Ground<WorldMap>, near: Vec2) -> Vec2 {
    let around = |at: Vec2, far: i32, turn: u16| {
        let by = Vec2 { x: far, y: 0 }.rotated(turn);
        Vec2 {
            x: at.x + by.x,
            y: at.y + by.y,
        }
    };
    let height = |at: Vec2| ground.height_mm(i64::from(at.x), i64::from(at.y));
    let rings = (7..=25).step_by(3).map(|far| far * 1_000);
    let spots = rings.flat_map(|far| (0..12u16).map(move |k| (far, around(near, far, k * 5_461))));
    let judged = spots.map(|(far, at)| {
        let middle = height(at);
        let edge = (0..8u16).map(|k| (height(around(at, 3_000, k * 8_192)) - middle).abs());
        let sunk = if middle < 1_200 { 100_000 } else { 0 };
        (edge.max().unwrap_or(0) + sunk + far / 100, at)
    });
    judged
        .min_by_key(|(worth, _)| *worth)
        .map_or(near, |(_, at)| at)
}

fn millimetres(at: Vector2i) -> Vec2 {
    Vec2 { x: at.x, y: at.y }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_hour_reads_as_on_the_shore_and_back() {
        for (clock, hour) in [(0, 0.0), (DUSK, 1.0), (NIGHT, 2.0)] {
            assert_eq!(hour_of(clock), hour);
            assert_eq!(clock_at(f64::from(hour)), clock);
        }
        assert!(hour_of(DAWN - 1) > 2.99);
        assert!(clock_at(9.0) < DAWN);
    }
}
