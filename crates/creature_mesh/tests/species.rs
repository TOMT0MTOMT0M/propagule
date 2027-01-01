//! Les espèces du monde (spec 018, règles 1 à 7, 47 et 48).

use creature_core::capabilities::Flight;
use creature_core::{encode, Capabilities, Part, PartKind, SegmentKind, SplitMix64};
use creature_mesh::anatomy::{horns, pieces};
use creature_mesh::fauna::{
    breed_lives_in, species_body, Hide, Presence, Quirk, Silhouette, SpeciesTraits, Stature,
};
use creature_mesh::heads::{Face, Head};
use creature_mesh::looks::Lands;
use creature_mesh::rig::BodyPlan;
use creature_mesh::robe::Robe;
use creature_mesh::samples::{rebuilt, Build};
use creature_mesh::species::{
    draw, gap, is_hidden, is_reserved, lightness, species, species_from, species_of, Climate,
    Cover, Habitat, Reference, Species, CLOSE_HIDES, LEAST_GAP, LEAST_LIGHT, LEAST_PELT_LIGHT,
    LEAST_SHAPE_GAP, LIGHTEST, SPECIES_VERSION, TRIES,
};
use creature_mesh::{build, families, HeadKind, Quality, Skeleton};
use std::sync::OnceLock;

const COUNT: u32 = 20;
/// L'exemple `species -- monde 200` en fait 200.
const WORLDS: u64 = 40;

fn player() -> Reference {
    Reference::ORDINARY
}

/// La dalle : 230 kg.
fn heavy() -> Reference {
    Reference::of(&families::slab().unwrap())
}

/// Les cent premières faunes de vingt, tirées une seule fois pour tous les tests.
fn worlds() -> &'static [Vec<Species>] {
    static ALL: OnceLock<Vec<Vec<Species>>> = OnceLock::new();
    ALL.get_or_init(|| faunas(100))
}

fn faunas(worlds: u64) -> Vec<Vec<Species>> {
    let player = player();
    let mut all: Vec<(u64, Vec<Species>)> = std::thread::scope(|scope| {
        let some = |t: u64| {
            let mine = (t..worlds).step_by(6);
            scope.spawn(move || mine.map(|w| (w, draw(w, COUNT, &player))).collect())
        };
        let running: Vec<_> = (0..6).map(some).collect();
        let done = running.into_iter().map(|r| r.join().unwrap());
        done.flat_map(|v: Vec<_>| v).collect()
    });
    all.sort_by_key(|(world, _)| *world);
    all.into_iter().map(|(_, fauna)| fauna).collect()
}

fn bytes(all: &[Species]) -> Vec<(Vec<u8>, Hide, u64)> {
    let of = |s: &Species| (encode(&s.recipe), s.hide, s.menace);
    all.iter().map(of).collect()
}

/// Teinte en degrés, et écart entre canaux.
fn hue([r, g, b]: [u8; 3]) -> (i32, i32) {
    let [r, g, b] = [r, g, b].map(i32::from);
    let (hi, lo) = (r.max(g).max(b), r.min(g).min(b));
    let span = (hi - lo).max(1);
    let turn = match hi {
        _ if hi == r => 60 * (g - b) / span,
        _ if hi == g => 120 + 60 * (b - r) / span,
        _ => 240 + 60 * (r - g) / span,
    };
    (turn.rem_euclid(360), hi - lo)
}

/// Règles 3 et 4. Dans un même milieu : ni même plan, ni fonds voisins, sans exception.
fn never_mistaken(s: &Species, o: &Species, told: &str) {
    assert!(gap(s, o) >= LEAST_GAP, "{told}");
    // L'écart des fonds, refait ici : l'essai ne demande rien à la règle qu'il juge.
    let ((a, vivid), (b, bright)) = (hue(s.hide.base), hue(o.hide.base));
    let turn = (a - b).rem_euclid(360);
    let turned = vivid.min(bright) >= 12 && turn.min(360 - turn) >= 40;
    let light = (lightness(s.hide.base) - lightness(o.hide.base)).abs();
    // Deux poils : vingt-deux points de clarté, ou un autre motif de loin.
    let pelts = s.cover == Cover::Down && o.cover == Cover::Down;
    let apart = if pelts {
        light >= LEAST_PELT_LIGHT || s.far() != o.far()
    } else {
        turned || light >= LEAST_LIGHT
    };
    if s.climate.habitat == o.climate.habitat {
        let grounds = (s.hide.base, o.hide.base);
        assert!(!s.same_plan(o), "{told}");
        assert!(apart, "{told} {grounds:?}");
    } else {
        let shaped = s.trunk != o.trunk && s.shape_gap(o) >= LEAST_SHAPE_GAP;
        let robed = s.hide_gap(o) >= CLOSE_HIDES || (pelts && apart);
        assert!(robed || shaped, "{told}");
    }
}

/// Une planète de quarante espèces, puis plus que de couples d'un tronc et d'un avant : une espèce
/// peut manquer, jamais deux ne se confondent. Ce qui manque alors est une couleur : dans un même milieu, les
/// fonds de robe s'épuisent (lot L6).
#[test]
fn a_whole_planet_has_no_lookalikes() {
    let player = player();
    let mut lost = 0;
    for (world, count) in [(0, 40), (1, 40), (2, 40), (3, 52), (4, 48), (5, 48)] {
        let all = draw(world, count, &player);
        let missing = count as usize - all.len();
        lost += missing;
        assert!(missing <= 3, "{world}: {missing} missing");
        for (i, s) in all.iter().enumerate() {
            for o in &all[..i] {
                never_mistaken(s, o, &format!("{world}/{} / {}", s.number, o.number));
            }
        }
    }
    assert!(lost <= 5, "{lost} missing");
}

/// Forêt humide : du vert et du brun, au fond comme au motif.
#[test]
fn rainforest_robes_are_green_or_brown() {
    let player = player();
    for seed in 0..200 {
        let climate = Climate::draw(Habitat::Rainforest, &mut SplitMix64::new(seed));
        let Some(s) = species(seed, climate, 0, &player) else {
            continue;
        };
        for color in [s.hide.base, s.hide.accent] {
            let (turn, vivid) = hue(color);
            assert!(
                vivid < 12 || (15..=175).contains(&turn),
                "{seed}: {color:?}"
            );
        }
    }
}

