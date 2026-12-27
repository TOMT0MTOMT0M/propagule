//! Où dessiner un ami à cet instant (spec 038, règle 21) : ses places arrivent vingt fois par
//! seconde, en retard et irrégulièrement ; l'image les demande soixante fois.
//!
//! On le montre [`DELAY`] en arrière, entre deux places connues, sur les dates de son émetteur et
//! non sur les heures d'arrivée : le désordre du réseau ne se voit pas. Une réapparition ne
//! s'interpole pas. Aucune horloge ici : l'appelant donne le temps, le même qu'à `update`.

use std::collections::{BTreeMap, VecDeque};
use std::f64::consts::TAU;
use std::time::Duration;

use core_sim::planet::{grid::unroll, WIDTH_MM};
use protocol::party::{BodyPlace, PlaceReport};

use crate::party::{distance_mm, PartyEvent, SLACK_MM, TOP_SPEED_MM_S};

/// Retard de l'affichage sur la place la plus vite arrivée. Deux places et demie : une perte isolée
/// ne se voit pas.
pub const DELAY: Duration = Duration::from_millis(120);
/// Sans place nouvelle, le corps continue sur sa lancée pendant ce temps, en ms, puis s'arrête.
const COAST_MS: f64 = 100.0;
/// Durée sur laquelle on cherche le trajet le plus rapide : une route qui s'allonge est suivie.
const LAG_WINDOW: Duration = Duration::from_secs(3);
/// L'affichage rattrape un changement de retard en allant au plus de tant plus vite ou plus
/// lentement ; au-delà de `MAX_DRIFT_MS`, il saute.
const CATCH_UP: f64 = 0.1;
const MAX_DRIFT_MS: f64 = 500.0;
/// Après un trou, l'écart entre l'ami montré et l'ami réel se referme en tant de ms, sans bond.
const MEND_MS: f64 = 250.0;
/// Trou entre deux dates au-delà duquel rien ne relie les deux places.
const MAX_GAP_MS: i64 = 10_000;
/// Places gardées pour un jeu qui ne les demande pas : trois secondes.
const MAX_SAMPLES: usize = 64;

#[derive(Clone, Copy, Debug)]
struct Sample {
    /// Horloge de l'émetteur, en ms, sans retour à zéro.
    at: i64,
    place: BodyPlace,
    /// Il est apparu là : rien ne mène de la place d'avant à celle-ci.
    leap: bool,
}

/// Un ami tel qu'on le dessine.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Shown {
    pub place: BodyPlace,
    /// Croît quand il apparaît ailleurs d'un coup : y poser le corps, sans l'y faire marcher.
    pub leaps: u32,
}

/// Le trajet d'un ami.
#[derive(Clone, Debug, Default)]
pub struct Follower {
    /// La première est la dernière dépassée par l'affichage.
    samples: VecDeque<Sample>,
    /// Heure d'arrivée moins date d'émission, en ms, sur [`LAG_WINDOW`].
    lags: VecDeque<(Duration, f64)>,
    /// Où en est l'affichage : notre temps, et la date montrée.
    clock: Option<(Duration, f64)>,
    leaps: u32,
    /// Ce qui a été montré la dernière fois ; vrai si aucune place ne le menait plus loin.
    last: Option<(Shown, bool)>,
    /// Écart à refermer depuis cet instant : est, sud et hauteur, en mm.
    slip: Option<(Duration, [f64; 3])>,
}

fn millis(time: Duration) -> f64 {
    time.as_secs_f64() * 1_000.0
}

impl Follower {
    /// Une place lue à `now`. `leap` : l'ami a réapparu là.
    pub fn hear(&mut self, report: &PlaceReport, leap: bool, now: Duration) {
        let (at, far) = match self.samples.back() {
            None => (i64::from(report.at_ms), false),
            Some(last) => {
                // Les dates tiennent sur 32 bits et reviennent à zéro.
                let gap = i64::from(report.at_ms.wrapping_sub(last.at as u32) as i32);
                if gap <= 0 {
                    return;
                }
                // L'annonce d'une réapparition a pu se perdre : la distance la trahit.
                let reach = i64::from(SLACK_MM) + i64::from(TOP_SPEED_MM_S) * gap / 1_000;
                let far = distance_mm(last.place, report.place) > reach as u64;
                (last.at + gap, far || gap > MAX_GAP_MS)
            }
        };
        if self.samples.len() == MAX_SAMPLES {
            self.pass();
        }
        self.samples.push_back(Sample {
            at,
            place: report.place,
            leap: leap || far,
        });
        self.lags.push_back((now, millis(now) - at as f64));
        let old = |&(heard, _): &(Duration, f64)| now.saturating_sub(heard) > LAG_WINDOW;
        while self.lags.front().is_some_and(old) {
            self.lags.pop_front();
        }
    }

    /// Où le dessiner à `now`, qui doit croître ; `None` avant sa première place.
    pub fn show(&mut self, now: Duration) -> Option<Shown> {
        let (time, jumped) = self.advance(now)?;
        while self.samples.get(1).is_some_and(|s| s.at as f64 <= time) {
            self.pass();
        }
        let from = self.samples.front()?;
        let since = (time - from.at as f64).max(0.0);
        let place = match self.samples.get(1) {
            Some(to) if to.leap => from.place,
            Some(to) => blend(&from.place, &to.place, since / (to.at - from.at) as f64),
            None => coast(&from.place, since.min(COAST_MS) / 1_000.0),
        };
        let starved = self.samples.len() < 2;
        let place = self.mend(place, jumped, starved, now);
        let shown = Shown {
            place,
            leaps: self.leaps,
        };
        self.last = Some((shown, starved));
        Some(shown)
    }

