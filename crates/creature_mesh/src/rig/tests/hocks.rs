//! Genou et jarret arrière d'une bête ne claquent pas, aucun appui n'est sauté, et la marche ne dépend pas du nombre d'images
//! (décision 351). `--nocapture` imprime la mesure entière.

use super::walking::one_of;
use super::*;

/// Images par seconde : celles du jeu, puis de quoi distinguer un saut d'un mouvement vif.
const GAME: usize = 60;
const FINE: usize = 240;

/// Ce que font les pattes à métapode d'un corps ; l'arrière, puis l'avant.
struct Joints {
    past: Vec<Vec<[f64; 2]>>,
    /// Images en 1/30 s.
    span: usize,
    /// Plus grand changement du genou ou du jarret en 1/30 s, en degrés.
    swift: [f64; 2],
    /// Plus grand changement en une seule image.
    jump: [f64; 2],
    /// Jarret ou poignet le plus à l'envers, en degrés ; positif : du bon côté.
    back: [f64; 2],
}

impl Joints {
    fn new(rate: usize) -> Self {
        Self {
            past: Vec::new(),
            span: rate / 30,
            swift: [0.0; 2],
            jump: [0.0; 2],
            back: [180.0; 2],
        }
    }

    fn see(&mut self, rig: &Rig) {
        self.past.resize(rig.plan().legs.len(), Vec::new());
        for (leg, past) in rig.plan().legs.iter().zip(&mut self.past) {
            let Some(shank) = leg.metapod else { continue };
            let trunk = rig.pose()[leg.trunk].basis.transpose();
            let at = [leg.upper, leg.lower, shank, leg.paw].map(|b| trunk * rig.pose()[b].origin);
            // Pli dans le plan du corps, signé.
            let turn =
                |a: Vec3, b: Vec3| f64::from((a.z * b.y - a.y * b.z).atan2(a.z * b.z + a.y * b.y));
            let way = if leg.pole.z > 0.0 { 1.0 } else { -1.0 };
            let knee = turn(at[1] - at[0], at[2] - at[1]).to_degrees();
            let hock = turn(at[2] - at[1], at[3] - at[2]).to_degrees();
            let pair = leg.girdle.min(1);
            self.back[pair] = self.back[pair].min(way * hock);
            // Devant, le pli vrai : la projection d'une patte écartée fait des tours qu'on ne voit pas.
            let fold = |a: Vec3, b: Vec3| math::angle_between(a, b).to_degrees();
            past.push(if pair == 0 {
                [knee, hock]
            } else {
                [
                    fold(at[1] - at[0], at[2] - at[1]),
                    fold(at[2] - at[1], at[3] - at[2]),
                ]
            });
            let now = past.len() - 1;
            for (most, images) in [(&mut self.swift, self.span), (&mut self.jump, 1)] {
                if let Some(was) = now.checked_sub(images).map(|k| past[k]) {
                    for (joint, was) in past[now].into_iter().zip(was) {
                        most[pair] = most[pair].max((joint - was).abs());
                    }
                }
            }
        }
    }
}

/// Tous les bâtis à pattes dressées, à deux et à quatre pattes, sur leur corps le plus léger : celui qui va le plus vite. Pas
/// la tortue : ses pattes sont étalées, la règle ne la prend pas.
const BREEDS: [&str; 23] = [
    "courser", "camelid", "browser", "sloper", "grazer", "duiker", "hulk", "prowler", "bruin",
    "otter", "weasel", "hound", "springer", "rooter", "stalker", "badger", "burrower", "delver",
    "tatou", "bulwark", "wallower", "ratite", "strider",
];
/// Brouter, pas, petit trot, trot allongé, puis deux allures de course.
const PACES: [f64; 6] = [0.095, 0.2, 0.53, 0.7, 1.5, 3.0];
/// Les trois premières : là, un genou ou un jarret arrière ne tourne pas de plus de 35° en 1/30 s.
const CALM: usize = 3;
const SWIFT: f64 = 35.0;
/// Ceux qui vont plus vite, avec leur valeur du jour : de la vitesse, pas un saut, [`SHARE`] le dit. Ce sont de petits corps, à
/// cinq pas par seconde et plus, ou des pattes très pliées.
const QUICK: [(&str, f64); 18] = [
    ("courser", 41.0),
    ("camelid", 39.0),
    ("browser", 48.0),
    ("sloper", 51.0),
    ("grazer", 50.0),
    ("duiker", 48.0),
    ("prowler", 47.0),
    ("bruin", 37.0),
    ("otter", 51.0),
    ("weasel", 43.0),
    ("rooter", 44.0),
    ("stalker", 38.0),
    ("badger", 55.0),
    ("burrower", 53.0),
    ("delver", 49.0),
    ("tatou", 57.0),
    ("wallower", 39.0),
    ("strider", 39.0),
];
/// Part d'un mouvement de 1/30 s qui tient en 1/240 s, au plus : réparti, c'est un huitième ; un saut y est entier. Mesuré :
/// 0,45 au pire, une patte presque tendue qui quitte le sol en tournant sur place ; sans le lien, 0,8 à 1.
const SHARE: f64 = 0.5;
/// Sous ce mouvement, en degrés, la part ne dit plus rien.
const SLIGHT: f64 = 25.0;
/// Coude et poignet, à chaque allure : ce que faisaient les pattes avant de la marche d'avant, mesuré sur les mêmes corps. Tom
/// a choisi celles-là le 1/01/2027, devant les deux films de S03 : ce plafond dit « pas plus vif », pas « voilà le mieux ».
const FRONT: [f64; 6] = [60.0, 71.0, 86.0, 77.5, 89.0, 90.0];