/// On trouve les yeux : un sixième de la largeur de la tête au moins. Une égale ou une plus forte ne se
/// perd pas dans l'herbe. Et l'on ne dit une cuirasse que si elle se voit.
#[test]
fn a_species_is_seen_and_looks_back() {
    for s in worlds().iter().flatten() {
        let told = format!("{} {:?} {:?}", s.seed, s.stature, s.front);
        let eyes = s.recipe.parts().iter().filter(|p| p.kind == PartKind::Eye);
        let big = eyes.clone().map(|p| p.size).max().unwrap_or(0);
        let skull = eyes.clone().map(|p| usize::from(p.place.segment)).next();
        let skull = &s.recipe.segments()[skull.unwrap()];
        // La tête, ou le mât qui la surmonte.
        let wide = 2 * skull.radius_start.max(skull.radius_end);
        assert!(big * 6 >= wide, "{told}: {big} on {wide}");
        assert!(
            s.level < 0 || !is_hidden(s.hide.base, s.hide.accent),
            "{told}: {:?} {:?}",
            s.hide.base,
            s.hide.accent
        );
        for f in s.facts.iter().filter(|f| f.key == "armour") {
            assert!(f.value >= 3, "{told}: {}", f.value);
        }
    }
}

/// Après une couvée, le joueur a un autre corps : la référence sauvegardée rend la même faune.
#[test]
fn a_saved_reference_keeps_the_fauna() {
    let saved = player();
    let fields = [
        saved.mass_g,
        saved.menace,
        saved.sprint_mm_s,
        saved.height_mm,
        saved.bulk_cm2,
        saved.mouth_mm,
    ];
    let before = draw(5, COUNT, &saved);
    let grown = Reference::of(&families::slab().unwrap());
    assert_ne!(grown, saved);
    assert_ne!(bytes(&before), bytes(&draw(5, COUNT, &grown)));
    let [mass_g, menace, sprint_mm_s, height_mm, bulk_cm2, mouth_mm] = fields;
    let loaded = Reference {
        mass_g,
        menace,
        sprint_mm_s,
        height_mm,
        bulk_cm2,
        mouth_mm,
        flies: saved.flies,
    };
    assert_eq!(bytes(&before), bytes(&draw(5, COUNT, &loaded)));
}

#[test]
fn a_fauna_is_viable_and_nobody_is_mistaken_for_another() {
    let player = player();
    for (world, all) in (0..WORLDS).zip(worlds()) {
        assert_eq!(all.len(), COUNT as usize);
        for (i, s) in all.iter().enumerate() {
            let told = format!("{world}/{} {:?} {:?}", s.number, s.trunk, s.front);
            let c = Capabilities::of(&s.recipe);
            assert!(!c.ground.fragile, "{told}");
            assert!(
                c.ground.sprint_mm_s >= 500 || c.swim.surface_mm_s >= 400,
                "{told}"
            );
            assert!(!is_reserved(s.hide.base), "{told} {:?}", s.hide);
            assert!(!is_reserved(s.hide.accent), "{told} {:?}", s.hide);
            assert!(s.hide.axis_pm >= 1_000 && s.facts.len() <= 4, "{told}");
            for o in &all[..i] {
                let told = format!("{told} / {} {}", o.number, gap(s, o));
                assert!(!s.same_plan(o), "{told}");
                never_mistaken(s, o, &told);
            }
        }
        if world < 2 {
            assert_eq!(bytes(all), bytes(&draw(world, COUNT, &player)));
            // La graine, les traits, le climat et le niveau suffisent à refaire l'espèce.
            let again = all
                .iter()
                .map(|s| species_from(s.seed, &s.traits, s.climate, s.level, &player).unwrap());
            assert_eq!(bytes(all), bytes(&again.collect::<Vec<_>>()));
            for s in all {
                assert!(build(&s.recipe, Quality::Preview).is_ok());
            }
        }
    }
}

/// Le niveau se voit : carrure, hauteur et masse face au joueur, sur cent faunes complètes, et les
/// menaces des trois niveaux ne se chevauchent pas.
#[test]
fn size_and_menace_sort_the_three_levels() {
    let player = player();
    let mut ranges = [(u64::MAX, 0); 3];
    for (world, all) in worlds().iter().enumerate() {
        assert_eq!(all.len(), COUNT as usize, "{world}");
        for level in -1..=1 {
            let held = all.iter().filter(|s| s.level == level).count();
            assert!((6..=7).contains(&held), "{world}: {held} at level {level}");
        }
        for s in all {
            assert_eq!(s.presence, Presence::of(&s.recipe));
            sized_as_its_level(s, &player, &format!("{world}/{}", s.number));
            let (low, high) = &mut ranges[(s.level + 1) as usize];
            (*low, *high) = ((*low).min(s.menace), (*high).max(s.menace));
        }
    }
    let [weak, even, strong] = ranges;
    assert!(weak.1 < even.0 && even.1 < strong.0, "{ranges:?}");
    let mine = player.menace;
    assert!(weak.1 < mine && mine < strong.0, "{mine} {ranges:?}");
}

/// Trois plans ni mammifère ni oiseau, tous différents : un seul à la taille du joueur ou au-dessus.
#[test]
fn a_fauna_has_three_strange_plans() {
    use Stature::{Armoured, Sprawled, Squat};
    for (world, all) in worlds().iter().enumerate() {
        let strange = |s: &&Species| matches!(s.stature, Armoured | Sprawled | Squat);
        let mut met: Vec<Stature> = all.iter().filter(strange).map(|s| s.stature).collect();
        let above = all.iter().filter(strange).filter(|s| s.level >= 0).count();
        met.sort();
        assert_eq!(met, [Armoured, Sprawled, Squat], "{world}");
        assert!(above <= 1, "{world}: {above}");
    }
}

/// Les arthropodes, et leurs masses à eux, en grammes (`Breed::mass_g`).
const JOINTED: [(&str, u64, u64); 7] = [
    ("ant", 1_000, 8_000),
    ("mantis", 1_500, 10_000),
    ("scarab", 2_000, 20_000),
    ("scolopendra", 3_000, 30_000),
    ("scorpion", 1_000, 15_000),
    ("spider", 1_000, 12_000),
    ("trundler", 3_000, 50_000),
];

/// Fermés au tirage (`Breed::drawn`).
const CLOSED: [&str; 8] = [
    "ant",
    "glider",
    "mantis",
    "scarab",
    "scolopendra",
    "scorpion",
    "spider",
    "trundler",
];

