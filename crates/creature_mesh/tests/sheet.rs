//! La fiche d'une espèce (spec 035, règles 19 à 25) : elle revient à l'identique, et rien de ce
//! qu'on lui donne à lire ne la fait tomber.

use creature_core::{encode, random_creature, SplitMix64};
use creature_mesh::families;
use creature_mesh::fauna::{
    Front, Hide, Motif, Posture, Quirk, SpeciesTraits, Stature, Tail, Trunk,
};
use creature_mesh::sheet::{
    read_reference, write_reference, Book, Draw, Found, Sheet, SheetError, BOOK_VERSION,
    REFERENCE_BYTES, SHEET_VERSION,
};
use creature_mesh::species::{
    species_from, Climate, Cover, Grain, Habitat, Reference, Species, SPECIES_VERSION, TRIES,
};
use std::sync::OnceLock;

const COUNT: u64 = 500;
/// Le saut de graine du pont (`standing_species`) : `core_sim::fauna::MOST_SPECIES`.
const STEP: u64 = 56;

/// Une espèce, la graine demandée et le joueur face à qui elle est née.
struct Case {
    made: Species,
    asked: u64,
    player: Reference,
}

impl Case {
    fn sheet(&self) -> Sheet {
        Sheet::of(&self.made, self.asked, &self.player)
    }

    fn draw(&self) -> Draw {
        Draw {
            seed: self.asked,
            climate: self.made.climate,
            level: self.made.level,
            traits: self.made.traits,
        }
    }
}

fn players() -> Vec<Reference> {
    let mut all = families::all().unwrap().to_vec();
    all.extend(creature_mesh::samples::all().unwrap());
    all.extend((0..5).map(random_creature));
    all.iter().map(Reference::of).collect()
}

fn case(k: u64, players: &[Reference]) -> Option<Case> {
    let mut rng = SplitMix64::new(k ^ 0xF1C4_E000);
    let habitat = Habitat::from_code((k % 13) as u8)?;
    let climate = Climate::draw(habitat, &mut rng);
    let level = (k / 13 % 5) as i32 - 2;
    let player = players[k as usize % players.len()];
    let mut byte = |most: i32| rng.range(0, most) as u8;
    let traits = SpeciesTraits {
        size: byte(40),
        speed: byte(63),
        defence: byte(63),
        tempo: byte(31),
        flesh: byte(64),
        light: byte(100),
    };
    let asked = rng.next_u64();
    let mut made = (0..u64::from(TRIES)).find_map(|turn| {
        let seed = asked.wrapping_add(turn * STEP);
        species_from(seed, &traits, climate, level, &player)
    })?;
    made.number = k as u32;
    Some(Case {
        made,
        asked,
        player,
    })
}

/// Tirées une seule fois pour tous les tests.
fn cases() -> &'static [Case] {
    static ALL: OnceLock<Vec<Case>> = OnceLock::new();
    ALL.get_or_init(|| {
        let players = players();
        let mut all: Vec<Case> = std::thread::scope(|scope| {
            let some = |t: u64| {
                let players = &players;
                let mine = (t..COUNT + 100).step_by(6);
                scope.spawn(move || mine.filter_map(|k| case(k, players)).collect::<Vec<_>>())
            };
            let running: Vec<_> = (0..6).map(some).collect();
            let done = running.into_iter().map(|r| r.join().unwrap());
            done.flatten().collect()
        });
        all.sort_by_key(|c| c.made.number);
        all.truncate(COUNT as usize);
        assert_eq!(all.len() as u64, COUNT);
        all
    })
}

