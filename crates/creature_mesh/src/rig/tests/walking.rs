//! Une bête qui marche ne se tapit pas (décision 325) : bassin, épaule, genou à l'appui, assiette et cadence,
//! à plat, en montée et en descente. Le joueur, lui, garde la loi d'avant : `gait/before.rs`. `--nocapture` imprime la mesure entière.
//!
//! Quel bâti se redresse ([`stands_tall`]) est un choix d'allure, à juger sur image, pas une loi de la nature.

use super::*;
use crate::fauna::{breed_named, stands_tall};
use crate::rig::gait::before::{self, apart};
use crate::species::{species_of, Climate, Habitat, Reference};

/// Brouter, marche tranquille, petit trot : 0,8, 1,2 et 1,9 m/s pour la bête du monde ouvert, de 86 kg.
const PACES: [f64; 3] = [0.095, 0.2, 0.53];
/// La plus forte pente du terrain où elle a été filmée, montée puis descendue.
const SLOPES: [f32; 3] = [0.0, -0.14, 0.14];
/// Bassin au plus bas à chacune de ces allures, en part de la hauteur debout. Mesuré : 0,920, 0,917 et 0,862 au pire, en
/// pente de 14 %. La loi d'avant, au mieux de ses deux sens, fait 0,916, 0,877 et 0,847 : elle tombe au pas et au petit trot.
/// En broutant elle peut passer : là, rien ne sépare les deux.
const LEAST_HIP: [f64; 3] = [0.91, 0.91, 0.855];
/// Un pied avant, au plus haut, au petit trot à plat, en hauteurs de hanche : 0,147, comme avant la décision 325. Tom a choisi
/// cette levée le 1/01/2027, devant les films de S03 ; à 0,11, il regrettait l'ancienne.
const LIFT: std::ops::Range<f64> = 0.14..0.155;

/// Genou arrière le plus fermé, pied posé, à plat, à chacune de ces allures, en degrés (décision 326). Entre le genou d'avant,
/// 101° debout, qui fait au mieux 92,1, 87,6 et 83,4, et le nôtre, au pire 102,1, 92,2 et 84,8. Au petit trot il n'y a que
/// 1,4° entre les deux.
const LEAST_KNEE: [f64; 3] = [97.0, 90.0, 84.0];
/// Au-delà, la patte marcherait raide : debout, le genou est à 115°. Mesuré : 103, 94 et 92 au plus.
const MOST_KNEE: [f64; 3] = [109.0, 103.0, 100.0];

/// Les corps de ce bâti, petits puis gros, face à un joueur léger puis à un lourd ; `each` au plus par niveau. Hors de la
/// plage de ses animaux, un bâti nommé se bâtit quand même : ceux-là ne comptent pas.
fn kin(breed: &str, each: usize) -> Vec<Recipe> {
    let (least, most) = breed_named(breed).unwrap().life.mass_g;
    let mut found = Vec::new();
    for player in [families::fan_wing(), families::slab()] {
        let player = Reference::of(&player.unwrap());
        for level in -1..=1 {
            let made = (0..30).filter_map(|seed| {
                let climate = Climate::draw(Habitat::Maquis, &mut SplitMix64::new(seed));
                species_of(breed, seed, None, climate, level, &player)
            });
            let made = made.filter(|species| (least..=most).contains(&species.mass_g));
            found.extend(made.take(each).map(|species| species.recipe));
        }
    }
    assert!(!found.is_empty(), "{breed}: no body");
    found
}

/// Le plus léger de tous ces corps.
fn lightest(breed: &str) -> Recipe {
    let mass = |recipe: &Recipe| Capabilities::of(recipe).mass_g;
    kin(breed, 30).into_iter().min_by_key(mass).unwrap()
}

