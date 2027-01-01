//! « La Donne » pour Godot (spec 012) : `core_sim::deal`, tirage par partie et par jour. Le pont ne
//! fait que convertir ; aucune règle ici. Les graines vont sur 64 bits de bout en bout : l'`int`
//! de Godot en porte les bits tels quels (une graine peut donc s'afficher négative).

use core_sim::deal::{Candidate, Candidates, DayDeal, Deal, Ground, Hunter, Watch, DEAL_VERSION};
use core_sim::shore::{Kind, Temper};
use core_sim::sites::site_key;
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct DealSim {
    base: Base<RefCounted>,
    deal: Option<Deal>,
    places: Candidates,
}

#[godot_api]
impl DealSim {
    /// Tire la Donne de la partie. `seed` : les 64 bits de la graine ; `site` : clé de
    /// `globe/sites.gd` ; `temper` (0 calme, 1 vive, 2 rude ; 1 par défaut) ; `welcome` : profil
    /// vierge. Rend faux si la clé de site est inconnue : il n'y a alors plus de Donne.
    #[func]
    fn draw(&mut self, seed: i64, site: GString, temper: i64, welcome: bool) -> bool {
        let (seed, temper) = (seed_in(seed), temper_of(temper));
        self.deal = Deal::draw(seed, &site.to_string(), temper, welcome);
        self.deal.is_some()
    }

    /// La partie, ou un dictionnaire vide avant `draw` : `version`, `seed`, `site` (clé), `temper`,
    /// `welcome`, `year` (0 sèche, 1 humide, 2 froide, 3 douce), `hunters` (dans l'ordre d'entrée :
    /// `kind` 0 Coureuse, 1 Affût, 2 Aplomb ; `body_seed` ; `watch` 0 jour, 1 crépuscule, 2 nuit,
    /// 3 aube ; `patience` en pour cent ; `ground` 0 berge, 1 fourré, 2 découvert, 3 hauteur ;
    /// `enters`, premier jour de chasse), `pack` (PackedInt32Array d'événements, voir `day`).
    #[func]
    fn describe(&self) -> VarDictionary {
        let Some(deal) = &self.deal else {
            return VarDictionary::new();
        };
        let mut hunters = Array::<VarDictionary>::new();
        for h in &deal.hunters {
            hunters.push(&vdict! {
                "kind" => h.kind as i64,
                "body_seed" => seed_out(h.body_seed),
                "watch" => h.watch as i64,
                "patience" => i64::from(h.patience),
                "ground" => h.ground as i64,
                "enters" => i64::from(h.enters),
            });
        }
        let pack: PackedInt32Array = deal.pack.iter().map(|e| *e as i32).collect();
        vdict! {
            "version" => i64::from(deal.version),
            "seed" => seed_out(deal.seed),
            "site" => site_key(deal.site).unwrap_or_default(),
            "temper" => deal.temper as i64,
            "welcome" => deal.welcome,
            "year" => deal.year as i64,
            "hunters" => &hunters,
            "pack" => &pack,
        }
    }

    /// Les places candidates du site, à redonner à chaque changement de site : `start` (Vector2i,
    /// x, z en décimètres), `pace` (int, dm/s ; 0 : course par défaut), et `plants0`, `plants1`,
    /// `plants2`, `mounds`, `foul`, `nests`, `springs`, `dens`, chacun un PackedInt32Array de
    /// triplets `x, z, atteignable` (décimètres ; 0 ou non). L'ordre des listes doit être stable.
    /// Une clé absente donne une liste vide ; un triplet incomplet est ignoré.
    #[func]
    fn set_places(&mut self, places: VarDictionary) {
        let list = |key: &str| {
            let value = places.get(key).unwrap_or_default();
            let flat = value.try_to::<PackedInt32Array>().unwrap_or_default();
            candidates(flat.as_slice())
        };
        let start = places.get("start").unwrap_or_default();
        let start = start.try_to::<Vector2i>().unwrap_or_default();
        let pace = places.get("pace").unwrap_or_default();
        let pace = pace.try_to::<i64>().unwrap_or(0);
        self.places = Candidates {
            start: [start.x, start.y],
            pace: pace.clamp(0, i64::from(i32::MAX)) as i32,
            plants: [list("plants0"), list("plants1"), list("plants2")],
            mounds: list("mounds"),
            foul: list("foul"),
            nests: list("nests"),
            springs: list("springs"),
            dens: list("dens"),
        };
    }