/// La place de ce bâti dans [`JOINTED`].
fn jointed_as(breed: &str) -> Option<usize> {
    JOINTED.iter().position(|j| j.0 == breed)
}

/// Des arthropodes de tous les bâtis, par la voie qui les nomme.
fn jointed(seeds: std::ops::Range<u64>, own: &Reference) -> Vec<Species> {
    let made = |(breed, ..): &(&'static str, u64, u64)| {
        let breed = *breed;
        (seeds.clone()).filter_map(move |seed| named(breed, seed, (seed % 13) as u8, own))
    };
    JOINTED.iter().flat_map(made).collect()
}

fn named(breed: &str, seed: u64, habitat: u8, own: &Reference) -> Option<Species> {
    let habitat = Habitat::from_code(habitat).unwrap();
    let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
    species_of(breed, seed, None, climate, -1, own)
}

/// Ni une faune de vingt, ni la graine d'une espèce du monde ouvert ne rend un bâti fermé, quel que soit le
/// corps du joueur ; nommé, il se bâtit toujours.
#[test]
fn a_closed_breed_is_never_drawn() {
    for s in worlds().iter().flatten() {
        assert!(!CLOSED.contains(&s.breed), "{}", s.breed);
    }
    for (name, own) in players() {
        for (seed, level) in (0..150).flat_map(|seed| [(seed, -1), (seed, 0), (seed, 1)]) {
            if let Some(s) = at_home(seed, (seed % 13) as u8, level, &own) {
                assert!(!CLOSED.contains(&s.breed), "{name}, {seed}: {}", s.breed);
            }
        }
        // Un volant ne se bâtit pas au-delà de 20 kg (spec 045, règle 5), même nommé.
        let light = own.mass_g * 20 / 100 < 10_000;
        for breed in CLOSED.into_iter().filter(|b| *b != "glider" || light) {
            let made = (0..10).find_map(|seed| named(breed, seed, Habitat::Savanna.code(), &own));
            assert_eq!(made.map(|s| s.breed), Some(breed), "{name}");
        }
    }
    // Une stature dont tous les bâtis sont fermés ne prend la place d'aucune autre.
    let kinds: [(Stature, &[&str]); 3] = [
        (Stature::Crown, &["spider", "scorpion"]),
        (Stature::Hexapod, &["scarab", "ant", "mantis"]),
        (Stature::Myriapod, &["scolopendra", "trundler"]),
    ];
    for (shut, breeds) in kinds {
        if breeds.iter().all(|b| CLOSED.contains(b)) {
            assert!(worlds().iter().flatten().all(|s| s.stature != shut));
        }
    }
    assert!(named("unknown", 1, Habitat::Savanna.code(), &player()).is_none());
}

/// Un arthropode a la masse de son bâti, jamais plus de 60 % du joueur ni plus menaçant que son niveau ne le
/// permet, quel que soit ce joueur et le niveau demandé. Les petites sont plus fréquentes.
#[test]
fn an_arthropod_keeps_its_own_mass() {
    const SEEDS: u64 = 60;
    let slab = families::slab().unwrap();
    let light = Reference::of(&rebuilt(&slab, &Build::uniform(280)).unwrap());
    assert!(light.mass_g < 10_000, "{}", light.mass_g);
    for own in [Reference::of(&slab), player(), light] {
        for (breed, low, high) in JOINTED {
            let high = high.min(own.mass_g * 60 / 100);
            // Le plafond a mangé la plage : lui seul compte, de sa moitié à lui.
            let crushed = high * 94 / 100 < low;
            let least = if crushed { high / 2 } else { low };
            // Là où les extrémités sont les plus longues, un cloporte ne tient pas sur ses courtes pattes.
            let fits = |seed: &u64| {
                let habitat = Habitat::from_code((seed % 13) as u8).unwrap();
                let limbs = Climate::draw(habitat, &mut SplitMix64::new(*seed)).limbs;
                breed != "trundler" || limbs < 3
            };
            let seeds: Vec<u64> = (0..SEEDS).filter(fits).collect();
            let made: Vec<Species> = (seeds.iter())
                .filter_map(|seed| named(breed, *seed, (seed % 13) as u8, &own))
                .collect();
            for s in &made {
                let told = format!("{breed} {}: {} g", s.seed, s.mass_g);
                assert_eq!((s.breed, s.level), (breed, -1), "{told}");
                assert!((least..=high).contains(&s.mass_g), "{told}");
                assert!(s.menace * 100 / own.met_menace() <= 72, "{told}");
            }
            let small = |s: &&Species| s.mass_g * 2 < least + high;
            let small = made.iter().filter(small).count();
            let told = format!(
                "{} g, {breed}: {} of {}, {small} small",
                own.mass_g,
                made.len(),
                seeds.len()
            );
            println!("{told}");
            assert!(made.len() * 10 >= seeds.len() * 9, "{told}");
            assert!(crushed || small * 2 > made.len(), "{told}");
        }
    }
    let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(1));
    let asked = species_of("spider", 1, None, climate, 1, &player()).unwrap();
    assert_eq!(asked.level, -1);
}

