//! Land mode against spec 018: rules 55, 56, 61, 67, 69, 81 and 82, on sixty real faunas over a
//! hundred days; `src/land.rs` tests what only the inside can tell, rule 70 among them. `cargo test
//! --release -p eco_sim --test land -- --nocapture` prints the figures.
//!
//! Known failures, none of them with the faunas of this repository (a player of 18 kg). With other
//! players (`LAND_FAUNAS`), `a_hundred_days_leave_no_province_empty` fails on its last line, the species
//! that die out: 2 at 2.7 kg and at 50 kg, 11 at 162 kg, 12 at 230 kg, of 2 997, the one known at 18 kg
//! included. Each was drawn in a single province with next to no land. On the same ones,
//! `nobody_collapses_while_the_country_settles` (`src/land.rs`) fails. And at 2.7 kg,
//! `with_few_hunters_prey_settle_at_a_new_number` too: the grass loses its tenth, from the day prey swell,
//! in 851 provinces of 1 112, for the 890 asked. All the rest holds at the five masses.

mod data;

use data::{faunas, Fauna, DIETS, TOO_BIG_FOR_THEIR_ISLET};
use eco_sim::land::{
    Country, Diet, Floor, Ground, Settler, Toll, MOST_SIZE, MOST_SPECIES, MOST_TOLL, REFUGE,
};
use std::sync::OnceLock;
use std::time::{Duration, Instant};

const DAYS: usize = 100;

/// Every fauna and its country on the first day, founded once for all tests.
fn founded() -> &'static [(Fauna, Country)] {
    static ALL: OnceLock<Vec<(Fauna, Country)>> = OnceLock::new();
    ALL.get_or_init(|| {
        let all = faunas();
        std::thread::scope(|scope| {
            let parts: Vec<_> = all
                .chunks(15)
                .map(|part| {
                    let found = |fauna: &Fauna| (fauna.clone(), fauna.country());
                    scope.spawn(move || part.iter().map(found).collect::<Vec<_>>())
                })
                .collect();
            let done = parts
                .into_iter()
                .map(|part| part.join().expect("a country"));
            done.flatten().collect()
        })
    })
}

fn is_full(floor: Floor) -> bool {
    floor == Floor::Full
}

/// Every floor of rule 61, right now.
fn check_floors(fauna: &Fauna, country: &Country, day: usize) {
    for (p, ground) in fauna.grounds.iter().enumerate() {
        let living = fauna.living_in(p);
        if living.is_empty() {
            continue;
        }
        let best = |diets: &[Diet]| {
            let of = |s: &&u32| diets.contains(&fauna.settlers[**s as usize].diet);
            living.iter().filter(of).map(|&s| country.index(s, p)).max()
        };
        let place = format!(
            "planet {}, fauna {}, day {day}, province {p}",
            fauna.planet, fauna.seed
        );
        if is_full(ground.floor) {
            for diet in [Diet::Grazer, Diet::SmallPrey, Diet::Hunter] {
                assert!(best(&[diet]) >= Some(REFUGE), "{place}: {diet:?}");
            }
        } else {
            let prey = best(&[Diet::Grazer, Diet::SmallPrey]);
            assert!(prey >= Some(REFUGE), "{place}: nothing to hunt");
        }
        for &s in &living {
            if (fauna.settlers[s as usize].kept >> p) & 1 == 1 {
                assert!(country.index(s, p) >= REFUGE, "{place}: companion {s}");
            }
        }
    }
}

fn toll(species: u32, province: usize, thousandths: u32) -> Toll {
    Toll {
        species,
        province,
        thousandths,
    }
}

fn median(values: &mut [i64]) -> i64 {
    values.sort_unstable();
    values.get(values.len() / 2).copied().unwrap_or_default()
}

