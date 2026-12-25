//! Geste des ailes : où vont l'épaule, le coude, le poignet et chaque rayon, ouverts ou repliés.
//! Portage de `godot/locomotion/wing_pose.gd`.
//!
//! Le repli : l'éventail se ferme et le bras se plie en Z contre l'épaule, comme l'aile d'un
//! oiseau ; les rayons pointent ensemble vers la queue. La souplesse (rayons qui ploient,
//! membrane) vient ensuite, dans [`crate::veil_cloth`].

use super::flesh::Flesh;
use super::math::*;
use super::{BodyPlan, Motion, Wing};
use fast_surface_nets::glam::{Mat3, Vec3};
use std::f64::consts::{PI, TAU};

/// Plané, en radians, paire avant puis paires arrière : dièdre au-dessus de l'horizontale, flèche,
/// et relèvement en plus du bout des rayons. Les deux paires ne se superposent ainsi jamais.
const GLIDE_RAISE: [f64; 2] = [0.34, 0.06];
const GLIDE_SWEEP: [f64; 2] = [0.11, 0.30];
const GLIDE_TIP: [f64; 2] = [0.13, 0.08];
/// Respiration du plané : amplitude, battements par seconde, et correction en virage.
const BREATH: f64 = 0.05;
const BREATH_RATE: f64 = 0.33;
const TRIM: f64 = 0.5;
/// Paires d'ailes posées, au plus.
const PAIRS: usize = 4;

/// Une aile à cette image, telle que la lit l'étoffe.
#[derive(Clone, Debug, Default)]
pub struct Fold {
    /// Rang de l'aile dans [`BodyPlan::wings`].
    pub wing: usize,
    pub side: f64,
    pub pair: usize,
    /// 1 grande ouverte, 0 pliée, et vitesse du geste.
    pub open: f64,
    pub rate: f64,
    /// Épaule, coude(s), poignet dans le monde.
    pub spar: Vec<Vec3>,
    /// Sens de chaque rayon avant et après le pli transversal, et sa longueur.
    pub inner: Vec<Vec3>,
    pub outer: Vec<Vec3>,
    pub length: Vec<f32>,
    /// Avancement du repli de l'éventail et du bras, de 0 à 1.
    pub fan: f64,
    pub arm: f64,
    /// Repère du dos : travers, haut, avant.
    pub frame: Mat3,
}

impl Fold {
    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    fn shift(&mut self, by: Vec3) {
        let Self {
            wing: _,
            side: _,
            pair: _,
            open: _,
            rate: _,
            spar,
            inner: _,
            outer: _,
            length: _,
            fan: _,
            arm: _,
            frame: _,
        } = self;
        for place in spar {
            *place += by;
        }
    }
}

#[derive(Clone, Debug, Default)]
pub struct Wings {
    /// Paire avant d'abord.
    pub folds: Vec<Fold>,
    /// Au toucher, les ailes restent un instant mi-ouvertes avant de se ranger.
    held: f64,
    flew: bool,
    /// De 0 à 1 : les ailes se tiennent à l'horizontale plutôt que dans le roulis du corps.
    level: f64,
    /// De 0 à 1 : part du plané dans la pose, et horloge de sa respiration.
    glide: f64,
    clock: f64,
}

/// Ce qui place un os d'aile dans son geste : retard sur l'épaule, part du battement, plafond,
/// relèvement en plus.
#[derive(Clone, Copy)]
struct Beat {
    late: f64,
    reach: f64,
    ceiling: f64,
    tip: f64,
}

/// Rotations et poses en cours, os par os.
struct Posed<'a> {
    plan: &'a BodyPlan,
    turned: &'a mut [Mat3],
    pose: &'a mut [Frame],
}

impl Posed<'_> {
    fn turn(&mut self, i: usize, free: Mat3, way: Vec3, at: Vec3) {
        let bone = &self.plan.bones[i];
        self.turned[i] = arc(unit(free * bone.direction), way) * free;
        self.pose[i] = Frame {
            origin: at,
            basis: self.turned[i] * bone.rest.basis,
        };
    }
}