/// La famille d'un arthropode décide de sa tête, de son cou, de ses yeux et de sa couverture : rien d'un
/// vertébré. Yeux : (paires, impairs), au moins et au plus.
#[test]
fn an_arthropod_has_its_own_head() {
    const FAMILIES: [(&str, [usize; 2], usize); 7] = [
        ("spider", [4, 4], 0),
        ("scorpion", [3, 4], 0),
        ("scarab", [1, 1], 0),
        ("ant", [1, 1], 0),
        ("mantis", [2, 2], 1),
        ("scolopendra", [4, 4], 0),
        ("trundler", [1, 1], 0),
    ];
    let mut seen = [0; FAMILIES.len()];
    let small = jointed(0..60, &player());
    for s in worlds().iter().flatten().chain(&small) {
        let Some(k) = FAMILIES.iter().position(|f| f.0 == s.breed) else {
            let shelled = Skeleton::of(&s.recipe).shelled;
            assert!(!shelled, "{} {} walks on tubes", s.breed, s.seed);
            continue;
        };
        seen[k] += 1;
        let (breed, [least, most], lone) = FAMILIES[k];
        let told = format!("{breed} {} {:+}", s.seed, s.level);
        assert!(
            s.cover == Cover::Plates && !s.hide.down,
            "{told}: {:?}",
            s.cover
        );

        let eyes = s.recipe.parts().iter().filter(|p| p.kind == PartKind::Eye);
        let (twins, single): (Vec<&Part>, Vec<&Part>) = eyes.partition(|p| p.mirrored);
        assert!(
            (least..=most).contains(&twins.len()),
            "{told}: {}",
            twins.len()
        );
        assert_eq!(single.len(), lone, "{told}");
        let head = twins[0].place.segment;
        let own = |p: &&Part| p.place.segment == head;
        assert!(twins.iter().chain(&single).all(own), "{told}");

        // Aucun crâne de mammifère, quel que soit le régime.
        let skeleton = Skeleton::of(&s.recipe);
        assert!(skeleton.shelled, "{told}: legs of flesh");
        let at = |b: &creature_mesh::Bone| b.source == usize::from(head);
        let i = skeleton.bones.iter().position(at).unwrap();
        let skull = |kind| Head::of(Face::plain(kind), i, &skeleton.bones[i]).is_some();
        assert!(!HeadKind::ALL.into_iter().any(skull), "{told}");

        let all = s.recipe.segments();
        let skull = &all[usize::from(head)];
        let nape = usize::from(skull.parent.unwrap());
        match breed {
            // Une taille courte. Aucun os ne descend sous 20 mm.
            "ant" => assert!(all[nape].length <= (skull.length / 2 + 1).max(20), "{told}"),
            // Le prothorax porte les bras.
            "mantis" => {
                let chest = all[nape].parent;
                let arm = |b: &creature_core::Segment| b.kind == SegmentKind::Limb && b.mirrored;
                assert!(all.iter().any(|b| arm(b) && b.parent == chest), "{told}");
            }
            // La tête sort du corps sans se pincer.
            _ => assert!(
                all[nape].radius_end * 10 >= skull.radius_start * 6,
                "{told}"
            ),
        }
    }
    println!("arthropods: {seen:?}");
    assert!(seen.iter().sum::<usize>() >= 200, "{seen:?}");
    assert!(seen.iter().all(|n| *n > 0), "{seen:?}");
}

/// L'ancien tirage aussi : à trois paires de pattes, rien de dressé entre le corps et les yeux.
#[test]
fn an_old_body_on_six_legs_has_no_neck() {
    let mut seen = 0;
    for seed in 0..300 {
        let body = species_body(&SpeciesTraits::default(), seed);
        if Capabilities::of(&body).ground.legs < 6 {
            continue;
        }
        seen += 1;
        let all = body.segments();
        let eye = body.parts().iter().find(|p| p.kind == PartKind::Eye);
        let start = usize::from(eye.unwrap().place.segment);
        let up = |i: &usize| all[*i].parent.map(usize::from);
        for i in std::iter::successors(Some(start), up) {
            let [_, y, z] = all[i].direction.components().map(i32::from);
            assert!(y * 2 <= z.abs() * 3, "{seed}: bone {i}, {y} over {z}");
        }
    }
    assert!(seen >= 60, "{seen}");
}

/// L'espèce de cette graine, dans ce milieu.
fn at_home(seed: u64, habitat: u8, level: i32, own: &Reference) -> Option<Species> {
    let habitat = Habitat::from_code(habitat).unwrap();
    let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
    species(seed, climate, level, own)
}

/// Tous les bâtis (`BREEDS`), par ordre alphabétique, sauf ceux des seuls chasseurs (`creeper`, `gulper`,
/// `lurker`).
const BREEDS: [&str; 42] = [
    "ant",
    "badger",
    "bounder",
    "browser",
    "bruin",
    "bulwark",
    "burrower",
    "camelid",
    "courser",
    "delver",
    "duiker",
    "glider",
    "grazer",
    "hellbender",
    "hound",
    "hulk",
    "jerboa",
    "loper",
    "mantis",
    "monitor",
    "newt",
    "otter",
    "pelican",
    "prowler",
    "ratite",
    "rooter",
    "scarab",
    "scolopendra",
    "scorpion",
    "sloper",
    "soarer",
    "spider",
    "springer",
    "stalker",
    "stilt",
    "strider",
    "tatou",
    "tortoise",
    "trundler",
    "wader",
    "wallower",
    "weasel",
];

/// Une bête porte la matière de son animal, dans les treize milieux (spec 023, règle 16) : ni duvet sur une
/// tortue, un tatou ou un arthropode, ni peau nue ou écailles sur un mammifère à poil, et une peau
/// humide sur chaque salamandre géante.
#[test]
fn every_breed_wears_its_own_matter() {
    use Cover::{Down, Leather, Plates, Scales, Slick, Warts};
    let worn = |breed: &str| -> &[Cover] {
        match breed {
            "hellbender" => &[Slick],
            "newt" => &[Slick, Warts],
            "monitor" => &[Scales],
            "tatou" | "tortoise" | "spider" | "scorpion" | "scarab" | "ant" | "mantis"
            | "scolopendra" | "trundler" => &[Plates],
            "bulwark" => &[Leather, Down],
            "wallower" => &[Leather],
            "rooter" | "delver" | "loper" => &[Down, Leather],
            "strider" => &[Scales, Down],
            _ => &[Down],
        }
    };
    let (own, heavy) = (player(), heavy());
    let mut met = std::collections::BTreeSet::new();
    let drawn = (0..2_600).filter_map(|seed| {
        let level = (seed / 13 % 3) as i32 - 1;
        // Un rhinocéros n'existe qu'autour d'un joueur lourd (spec 045, règle 5).
        let own = if seed % 2 == 0 { &own } else { &heavy };
        Some((seed, at_home(seed, (seed % 13) as u8, level, own)?))
    });
    // Les bâtis fermés au tirage, par leur nom.
    let shut = CLOSED.iter().flat_map(|breed| {
        (0..13).filter_map(move |seed| Some((seed, named(breed, seed, seed as u8, &own)?)))
    });
    for (seed, s) in drawn.chain(shut) {
        met.insert(s.breed);
        let told = format!("{} {seed} {:?}: {:?}", s.breed, s.climate.habitat, s.cover);
        assert!(worn(s.breed).contains(&s.cover), "{told}");
        assert_eq!(s.hide.down, s.cover == Down, "{told}");
        // Le froid met du poil à qui en porte, jamais aux autres.
        let cold = s.climate.fur >= 2 && worn(s.breed).contains(&Down);
        assert!(!cold || s.cover == Down, "{told}");
        // Le rhinocéros n'est laineux qu'au froid ; au sec, un triton a des verrues.
        assert!(s.breed != "bulwark" || cold == (s.cover == Down), "{told}");
        let dry = [Habitat::Desert, Habitat::Savanna, Habitat::Grassland];
        let toad = worn(s.breed).contains(&Warts) && dry.contains(&s.climate.habitat);
        assert!(!toad || s.cover == Warts, "{told}");
    }
    assert_eq!(met.into_iter().collect::<Vec<_>>(), BREEDS);
}

