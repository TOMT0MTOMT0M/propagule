//! Ce qu'un corps sait faire : fonctions pures et déterministes de [`Body`].
//!
//! Formules : `docs/propositions/corps-et-competences.md` §3. Constantes : [`crate::tuning`].
//! Unités dans les noms : `mm_s`, `mm`, `mw` (milliwatts), `mj` (millijoules), `ms`, `pm`
//! (millièmes). Les coûts sont en énergie de nourriture ; les puissances et le souffle, en
//! travail mécanique du muscle.

use crate::body::{Body, MusclePool};
use crate::fixed::{icbrt, log2_q8, mass_pow_017, mass_pow_032};
use crate::recipe::Recipe;
use crate::senses::Senses;
use crate::stats::{kleiber_mw, GRAVITY, PI_DEN, PI_NUM};
use crate::tuning::*;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Gait {
    /// Sans patte : ondulation ou accordéon.
    Crawl,
    Walk,
    /// Deux pattes, ou une seule.
    Run,
    Trot,
    Gallop,
    /// Six pattes et plus : onde lente, puis groupes alternés.
    Wave,
    Alternating,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Flight {
    None,
    Glide,
    /// Par à-coups : décolle avec élan, plane entre deux efforts.
    Burst,
    /// Vol battu soutenu.
    Flap,
    /// Stationnaire durable.
    Hover,
}

/// Ce qui empêche de voler mieux.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FlightLimit {
    Nothing,
    NoWings,
    /// Ailes trop petites pour ce poids.
    WingLoading,
    /// Muscles de vol trop faibles.
    Power,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SwimMode {
    None,
    Paddle,
    Undulation,
    TailBlade,
    UnderwaterWings,
    Jet,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Buoyancy {
    Floats,
    Neutral,
    Sinks,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ClimbMode {
    None,
    Claws,
    Pads,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Ground {
    pub legs: u32,
    pub leg_length_mm: u64,
    pub walk_mm_s: u64,
    /// Au-dessus : trot, course ou groupes alternés.
    pub run_from_mm_s: u64,
    /// Au-dessus : galop. `None` si ce corps ne galope pas.
    pub gallop_from_mm_s: Option<u64>,
    pub sprint_mm_s: u64,
    /// Allure tenable sans entamer le souffle.
    pub cruise_mm_s: u64,
    /// Durée du sprint, souffle plein. `None` : sans limite.
    pub sprint_ms: Option<u64>,
    /// Les os d'appui sont trop minces : ni galop ni saut.
    pub fragile: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Endurance {
    pub rest_mw: u64,
    /// Dépense métabolique la plus haute tenable, repos compris.
    pub aerobic_mw: u64,
    pub breath_mj: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Jump {
    pub speed_mm_s: u64,
    pub height_mm: u64,
    /// À l'arrêt, à 45°.
    pub standing_length_mm: u64,
    pub running_length_mm: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Flying {
    pub mode: Flight,
    pub limit: FlightLimit,
    /// Décolle à la verticale, sans élan.
    pub vertical_takeoff: bool,
    /// N/m² × 1000.
    pub wing_loading_mn_m2: u64,
    pub aspect_pm: u64,
    pub min_mm_s: u64,
    pub cruise_mm_s: u64,
    /// Finesse × 1000.
    pub glide_ratio_pm: u64,
    /// Vitesse de chute en plané, à la vitesse de croisière.
    pub sink_mm_s: u64,
    pub cruise_power_mw: u64,
    pub hover_power_mw: u64,
    pub sustained_power_mw: u64,
    pub peak_power_mw: u64,
}

/// Ce qu'il faut pour faire voler le corps, en plus de [`Flying`]. Tout à 0 sans voile.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Wings {
    pub area_mm2: u64,
    pub span_mm: u64,
    /// Traînée du corps : surface × coefficient.
    pub body_drag_mm2: u64,
    /// Finesse × 1000, corps compris ; [`Flying::glide_ratio_pm`] ne compte que l'aile.
    pub soar_ratio_pm: u64,
    /// Fréquence de battement en croisière (Pennycuick 1990), en millihertz.
    pub beat_mhz: u64,
    /// Masse la plus lourde que ces voiles portent, puis que ces muscles soutiennent en battant.
    pub carried_g: u64,
    pub flapped_g: u64,
    /// Durée du vol battu en croisière, souffle plein. `None` : sans limite, ou pas de vol battu.
    pub flap_ms: Option<u64>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Swimming {
    pub mode: SwimMode,
    pub surface_mm_s: u64,
    pub dive_mm_s: u64,
    pub buoyancy: Buoyancy,
    /// `None` : respire sous l'eau.
    pub breath_hold_ms: Option<u64>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Digging {
    pub pressure_kpa: u64,
    /// Avance en temps de jeu dans [`SOIL_KPA`] : meuble, terre, argile, roche. 0 = refusé.
    pub speed_mm_s: [u64; 4],
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Climbing {
    pub mode: ClimbMode,
    pub speed_mm_s: u64,
    /// Force de prise sur poids, × 1000. Il faut 2000.
    pub grip_pm: u64,
}

/// Énergie de nourriture, en plus du repos. 0 si l'action est impossible.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Costs {
    pub run_mj_per_m: u64,
    pub jump_mj: u64,
    pub fly_mj_per_m: u64,
    pub swim_mj_per_m: u64,
    /// Dans le sol le plus dur entamé, par mètre de galerie en temps de jeu.
    pub dig_mj_per_m: u64,
    pub climb_mj_per_m: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Capabilities {
    pub mass_g: u64,
    pub ground: Ground,
    pub endurance: Endurance,
    pub jump: Jump,
    pub flight: Flying,
    pub wings: Wings,
    pub swim: Swimming,
    pub dig: Digging,
    pub climb: Climbing,
    pub costs: Costs,
    /// En dernier : l'empreinte des tests les sépare du reste.
    pub senses: Senses,
}

impl Capabilities {
    pub fn of(recipe: &Recipe) -> Self {
        Self::from_body(&Body::of(recipe))
    }

    pub fn from_body(body: &Body) -> Self {
        let endurance = endurance(body);
        let ground = ground(body, &endurance);
        let jump = jump(body, &ground);
        let flight = flight(body);
        let wings = wings(body, &flight, &endurance);
        let (swim, swim_power) = swim(body);
        let dig = dig(body);
        let climb = climb(body, &ground);
        // Coût par mètre d'une puissance mécanique tenue à une vitesse donnée.
        let per_metre = |power_mw: u64, speed: u64| {
            (metabolic(power_mw) * 1_000)
                .checked_div(speed)
                .unwrap_or(0)
        };
        let costs = Costs {
            run_mj_per_m: run_cost(body),
            // Énergie cinétique : g · mm²/s² = 10^-9 J.
            jump_mj: metabolic(body.mass_g * jump.speed_mm_s.pow(2) / 2_000_000),
            fly_mj_per_m: if flight.mode >= Flight::Burst {
                per_metre(flight.cruise_power_mw, flight.cruise_mm_s)
            } else {
                0
            },
            swim_mj_per_m: per_metre(swim_power, swim.surface_mm_s),
            dig_mj_per_m: per_metre(
                dig_power(body),
                dig.speed_mm_s
                    .iter()
                    .copied()
                    .filter(|v| *v > 0)
                    .min()
                    .unwrap_or(0),
            ),
            climb_mj_per_m: per_metre(
                climb.speed_mm_s * body.weight_mn() / CLIMB_YIELD_PM,
                climb.speed_mm_s,
            ),
        };
        Self {
            mass_g: body.mass_g,
            ground,
            endurance,
            jump,
            flight,
            wings,
            swim,
            dig,
            climb,
            costs,
            senses: body.senses,
        }
    }

    /// Hauteur de chute que ce corps encaisse sans se blesser : ses pattes amortissent, sa masse
    /// aggrave (à taille égale, le choc croît plus vite que les os). À régler.
    pub fn safe_fall_mm(&self) -> u64 {
        let legs = (self.jump.height_mm * 3 / 2).max(self.ground.leg_length_mm * 5 / 2);
        // ∛(20 kg / masse), en millièmes.
        let light = icbrt(u128::from(20_000_000_000_000 / self.mass_g.max(1)));
        (legs * light.clamp(500, 1_600) / 1_000).max(600)
    }

    /// Allure à cette vitesse.
    pub fn gait(&self, speed_mm_s: u64) -> Gait {
        let g = &self.ground;
        let fast = speed_mm_s >= g.run_from_mm_s;
        match g.legs {
            0 => Gait::Crawl,
            _ if !fast && g.legs < 6 => Gait::Walk,
            1 | 2 => Gait::Run,
            3..=5 if g.gallop_from_mm_s.is_some_and(|v| speed_mm_s >= v) => Gait::Gallop,
            3..=5 => Gait::Trot,
            _ if fast => Gait::Alternating,
            _ => Gait::Wave,
        }
    }

    /// Combien de temps on court à cette vitesse, souffle plein. `None` : sans limite. Au-dessus
    /// de la croisière, tout le travail est pris sur le souffle.
    pub fn run_ms(&self, speed_mm_s: u64) -> Option<u64> {
        run_ms(
            self.costs.run_mj_per_m,
            &self.endurance,
            self.ground.cruise_mm_s,
            speed_mm_s,
        )
    }
}

fn run_ms(cost: u64, endurance: &Endurance, cruise: u64, speed: u64) -> Option<u64> {
    if speed <= cruise {
        return None;
    }
    let work_mw = cost * speed / 1_000 * MUSCLE_EFFICIENCY_PM / 1_000;
    Some(endurance.breath_mj * 1_000 / work_mw.max(1))
}

/// Travail mécanique vers énergie de nourriture.
fn metabolic(mechanical: u64) -> u64 {
    mechanical * 1_000 / MUSCLE_EFFICIENCY_PM
}

/// Effet des fibres rapides : 1 à mi-chemin, ± [`FAST_SWING_PM`] aux deux bouts.
fn fast_pm(pool: &MusclePool) -> u64 {
    1_000 - FAST_SWING_PM + 2 * FAST_SWING_PM * pool.fast() / 255
}

/// `100 W/kg · M^-0,17`, en mW pour ce groupe de muscles.
fn base_power(body: &Body, mass_mg: u64) -> u64 {
    let per_kg = SUSTAINED_MW_PER_KG * mass_pow_017(body.mass_g) / 65_536;
    (u128::from(mass_mg) * u128::from(per_kg) / 1_000_000) as u64
}

fn sustained(body: &Body, pool: &MusclePool) -> u64 {
    base_power(body, pool.mass_mg) * (2_000 - fast_pm(pool)) / 1_000
}

fn peak(body: &Body, pool: &MusclePool) -> u64 {
    base_power(body, pool.mass_mg) * PEAK_PM / 1_000 * fast_pm(pool) / 1_000
}

fn run_cost(body: &Body) -> u64 {
    body.mass_g * RUN_COST_MJ_PER_KG_M / 1_000 * mass_pow_032(body.mass_g) / 65_536
}

fn endurance(body: &Body) -> Endurance {
    let rest_mw = kleiber_mw(body.mass_g);
    let fast = body.muscle.fast();
    let scope = if fast <= 128 {
        AEROBIC_SLOW_PM - (AEROBIC_SLOW_PM - 1_000) * fast / 128
    } else {
        1_000 - (1_000 - AEROBIC_FAST_PM) * (fast - 128) / 127
    };
    Endurance {
        rest_mw,
        aerobic_mw: rest_mw * AEROBIC_SCOPE * scope / 1_000,
        breath_mj: peak(body, &body.muscle) * BREATH_SECONDS,
    }
}

/// `√(Fr · g · L)`.
fn froude_speed(froude_pm: u64, length_mm: u64) -> u64 {
    (froude_pm * GRAVITY * length_mm / 1_000).isqrt()
}

/// Courbe [`SPRINT_FROUDE`], linéaire en logarithme de la masse.
fn sprint_froude(mass_g: u64) -> u64 {
    let x = log2_q8(mass_g);
    let points = SPRINT_FROUDE.map(|(m, fr)| (log2_q8(m), fr));
    if x <= points[0].0 {
        return points[0].1;
    }
    for pair in points.windows(2) {
        let ((x0, y0), (x1, y1)) = (pair[0], pair[1]);
        if x <= x1 {
            return (y0 * (x1 - x) + y1 * (x - x0)) / (x1 - x0);
        }
    }
    points[points.len() - 1].1
}

fn ground(body: &Body, endurance: &Endurance) -> Ground {
    let legs = body.leg_count;
    let length = body.leg_length_mm;
    let fragile = body.bone_stress_kpa > BONE_LIMIT_KPA;
    let clamp = |v: u64, (lo, hi): (u64, u64)| v.clamp(lo, hi);
    let (walk, run_from, sprint) = if legs == 0 {
        let share = body.share_pm(&body.axial) * 1_000 / CRAWL_REFERENCE_PM;
        let froude = CRAWL_FROUDE_PM * clamp(share, STANCE_RANGE_PM) / 1_000;
        let sprint = froude_speed(froude, body.axis_length_mm);
        (sprint / 2, sprint, sprint)
    } else {
        let stance = body.share_pm(&body.stance) * 1_000 / STANCE_REFERENCE_PM;
        let lever = RUN_LEVER_PM * 1_000 / body.stance.lever_pm();
        let factors = [
            clamp(stance, STANCE_RANGE_PM),
            clamp(lever, RUN_LEVER_RANGE_PM),
            body.upright_pm.max(SPRAWLED_PM),
            1_000 - (body.armor_g * 1_000 / body.mass_g).min(600),
        ];
        let raw = factors
            .iter()
            .fold(sprint_froude(body.mass_g), |fr, f| fr * f / 1_000);
        let mut froude = raw * SPRINT_FROUDE_CEILING_PM / (raw + SPRINT_FROUDE_CEILING_PM);
        if fragile {
            froude = froude.min(GALLOP_FROUDE_PM);
        }
        let hobble = if legs == 1 { 2 } else { 1 };
        (
            froude_speed(WALK_FROUDE_PM, length) / hobble,
            froude_speed(TROT_FROUDE_PM, length) / hobble,
            froude_speed(froude, length) / hobble,
        )
    };
    let cost = run_cost(body).max(1);
    let spare = endurance.aerobic_mw.saturating_sub(endurance.rest_mw);
    let cruise = (spare * 1_000 / cost).min(sprint);
    let gallop = froude_speed(GALLOP_FROUDE_PM, length);
    let gallops = (3..=5).contains(&legs) && body.flexible_spine && !fragile && gallop < sprint;
    Ground {
        legs,
        leg_length_mm: length,
        walk_mm_s: walk.min(sprint),
        run_from_mm_s: run_from,
        gallop_from_mm_s: gallops.then_some(gallop),
        sprint_mm_s: sprint,
        cruise_mm_s: cruise,
        sprint_ms: run_ms(cost, endurance, cruise, sprint),
        fragile,
    }
}

fn jump(body: &Body, ground: &Ground) -> Jump {
    let muscle = u128::from(body.stance.mass_mg);
    let mass = u128::from(body.mass_g);
    let speed = if ground.legs == 0 || ground.fragile {
        0
    } else {
        // Travail : v² = 2 · 70 J/kg · φ.
        let by_work = (muscle * u128::from(2_000 * JUMP_WORK_J_PER_KG) / mass).isqrt() as u64;
        // Puissance : v³ = 4 · 250 W/kg · φ · course · tendon.
        let stroke = u128::from(body.leg_length_mm * body.leg_flexion / 180);
        let spring = u128::from(1_000 + TENDON_GAIN_PM * body.stance.tendon() / 255);
        let power = u128::from(4 * JUMP_POWER_W_PER_KG * fast_pm(&body.stance));
        let by_power = icbrt(muscle * power * stroke * spring / (1_000 * mass));
        by_work.min(by_power)
    };
    let height = speed * speed / (2 * GRAVITY);
    // À 45°, la moitié de l'énergie part vers le haut : v/√2 = v · 0,707.
    let vertical = speed * 707 / 1_000;
    let run_up = if speed > 0 {
        ground.sprint_mm_s * RUN_UP_PM / 1_000
    } else {
        0
    };
    Jump {
        speed_mm_s: speed,
        height_mm: height,
        standing_length_mm: 2 * height,
        running_length_mm: (vertical + run_up) * 2 * vertical / GRAVITY,
    }
}

fn flight(body: &Body) -> Flying {
    let useful =
        FLIGHT_MUSCLE_MAX_PM * 1_000 / body.share_pm(&body.flight).max(FLIGHT_MUSCLE_MAX_PM);
    let boosted = |power: u64| power * FLIGHT_BONUS_PM / 1_000 * useful / 1_000;
    let mut f = Flying {
        mode: Flight::None,
        limit: FlightLimit::NoWings,
        vertical_takeoff: false,
        wing_loading_mn_m2: 0,
        aspect_pm: 0,
        min_mm_s: 0,
        cruise_mm_s: 0,
        glide_ratio_pm: 0,
        sink_mm_s: 0,
        cruise_power_mw: 0,
        hover_power_mw: 0,
        sustained_power_mw: boosted(sustained(body, &body.flight)),
        peak_power_mw: boosted(peak(body, &body.flight)),
    };
    let (area, span) = (body.wing_area_mm2, body.wing_span_mm);
    if area == 0 || span == 0 {
        return f;
    }
    let weight = body.weight_mn();
    let wide = u128::from;
    f.wing_loading_mn_m2 = (wide(weight) * 1_000_000 / wide(area)) as u64;
    f.aspect_pm = (span * span * 1_000 / area).max(1);
    // v² = 2 Q / (ρ · C_L).
    let squared = wide(f.wing_loading_mn_m2) * 2_000_000_000 / wide(AIR_DENSITY_PM * LIFT_MAX_PM);
    f.min_mm_s = squared.isqrt() as u64;
    f.cruise_mm_s = f.min_mm_s * FLIGHT_CRUISE_PM / 1_000;

    let base_drag = if body.flight.mass_mg > 0 {
        WING_DRAG_PM
    } else {
        PATAGIUM_DRAG_PM
    };
    // π · e · AR, en millièmes.
    let slender = (PI_NUM * OSWALD_PM * f.aspect_pm / (PI_DEN * 1_000)).max(1);
    f.glide_ratio_pm = (slender * 1_000_000 / base_drag).isqrt() / 2;
    // Coefficients en millionièmes, à la vitesse de croisière.
    let lift = LIFT_MAX_PM * 1_000_000_000 / (FLIGHT_CRUISE_PM * FLIGHT_CRUISE_PM);
    let drag = base_drag * 1_000 + lift * lift / (slender * 1_000);
    f.sink_mm_s = f.cruise_mm_s * drag / lift;
    // Puissance = poids × vitesse de chute / rendement.
    let effective = |ideal: u128| (ideal * 1_000 / wide(FLAP_EFFICIENCY_PM)) as u64;
    f.cruise_power_mw = effective(wide(weight) * wide(f.sink_mm_s) / 1_000);
    // P² = W³ / (2 ρ π b² / 4) ; W en mN, b en mm, P en mW : facteur 1000.
    let disc = wide(AIR_DENSITY_PM * PI_NUM) * wide(span * span) / wide(2 * PI_DEN);
    f.hover_power_mw = effective((wide(weight).pow(3) * 1_000_000 / disc.max(1)).isqrt());

    if f.wing_loading_mn_m2 > MAX_WING_LOADING_MN_M2 {
        f.limit = FlightLimit::WingLoading;
        return f;
    }
    let climbs = f.peak_power_mw >= f.cruise_power_mw * BURST_MARGIN_PM / 1_000;
    (f.mode, f.limit) = if f.sustained_power_mw >= f.hover_power_mw {
        (Flight::Hover, FlightLimit::Nothing)
    } else if f.sustained_power_mw >= f.cruise_power_mw {
        (Flight::Flap, FlightLimit::Nothing)
    } else if climbs {
        (Flight::Burst, FlightLimit::Power)
    } else {
        (Flight::Glide, FlightLimit::Power)
    };
    f.vertical_takeoff = f.mode >= Flight::Flap && f.peak_power_mw >= f.hover_power_mw;
    f
}

fn wings(body: &Body, f: &Flying, endurance: &Endurance) -> Wings {
    let (area, span) = (body.wing_area_mm2, body.wing_span_mm);
    if area == 0 || span == 0 {
        return Wings::default();
    }
    let mass = u128::from(body.mass_g);
    // M^(2/3) en kg : ∛(g²) / 100, ici × 1000.
    let bulk = icbrt(mass * mass * 1_000_000_000) / 100;
    let body_drag_mm2 = BODY_DRAG_MM2 * bulk / 1_000;
    let wing_drag = if body.flight.mass_mg > 0 {
        WING_DRAG_PM
    } else {
        PATAGIUM_DRAG_PM
    };
    let slender = (PI_NUM * OSWALD_PM * f.aspect_pm / (PI_DEN * 1_000)).max(1);
    let drag = wing_drag + body_drag_mm2 * 1_000 / area;
    // 1,08 · √g · ρ^(-1/3) · M^(1/3) / (b · S^(1/4)), en mm et en grammes.
    let third = u128::from(icbrt(mass * 1_000_000_000)) / 10;
    let quarter = (u128::from(area) * 1_000_000_000_000).isqrt().isqrt();
    let beat = BEAT_FACTOR * third / (u128::from(span) * quarter).max(1);
    let share = u128::from(f.sustained_power_mw) * 1_000 / u128::from(f.cruise_power_mw.max(1));
    let missing = f.cruise_power_mw.saturating_sub(f.sustained_power_mw);
    let flaps = f.mode >= Flight::Burst;
    Wings {
        area_mm2: area,
        span_mm: span,
        body_drag_mm2,
        soar_ratio_pm: (slender * 1_000_000 / drag).isqrt() / 2,
        beat_mhz: beat as u64,
        carried_g: body.mass_g * MAX_WING_LOADING_MN_M2 / f.wing_loading_mn_m2.max(1),
        // La puissance demandée croît comme M^(3/2) à voile égale.
        flapped_g: body.mass_g * icbrt(share * share * 1_000) / 1_000,
        flap_ms: (flaps && missing > 0).then(|| endurance.breath_mj * 1_000 / missing.max(1)),
    }
}

/// Rend aussi la puissance mécanique du mode retenu.
fn swim(body: &Body) -> (Swimming, u64) {
    let mass = u128::from(body.mass_g);
    // Surface mouillée 0,1 · M^(2/3) m², plus les ailes repliées contre le corps.
    let wetted = icbrt(mass * mass * 1_000_000_000) + body.wing_area_mm2;
    // v³ = 2 η P / (1000 · S · C_D).
    let speed = |power_mw: u64, efficiency: u64, drag: u64| {
        let work = u128::from(power_mw) * u128::from(2_000_000_000 * efficiency);
        icbrt(work / u128::from(wetted * drag))
    };
    let slender = body.axis_length_mm >= SLENDER_RATIO * body.girth_mm;
    let axial = sustained(body, &body.axial);
    let modes = [
        (
            SwimMode::Paddle,
            PADDLE_WEBBED,
            sustained(body, &body.paddle),
        ),
        (SwimMode::Paddle, PADDLE_BARE, sustained(body, &body.stance)),
        (
            SwimMode::UnderwaterWings,
            UNDERWATER_WINGS,
            sustained(body, &body.fin_limb),
        ),
        (
            SwimMode::Undulation,
            UNDULATION,
            if slender { axial } else { 0 },
        ),
        (
            SwimMode::TailBlade,
            TAIL_BLADE,
            if body.tail_fin { axial } else { 0 },
        ),
        (SwimMode::Jet, JET, base_power(body, body.jet_mg)),
    ];
    let mut best = (SwimMode::None, 0, 0, 0);
    for (mode, (efficiency, drag), power) in modes {
        let dive = speed(power, efficiency, drag);
        if dive > best.2 {
            best = (mode, speed(power, efficiency, SURFACE_DRAG_PM), dive, power);
        }
    }
    let (lo, hi) = NEUTRAL_DENSITY_PM;
    let buoyancy = match body.density_pm {
        d if d < lo => Buoyancy::Floats,
        d if d > hi => Buoyancy::Sinks,
        _ => Buoyancy::Neutral,
    };
    // M^0,25 = √√(g / 1000), avec 16 bits de fraction.
    let quarter = ((mass << 64) / 1_000).isqrt().isqrt() as u64;
    let hold = (BREATH_HOLD_MS * quarter) >> 16;
    let swimming = Swimming {
        mode: best.0,
        surface_mm_s: best.1,
        dive_mm_s: best.2,
        buoyancy,
        breath_hold_ms: (!body.gills).then_some(hold),
    };
    (swimming, best.3)
}

fn dig_power(body: &Body) -> u64 {
    sustained(body, &body.dig) * DIG_DUTY_PM / 1_000
}

fn dig(body: &Body) -> Digging {
    let tunnel = (body.girth_mm * body.girth_mm * PI_NUM / PI_DEN).max(1);
    let shovel = body.shovel_mm2 * 1_000_000 / (tunnel * SHOVEL_REFERENCE_PM);
    let efficiency = DIG_EFFICIENCY_PM * shovel.clamp(SHOVEL_RANGE_PM.0, SHOVEL_RANGE_PM.1) / 1_000;
    let power = u128::from(dig_power(body));
    Digging {
        pressure_kpa: body.claw_pressure_kpa,
        // v = η P / (R · section), en temps de jeu.
        speed_mm_s: SOIL_KPA.map(|soil| {
            if body.claw_pressure_kpa < soil {
                return 0;
            }
            (power * u128::from(efficiency * DIG_TIME_SCALE) / u128::from(soil * tunnel)) as u64
        }),
    }
}

fn climb(body: &Body, ground: &Ground) -> Climbing {
    let weight = body.weight_mn().max(1);
    let claws = body.claw_grip_mn * 1_000 / weight;
    let pads = body.pad_mm2 * PAD_ADHESION_MN_MM2 * 1_000 / weight;
    let needed = GRIP_MARGIN * 1_000;
    let (mode, pool) = if claws >= needed {
        (ClimbMode::Claws, &body.clawed)
    } else if pads >= needed {
        (ClimbMode::Pads, &body.padded)
    } else {
        (ClimbMode::None, &body.clawed)
    };
    let speed = if mode == ClimbMode::None {
        0
    } else {
        (sustained(body, pool) * CLIMB_YIELD_PM / weight).min(ground.cruise_mm_s)
    };
    Climbing {
        mode,
        speed_mm_s: speed,
        grip_pm: claws.max(pads),
    }
}