/// Debug mode also stops on any overflow.
#[test]
fn a_hundred_days_leave_no_province_empty() {
    let (mut homes, mut gone, mut left) = (0, 0, 0);
    let mut means = Vec::new();
    let mut extinct = Vec::new();
    for (fauna, country) in founded() {
        let mut country = country.clone();
        let places = fauna.homes();
        let mut sums = vec![0_i64; places.len()];
        for day in 1..=DAYS {
            let here = |country: &Country| -> Vec<bool> {
                let of = |h: &(u32, usize)| country.lives_in(h.0, h.1);
                places.iter().map(of).collect()
            };
            let before = here(&country);
            country.dawn(&[]);
            left += (before.iter().zip(here(&country)))
                .filter(|(was, is)| **was && !is)
                .count();
            check_floors(fauna, &country, day);
            assert_eq!(country.total_matter(), country.matter_balance());
            assert_eq!(country.strayed(), 0, "nobody fell from the sky");
            for (sum, &(s, p)) in sums.iter_mut().zip(&places) {
                *sum += i64::from(country.index(s, p));
            }
        }
        homes += places.len();
        gone += places
            .iter()
            .filter(|h| !country.lives_in(h.0, h.1))
            .count();
        means.extend(sums.iter().map(|sum| sum / DAYS as i64));
        extinct.extend(
            (0..fauna.settlers.len() as u32)
                .filter(|&s| country.is_extinct(s))
                .map(|s| (fauna.planet, fauna.seed, s)),
        );
    }
    let far = means.iter().filter(|m| !(800..=1_250).contains(*m)).count();
    println!(
        "{homes} populations: {left} departures in {DAYS} days, {gone} gone at the end, median of the mean indices {}, \
         {far} outside 800..1250",
        median(&mut means)
    );
    println!("extinct (planet, fauna, species): {extinct:?}");
    // The norm is the usual number: the country neither drains nor swells.
    assert!(left * 100 <= homes, "{left} of {homes}");
    assert!(far * 20 <= homes, "{far} of {homes}");
    // Judged last: with other players, everything above is still checked.
    extinct.retain(|one| !TOO_BIG_FOR_THEIR_ISLET.contains(one));
    assert!(extinct.is_empty(), "{extinct:?}");
}

/// Where the land cannot feed one whole beast, the species is gone when the country opens, not some day
/// later.
#[test]
fn a_species_too_big_for_its_islet_is_gone_from_day_one() {
    let mut seen = 0;
    for (fauna, country) in founded() {
        let here = |one: &&(u64, u64, u32)| (one.0, one.1) == (fauna.planet, fauna.seed);
        for &(_, _, s) in TOO_BIG_FOR_THEIR_ISLET.iter().filter(here) {
            seen += 1;
            assert!(country.is_extinct(s), "species {s} is still there");
            for (_, p) in fauna.homes().into_iter().filter(|h| h.0 == s) {
                assert_eq!(country.index(s, p), 0, "species {s} in {p}");
            }
        }
    }
    assert_eq!(seen, TOO_BIG_FOR_THEIR_ISLET.len());
}

/// The worst neighbour: it hunts everything, everywhere, every day, as much as a dawn allows. Coming
/// back is proved in `src/land.rs`.
#[test]
fn a_massacre_never_empties_a_province() {
    for (fauna, country) in founded().iter().step_by(10) {
        let mut country = country.clone();
        let all: Vec<Toll> = fauna
            .homes()
            .iter()
            .map(|h| toll(h.0, h.1, 1_000))
            .collect();
        for day in 1..=30 {
            country.dawn(&all);
            check_floors(fauna, &country, day);
            assert_eq!(country.total_matter(), country.matter_balance());
        }
        let left = |country: &Country| {
            let here = |h: &&(u32, usize)| country.lives_in(h.0, h.1);
            fauna.homes().iter().filter(here).count()
        };
        let worst = left(&country);
        for day in 31..=130 {
            country.dawn(&[]);
            check_floors(fauna, &country, day);
        }
        let after = left(&country);
        println!(
            "planet {}, fauna {}: {} populations, {worst} after the massacre, {after} a hundred days \
             later, {} thousandths of the matter strayed in",
            fauna.planet,
            fauna.seed,
            fauna.homes().len(),
            country.strayed() * 1_000 / country.total_matter()
        );
        assert!(after >= worst);
        assert!(country.strayed() * 100 <= country.total_matter());
    }
}