/// Valeur témoin : si elle change, les bêtes des parties en cours changent. Le vouloir, monter
/// `SPECIES_VERSION`, puis la remplacer. Chaque bâti y passe, avec tout ce qui se voit de l'espèce.
#[test]
fn species_are_frozen() {
    let mut print = 0xcbf2_9ce4_8422_2325_u64;
    let mut eat = |byte: u8| print = (print ^ u64::from(byte)).wrapping_mul(0x100_0000_01b3);
    let mut met = std::collections::BTreeSet::new();
    // Les masses d'un joueur léger, puis d'un lourd : le rhinocéros ne naît que chez le second.
    let (light, heavy) = (player(), heavy());
    let cold = Lands::of(Habitat::Tundra).with(Habitat::Grassland);
    let dry = Lands::of(Habitat::Savanna).with(Habitat::TemperateForest);
    let several = [cold, dry, dry.with(Habitat::Desert)];
    for (level, own) in (-1..=1).flat_map(|level| [(level, &light), (level, &heavy)]) {
        for seed in 0..120 {
            let Some(s) = at_home(seed, (seed % 13) as u8, level, own) else {
                eat(0);
                continue;
            };
            met.insert(s.breed);
            encode(&s.recipe).into_iter().for_each(&mut eat);
            let seen = format!("{:?} {:?} {:?} {:?}", s.hide, s.cover, s.belly, s.grain);
            seen.bytes().for_each(&mut eat);
            // Motif, dos, gorge et œil : la fiche ne les dit pas.
            format!("{:?}", Robe::of(&s)).bytes().for_each(&mut eat);
            // Le jeu la rhabille à la gamme de tous ses milieux.
            for lands in several {
                let mut worn = s.clone();
                worn.wear(worn.look(), lands);
                let seen = format!("{:?} {:?} {:?}", worn.hide, worn.belly, Robe::of(&worn));
                seen.bytes().for_each(&mut eat);
            }
        }
    }
    let mut open = BREEDS.to_vec();
    open.retain(|b| !CLOSED.contains(b));
    assert_eq!(met.into_iter().collect::<Vec<_>>(), open);
    for s in jointed(0..20, &player()) {
        encode(&s.recipe).into_iter().for_each(&mut eat);
    }
    assert_eq!(
        (SPECIES_VERSION, print),
        (5, 0x8d72_da63_80c0_371d),
        "{print:#018x}"
    );
}

/// Cinq couples qu'aucune table ne doit rouvrir, lus sur les animaux et non dans le générateur : un amphibien a la peau
/// nue et humide (spec 023, règle 16), un hippopotame resté à sec se craquelle (`robes-et-raccords`), et ni tortue
/// ni varan ne vit sur la glace.
const IMPOSSIBLE: [(&str, Habitat); 5] = [
    ("hellbender", Habitat::Desert),
    ("newt", Habitat::Desert),
    ("wallower", Habitat::Desert),
    ("tortoise", Habitat::Ice),
    ("monitor", Habitat::Ice),
];

/// Dans chacun des treize milieux, chaque bâti naît et tient sous la limite de 80 os : la lame de nage du
/// milieu amphibie s'ajoute à ceux du cloporte.
#[test]
fn every_breed_lives_in_every_habitat() {
    let (own, heavy) = (player(), heavy());
    let mut most = std::collections::BTreeMap::new();
    let some = |habitat: u8| {
        let mut most: Vec<(&str, usize)> = Vec::new();
        for level in -1..=1 {
            for seed in 0..1_200 {
                // Le rhinocéros ne naît qu'autour d'un joueur lourd.
                let own = if seed % 2 == 0 { &own } else { &heavy };
                if let Some(s) = at_home(seed, habitat, level, own) {
                    most.push((s.breed, Skeleton::of(&s.recipe).bones.len()));
                }
            }
        }
        for (breed, seed) in CLOSED
            .iter()
            .flat_map(|b| (0..30).map(move |seed| (*b, seed)))
        {
            if let Some(s) = named(breed, seed, habitat, &own) {
                most.push((s.breed, Skeleton::of(&s.recipe).bones.len()));
            }
        }
        (habitat, most)
    };
    let all: Vec<_> = std::thread::scope(|scope| {
        let running: Vec<_> = (0..13).map(|h| scope.spawn(move || some(h))).collect();
        running.into_iter().map(|r| r.join().unwrap()).collect()
    });
    for (habitat, made) in all {
        for (breed, bones) in made {
            let count = most.entry(breed).or_insert([0; 13]);
            count[usize::from(habitat)] = bones.max(count[usize::from(habitat)]);
        }
    }
    println!("{most:?}");
    assert_eq!(most.keys().copied().collect::<Vec<_>>(), BREEDS);
    for (breed, habitat) in IMPOSSIBLE {
        let born = most[breed][usize::from(habitat.code())] > 0;
        assert!(!born, "{breed} in {habitat:?}");
    }
    for (breed, bones) in most {
        assert!(bones.iter().all(|n| *n <= 80), "{breed}: {bones:?}");
        // Un bâti ouvert naît partout où sa niche le permet, et nulle part ailleurs (spec 045, règle 3). Fermé,
        // il se bâtit partout par son nom. Le cloporte tient maintenant au désert : le milieu n'y allonge plus
        // ses pattes de plus de 14 %.
        let missing = (0..13).filter(|h| bones[*h] == 0).collect::<Vec<_>>();
        let known: Vec<usize> = match breed {
            _ if CLOSED.contains(&breed) => Vec::new(),
            _ => (0..13)
                .filter(|h| {
                    let habitat = Habitat::from_code(*h as u8).unwrap();
                    breed_lives_in(breed, habitat) == Some(false)
                })
                .collect(),
        };
        assert_eq!(missing, known, "{breed}: {bones:?}");
    }
}