impl Wings {
    pub(crate) fn new(plan: &BodyPlan) -> Self {
        let mut folds = Vec::new();
        for pair in 0..PAIRS {
            for (index, wing) in plan.wings.iter().enumerate() {
                if wing.pair != pair {
                    continue;
                }
                let long =
                    |ray: &Vec<usize>| ray.iter().map(|i| plan.bones[*i].length).sum::<f64>();
                folds.push(Fold {
                    wing: index,
                    side: wing.side,
                    pair,
                    spar: vec![Vec3::ZERO; wing.spar.len() + 1],
                    inner: vec![Vec3::ZERO; wing.rays.len()],
                    outer: vec![Vec3::ZERO; wing.rays.len()],
                    length: wing.rays.iter().map(|ray| long(ray) as f32).collect(),
                    fan: 1.0,
                    arm: 1.0,
                    ..Fold::default()
                });
            }
        }
        Self {
            folds,
            ..Self::default()
        }
    }

    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    pub(super) fn shift(&mut self, by: Vec3) {
        let Self {
            folds,
            held: _,
            flew: _,
            level: _,
            glide: _,
            clock: _,
        } = self;
        for fold in folds {
            fold.shift(by);
        }
    }

    /// Ouverture de l'aile de devant, de 0 à 1.
    pub fn opened(&self) -> f64 {
        self.folds.first().map_or(0.0, |fold| fold.open)
    }

    pub(crate) fn pose(
        &mut self,
        plan: &BodyPlan,
        motion: &Motion,
        turned: &mut [Mat3],
        pose: &mut [Frame],
        flesh: &Flesh,
        delta: f64,
    ) {
        let mut goal = 0.0;
        if motion.flying {
            goal = 1.0 - 0.34 * motion.tuck;
        } else if self.flew {
            self.held = 0.18;
        }
        self.flew = motion.flying;
        let landing = self.held > 0.0 && !motion.flying;
        if landing {
            self.held -= delta;
            goal = 0.62;
        }
        // Au frein comme au sol : le roulis du virage ne tombe pas d'un coup au toucher.
        let mut level = 1.0;
        // Le plané s'efface devant le battement, le piqué et le frein ; au sol il tombe vite, pour
        // que les ailes touchent à plat.
        let mut soar = 0.0;
        if motion.flying {
            level = smoothstep(0.15, 0.8, motion.brake);
            soar =
                (1.0 - clamp(motion.flap, 0.0, 1.0)) * (1.0 - smoothstep(0.1, 0.7, motion.brake));
            soar *= 1.0 - smoothstep(0.0, 0.6, motion.tuck);
        }
        self.level = move_toward(self.level, level, delta * 4.0);
        let quick = if motion.flying { 2.2 } else { 8.0 };
        self.glide = move_toward(self.glide, soar, delta * quick);
        self.clock += delta;
        let mut posed = Posed { plan, turned, pose };
        for n in 0..self.folds.len() {
            let mut fold = std::mem::take(&mut self.folds[n]);
            // L'aile arrière se range la première et s'ouvre la dernière : elle passe dessous.
            let opening = goal > fold.open;
            let mut w = match (opening, landing) {
                (true, _) => 6.5,
                (false, true) => 12.0,
                (false, false) => 9.5,
            };
            if fold.pair > 0 {
                w *= if opening { 0.85 } else { 1.2 };
            }
            fold.rate += (w * w * (goal - fold.open) - 2.0 * w * fold.rate) * delta;
            fold.open = clamp(fold.open + fold.rate * delta, 0.0, 1.0);
            let shut = 1.0 - fold.open;
            fold.fan = smoothstep(0.0, 0.72, shut);
            fold.arm = smoothstep(0.10, 0.88, shut);
            self.place(&mut fold, motion, &mut posed, flesh);
            self.folds[n] = fold;
        }
    }