#[test]
fn same_country_same_days() {
    let run = |fauna: &Fauna| {
        let mut country = fauna.country();
        for day in 0..DAYS {
            country.dawn(&[toll(day as u32 % 40, day % 32, 200)]);
        }
        country.state_hash()
    };
    let all = faunas();
    // The last one is of giants, whose pace is held up.
    let tried = [all[0].clone(), all[1].clone(), heavy(&all[0])];
    let prints = tried.each_ref().map(run);
    assert_eq!(prints, tried.each_ref().map(run));
    assert!(prints[0] != prints[1] && prints[1] != prints[2]);
    println!("witnesses: {:#018x} and {:#018x}", prints[0], prints[2]);
    // Other faunas, given by hand, have no witness.
    if std::env::var_os("LAND_FAUNAS").is_some() {
        return;
    }
    // Witnesses: if they change, every country has changed. Mean it, raise `LAND_VERSION`, then replace
    // them.
    assert_eq!(
        [prints[0], prints[2]],
        [0x3923_5e43_b6ed_1535, 0xa10d_0635_d085_48d9]
    );
}

#[test]
fn no_order_matters() {
    let fauna = &faunas()[0];
    let homes = fauna.homes();
    let mut tolls: Vec<Toll> = homes
        .iter()
        .enumerate()
        .map(|(k, h)| toll(h.0, h.1, 37 * k as u32 % 1_200))
        .collect();
    let mut one = fauna.country();
    one.dawn(&tolls);
    // Backwards, and one death at a time.
    let mut other = fauna.country();
    tolls.reverse();
    let halves = |t: &Toll| {
        let half = t.thousandths / 2;
        [
            toll(t.species, t.province, half),
            toll(t.species, t.province, t.thousandths - half),
        ]
    };
    let split: Vec<Toll> = tolls.iter().flat_map(halves).collect();
    other.dawn(&split);
    assert_eq!(one, other);
    assert_eq!(one.state_hash(), other.state_hash());

    // The same species under other numbers live the same lives.
    let last = fauna.settlers.len() as u32 - 1;
    let mut turned = fauna.clone();
    turned.settlers.reverse();
    // And a border told from one side only is the same border.
    for p in 0..turned.grounds.len() {
        turned.grounds[p].next &= !((1_u32 << p) - 1);
    }
    let mut turned = turned.country();
    let renamed: Vec<Toll> = tolls
        .iter()
        .map(|t| toll(last - t.species, t.province, t.thousandths))
        .collect();
    turned.dawn(&renamed);
    for _ in 0..20 {
        one.dawn(&[]);
        turned.dawn(&[]);
    }
    for (s, p) in homes {
        assert_eq!(
            one.index(s, p),
            turned.index(last - s, p),
            "species {s} in {p}"
        );
    }
}

/// Index of each home on each day, from the first to the last.
fn story(fauna: &Fauna, country: &Country, dawns: usize) -> Vec<Vec<i64>> {
    let mut country = country.clone();
    let homes = fauna.homes();
    let indices = |country: &Country| -> Vec<i64> {
        let of = |h: &(u32, usize)| i64::from(country.index(h.0, h.1));
        homes.iter().map(of).collect()
    };
    let mut days = vec![indices(&country)];
    for _ in 0..dawns {
        country.dawn(&[]);
        days.push(indices(&country));
    }
    days
}

/// Peopled provinces, true for those where a species changes by a third in the five days after `from`.
fn moving(fauna: &Fauna, days: &[Vec<i64>], from: usize) -> Vec<(usize, bool)> {
    let homes = fauna.homes();
    let moved = |p: usize| {
        (0..homes.len()).any(|k| {
            let (one, six) = (days[from][k], days[from + 5][k]);
            homes[k].1 == p && one > 0 && (six - one).abs() * 3 >= one
        })
    };
    (0..fauna.grounds.len())
        .filter(|&p| !fauna.living_in(p).is_empty())
        .map(|p| (p, moved(p)))
        .collect()
}