/// Un tarse finit par deux crochets : ni paume, ni coussinet, ni doigt, ni colonne d'éléphant, même chez
/// les plus lourds.
#[test]
fn a_tarsus_ends_in_two_hooks() {
    let heavy = Reference::of(&families::slab().unwrap());
    let mut most = 0;
    let mut seen = [0; JOINTED.len()];
    for own in [player(), heavy] {
        for s in jointed(0..40, &own) {
            let skeleton = Skeleton::of(&s.recipe);
            assert!(skeleton.shelled, "{} {}", s.breed, s.seed);
            seen[jointed_as(s.breed).unwrap()] += 1;
            most = most.max(s.mass_g);
            let told = format!("{} {}, {} g", s.breed, s.seed, s.mass_g);
            let plan = BodyPlan::read(&s.recipe, &skeleton).unwrap();
            let horns = horns(&skeleton);
            assert_eq!(horns.len(), 2 * plan.legs.len(), "{told}");
            let mut own = vec![0; skeleton.bones.len()];
            for (shape, twin) in pieces(&skeleton, 0.0) {
                for shape in std::iter::once(shape).chain(twin) {
                    own[shape.bone] += 1;
                }
            }
            for leg in &plan.legs {
                assert!(leg.bones.iter().all(|i| own[*i] == 1), "{told}: {own:?}");
                let hooks = horns.iter().filter(|h| h.bone == leg.paw).count();
                assert_eq!(hooks, 2, "{told}");
            }
        }
    }
    println!("arthropods: {seen:?}, up to {most} g");
    assert!(seen.iter().all(|n| *n > 60), "{seen:?}");
    assert!(most > 30_000, "{most} g");
}

/// Le contrôleur du corps et la simulation comptent les mêmes pattes : ni pince ni faux ni antenne, même
/// chez les plus petites, et le cou d'une bête à antennes reste souple.
#[test]
fn the_rig_walks_on_the_counted_legs() {
    let (mut seen, mut squats) = ([0; JOINTED.len()], 0);
    for (name, own) in players() {
        let squat = (0..900)
            .filter_map(|seed| at_home(seed, (seed % 13) as u8, -1, &own))
            .filter(|s| s.stature == Stature::Squat);
        for s in squat.chain(jointed(0..15, &own)) {
            let plan = BodyPlan::read(&s.recipe, &Skeleton::of(&s.recipe)).unwrap();
            let told = format!("{name}, {}: {} of {} g", s.seed, s.breed, s.mass_g);
            assert_eq!(plan.legs.len(), s.legs as usize, "{told}");
            assert!(s.breed != "mantis" || !plan.neck.is_empty(), "{told}");
            match jointed_as(s.breed) {
                Some(k) => seen[k] += 1,
                None => squats += 1,
            }
        }
    }
    println!("{seen:?}, {squats} squats");
    assert!(seen.iter().all(|n| *n > 90), "{seen:?}");
    assert!(squats > 200, "{squats}");
}

/// Les statures sont distribuées : assez de hautes, de massives et de bipèdes, peu de pattes écartées
/// ou nombreuses, et au moins huit plans d'ensemble dans une faune de vingt.
#[test]
fn a_fauna_mixes_its_statures() {
    let mut veiled = 0;
    for (world, all) in worlds().iter().enumerate() {
        let count = |test: &dyn Fn(&Species) -> bool| all.iter().filter(|s| test(s)).count();
        let mut plans: Vec<Stature> = all.iter().map(|s| s.stature).collect();
        let told = format!("{world}: {plans:?}");
        plans.sort();
        plans.dedup();
        assert!(plans.len() >= 8, "{told}");
        assert!(count(&|s| s.stature == Stature::Tall) >= 2, "{told}");
        assert!(count(&|s| s.stature == Stature::Massive) >= 2, "{told}");
        assert!(count(&|s| s.legs == 2 && s.veils == 0) >= 2, "{told}");
        assert!(count(&|s| !s.posture.is_upright()) <= 4, "{told}");
        assert!(count(&|s| s.legs >= 8) <= 3, "{told}");
        // Des bâtis variés, dont l'avant est presque toujours une vraie tête ; un trait franc (crête,
        // anneaux, queue grasse) reste l'exception, et les épines aussi.
        let mut breeds: Vec<_> = all.iter().map(|s| s.breed).collect();
        breeds.sort_unstable();
        breeds.dedup();
        assert!(breeds.len() >= 14, "{world}: {breeds:?}");
        assert!(count(&|s| s.front.is_skull()) >= 14, "{told}");
        assert!(count(&|s| s.quirk != Quirk::Plain) <= 6, "{told}");
        let spiked = |s: &Species| s.facts.iter().any(|f| f.key == "spikes");
        assert!(count(&spiked) <= 4, "{told}");
        for s in all {
            let told = format!("{world}/{} {:?} {:+}", s.number, s.stature, s.level);
            let flies = Capabilities::of(&s.recipe).flight.mode != Flight::None;
            assert!(s.veils == 0 || flies, "{told}");
            // Un volant pèse 20 kg au plus (spec 045, règle 5) : aucune bête plus forte que ce joueur ne vole.
            assert!(
                s.veils == 0 || (s.level < 1 && s.mass_g <= 20_000),
                "{told}"
            );
            veiled += u32::from(s.veils > 0);
        }
    }
    assert!(veiled >= 100, "{veiled} fliers in a hundred worlds");
}

/// Plante, doigts et sabot se partagent chaque faune : l'allure et le sol choisissent, pas l'habitude.
#[test]
fn every_fauna_treads_on_several_kinds_of_feet() {
    let mut whole = [0u32; 3];
    for (world, all) in worlds().iter().enumerate() {
        let mut feet = [0u32; 3];
        for s in all {
            let mut legs = s.recipe.segments().iter();
            let foot = legs.rfind(|b| b.kind == SegmentKind::Limb && b.tissue.claws.is_some());
            feet[foot.map_or(0, |b| b.tissue.foot as usize)] += 1;
        }
        let told = format!("{world}: {feet:?}");
        assert!(feet.iter().all(|n| *n >= 2), "{told}");
        assert!(feet.iter().all(|n| n * 100 <= COUNT * 65), "{told}");
        for (sum, n) in whole.iter_mut().zip(feet) {
            *sum += n;
        }
    }
    let all: u32 = whole.iter().sum();
    println!("feet of {all}: {whole:?}");
    assert!(whole.iter().all(|n| n * 100 >= all * 20), "{whole:?}");
}

