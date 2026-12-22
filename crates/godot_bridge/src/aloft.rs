//! Vol porté : portance, traînée et battement d'un corps dont les voiles sont ouvertes. Formules et
//! réglages repris du prototype `godot/flight/sim.gd` ; toutes les grandeurs viennent de
//! [`Capabilities`]. Le mouvement se calcule dans le plan vertical du cap ; le virage vient de
//! l'inclinaison.

use creature_core::capabilities::{Capabilities, Flight};
use creature_core::tuning;

const GRAVITY: f32 = 9.81;
const AIR: f32 = tuning::AIR_DENSITY_PM as f32 / 1_000.0;
const LIFT_MAX: f32 = tuning::LIFT_MAX_PM as f32 / 1_000.0;
const OSWALD: f32 = tuning::OSWALD_PM as f32 / 1_000.0;
const YIELD: f32 = tuning::FLAP_EFFICIENCY_PM as f32 / 1_000.0;
/// Coup de pouce de jeu sur la poussée des battements. À régler.
const THRUST_AID: f32 = 1.5;
/// Poussée au plus, en part du poids.
const THRUST_MAX: f32 = 0.6;
/// Inclinaison la plus forte en virage.
const BANK_MAX: f32 = 0.95;
/// Au-delà, l'arrivée au sol fait trébucher (m/s vers le bas).
const HARD_LANDING: f32 = 3.2;

/// Ce que les voiles permettent, en unités SI.
#[derive(Clone, Copy, Debug)]
pub struct Wings {
    pub area: f32,
    pub span: f32,
    pub aspect: f32,
    pub wing_drag: f32,
    /// Surface × coefficient du corps nu.
    pub body_drag: f32,
    pub stall_speed: f32,
    pub cruise: f32,
    pub ratio: f32,
    /// Watts mécaniques.
    pub sustained: f32,
    pub peak: f32,
    pub level: f32,
    pub hover: f32,
    /// Assez de muscle pour se pousser ; sinon ce corps ne fait que planer.
    pub flaps: bool,
    pub beat: f32,
}

impl Wings {
    /// Rien si ce corps ne vole pas.
    pub fn of(c: &Capabilities) -> Option<Self> {
        let (f, w) = (&c.flight, &c.wings);
        if f.mode == Flight::None {
            return None;
        }
        let si = |v: u64| v as f32 / 1_000.0;
        let drag = if f.sustained_power_mw > 0 {
            tuning::WING_DRAG_PM
        } else {
            tuning::PATAGIUM_DRAG_PM
        };
        Some(Self {
            area: w.area_mm2 as f32 * 1e-6,
            span: si(w.span_mm),
            aspect: si(f.aspect_pm),
            wing_drag: si(drag),
            body_drag: w.body_drag_mm2 as f32 * 1e-6,
            stall_speed: si(f.min_mm_s),
            cruise: si(f.cruise_mm_s),
            ratio: si(w.soar_ratio_pm).max(0.5),
            sustained: si(f.sustained_power_mw),
            peak: si(f.peak_power_mw),
            level: si(f.cruise_power_mw),
            hover: si(f.hover_power_mw),
            flaps: f.mode >= Flight::Burst,
            beat: si(w.beat_mhz).clamp(0.6, 14.0),
        })
    }
}

/// Ce que demande le pilote, en vol comme sous l'eau.
#[derive(Clone, Copy, Debug, Default)]
pub struct Order {
    /// 1 monter, -1 piquer ou plonger.
    pub climb: f32,
    pub flap: bool,
    pub brake: bool,
}

/// État du vol porté. `speed` et `rise` restent dans le marcheur.
#[derive(Clone, Copy, Debug, Default)]
pub struct Aloft {
    pub since: f32,
    /// Positif : on tourne vers les caps croissants.
    pub bank: f32,
    pub pitch: f32,
    pub airspeed: f32,
    /// 1 quand la voile lâche ; retombe seul.
    pub stall: f32,
    pub flap: f32,
    /// En tours : la partie entière compte les battements.
    pub phase: f32,
    pub tuck: f32,
    pub brake: f32,
    /// Portance sur poids.
    pub load: f32,
}

/// Mouvement entrant et sortant d'un pas de vol.
#[derive(Clone, Copy, Debug)]
pub struct Motion {
    pub mass: f32,
    pub speed: f32,
    pub rise: f32,
    /// Hauteur au-dessus du sol ou de l'eau.
    pub altitude: f32,
    /// Vitesse verticale de l'air.
    pub updraft: f32,
    /// Écart entre le cap voulu et le cap, 0 pour filer droit.
    pub error: f32,
    pub winded: bool,
    /// Rendus : vitesse de virage, puis travail pris sur le souffle (négatif : on récupère).
    pub turn: f32,
    pub spent: f32,
}