/// A third in five days is a change of numbers, not yet something seen. What the next step will show
/// is how many squares change hands: those whose threshold, from 0 to 999, lies between two indices once
/// their gap to 1 000 is doubled (rule 58). Printed here; judged in play.
#[test]
fn the_country_visibly_moves() {
    let (mut peopled, mut early, mut late, mut births) = ([0; 2], [0; 2], [0; 2], [0; 2]);
    let mut crossed = Vec::new();
    for (fauna, country) in founded() {
        let days = story(fauna, country, DAYS);
        // Planets 1 to 10, then 11 to 20, on which nothing was tuned.
        let half = usize::from(fauna.planet > 10);
        for (p, moved) in moving(fauna, &days, 0) {
            peopled[half] += 1;
            early[half] += usize::from(moved);
            births[half] += usize::from(moved && p == fauna.birth());
        }
        let end = moving(fauna, &days, DAYS - 5);
        late[half] += end.iter().filter(|one| one.1).count();
        // Nothing changes around the birthplace before the fourth day (rule 60).
        let squares = |day: usize, k: usize| (2 * days[day][k] - 1_000).clamp(0, 1_000);
        for (k, _) in (fauna.homes().iter().enumerate()).filter(|(_, h)| h.1 == fauna.birth()) {
            crossed.push((squares(8, k) - squares(3, k)).abs());
        }
    }
    println!(
        "a species changed by a third in five days, planets 1 to 10 then 11 to 20: {early:?} of \
         {peopled:?} provinces from day 1, {late:?} from day 96, {births:?} birthplaces"
    );
    let mean = crossed.iter().sum::<i64>() / crossed.len().max(1) as i64;
    println!(
        "squares changing hands at the birthplace between days 4 and 9: {mean} thousandths on average, \
         {} for the median species",
        median(&mut crossed)
    );
    let all = |halves: [usize; 2]| halves[0] + halves[1];
    let (peopled, early, late, births) = (all(peopled), all(early), all(late), all(births));
    assert!(early * 10 >= peopled * 7, "{early} of {peopled}");
    assert!(late * 10 >= peopled * 7, "{late} of {peopled}: it froze");
    // What the next step asks of the birthplace (spec 018, E7-1b).
    let places = founded().len();
    assert!(
        births * 10 >= places * 9,
        "{births} birthplaces of {places}"
    );
}

/// The same fauna eight times heavier, around a player of 150 kg.
fn heavy(fauna: &Fauna) -> Fauna {
    let mut heavy = fauna.clone();
    for one in &mut heavy.settlers {
        one.size = (one.size + 12).min(MOST_SIZE);
    }
    heavy
}

/// Big beasts live slowly: without the floor on the pace (`MEDIAN_SIZE`), a country of giants would hardly
/// move, and nothing else here would tell.
#[test]
fn a_country_of_giants_moves_too() {
    let (mut peopled, mut early, mut late) = (0, 0, 0);
    let all = faunas();
    for fauna in all.iter().step_by(6).map(heavy) {
        let days = story(&fauna, &fauna.country(), DAYS);
        let count = |from: usize| moving(&fauna, &days, from).iter().filter(|p| p.1).count();
        peopled += moving(&fauna, &days, 0).len();
        early += count(0);
        late += count(DAYS - 5);
    }
    println!("giants: {early} of {peopled} provinces move from day 1, {late} from day 96");
    assert!(early * 10 >= peopled * 7, "{early} of {peopled}");
    assert!(late * 10 >= peopled * 7, "{late} of {peopled}: it froze");
}

