//! Ce que les bêtes savent de nous : la vue d'une chasseuse selon la posture et l'heure (règle 26 de
//! la spec 018, décision 87).

use core_sim::fauna::{react, Diet, Fauna, Province, Reaction, Scene, Temperament};
use core_sim::herds::{squares_around, Beast, Build, Group, Herds, Load, Player, Posture, Terrain};
use core_sim::shore::{Gait, Pressure, Temper};
use core_sim::Vec2;
use std::collections::BTreeMap;

const DT: f32 = 1.0 / 30.0;
const STILL: i32 = 4_000;
const CROUCHED: i32 = 2_000;
const STAGE: Vec2 = Vec2 {
    x: 20_000_000,
    y: 16_000_000,
};

/// Un pré plat, deux mètres au-dessus de la mer.
struct Flat;

impl Terrain for Flat {
    fn height_mm(&mut self, _: i64, _: i64) -> i32 {
        2_000
    }

    fn depth_mm(&mut self, _: i64, _: i64) -> i32 {
        -2_000
    }
}

/// Une chasseuse d'écart +1 au milieu de la scène, et nous à l'est.
struct Stage {
    herds: Herds,
    player: Player,
    bodies: BTreeMap<u32, (Vec2, f32, f32)>,
}

impl Stage {
    fn new(east_mm: i32) -> Self {
        let land = Province {
            land: 60,
            temperature: 45,
            water: 50,
            light: 50,
            altitude: 3,
            biome: 3,
            by_land: [true; 2],
        };
        let mut fauna = Fauna::draw(1, &[land; 32], 9).expect("land everywhere");
        let first = &mut fauna.species[0];
        (first.temperament, first.diet) = (Temperament::Hunting, Diet::Hunter);
        (first.start, first.paced) = (1, true);
        let mut herds = Herds::new(&fauna, 0, Temper::Brisk, Load::default());
        let player = Player {
            at: Vec2 {
                x: STAGE.x + east_mm,
                ..STAGE
            },
            radius_mm: 600,
            noise_mm: STILL,
            day: 4,
            ..Player::default()
        };
        for square in herds.lacking(&[player]) {
            herds.lay(square, None);
        }
        let square = squares_around(STAGE, 0)[0].1;
        let group = Group {
            id: square,
            species: 0,
            seed: 77,
            at: STAGE,
            places: vec![STAGE],
            instead: vec![],
            sheltered: false,
            stays: false,
        };
        herds.lay(square, Some(group));
        let build = Build {
            leg: 0.6,
            sprint: 8.0,
            radius: 0.7,
            mass_g: 20_000,
        };
        herds.embody(0, build);
        Self {
            herds,
            player,
            bodies: BTreeMap::new(),
        }
    }

    /// Un pas ; le corps suit sa règle à la lettre.
    fn tick(&mut self) -> Beast {
        for (id, (at, heading, speed)) in &self.bodies {
            self.herds.moved(*id, *at, *heading, *speed);
        }
        let beast = self.herds.step(DT, &[self.player], &mut Flat)[0];
        let speed = beast.pace * 8.0;
        let by = [beast.heading.sin(), beast.heading.cos()];
        let by = by.map(|v| (v * speed * DT * 1_000.0) as i32);
        let at = Vec2 {
            x: beast.at.x + by[0],
            y: beast.at.y + by[1],
        };
        self.bodies.insert(beast.id, (at, beast.heading, speed));
        beast
    }

    fn play(&mut self, seconds: f32) -> Vec<Beast> {
        (0..(seconds / DT) as u32).map(|_| self.tick()).collect()
    }
}

fn presses(beast: &Beast) -> bool {
    beast.posture >= Posture::Threaten
}

#[test]
fn a_hunter_sees_less_far_at_night_and_half_as_far_when_we_crouch() {
    for (night, crouching, far) in [
        (false, false, 40_000),
        (true, false, 17_500),
        (false, true, 20_000),
        (true, true, 8_750),
    ] {
        let seen = |distance_mm: i32, heard: bool, chasing: bool| {
            let scene = Scene {
                distance_mm,
                heard,
                night,
                crouching,
                chasing,
                ..Scene::default()
            };
            react(Temperament::Hunting, 1, 0, &scene) == Reaction::Hunt
        };
        assert!(seen(far, false, false) && !seen(far + 1, false, false));
        // Le bruit garde sa règle, et une chasse lancée ne se perd pas de vue.
        assert!(seen(far + 1, true, false) && seen(40_000, false, true));
        assert!(!seen(40_001, false, true));
    }
}