/// Champ par champ, sans `..` : un champ ajouté à l'espèce doit être comparé ici.
fn assert_same(told: &str, a: &Species, b: &Species) {
    let Species {
        number,
        seed,
        tries,
        level,
        climate,
        traits,
        recipe,
        mass_g,
        size,
        presence,
        stature,
        breed,
        quirk,
        trunk,
        front,
        posture,
        legs,
        tail,
        veils,
        cover,
        hide,
        grain,
        belly,
        menace,
        facts,
    } = a;
    assert_eq!((number, seed), (&b.number, &b.seed), "{told}");
    assert_eq!((tries, level), (&b.tries, &b.level), "{told}");
    assert_eq!((climate, traits), (&b.climate, &b.traits), "{told}");
    assert_eq!(encode(recipe), encode(&b.recipe), "{told}");
    assert_eq!((mass_g, legs), (&b.mass_g, &b.legs), "{told}");
    assert_eq!((size, presence), (&b.size, &b.presence), "{told}");
    assert_eq!((stature, breed), (&b.stature, &b.breed), "{told}");
    assert_eq!((quirk, trunk), (&b.quirk, &b.trunk), "{told}");
    assert_eq!((front, posture), (&b.front, &b.posture), "{told}");
    assert_eq!((tail, veils), (&b.tail, &b.veils), "{told}");
    assert_eq!((cover, hide), (&b.cover, &b.hide), "{told}");
    assert_eq!((grain, belly), (&b.grain, &b.belly), "{told}");
    assert_eq!((menace, facts), (&b.menace, &b.facts), "{told}");
}

#[test]
fn five_hundred_species_come_back_whole() {
    let mut sizes = Vec::new();
    let mut skipped = 0;
    for c in cases() {
        let told = format!("{} {}", c.made.number, c.made.seed);
        let sheet = c.sheet();
        let bytes = sheet.write();
        let read = Sheet::read(&bytes).unwrap();
        assert_eq!(read, sheet, "{told}");
        assert_eq!(read.write(), bytes, "{told}");
        assert_eq!(u32::from(read.species_version), SPECIES_VERSION);
        assert_same(&told, &c.made, &read.species().unwrap());
        sizes.push(bytes.len());
        skipped += u32::from(c.made.seed != c.asked);
    }
    sizes.sort_unstable();
    let (least, half, most) = (sizes[0], sizes[sizes.len() / 2], sizes[sizes.len() - 1]);
    println!("SHEET: {COUNT} species, {least} / {half} / {most} bytes, {skipped} on a later seed");
    assert!(
        most <= 160 + creature_core::codec::MAX_ENCODED_BYTES,
        "{most}"
    );
}

/// Règle 25 : la graine demandée et non celle du corps, l'écart ramené, les traits, et la référence figée.
#[test]
fn a_sheet_answers_only_its_own_draw() {
    for c in cases() {
        let sheet = Sheet::read(&c.sheet().write()).unwrap();
        let asks = |change: fn(&mut Draw)| {
            let mut draw = c.draw();
            change(&mut draw);
            sheet.answers(&draw, &c.player)
        };
        assert!(asks(|_| ()));
        // Les règles comptent jusqu'à deux crans d'écart, un corps n'en montre qu'un.
        assert!(asks(|d| d.level *= 2));

        assert!(!asks(|d| d.seed ^= 1));
        assert!(!asks(|d| d.climate.fur += 1));
        assert!(!asks(|d| d.level = i32::from(d.level == 0)));
        assert!(!asks(|d| d.traits.size ^= 1));
        assert!(!asks(|d| d.traits.speed ^= 1));
        assert!(!asks(|d| d.traits.defence ^= 1));
        assert!(!asks(|d| d.traits.tempo ^= 1));
        assert!(!asks(|d| d.traits.flesh ^= 1));
        assert!(!asks(|d| d.traits.light ^= 1));
    }
}