impl Aloft {
    pub fn step(&mut self, wings: &Wings, order: &Order, m: &mut Motion, delta: f32) {
        let ease = |k: f32| 1.0 - (-k * delta).exp();
        self.since += delta;
        let weight = m.mass * GRAVITY;
        let dive = (-order.climb).clamp(0.0, 1.0);
        let up = order.climb.clamp(0.0, 1.0);
        let flapping = order.flap && wings.flaps && dive < 0.5;
        // Près du sol, sans piqué ni battement, le corps se cabre seul : tout atterrissage laissé
        // à lui-même est propre.
        let near = 0.5 + 0.3 * wings.span + (-m.rise).max(0.0) * 0.45;
        let flare = m.altitude < near && m.rise < 0.3 && !flapping && dive < 0.5;
        let brake = if order.brake || flare { 1.0 } else { 0.0 };
        self.brake += (brake - self.brake) * ease(5.0);
        self.tuck += (dive - self.tuck) * ease(4.0);
        self.flap += (f32::from(u8::from(flapping)) - self.flap) * ease(6.0);
        let limit = BANK_MAX * (m.altitude / (0.35 * wings.span)).clamp(0.15, 1.0);
        let bank = (m.error * 1.3).clamp(-limit, limit);
        self.bank += (bank - self.bank) * ease(4.2 / m.mass.max(1.0).powf(0.2));

        let sink = m.rise - m.updraft;
        let v = m.speed.hypot(sink).max(0.1);
        self.airspeed = v;
        let gamma = sink.atan2(m.speed.max(0.01));
        let mut target = -(1.0 / wings.ratio).atan();
        if flapping {
            // Trop lent pour grimper, le corps reprend d'abord de la vitesse.
            let ready = ((v / wings.stall_speed - 0.8) / 0.35).clamp(0.0, 1.0);
            target = (0.10 + 0.30 * up) * ready - 0.04 * (1.0 - ready);
        } else if !order.brake {
            // Le nez descend de lui-même avant le décrochage : il faut se cabrer pour y tomber.
            target -= 0.45 * (1.1 - v / wings.stall_speed).clamp(0.0, 0.6);
        }
        target -= dive * 0.85;
        if flare {
            target = -0.05 - 0.05 * m.altitude.max(0.0);
        }

        // Portance : ce qu'il faut pour tenir la pente voulue, dans ce que la voile peut donner.
        let spread = 1.0 - 0.75 * self.tuck;
        let area = wings.area * spread;
        let q = 0.5 * AIR * v * v;
        let steer = v * 1.9 * (target - gamma);
        let wanted = GRAVITY * gamma.cos() / self.bank.cos().max(0.45) + steer;
        let most = LIFT_MAX + 0.35 * self.brake + 0.3 * self.flap;
        let slow = v < wings.stall_speed * 0.92;
        if slow && !flapping && order.brake && !flare && self.since > 1.0 {
            self.stall = 1.0;
        }
        self.stall = (self.stall - delta * 0.9).max(0.0);
        let hold = 1.0 - 0.55 * self.stall;
        let cl = (m.mass * wanted / (q * area).max(1e-3)).clamp(-0.5, most) * hold;
        let lift = (q * area * cl).clamp(-4.0 * weight, 4.0 * weight);
        let cl = lift / (q * area).max(1e-3);
        self.load = lift / weight;
        let slender = std::f32::consts::PI * OSWALD * wings.aspect * spread.max(0.3);
        let mut drag = q * area * (wings.wing_drag + cl * cl / slender);
        drag += q * wings.body_drag * (1.0 + 5.0 * self.brake);
        drag += q * wings.area * 0.22 * self.brake;

        let (along, over) = (m.speed / v, sink / v);
        let level = lift * self.bank.cos();
        let mut push = [
            -drag * along - level * over,
            -drag * over + level * along - weight,
        ];
        m.spent = -0.5 * wings.sustained.max(0.02 * weight);
        if flapping {
            let whole = wings.level.max(wings.sustained);
            let hard = whole + (wings.peak - whole).max(0.0) * (0.55 + 0.45 * up);
            let watts = if m.winded { wings.sustained } else { hard };
            // Lentement, chaque battement brasse plus d'air pour moins de portance.
            let labour = 1.0 + 1.2 * (1.0 - v / wings.cruise).clamp(0.0, 1.0);
            m.spent = watts * labour - wings.sustained;
            let thrust = (THRUST_AID * YIELD * watts / v.max(0.75 * wings.stall_speed))
                .min(THRUST_MAX * weight);
            let pulse = 1.0 + 0.6 * (self.phase * std::f32::consts::TAU).sin();
            let lean = 0.22 + 0.25 * up;
            push[0] += thrust * pulse * self.flap * lean.cos();
            push[1] += thrust * pulse * self.flap * lean.sin();
            if wings.peak >= wings.hover && !m.winded {
                let help = (1.0 - v / wings.stall_speed).clamp(0.0, 1.0);
                push[1] += weight * 1.12 * help * self.flap;
            }
        }
        self.phase += delta * wings.beat * (0.35 + 0.75 * self.flap);
        if self.flap < 0.02 {
            self.phase = self.phase.fract();
        }
        m.speed = (m.speed + push[0] / m.mass * delta).max(0.0);
        m.rise += push[1] / m.mass * delta;
        // Dernier mètre : l'air pris sous les voiles amortit.
        if flare && m.altitude < 0.25 * wings.span + 0.4 {
            m.rise += (m.rise.max(-1.1) - m.rise) * ease(6.0);
            m.speed -= m.speed * ease(0.9);
        }
        m.turn = lift * self.bank.sin() / (m.mass * m.speed.max(0.6 * wings.stall_speed));
        let mut nose = gamma + (cl - 0.5) * 0.12 + self.brake * 0.5 - self.stall * 0.45;
        if v < 0.6 * wings.stall_speed {
            nose = 0.35 * self.flap + 0.4 * self.brake;
        }
        self.pitch += (nose.clamp(-1.4, 1.1) - self.pitch) * ease(6.0);
    }

    /// Vrai si l'on se pose debout, faux si l'on trébuche.
    pub fn lands_well(&self, rise: f32, speed: f32, sprint: f32) -> bool {
        -rise < HARD_LANDING && speed < 1.35 * sprint.max(3.0)
    }
}