    fn place(&self, fold: &mut Fold, motion: &Motion, posed: &mut Posed, flesh: &Flesh) {
        let plan = posed.plan;
        let wing = &plan.wings[fold.wing];
        let side = wing.side;
        let base = posed.turned[wing.trunk];
        fold.frame = slerp_basis(along_back(posed, base), base, 0.25);
        let ceiling = if wing.pair > 0 {
            self.under(fold, base)
        } else {
            f64::INFINITY
        };
        let single = wing.spar.len() == 1;
        let shoulder = plan.bones[wing.spar[0]].head - plan.bones[wing.trunk].head;
        let mut at = posed.pose[wing.trunk].origin + base * shoulder;
        fold.spar[0] = at;
        let beaten =
            |i: usize, beat: Beat| self.beaten(plan, wing, i, base, motion, fold.open, beat);
        for (k, &i) in wing.spar.iter().enumerate() {
            let free = beaten(
                i,
                Beat {
                    late: k as f64 * 0.35,
                    reach: 0.5,
                    ceiling,
                    tip: 0.0,
                },
            );
            let laid = if single {
                // Un seul os : il se couche vers l'arrière, contre la hanche.
                vec3(0.42 * side, 0.34, -0.84)
            } else if k % 2 == 1 {
                vec3(-0.05 * side, -0.06, 1.0)
            } else {
                vec3(0.31 * side, 0.27, -0.90)
            };
            let bone = &plan.bones[i];
            let long = bone.length as f32;
            let mut way = between(free * bone.direction, fold.frame * laid, fold.arm);
            let mut end = at + way * long;
            if k > 0 || single {
                way = unit(flesh.clear(end, 0.014, side) - at);
                end = at + way * long;
            }
            posed.turn(i, free, way, at);
            at = end;
            fold.spar[k + 1] = at;
        }
        // Le bout des rayons remonte un peu plus que leur base.
        let tip = self.glide * GLIDE_TIP[wing.pair.min(1)];
        let last = (wing.rays.len() - 1).max(1) as f64;
        for (r, ray) in wing.rays.iter().enumerate() {
            let rank = r as f64 / last;
            let first = ray[0];
            let late = 0.75 + 0.35 * rank;
            let beat = Beat {
                late,
                reach: 1.0,
                ceiling,
                tip: 0.0,
            };
            let free = beaten(first, beat);
            // Repliés, les rayons s'empilent en toit : le bord d'attaque en bas, l'arrière contre
            // l'échine.
            let laid = if wing.pair > 0 {
                vec3(-0.06 * side, lerp(-0.10, 0.02, rank), -1.0)
            } else {
                vec3(-0.055 * side, lerp(-0.07, 0.0, rank), -1.0)
            };
            let laid = fold.frame * unit(laid);
            let way = between(free * plan.bones[first].direction, laid, fold.fan);
            let way = ray_clear(at, way, fold.length[r] * 0.55, side, flesh);
            fold.inner[r] = way;
            fold.outer[r] = way;
            posed.turn(first, free, way, at);
            if let Some(&second) = ray.get(1) {
                let late = late + 0.45;
                let tail = beaten(second, Beat { late, tip, ..beat });
                let bent = between(tail * plan.bones[second].direction, way, fold.fan);
                fold.outer[r] = bent;
                let knee = at + way * plan.bones[first].length as f32;
                posed.turn(second, free, bent, knee);
            }
        }
    }