/// Une statistique du joueur retouchée après coup : la référence recalculée ne trouve plus la fiche,
/// la figée, relue de la partie, la trouve toujours.
#[test]
fn a_frozen_player_still_finds_its_beasts() {
    let c = &cases()[0];
    let kept = write_reference(&c.player);
    let computed = Reference {
        sprint_mm_s: c.player.sprint_mm_s + 40,
        ..c.player
    };
    let frozen = read_reference(&kept).unwrap();
    assert_eq!(frozen, c.player);
    let sheet = Sheet::read(&c.sheet().write()).unwrap();
    let ask = |player| sheet.answers(&c.draw(), player);
    assert!(ask(&frozen));
    assert!(!ask(&computed));

    assert_eq!(kept.len(), REFERENCE_BYTES);
    assert_eq!(read_reference(&kept[1..]), None);
    assert_eq!(read_reference(&[&kept[..], &[0]].concat()), None);
    // Une valeur folle est ramenée, et le reste ensuite.
    let wild = read_reference(&[0xFF; REFERENCE_BYTES]).unwrap();
    assert_eq!(read_reference(&write_reference(&wild)), Some(wild));
    assert!(wild.met_menace() > 0);
}

/// Rien de ce qui se lit ne fait tomber ce qui s'en sert.
fn use_up(bytes: &[u8]) -> bool {
    let Ok(sheet) = Sheet::read(bytes) else {
        return false;
    };
    let held: usize = sheet.unknown.iter().map(|(_, value)| value.len()).sum();
    assert!(sheet.recipe.len() + held <= bytes.len());
    assert!((-1..=1).contains(&sheet.level) && sheet.facts.len() <= 4);
    sheet.player.met_menace();
    assert_eq!(Sheet::read(&sheet.write()).as_ref(), Ok(&sheet));
    sheet.species().is_ok()
}

#[test]
fn broken_bytes_never_panic() {
    let c = &cases()[1];
    let bytes = c.sheet().write();
    for len in 0..bytes.len() {
        assert_eq!(
            Sheet::read(&bytes[..len]),
            Err(SheetError::Damaged),
            "{len}"
        );
    }
    let mut longer = bytes.clone();
    longer.push(0);
    assert_eq!(Sheet::read(&longer), Err(SheetError::Damaged));
    let mut whole = 0;
    for at in 0..bytes.len() {
        for turned in [0x01, 0x80, 0xFF] {
            let mut bent = bytes.clone();
            bent[at] ^= turned;
            whole += u32::from(use_up(&bent));
        }
    }
    let mut rng = SplitMix64::new(35);
    for round in 0..4_000 {
        let source = cases()[rng.range(0, 499) as usize].sheet().write();
        let mut bent = source;
        for _ in 0..rng.range(1, 12) {
            let at = rng.range(0, bent.len() as i32 - 1) as usize;
            bent[at] = rng.next_u64() as u8;
        }
        if round % 4 == 0 {
            bent.truncate(rng.range(0, bent.len() as i32) as usize);
        }
        whole += u32::from(use_up(&bent));
    }
    assert!(whole > 100, "{whole}");
    assert!(!use_up(&[]) && !use_up(&[0xFF; 64]) && !use_up(&[1; 4_096]));
}

#[test]
fn versions_and_lengths_are_not_taken_on_trust() {
    let sheet = cases()[2].sheet();
    let bytes = sheet.write();
    let with = |version: u16| {
        let mut other = bytes.clone();
        other[..2].copy_from_slice(&version.to_le_bytes());
        Sheet::read(&other)
    };
    assert_eq!(with(0), Err(SheetError::Damaged));
    assert_eq!(
        with(SHEET_VERSION + 1),
        Err(SheetError::Newer(SHEET_VERSION + 1))
    );
    assert_eq!(with(u16::MAX), Err(SheetError::Newer(u16::MAX)));

    let at = bytes.len() - sheet.recipe.len() - 2;
    let len = sheet.recipe.len() as u16;
    assert_eq!(bytes[at..at + 2], len.to_le_bytes());
    for lie in [0, 1, len - 1, len + 1, u16::MAX] {
        let mut lying = bytes.clone();
        lying[at..at + 2].copy_from_slice(&lie.to_le_bytes());
        // Plus courte, la recette laisse des octets qui se lisent comme une queue : au pire le corps
        // est refusé.
        assert!(!use_up(&lying), "{lie}");
    }
}