/// L'essai de la mission : 20 m, vingt secondes.
#[test]
fn crouched_at_night_we_pass_twenty_metres_away_and_standing_by_day_we_do_not() {
    let mut s = Stage::new(20_000);
    (s.player.night, s.player.noise_mm) = (true, CROUCHED);
    for beast in s.play(20.0) {
        assert!(!beast.wary && !presses(&beast), "{beast:?}");
    }
    let mut s = Stage::new(20_000);
    let told = s.play(3.0);
    assert!(told
        .iter()
        .any(|b| b.wary && b.posture == Posture::Threaten));
    assert!(told.iter().any(|b| b.posture == Posture::Hunt));
}

#[test]
fn crouching_ends_a_warning_but_not_a_chase() {
    // À 30 m, de jour : elle s'annonce, on se tapit, elle nous perd.
    let mut s = Stage::new(30_000);
    assert!(s.play(0.5).iter().any(presses));
    s.player.noise_mm = CROUCHED;
    assert!(!s.play(10.0).iter().any(presses));
    // Lancée de nuit depuis 15 m, elle nous suit au-delà de ce qu'elle verrait, même tapi.
    let mut s = Stage::new(15_000);
    s.player.night = true;
    let mut waited = 0;
    while s.tick().posture != Posture::Hunt {
        waited += 1;
        assert!(waited < 90, "elle ne part pas");
    }
    s.player.at.x += 10_000;
    s.player.noise_mm = CROUCHED;
    assert!(s.play(1.0).iter().all(|b| b.posture == Posture::Hunt));
}

/// Règle 23 de la spec 026 : une plaie ouverte et pas plus forte que nous, sa charge faite ou perdue, elle
/// fuit ou se tient au loin. Jamais son tempérament ne la ramène.
#[test]
fn a_wounded_one_that_is_not_stronger_never_comes_back() {
    let every = [
        Temperament::Fearful,
        Temperament::Territorial,
        Temperament::Hunting,
        Temperament::Sociable,
    ];
    for temperament in every {
        for gap in -2..=0 {
            for bits in 0..256_u32 {
                let on = |bit: u32| (bits >> bit) & 1 == 1;
                for distance_mm in [1_000, 5_000, 14_000, 20_000, 30_000, 60_000] {
                    let scene = Scene {
                        distance_mm,
                        heard: on(0),
                        wounded: on(1),
                        sheltered: on(2),
                        in_water: on(3),
                        night: on(4),
                        young: on(5),
                        attacked: on(6),
                        charged: on(7),
                        hurt: true,
                        ..Scene::default()
                    };
                    let refuge = scene.sheltered || scene.in_water;
                    if scene.attacked && !scene.charged && !refuge {
                        continue;
                    }
                    let close = scene.attacked || scene.heard || distance_mm <= 15_000;
                    let awaited = if close {
                        Reaction::Flee
                    } else {
                        Reaction::Ignore
                    };
                    for trust in [-50, 0, 40, 80] {
                        let told = react(temperament, gap, trust, &scene);
                        assert_eq!(told, awaited, "{temperament:?} {gap} {scene:?}");
                    }
                }
            }
        }
    }
}

/// `Player::crouched` lit la posture dans le bruit : la table et les allures doivent le permettre.
#[test]
fn the_posture_can_be_read_in_the_noise() {
    for temper in [Temper::Calm, Temper::Brisk, Temper::Harsh] {
        for day in 1..6 {
            let ears = Pressure::of(day, temper).ears;
            for gait in [Gait::Still, Gait::Walk, Gait::Trot, Gait::Run] {
                for crouching in [false, true] {
                    let player = Player {
                        noise_mm: gait.noise(crouching) * ears / 100,
                        day: 4,
                        ..Player::default()
                    };
                    let hushed = crouching && gait != Gait::Run;
                    assert_eq!(player.crouched(), hushed, "{temper:?} {gait:?} {crouching}");
                }
            }
        }
    }
}
