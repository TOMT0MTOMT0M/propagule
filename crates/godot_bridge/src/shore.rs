//! « La première nuit » pour Godot : `core_sim::shore` à pas fixe. Godot dit où sont les corps
//! (en mètres), lit l'état et l'affiche ; aucune règle de son côté.

use core_sim::shore::{Senses, Shore, ShoreConfig, ShoreEvent, DAWN, DUSK, FULL, NIGHT};
use core_sim::{Vec2, TICK_HZ};
use godot::prelude::*;

/// Pas joués au plus en un appel : après un gel, le jeu reprend au lieu de rattraper.
const MAX_STEPS: u32 = 10;

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct ShoreSim {
    base: Base<RefCounted>,
    shore: Option<Shore>,
    backlog: f64,
}

#[godot_api]
impl ShoreSim {
    #[constant]
    const ATE: i64 = 0;
    #[constant]
    const DRANK: i64 = 1;
    #[constant]
    const WARNED: i64 = 2;
    #[constant]
    const CHARGED: i64 = 3;
    #[constant]
    const ESCAPED: i64 = 4;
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

    /// `place` : `seed`, `den`, `lair` (Vector2 x, z en mètres), `plants` (positions), `kinds`
    /// (sortes 0 à 2), `cold` (rigueur en pour cent). `saved` : octets de `save()`, ou vide. Rend
    /// faux si la sauvegarde est inutilisable ; une partie neuve est alors commencée.
    #[func]
    fn begin(&mut self, place: VarDictionary, saved: PackedByteArray) -> bool {
        let at = |key: &str| {
            let value = place.get(key).unwrap_or_default();
            millimetres(value.try_to::<Vector2>().unwrap_or_default())
        };
        let whole = |key: &str, default: i64| {
            let value = place.get(key).unwrap_or_default();
            value.try_to::<i64>().unwrap_or(default)
        };
        let plants = place.get("plants").unwrap_or_default();
        let plants = plants.try_to::<PackedVector2Array>().unwrap_or_default();
        let kinds = place.get("kinds").unwrap_or_default();
        let kinds = kinds.try_to::<PackedByteArray>().unwrap_or_default();
        let pairs = plants.as_slice().iter().zip(kinds.as_slice());
        let config = ShoreConfig {
            seed: whole("seed", 1) as u64,
            den: at("den"),
            lair: at("lair"),
            plants: pairs.map(|(p, k)| (millimetres(*p), *k)).collect(),
            cold: whole("cold", 100).clamp(0, 1_000) as i32,
        };
        self.backlog = 0.0;
        let old = Shore::load(config.clone(), saved.as_slice());
        let sound = saved.is_empty() || old.is_some();
        self.shore = Some(old.unwrap_or_else(|| Shore::new(config)));
        sound
    }

    /// Avance avec les places d'aujourd'hui : `player`, `hunter` (x, z en mètres), `speed` et
    /// `depth` (m), et les drapeaux `running`, `airborne`, `crouching`, `swimming`, `winded`,
    /// `at_water`, `acting`, `raining`, `hunter_winded`, `flying`, et `bank` (x, z : où guetter).
    /// Rend l'état (voir `state`).
    #[func]
    fn tick(&mut self, senses: VarDictionary, delta: f64) -> VarDictionary {
        let flag = |key: &str| {
            let value = senses.get(key).unwrap_or_default();
            value.try_to::<bool>().unwrap_or(false)
        };
        let metres = |key: &str| {
            let value = senses.get(key).unwrap_or_default();
            (value.try_to::<f64>().unwrap_or(0.0) * 1_000.0) as i32
        };
        let at = |key: &str| {
            let value = senses.get(key).unwrap_or_default();
            millimetres(value.try_to::<Vector2>().unwrap_or_default())
        };
        let s = Senses {
            player: at("player"),
            speed: metres("speed"),
            running: flag("running"),
            airborne: flag("airborne"),
            crouching: flag("crouching"),
            depth: metres("depth"),
            swimming: flag("swimming"),
            winded: flag("winded"),
            at_water: flag("at_water"),
            acting: flag("acting"),
            raining: flag("raining"),
            hunter: at("hunter"),
            hunter_winded: flag("hunter_winded"),
            flying: flag("flying"),
            bank: at("bank"),
        };
        let Some(shore) = &mut self.shore else {
            return VarDictionary::new();
        };
        if delta.is_finite() && delta > 0.0 {
            self.backlog += delta * f64::from(TICK_HZ);
        }
        for _ in 0..MAX_STEPS {
            if self.backlog < 1.0 {
                break;
            }
            self.backlog -= 1.0;
            shore.step(&s);
        }
        self.backlog = self.backlog.min(1.0);
        let mut state = describe(shore);
        state.set("target", shore.target(&s) as i64);
        state
    }

    /// `hunger`, `thirst`, `heat` (0 à 1), `hour` (0 au départ, 1 au crépuscule, 2 à la nuit, 3 à
    /// l'aube), `night_left` (s), `mood` de la chasseuse (0 rôde, 1 flaire, 2 suit, 3 avertit,
    /// 4 charge, 5 renonce), `goal`, `sheltered`, `resting`, `wet`, `wounded`, `pace` (0 à 1),
    /// `over`, `cause` (-1, 0 chasseuse, 1 faim, 2 soif, 3 froid, 4 noyade).
    #[func]
    fn state(&self) -> VarDictionary {
        self.shore
            .as_ref()
            .map_or_else(VarDictionary::new, describe)
    }