/// Un code qu'une version suivante aura ajouté : cuir et taches, et la bête s'ouvre.
#[test]
fn an_unknown_code_reads_as_a_safe_one() {
    let mut sheet = cases()[3].sheet();
    (sheet.cover, sheet.hide.motif) = (Cover::Leather, Motif::Spots);
    let bytes = sheet.write();
    let place = |other: &Sheet| {
        let other = other.write();
        let changed: Vec<usize> = (0..bytes.len())
            .filter(|k| other[*k] != bytes[*k])
            .collect();
        assert_eq!(changed.len(), 1);
        changed[0]
    };
    let mut scaly = sheet.clone();
    scaly.cover = Cover::Scales;
    let mut banded = sheet.clone();
    banded.hide.motif = Motif::Bands;
    let mut unknown = bytes.clone();
    for at in [place(&scaly), place(&banded)] {
        unknown[at] = 200;
    }
    let read = Sheet::read(&unknown).unwrap();
    assert_eq!(read, sheet);
    assert!(read.species().is_ok());
}

/// Ce qu'une version suivante ajoute au bout est ignoré, et rendu.
#[test]
fn numbered_fields_are_ignored_and_kept() {
    let sheet = cases()[4].sheet();
    let mut bytes = sheet.write();
    let bare = bytes.len();
    for (number, value) in [(7u16, &[1u8, 2, 3][..]), (900, &[]), (7, &[9; 300])] {
        bytes.extend(number.to_le_bytes());
        bytes.extend((value.len() as u16).to_le_bytes());
        bytes.extend(value);
    }
    let read = Sheet::read(&bytes).unwrap();
    assert_eq!(read.unknown.len(), 3);
    assert_eq!(read.write(), bytes);
    assert_same("tail", &cases()[4].made, &read.species().unwrap());

    for lie in [4u16, 2, 60_000] {
        let mut lying = bytes.clone();
        lying[bare + 2..bare + 4].copy_from_slice(&lie.to_le_bytes());
        use_up(&lying);
        // Un seul champ, dont la longueur ment.
        lying.truncate(bare + 7);
        assert_eq!(Sheet::read(&lying), Err(SheetError::Damaged), "{lie}");
    }
}

/// Une recette que le code n'accepte plus : la fiche se lit, le corps est refusé, les octets restent.
#[test]
fn a_refused_body_keeps_its_sheet() {
    let sheet = cases()[5].sheet();
    let bytes = sheet.write();
    let start = bytes.len() - sheet.recipe.len();
    // Le format de la recette, puis le parent du deuxième os.
    for at in [4, 6 + 37] {
        let mut refused = bytes.clone();
        refused[start + at] = 250;
        let read = Sheet::read(&refused).unwrap();
        assert!(read.species().is_err());
        assert_eq!((read.cover, read.breed), (sheet.cover, sheet.breed));
        assert_eq!(read.facts, sheet.facts);
        assert_eq!(read.recipe, refused[start..]);
        assert_eq!(read.write(), refused);
    }
}

