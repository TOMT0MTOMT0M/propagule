//! La ponte (spec 008, critère 8) : trois petits, toujours ; ceux qui changent gagnent et se
//! distinguent, et une lignée reste une lignée d'animaux.

mod lineage;

use creature_core::{
    decode, encode, random_recipe, Body, Capabilities, Profile, Recipe, SplitMix64,
};
use creature_mesh::brood::{
    bounds, hatch, litter, litter_until, named, promise, proportions, seen, side_mm, silhouette,
    Change, Feature, Habits, Hatchling, Measure, Refusal, Rules, Sight, Silhouette, Trait,
    DIG_FLOOR, GAIN_PM, LEAST_GAIN_PM, LITTER, LOSS_PM, MASS_G, MEASURES, SPARE_PM, TRAITS,
};
use creature_mesh::samples::{rebuilt, Build};
use creature_mesh::shape::shaped;
use creature_mesh::{Brawn, Flesh, Leather, Legs, Shape, Size, Stop};
use lineage::{founders, heirs};

fn share(change: &Option<Change>) -> i64 {
    change.map_or(0, |c| c.share_pm())
}

fn grams(body: &Recipe) -> u64 {
    Body::of(body).mass_g
}

fn told(young: &[Hatchling]) -> String {
    let one = |h: &Hatchling| {
        let cost = h.cost.map(|c| c.measure);
        let (gain, loss) = (share(&h.gain), share(&h.cost));
        format!("{:?} {gain} ({cost:?} {loss})", h.nature)
    };
    young.iter().map(one).collect::<Vec<_>>().join(", ")
}

/// Ce que perd chaque capacité que ce petit n'annonce pas, telle qu'on le sent, en millièmes.
fn losses(mother: &Capabilities, young: &Capabilities, gain: Measure) -> Vec<(i64, Measure)> {
    let moved = |measure: Measure| {
        let (before, after) = (measure.of(mother), measure.of(young));
        let change = Change {
            measure,
            before,
            after,
        };
        (change.felt().share_pm(), measure)
    };
    let own = MEASURES.into_iter();
    let own = own.filter(|m| *m != gain && m.of(mother) != 0);
    own.map(moved).filter(|(pm, _)| *pm < 0).collect()
}

/// Ce que toute portée tient, quelle que soit la mère.
fn check(mother: &Recipe, young: &[Hatchling], what: &str) {
    assert_eq!(young.len(), LITTER, "{what}");
    let (own, weight) = (silhouette(mother), grams(mother));
    let side = side_mm(weight);
    let looks: Vec<_> = young.iter().map(|h| silhouette(&h.recipe)).collect();
    let same = |h: &Hatchling| h.nature == Trait::Faithful;
    for (i, h) in young.iter().enumerate() {
        assert_eq!(decode(&encode(&h.recipe)).unwrap(), h.recipe, "{what}");
        if same(h) {
            assert_eq!(&h.recipe, mother, "{what}");
            assert!(h.gain.is_none() && h.cost.is_none(), "{what}");
            // Les fidèles passent après, et leurs robes diffèrent.
            assert!(young[i..].iter().all(same), "{what}");
            assert!(young[..i].iter().all(|o| o.shade != h.shade), "{what}");
            continue;
        }
        let gain = h.gain.unwrap();
        assert_eq!(Some(gain.measure), promise(h.nature), "{what}");
        assert!(gain.share_pm() > 0 && h.shade.is_none(), "{what}");
        let (before, after) = (Capabilities::of(mother), Capabilities::of(&h.recipe));
        // Ce qui se sent hors creuser passe devant ; sinon la pire perte de toutes.
        let lost = losses(&before, &after, gain.measure);
        let worst = lost.iter().filter(|(_, m)| *m != Measure::Dig).min();
        let felt = worst.filter(|(pm, _)| *pm < -SPARE_PM);
        let told = h.cost.map(|c| (c.share_pm(), c.measure));
        assert_eq!(told, felt.or(lost.iter().min()).copied(), "{what}");
        assert!(worst.is_none_or(|(pm, _)| *pm >= -LOSS_PM), "{what}");
        // Creuser garde un plancher, celui de la mère si elle est déjà dessous.
        let dig = Measure::Dig.of(&before);
        assert!(Measure::Dig.of(&after) >= DIG_FLOOR.min(dig), "{what}");
        assert_eq!(before.ground.legs, after.ground.legs, "{what}");
        assert!(!after.ground.fragile, "{what}");
        // Le nom dit ce que l'on voit.
        let shows = |s: &Sight| named(h.nature).contains(&s.feature);
        assert!(h.shown.iter().any(shows), "{what}");
        assert!(!seen(&own, &looks[i], side).is_empty(), "{what}");
        for k in 0..i {
            assert_ne!(young[i].nature, young[k].nature, "{what}");
            assert!(!seen(&looks[i], &looks[k], side).is_empty(), "{what}");
        }
    }
    let lighter = |h: &Hatchling| grams(&h.recipe) * 1_000 < weight * 985;
    assert!(!young.iter().all(lighter), "all lighter, {what}");
}

