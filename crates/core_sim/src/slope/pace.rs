//! L'élan : ce que la puissance, la masse et la pente du trajet font de la vitesse. Tout est continu
//! de −40 à 40°, sans palier. Sans hasard : trébucher se voit venir et s'évite en ralentissant.

use super::{friction, GRAVITY, TUNING};

/// Un pas d'un corps au sol. Vitesses horizontales en m/s.
#[derive(Clone, Copy, Debug)]
pub struct Drive {
    pub speed: f32,
    /// Allure voulue ; nulle quand la commande est lâchée.
    pub wish: f32,
    /// Freinage demandé, ou virage trop court pour l'élan.
    pub brake: bool,
    /// Vitesse maximale du moment sur le plat : la pointe, ou la croisière à bout de souffle.
    pub top: f32,
    /// La pointe du corps, souffle plein : elle fixe sa vitesse sûre en descente.
    pub sprint: f32,
    pub power: f32,
    pub mass: f32,
    /// Pente dans le sens du déplacement, en tangente (`Relief::grade`).
    pub grade: f32,
    /// Instabilité rendue au pas précédent.
    pub wobble: f32,
    pub delta: f32,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Pace {
    pub speed: f32,
    /// Surcroît d'effort : le coût de course se multiplie par `1 + effort`.
    pub effort: f32,
    /// De 0 à 1 ; pleine, le corps trébuche.
    pub wobble: f32,
    pub fall: bool,
    /// Choc de la chute, en m/s ; 0 le reste du temps.
    pub shock: f32,
}

/// Part de la prise au sol qu'une masse garde : douce, bornée, toujours décroissante.
fn heft(mass: f32) -> f32 {
    let t = &TUNING;
    t.heavy + (t.light - t.heavy) / (1.0 + (mass / t.middling).max(0.0).sqrt())
}

pub fn pace(d: &Drive) -> Pace {
    let t = &TUNING;
    let tan = d.grade.clamp(-friction(), friction());
    let degrees = tan.atan().to_degrees();
    let (up, down) = (
        (degrees / t.limit).clamp(0.0, 1.0),
        (-degrees / t.limit).clamp(0.0, 1.0),
    );
    // Pesanteur le long du trajet, projetée à l'horizontale : g·sin·cos.
    let pull = GRAVITY * tan / (1.0 + tan * tan);
    let ease = (1.0 - up).powf(t.climb);
    let grip = t.grip * heft(d.mass);

    let wish = d.wish.clamp(0.0, d.top);
    let lift = 1.0 - (1.0 - (-degrees / t.boost_at).clamp(0.0, 1.0)).powi(2);
    let goal = wish.min(d.top * ease) * (1.0 + t.boost * lift * wish / d.top.max(0.1));
    let mut speed = d.speed;
    if goal > speed {
        let push = (d.power / (d.mass * speed.max(1.0))).min(grip);
        speed = goal.min(speed + (push * ease + (-pull).max(0.0)) * d.delta);
    } else {
        let (hold, loss) = if d.brake {
            (grip, t.brake_loss)
        } else {
            let slow = 1.0 + (speed / t.coast_speed).powi(2);
            let coast = t.coast + t.coast_slow / slow;
            (coast * heft(d.mass), t.coast_loss)
        };
        // La descente mange une part du ralentissement, jamais tout : lâché, on finit par s'arrêter.
        speed = goal.max(speed - (hold * (1.0 - loss * down) + pull.max(0.0)) * d.delta);
    }

    let safe = d.sprint.max(0.1) * (t.safe - t.safe_loss * t.limit * down);
    let excess = speed / safe - 1.0;
    let rate = t.wobble
        * if excess > 0.0 {
            excess
        } else {
            t.recover * excess
        };
    let wobble = (d.wobble + rate * d.delta).clamp(0.0, 1.0);
    let fall = wobble >= 1.0;
    Pace {
        speed: if fall { speed * t.fall_keep } else { speed },
        effort: if d.wish > 0.0 {
            t.effort * up.powf(1.5)
        } else {
            0.0
        },
        wobble: if fall { 0.0 } else { wobble },
        fall,
        shock: if fall { speed * t.fall_shock } else { 0.0 },
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const TOP: f32 = 10.0;

    fn beast(degrees: f32) -> Drive {
        Drive {
            speed: 0.0,
            wish: TOP,
            brake: false,
            top: TOP,
            sprint: TOP,
            power: 3_000.0,
            mass: 80.0,
            grade: degrees.to_radians().tan(),
            wobble: 0.0,
            delta: 1.0 / 60.0,
        }
    }

    /// Vitesse la plus haute en 30 s, temps pour en atteindre 90 %, instant de la chute.
    fn run(mut d: Drive) -> (f32, f32, Option<f32>) {
        let (mut speeds, mut fall) = (vec![], None);
        while (speeds.len() as f32) * d.delta < 30.0 && fall.is_none() {
            let p = pace(&d);
            if p.fall {
                fall = Some(speeds.len() as f32 * d.delta);
            } else {
                speeds.push(p.speed);
            }
            (d.speed, d.wobble) = (p.speed, p.wobble);
        }
        let held = speeds.iter().copied().fold(0.0, f32::max);
        let ready = speeds.iter().position(|&v| v >= 0.9 * held).unwrap_or(0);
        (held, ready as f32 * d.delta, fall)
    }

    /// Distance d'arrêt, commande lâchée ou freinée.
    fn stop(mut d: Drive, speed: f32, brake: bool) -> f32 {
        (d.speed, d.wish, d.brake) = (speed, 0.0, brake);
        let mut gone = 0.0;
        for _ in 0..(60.0 / d.delta) as usize {
            d.speed = pace(&d).speed;
            gone += d.speed * d.delta;
        }
        assert_eq!(d.speed, 0.0, "ne s'arrête pas");
        gone
    }

    #[test]
    fn slope_drives_speed_without_steps() {
        let held = |degrees| run(beast(degrees)).0 / TOP;
        assert_eq!((held(0.0), held(40.0)), (1.0, 0.0));
        assert!(held(-15.0) > 1.1 && held(-25.0) <= 1.35);
        assert!(held(15.0) > 0.7 && held(15.0) < 0.9 && (held(30.0) - 0.4).abs() < 0.05);
        // Continu : un dixième de degré ne change jamais la vitesse d'un coup.
        for i in -400..399 {
            let step = held(i as f32 * 0.1) - held((i + 1) as f32 * 0.1);
            assert!((-1e-4..0.1).contains(&step), "{i} : {step}");
        }
        // À bout de souffle on monte encore, plus lentement.
        let winded = Drive {
            top: 0.5 * TOP,
            ..beast(30.0)
        };
        let slow = run(winded).0;
        assert!(slow > 0.5 && slow < 0.7 * TOP * held(30.0));
    }

    #[test]
    fn momentum_and_mass_are_felt() {
        let flat = beast(0.0);
        let (fast, _, _) = run(beast(-15.0));
        assert!(stop(flat, fast, false) > stop(flat, TOP, false));
        assert!(stop(beast(-15.0), TOP, false) > stop(flat, TOP, false));
        assert!(stop(flat, TOP, true) < 0.7 * stop(flat, TOP, false));
        assert!(stop(flat, 1.5, false) < 0.5 && stop(beast(-25.0), TOP, false) < 60.0);
        for mass in [2.0, 80.0, 2_000.0] {
            let (one, two) = (
                Drive { mass, ..flat },
                Drive {
                    mass: 2.0 * mass,
                    ..flat
                },
            );
            assert!(run(two).1 > run(one).1);
            assert!(stop(two, TOP, true) > stop(one, TOP, true));
            assert!(stop(two, TOP, false) > stop(one, TOP, false));
        }
        for degrees in [-30.0, -15.0, 0.0, 15.0] {
            let at = |delta| Drive {
                delta,
                ..beast(degrees)
            };
            let (a, b) = (at(1.0 / 60.0), at(1.0 / 30.0));
            let near = |x: f32, y: f32| (x - y).abs() < 0.05 * x.max(1.0);
            assert!(near(run(a).0, run(b).0) && near(run(a).1, run(b).1));
            assert!(near(stop(a, TOP, false), stop(b, TOP, false)));
        }
    }

    #[test]
    fn a_reckless_descent_ends_in_a_fall() {
        let fall = run(beast(-38.0)).2.expect("dévale sans tomber");
        assert!(fall > 1.0, "trop tôt pour réagir : {fall}");
        let walk = Drive {
            wish: 0.25 * TOP,
            ..beast(-38.0)
        };
        assert_eq!(run(walk).2, None);
        assert_eq!(run(beast(-20.0)).2, None);
        // Freiner à mi-instabilité sauve.
        let mut d = Drive {
            speed: TOP,
            wobble: 0.5,
            wish: 0.0,
            brake: true,
            ..beast(-38.0)
        };
        for _ in 0..240 {
            let p = pace(&d);
            assert!(!p.fall);
            (d.speed, d.wobble) = (p.speed, p.wobble);
        }
        assert_eq!((d.speed, d.wobble), (0.0, 0.0));
    }

    /// `cargo test -p core_sim --lib pace::tests::table -- --nocapture`
    #[test]
    fn table() {
        println!(
            "pente | vitesse / plat | 90 % (s) | arrêt lâché (m) | freiné (m) | effort | chute"
        );
        for degrees in [-35.0, -25.0, -15.0, 0.0, 15.0, 25.0, 30.0, 35.0, 40.0] {
            let d = beast(degrees);
            let (held, ready, fall) = run(d);
            let fall = fall.map_or("non".into(), |s| format!("{s:.1} s"));
            println!(
                "{degrees:>4}° | {:.2} | {ready:.1} | {:.1} | {:.1} | {:.2} | {fall}",
                held / TOP,
                stop(d, held, false),
                stop(d, held, true),
                pace(&d).effort
            );
        }
    }
}