/// Une bête de chacun de ces bâtis, la plus légère.
pub(super) fn one_of(names: &[&'static str]) -> Vec<(&'static str, Recipe)> {
    let first = |name: &&'static str| (*name, lightest(name));
    names.iter().map(first).collect()
}

/// Ce qu'on lit d'une allure établie, en moyennes sur cinq secondes.
#[derive(Debug, Default)]
struct Walk {
    /// Bassin puis épaule, en part de leur hauteur debout.
    hips: [f64; 2],
    /// Genou le plus fermé, pied posé, en degrés, de chacune des deux pattes arrière.
    knees: [f64; 2],
    /// Inclinaison du tronc par rapport au sol, en degrés ; positive : croupe basse.
    pitch: f64,
    /// Foulées par seconde, comptées sur les poses.
    cadence: f64,
    /// Pied avant au plus haut, en hauteurs de hanche.
    lift: f64,
    /// Ce qu'un pied posé bouge au plus en une image, en mètres.
    slip: f64,
}

fn walk(recipe: &Recipe, froude: f64, slope: f32, tall: bool) -> (Walk, f64) {
    const IMAGES: usize = 300;
    let (mut rig, mut motion) = settled(recipe);
    rig.stand_tall(tall);
    let plan = Arc::clone(rig.plan());
    motion.speed = rig.gait.speed_at(froude);
    go(&mut rig, &mut motion, slope, 240, |_| {});
    let mut seen = Walk {
        knees: [180.0; 2],
        ..Walk::default()
    };
    let mut falls = 0;
    let mut before: Vec<Option<Vec3>> = vec![None; plan.legs.len()];
    go(&mut rig, &mut motion, slope, IMAGES, |rig| {
        falls += rig.footfalls().len();
        let mut off = [0.0; 2];
        for (k, girdle) in [&plan.girdles[0], &plan.girdles[1]].into_iter().enumerate() {
            let height = rig.supports[k].height - rig.supports[k].ground;
            seen.hips[k] += height / girdle.stand / IMAGES as f64;
            off[k] = height - girdle.stand;
        }
        seen.pitch += ((off[1] - off[0]) / plan.footing()).atan().to_degrees() / IMAGES as f64;
        let mut rear = 0;
        for (i, leg) in plan.legs.iter().enumerate() {
            let foot = &rig.feet()[i];
            let [hip, knee, paw] = [leg.upper, leg.lower, leg.paw].map(|b| rig.pose()[b].origin);
            if leg.girdle == 0 {
                if let (true, Some(shank)) = (foot.planted, leg.metapod) {
                    let hock = rig.pose()[shank].origin;
                    let bent = math::angle_between(hip - knee, hock - knee).to_degrees();
                    seen.knees[rear] = seen.knees[rear].min(bent);
                }
                rear += 1;
            }
            if leg.girdle > 0 && !foot.planted {
                let over = f64::from(foot.spot.y + slope * foot.spot.z);
                seen.lift = seen.lift.max(over / plan.hip_height);
            }
            if let (true, Some(was)) = (foot.planted, before[i]) {
                seen.slip = seen.slip.max(f64::from(was.distance(paw)));
            }
            before[i] = foot.planted.then_some(paw);
        }
    });
    seen.cadence = falls as f64 / plan.legs.len() as f64 / (IMAGES as f64 * STEP);
    (seen, rig.gait.low)
}

/// Au pas et au trot, en montée comme en descente, le bassin reste haut, le tronc ne pique pas et la bête ne
/// trottine pas. À l'allure où elle broute, à plat, la loi d'avant est gardée.
#[test]
fn a_walking_beast_does_not_crouch() {
    // Tout est mesuré avant de juger : les bornes se posent sur la mesure entière.
    let mut wrong = Vec::new();
    for (name, recipe) in one_of(&["camelid", "courser", "sloper", "grazer"]) {
        let natural = Gait::passage(Ability::of(&Capabilities::of(&recipe)).mass);
        let (mut least, mut former) = ([1.0_f64; 3], [0.0_f64; 3]);
        for (k, froude) in PACES.into_iter().enumerate() {
            for slope in SLOPES {
                let (seen, low) = walk(&recipe, froude, slope, true);
                let case =
                    format!("{name}, froude {froude}, slope {slope}: low {low:.3}, {seen:.3?}");
                println!("WALK: {case}, passage {natural:.2}");
                let mut hold = |good: bool, what: &str| {
                    if !good {
                        wrong.push(format!("{what}: {case}"));
                    }
                };
                let hips = seen.hips[0].min(seen.hips[1]);
                least[k] = least[k].min(hips);
                hold(hips > LEAST_HIP[k], "crouched");
                hold(seen.pitch.abs() < 3.0, "pitched");
                hold(seen.cadence < natural, "hurried");
                hold(seen.slip < 0.004, "slipped");
                if (k, slope) == (0, 0.0) {
                    hold(low > 0.955, "low on the flat");
                }
                if slope == 0.0 {
                    // Une patte jamais lue reste à 180 : le plafond la voit.
                    let open = LEAST_KNEE[k]..MOST_KNEE[k];
                    let held = seen.knees.iter().all(|knee| open.contains(knee));
                    hold(held, &format!("knee not in {open:?}"));
                }
                if (k, slope) == (2, 0.0) {
                    hold(LIFT.contains(&seen.lift), "forefoot too high or too low");
                }
                if slope != 0.0 {
                    // La loi d'avant, celle que le joueur garde : au pas et au petit trot elle tombe, en montée comme en descente.
                    let (crouched, low) = walk(&recipe, froude, slope, false);
                    println!("BEFORE: {name}, froude {froude}, slope {slope}: low {low:.3}, {crouched:.3?}");
                    former[k] = former[k].max(crouched.hips[0].min(crouched.hips[1]));
                }
            }
        }
        println!("BOUND: {name}: hips at least {least:.3?}, former law at best {former:.3?}, limits {LEAST_HIP:?}");
        if former[1] >= LEAST_HIP[1] || former[2] >= LEAST_HIP[2] {
            wrong.push(format!("{name}: the former law passes, {former:.3?}"));
        }
    }
    // Les autres bâtis redressés, dits sans être jugés : `bruin` n'a pas ce genou, et ne doit rien y gagner au petit trot.
    for (name, recipe) in one_of(&["browser", "duiker", "bruin"]) {
        for (froude, slope) in [0.2, 0.53].into_iter().flat_map(|f| SLOPES.map(|s| (f, s))) {
            let [before, now] = [false, true].map(|tall| walk(&recipe, froude, slope, tall).0.hips);
            println!(
                "ALSO: {name}, froude {froude}, slope {slope}: hips {before:.3?} to {now:.3?}"
            );
        }
    }
    assert!(wrong.is_empty(), "{}", wrong.join("\n"));
}

/// Arrêtée en pente, une bête n'a pas de foulée à faire : elle se tient aussi haut qu'à plat. Elle garde sa loi
/// quand on la repose ailleurs.
#[test]
fn a_halted_beast_stands_on_a_slope() {
    for (name, recipe) in one_of(&["camelid", "courser", "sloper"]) {
        for slope in [-0.14, 0.14] {
            let halted = |tall: bool| {
                let (mut rig, mut motion) = settled(&recipe);
                rig.stand_tall(tall);
                rig.reset(&motion, &mut |from: Vec3, _: Vec3| {
                    Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y))
                });
                motion.speed = rig.gait.speed_at(0.2);
                go(&mut rig, &mut motion, slope, 180, |_| {});
                motion.speed = 0.0;
                go(&mut rig, &mut motion, slope, 240, |_| {});
                (rig.gait.low, rig.gait.grade)
            };
            let [(low, grade), (before, _)] = [true, false].map(halted);
            let case =
                format!("{name}, slope {slope}, read as {grade:.2}: {before:.3} to {low:.3}");
            println!("HALT: {case}");
            assert!(grade > 0.1, "{case}");
            assert!(low > 0.96 && before < 0.95, "{case}");
        }
    }
}