/// Le livre d'une partie : aller et retour exacts, et une fiche qu'on ne sait pas lire n'est ni perdue ni
/// remplacée.
#[test]
fn a_book_comes_back_whole() {
    let player = cases()[0].player;
    let mut book = Book::new(&player);
    let same = cases().iter().filter(|c| c.player == player);
    for c in same.clone() {
        assert!(book.keep(&c.made, c.asked));
        assert!(!book.keep(&c.made, c.asked));
    }
    let bytes = book.write();
    let read = Book::read(&bytes).unwrap();
    assert_eq!((read.player(), read.len()), (player, same.clone().count()));
    assert_eq!((&read, read.write()), (&book, bytes.clone()));
    for c in same.clone() {
        let (number, draw) = (c.made.number, c.draw());
        let Found::Kept(found) = read.find(number, &draw) else {
            panic!("{number}");
        };
        assert_same("book", &c.made, &found);
        let other = Draw {
            seed: draw.seed ^ 1,
            ..draw
        };
        assert!(matches!(read.find(number, &other), Found::Stale));
        assert!(!matches!(read.find(number + 1, &draw), Found::Kept(_)));
    }

    // Deux fiches suffisent à casser chaque octet.
    let mut small = Book::new(&player);
    for c in same.clone().take(2) {
        small.keep(&c.made, c.asked);
    }
    let bytes = small.write();
    for len in 0..bytes.len() {
        assert_eq!(Book::read(&bytes[..len]), Err(SheetError::Damaged));
    }
    for at in 0..bytes.len() {
        let mut bent = bytes.clone();
        bent[at] ^= 0x10;
        assert_eq!(Book::read(&bent), Err(SheetError::Damaged));
        // La somme refaite : ce qui passe se lit, ou se refuse, sans tomber.
        if let Ok(mut book) = Book::read(&sealed(&bent)) {
            let c = same.clone().next().unwrap();
            book.find(c.made.number, &c.draw());
            assert_eq!(Book::read(&book.write()), Ok(book.clone()));
            book.drop_damaged();
            assert_eq!(Book::read(&book.write()), Ok(book));
        }
    }
    let mut newer = bytes.clone();
    newer[4..6].copy_from_slice(&(BOOK_VERSION + 1).to_le_bytes());
    let newer = Book::read(&sealed(&newer));
    assert_eq!(newer, Err(SheetError::Newer(BOOK_VERSION + 1)));
}

/// La fiche d'un jeu plus récent, ou au corps refusé : rien à montrer, et rien de perdu.
#[test]
fn a_sheet_out_of_reach_stays_in_its_book() {
    let c = &cases()[0];
    let mut book = Book::new(&c.player);
    book.keep(&c.made, c.asked);
    let sheet = c.sheet().write();
    let bytes = book.write();
    let start = bytes.len() - 8 - sheet.len();
    assert_eq!(bytes[start..bytes.len() - 8], sheet);
    let body = sheet.len() - c.sheet().recipe.len();
    for at in [0, body + 4] {
        let mut bent = bytes.clone();
        bent[start + at] = 250;
        let mut read = Book::read(&sealed(&bent)).unwrap();
        assert!(matches!(
            read.find(c.made.number, &c.draw()),
            Found::OutOfReach
        ));
        assert!(read.drop_damaged().is_empty());
        assert!(!read.keep(&c.made, c.asked));
        assert_eq!(read.write(), sealed(&bent));
    }
}

/// Dans un livre sain, une fiche abîmée ou rangée sous un autre numéro se nomme, et sort du livre. Deux
/// fiches au même numéro : on ne sait pas laquelle croire, le livre est refusé.
#[test]
fn a_damaged_sheet_is_named() {
    let c = &cases()[0];
    let mut book = Book::new(&c.player);
    book.keep(&c.made, c.asked);
    let bytes = book.write();
    // Après l'en-tête du livre : le numéro, la longueur, puis la version de la fiche.
    let first = 6 + REFERENCE_BYTES + 2;
    let number = c.made.number;
    assert_eq!(bytes[first..first + 4], number.to_le_bytes());
    for (at, value, told) in [(first + 8, 0, number), (first, 77, 77)] {
        let mut bent = bytes.clone();
        bent[at] = value;
        let mut read = Book::read(&sealed(&bent)).unwrap();
        assert!(matches!(read.find(told, &c.draw()), Found::Stale));
        assert_eq!(read.drop_damaged(), [told]);
        assert!(matches!(read.find(told, &c.draw()), Found::Nothing));
        let mut made = c.made.clone();
        made.number = told;
        assert!(read.keep(&made, c.asked));
        assert!(read.drop_damaged().is_empty());
        assert!(matches!(read.find(told, &c.draw()), Found::Kept(_)));
    }

    let end = bytes.len() - 8;
    let mut twins = [&bytes[..end], &bytes[first..end], &[0; 8]].concat();
    twins[first - 2] = 2;
    assert_eq!(Book::read(&sealed(&twins)), Err(SheetError::Damaged));
    twins[first + (end - first)] += 1;
    assert_eq!(Book::read(&sealed(&twins)).unwrap().len(), 2);
}