/// Rule 69: ten beasts a day for five days, then ten days of peace, against the same country left
/// alone. Thousandths lost, then regained, for each species of the birthplace.
fn hunted(fauna: &Fauna, country: &Country) -> Vec<(Settler, i64, i64)> {
    // Rule 67: what one beast is worth.
    const PER_BEAST: u32 = 15;
    let birth = fauna.birth();
    let mut calm = vec![country.clone()];
    for day in 0..15 {
        let mut next = calm[day].clone();
        next.dawn(&[]);
        calm.push(next);
    }
    let tried = |s: u32| {
        let mut country = country.clone();
        let gap = |country: &Country, day: usize| {
            let usual = i64::from(calm[day].index(s, birth)).max(1);
            1_000 - i64::from(country.index(s, birth)) * 1_000 / usual
        };
        for _ in 0..5 {
            country.dawn(&[toll(s, birth, 10 * PER_BEAST)]);
        }
        let lost = gap(&country, 5);
        for _ in 0..10 {
            country.dawn(&[]);
        }
        (fauna.settlers[s as usize], lost, lost - gap(&country, 15))
    };
    let there = fauna.living_in(birth).into_iter();
    there
        .filter(|&s| country.lives_in(s, birth))
        .map(tried)
        .collect()
}

/// Six species in ten at least lose their quarter, four in five regain half of what they lost, and those
/// that grow under the hunt, because it thins out what eats them or what they share the grass with, stay
/// few.
#[test]
fn a_hunted_species_thins_out_then_recovers() {
    let tries: Vec<_> = (founded().iter()).flat_map(|(f, c)| hunted(f, c)).collect();
    let all = tries.len();
    let grown = tries.iter().filter(|t| t.1 < 0).count();
    let quarter = tries.iter().filter(|t| t.1 >= 250).count();
    // A species that lost nothing has regained nothing.
    let half = tries.iter().filter(|t| t.1 > 0 && t.2 * 2 >= t.1).count();
    let lost = median(&mut tries.iter().map(|t| t.1).collect::<Vec<_>>());
    let regained = median(&mut tries.iter().map(|t| t.2).collect::<Vec<_>>());
    println!(
        "{lost} lost and {regained} regained (medians); of {all} species, a quarter lost by {quarter}, half \
         of the loss regained by {half}, {grown} grew"
    );
    for (Settler { diet, size, .. }, lost, _) in tries.iter().filter(|t| t.1 <= 0) {
        println!("    not thinned out: {diet:?} of size {size}, {lost} lost");
    }
    assert!(lost >= 250, "{lost} lost");
    assert!(quarter * 10 >= all * 6, "{quarter} of {all}");
    assert!(half * 5 >= all * 4, "{half} of {all}");
    assert!(grown * 100 <= all * 15, "{grown} of {all} grew");
}

/// Rule 67: no more than [`MOST_TOLL`] thousandths of a species in one province and one dawn, however
/// the deaths are told.
#[test]
fn a_dawn_takes_no_more_than_its_toll() {
    let (fauna, country) = &founded()[0];
    let birth = fauna.birth();
    for s in fauna.living_in(birth) {
        let after = |tolls: &[Toll]| {
            let mut country = country.clone();
            country.dawn(tolls);
            country
        };
        let most = after(&[toll(s, birth, MOST_TOLL)]);
        assert_eq!(most, after(&[toll(s, birth, u32::MAX)]));
        assert_eq!(most, after(&vec![toll(s, birth, 15); 40]));
        assert_ne!(most, after(&[toll(s, birth, MOST_TOLL - 1)]));
    }
}