fn faithful(young: &[Hatchling]) -> usize {
    let own = |h: &&Hatchling| h.nature == Trait::Faithful;
    young.iter().filter(own).count()
}

#[test]
fn a_first_litter_wins_a_quarter_and_shows() {
    for (family, mother) in heirs().iter().enumerate() {
        for seed in 0..4 {
            let young = litter(mother, Habits::default(), seed);
            let what = format!("family {family}, seed {seed}: {}", told(&young));
            check(mother, &young, &what);
            assert_eq!(faithful(&young), 0, "{what}");
            let strong = |h: &&Hatchling| share(&h.gain) >= GAIN_PM;
            assert!(young.iter().filter(strong).count() >= 2, "{what}");
            for h in &young {
                assert!(share(&h.gain) >= LEAST_GAIN_PM, "{what}");
                let digs = h.cost.is_some_and(|c| c.measure == Measure::Dig);
                assert!(digs || share(&h.cost) >= -SPARE_PM, "{what}");
            }
            // L'aile repliée de l'éventail cache le tronc : un petit au moins se lit dehors.
            let outer = [Feature::Legs, Feature::Tail, Feature::Wing];
            let reads = |h: &Hatchling| h.shown.iter().any(|s| outer.contains(&s.feature));
            assert!(family != 0 || young.iter().any(reads), "{what}");
        }
    }
}

/// Tous les coins de la Trame, de 2,7 à 160 kg, sur trois générations.
#[test]
fn every_mother_the_editor_allows_has_three_young() {
    let mut span = (u64::MAX, 0);
    for (family, heir) in heirs().iter().enumerate() {
        for size in [Size::Small, Size::Large] {
            for legs in [Legs::Short, Legs::Long] {
                for flesh in [Flesh::Dry, Flesh::Round] {
                    for (brawn, leather) in [
                        (Brawn::Lean, Leather::Bare),
                        (Brawn::Strong, Leather::Plated),
                    ] {
                        let shape = Shape {
                            size: Some(size),
                            legs: Some(legs),
                            flesh: Some(flesh),
                            brawn: Some(brawn),
                            leather: Some(leather),
                        };
                        let mut mother = shaped(heir, &shape).unwrap();
                        let mass = grams(&mother);
                        span = (span.0.min(mass), span.1.max(mass));
                        for age in 0..3 {
                            let young = litter(&mother, Habits::default(), age);
                            let what = format!("family {family}, {shape:?}, age {age}");
                            check(&mother, &young, &format!("{what}: {}", told(&young)));
                            assert!(faithful(&young) < LITTER, "{what}");
                            mother = young[age as usize].recipe.clone();
                        }
                    }
                }
            }
        }
    }
    // Bien au-delà des anciennes bornes, 8 à 45 kg.
    assert!(span.0 < 4_000 && span.1 > 120_000, "{span:?}");
}

/// Près du plafond de poids, et au-delà : la mère a encore des petits aussi lourds qu'elle.
#[test]
fn a_giant_still_has_heavy_young() {
    for (family, heir) in heirs().iter().enumerate() {
        for wanted in [165_000, 170_000, 180_000] {
            let sized = |pm: u32| rebuilt(heir, &Build::uniform(pm)).unwrap();
            let pm = (1_000..4_000)
                .step_by(4)
                .find(|pm| grams(&sized(*pm)) >= wanted);
            let mother = sized(pm.unwrap());
            let young = litter(&mother, Habits::default(), 3);
            let what = format!("family {family}, {wanted} g: {}", told(&young));
            check(&mother, &young, &what);
            assert!(faithful(&young) < LITTER, "{what}");
            for h in &young {
                assert!(grams(&h.recipe) <= MASS_G.1.max(grams(&mother)), "{what}");
            }
        }
    }
}