/// Les mêmes octets, somme refaite.
fn sealed(bytes: &[u8]) -> Vec<u8> {
    let mut out = bytes[..bytes.len() - 8].to_vec();
    let sum = out.iter().fold(0xCBF2_9CE4_8422_2325_u64, |sum, byte| {
        (sum ^ u64::from(*byte)).wrapping_mul(0x0000_0100_0000_01B3)
    });
    out.extend(sum.to_le_bytes());
    out
}

/// Une fiche écrite le 26/12/2026 (fiche et recette des versions de ce jour). **Ne jamais
/// la refaire** : si elle ne se relit plus, les parties et les bestiaires des joueurs non plus.
const FROZEN: &str = "\
    01000200100000003171ca264a42018d3171ca264a42018dff030101020f0223071907b58907000000000074\
    0e010000000000c9240000370600008f2d000001000000000030231c96755202858c00008fe70000a50482a6\
    f258e601003a332e8e019001bc032303040e00070c000100378a010000000000020114000000ff08740e0000\
    010000000000000000000000001c025050474c030eff000000f87fd7005c009200a5001e1400123380401233\
    8040000000000000000000000000000000000b81c80054004000a5001e14000f3380400f3380400000000000\
    000000000000000100ff000081c80040001600a5001e14000f3380400f338040000000000000000000000000\
    0000ff00007ff6009200a400a5001e140012338040123380400000000000000000000001400300ff00137fc7\
    00a4008600a5001e140012338040123380400000000000000000000000000400ff007f7f91007a004900a500\
    1e14000f3380400f3380400000000000000000000000000500ff007f45a10049003400a5001e14000f338040\
    0f3380400000000000000000000000000600ff007f408f0034002d00a5001e14000f3380400f338040000000\
    0000000000000000000700ff00d67f3b013e001500a5001e14000f3380400f33804000000000000000000000\
    00000003997ffc006f005b005400a5036c140139935f5a283c803c0000000000000000000000000901ff08b3\
    7fe80043004b00a5006c140139935f5a283c803c0000000000000000000000000a01fff3818f6c0148001b00\
    a5016c140139935f5a283c803c0000000000000000000000000b01fffb81333e011e001900a5016c14013993\
    5f5a283c803c0000000000000000000000000c01ff06fc7f74011b000e00a5016c140139935f5a283c803c00\
    0000000002210e2300000002020108cd802500000208661f180001";

fn unhex(text: &str) -> Vec<u8> {
    let pairs = text.as_bytes().chunks(2);
    pairs
        .map(|two| u8::from_str_radix(std::str::from_utf8(two).unwrap(), 16).unwrap())
        .collect()
}

