//! Le bestiaire (spec 035, règles 1 à 17, 27, 34 et 35), sans carte ni affichage.

use core_sim::bestiary::{
    hour_pm, world_key, Bestiary, Change, Damaged, Entry, Form, Gaze, Header, Identity, Journey,
    Kin, Kind, Lesson, Meeting, Memory, Moment, Noted, ReadError, Sight, Sign, MOST_ENTRIES,
};
use core_sim::deal::Watch;
use core_sim::fauna::{Climate, Diet, Species, SpeciesTraits, Temperament};
use core_sim::herds::Posture;
use core_sim::vitals::{DAWN, NIGHT};

const NOON: u32 = 0;
const STEP_MS: u32 = 100;
const ALIVE: Sign = Sign::Alive;

const TRAITS: SpeciesTraits = SpeciesTraits {
    size: 20,
    speed: 30,
    defence: 10,
    tempo: 15,
    flesh: 4,
    light: 60,
};

/// Bien en vue, trop loin pour être approchée, et qui ne montre rien d'elle.
const SEEN: Sight = Sight {
    species: 7,
    diet: Diet::Grazer,
    size_pm: 100,
    hidden: false,
    distance_mm: 40_000,
    posture: Some(Posture::Watch),
    comes: false,
};
const DEAD: Sight = Sight {
    posture: None,
    ..SEEN
};

fn identity(number: u32) -> Identity {
    Identity::new(number, 5_000 + u64::from(number), [5, 1, 2, 3], 0, TRAITS)
}

fn kind(number: u32) -> Kind {
    Kind {
        identity: identity(number),
        diet: Diet::Grazer,
        temperament: Temperament::Fearful,
        gap: 0,
    }
}

fn met(kind: Kind, day: u32) -> Meeting<'static> {
    Meeting {
        kind,
        name: "Vorinde",
        sheet: b"a body",
        look: 1,
        memory: Memory::default(),
        mother: None,
        moment: Moment {
            day,
            hour_pm: 250,
            province: 12,
            biome: 5,
            date: 20_000 + day,
            height_mm: 620,
            mass_g: 18_000,
        },
    }
}