/// Un corps sans pattes, un corps absurde : trois petits quand même.
#[test]
fn any_body_at_all_has_three_young() {
    let mut legless = 0;
    for seed in 0..60 {
        for profile in [Profile::Plausible, Profile::Extreme] {
            let mother = random_recipe(seed, profile);
            let young = litter(&mother, Habits::default(), seed);
            assert_eq!(young.len(), LITTER, "{profile:?} {seed}");
            legless += usize::from(Capabilities::of(&mother).ground.legs == 0);
            for h in &young {
                assert_eq!(decode(&encode(&h.recipe)).unwrap(), h.recipe);
            }
        }
    }
    assert!(legless > 5, "{legless}");
}

/// Rien ne change d'un appel, d'un fil ni d'une version à l'autre. Si la règle change exprès,
/// recopier les empreintes que le message donne.
#[test]
fn the_same_seed_gives_the_same_litter_on_any_thread() {
    const KNOWN: [u64; 4] = [
        0x55ef_676a_6403_5f0d,
        0xf6ca_4254_0b54_0e84,
        0x1c1d_999c_b18b_83c8,
        0xd595_af1e_c2b0_e79d,
    ];
    let print = |young: &[Hatchling]| {
        let bytes = young.iter().flat_map(|h| {
            let shade = h.shade.unwrap_or(0).to_le_bytes();
            encode(&h.recipe).into_iter().chain(shade)
        });
        // FNV-1a.
        bytes.fold(0xCBF2_9CE4_8422_2325_u64, |hash, b| {
            (hash ^ u64::from(b)).wrapping_mul(0x100_0000_01B3)
        })
    };
    let heirs = heirs();
    let all = || -> Vec<u64> {
        let own = heirs.iter();
        own.map(|m| print(&litter(m, Habits::default(), 11)))
            .collect()
    };
    let here = all();
    std::thread::scope(|scope| {
        let runs: Vec<_> = (0..4).map(|_| scope.spawn(all)).collect();
        for run in runs {
            assert_eq!(run.join().unwrap(), here);
        }
    });
    assert_eq!(here, KNOWN, "{here:#x?}");
}

/// Le fil que l'on abandonne s'arrête au cran suivant, sans rien rendre.
#[test]
fn an_abandoned_litter_gives_nothing() {
    let stop = Stop::default();
    stop.raise();
    let mother = &heirs()[0];
    let given = litter_until(mother, Habits::default(), 1, &Rules::default(), &stop);
    assert_eq!(given, None);
}

/// « Sans limite » est la plus grande durée : la perdre est une perte, pas un gain.
#[test]
fn an_endless_breath_is_the_longest() {
    let mut able = Capabilities::of(&heirs()[1]);
    able.ground.sprint_ms = None;
    let endless = Measure::Wind.of(&able);
    able.ground.sprint_ms = Some(20_000);
    let change = Change {
        measure: Measure::Wind,
        before: endless,
        after: Measure::Wind.of(&able),
    };
    assert!(change.share_pm() < -500, "{change:?}");
    // Un corps sans ailes ne tient pas l'air, ni une minute ni moins.
    assert_eq!(Measure::Flap.of(&able), 0);
}

/// Au second tour, l'ancienne règle divisait le seuil par trois : 8 % passaient pour un gain.
#[test]
fn a_young_is_never_named_for_a_gain_too_small_to_see() {
    let rules = Rules {
        gain_pm: 4_000,
        ..Rules::default()
    };
    for mother in heirs() {
        for nature in TRAITS {
            // Un seuil hors d'atteinte : ne restent que les meilleurs approchants.
            if let Ok(young) = hatch(&mother, nature, &rules) {
                assert!(share(&young.gain) >= LEAST_GAIN_PM, "{nature:?}");
            }
        }
    }
}

#[test]
fn a_refusal_tells_why() {
    let rules = Rules::default();
    let heirs = heirs();
    let [fan, slab, ..] = &heirs[..] else {
        panic!("four families");
    };
    // Une dalle n'a ni voile ni poche de gaz.
    for nature in [Trait::Veils, Trait::Bladder] {
        let young = hatch(fan, nature, &rules);
        assert!(young.is_ok(), "{nature:?}: {:?}", young.err());
        assert_eq!(hatch(slab, nature, &rules), Err(Refusal::Nothing));
    }
    let strict = Rules {
        kin_pm: (999, 1_000),
        ..rules
    };
    let slim = Trait::Slim;
    assert_eq!(hatch(slab, slim, &strict), Err(Refusal::Mass));
}

