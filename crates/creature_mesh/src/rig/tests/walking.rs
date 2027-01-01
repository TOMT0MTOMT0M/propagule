//! Une bête qui marche ne se tapit pas (décision 325) : bassin, épaule, genou à l'appui, assiette et cadence,
//! à plat, en montée et en descente. Le joueur, lui, garde la loi d'avant : `gait/before.rs`. `--nocapture` imprime la mesure entière.
//!
//! Écartés de la mesure : ce qui marche vraiment plié (félin, tatou, fouisseur) et les colonnes, qui ont leur loi.

use super::*;

/// Brouter, marche tranquille, petit trot : 0,8, 1,2 et 1,9 m/s pour la bête du monde ouvert, de 86 kg.
const PACES: [f64; 3] = [0.095, 0.2, 0.53];
/// La pente où elle a été filmée, et la même en descente.
const SLOPES: [f32; 3] = [0.0, -0.14, 0.14];
/// Bassin au plus bas, en part de la hauteur debout. Le plancher d'avant, 0,86, tombe en pente ; le nôtre
/// cède jusque vers 0,91 au trot pour garder sa cadence, et le balancement du corps en prend un peu.
const LEAST_HIP: f64 = 0.885;
/// Un pied avant, au plus haut, au petit trot à plat, en hauteurs de hanche : 0,15 avant la décision.
const MOST_LIFT: f64 = 0.135;

/// Genou arrière le plus fermé, pied posé, à plat, à chacune de ces allures, en degrés (décision 326). Provisoire :
/// calculé à mi-appui, à 5° près, 104, 97,5 et 93,5, contre 92, 87 et 84 avec le genou d'avant, qui doit tomber ici.
const LEAST_KNEE: [f64; 3] = [98.0, 92.0, 88.0];
/// Au-delà, la patte marcherait raide : debout, le genou est à 115°.
const MOST_KNEE: [f64; 3] = [114.0, 109.0, 106.0];

/// Ce qu'on lit d'une allure établie, en moyennes sur cinq secondes.
#[derive(Debug, Default)]
struct Walk {
    /// Bassin puis épaule, en part de leur hauteur debout.
    hips: [f64; 2],
    /// Genou arrière le plus fermé, pied posé, en degrés.
    knee: f64,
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
        knee: 180.0,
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
        for (i, leg) in plan.legs.iter().enumerate() {
            let foot = &rig.feet()[i];
            let [hip, knee, paw] = [leg.upper, leg.lower, leg.paw].map(|b| rig.pose()[b].origin);
            if let (0, true, Some(shank)) = (leg.girdle, foot.planted, leg.metapod) {
                let hock = rig.pose()[shank].origin;
                let bent = math::angle_between(hip - knee, hock - knee).to_degrees();
                seen.knee = seen.knee.min(bent);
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
    for (name, recipe) in beasts(&["camelid", "courser", "sloper"]) {
        let natural = Gait::passage(Ability::of(&Capabilities::of(&recipe)).mass);
        for (k, froude) in PACES.into_iter().enumerate() {
            for slope in SLOPES {
                let (seen, low) = walk(&recipe, froude, slope, true);
                let case =
                    format!("{name}, froude {froude}, slope {slope}: low {low:.3}, {seen:.3?}");
                println!("WALK: {case}, passage {natural:.2}");
                assert!(seen.hips.iter().all(|h| *h > LEAST_HIP), "{case}");
                assert!(seen.pitch.abs() < 3.0, "{case}");
                assert!(seen.cadence < natural, "{case}: {natural:.2} in life");
                assert!(seen.slip < 0.004, "{case}");
                if (k, slope) == (0, 0.0) {
                    assert!(low > 0.955, "{case}");
                }
                if slope == 0.0 {
                    // Aucun pied lu laisserait le genou à 180 : le plafond le voit.
                    let open = LEAST_KNEE[k]..MOST_KNEE[k];
                    assert!(open.contains(&seen.knee), "{case}: knee not in {open:?}");
                }
                if (k, slope) == (2, 0.0) {
                    assert!(seen.lift < MOST_LIFT, "{case}");
                }
                if (k, slope) == (2, -0.14) {
                    // La loi d'avant, celle que le joueur garde, tombe au même endroit : l'essai voit le défaut.
                    let (crouched, low) = walk(&recipe, froude, slope, false);
                    println!("BEFORE: {name}, froude {froude}, slope {slope}: low {low:.3}, {crouched:.3?}");
                    assert!(
                        crouched.hips.iter().any(|h| *h < LEAST_HIP),
                        "{crouched:.3?}"
                    );
                }
            }
        }
    }
}

/// Arrêtée en pente, une bête n'a pas de foulée à faire : elle se tient aussi haut qu'à plat. Elle garde sa loi
/// quand on la repose ailleurs.
#[test]
fn a_halted_beast_stands_on_a_slope() {
    for (name, recipe) in beasts(&["camelid", "courser"]) {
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
