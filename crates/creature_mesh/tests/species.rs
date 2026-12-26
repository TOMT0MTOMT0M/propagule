//! Les espèces du monde (spec 018, règles 1 à 7, 47 et 48).

use creature_core::capabilities::Flight;
use creature_core::{encode, Capabilities, PartKind, SegmentKind, SplitMix64};
use creature_mesh::fauna::{Hide, Presence, Quirk, Silhouette, SpeciesTraits, Stature};
use creature_mesh::samples::{rebuilt, Build};
use creature_mesh::species::{
    draw, gap, is_hidden, is_reserved, lightness, species, species_from, Climate, Cover, Habitat,
    Reference, Species, CLOSE_HIDES, LEAST_GAP, LEAST_LIGHT, LEAST_SHAPE_GAP, LIGHTEST,
};
use creature_mesh::{build, families, Quality};
use std::sync::OnceLock;

const COUNT: u32 = 20;
/// L'exemple `species -- monde 200` en fait 200.
const WORLDS: u64 = 40;

fn player() -> Reference {
    Reference::of(&families::fan_wing().unwrap())
}

/// Les cent premières faunes de vingt, tirées une seule fois pour tous les tests.
fn worlds() -> &'static [Vec<Species>] {
    static ALL: OnceLock<Vec<Vec<Species>>> = OnceLock::new();
    ALL.get_or_init(|| {
        let player = player();
        let mut all: Vec<(u64, Vec<Species>)> = std::thread::scope(|scope| {
            let some = |t: u64| {
                let mine = (t..100).step_by(6);
                scope.spawn(move || mine.map(|w| (w, draw(w, COUNT, &player))).collect())
            };
            let running: Vec<_> = (0..6).map(some).collect();
            let done = running.into_iter().map(|r| r.join().unwrap());
            done.flat_map(|v: Vec<_>| v).collect()
        });
        all.sort_by_key(|(world, _)| *world);
        all.into_iter().map(|(_, fauna)| fauna).collect()
    })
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
    for (world, count) in [(0, 40), (1, 40), (2, 40), (3, 52), (4, 48), (5, 48)] {
        let all = draw(world, count, &player);
        let missing = count as usize - all.len();
        assert!(missing <= 2, "{world}: {missing} missing");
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

/// Les statures sont distribuées : assez de hautes, de massives et de bipèdes, peu de pattes écartées
/// ou nombreuses, et au moins huit plans d'ensemble dans une faune de vingt.
#[test]
fn a_fauna_mixes_its_statures() {
    let player = player();
    let (mut strong, mut veiled) = (0, 0);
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
            let height = s.presence.height_mm * 100 / player.height_mm;
            let low = matches!(s.stature, Stature::Long | Stature::Sprawled);
            assert!(s.level < 1 || !low, "{told}");
            assert!(
                s.stature != Stature::Tall || height >= 113,
                "{told} {height}"
            );
            assert_eq!(Stature::of(s.seed, s.level), s.stature, "{told}");
            let flies = Capabilities::of(&s.recipe).flight.mode != Flight::None;
            assert!(s.veils == 0 || flies, "{told}");
            strong += u32::from(s.level == 1);
            veiled += u32::from(s.level == 1 && s.veils > 0);
        }
    }
    assert!(
        veiled * 7 >= strong,
        "{veiled} of {strong} strong ones glide"
    );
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
                let bulk = s.presence.bulk_cm2 * 100 / own.bulk_cm2;
                let (low, high) = [(24, 60), (94, 130), (184, 400)][(s.level + 1) as usize];
                assert!(
                    (low..=high).contains(&bulk),
                    "{told}: {bulk} at {}",
                    s.level
                );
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
    assert!(own.height_mm < bounds.height as u64);
    // Le tronc et la tête, longs de 0,65 m et épais de 0,12 m, plus quatre pattes fines.
    assert!((800..=1_400).contains(&own.bulk_cm2), "{own:?}");
}

/// Deux mondes voisins : ni les mêmes graines, ni le même ordre, et presque aucune paire que l'on
/// confondrait dans une même faune.
#[test]
fn two_worlds_share_almost_nothing() {
    let all = &worlds()[..WORLDS as usize];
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