/// Aucune robe n'est blanche, et le plafond ne rogne pas le motif : il reste au moins l'écart du milieu
/// le moins contrasté.
#[test]
fn no_coat_is_white_and_every_motif_still_shows() {
    for (world, all) in worlds().iter().enumerate() {
        for s in all {
            let of = |color| lightness(color);
            let (base, accent) = (of(s.hide.base), of(s.hide.accent));
            let told = format!("{world}/{} {base} {accent} {}", s.number, of(s.belly));
            assert!(base.max(accent).max(of(s.belly)) <= LIGHTEST, "{told}");
            assert!((base - accent).abs() >= 20, "{told}");
        }
    }
}

/// Cibles du contrat, en % du joueur ; seule la masse, qui en découle, est calée ici. Un arthropode a sa
/// propre masse ([`an_arthropod_keeps_its_own_mass`]) : la carrure et la hauteur de son niveau ne le
/// concernent pas.
fn sized_as_its_level(s: &Species, player: &Reference, told: &str) {
    let mass = s.mass_g * 100 / player.mass_g;
    let fits = match s.level {
        -1 if jointed_as(s.breed).is_some() => mass <= 60,
        -1 => (20..=60).contains(&mass),
        0 => (70..=180).contains(&mass),
        _ => (250..=800).contains(&mass),
    };
    assert!(fits, "{told} {:+}: {mass}", s.level);
}

/// Les quatre corps que peut avoir le joueur, puis les mêmes à la taille d'une héritière d'une
/// vingtaine de kilos, un peu façonnés.
fn players() -> Vec<(&'static str, Reference)> {
    let raw = [
        ("fan_wing", families::fan_wing(), 1_000),
        ("slab", families::slab(), 440),
        ("stilts", families::stilts(), 420),
        ("beads", families::beads(), 620),
    ];
    let both = raw.into_iter().flat_map(|(name, body, size)| {
        let body = body.unwrap();
        let shaped = Build {
            trunk: size * 103 / 100,
            girth: size * 97 / 100,
            legs: size * 104 / 100,
            drive: 1_000,
            fast: 1_000,
        };
        let heir = rebuilt(&body, &shaped).unwrap();
        [(name, Reference::of(&body)), (name, Reference::of(&heir))]
    });
    both.collect()
}

/// Plat, perché, plein ou creux, léger ou lourd : quel que soit son corps, le joueur a sa faune
/// entière, et les trois niveaux s'y lisent.
#[test]
fn every_player_body_gets_its_fauna() {
    let check = |name: &str, own: Reference| {
        let told = format!("{name}, {} g", own.mass_g);
        for level in -1..=1 {
            let held = |seed: &u64| {
                let habitat = Habitat::from_code((seed % 12) as u8).unwrap();
                let climate = Climate::draw(habitat, &mut SplitMix64::new(*seed));
                species(*seed, climate, level, &own).is_some()
            };
            let made = (0..60).filter(held).count();
            assert!(made * 30 >= 60 * 25, "{told}: {made} of 60 at {level}");
        }
        let mut menaces: [Vec<u64>; 3] = Default::default();
        let mut heights: [Vec<u64>; 3] = Default::default();
        for world in 0..10 {
            let all = draw(world, COUNT, &own);
            assert_eq!(all.len(), COUNT as usize, "{told}, world {world}");
            for s in &all {
                menaces[(s.level + 1) as usize].push(s.menace);
                heights[(s.level + 1) as usize].push(s.presence.height_mm);
            }
        }
        for sorted in menaces.iter_mut().chain(&mut heights) {
            sorted.sort_unstable();
        }
        let [weak, even, strong] = &menaces;
        assert!(weak[weak.len() - 1] < even[0], "{told}");
        assert!(even[even.len() - 1] < strong[0], "{told}");
        assert!(
            weak[weak.len() - 1] < own.menace && own.menace < strong[0],
            "{told}"
        );
        let [low, level, tall] = heights.map(|all| all[all.len() / 2]);
        assert!(low < level && level < tall, "{told}: {low} {level} {tall}");
    };
    std::thread::scope(|scope| {
        for (name, own) in players() {
            scope.spawn(move || check(name, own));
        }
    });
}

/// La mesure ne voit ni la queue ni les voiles.
#[test]
fn presence_ignores_tail_and_veils() {
    let whole = families::fan_wing().unwrap();
    let own = Presence::of(&whole);
    let bounds = Silhouette::of(&whole);
    // La tête de l'éventail dépasse ses voiles : c'est l'étendue, ci-dessous, qui dit qu'on ne les compte pas.
    assert!(own.height_mm <= bounds.height as u64);
    // Le tronc et la tête, longs de 0,65 m et épais de 0,12 m, plus quatre pattes fines.
    assert!((800..=1_400).contains(&own.bulk_cm2), "{own:?}");
}

/// Deux mondes voisins : ni les mêmes graines, ni le même ordre, et presque aucune paire que l'on
/// confondrait dans une même faune.
#[test]
fn two_worlds_share_almost_nothing() {
    // Un jumeau toutes les trois paires : sur quarante mondes, le compte allait de 16 à 25 pour le même tirage.
    let all = faunas(400);
    let (mut close, mut twins, mut placed) = (0, 0, 0);
    for pair in all.windows(2) {
        for s in &pair[0] {
            for o in &pair[1] {
                assert_ne!(s.seed, o.seed);
                close += u32::from(gap(s, o) < LEAST_GAP);
                twins += u32::from(s.same_plan(o) && gap(s, o) < LEAST_GAP / 3);
                let same = s.same_plan(o) && s.cover == o.cover && s.number == o.number;
                placed += u32::from(same);
            }
        }
        let levels = |a: &[Species]| a.iter().map(|s| s.level).collect::<Vec<_>>();
        assert_ne!(levels(&pair[0]), levels(&pair[1]));
    }
    let worlds = all.len() as u32 - 1;
    println!("TWINS: {twins} in {worlds} pairs of worlds");
    let pairs = worlds * COUNT * COUNT;
    assert!(close * 100 <= pairs * 5, "{close} close pairs of {pairs}");
    // Provisoire : 19 jumeaux pour 39 paires de mondes. Mesuré : 140 pour 399, soit 14 pour 39, contre 7 avec la matière tirée au
    // hasard d'avant. La matière vient du bâti, elle ne sépare donc plus deux bêtes du même bâti. R3
    // doit ramener la limite à 9.
    assert!(
        twins * 39 <= worlds * 19,
        "{twins} twins in {worlds} pairs of worlds"
    );
    assert!(
        placed * 100 <= worlds * COUNT * 2,
        "{placed} in the same place"
    );
}