/// Ce qu'une lignée a donné.
struct Lineage {
    /// Poids de la dernière mère, en millièmes de la première.
    mass_pm: i64,
    litters: usize,
    /// Générations dont la portée a un petit fidèle.
    short: Vec<u64>,
}

/// `smallest` : le joueur prend toujours le plus léger ; sinon il tire au sort.
fn descend(mut body: Recipe, ages: u64, seed: u64, smallest: bool, what: &str) -> Lineage {
    let mut rng = SplitMix64::new(seed);
    let first = body.clone();
    let (founder, bones) = (proportions(&body), body.segments().len());
    // La tête, en millièmes du gabarit.
    let head =
        |body: &Recipe| silhouette(body)[Feature::Head as usize] * 1_000 / side_mm(grams(body));
    let mut out = Lineage {
        mass_pm: 0,
        litters: 0,
        short: Vec::new(),
    };
    for age in 0..ages {
        let young = litter(&body, Habits::default(), seed * 100 + age);
        let what = format!("{what}, age {age}: {}", told(&young));
        check(&body, &young, &what);
        // Une mère qui marche a au moins un petit différent d'elle. Au-delà de dix générations, une
        // lignée peut toucher à toutes ses bornes : limite connue, écrite dans `portees.md`.
        assert!(age >= 10 || faithful(&young) < LITTER, "{what}");
        out.litters += 1;
        if faithful(&young) > 0 {
            out.short.push(age);
        }
        let (least, most) = bounds(grams(&body));
        let wing = Feature::Wing as usize;
        // La borne de l'aile baisse avec le poids : une mère allégée a le droit de garder la sienne.
        let kept = proportions(&body)[wing] * 201 / 200;
        for h in &young {
            let mass = grams(&h.recipe);
            assert_eq!(h.recipe.segments().len(), bones, "{what}");
            assert!((1_000..=200_000).contains(&mass), "{what}");
            // Un corps né hors des bornes a le droit d'y rester, à l'arrondi près.
            for (i, pm) in proportions(&h.recipe).into_iter().enumerate() {
                let most = most[i].max(founder[i] * 105 / 100);
                let most = if i == wing { most.max(kept) } else { most };
                let least = least[i].min(founder[i] * 95 / 100);
                assert!((least..=most).contains(&pm), "{i}: {pm}, {what}");
            }
            let grown = head(&h.recipe) * 1_000 / head(&first);
            // Une tête de trois centimètres s'arrondit au millimètre : trente générations dérivent.
            let span = if ages > 10 { 800..=1_250 } else { 850..=1_180 };
            assert!(span.contains(&grown), "head {grown}, {what}");
            for (new, old) in h.recipe.segments().iter().zip(first.segments()) {
                let (new, old) = (&new.tissue, &old.tissue);
                assert!(new.bone <= old.bone.max(200), "{what}");
                assert!(new.push.bulk <= old.push.bulk.max(200), "{what}");
                assert!(new.pull.bulk <= old.pull.bulk.max(200), "{what}");
            }
        }
        let pick = if smallest {
            young.iter().min_by_key(|h| grams(&h.recipe))
        } else {
            young.get(rng.range(0, LITTER as i32 - 1) as usize)
        };
        body = pick.unwrap().recipe.clone();
    }
    out.mass_pm = (grams(&body) * 1_000 / grams(&first)) as i64;
    out
}

/// Un fil par lignée.
fn descend_all(only: Option<Size>, ages: u64, smallest: bool) -> Vec<Lineage> {
    let starts = founders().into_iter();
    let starts = starts.filter(|f| only.is_none_or(|size| f.size == Some(size)));
    std::thread::scope(|scope| {
        let run = |(seed, f): (u64, lineage::Founder)| {
            scope.spawn(move || {
                let name = f.name();
                descend(f.body, ages, seed, smallest, &name)
            })
        };
        let runs: Vec<_> = (1..).zip(starts).map(run).collect();
        runs.into_iter().map(|r| r.join().unwrap()).collect()
    })
}