#[test]
fn a_sheet_of_the_first_day_still_reads() {
    let bytes = unhex(FROZEN);
    let sheet = Sheet::read(&bytes).unwrap();
    assert_eq!(sheet.write(), bytes);
    assert_eq!(
        (sheet.species_version, sheet.number, sheet.level),
        (2, 16, -1)
    );
    let seed = 10_160_475_120_570_364_209;
    assert_eq!((sheet.seed, sheet.asked), (seed, seed));
    let climate = Climate {
        habitat: Habitat::TemperateForest,
        fat: 1,
        fur: 1,
        limbs: 2,
    };
    let player = Reference {
        mass_g: 494_005,
        menace: 69_236,
        sprint_mm_s: 9_417,
        height_mm: 1_591,
        bulk_cm2: 11_663,
        mouth_mm: 1,
        flies: false,
    };
    let traits = SpeciesTraits {
        size: 15,
        speed: 2,
        defence: 35,
        tempo: 7,
        flesh: 25,
        light: 7,
    };
    assert_eq!((sheet.traits, sheet.mass_g), (traits, 100_919));
    let draw = Draw {
        seed,
        climate,
        level: -2,
        traits,
    };
    assert!(sheet.answers(&draw, &player));
    assert_eq!((sheet.stature, sheet.breed), (Stature::Wader, "stilt"));
    assert_eq!((sheet.quirk, sheet.trunk), (Quirk::Plain, Trunk::Keel));
    assert_eq!(
        (sheet.front, sheet.posture),
        (Front::Taper, Posture::Zigzag)
    );
    assert_eq!((sheet.tail, sheet.veils), (Tail::Short, 0));
    let hide = Hide {
        base: [48, 35, 28],
        accent: [150, 117, 82],
        motif: Motif::Mesh,
        feed_ppm: 35_973,
        kill_ppm: 59_279,
        axis_pm: 1_189,
        seed: 1_492_297_346,
        relief_pm: 486,
        down: false,
    };
    assert_eq!((sheet.cover, sheet.hide), (Cover::Leather, hide));
    let grain = Grain {
        grain_pm: 398,
        depth_pm: 400,
        gloss_pm: 956,
        density_pm: 803,
    };
    assert_eq!((sheet.grain, sheet.belly), (grain, [58, 51, 46]));
    let facts = sheet.facts.iter().map(|f| (f.key, f.value, f.sign));
    assert_eq!(
        facts.collect::<Vec<_>>(),
        [("mass", 20, -1), ("jaw", 3_700, 1)]
    );
    assert!(sheet.species().is_ok());
}

/// La seconde, du même jour : une espèce d'une graine suivante, où chaque couple de champs voisins de
/// même forme diffère. **Ne jamais la refaire** non plus.
const LATER: &str = "\
    0100030032000000d6db25909c80ec1466db25909c80ec14010b0300012725141e31449c1d04000000000097\
    bb0000000000009e300000d90700006d1900008a0000000004301f1a0a0f0d000c87000039f70000f2033b04\
    893e9803003028254c008e029202c40109170001080101001b6a1c00000000000401b2020000010426000000\
    010308000000010625000000ffd8035050474c031aff000000157ffa00d0003b01a5001e1400123380401233\
    804000000000000000000020000000000000cd81bb0078005b00a5001e14000f3380400f3380400000000000\
    000000000c00000100ff00b48187005b002700a5001e14000f3380400f338040000000000000000000090000\
    0000ff00fe7f86013b017401a5001e140012338040123380400000000000000000002605300300ff00f87f6f\
    0174017601a5001e140012338040123380400000000000000000002603300400ff00fa7fea0076013b01a500\
    1e140012338040123380400000000000000000002600000500ff00087ff7002301e200a5001e14000f338040\
    0f3380400000000000000000001d00000600ff000b7fb600e2009200a5001e14000f3380400f338040000000\
    0000000000001700000700ff00d87f2b039f006500a5001e14000f3380400f33804000000000000000000010\
    000005031e7ffb00a801ff007d00a5036c1400003380400f33804000000000000000000000000005033f7fa6\
    3e1901be00b300a5036c1400a04ad25a283c803c0000000000000000000000000a01ff0681af3b01cb008a00\
    a5006c1400a04ad25a283c803c0000000000000000000000000b01fff98111b2018a005b00a5016c1400a04a\
    d25a283c803c0000000000000000000000000c01ff08815d600056005300a5016c1400a04ad25a283c803c00\
    00000000000000000000000d01ff06d77f750053002f00a5016c1400a04ad25a283c803c0000000000033717\
    2300000005035b347fd7bd0149000800a5036c1400003380400f338040000000000000000000030000040300\
    7ff800d90101017d00a5036c1400003380400f33804000000000000000000000000004036c347fd9d9014900\
    0800a5036c1400003380400f33804000000000000000000003000003037d357fd2d90149000800a5036c1400\
    003380400f33804000000000000000000003000000038e397fb6bd0149000800a5036c1400003380400f3380\
    400000000000000000000300000003aa7f9e0e0401be00b900a5036c1400a04ad25a283c803c000000000000\
    0000000000001401ff048142b201c3007d00a5006c1400a04ad25a283c803c00000000000000000000000015\
    01fff881aaa8017a004600a5016c1400a04ad25a283c803c0000000000000000000000001601ff05c27f9900\
    46004600a5016c1400a04ad25a283c803c0000000000000000000000001701ff07dd7f600046002c00a5016c\
    1400a04ad25a283c803c0000000000033717230000000003e07ffb005f01d0006300a5036c1400003380400f\
    33804000000000000000000000000002020108cd80940000020869283c0001";