/// Les allures où la cadence se lit à plat : celles de [`PACES`], et le trot du jeu (`TROT_FROUDE_PM`, 0,50) avec ses abords.
const FLAT_PACES: [f64; 5] = [0.095, 0.2, 0.48, 0.5, 0.53];
/// Part de cadence qu'une bête redressée prend au plus à plat : au-delà, elle trottinerait (décision 325).
const MOST_HURRY: f64 = 1.10;

/// Redressée, à plat, aucune bête ne presse le pas de plus d'un dixième. À plat seulement : en pente la foulée raccourcit, et la
/// cadence monte de bien plus ; là, `a_walking_beast_does_not_crouch` la tient sous celle du passage au galop.
/// Cadence établie de chaque bâti à quatre pattes, sur plusieurs corps ; ceux qui gardent la loi d'avant sont
/// imprimés aussi, comme s'ils se redressaient.
#[test]
fn an_upright_breed_does_not_hurry_on_the_flat() {
    const BREEDS: [&str; 22] = [
        "courser", "camelid", "browser", "sloper", "grazer", "duiker", "hulk", "prowler", "bruin",
        "otter", "weasel", "hound", "springer", "rooter", "stalker", "badger", "burrower",
        "delver", "tatou", "bulwark", "wallower", "tortoise",
    ];
    let mut slow = Vec::new();
    for breed in BREEDS {
        let mut most = [0.0_f64; FLAT_PACES.len()];
        for recipe in kin(breed, 3).into_iter().chain([lightest(breed)]) {
            let gait = *rig_of(&recipe).unwrap().gait();
            let told = FLAT_PACES.map(|froude| {
                [false, true].map(|tall| {
                    let mut gait = gait;
                    gait.tall = tall;
                    for _ in 0..600 {
                        gait.advance(gait.speed_at(froude), STEP);
                    }
                    gait.frequency
                })
            });
            for (most, [before, now]) in most.iter_mut().zip(told) {
                *most = most.max(now / before);
            }
            let mass = Ability::of(&Capabilities::of(&recipe)).mass;
            let hip = gait.hip_height;
            println!("CADENCE: {breed}, {mass:.1} kg, hip {hip:.2}: {told:.2?}");
        }
        let upright = stands_tall(breed);
        println!("CADENCE: {breed}, upright {upright}, at most x{most:.3?}");
        if upright && most.iter().any(|m| *m > MOST_HURRY) {
            slow.push((breed, most));
        }
    }
    assert!(slow.is_empty(), "hurried on the flat: {slow:.3?}");
}

