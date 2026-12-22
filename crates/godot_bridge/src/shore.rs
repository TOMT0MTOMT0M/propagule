//! « La première nuit » pour Godot : `core_sim::shore` à pas fixe. Godot dit où sont les corps
//! (en mètres), lit l'état et l'affiche ; aucune règle de son côté.

use core_sim::deal::Event;
use core_sim::shore::{
    speed_bounds, Build, Cast, Kind, Phase, Senses, Shore, ShoreConfig, ShoreEvent, Sighting,
    Temper, CARRION, DAWN, DUSK, EGGS, FULL, NIGHT, STOOP,
};
use core_sim::{Vec2, TICK_HZ};
use godot::builtin::AnyArray;
use godot::prelude::*;

use crate::creature::senses_in;
use crate::deal::{hunter_in, kind_of};

/// Pas joués au plus en un appel : après un gel, le jeu reprend au lieu de rattraper.
const MAX_STEPS: u32 = 10;

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct ShoreSim {
    base: Base<RefCounted>,
    shore: Option<Shore>,
    backlog: f64,
    /// Chute et bond vus entre deux pas de la règle : ils comptent une fois, au pas suivant.
    fall: i32,
    leapt: bool,
    /// Nourriture à portée que le régime refusait au dernier `tick`.
    refused: Option<u8>,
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
    const DUG: i64 = 18;
    /// `detail` de `ATE` après les plantes (0 à 2).
    #[constant]
    const FOOD_EGGS: i64 = EGGS as i64;
    #[constant]
    const FOOD_CARRION: i64 = CARRION as i64;

    /// `place` : `seed`, `den`, `lair` (Vector2 x, z en mètres), `plants` (positions), `kinds`
    /// (sortes 0 à 2), `cold` (rigueur en pour cent). Facultatifs : `day` (à partir de 1), `temper`
    /// (0 calme, 1 vive, 2 rude ; 1 par défaut), `walk` et `cruise` (m/s), `safe_fall` (m), `dig`
    /// (m/s), `pools` (cachettes de l'Affût le long de l'eau), `foul` (Vector3 x, z, rayon),
    /// `open_sky` (l'Aplomb est affiché),
    /// `mounds` (mottes à creuser), `mercy` (première mort encore offerte), `hardy` (résiste aux
    /// maladies). `saved` : octets de `save()`, ou vide. Rend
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
        let spots = |key: &str| -> Vec<Vec2> {
            let value = place.get(key).unwrap_or_default();
            let list = value.try_to::<PackedVector2Array>().unwrap_or_default();
            list.as_slice().iter().map(|p| millimetres(*p)).collect()
        };
        let length = |key: &str| {
            let value = place.get(key).unwrap_or_default();
            (value.try_to::<f64>().unwrap_or(0.0) * 1_000.0) as i32
        };
        let flag = |key: &str| {
            let value = place.get(key).unwrap_or_default();
            value.try_to::<bool>().unwrap_or(false)
        };
        let foul = place.get("foul").unwrap_or_default();
        let foul = foul.try_to::<PackedVector3Array>().unwrap_or_default();
        let kinds = place.get("kinds").unwrap_or_default();
        let kinds = kinds.try_to::<PackedByteArray>().unwrap_or_default();
        let pairs = plants.as_slice().iter().zip(kinds.as_slice());
        let config = ShoreConfig {
            seed: whole("seed", 1) as u64,
            den: at("den"),
            lair: at("lair"),
            plants: pairs.map(|(p, k)| (millimetres(*p), *k)).collect(),
            cold: whole("cold", 100).clamp(0, 1_000) as i32,
            day: whole("day", 1).clamp(1, 100_000) as u32,
            temper: match whole("temper", 1) {
                0 => Temper::Calm,
                2 => Temper::Harsh,
                _ => Temper::Brisk,
            },
            walk: length("walk"),
            cruise: length("cruise"),
            safe_fall: length("safe_fall"),
            dig: length("dig"),
            pools: spots("pools"),
            foul: (foul.as_slice().iter())
                .map(|p| (millimetres(Vector2::new(p.x, p.y)), (p.z * 1_000.0) as i32))
                .collect(),
            open_sky: flag("open_sky"),
            mounds: spots("mounds"),
            mercy: flag("mercy"),
            hardy: flag("hardy"),
        };
        self.backlog = 0.0;
        (self.fall, self.leapt) = (0, false);
        self.refused = None;
        let old = Shore::load(config.clone(), saved.as_slice());
        let sound = saved.is_empty() || old.is_some();
        self.shore = Some(old.unwrap_or_else(|| Shore::new(config)));
        sound
    }

    /// Les chasseurs tirés par la Donne, à redonner après chaque `begin` (reprise comprise : ils
    /// ne sont pas sauvegardés). Clés, toutes attendues : `hunters` (comme
    /// `DealSim.describe()["hunters"]`), `drawn_ambush`, `drawn_sky` (l'affichage sait les
    /// montrer), `ground_bank`, `ground_thicket`, `ground_open`, `ground_height`
    /// (PackedVector2Array, x et z en mètres ; vide : sans préférence), `gentle` (accueil ou
    /// Calme), `event` (code de `DealSim.day`, -1 si aucun). Rend faux, sans toucher à la rive,
    /// s'il n'y a pas de partie ou si le dictionnaire est mal formé.
    #[func]
    fn set_cast(&mut self, cast: VarDictionary) -> bool {
        let Some((shore, cast)) = self.shore.as_mut().zip(cast_in(&cast)) else {
            return false;
        };
        shore.set_cast(cast);
        true
    }

    /// Le corps composé, à redonner juste après chaque `begin` (il n'est pas sauvegardé). Clés,
    /// toutes attendues : `senses` (la forme de `capabilities.senses`, après `TrameSim.sharpen`),
    /// `upkeep` (faim en plus, % entier de `TrameSim.upkeep`), `nests` et `carrion`
    /// (PackedVector2Array, x et z en mètres). Rend faux, sans toucher à la rive, s'il n'y a pas
    /// de partie ou si le dictionnaire est mal formé. Sans cet appel, la rive ne change pas.
    #[func]
    fn set_build(&mut self, build: VarDictionary) -> bool {
        let Some((shore, build)) = self.shore.as_mut().zip(build_in(&build)) else {
            return false;
        };
        shore.set_build(build);
        true
    }

    /// À appeler avant chaque `tick` : `heading` (x, z ; la longueur ne compte pas, zéro garde le
    /// cap précédent) et `grass` (hauteur de l'herbe autour du corps, en m).
    #[func]
    fn look(&mut self, heading: Vector2, grass: f64) {
        if let Some(shore) = &mut self.shore {
            // Normé avant la conversion : un vecteur court ne doit pas être tronqué à zéro.
            let heading = millimetres(heading.try_normalized().unwrap_or_default());
            shore.look(heading, (grass * 1_000.0) as i32);
        }
    }

    /// Chasseurs signalés en ce moment (aucun sans corps composé) : `by` (0 Coureuse, 1 Affût,
    /// 2 Aplomb), `how` (1 vu, 2 entendu, 3 averti), `toward` (Vector2 x, z unitaire, du joueur
    /// vers lui), `gap` (m, au sol), `lost` (s depuis qu'il n'est plus ni vu ni entendu).
    #[func]
    fn sightings(&self) -> Array<VarDictionary> {
        let shore = self.shore.iter();
        shore
            .flat_map(|s| s.sightings().iter().flatten())
            .map(sighting_dictionary)
            .collect()
    }

    /// Chasseurs aperçus, entendus ou annoncés depuis le dernier appel, une fois par rencontre.
    /// Mêmes clés que `sightings`.
    #[func]
    fn drain_sightings(&mut self) -> Array<VarDictionary> {
        let fresh = self.shore.as_mut().map(Shore::drain_sightings);
        fresh.iter().flatten().map(sighting_dictionary).collect()
    }

    /// Distance d'où se repèrent nourriture et gîte, en part de celle de l'affichage (1 sans
    /// corps composé). 0 sans partie.
    #[func]
    fn spotting(&self) -> f64 {
        (self.shore.as_ref()).map_or(0.0, |s| f64::from(s.spotting()) / 100.0)
    }

    /// Champ de vision en ce moment, en radians, centré sur le cap (tour complet sans corps
    /// composé). 0 sans partie.
    #[func]
    fn field(&self) -> f64 {
        (self.shore.as_ref()).map_or(0.0, |s| f64::from(s.field()).to_radians())
    }

    /// D'où ce chasseur (0 Coureuse, 1 Affût, 2 Aplomb) se voit à cette heure, en m. 0 sans
    /// partie ou pour un genre inconnu.
    #[func]
    fn sight(&self, kind: i64) -> f64 {
        let known = self.shore.as_ref().zip(kind_of(kind));
        known.map_or(0.0, |(s, k)| f64::from(s.sight(k)) / 1_000.0)
    }

    /// Réserves de départ en plus, en % d'une réserve pleine (`TrameSim.spare`). À appeler juste
    /// après le `begin` d'une partie neuve ; sans effet passé le premier matin.
    #[func]
    fn stock(&mut self, spare: i64) {
        if let Some(shore) = &mut self.shore {
            shore.stock(i32::try_from(spare).unwrap_or(0));
        }
    }

    /// Écart du plan d'eau aujourd'hui, en m : la crue le monte (+0,3), l'étiage le baisse
    /// (-0,3). L'affichage déplace l'eau d'autant. 0 sans partie ou sans événement.
    #[func]
    fn water_shift(&self) -> f64 {
        (self.shore.as_ref()).map_or(0.0, |s| f64::from(s.water_shift()) / 1_000.0)
    }

    /// Vrai pendant qu'un troupeau passe : il couvre les bruits et détourne les chasseurs.
    #[func]
    fn herd_passing(&self) -> bool {
        self.shore.as_ref().is_some_and(Shore::herd_passing)
    }

    /// Portée de la bouche autour du corps, en m. 0 sans partie.
    #[func]
    fn mouth_reach(&self) -> f64 {
        (self.shore.as_ref()).map_or(0.0, |s| f64::from(s.mouth_reach()) / 1_000.0)
    }

    /// Vitesse à manger, en part de l'ordinaire. 0 sans partie.
    #[func]
    fn bite_pace(&self) -> f64 {
        (self.shore.as_ref()).map_or(0.0, |s| f64::from(s.bite_pace()) / 100.0)
    }

    /// Bouchées pour vider une plante. 0 sans partie.
    #[func]
    fn bites_per_plant(&self) -> i64 {
        (self.shore.as_ref()).map_or(0, |s| s.bites_per_plant().into())
    }

    /// Bouchées prises, par rang : `nests` et `carrion` (PackedByteArray), dans l'ordre de
    /// `set_build`. Un nid est vide à `bites_per_plant()`, une charogne à quatre fois plus.
    /// Tableaux vides sans corps composé.
    #[func]
    fn picked(&self) -> VarDictionary {
        let [nests, carrion] = (self.shore.as_ref()).map_or([[].as_slice(); 2], Shore::picked);
        vdict! {
            "nests" => &PackedByteArray::from(nests),
            "carrion" => &PackedByteArray::from(carrion),
        }
    }

    /// Nourriture à portée au dernier `tick` que ce régime refuse : `FOOD_EGGS`, `FOOD_CARRION`,
    /// ou -1.
    #[func]
    fn refused(&self) -> i64 {
        self.refused.map_or(-1, i64::from)
    }

    /// Pointes admises pour le corps d'un chasseur (0 Coureuse, 1 Affût, 2 Aplomb) selon celle
    /// du joueur : (la plus basse, la plus haute), en m/s. Zéro si le genre est inconnu.
    #[func]
    fn speed_bounds(kind: i64, player_top: f64) -> Vector2 {
        let Some(kind) = kind_of(kind) else {
            return Vector2::ZERO;
        };
        let (low, high) = speed_bounds(kind, (player_top * 1_000.0) as i32);
        Vector2::new(low as f32, high as f32) / 1_000.0
    }

    /// Avance avec les places d'aujourd'hui : `player`, `hunter` (x, z en mètres), `speed` et
    /// `depth` (m), et les drapeaux `running`, `airborne`, `crouching`, `swimming`, `winded`,
    /// `at_water`, `acting`, `raining`, `hunter_winded`, `flying`, et `bank` (x, z : où guetter).
    /// Et : `altitude` (m), `cover` (sous un toit de feuilles ou de pierre), `under`, `fall` (m, voir
    /// `CreatureBody.take_fall`), `leapt`, `warmth` (°C), `sun` (0 à 1).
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
        self.fall = self.fall.max(metres("fall"));
        self.leapt |= flag("leapt");
        let mut s = Senses {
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
            altitude: metres("altitude"),
            cover: flag("cover"),
            under: flag("under"),
            fall: self.fall,
            leapt: self.leapt,
            warmth: metres("warmth") / 100,
            sun: metres("sun"),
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
            (s.fall, s.leapt) = (0, false);
            (self.fall, self.leapt) = (0, false);
        }
        self.backlog = self.backlog.min(1.0);
        self.refused = shore.refused(&s);
        let mut state = describe(shore);
        state.set("target", shore.target(&s) as i64);
        state.set("gait", shore.gait(&s) as i64);
        state.set("noise", shore.noise(&s) as f32 / 1_000.0);
        state.set("foul", shore.foul_at(&s));
        state
    }

    /// `hunger`, `thirst`, `heat` (0 à 1), `hour` (0 au départ, 1 au crépuscule, 2 à la nuit, 3 à
    /// l'aube), `night_left` (s), `mood` de la chasseuse (0 rôde, 1 flaire, 2 suit, 3 avertit,
    /// 4 charge, 5 renonce), `goal`, `sheltered`, `resting`, `wet`, `wounded`, `pace` (0 à 1),
    /// `over`, `cause` (-1, 0 chasseuse, 1 faim, 2 soif, 3 froid, 4 noyade, 5 Affût, 6 Aplomb,
    /// 7 chute, 8 chaleur, 9 maladie). `stew` (échauffement, 0 à 1), `sick`, `illness` (0 à 1),
    /// `unwashed`, `digging` (0 à 1), `pressing` (menaces à la fois), `fierce` (part de sa pointe que
    /// la Coureuse engage), `mercy`, et `beasts` (Affût, puis Aplomb) : `phase` (0 absent, 1 guette,
    /// 2 avertit, 3 frappe, 4 repart), `at`, `height`, `aim`, `from`, `since` (s), `share` (part de
    /// l'annonce ou du coup, 0 à 1). `awake` (Array[bool] : Coureuse, Affût, Aplomb ; éveillés à
    /// cette heure), `hunter_eager` (la Coureuse rôde loin : la faire venir au trot). `tick` ajoute `target`, `gait` (0 arrêt, 1 pas, 2 trot,
    /// 3 course), `noise` (m) et `foul` (l'eau d'ici est croupie).
    #[func]
    fn state(&self) -> VarDictionary {
        self.shore
            .as_ref()
            .map_or_else(VarDictionary::new, describe)
    }

    /// Événements depuis le dernier appel : `type` (constantes), et `detail` : sorte de
    /// plante, cause, source du mal, ou chasseur (0 Coureuse, 1 Affût, 2 Aplomb).
    #[func]
    fn events(&mut self) -> Array<VarDictionary> {
        let events = self.shore.as_mut().map(Shore::drain_events);
        let mut out = Array::new();
        for event in events.into_iter().flatten() {
            let (code, detail) = match event {
                ShoreEvent::Ate { kind } => (Self::ATE, i64::from(kind)),
                ShoreEvent::Drank => (Self::DRANK, 0),
                ShoreEvent::Warned { by } => (Self::WARNED, by as i64),
                ShoreEvent::Charged { by } => (Self::CHARGED, by as i64),
                ShoreEvent::Escaped { by } => (Self::ESCAPED, by as i64),
                ShoreEvent::Bitten { by } => (Self::BITTEN, by as i64),
                ShoreEvent::Dusk => (Self::DUSK, 0),
                ShoreEvent::Night => (Self::NIGHT, 0),
                ShoreEvent::Sheltered => (Self::SHELTERED, 0),
                ShoreEvent::Died { cause } => (Self::DIED, cause as i64),
                ShoreEvent::Dawn => (Self::DAWN, 0),
                ShoreEvent::Spared { cause } => (Self::SPARED, cause as i64),
                ShoreEvent::Fell => (Self::FELL, 0),
                ShoreEvent::Scorched => (Self::SCORCHED, 0),
                ShoreEvent::Foul => (Self::FOUL, 0),
                ShoreEvent::Sickened { from } => (Self::SICKENED, from as i64),
                ShoreEvent::Cured => (Self::CURED, 0),
                ShoreEvent::Washed => (Self::WASHED, 0),
                ShoreEvent::Dug => (Self::DUG, 0),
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

    /// Mottes déjà creusées, par rang.
    #[func]
    fn dug(&self) -> PackedInt32Array {
        let shore = self.shore.iter();
        shore
            .flat_map(|s| s.dug().iter().enumerate())
            .filter(|(_, dug)| **dug)
            .map(|(i, _)| i as i32)
            .collect()
    }

    /// Ce que cette vie a demandé au corps, dans une unité commune, pour `CreatureBody.litter`.
    #[func]
    fn habits(&self) -> VarDictionary {
        let t = self.shore.as_ref().map(Shore::tally).unwrap_or_default();
        // Nager et bondir occupent moins longtemps que courir : ils comptent plus.
        vdict! {
            "run" => i64::from(t.ran),
            "swim" => i64::from(t.swam) * 2,
            "jump" => i64::from(t.leaps) * 3 * i64::from(TICK_HZ),
            "fly" => i64::from(t.flew),
        }
    }

    /// Dernière place du joueur (x, z en mètres), pour une reprise ; `INF` si inconnue.
    #[func]
    fn last_place(&self) -> Vector2 {
        let place = self.shore.as_ref().and_then(Shore::place);
        place.map_or(Vector2::INF, metres)
    }

    /// Chiffres du bilan : `bites`, `drinks`, `wounds`, `escapes`, `deaths`, `distance` (m),
    /// `falls`, `cures`, `dug`.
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
            "falls" => i64::from(t.falls),
            "cures" => i64::from(t.cures),
            "dug" => i64::from(t.dug),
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
    let mut beasts = Array::<VarDictionary>::new();
    for b in shore.beasts() {
        let whole = match b.phase {
            Phase::Warn if b.kind == Kind::Sky => shore.pressure().warning + 12,
            Phase::Warn => shore.pressure().warning,
            _ => STOOP,
        };
        beasts.push(&vdict! {
            "phase" => b.phase as i64,
            "at" => metres(b.at),
            "height" => b.height as f32 / 1_000.0,
            "aim" => metres(b.aim),
            "from" => metres(b.from),
            "since" => b.time as f32 / TICK_HZ as f32,
            "share" => (b.time as f32 / whole as f32).min(1.0),
        });
    }
    let cause = shore.outcome().flatten().map_or(-1, |c| c as i64);
    let awake: Array<bool> = [Kind::Runner, Kind::Ambush, Kind::Sky]
        .into_iter()
        .map(|kind| shore.awake(kind))
        .collect();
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
        "stew" => shore.stew() as f32 / 1_000.0,
        "sick" => shore.sick(),
        "illness" => shore.illness() as f32 / 1_000.0,
        "unwashed" => shore.unwashed(),
        "digging" => shore.digging() as f32 / 1_000.0,
        "pressing" => i64::from(shore.pressing()),
        "fierce" => shore.pressure().fierce as f32 / 100.0,
        "mercy" => shore.mercy(),
        "beasts" => &beasts,
        "awake" => &awake,
        "hunter_eager" => shore.hunter_eager(),
    }
}

/// Le dictionnaire de `set_build`, converti en entier ou pas du tout.
fn build_in(dict: &VarDictionary) -> Option<Build> {
    let spots = |key: &str| -> Option<Vec<Vec2>> {
        let list = dict.get(key)?.try_to::<PackedVector2Array>().ok()?;
        Some(list.as_slice().iter().map(|p| millimetres(*p)).collect())
    };
    let senses = dict.get("senses")?.try_to::<VarDictionary>().ok()?;
    let upkeep = dict.get("upkeep")?.try_to::<i64>().ok()?;
    Some(Build {
        senses: senses_in(&senses)?,
        upkeep: i32::try_from(upkeep).ok().filter(|u| *u >= 0)?,
        nests: spots("nests")?,
        carrion: spots("carrion")?,
    })
}

fn sighting_dictionary(s: &Sighting) -> VarDictionary {
    vdict! {
        "by" => s.by as i64,
        "how" => s.how as i64,
        // Longueur 1 000 dans la règle : en « mètres », un vecteur unitaire.
        "toward" => metres(s.toward),
        "gap" => s.gap as f32 / 1_000.0,
        "lost" => s.lost as f32 / TICK_HZ as f32,
    }
}

/// Le dictionnaire de `set_cast`, converti en entier ou pas du tout.
fn cast_in(dict: &VarDictionary) -> Option<Cast> {
    let flag = |key: &str| dict.get(key)?.try_to::<bool>().ok();
    let spots = |key: &str| -> Option<Vec<Vec2>> {
        let list = dict.get(key)?.try_to::<PackedVector2Array>().ok()?;
        Some(list.as_slice().iter().map(|p| millimetres(*p)).collect())
    };
    // Tableau typé (`describe`) ou non.
    let list = dict.get("hunters")?.try_to::<AnyArray>().ok()?;
    let hunters = list
        .iter_shared()
        .map(|h| hunter_in(&h.try_to::<VarDictionary>().ok()?))
        .collect::<Option<Vec<_>>>()?;
    let event = match dict.get("event")?.try_to::<i64>().ok()? {
        -1 => None,
        code => Some(*Event::ALL.get(usize::try_from(code).ok()?)?),
    };
    Some(Cast {
        hunters,
        drawn: [flag("drawn_ambush")?, flag("drawn_sky")?],
        // Dans l'ordre des codes de `Ground`.
        grounds: [
            spots("ground_bank")?,
            spots("ground_thicket")?,
            spots("ground_open")?,
            spots("ground_height")?,
        ],
        gentle: flag("gentle")?,
        event,
    })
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