    /// Pose battue ou planée d'un os d'aile, membrane tendue, depuis le tronc et non l'os
    /// précédent.
    #[allow(clippy::too_many_arguments)]
    fn beaten(
        &self,
        plan: &BodyPlan,
        wing: &Wing,
        index: usize,
        base: Mat3,
        motion: &Motion,
        open: f64,
        beat: Beat,
    ) -> Mat3 {
        let fore = wing.pair == 0;
        let phase = TAU * (motion.beat - 0.10 * wing.pair as f64) - beat.late;
        // La voile se rétracte un peu en remontant.
        let tuck = 0.16 * motion.flap * (phase + PI).sin().max(0.0) * open;
        // En piqué, les ailes se ramènent vers l'arrière, le long du corps.
        let mut sweep = (1.5 - plan.sweep_of(index)) * tuck + 1.15 * motion.tuck * open;
        // En frein, elles se tiennent à l'horizontale, même si le corps sort d'un virage. L'aile
        // arrière, petite, suit davantage le corps : mise à plat, elle y entrerait.
        let lean = f64::from(base.x_axis.y);
        let roll = clamp(lean, -1.0, 1.0).asin() * self.level * if fore { 1.0 } else { 0.35 };
        let base = about(unit(base.z_axis), -roll) * base;
        let size = if fore { 0.72 } else { 0.5 };
        // Sans battement ni plané, les ailes sont à plat.
        let carried = 0.10 + 0.05 * beat.late * clamp(motion.load, 0.0, 2.0);
        let mut raised = lerp(-0.02, carried, motion.flap) + 0.22 * motion.brake;
        raised += motion.flap * size * phase.cos() * lerp(0.65, 1.0, beat.reach);
        raised += self.soaring(wing, lean, beat) + beat.tip;
        sweep += self.glide * GLIDE_SWEEP[wing.pair.min(1)];
        raised = raised.min(beat.ceiling);
        let feather = -0.20 * motion.brake + 0.20 * motion.flap * phase.sin();
        base * about_ahead(wing.side * raised) * about_side(feather) * about_up(wing.side * sweep)
    }

    /// Dièdre du plané, jamais figé : une respiration lente, qui monte de la base vers le bout, et
    /// l'aile basse d'un virage qui se relève pour corriger le roulis (`lean` : roulis du corps).
    fn soaring(&self, wing: &Wing, lean: f64, beat: Beat) -> f64 {
        let phase = TAU * BREATH_RATE * self.clock - beat.late - 0.9 * wing.pair as f64;
        let wave = phase.sin() + 0.4 * (2.3 * phase + 1.7 * wing.side).sin();
        let trim = TRIM * (-wing.side * lean).max(0.0);
        self.glide * (GLIDE_RAISE[wing.pair.min(1)] + BREATH * beat.reach * wave + trim)
    }

    /// L'aile arrière passe toujours sous celle de devant : angle le plus haut qui lui est permis.
    fn under(&self, fold: &Fold, base: Mat3) -> f64 {
        let ahead = |f: &&Fold| f.side == fold.side && f.pair + 1 == fold.pair;
        let Some(other) = self.folds.iter().filter(|f| !f.spar.is_empty()).find(ahead) else {
            return f64::INFINITY;
        };
        let wrist = other.spar[other.spar.len() - 1];
        let last = other.inner.len() - 1;
        let tip = wrist + other.inner[last] * other.length[last];
        let mut most = f64::INFINITY;
        for point in [wrist, tip] {
            let local = base.transpose() * (point - other.spar[0]);
            let out = (f64::from(local.x) * fold.side).max(0.05);
            most = most.min(f64::from(local.y).atan2(out));
        }
        most - 0.16
    }
}

/// Repère du dos : de la croupe au garrot, pour coucher les voiles sur un corps qui se courbe.
fn along_back(posed: &Posed, base: Mat3) -> Mat3 {
    let trunk = &posed.plan.trunk;
    if trunk.len() < 2 {
        return base;
    }
    let (first, last) = (trunk[0], trunk[trunk.len() - 1]);
    let way = unit(posed.pose[last].origin - posed.pose[first].origin);
    let up = unit(posed.turned[first].y_axis + posed.turned[last].y_axis);
    let across = unit(up.cross(way));
    Mat3::from_cols(across, way.cross(across), way)
}

fn between(free: Vec3, laid: Vec3, amount: f64) -> Vec3 {
    if amount <= 0.0 {
        unit(free)
    } else {
        slerp(unit(free), unit(laid), amount)
    }
}

/// Rayon écarté du corps par rotation autour du poignet, sans changer de longueur.
fn ray_clear(root: Vec3, mut way: Vec3, long: f32, side: f64, flesh: &Flesh) -> Vec3 {
    for _ in 0..2 {
        for s in [1.0, 0.7, 0.4] {
            let point = root + way * long * s;
            let clear = flesh.clear(point, 0.012, side);
            if clear != point {
                way = unit(clear - root);
            }
        }
    }
    way
}