/// Un corps : son empreinte, sa fiche.
fn shaped(look: u64, sheet: &'static [u8], day: u32) -> Meeting<'static> {
    Meeting {
        look,
        sheet,
        ..met(kind(7), day)
    }
}

fn open(bytes: &[u8]) -> Result<Bestiary, Damaged> {
    Bestiary::open(Some(bytes), 1, "lake", b"born")
}

fn fresh() -> Bestiary {
    Bestiary::open(None, 1, "lake", b"born").unwrap()
}

fn entries(book: &Bestiary) -> &[Entry] {
    book.journey().unwrap().entries()
}

fn only(book: &Bestiary) -> &Entry {
    assert_eq!(entries(book).len(), 1);
    &entries(book)[0]
}

/// Regarde `sights` pendant `ms`, et retient au voyage tout ce que le regard apprend.
fn stare(gaze: &mut Gaze, book: &mut Bestiary, clock: u32, ms: u32, sights: &[Sight]) {
    for _ in 0..ms / STEP_MS {
        for Noted { species, sign } in gaze.look(STEP_MS, clock, sights) {
            let memory = gaze.memory(species);
            let meeting = Meeting {
                memory,
                ..met(kind(species), 1)
            };
            book.note(sign, &meeting);
        }
    }
}

/// Combien d'espèces entrent quand un joueur neuf regarde ces scènes l'une après l'autre.
fn entered(clock: u32, scenes: &[(u32, &[Sight])]) -> usize {
    let (mut gaze, mut book) = (Gaze::new(), fresh());
    for (ms, sights) in scenes {
        stare(&mut gaze, &mut book, clock, *ms, sights);
    }
    entries(&book).len()
}

fn is_watched(noted: &[Noted]) -> bool {
    noted.iter().any(|n| n.sign == Sign::Watched)
}

// --- Le regard ---

#[test]
fn two_seconds_of_gaze_bring_a_beast_in() {
    assert_eq!(entered(NOON, &[(1_900, &[SEEN])]), 0);
    assert_eq!(entered(NOON, &[(2_000, &[SEEN])]), 1);
    // Quel que soit le pas des relevés.
    for (step, readings) in [(250, 8), (330, 7), (500, 4)] {
        let mut gaze = Gaze::new();
        for k in 1..=readings {
            let noted = gaze.look(step, NOON, &[SEEN]);
            assert_eq!(is_watched(&noted), k == readings, "{k} x {step} ms");
        }
    }
}

/// Les temps s'ajoutent dans dix secondes, au millième près.
#[test]
fn the_window_is_ten_seconds() {
    let after = |gap| {
        let mut gaze = Gaze::new();
        let mut last = Vec::new();
        let readings: [(u32, &[Sight]); 5] = [
            (500, &[SEEN]),
            (500, &[SEEN]),
            (gap, &[]),
            (500, &[SEEN]),
            (500, &[SEEN]),
        ];
        for (ms, sights) in readings {
            last = gaze.look(ms, NOON, sights);
        }
        is_watched(&last)
    };
    assert!(after(8_000));
    assert!(!after(8_001));
}

/// Une image gelée n'est ni un regard, ni une approche.
#[test]
fn a_frozen_frame_is_one_reading() {
    let close = Sight {
        distance_mm: 5_000,
        ..SEEN
    };
    let noted = Gaze::new().look(5_000, NOON, &[close]);
    assert_eq!(noted.iter().map(|n| n.sign).collect::<Vec<_>>(), [ALIVE]);
}

#[test]
fn a_hidden_or_tiny_beast_does_not_count() {
    let long = |clock, sight: Sight| entered(clock, &[(5_000, &[sight])]);
    let sized = |size_pm| Sight { size_pm, ..SEEN };
    let hidden = Sight {
        hidden: true,
        ..SEEN
    };
    assert_eq!(long(NOON, hidden), 0);
    assert_eq!([29, 30].map(|pm| long(NOON, sized(pm))), [0, 1]);
    assert_eq!([59, 60].map(|pm| long(NIGHT, sized(pm))), [0, 1]);
}

#[test]
fn each_species_is_watched_on_its_own() {
    let giant = Sight {
        species: 8,
        size_pm: 900,
        ..SEEN
    };
    let new = Sight {
        size_pm: 30,
        ..SEEN
    };
    let with_known = |ms| {
        let (mut gaze, mut book) = (Gaze::new(), fresh());
        book.note(Sign::Fought, &met(kind(8), 1));
        stare(&mut gaze, &mut book, NOON, ms, &[giant, new]);
        entries(&book).len()
    };
    assert_eq!([1_900, 2_000].map(with_known), [1, 2]);

    // Vues tour à tour, chacune garde son temps.
    let turns = |count: usize| {
        let (one, other) = ([new], [giant]);
        let mut scenes: Vec<(u32, &[Sight])> = Vec::new();
        for _ in 0..count {
            scenes.extend([(STEP_MS, &one[..]), (STEP_MS, &other[..])]);
        }
        entered(NOON, &scenes)
    };
    assert_eq!([19, 20].map(turns), [0, 2]);
}

#[test]
fn a_species_counts_once_by_its_largest_beast() {
    let tiny = Sight {
        size_pm: 10,
        ..SEEN
    };
    // Deux sœurs ensemble ne vont pas deux fois plus vite.
    assert_eq!(entered(NOON, &[(1_000, &[SEEN, SEEN])]), 0);
    assert_eq!(entered(NOON, &[(1_000, &[SEEN]), (1_000, &[SEEN])]), 1);
    // La plus grande suffit, dans un ordre comme dans l'autre.
    assert_eq!(entered(NOON, &[(2_000, &[tiny, SEEN])]), 1);
    assert_eq!(entered(NOON, &[(2_000, &[SEEN, tiny])]), 1);
}

#[test]
fn three_near_seconds_make_it_approached() {
    let near = |distance_mm, hidden| Sight {
        distance_mm,
        hidden,
        ..SEEN
    };
    let after = |ms, sight| {
        let (mut gaze, mut book) = (Gaze::new(), fresh());
        book.note(Sign::Fought, &met(kind(7), 1));
        stare(&mut gaze, &mut book, NOON, ms, &[sight, sight]);
        only(&book).has_voice()
    };
    assert!(!after(2_900, near(12_000, false)));
    assert!(after(3_000, near(12_000, false)));
    assert!(!after(6_000, near(12_001, false)));
    assert!(!after(6_000, near(12_000, true)));
}

#[test]
fn postures_tell_the_table_and_the_mood() {
    let shown = |diet, posture, comes| {
        let sight = Sight {
            diet,
            posture: Some(posture),
            comes,
            ..SEEN
        };
        let noted = Gaze::new().look(STEP_MS, NOON, &[sight]);
        noted.iter().map(|n| n.sign).collect::<Vec<_>>()
    };
    let grazer = Diet::Grazer;
    let hunter = Diet::Hunter;
    assert_eq!(shown(grazer, Posture::Graze, false), [ALIVE, Sign::Fed]);
    assert_eq!(shown(hunter, Posture::Hunt, false), [ALIVE, Sign::Fed]);
    assert_eq!(shown(hunter, Posture::Graze, false), [ALIVE]);
    for posture in [Posture::Flee, Posture::Threaten, Posture::Charge] {
        assert_eq!(shown(grazer, posture, false), [ALIVE, Sign::Mood]);
    }
    assert_eq!(shown(grazer, Posture::Walk, false), [ALIVE]);
    assert_eq!(shown(grazer, Posture::Walk, true), [ALIVE, Sign::Mood]);
    // De trop loin, on ne voit pas ce qu'elle fait.
    let far = Sight {
        size_pm: 29,
        posture: Some(Posture::Flee),
        ..SEEN
    };
    assert!(Gaze::new().look(STEP_MS, NOON, &[far]).is_empty());
}

// --- La rencontre ---

#[test]
fn a_blow_or_a_touched_body_brings_it_in_at_once() {
    let mut book = fresh();
    assert_eq!(book.note(Sign::Fought, &met(kind(1), 3)), Change::Entered);
    assert_eq!(book.note(Sign::Touched, &met(kind(2), 3)), Change::Entered);
    // Le reste complète une fiche, sans en ouvrir.
    for sign in [ALIVE, Sign::Approached, Sign::Fed, Sign::Mood] {
        assert_eq!(book.note(sign, &met(kind(3), 3)), Change::Nothing);
    }
    let alive = |book: &Bestiary| entries(book).iter().map(|e| e.alive).collect::<Vec<_>>();
    assert_eq!(alive(&book), [true, false]);
    assert_eq!(entries(&book)[0].learned(Lesson::Met), Some(3));
    // Celle qu'on croyait morte frappe.
    assert_eq!(book.note(Sign::Fought, &met(kind(2), 4)), Change::Learned);
    assert_eq!(alive(&book), [true, true]);
}

/// Une chasseuse inconnue menace, chasse, puis mord, avant deux secondes de regard.
#[test]
fn what_was_seen_before_the_meeting_is_kept() {
    let known = Sight {
        species: 8,
        size_pm: 900,
        ..SEEN
    };
    let hunter = |posture| Sight {
        diet: Diet::Hunter,
        posture: Some(posture),
        ..SEEN
    };
    let (mut gaze, mut book) = (Gaze::new(), fresh());
    book.note(Sign::Fought, &met(kind(8), 1));
    let menace = [known, hunter(Posture::Threaten)];
    stare(&mut gaze, &mut book, NOON, 1_600, &menace);
    stare(
        &mut gaze,
        &mut book,
        NOON,
        100,
        &[known, hunter(Posture::Hunt)],
    );
    assert_eq!(entries(&book).len(), 1);
    let bite = Meeting {
        memory: gaze.memory(7),
        ..met(kind(7), 2)
    };
    assert_eq!(book.note(Sign::Fought, &bite), Change::Entered);
    let days = |entry: &Entry| {
        [Lesson::Approached, Lesson::Fed, Lesson::Mood].map(|lesson| entry.learned(lesson))
    };
    assert_eq!(days(&entries(&book)[1]), [None, Some(2), Some(2)]);

    // Approchée sans avoir été assez grande à l'écran.
    let low = Sight {
        size_pm: 10,
        distance_mm: 5_000,
        ..SEEN
    };
    let (mut gaze, mut book) = (Gaze::new(), fresh());
    stare(&mut gaze, &mut book, NOON, 3_000, &[low]);
    let touch = Meeting {
        memory: gaze.memory(7),
        ..met(kind(7), 2)
    };
    book.note(Sign::Touched, &touch);
    assert_eq!(days(only(&book)), [Some(2), None, None]);
    assert!(!only(&book).alive);
}

#[test]
fn a_glimpse_of_it_alive_is_enough() {
    // Après : la carcasse d'abord, puis un seul relevé d'une vivante.
    let after = |glimpse: Sight| {
        let (mut gaze, mut book) = (Gaze::new(), fresh());
        stare(&mut gaze, &mut book, NOON, 2_000, &[DEAD]);
        assert!(!only(&book).alive);
        stare(&mut gaze, &mut book, NOON, STEP_MS, &[glimpse]);
        only(&book).alive
    };
    let sized = |size_pm| Sight { size_pm, ..SEEN };
    assert!(after(sized(30)));
    assert!(!after(sized(29)));
    // Avant, bien au-delà de la fenêtre du regard.
    let (mut gaze, mut book) = (Gaze::new(), fresh());
    stare(&mut gaze, &mut book, NOON, STEP_MS, &[SEEN]);
    stare(&mut gaze, &mut book, NOON, 20_000, &[]);
    stare(&mut gaze, &mut book, NOON, 2_000, &[DEAD]);
    assert!(only(&book).alive);
}

#[test]
fn a_beast_seen_dead_is_completed_alive() {
    let mut book = fresh();
    book.note(Sign::Touched, &met(kind(7), 1));
    book.note(Sign::Approached, &met(kind(7), 1));
    assert!(!only(&book).alive && !only(&book).has_voice());
    assert_eq!(book.note(Sign::Mood, &met(kind(7), 4)), Change::Learned);
    assert_eq!(book.note(Sign::Mood, &met(kind(7), 5)), Change::Nothing);
    assert!(only(&book).alive && only(&book).has_voice());
    assert_eq!(only(&book).learned(Lesson::Mood), Some(4));
}

/// Les troupeaux rendent encore une bête tuée, couchée : elle ne montre rien de plus que `None`.
#[test]
fn a_beast_lying_dead_shows_nothing() {
    let down = Sight {
        posture: Some(Posture::Down),
        comes: true,
        ..SEEN
    };
    for dead in [down, DEAD] {
        let (mut gaze, mut book) = (Gaze::new(), fresh());
        stare(&mut gaze, &mut book, NOON, 20_000, &[dead]);
        assert!(!only(&book).alive && !only(&book).has_voice());
        assert_eq!(only(&book).learned(Lesson::Mood), None);
    }
}

/// Chaque régime et chaque tempérament s'écrit et se relit.
#[test]
fn every_diet_and_temperament_survives_the_file() {
    let mut book = fresh();
    let mut kinds = Vec::new();
    for diet in [
        Diet::Grazer,
        Diet::SmallPrey,
        Diet::Hunter,
        Diet::Scavenger,
        Diet::Omnivore,
    ] {
        for temperament in [
            Temperament::Fearful,
            Temperament::Territorial,
            Temperament::Hunting,
            Temperament::Sociable,
        ] {
            let kind = Kind {
                diet,
                temperament,
                ..kind(kinds.len() as u32)
            };
            assert_eq!(book.note(Sign::Fought, &met(kind, 1)), Change::Entered);
            kinds.push(kind);
        }
    }
    let read = open(&book.save()).unwrap();
    assert_eq!(read, book);
    let told: Vec<Kind> = entries(&read).iter().map(|entry| entry.kind).collect();
    assert_eq!(told, kinds);
}

#[test]
fn a_lost_species_seen_alive_is_no_longer_lost() {
    let mut book = fresh();
    book.note(Sign::Fought, &met(kind(7), 1));
    assert!(!book.mark_extinct(&identity(8), 5));
    assert!(book.mark_extinct(&identity(7), 5));
    assert!(!book.mark_extinct(&identity(7), 6));
    // Sa carcasse ne la ramène pas.
    for sign in [Sign::Watched, Sign::Touched, Sign::Approached] {
        book.note(sign, &met(kind(7), 7));
    }
    assert_eq!(only(&book).extinct, Some(5));
    assert_eq!(book.note(ALIVE, &met(kind(7), 8)), Change::Learned);
    assert_eq!(only(&book).extinct, None);
}

#[test]
fn an_entry_without_a_body_is_refused() {
    let huge = b"x".repeat(65_536);
    let sheets: [&[u8]; 2] = [&[], &huge];
    for sheet in sheets {
        let bare = Meeting {
            sheet,
            ..met(kind(7), 1)
        };
        let mut book = fresh();
        assert_eq!(book.note(Sign::Fought, &bare), Change::NoBody);
        assert!(entries(&book).is_empty());
    }
}

/// Une heure que la journée n'a pas se ramène à la dernière : ce qui s'écrit se relit.
#[test]
fn an_hour_past_the_day_is_its_last_one() {
    let mut book = fresh();
    let mut late = met(kind(7), 1);
    late.moment.hour_pm = u16::MAX;
    book.note(Sign::Fought, &late);
    assert_eq!(only(&book).first.hour_pm, 999);
    assert_eq!(open(&book.save()), Ok(book));
}

#[test]
fn a_long_name_is_cut_between_two_letters() {
    // Onze lettres d'un octet, puis une de deux : le douzième octet tombe au milieu.
    let long = Meeting {
        name: "Abcdefghijké",
        ..met(kind(7), 1)
    };
    let mut book = fresh();
    book.note(Sign::Fought, &long);
    assert_eq!(only(&book).name, "Abcdefghijk");
}

// --- L'espèce, ses formes, sa mère ---

#[test]
fn a_kind_is_what_the_draw_asked_for() {
    let species = Species {
        number: 11,
        body_seed: 12_345,
        diet: Diet::Scavenger,
        temperament: Temperament::Territorial,
        start: 1,
        paced: false,
        range: 0b110,
        cradle: 2,
        habitat: 8,
        home: Climate {
            temperature: 41,
            water: 42,
            light: 43,
            altitude: 44,
        },
        active: Watch::Dusk,
        fat: 1,
        fur: 2,
        limbs: 3,
        build: 500,
        nature: SpeciesTraits { size: 0, ..TRAITS },
    };
    let made = Kind::of(&species, 2, 18_000);
    let traits = species.traits(2, 18_000);
    assert_ne!(traits, species.traits(1, 18_000));
    assert_ne!(traits, species.traits(2, 2_000));
    let expected = Kind {
        identity: Identity::new(11, 12_345, [8, 1, 2, 3], 2, traits),
        diet: Diet::Scavenger,
        temperament: Temperament::Territorial,
        gap: 2,
    };
    assert_eq!(made, expected);
    // Le corps ne garde qu'un cran de l'écart.
    let near = Identity::new(11, 12_345, [8, 1, 2, 3], 1, traits);
    assert_eq!(made.identity, near);
}

#[test]
fn another_draw_is_another_species() {
    let mut book = fresh();
    book.note(Sign::Fought, &met(kind(7), 1));
    let mut flesh = TRAITS;
    flesh.flesh += 1;
    let climate = [5, 1, 2, 3];
    let others = [
        Identity::new(8, 5_007, climate, 0, TRAITS),
        Identity::new(7, 5_008, climate, 0, TRAITS),
        Identity::new(7, 5_007, [6, 1, 2, 3], 0, TRAITS),
        Identity::new(7, 5_007, climate, 1, TRAITS),
        Identity::new(7, 5_007, climate, 0, flesh),
    ];
    for (k, identity) in others.into_iter().enumerate() {
        let other = Kind {
            identity,
            ..kind(7)
        };
        let change = book.note(Sign::Fought, &met(other, 1));
        assert_eq!(change, Change::Entered, "{k}");
    }
    // Le corps ne garde qu'un cran d'écart : +2 et +1 sont la même bête.
    let stronger = Kind {
        identity: Identity::new(7, 5_007, climate, 2, TRAITS),
        gap: 2,
        ..kind(7)
    };
    let change = book.note(Sign::Fought, &met(stronger, 1));
    assert_eq!((change, entries(&book).len()), (Change::Nothing, 6));
}

#[test]
fn an_entry_keeps_the_first_and_the_last_form() {
    let mut book = fresh();
    book.note(Sign::Watched, &shaped(1, b"one", 1));
    // La même bête, écrite par un autre jeu.
    let rewritten = shaped(1, b"one, rewritten", 2);
    assert_eq!(book.note(Sign::Watched, &rewritten), Change::Nothing);
    // Un coup dit qu'elle est vivante, une fois ; il ne montre pas sa forme : il faut la regarder.
    let second = shaped(2, b"two", 2);
    assert!(!only(&book).alive);
    assert_eq!(book.note(Sign::Fought, &second), Change::Learned);
    assert!(only(&book).alive);
    assert_eq!(book.note(Sign::Fought, &second), Change::Nothing);
    assert_eq!(
        (only(&book).form().look, &only(&book).last_form),
        (1, &None)
    );
    assert_eq!(book.note(Sign::Watched, &second), Change::Learned);
    let third = shaped(3, b"three", 3);
    assert_eq!(book.note(Sign::Watched, &third), Change::Learned);
    // Revoir la dernière, ou la première, ne change rien.
    for (look, sheet) in [(3, &b"three"[..]), (1, &b"one"[..])] {
        let again = shaped(look, sheet, 4);
        assert_eq!(book.note(Sign::Watched, &again), Change::Nothing);
    }
    let form = |look, sheet: &[u8]| Form {
        look,
        sheet: sheet.to_vec(),
    };
    let entry = only(&book);
    assert_eq!(entry.first_form, form(1, b"one"));
    assert_eq!(entry.last_form, Some((3, form(3, b"three"))));
    assert_eq!(entry.form(), &form(3, b"three"));
}

#[test]
fn a_mother_is_known_once_met() {
    let mut book = fresh();
    let daughter = Meeting {
        mother: Some(identity(1)),
        ..met(kind(2), 1)
    };
    book.note(Sign::Fought, &daughter);
    // Même numéro et même graine, sur une autre planète : ce n'est pas elle.
    let stranger = Kind {
        identity: Identity::new(1, 5_001, [6, 1, 2, 3], 0, TRAITS),
        ..kind(1)
    };
    book.note(Sign::Fought, &met(stranger, 2));
    let journey = book.journey().unwrap();
    assert_eq!(journey.mother_of(&journey.entries()[0]), Kin::Unseen);
    book.note(Sign::Fought, &met(kind(1), 2));
    let journey = book.journey().unwrap();
    let [young, _, old] = journey.entries() else {
        panic!("{} entries", journey.entries().len());
    };
    assert_eq!(journey.mother_of(young), Kin::Known(old));
    assert_eq!(journey.mother_of(old), Kin::None);
}

// --- Le voyage et son fichier ---

/// Figée : si elle change, tous les voyages des joueurs se perdent. Calculée hors du jeu.
const LAKE_KEY: u64 = 0x023F_07D5_AFE9_9CEC;

/// Un voyage de version 1, lu pour toujours. Ne jamais le refaire. Écrit hors du jeu, d'après le format
/// décrit en tête de `bestiary/save.rs` : c'est [`rich`], sur la planète 7 et la faune 4.
const JOURNEY_V1: &str = "\
    5050424a0100ec9ce9afd5073f020100000000000000046c616b65264e00000600706c617965720200010009\
    000000911300000000000005010203ff141e0a0f283c07566f72696e64650202fe02000000fa000c05224e00\
    00070000000400000037020000000300000006000000000000006c0200005046000000000000030000008b13\
    0000000000000501020300141e0a0f043c01080000000106000000110000000000000003006f6e6522000000\
    0000000005006c617465720100070000008f130000000000000501020300141e0a0f043c07566f72696e6465\
    00000003000000fa000c05234e0000070000000400000001030000000000000000000000000000006c020000\
    5046000000000000000000000000000000000000000000000000000000000000000000000000000000010000\
    000000000006006120626f6479037c693451539504";

/// La première fiche de [`rich`], la seconde, et ce qu'elles pèsent sans la somme.
const HUNTER: usize = 41;
const CARCASS: usize = 187;
const BODY_BYTES: usize = 321;

fn journey_v1() -> Vec<u8> {
    let nibbles: Vec<u8> = (JOURNEY_V1.chars())
        .map(|c| c.to_digit(16).unwrap() as u8)
        .collect();
    nibbles
        .chunks(2)
        .map(|pair| (pair[0] << 4) | pair[1])
        .collect()
}

/// La somme du format, refaite ici : elle ne doit pas changer.
fn seal(body: &[u8]) -> Vec<u8> {
    let sum = body.iter().fold(0xCBF2_9CE4_8422_2325_u64, |sum, byte| {
        (sum ^ u64::from(*byte)).wrapping_mul(0x0000_0100_0000_01B3)
    });
    [body, &sum.to_le_bytes()].concat()
}

/// Un voyage où chaque champ sert.
fn rich() -> Bestiary {
    let traits = SpeciesTraits {
        flesh: 40,
        ..TRAITS
    };
    let hunter = Kind {
        identity: Identity::new(9, 5_009, [5, 1, 2, 3], -2, traits),
        diet: Diet::Hunter,
        temperament: Temperament::Hunting,
        gap: -2,
    };
    let seen = |look, sheet, day| Meeting {
        look,
        sheet,
        mother: Some(identity(3)),
        ..met(hunter, day)
    };
    let mut book = fresh();
    assert!(book.set_player(b"player") && !book.set_player(b"player"));
    book.note(Sign::Fought, &seen(0x11, b"one", 2));
    book.note(Sign::Approached, &seen(0x11, b"one", 3));
    book.note(Sign::Watched, &seen(0x22, b"later", 6));
    book.note(Sign::Fed, &seen(0x22, b"later", 6));
    book.mark_extinct(&hunter.identity, 8);
    book.note(Sign::Touched, &met(kind(7), 3));
    book
}

#[test]
fn a_journey_of_version_one_is_read_forever() {
    let bytes = journey_v1();
    assert_eq!(world_key(1, "lake", b"born"), LAKE_KEY);
    let book = open(&bytes).unwrap();
    assert_eq!(book.save(), bytes);
    let journey = book.journey().expect("sealed");
    assert_eq!((journey.key(), journey.seed()), (LAKE_KEY, 1));
    assert_eq!((journey.site(), journey.last_date()), ("lake", 20_006));
    assert_eq!(journey.player(), b"player");
    let mut expected = entries(&rich()).to_vec();
    for entry in &mut expected {
        (entry.planet_version, entry.fauna_version) = (7, 4);
    }
    assert_eq!(journey.entries(), expected);
}

#[test]
fn the_same_world_reopens_the_same_journey() {
    let mut first = fresh();
    first.note(Sign::Fought, &met(kind(7), 3));
    let mut again = open(&first.save()).unwrap();
    assert_eq!(again, first);
    let later = Meeting {
        name: "Autre",
        ..met(kind(7), 9)
    };
    assert_eq!(again.note(Sign::Fought, &later), Change::Nothing);
    assert_eq!(again.note(Sign::Approached, &later), Change::Learned);
    let entry = only(&again);
    assert_eq!((entry.name.as_str(), entry.first.day), ("Vorinde", 3));

    // Un autre monde, un autre fichier.
    for key in [
        world_key(2, "lake", b"born"),
        world_key(1, "lak", b"eborn"),
        world_key(1, "lake", b"torn"),
    ] {
        assert_ne!(key, LAKE_KEY);
    }
}

#[test]
fn a_full_journey_takes_no_more() {
    let mut book = fresh();
    for number in 0..MOST_ENTRIES as u32 {
        let change = book.note(Sign::Fought, &met(kind(number), 1));
        assert_eq!(change, Change::Entered, "{number}");
    }
    let before = book.clone();
    assert_eq!(book.note(Sign::Fought, &met(kind(256), 1)), Change::Full);
    assert_eq!(book, before);
    // Une bête connue se complète encore.
    let change = book.note(Sign::Approached, &met(kind(0), 1));
    assert_eq!(change, Change::Learned);
    assert_eq!(open(&book.save()), Ok(book));
}

/// Un voyage scellé ne change plus, et rend les octets reçus.
fn check_sealed(mut book: Bestiary, bytes: &[u8]) {
    assert!(book.is_sealed() && book.journey().is_none());
    assert_eq!(book.note(Sign::Fought, &met(kind(1), 1)), Change::Nothing);
    assert!(!book.set_player(b"other"));
    assert!(!book.mark_extinct(&identity(7), 1));
    assert_eq!(book.save(), bytes);
}

#[test]
fn what_cannot_be_read_is_sealed() {
    let bytes = journey_v1();
    let mut newer = bytes[..BODY_BYTES].to_vec();
    newer[4] = 2;
    let newer = seal(&newer);
    check_sealed(open(&newer).unwrap(), &newer);
    // Un autre monde.
    let other = Bestiary::open(Some(&bytes), 2, "lake", b"born").unwrap();
    check_sealed(other, &bytes);
    // L'appelant y a vu une fiche d'espèce d'un jeu plus récent.
    let mut told = open(&bytes).unwrap();
    assert!(!told.is_sealed());
    told.seal();
    check_sealed(told, &bytes);
}

#[test]
fn damaged_bytes_are_refused() {
    // Un fichier présent mais vide n'est pas un voyage neuf.
    assert_eq!(open(&[]), Err(Damaged));
    let whole = journey_v1();
    let check = |bytes: &[u8], what: &str, at: usize| {
        let read = Journey::load(bytes);
        assert_eq!(read, Err(ReadError::Damaged), "{what} at {at}");
        assert_eq!(
            Header::load(bytes),
            Err(ReadError::Damaged),
            "{what} at {at}"
        );
    };
    for len in 0..whole.len() {
        check(&whole[..len], "cut", len);
    }
    for at in 0..whole.len() {
        let mut flipped = whole.clone();
        flipped[at] ^= 0x40;
        check(&flipped, "flipped", at);
        assert_eq!(open(&flipped), Err(Damaged));
    }
}

/// Sous une somme juste, la lecture tient encore : rien ne panique, et ce qui se lit se récrit au bit
/// près, ou ne se lit pas.
#[test]
fn what_is_read_is_written_back_bit_for_bit() {
    let body = journey_v1()[..BODY_BYTES].to_vec();
    for len in 0..body.len() {
        assert!(
            Journey::load(&seal(&body[..len])).is_err(),
            "short at {len}"
        );
    }
    let mut reopened = 0;
    for at in 0..body.len() {
        for value in [0, 1, 2, 0x7F, 0x80, 0xFF] {
            let mut odd = body.clone();
            odd[at] = value;
            let odd = seal(&odd);
            // Scellé, il rendrait les octets reçus sans rien prouver.
            if let Some(book) = open(&odd).ok().filter(|book| !book.is_sealed()) {
                assert_eq!(book.save(), odd, "{value} at {at}");
                reopened += 1;
            }
        }
    }
    assert!(reopened > 500, "{reopened} reopened");
}

/// Somme et en-tête justes, contenu impossible : un jeu plus récent, jamais un fichier abîmé.
#[test]
fn what_makes_no_sense_comes_from_a_newer_game() {
    let body = journey_v1()[..BODY_BYTES].to_vec();
    let check = |body: &[u8], what: &str| {
        let read = Journey::load(&seal(body));
        assert_eq!(read, Err(ReadError::Newer), "{what}");
    };
    for (at, value, what) in [
        (4, 2, "journey version"),
        (40, 2, "more than 256 entries"),
        (HUNTER, 2, "entry version"),
        (HUNTER, 0, "no entry version"),
        (HUNTER + 18, 2, "level"),
        (HUNTER + 26, 0xFF, "name not in UTF-8"),
        (HUNTER + 33, 5, "diet"),
        (HUNTER + 34, 4, "temperament"),
        (HUNTER + 35, 3, "gap"),
        (HUNTER + 41, 4, "hour past the end of the day"),
        (HUNTER + 56, 0b0111_0111, "unknown bit"),
        (HUNTER + 108, 2, "extinct or not"),
        (CARCASS + 61, 1, "day of nothing learned"),
        (CARCASS + 85, 1, "mother of none"),
        (CARCASS + 109, 1, "day not extinct"),
        (CARCASS + 114, 1, "day of no last form"),
    ] {
        let mut odd = body.clone();
        assert_ne!(odd[at], value, "{what}");
        odd[at] = value;
        check(&odd, what);
    }
    let mut bare = body.clone();
    let sheet = HUNTER + 126;
    assert_eq!(&bare[sheet..sheet + 5], b"\x03\x00one");
    bare.splice(sheet..sheet + 5, [0, 0]);
    check(&bare, "no body");
    let mut never_met = body.clone();
    (never_met[CARCASS + 56], never_met[CARCASS + 57]) = (0, 0);
    check(&never_met, "never met");
    let mut twins = body.clone();
    twins.copy_within(HUNTER + 2..HUNTER + 25, CARCASS + 2);
    check(&twins, "twins");
    check(&[&body[..], &[0]].concat(), "trailing byte");
}

#[test]
fn a_header_is_read_without_its_entries() {
    let bytes = journey_v1();
    let expected = Header {
        key: LAKE_KEY,
        seed: 1,
        site: "lake".to_owned(),
        last_date: 20_006,
        player: b"player".to_vec(),
        count: 2,
    };
    assert_eq!(Header::load(&bytes).as_ref(), Ok(&expected));
    // Une fiche d'un jeu plus récent n'empêche pas de l'annoncer.
    let mut body = bytes[..BODY_BYTES].to_vec();
    body[HUNTER] = 2;
    assert_eq!(Header::load(&seal(&body)), Ok(expected));
    body[4] = 2;
    assert_eq!(Header::load(&seal(&body)), Err(ReadError::Newer));
}

#[test]
fn the_hour_is_a_share_of_the_day() {
    assert_eq!([0, NIGHT, DAWN, u32::MAX].map(hour_pm), [0, 750, 999, 999]);
}