#[test]
fn strange_input_never_panics() {
    let ground = |land: i32, value: i32, next: u32, floor| Ground {
        land,
        temperature: value,
        water: value,
        light: value,
        next,
        floor,
    };
    let beast = |diet: Diet, value: u8, range: u32| Settler {
        diet,
        size: value,
        speed: value,
        defence: value,
        tempo: value,
        flesh: value,
        light: value,
        range,
        kept: u32::MAX,
    };
    assert!(Country::found(1, &[], &[]).is_none());
    let plain = ground(50, 50, 0, Floor::Full);
    assert!(Country::found(1, &[plain; 33], &[]).is_none());
    let crowd = [beast(Diet::Grazer, 10, 1); MOST_SPECIES + 1];
    assert!(Country::found(1, &[plain], &crowd).is_none());

    let grounds = [
        ground(i32::MAX, i32::MIN, u32::MAX, Floor::Full),
        ground(0, 50, u32::MAX, Floor::Full),
        ground(1, i32::MAX, 0, Floor::Quarry),
        ground(100, 50, 0, Floor::Full),
    ];
    let mut settlers: Vec<Settler> = DIETS
        .iter()
        .flat_map(|&diet| [0, 1, 40, u8::MAX].map(|value| beast(diet, value, u32::MAX)))
        .collect();
    settlers.push(beast(Diet::Hunter, 48, 0));
    settlers.push(beast(Diet::Hunter, 48, 0b10));
    // All of them, then only the hunters, then nobody.
    let hunters: Vec<Settler> = settlers
        .iter()
        .copied()
        .filter(|s| s.diet == Diet::Hunter)
        .collect();
    for folk in [&settlers[..], &hunters[..], &[]] {
        let mut country = Country::found(u64::MAX, &grounds, folk).expect("within limits");
        for _ in 0..DAYS {
            country.dawn(&[
                toll(u32::MAX, usize::MAX, u32::MAX),
                toll(0, 0, u32::MAX),
                toll(0, 0, u32::MAX),
                toll(2, 1, 10),
            ]);
        }
        assert_eq!(country.total_matter(), country.matter_balance());
        assert_eq!(country.index(u32::MAX, usize::MAX), 0);
        assert_eq!(country.number(0, usize::MAX), 0);
        assert_eq!(country.index(0, 1), 0, "nothing lives at sea");
    }
}

/// Rule 81, printed and never judged: the machine is shared.
#[test]
fn time_of_a_dawn() {
    let (mut opening, mut dawns) = (Vec::new(), Vec::new());
    for fauna in faunas() {
        let start = Instant::now();
        let mut country = fauna.country();
        opening.push(start.elapsed());
        for _ in 0..DAYS {
            let start = Instant::now();
            country.dawn(&[]);
            dawns.push(start.elapsed());
        }
    }
    let show = |name: &str, times: &mut Vec<Duration>| {
        times.sort_unstable();
        let (middle, worst) = (times[times.len() / 2], times[times.len() - 1]);
        println!("{name}: {middle:.2?} median, {worst:.2?} at worst");
    };
    show("opening", &mut opening);
    show("dawn", &mut dawns);

    // The worst the draw allows: 52 species over four provinces each, 208 populations, no sea.
    let ground = |p: usize| Ground {
        land: 100,
        temperature: 45,
        water: 60,
        light: 60,
        next: (1 << ((p + 1) % 32)) | if p < 24 { 1 << (p + 8) } else { 0 },
        floor: Floor::Full,
    };
    let beast = |s: usize| Settler {
        diet: DIETS[s % 5],
        size: (s * 7 % 40) as u8,
        speed: 30,
        defence: 20,
        tempo: 15,
        flesh: [0, 8, 56, 50, 28][s % 5],
        light: 60,
        range: 0b1111_u32.rotate_left(s as u32 * 5),
        kept: 0,
    };
    let grounds: Vec<Ground> = (0..32).map(ground).collect();
    let settlers: Vec<Settler> = (0..52).map(beast).collect();
    let (mut opening, mut dawns) = (Vec::new(), Vec::new());
    for seed in 0..5 {
        let start = Instant::now();
        let mut country = Country::found(seed, &grounds, &settlers).expect("within limits");
        opening.push(start.elapsed());
        for _ in 0..DAYS {
            let start = Instant::now();
            country.dawn(&[]);
            dawns.push(start.elapsed());
        }
    }
    show("208 populations, opening", &mut opening);
    show("208 populations, dawn", &mut dawns);
}