fn mean(lines: &[Lineage]) -> i64 {
    lines.iter().map(|l| l.mass_pm).sum::<i64>() / lines.len() as i64
}

/// Vingt-quatre lignées, dix générations : chaque proportion reste dans ses bornes, chaque portée
/// dans ses promesses, et le poids autour du poids de départ.
#[test]
fn ten_generations_keep_the_shape_and_the_weight() {
    let lines = descend_all(None, 10, false);
    let mean = mean(&lines);
    assert!((800..=1_250).contains(&mean), "{mean}");
    let litters: usize = lines.iter().map(|l| l.litters).sum();
    // Un petit fidèle : jamais dans les deux premières portées, dans une sur quatre au plus des cinq
    // premières, dans moins de la moitié en tout : à la longue, une lignée touche à ses bornes.
    let short = |ages: usize| -> usize {
        let own = lines.iter().flat_map(|l| &l.short);
        own.filter(|age| **age < ages as u64).count()
    };
    let told = format!("{}, {}, {} of {litters}", short(2), short(5), short(10));
    assert_eq!(short(2), 0, "{told}");
    assert!(short(5) * 4 <= lines.len() * 5, "{told}");
    assert!(short(10) * 2 <= litters, "{told}");
}

/// La tête, le muscle et l'os ne dérivent pas, même trois fois plus loin.
#[test]
fn thirty_generations_do_not_drift() {
    descend_all(Some(Size::Small), 30, false);
}

/// Qui veut une petite bête l'obtient.
#[test]
fn always_the_smallest_makes_a_small_lineage() {
    let mean = mean(&descend_all(Some(Size::Large), 10, true));
    assert!(mean <= 800, "{mean}");
}

/// Une mère née hors d'une borne : ses petits n'empirent pas, et la lignée y revient.
#[test]
fn a_body_born_out_of_bounds_comes_back() {
    let mut met = 0;
    for f in founders().iter().filter(|f| f.size.is_none()) {
        // Les bornes de la mère : celle de l'aile dépend du poids.
        let out = |body: &Recipe, mother: &Recipe| -> Vec<(usize, i32)> {
            let (_, most) = bounds(grams(mother));
            let own = proportions(body).into_iter().enumerate();
            own.filter(|(i, pm)| *pm > most[*i]).collect()
        };
        let first = out(&f.body, &f.body);
        let mut body = f.body.clone();
        for age in 0..10 {
            let young = litter(&body, Habits::default(), age);
            let own = proportions(&body);
            for h in &young {
                for (i, pm) in out(&h.recipe, &body) {
                    let what = format!("{}, age {age}, {i}: {pm}", f.name());
                    assert!(pm <= own[i] + own[i] / 200, "{what}");
                }
            }
            body = young[0].recipe.clone();
        }
        for (i, pm) in first {
            met += 1;
            assert!(proportions(&body)[i] < pm, "{}, {i}: {pm}", f.name());
        }
    }
    assert!(met > 0);
}

/// Les huit petits que l'on ne voyait pas sur la planche du 27/12 : le plus grand écart de chacun, en
/// millièmes du gabarit, puis de la partie. Le seuil les écarte tous ; il garde les longues pattes.
#[test]
fn what_the_eye_missed_is_not_a_difference() {
    let side = 1_000;
    let look = |gap: i32, pm: i32| {
        let (mut before, mut after) = (Silhouette::default(), Silhouette::default());
        before[Feature::Legs as usize] = gap * 1_000 / pm;
        after[Feature::Legs as usize] = gap * 1_000 / pm + gap;
        !seen(&before, &after, side).is_empty()
    };
    assert!(!look(107, 2_680));
    assert!(!look(164, 303));
    assert!(look(270, 400));
}

/// Ce que lit l'écran des portées : la partie qui change le plus en tête, mesurée comme la
/// silhouette.
#[test]
fn the_screen_knows_what_shows() {
    for mother in heirs() {
        let own = silhouette(&mother);
        for h in litter(&mother, Habits::default(), 1) {
            let looks = silhouette(&h.recipe);
            let gap = |s: &Sight| (s.after_mm - s.before_mm).abs();
            assert!(h.shown.windows(2).all(|w| gap(&w[0]) >= gap(&w[1])));
            for s in &h.shown {
                assert_eq!(s.before_mm, own[s.feature as usize]);
                assert_eq!(s.after_mm, looks[s.feature as usize]);
            }
        }
    }
}
