//! Les espèces du monde (spec 018, règles 1 à 7, 47 et 48).

use creature_core::{encode, Capabilities, SplitMix64};
use creature_mesh::fauna::{Hide, Presence, Silhouette, SpeciesTraits};
use creature_mesh::species::{
    draw, gap, is_reserved, lightness, species, species_from, Climate, Cover, Habitat, Reference,
    Species, CLOSE_HIDES, LEAST_GAP, LEAST_LIGHT, LEAST_SHAPE_GAP,
};
use creature_mesh::{build, families, Quality};

const COUNT: u32 = 20;
/// L'exemple `species -- monde 200` en fait 200.
const WORLDS: u64 = 40;

fn player() -> Reference {
    Reference::of(&families::fan_wing().unwrap())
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
    if s.climate.habitat == o.climate.habitat {
        let ((a, vivid), (b, bright)) = (hue(s.hide.base), hue(o.hide.base));
        let turn = (a - b).rem_euclid(360);
        let turned = vivid.min(bright) >= 12 && turn.min(360 - turn) >= 40;
        let light = (lightness(s.hide.base) - lightness(o.hide.base)).abs();
        let grounds = (s.hide.base, o.hide.base);
        assert!(!s.same_plan(o), "{told}");
        assert!(turned || light >= LEAST_LIGHT, "{told} {grounds:?}");
    } else {
        let shaped = s.trunk != o.trunk && s.shape_gap(o) >= LEAST_SHAPE_GAP;
        assert!(s.hide_gap(o) >= CLOSE_HIDES || shaped, "{told}");
    }
}

/// Une planète de quarante espèces, puis plus que de couples d'un tronc et d'un avant : une espèce
/// peut manquer, jamais deux ne se confondent.
#[test]
fn a_whole_planet_has_no_lookalikes() {
    let player = player();
    for (world, count) in [(0, 40), (1, 40), (2, 40), (3, 52)] {
        let all = draw(world, count, &player);
        let missing = count as usize - all.len();
        assert!(missing * 8 <= count as usize, "{world}: {missing} missing");
        for (i, s) in all.iter().enumerate() {
            for o in &all[..i] {
                never_mistaken(s, o, &format!("{world}/{} / {}", s.number, o.number));
            }
        }
    }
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
    for world in 0..WORLDS {
        let all = draw(world, COUNT, &player);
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
            assert_eq!(bytes(&all), bytes(&draw(world, COUNT, &player)));
            // La graine, les traits, le climat et le niveau suffisent à refaire l'espèce.
            let again = all
                .iter()
                .map(|s| species_from(s.seed, &s.traits, s.climate, s.level, &player).unwrap());
            assert_eq!(bytes(&all), bytes(&again.collect::<Vec<_>>()));
            for s in &all {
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
    for world in 0..100 {
        let all = draw(world, COUNT, &player);
        assert_eq!(all.len(), COUNT as usize, "{world}");
        for level in -1..=1 {
            let held = all.iter().filter(|s| s.level == level).count();
            assert!((6..=7).contains(&held), "{world}: {held} at level {level}");
        }
        for s in &all {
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

/// Cibles du contrat, en % du joueur ; seule la masse, qui en découle, est calée ici.
fn sized_as_its_level(s: &Species, player: &Reference, told: &str) {
    let share = |own: u64, whole: u64| own * 100 / whole;
    let bulk = share(s.presence.bulk_cm2, player.bulk_cm2);
    let height = share(s.presence.height_mm, player.height_mm);
    let mass = share(s.mass_g, player.mass_g);
    let told = format!("{told} {:+}: {bulk} {height} {mass}", s.level);
    let fits = match s.level {
        -1 => (25..=60).contains(&bulk) && height <= 90 && (20..=60).contains(&mass),
        0 => {
            // Basse seulement si elle est large.
            let tall = height >= 85 || (height >= 70 && bulk > 115);
            (95..=130).contains(&bulk) && tall && height <= 130 && (70..=180).contains(&mass)
        }
        _ => {
            let huge = height >= 100 && bulk > 240;
            bulk >= 180 && (height >= 125 || huge) && (250..=800).contains(&mass)
        }
    };
    assert!(fits, "{told}");
}

/// La mesure ne voit ni la queue ni les voiles.
#[test]
fn presence_ignores_tail_and_veils() {
    let whole = families::fan_wing().unwrap();
    let own = Presence::of(&whole);
    let bounds = Silhouette::of(&whole);
    assert!(own.height_mm < bounds.height as u64);
    // Le tronc et la tête, longs de 0,65 m et épais de 0,12 m, plus quatre pattes fines.
    assert!((800..=1_400).contains(&own.bulk_cm2), "{own:?}");
}

/// Deux mondes voisins : ni les mêmes graines, ni le même ordre, et presque aucune paire que l'on
/// confondrait dans une même faune.
#[test]
fn two_worlds_share_almost_nothing() {
    let player = player();
    let all: Vec<_> = (0..WORLDS).map(|w| draw(w, COUNT, &player)).collect();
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
    let worlds = WORLDS as u32 - 1;
    let pairs = worlds * COUNT * COUNT;
    assert!(close * 100 <= pairs * 5, "{close} close pairs of {pairs}");
    assert!(
        twins * 4 <= worlds,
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
        let at = |habitat| {
            let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
            species(seed, climate, level, &player)
        };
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
        assert_ne!(desert.cover, Cover::Down, "{seed}");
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