#[test]
fn habitat_codes_are_fixed() {
    for (code, habitat) in Habitat::LAND.into_iter().enumerate() {
        assert_eq!(Habitat::from_code(code as u8), Some(habitat));
    }
    assert_eq!((Habitat::Ice.code(), Habitat::Volcanic.code()), (0, 11));
    assert_eq!(Habitat::from_code(12), Some(Habitat::Amphibious));
    assert_eq!(Habitat::from_code(13), None);
}

/// Même graine, même niveau : le froid grossit et raccourcit, le chaud sec allège et allonge,
/// l'eau fait nager.
#[test]
fn a_habitat_shapes_the_same_plan() {
    let player = player();
    let (mut kin, mut refused) = (0, 0);
    let [mut cold, mut hot] = [[0u64; 3]; 2];
    let mut swims = 0;
    for seed in 0..200u64 {
        let level = (seed % 3) as i32 - 1;
        // Le milieu choisit aussi le bâti (spec 045, règle 3) : ici, celui de la taïga partout.
        let climate = |habitat| Climate::draw(habitat, &mut SplitMix64::new(seed));
        let Some(first) = species(seed, climate(Habitat::Taiga), level, &player) else {
            refused += 1;
            continue;
        };
        let at = |habitat| species_of(first.breed, seed, None, climate(habitat), level, &player);
        let made = [Habitat::Taiga, Habitat::Desert, Habitat::Amphibious].map(at);
        let [Some(taiga), Some(desert), Some(shore)] = &made else {
            refused += 1;
            continue;
        };
        kin += 1;
        for s in [desert, shore] {
            assert!(s.same_plan(taiga) && s.posture == taiga.posture, "{seed}");
            assert_eq!(s.hide.motif, taiga.hide.motif, "{seed}");
        }
        // Au chaud, un poil reste ras et clairsemé.
        let thin = desert.cover != Cover::Down || desert.grain.density_pm <= 300;
        assert!(thin, "{seed}: {:?}", desert.grain);
        for (sum, s) in [(&mut cold, taiga), (&mut hot, desert)] {
            for (sum, own) in sum.iter_mut().zip([s.mass_g, s.trunk_mm3(), s.reach_pm()]) {
                *sum += own;
            }
        }
        let pace = |s: &Species| Capabilities::of(&s.recipe).swim.surface_mm_s;
        swims += u32::from(pace(shore) > pace(desert));
    }
    assert!(refused <= 25, "{refused} refused");
    assert!(cold[0] > hot[0] && cold[1] > hot[1], "{cold:?} {hot:?}");
    assert!(cold[2] < hot[2], "{cold:?} {hot:?}");
    // Quelques corps ramassés du désert, tout en pattes, pagaient mieux que la queue du même plan.
    assert!(swims * 100 >= kin * 98, "{swims} of {kin} swim faster");
}

/// Les traits viennent des règles : mêmes entrées, mêmes octets, et une taille hors de la bande du
/// niveau y est ramenée.
#[test]
fn given_traits_make_the_same_body_in_its_level() {
    let player = player();
    let mut made = 0;
    for seed in 0..60u64 {
        let mut rng = SplitMix64::new(seed);
        let level = (seed % 3) as i32 - 1;
        let habitat = Habitat::from_code(rng.range(0, 12) as u8).unwrap();
        let climate = Climate::draw(habitat, &mut rng);
        let mut gene = |high: i32| rng.range(0, high) as u8;
        let traits = SpeciesTraits {
            size: gene(40),
            speed: gene(63),
            defence: gene(63),
            tempo: gene(31),
            flesh: gene(64),
            light: gene(100),
        };
        let own = || species_from(seed, &traits, climate, level, &player);
        let (Some(a), Some(b)) = (own(), own()) else {
            continue;
        };
        made += 1;
        assert_eq!(bytes(std::slice::from_ref(&a)), bytes(&[b]));
        assert_eq!(a.traits, traits);
        sized_as_its_level(&a, &player, &format!("{seed}"));
    }
    assert!(made >= 45, "{made} of 60");
}

/// Spec 045, règle 4 : la hauteur vient du bâti. Un faible échassier dépasse le joueur, un fort reste bas.
/// Mesuré sur cent mondes : 121 faibles sur 675 (17,9 %), 147 forts sur 656 (22,4 %). Les bornes sont trois écarts
/// types dessous.
#[test]
fn a_level_does_not_set_the_height() {
    let own = player();
    let taller = |s: &&Species| s.presence.height_mm > own.height_mm;
    let all = || worlds().iter().flatten();
    let weak = all().filter(|s| s.level < 0).filter(taller).count();
    let low = all().filter(|s| s.level > 0 && !taller(s)).count();
    let of = |level: i32| all().filter(|s| s.level == level).count();
    let (weaks, strongs) = (of(-1), of(1));
    println!("LEVELS: {weak} weak ones of {weaks} taller, {low} strong ones of {strongs} lower");
    assert!(
        weak * 100 >= weaks * 13,
        "{weak} of {weaks} weak ones taller"
    );
    assert!(
        low * 100 >= strongs * 17,
        "{low} of {strongs} strong ones lower"
    );
}

/// Spec 045, règle 8 : aucune espèce demandée ne se perd, et trois graines de plus en moyenne suffisent.
#[test]
fn no_wanted_species_is_lost() {
    for (name, own) in players() {
        let (mut skipped, mut worst) = (0, 0);
        for wanted in 0..260u64 {
            let mut rng = SplitMix64::new(wanted ^ 0x10_57);
            let level = (wanted % 3) as i32 - 1;
            let climate = Climate::draw(Habitat::from_code((wanted % 13) as u8).unwrap(), &mut rng);
            let mut gene = |low: i32, high: i32| rng.range(low, high) as u8;
            let traits = SpeciesTraits {
                size: gene(0, 40),
                speed: gene(10, 60),
                defence: gene(0, 48),
                tempo: gene(4, 31),
                flesh: gene(0, 64),
                light: gene(0, 100),
            };
            let turn = (0..TRIES).position(|turn| {
                let seed = wanted * 7_919 + u64::from(turn) * 56;
                species_from(seed, &traits, climate, level, &own).is_some()
            });
            let Some(turn) = turn else {
                panic!("{name}: {traits:?} {climate:?} {level} is lost");
            };
            skipped += turn;
            worst = worst.max(turn);
        }
        println!(
            "{name}, {} g: {skipped} seeds skipped for 260, worst {worst}",
            own.mass_g
        );
        assert!(skipped <= 3 * 260, "{name}: {skipped}");
    }
}