/// Ce que font les pattes de ce corps à une allure établie.
fn steady(
    recipe: &Recipe,
    linked: bool,
    tall: bool,
    froude: f64,
    slope: f32,
    rate: usize,
) -> Joints {
    let (mut rig, mut motion) = settled(recipe);
    rig.stand_tall(tall);
    rig.link_hocks(linked);
    motion.speed = rig.gait.speed_at(froude);
    let step = 1.0 / rate as f64;
    go_at(&mut rig, &mut motion, slope, 3 * rate, step, |_| {});
    let mut joints = Joints::new(rate);
    go_at(&mut rig, &mut motion, slope, 3 * rate, step, |rig| {
        joints.see(rig)
    });
    joints
}

/// Départ, demi-tour, tour sur place, reprise, arrêt, puis bouche au sol et relevée, d'un trait.
fn changing(recipe: &Recipe, linked: bool, tall: bool, rate: usize) -> [(&'static str, Joints); 6] {
    let (mut rig, mut motion) = settled(recipe);
    rig.stand_tall(tall);
    rig.link_hocks(linked);
    let fast = rig.gait.speed_at(0.5);
    let step = 1.0 / rate as f64;
    ["start", "turn", "pivot", "again", "halt", "graze"].map(|stage| {
        let mut joints = Joints::new(rate);
        for k in 0..2 * rate {
            let t = k as f64 * step;
            (motion.speed, motion.turn_rate) = match stage {
                "start" => (fast * (2.0 * t).min(1.0), 0.0),
                "turn" => (0.5 * fast, 2.1),
                "pivot" => (0.0, 2.1),
                "again" => (fast, 0.0),
                "halt" => (fast * (1.0 - 3.0 * t).max(0.0), 0.0),
                _ => (0.0, 0.0),
            };
            if stage == "graze" {
                let weight = math::smoothstep(0.0, 0.7, t) * (1.0 - math::smoothstep(1.2, 1.9, t));
                let down = bite(&rig, &motion, -0.15, weight);
                rig.reach(down);
            }
            go_at(&mut rig, &mut motion, 0.0, 1, step, |rig| joints.see(rig));
        }
        (stage, joints)
    })
}

/// Tout ce qu'un bâti fait de ses pattes, à 60 puis à 240 images par seconde, et l'allure s'il en tient une.
fn all_of(name: &str, recipe: &Recipe, linked: bool) -> Vec<(String, Option<usize>, [Joints; 2])> {
    let tall = crate::fauna::stands_tall(name);
    let mut told = Vec::new();
    for (k, froude) in PACES.into_iter().enumerate() {
        for slope in [0.0, -0.17, 0.17] {
            let both = [GAME, FINE].map(|rate| steady(recipe, linked, tall, froude, slope, rate));
            told.push((format!("froude {froude} slope {slope}"), Some(k), both));
        }
    }
    let [game, fine] = [GAME, FINE].map(|rate| changing(recipe, linked, tall, rate));
    for ((stage, game), (_, fine)) in game.into_iter().zip(fine) {
        told.push((stage.into(), None, [game, fine]));
    }
    for (case, _, [game, fine]) in &told {
        println!(
            "HOCK: {name} {linked} {case} game {:.1?} {:.1?} fine {:.1?} {:.1?} {:.1?}",
            game.swift, game.back, fine.swift, fine.jump, fine.back
        );
    }
    told
}

/// Le mouvement tient-il en une image ?
fn leaps(fine: &Joints) -> bool {
    fine.jump[0] > SHARE * fine.swift[0].max(SLIGHT)
}

/// Jamais de jarret à l'envers, jamais un mouvement d'un seul coup, à aucune allure ni entre deux.
#[test]
fn a_beast_never_snaps_its_hind_legs() {
    let mut wrong = Vec::new();
    for (name, recipe) in one_of(&BREEDS) {
        let quick = QUICK.iter().find(|one| one.0 == name);
        let swift = quick.map_or(SWIFT, |one| one.1);
        for (case, pace, [game, fine]) in all_of(name, &recipe, true) {
            let mut hold = |good: bool, what: &str| {
                if !good {
                    wrong.push(format!("{name}, {case}: {what}"));
                }
            };
            hold(
                game.back[0].min(fine.back[0]) > 0.0,
                "hock turned inside out",
            );
            hold(!leaps(&fine), "leapt in one image");
            if let Some(k) = pace {
                hold(
                    k >= CALM || game.swift[0] <= swift,
                    &format!("hind {:.1} degrees", game.swift[0]),
                );
                hold(
                    game.swift[1] <= FRONT[k],
                    &format!("front {:.1} degrees", game.swift[1]),
                );
            }
        }
    }
    // Le témoin : sans ce lien, l'essai tombe des deux façons.
    for (name, recipe) in one_of(&["courser", "sloper", "prowler", "strider"]) {
        let old = all_of(name, &recipe, false);
        let inside_out = old.iter().any(|one| one.2[0].back[0] < -50.0);
        if !inside_out || !old.iter().any(|one| leaps(&one.2[1])) {
            wrong.push(format!("{name}: the free hock passes"));
        }
    }
    assert!(wrong.is_empty(), "{}", wrong.join("\n"));
}

/// Images du milieu de l'appui où une patte est en l'air, puis toutes ces images.
fn missed(recipe: &Recipe, froude: f64, slope: f32, rate: usize) -> [usize; 2] {
    let (mut rig, mut motion) = settled(recipe);
    rig.stand_tall(true);
    rig.link_hocks(true);
    motion.speed = rig.gait.speed_at(froude);
    let step = 1.0 / rate as f64;
    go_at(&mut rig, &mut motion, slope, 4 * rate, step, |_| {});
    let mut told = [0; 2];
    go_at(&mut rig, &mut motion, slope, 10 * rate, step, |rig| {
        for (leg, foot) in rig.plan().legs.iter().zip(rig.feet()) {
            if (0.05..0.35).contains(&rig.gait.phase(leg.girdle, leg.side)) {
                told[0] += usize::from(!foot.planted);
                told[1] += 1;
            }
        }
    });
    told
}

/// Une patte partie trop tôt se pose à l'heure : aucun appui n'est sauté, même à 30 images par seconde.
#[test]
fn an_upright_beast_lands_every_step() {
    let mut wrong = Vec::new();
    for (name, recipe) in one_of(&[
        "courser", "camelid", "browser", "sloper", "grazer", "duiker", "bruin",
    ]) {
        for rate in [30, GAME] {
            for froude in [0.2, 0.53, 0.7] {
                for slope in [0.0, -0.17, 0.17] {
                    let [off, all] = missed(&recipe, froude, slope, rate);
                    let case = format!(
                        "{name} {rate} images froude {froude} slope {slope}: {off} of {all}"
                    );
                    println!("LAND: {case}");
                    if off * 100 > all {
                        wrong.push(case);
                    }
                }
            }
        }
    }
    assert!(wrong.is_empty(), "{}", wrong.join("\n"));
}

/// Genou arrière le plus fermé, pied posé, au petit trot à plat.
fn knee(recipe: &Recipe, rate: usize, linked: bool) -> f64 {
    let (mut rig, mut motion) = settled(recipe);
    rig.stand_tall(true);
    rig.link_hocks(linked);
    motion.speed = rig.gait.speed_at(0.53);
    let step = 1.0 / rate as f64;
    go_at(&mut rig, &mut motion, 0.0, 4 * rate, step, |_| {});
    let mut least = 180.0_f64;
    go_at(&mut rig, &mut motion, 0.0, 10 * rate, step, |rig| {
        let feet = rig.plan().legs.iter().zip(rig.feet());
        for (leg, _) in feet.filter(|(leg, foot)| leg.girdle == 0 && foot.planted) {
            let Some(shank) = leg.metapod else { continue };
            let [hip, knee, hock] = [leg.upper, leg.lower, shank].map(|b| rig.pose()[b].origin);
            least = least.min(math::angle_between(hip - knee, hock - knee).to_degrees());
        }
    });
    least
}

/// À 30 images par seconde, le plancher du jeu, le genou ne s'écrase pas plus qu'à 60 : la borne du petit trot de `walking.rs`
/// tient à toutes les cadences. Sans les deux demi-pas ([`LONGEST`]), il tombe.
#[test]
fn a_slow_game_does_not_crush_the_knee() {
    let mut wrong = Vec::new();
    for (name, recipe) in one_of(&[
        "courser", "camelid", "browser", "sloper", "grazer", "duiker",
    ]) {
        for rate in [30, 35, 40, 45, 50, 54, 56, 60, 120] {
            let least = knee(&recipe, rate, true);
            println!("IMAGES: {name} {rate}: {least:.1}");
            if least < 84.0 {
                wrong.push(format!("{name} at {rate}: {least:.1}"));
            }
        }
        let whole = knee(&recipe, 30, false);
        println!("IMAGES: {name} 30, in one step: {whole:.1}");
        if ["browser", "sloper", "grazer"].contains(&name) && whole >= 84.0 {
            wrong.push(format!("{name}: one long step passes, {whole:.1}"));
        }
    }
    assert!(wrong.is_empty(), "{}", wrong.join("\n"));
}