    /// Événements depuis le dernier appel : `type` (constantes), et `kind` ou `cause`.
    #[func]
    fn events(&mut self) -> Array<VarDictionary> {
        let events = self.shore.as_mut().map(Shore::drain_events);
        let mut out = Array::new();
        for event in events.into_iter().flatten() {
            let (code, detail) = match event {
                ShoreEvent::Ate { kind } => (Self::ATE, i64::from(kind)),
                ShoreEvent::Drank => (Self::DRANK, 0),
                ShoreEvent::Warned => (Self::WARNED, 0),
                ShoreEvent::Charged => (Self::CHARGED, 0),
                ShoreEvent::Escaped => (Self::ESCAPED, 0),
                ShoreEvent::Bitten => (Self::BITTEN, 0),
                ShoreEvent::Dusk => (Self::DUSK, 0),
                ShoreEvent::Night => (Self::NIGHT, 0),
                ShoreEvent::Sheltered => (Self::SHELTERED, 0),
                ShoreEvent::Died { cause } => (Self::DIED, cause as i64),
                ShoreEvent::Dawn => (Self::DAWN, 0),
            };
            out.push(&vdict! { "type" => code, "detail" => detail });
        }
        out
    }

    /// Plantes dont il ne reste rien, par rang.
    #[func]
    fn bare(&self) -> PackedInt32Array {
        let shore = self.shore.iter();
        shore
            .flat_map(|s| (0..s.eaten().len()).filter(|i| s.is_bare(*i)))
            .map(|i| i as i32)
            .collect()
    }

    /// Dernière place du joueur (x, z en mètres), pour une reprise ; `INF` si inconnue.
    #[func]
    fn last_place(&self) -> Vector2 {
        let place = self.shore.as_ref().and_then(Shore::place);
        place.map_or(Vector2::INF, metres)
    }

    /// Chiffres du bilan : `bites`, `drinks`, `wounds`, `escapes`, `deaths`, `distance` (m).
    #[func]
    fn tally(&self) -> VarDictionary {
        let t = self.shore.as_ref().map(Shore::tally).unwrap_or_default();
        vdict! {
            "bites" => i64::from(t.bites),
            "drinks" => i64::from(t.drinks),
            "wounds" => i64::from(t.wounds),
            "escapes" => i64::from(t.escapes),
            "deaths" => i64::from(t.deaths),
            "distance" => t.distance as f64 / 1_000.0,
        }
    }

    /// Reprise après une mort. Faux s'il n'y a rien à reprendre.
    #[func]
    fn retry(&mut self) -> bool {
        self.shore.as_mut().is_some_and(Shore::retry)
    }

    #[func]
    fn save(&self) -> PackedByteArray {
        let bytes = self.shore.as_ref().map(Shore::save).unwrap_or_default();
        PackedByteArray::from(bytes.as_slice())
    }

    /// Fin du répit du début, pour les captures.
    #[func]
    fn force_prowl(&mut self) {
        if let Some(shore) = &mut self.shore {
            shore.force_prowl();
        }
    }

    /// Avance l'heure (même échelle que `hour`), pour les captures.
    #[func]
    fn force_hour(&mut self, hour: f64) {
        let marks = [0, DUSK, NIGHT, DAWN];
        let hour = hour.clamp(0.0, 2.999);
        let (from, to) = (marks[hour as usize], marks[hour as usize + 1]);
        if let Some(shore) = &mut self.shore {
            shore.force_clock(from + (f64::from(to - from) * hour.fract()) as u32);
        }
    }
}

fn describe(shore: &Shore) -> VarDictionary {
    let [hunger, thirst, heat] = shore.reserves().map(|v| v as f32 / FULL as f32);
    let clock = shore.clock();
    let part = |from: u32, to: u32| (clock - from) as f32 / (to - from) as f32;
    let hour = if clock < DUSK {
        part(0, DUSK)
    } else if clock < NIGHT {
        1.0 + part(DUSK, NIGHT)
    } else {
        2.0 + part(NIGHT, DAWN).min(1.0)
    };
    let cause = shore.outcome().flatten().map_or(-1, |c| c as i64);
    vdict! {
        "hunger" => hunger,
        "thirst" => thirst,
        "heat" => heat,
        "hour" => hour,
        "night_left" => NIGHT.saturating_sub(clock) as f32 / TICK_HZ as f32,
        "mood" => shore.mood() as i64,
        "goal" => metres(shore.hunter_goal()),
        "sheltered" => shore.sheltered(),
        "resting" => shore.resting(),
        "wet" => shore.soaked(),
        "drowning" => shore.drowning() as f32 / 1_000.0,
        "wounded" => shore.wounded(),
        "pace" => shore.pace() as f32 / 100.0,
        "over" => shore.outcome().is_some(),
        "cause" => cause,
    }
}

fn millimetres(v: Vector2) -> Vec2 {
    Vec2 {
        x: (v.x * 1_000.0) as i32,
        y: (v.y * 1_000.0) as i32,
    }
}

fn metres(v: Vec2) -> Vector2 {
    Vector2::new(v.x as f32, v.y as f32) / 1_000.0
}