/// Demandée à deux pattes ou à six, la marche redressée ne change rien, pas même à l'arrêt ; à quatre, plus rien
/// dès que la bête est lancée (Froude 2).
#[test]
fn standing_tall_changes_four_legged_walks_only() {
    let all = (&before::PACES[..], &before::GRADES[..]);
    let risen = |recipe: &Recipe| {
        let mut rig = rig_of(recipe).unwrap();
        rig.stand_tall(true);
        *rig.gait()
    };
    for (name, recipe) in one_of(&["ratite", "strider", "loper", "ant", "scarab"]) {
        let gait = risen(&recipe);
        assert_ne!(gait.pairs, 2, "{name}");
        assert_eq!(apart(gait, all.0, all.1), 0, "{name}");
        if gait.pairs == 1 {
            assert!(gait.is_fitted(), "{name}");
        }
        if name == "strider" {
            // Le témoin : les mêmes pattes, à deux paires, changeraient. Lui seul : `loper` ne s'en écarterait jamais, et
            // `ratite` à peine.
            assert_eq!(gait.pairs, 1, "{name}");
            let mut four = gait;
            four.pairs = 2;
            assert!(
                apart(four, all.0, all.1) > 0,
                "{name}: nothing to hold back"
            );
        }
    }
    for (name, recipe) in one_of(&["camelid", "courser", "sloper"]) {
        let gait = risen(&recipe);
        assert!(apart(gait, &[0.53], &[0.14]) > 0, "{name}");
        assert_eq!(apart(gait, &[2.0, 2.5, 4.0, 9.0], all.1), 0, "{name}");
        // Partie du pas, elle rejoint l'ancienne loi.
        let low = [false, true].map(|tall| {
            let mut gait = gait;
            (gait.tall, gait.grade) = (tall, 0.14);
            for froude in [0.2, 2.5] {
                for _ in 0..900 {
                    gait.advance(gait.speed_at(froude), STEP);
                }
            }
            gait.low
        });
        assert!((low[0] - low[1]).abs() < 1e-6, "{name}: {low:?}");
    }
}

/// Une bête qui broute en pente, tourne sur place et s'arrête : ce que son bassin monte et descend. En montée la
/// hanche de marche est plus basse qu'à l'arrêt et en travers. Elle a 4 % de sa hauteur pour cela, entre `HIGHEST` et
/// `WALKING` : au-delà, elle se tapit.
#[test]
fn a_grazing_beast_does_not_bob_on_a_slope() {
    for (name, recipe) in one_of(&["camelid", "courser", "sloper"]) {
        let [before, now] = [false, true].map(|tall| {
            let (mut rig, mut motion) = settled(&recipe);
            rig.stand_tall(tall);
            let (mut least, mut most, mut rush) = (f64::INFINITY, 0.0_f64, 0.0_f64);
            let mut was = rig.gait.low;
            for turn in 0..8 {
                // Deux secondes de pas en tournant, deux d'arrêt.
                for (froude, rate) in [(0.095, 0.6), (0.0, 0.0)] {
                    motion.speed = rig.gait.speed_at(froude);
                    motion.turn_rate = rate;
                    go(&mut rig, &mut motion, -0.14, 120, |rig| {
                        if turn > 0 {
                            (least, most) = (least.min(rig.gait.low), most.max(rig.gait.low));
                            rush = rush.max((rig.gait.low - was).abs() / STEP);
                        }
                        was = rig.gait.low;
                    });
                }
            }
            let hip = 100.0 * rig.gait.hip_height;
            [hip * (most - least), hip * rush]
        });
        println!("GRAZE: {name}: hip moves {before:.1?} to {now:.1?} (cm, cm/s)");
        assert!(
            now[0] < 0.045 * 100.0 * rig_of(&recipe).unwrap().gait().hip_height,
            "{name}: {now:?}"
        );
    }
}
