//! Suivre un ami (spec 038, règle 21) : retard, régularité, réapparitions, bord du monde.

use std::time::Duration;

use core_sim::planet::{grid::unroll, WIDTH_MM};
use protocol::party::{BodyPlace, PlaceReport};
use server::follow::{Follower, Shown};

const FRAME: Duration = Duration::from_nanos(16_666_667);
/// Vers l'est à 10 m/s : un quart de tour depuis +Z.
const EAST: BodyPlace = BodyPlace {
    x: 0,
    y: 16_000_000,
    height: 1_200,
    heading: 16_384,
    pitch: 0,
    bank: 0,
    speed: 10_000,
    rise: 0,
    turn: 0,
    signs: 0,
};
/// Un pas d'image de ce corps, en mm.
const STRIDE: i64 = 167;

/// Une place partie à `sent` ms, arrivée à `heard` ms.
struct Letter {
    sent: u32,
    heard: u64,
    place: BodyPlace,
    leap: bool,
}

/// Vingt places par seconde d'un corps qui court vers l'est depuis `start`, avec `lag(rang)` ms de
/// trajet, `None` pour une perte.
fn run(count: u32, start: i32, lag: impl Fn(u32) -> Option<u64>) -> Vec<Letter> {
    let letter = |i: u32| {
        let sent = i * 50;
        let x = (start + sent as i32 * 10).rem_euclid(WIDTH_MM);
        Some(Letter {
            sent,
            heard: u64::from(sent) + lag(i)?,
            place: BodyPlace { x, ..EAST },
            leap: false,
        })
    };
    (0..count).filter_map(letter).collect()
}

/// Ce qui se voit à chaque image pendant `millis`. L'horloge de l'émetteur commence à `origin`. Une
/// place arrivée après une plus récente est jetée, comme par la session.
fn watch(letters: &[Letter], origin: u32, millis: u64) -> Vec<(Duration, Shown)> {
    let mut friend = Follower::default();
    let mut seen = Vec::new();
    let mut waiting: Vec<&Letter> = letters.iter().collect();
    let mut latest = None;
    let mut now = Duration::ZERO;
    while now < Duration::from_millis(millis) {
        let (due, later) =
            (waiting.into_iter()).partition(|l| Duration::from_millis(l.heard) <= now);
        waiting = later;
        for letter in due {
            if latest.is_some_and(|sent| letter.sent <= sent) {
                continue;
            }
            latest = Some(letter.sent);
            let report = PlaceReport {
                seq: 1,
                at_ms: origin.wrapping_add(letter.sent),
                place: letter.place,
            };
            friend.hear(&report, letter.leap, now);
        }
        seen.extend(friend.show(now).map(|shown| (now, shown)));
        now += FRAME;
    }
    seen
}

/// Avancées vers l'est d'une image à la suivante, une fois le corps lancé.
fn strides(seen: &[(Duration, Shown)]) -> Vec<i64> {
    let x = |i: usize| i64::from(seen[i].1.place.x);
    (20..seen.len()).map(|i| unroll(x(i) - x(i - 1))).collect()
}

#[test]
fn a_steady_run_is_smooth_and_a_tenth_of_a_second_late() {
    // Trajet de 40 à 60 ms, une place perdue sur seize.
    let letters = run(200, 1_000_000, |i| {
        (i % 16 != 7).then_some(40 + u64::from(i * 7 % 21))
    });
    let seen = watch(&letters, 0, 9_000);
    for stride in strides(&seen) {
        assert!((stride - STRIDE).abs() <= 25, "{stride}");
    }
    for (now, shown) in &seen[60..] {
        // Âge de ce qui se voit, trajet compris, le plus rapide valant 40 ms.
        let age = now.as_millis() as i32 - (shown.place.x - 1_000_000) / 10;
        assert!((140..=190).contains(&age), "{age}");
        assert_eq!(shown.leaps, 0);
    }
}

#[test]
fn a_longer_route_is_followed_without_a_jolt() {
    let letters = run(300, 0, |i| Some(if i < 100 { 30 } else { 90 }));
    let seen = watch(&letters, 0, 14_000);
    for stride in strides(&seen) {
        assert!((stride - STRIDE).abs() <= 30, "{stride}");
    }
    let (now, last) = seen.last().unwrap();
    let age = now.as_millis() as i32 - last.place.x / 10;
    assert!((200..=220).contains(&age), "{age}");
}