#[test]
fn a_sheet_of_a_later_seed_still_reads() {
    let bytes = unhex(LATER);
    let sheet = Sheet::read(&bytes).unwrap();
    assert_eq!(sheet.write(), bytes);
    assert_eq!((sheet.species_version, sheet.number), (3, 50));
    // Le premier plan ne tenait pas : deux sauts de graine.
    let asked = 1_507_721_385_183_927_142;
    assert_eq!((sheet.seed, sheet.asked), (asked + 2 * STEP, asked));
    let draw = Draw {
        seed: asked,
        climate: Climate {
            habitat: Habitat::Volcanic,
            fat: 3,
            fur: 0,
            limbs: 1,
        },
        level: 1,
        traits: SpeciesTraits {
            size: 39,
            speed: 37,
            defence: 20,
            tempo: 30,
            flesh: 49,
            light: 68,
        },
    };
    let player = Reference {
        mass_g: 269_724,
        menace: 48_023,
        sprint_mm_s: 12_446,
        height_mm: 2_009,
        bulk_cm2: 6_509,
        mouth_mm: 138,
        flies: false,
    };
    assert!(sheet.answers(&draw, &player));
    let own = Draw {
        seed: sheet.seed,
        ..draw
    };
    assert!(!sheet.answers(&own, &player));
    let hide = Hide {
        base: [48, 31, 26],
        accent: [10, 15, 13],
        motif: Motif::Spots,
        feed_ppm: 34_572,
        kill_ppm: 63_289,
        axis_pm: 1_010,
        seed: 1_049_166_907,
        relief_pm: 920,
        down: false,
    };
    assert_eq!((sheet.cover, sheet.hide), (Cover::Plates, hide));
    let grain = Grain {
        grain_pm: 76,
        depth_pm: 654,
        gloss_pm: 658,
        density_pm: 452,
    };
    assert_eq!((sheet.grain, sheet.belly), (grain, [48, 40, 37]));
    assert_eq!((sheet.stature, sheet.breed), (Stature::Digger, "badger"));
    assert_eq!((sheet.quirk, sheet.trunk), (Quirk::Plain, Trunk::Slab));
    assert_eq!(
        (sheet.front, sheet.posture),
        (Front::Snout, Posture::Pillar)
    );
    assert_eq!((sheet.tail, sheet.veils), (Tail::Short, 0));
    assert_eq!(sheet.mass_g, 1_862_171);
    let facts = sheet.facts.iter().map(|f| (f.key, f.value, f.sign));
    assert_eq!(
        facts.collect::<Vec<_>>(),
        [
            ("mass", 690, 1),
            ("armour", 38, 1),
            ("spikes", 8, 1),
            ("sprint", 37, -1)
        ]
    );
    assert!(sheet.species().is_ok());
}