    /// Repart d'où l'ami était montré quand les places reviennent après un trou, ou que la date
    /// montrée a sauté ; plus loin que l'écart pardonné, il réapparaît.
    fn mend(&mut self, place: BodyPlace, jumped: bool, starved: bool, now: Duration) -> BodyPlace {
        let Some((last, was_starved)) = self.last else {
            return place;
        };
        if last.leaps != self.leaps {
            self.slip = None;
        } else if jumped || (was_starved && !starved) {
            if distance_mm(last.place, place) > SLACK_MM.into() {
                self.leaps += 1;
                self.slip = None;
            } else {
                let gap = |to: i32, from: i32| f64::from(to) - f64::from(from);
                let east = unroll(i64::from(last.place.x) - i64::from(place.x)) as f64;
                let south = gap(last.place.y, place.y);
                let up = gap(last.place.height, place.height);
                self.slip = Some((now, [east, south, up]));
            }
        }
        let Some((since, slip)) = self.slip else {
            return place;
        };
        let left = 1.0 - millis(now.saturating_sub(since)) / MEND_MS;
        if left <= 0.0 {
            self.slip = None;
            return place;
        }
        let [east, south, up] = slip.map(|gap| (gap * left).round() as i32);
        BodyPlace {
            x: (i64::from(place.x) + i64::from(east)).rem_euclid(WIDTH_MM.into()) as i32,
            y: place.y.saturating_add(south),
            height: place.height.saturating_add(up),
            ..place
        }
    }

    /// L'affichage dépasse la plus vieille place.
    fn pass(&mut self) {
        self.samples.pop_front();
        self.leaps += u32::from(self.samples.front().is_some_and(|s| s.leap));
    }

    /// Avance la date montrée jusqu'à `now`, sans à-coup ; vrai si elle a dû sauter.
    fn advance(&mut self, now: Duration) -> Option<(f64, bool)> {
        let lags = self.lags.iter().map(|&(_, lag)| lag);
        let wanted = millis(now) - lags.reduce(f64::min)? - millis(DELAY);
        let (time, jumped) = match self.clock {
            None => (wanted, false),
            Some((before, shown)) => {
                let elapsed = millis(now.saturating_sub(before));
                let drift = wanted - shown - elapsed;
                if drift.abs() > MAX_DRIFT_MS {
                    (wanted, true)
                } else {
                    let most = CATCH_UP * elapsed;
                    (shown + elapsed + drift.clamp(-most, most), false)
                }
            }
        };
        self.clock = Some((now, time));
        Some((time, jumped))
    }
}

/// Entre `a` (0) et `b` (1), par le plus court : autour du monde pour `x`, du tour pour les angles.
fn blend(a: &BodyPlace, b: &BodyPlace, share: f64) -> BodyPlace {
    let part = |gap: i64| (gap as f64 * share).round() as i64;
    let mix = |a: i32, b: i32| (i64::from(a) + part(i64::from(b) - i64::from(a))) as i32;
    let turn = |a: u16, b: u16| a.wrapping_add(part((b.wrapping_sub(a) as i16).into()) as u16);
    let east = part(unroll(i64::from(b.x) - i64::from(a.x)));
    BodyPlace {
        x: (i64::from(a.x) + east).rem_euclid(WIDTH_MM.into()) as i32,
        y: mix(a.y, b.y),
        height: mix(a.height, b.height),
        heading: turn(a.heading, b.heading),
        pitch: turn(a.pitch as u16, b.pitch as u16) as i16,
        bank: turn(a.bank as u16, b.bank as u16) as i16,
        speed: mix(a.speed, b.speed),
        rise: mix(a.rise, b.rise),
        turn: mix(a.turn, b.turn),
        signs: a.signs,
    }
}

/// `seconds` plus loin, sur sa lancée.
fn coast(from: &BodyPlace, seconds: f64) -> BodyPlace {
    let heading = f64::from(from.heading) / 65_536.0 * TAU;
    let run = f64::from(from.speed) * seconds;
    let (east, south) = (run * heading.sin(), run * heading.cos());
    let climb = f64::from(from.rise) * seconds;
    BodyPlace {
        x: (i64::from(from.x) + east.round() as i64).rem_euclid(WIDTH_MM.into()) as i32,
        y: from.y.saturating_add(south.round() as i32),
        height: from.height.saturating_add(climb.round() as i32),
        ..*from
    }
}

/// Tous les amis d'une partie, tenus à jour par ses événements.
#[derive(Clone, Debug, Default)]
pub struct Followers(BTreeMap<u32, Follower>);

impl Followers {
    /// À appeler pour chaque événement, avec le temps de l'`update` qui l'a produit.
    pub fn heed(&mut self, event: &PartyEvent, now: Duration) {
        match event {
            PartyEvent::Place { player, report } => {
                self.0.entry(*player).or_default().hear(report, false, now);
            }
            PartyEvent::Reappeared { player, report } => {
                self.0.entry(*player).or_default().hear(report, true, now);
            }
            PartyEvent::Left { player, .. } => {
                self.0.remove(player);
            }
            PartyEvent::Ended(_) => self.0.clear(),
            _ => {}
        }
    }

    /// Chaque ami dont on connaît une place, par numéro, là où le dessiner à `now`.
    pub fn show(&mut self, now: Duration) -> impl Iterator<Item = (u32, Shown)> + '_ {
        let friends = self.0.iter_mut();
        friends.filter_map(move |(&player, friend)| Some((player, friend.show(now)?)))
    }
}