    /// La journée `day` (à partir de 1), ou un dictionnaire vide avant `draw` : `day`, `event` et
    /// `tomorrow` (0 aurore, 1 étoile filante, 2 pluie d'étoiles, 3 météorite, 4 halo,
    /// 5 arc-en-ciel, 6 brume épaisse, 7 nuit sans lune, 8 orage sec, 9 crue, 10 étiage,
    /// 11 floraison, 12 troupeau, 13 carcasse, 14 éclosion, 15 gel précoce, 16 éboulis),
    /// `weather` (`seed` ; `warmth`, à ajouter au climat, en dixièmes de degré ; `weights`,
    /// PackedInt32Array de 7 pour cent dans l'ordre de `weather/climate.gd`), les rangs retenus
    /// dans les listes de `set_places` (PackedInt32Array croissants : `plants0`, `plants1`,
    /// `plants2`, `mounds`, `foul`, `nests`, `springs`, `dens`), `safe_den` (rang du gîte garanti
    /// atteignable, -1 s'il n'y en a pas), `floors` (Array[bool] : nourriture, eau sûre, gîte).
    #[func]
    fn day(&self, day: i64) -> VarDictionary {
        let Some(today) = self.deal_day(day) else {
            return VarDictionary::new();
        };
        let ranks = |list: &[u32]| -> PackedInt32Array { list.iter().map(|i| *i as i32).collect() };
        let weights: PackedInt32Array = today.weather.weights.into_iter().collect();
        let weather = vdict! {
            "seed" => seed_out(today.weather.seed),
            "warmth" => i64::from(today.weather.warmth),
            "weights" => &weights,
        };
        let floors: Array<bool> = today.floors.into_iter().collect();
        let [plants0, plants1, plants2] = &today.plants;
        vdict! {
            "day" => i64::from(today.day),
            "event" => today.event as i64,
            "tomorrow" => today.tomorrow as i64,
            "weather" => &weather,
            "plants0" => &ranks(plants0),
            "plants1" => &ranks(plants1),
            "plants2" => &ranks(plants2),
            "mounds" => &ranks(&today.mounds),
            "foul" => &ranks(&today.foul),
            "nests" => &ranks(&today.nests),
            "springs" => &ranks(&today.springs),
            "dens" => &ranks(&today.dens),
            "safe_den" => today.safe_den.map_or(-1, i64::from),
            "floors" => &floors,
        }
    }

    /// Empreinte stable de la Donne (64 bits), 0 avant `draw`.
    #[func]
    fn fingerprint(&self) -> i64 {
        self.deal.as_ref().map_or(0, |d| seed_out(d.fingerprint()))
    }

    /// Empreinte stable de la journée avec les places données, 0 avant `draw`.
    #[func]
    fn day_fingerprint(&self, day: i64) -> i64 {
        self.deal_day(day).map_or(0, |d| seed_out(d.fingerprint()))
    }

    /// Version des tirages (`DEAL_VERSION`), à garder dans la sauvegarde.
    #[func]
    fn version() -> i64 {
        i64::from(DEAL_VERSION)
    }
}

impl DealSim {
    fn deal_day(&self, day: i64) -> Option<DayDeal> {
        let day = day.clamp(0, i64::from(u32::MAX)) as u32;
        self.deal.as_ref().map(|d| d.day(day, &self.places))
    }
}

/// Relit un chasseur tel que `describe` le donne. Rien si une clé manque, si un type est faux ou
/// si un code est inconnu.
pub(crate) fn hunter_in(dict: &VarDictionary) -> Option<Hunter> {
    let whole = |key: &str| dict.get(key)?.try_to::<i64>().ok();
    hunter_of(
        [whole("kind")?, whole("watch")?, whole("ground")?],
        whole("body_seed")?,
        whole("patience")?,
        whole("enters")?,
    )
}