#[test]
fn the_seam_of_the_world_and_of_the_clock_do_not_show() {
    let letters = run(60, WIDTH_MM - 10_000, |_| Some(20));
    let seen = watch(&letters, u32::MAX - 1_000, 2_900);
    for stride in strides(&seen) {
        assert!((stride - STRIDE).abs() <= 25, "{stride}");
    }
    let xs = seen.iter().map(|(_, shown)| shown.place.x);
    assert!(xs.clone().all(|x| (0..WIDTH_MM).contains(&x)));
    assert!(xs.clone().any(|x| x < 10_000) && xs.clone().any(|x| x > WIDTH_MM - 5_000));
    assert_eq!(seen.last().unwrap().1.leaps, 0);
}

#[test]
fn angles_turn_the_short_way() {
    let mut letters = run(4, 0, |_| Some(0));
    let headings = [65_000, 65_500, 464, 964];
    for (letter, heading) in letters.iter_mut().zip(headings) {
        letter.place.heading = heading;
        letter.place.bank = (heading as i16).wrapping_neg();
    }
    let seen = watch(&letters, 0, 270);
    for (_, shown) in &seen {
        let heading = shown.place.heading as i16;
        assert!((-536..=964).contains(&heading), "{heading}");
        assert!((i32::from(shown.place.bank) + i32::from(heading)).abs() <= 1);
    }
}

/// Le corps court, puis passe 400 m au sud à la trentième place.
fn leaping(told: bool) -> Vec<Letter> {
    let mut letters = run(60, 0, |_| Some(20));
    for letter in &mut letters[30..] {
        letter.place.y += 400_000;
    }
    letters[30].leap = told;
    letters
}

#[test]
fn a_reappearance_is_never_a_slide() {
    // Annoncée, ou devinée si l'annonce s'est perdue.
    for told in [true, false] {
        let seen = watch(&leaping(told), 0, 2_900);
        for (_, shown) in &seen {
            let south = shown.place.y - EAST.y;
            assert_eq!(south, 400_000 * shown.leaps as i32, "told: {told}");
        }
        assert_eq!(seen.last().unwrap().1.leaps, 1);
    }
    // Courte, seule l'annonce la distingue d'une course.
    let mut letters = leaping(true);
    for letter in &mut letters[30..] {
        letter.place.y -= 390_000;
    }
    let seen = watch(&letters, 0, 2_900);
    let souths = seen.iter().map(|(_, shown)| shown.place.y - EAST.y);
    assert!(souths.clone().all(|south| south == 0 || south == 10_000));
    assert_eq!(seen.last().unwrap().1.leaps, 1);
}

#[test]
fn a_silent_friend_coasts_a_little_then_waits() {
    let letters = run(20, 0, |_| Some(20));
    let seen = watch(&letters, 0, 5_000);
    let last = letters.last().unwrap().place.x;
    assert_eq!(seen.last().unwrap().1.place.x, last + 1_000);
    for stride in strides(&seen) {
        assert!((0..=STRIDE + 25).contains(&stride), "{stride}");
    }
}

#[test]
fn a_hitch_is_caught_up_without_a_bound() {
    // Son jeu se fige 400 ms : huit places manquent, puis il reprend 4 m plus loin.
    let letters = run(80, 0, |i| (!(30..38).contains(&i)).then_some(20));
    let seen = watch(&letters, 0, 3_900);
    for stride in strides(&seen) {
        assert!((0..=3 * STRIDE).contains(&stride), "{stride}");
    }
    let (now, last) = seen.last().unwrap();
    assert_eq!(last.leaps, 0);
    let age = now.as_millis() as i32 - last.place.x / 10;
    // Arrivée à 20 ms, lue à l'image d'après, à 33 ms : 153 ms avec le retard voulu.
    assert!((150..=156).contains(&age), "{age}");
}

#[test]
fn a_game_that_never_looks_keeps_little() {
    let mut friend = Follower::default();
    assert_eq!(friend.show(Duration::ZERO), None);
    for letter in run(2_000, 0, |_| Some(0)) {
        let report = PlaceReport {
            seq: 1,
            at_ms: letter.sent,
            place: letter.place,
        };
        friend.hear(&report, false, Duration::from_millis(letter.heard));
    }
    let shown = friend.show(Duration::from_millis(100_000)).unwrap();
    let age = 100_000 - shown.place.x / 10;
    assert!((110..=130).contains(&age), "{age}");
}