/// `codes` : genre, heures, terrain.
fn hunter_of(codes: [i64; 3], body_seed: i64, patience: i64, enters: i64) -> Option<Hunter> {
    let [kind, watch, ground] = codes;
    Some(Hunter {
        kind: kind_of(kind)?,
        body_seed: seed_in(body_seed),
        watch: *Watch::ALL.get(usize::try_from(watch).ok()?)?,
        patience: i32::try_from(patience).ok()?,
        ground: *Ground::ALL.get(usize::try_from(ground).ok()?)?,
        enters: u32::try_from(enters).ok()?,
    })
}

pub(crate) fn kind_of(kind: i64) -> Option<Kind> {
    match kind {
        0 => Some(Kind::Runner),
        1 => Some(Kind::Ambush),
        2 => Some(Kind::Sky),
        _ => None,
    }
}

/// Les mêmes 64 bits, sans perte.
fn seed_in(seed: i64) -> u64 {
    seed as u64
}

fn seed_out(seed: u64) -> i64 {
    seed as i64
}

/// L'allure que le joueur a choisie, lue ici pour tout le pont : 0 calme, 1 vive, 2 rude. Tout autre
/// nombre est Vive.
pub(crate) fn temper_of(temper: i64) -> Temper {
    match temper {
        0 => Temper::Calm,
        2 => Temper::Harsh,
        _ => Temper::Brisk,
    }
}

/// Triplets `x, z, atteignable`.
fn candidates(flat: &[i32]) -> Vec<Candidate> {
    let (triplets, _) = flat.as_chunks::<3>();
    triplets
        .iter()
        .map(|t| Candidate {
            at: [t[0], t[1]],
            reachable: t[2] != 0,
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn large_seeds_cross_the_bridge_whole() {
        for seed in [(1_u64 << 53) + 1, u64::MAX - 2] {
            assert_eq!(seed_in(seed_out(seed)), seed);
            let draw = || {
                let seed = seed_in(seed_out(seed));
                Deal::draw(seed, "low_streets", temper_of(1), false).unwrap()
            };
            assert_eq!(draw().seed, seed);
            assert_eq!(draw().fingerprint(), draw().fingerprint());
        }
    }

    #[test]
    fn an_unknown_temper_is_brisk() {
        assert_eq!(
            [0, 1, 2].map(temper_of),
            [Temper::Calm, Temper::Brisk, Temper::Harsh]
        );
        for wild in [-1, 3, 256, 1 << 32, i64::MIN, i64::MAX] {
            assert_eq!(temper_of(wild), Temper::default());
        }
        assert_eq!(Temper::default(), Temper::Brisk);
    }

    #[test]
    fn drawn_hunters_read_back_and_unknown_codes_are_refused() {
        let deal = Deal::draw(7, "low_streets", Temper::Brisk, false).unwrap();
        for h in &deal.hunters {
            let codes = [h.kind as i64, h.watch as i64, h.ground as i64];
            let patience = i64::from(h.patience);
            let enters = i64::from(h.enters);
            let read = hunter_of(codes, seed_out(h.body_seed), patience, enters);
            assert_eq!(read, Some(*h));
        }
        for codes in [[3, 0, 0], [0, 4, 0], [0, 0, -1]] {
            assert_eq!(hunter_of(codes, 1, 100, 1), None);
        }
        assert_eq!(hunter_of([0, 0, 0], 1, 100, -1), None);
    }

    #[test]
    fn places_are_read_by_triplets() {
        let read = candidates(&[10, -20, 1, 30, 40, 0, 99]);
        let expected = [([10, -20], true), ([30, 40], false)];
        assert_eq!(read.len(), expected.len());
        for (c, (at, reachable)) in read.iter().zip(expected) {
            assert_eq!((c.at, c.reachable), (at, reachable));
        }
    }
}
