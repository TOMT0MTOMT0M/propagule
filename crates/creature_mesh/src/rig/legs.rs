//! Les pattes : hanche, cheville, genou par cinématique inverse à deux os, et rien dans le tronc.

use super::feet::Foot;
use super::math::*;
use super::plan::SHOULDER_SLIDE;
use super::{BodyPlan, Leg, Rig};
use fast_surface_nets::glam::{Mat3, Vec2, Vec3};

/// Une patte réelle ne se tend jamais tout à fait et ne se replie pas à plat. Entre le début de la
/// zone et sa borne, la distance hanche-cheville est amortie : ni butée ni claquement du genou.
pub(super) const TAUT_FROM: f64 = 0.84;
const TAUT: f64 = 0.955;
const FOLD_FROM: f64 = 0.74;
const FOLD: f64 = 0.58;
/// Patte la plus pliée sous un tronc descendu pour la bouche, en part de cuisse + jambe, puis
/// hauteur de cheville gardée par un métapode couché, en part de sa longueur.
pub(super) const REACH_FOLD: f64 = 0.42;
const REACH_LAID: f64 = 0.25;
/// Force qui lève le genou d'une patte écartée sous un tronc descendu ; 1 : autant que sa charnière.
const KNEE_RAISE: f64 = 2.5;
const KNEE_DROP: f64 = 0.8;
/// Instant du pas où le genou est le plus plié.
const PEAK_AT: f64 = 0.42;
/// Cuisse d'une patte dressée, genou devant, dans le plan du tronc : angle depuis la verticale, vers
/// l'avant, au plus haut. Chez un chat au pas, 52 à 54° (à confirmer). Un corps qui la porte déjà
/// haute au repos (l'oiseau) garde une marge au-dessus de ce repos ; le galop en ajoute.
const THIGH_MOST: f64 = 55.0;
const THIGH_OVER_REST: f64 = 20.0;
const THIGH_GALLOP: f64 = 15.0;
/// L'amorti commence d'autant sous la borne.
const THIGH_SOFT: f64 = 20.0;
/// Pli du genou gardé sous une cuisse retenue, puis de combien le canon se couche pour elle, en
/// radians : l'amorti commence, et s'arrête.
const THIGH_FLEX: f64 = 0.45;
const HOCK_LAID: [f64; 2] = [0.45, 0.95];

/// Un os du tronc vu par les pattes : un tube à section ovale, le même que celui de la peau.
#[derive(Clone, Copy, Debug)]
pub(super) struct Tube {
    from: Vec3,
    axis: Vec3,
    side: Vec3,
    square: f64,
    radius: [f64; 2],
}

impl Tube {
    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    pub(super) fn shift(&mut self, by: Vec3) {
        let Self {
            from,
            axis: _,
            side: _,
            square: _,
            radius: _,
        } = self;
        *from += by;
    }
}

/// De combien déplacer un point pour qu'il sorte du tronc, `margin` compris.
fn out_of_trunk(tubes: &[Tube], point: Vec3, margin: f64) -> Vec3 {
    let mut push = Vec3::ZERO;
    for tube in tubes {
        let t = f64::from((point - tube.from).dot(tube.axis)) / tube.square;
        if !(-0.05..=1.05).contains(&t) {
            continue;
        }
        let t = clamp(t, 0.0, 1.0);
        let away = point - (tube.from + tube.axis * t as f32);
        let radius = lerp(tube.radius[0], tube.radius[1], t);
        let x = away.dot(tube.side);
        let rest = away - tube.side * x;
        let oval = Vec2::new(
            (f64::from(x) / (radius * 0.86 + margin)) as f32,
            (length(rest) / (radius * 1.05 + margin)) as f32,
        );
        let depth = f64::from(oval.length());
        if depth < 1.0 {
            let out = away / depth.max(0.05) as f32 - away;
            if out.length() > push.length() {
                push = out;
            }
        }
    }
    push
}

/// Le bas du membre (genou, tibia, cheville) entre-t-il dans le tronc ?
fn limb_enters(tubes: &[Tube], knee: Vec3, ankle: Vec3, radius: f64) -> bool {
    [0.0, 0.35, 0.7, 1.0].into_iter().any(|t| {
        let push = out_of_trunk(tubes, mix(knee, ankle, t), radius * 0.5);
        push.length() > 0.0
    })
}

/// Orientation du pied : son cap, et l'inclinaison du corps quand rien ne porte.
fn foot_frame(foot: &Foot) -> Mat3 {
    about_up(foot.yaw) * about_side(f64::from(foot.tilt.x)) * about_ahead(f64::from(foot.tilt.y))
}

/// L'articulation des doigts, au-dessus de l'appui.
pub(super) fn ball(plan: &BodyPlan, leg: &Leg, foot: &Foot) -> Vec3 {
    foot.spot + foot.normal * plan.bones[leg.paw].radius_head as f32 * 0.85
}

/// Pli des doigts d'un pied levé, articulés en `at` : retenu juste assez pour que leur bout ne passe
/// pas sous le sol visé. Près du sol ils restent à plat ; plus haut ils pendent, et une fois
/// l'articulation à plus de leur longueur ils se replient librement.
fn toes_up(plan: &BodyPlan, leg: &Leg, foot: &Foot, at: Vec3) -> f64 {
    let paw = &plan.bones[leg.paw];
    let high = f64::from((at - foot.goal).dot(foot.normal)) - paw.radius_tail;
    let high = (high / paw.length).max(-0.5);
    // Un angle égal au sinus permis reste au-dessus du sol, sans l'à-coup d'un arc sinus.
    let most = if high < 0.0 {
        high.asin()
    } else {
        high + 2.0 * (high - 1.0).max(0.0)
    };
    let way = about_side(foot.curl) * paw.direction;
    let down = f64::from(-way.y).atan2(f64::from(way.z));
    foot.curl - (down - most).max(0.0)
}

/// Cheville voulue pour un pied dont les doigts s'articulent en `ball`.
pub(super) fn ankle(plan: &BodyPlan, leg: &Leg, foot: &Foot, hip: Vec3, ball: Vec3) -> Vec3 {
    let Some(shank) = leg.metapod.map(|i| &plan.bones[i]) else {
        return ball;
    };
    let whole = plan.bones[leg.upper].length + plan.bones[leg.lower].length;
    let up = shank.head - shank.tail;
    let mut ankle = ball + foot_frame(foot) * about_side(foot.heel) * up;
    let far_off = distance(ankle, hip);
    let wanted = soft_cap(far_off, whole * TAUT_FROM, whole * TAUT);
    if far_off > wanted {
        // Près de l'extension, le métapode se redresse vers la hanche, juste ce qu'il faut : le
        // talon se lève, le genou garde sa réserve. L'appui, lui, ne bouge pas.
        let leaned = unit(ankle - ball);
        let straight = unit(hip - ball);
        let (mut near, mut far) = (0.0, 1.0);
        for _ in 0..13 {
            let half = (near + far) * 0.5;
            ankle = ball + slerp(leaned, straight, half) * up.length();
            if distance(ankle, hip) > wanted {
                near = half;
            } else {
                far = half;
            }
        }
    }
    ankle
}

/// Métapode couché, de l'appui à la cheville : elle s'éloigne de la hanche, du côté où elle est au
/// repos ; sous elle, à l'opposé du genou.
pub(super) fn lying(plan: &BodyPlan, leg: &Leg, up: Vec3, base: Mat3) -> Option<Vec3> {
    let mut out = plan.bones[leg.metapod?].head - plan.bones[leg.upper].head;
    if flat_length(out) < 0.05 * leg.reach {
        out = -leg.pole;
    }
    let mut away = base * out;
    away.y = 0.0;
    let flat = unit(away) * (1.0 - REACH_LAID * REACH_LAID).sqrt() as f32;
    Some((flat + vec3(0.0, REACH_LAID, 0.0)) * up.length())
}

/// De combien abaisser la cheville d'une patte sans appui pour que le coude ne sorte pas
/// par-dessus le dos. Abaissée et non repoussée, sinon la cuisse fouette.
fn unfolded(ankle: Vec3, hip: Vec3, whole: f64) -> f64 {
    let fold = FOLD * whole;
    let from = FOLD_FROM * whole;
    let near = distance(ankle, hip);
    if near >= from {
        return 0.0;
    }
    let wanted = fold + (from - fold) * ((near - from) / (from - fold)).exp();
    let flat = f64::from(Vec2::new(hip.x - ankle.x, hip.z - ankle.z).length_squared());
    let high = (wanted * wanted - flat).max(0.0).sqrt();
    (f64::from(ankle.y) - f64::from(hip.y) + high).max(0.0)
}

/// Angle d'un os dans le plan du tronc : 0 sous lui, positif vers l'avant.
fn forward_angle(way: Vec3) -> f64 {
    f64::from(way.z).atan2(f64::from(-way.y))
}

/// De 0 à 1 : cette patte se tient-elle sous le corps, genou devant ? Une patte étalée, un coude ou
/// une patte articulée ne sont pas des cuisses de flanc.
fn thigh_share(plan: &BodyPlan, leg: &Leg) -> f64 {
    let rest = plan.bones[leg.upper].direction;
    smoothstep(0.35, 0.75, f64::from(leg.pole.z))
        * (1.0 - smoothstep(0.35, 0.60, f64::from(rest.x.abs())))
}

/// Cheville d'une patte arrière dont le jarret suit le genou, comme les lient les tendons d'un ongulé : le pli du jarret vaut
/// toujours la même part de celui du genou, prise debout. Une seule forme par écart de la hanche au pied : le jarret garde sa
/// pointe en arrière, et rien ne change au moment où le pied touche.
fn reciprocal(plan: &BodyPlan, leg: &Leg, hip: Vec3, ball: Vec3, pole: Vec3) -> Vec3 {
    let Some(shank) = leg.metapod.map(|i| &plan.bones[i]) else {
        return ball;
    };
    let (upper, lower) = (&plan.bones[leg.upper], &plan.bones[leg.lower]);
    let (a, b, c) = (upper.length, lower.length, shank.length);
    let knee = angle_between(upper.direction, lower.direction).max(0.1);
    let part = clamp(
        angle_between(lower.direction, shank.direction) / knee,
        0.3,
        1.1,
    );
    let way = ball - hip;
    let square = f64::from(way.length_squared()) - a * a - b * b - c * c;
    let (mut near, mut far) = (0.0_f64, 2.7_f64);
    for _ in 0..16 {
        let bend = 0.5 * (near + far);
        let long =
            a * b * bend.cos() + b * c * (part * bend).cos() + a * c * ((1.0 - part) * bend).cos();
        if 2.0 * long > square {
            near = bend;
        } else {
            far = bend;
        }
    }
    let bend = 0.5 * (near + far);
    // Repère de la cuisse : elle à l'angle nul, l'avant positif.
    let rise = part * bend - bend;
    let out = c * rise.sin() - b * bend.sin();
    let down = a + b * bend.cos() + c * rise.cos();
    let line = unit(way);
    let ahead = unit(pole - line * pole.dot(line));
    let shin = -out.atan2(down) + rise;
    ball - (line * shin.cos() as f32 + ahead * shin.sin() as f32) * c as f32
}

/// Point à `r` de `p` et à `s` de `q`, le plus proche de `near`. Trop loin ou trop près : sur la
/// ligne, à `r` de `p`.
fn meet([p, q]: [Vec3; 2], [r, s]: [f64; 2], near: Vec3) -> Vec3 {
    let span = q - p;
    let d = length(span).max(1e-6);
    let axis = span / d as f32;
    let along = clamp((d * d + r * r - s * s) / (2.0 * d), -r, r);
    let off = near - p;
    let side = unit(off - axis * off.dot(axis));
    p + axis * along as f32 + side * (r * r - along * along).max(0.0).sqrt() as f32
}

/// Membre à deux os : `line`, sens de la hanche à la cheville ; où le genou se place sur elle
/// (`along`) et de combien il s'en écarte (`bow`).
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct TwoBones {
    pub line: Vec3,
    pub span: f64,
    pub along: f64,
    pub bow: f64,
    /// Pli du genou, 0 tendu.
    pub flex: f64,
}

/// `a`, `b` : longueurs des deux os. L'écart des bouts est ramené à ce qu'ils peuvent tenir.
pub(super) fn two_bones(a: f64, b: f64, way: Vec3) -> TwoBones {
    let least = (a - b).abs() + 0.01 * (a + b);
    let d = clamp(length(way), least, (a + b) * 0.985);
    let along = (a * a - b * b + d * d) / (2.0 * d);
    TwoBones {
        line: unit(way),
        span: d,
        along,
        bow: (a * a - along * along).max(0.0).sqrt(),
        flex: fold_of(a, b, d),
    }
}

impl Rig {
    /// Hanche ou épaule d'une patte, bassin ou omoplate posé au passage.
    pub(super) fn hip(&mut self, plan: &BodyPlan, leg: &Leg, foot: &Foot) -> Vec3 {
        let base = self.turned[leg.trunk];
        let hip = self.on_bone(plan, leg.trunk, plan.bones[leg.upper].head)
            + base * self.shoulder_slide(plan, leg, foot);
        let Some(root) = leg.root else {
            return hip;
        };
        // Le bassin suit la colonne ; l'omoplate pivote pour suivre l'épaule qui glisse.
        let hinge = &plan.bones[root];
        let socket = self.on_bone(plan, leg.trunk, hinge.head);
        let swing = arc(base * hinge.direction, unit(hip - socket));
        self.place(plan, root, swing * base, socket);
        self.on_bone(plan, root, hinge.tail)
    }

    /// L'épaule n'est pas soudée au tronc : elle glisse vers l'avant avec la patte et remonte sous
    /// la charge. Le bassin, lui, ne bouge qu'avec la colonne.
    pub(super) fn shoulder_slide(&self, plan: &BodyPlan, leg: &Leg, foot: &Foot) -> Vec3 {
        let wide = vec3(leg.widen * leg.side, 0.0, 0.0);
        if leg.girdle == 0 || leg.metapod.is_none() {
            return wide;
        }
        let swing = if self.flying {
            0.0
        } else {
            self.gait.sway(leg.girdle, leg.side) * self.moving
        };
        wide + vec3(0.0, 0.030 * (foot.load - 0.4), SHOULDER_SLIDE * swing) * plan.hip_height as f32
    }

    pub(super) fn pose_legs(&mut self, plan: &BodyPlan, delta: f64) {
        let mut tubes = std::mem::take(&mut self.tubes);
        tubes.clear();
        tubes.extend(plan.trunk.iter().map(|&i| {
            let bone = &plan.bones[i];
            let axis = self.turned[i] * (bone.tail - bone.head);
            Tube {
                from: self.pose[i].origin,
                axis,
                side: self.turned[i].x_axis,
                square: f64::from(axis.length_squared()),
                radius: [bone.radius_head, bone.radius_tail],
            }
        }));
        for i in 0..plan.legs.len() {
            self.pose_leg(plan, i, &tubes, delta);
        }
        self.tubes = tubes;
    }

    fn pose_leg(&mut self, plan: &BodyPlan, i: usize, tubes: &[Tube], delta: f64) {
        let leg = &plan.legs[i];
        let mut foot = self.feet[i];
        let (lower, paw) = (&plan.bones[leg.lower], &plan.bones[leg.paw]);
        let base = self.turned[leg.trunk];
        let hip = self.hip(plan, leg, &foot);
        let yaw = foot_frame(&foot);
        let mut ball = ball(plan, leg, &foot);
        // Un pied qui dérape suit son propre chemin, posé ou décroché.
        let stepping = !foot.planted && !foot.loose && !self.slide.on;
        // Part des corrections du pied levé : nulle au lever et à la pose, sinon la patte saute.
        let t = foot.progress;
        let free = if foot.planted || self.slide.on && !self.flying {
            0.0
        } else if stepping {
            smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.65, 1.0, t))
        } else {
            1.0
        };
        let (a, b) = (plan.bones[leg.upper].length, lower.length);
        let mut ankle = ankle(plan, leg, &foot, hip, ball);
        if self.crouch > 0.0 && foot.planted && foot.spread.is_none() {
            ankle = self.crouched(plan, leg, [hip, ankle, ball], base);
        }
        // Une patte arrière de bête plie genou et jarret ensemble, en l'air comme à l'appui.
        let linked = self.linked(plan, leg);
        let free_ball = ball;
        if stepping && foot.brief == 0.0 {
            let moved = self.planned(plan, leg, &foot, hip, ankle, ball);
            ball += moved - ankle;
            ankle = moved;
        } else if free > 0.0 {
            let low = (unfolded(ankle, hip, a + b) * free) as f32;
            ball.y -= low;
            ankle.y -= low;
        }
        // Un pied ramené sous le corps passe sous le ventre ou à côté, jamais au travers.
        let aside = if free > 0.0 {
            out_of_trunk(tubes, ball, paw.radius_head * 2.0)
        } else {
            Vec3::ZERO
        };
        foot.aside = mix(foot.aside, aside, ease(16.0, delta));
        ball += foot.aside * free as f32;
        ankle += foot.aside * free as f32;
        // Le pied suit la cuisse retenue presque tout le temps qu'il est en l'air.
        let loose = if stepping {
            smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.80, 1.0, t))
        } else {
            free
        };
        (ankle, ball) = self.tucked(plan, leg, [hip, ankle, ball], base, (loose, foot.normal));
        if linked > 0.0 {
            let down = if stepping {
                mix(ball, free_ball + foot.aside * free as f32, linked)
            } else {
                ball
            };
            let mut shank = reciprocal(plan, leg, hip, down, base * leg.pole) - down;
            // Arrêtée, la patte déchargée garde son talon levé ; il revient et s'en va avec le pas, sinon la patte saute.
            let spare = foot.heel * (1.0 - free) * (1.0 - self.moving) * (1.0 - self.crouch);
            shank = yaw * about_side(spare) * (yaw.transpose() * shank);
            ankle = down + slerp(ankle - ball, shank, linked);
            ball = down;
        }
        let limb = two_bones(a, b, ankle - hip);
        let excess = (distance(hip, ankle) - (a + b) * 0.985).max(0.0);
        foot.excess = if foot.planted { excess } else { 0.0 };
        foot.flex_rate = (limb.flex - foot.flex) / delta;
        foot.flex = limb.flex;
        self.feet[i] = foot;
        let line = limb.line;
        let across = |way: Vec3| unit(way - line * way.dot(line));
        // Tronc descendu entre des pattes écartées : le genou monte à mesure que la patte se couche.
        // Debout, il se tient bas et la cuisse reste droite.
        let up = foot.open * lerp(-KNEE_DROP, KNEE_RAISE, self.knees_up);
        // En glissade, genoux et coudes s'ouvrent : le corps s'étale.
        let slide = self.slide.share();
        let open = base.x_axis * (0.55 * slide * leg.side) as f32;
        let pole = across(base * leg.pole + vec3(0.0, up, 0.0) + open);
        let reached = hip + line * limb.span as f32;
        // Le genou ou le coude tourne autour de la ligne hanche-cheville, vers l'extérieur, juste
        // ce qu'il faut pour que le membre reste hors du tronc. Longueurs et appui inchangés.
        let out = across(base.x_axis * leg.side as f32);
        let mid = hip + line * limb.along as f32;
        let bow = limb.bow as f32;
        let mut wanted = 0.0;
        while wanted < 1.4 {
            let knee = mid + slerp(pole, out, wanted / 1.4) * bow;
            if !limb_enters(tubes, knee, reached, lower.radius_head * 1.8) {
                break;
            }
            wanted += 0.05;
        }
        let before = f64::from(self.swivel[i]);
        let quick = if wanted > before { 18.0 } else { 6.0 };
        let swivel = lerp(before, wanted, ease(quick, delta)) as f32;
        self.swivel[i] = swivel;
        let turn = clamp(f64::from(swivel) / 1.4, 0.0, 1.0);
        let mut pole = across(slerp(pole, out, turn));
        if slide > 0.0 {
            // Hanche tout près du pied, le genou pourrait changer de côté d'une image à l'autre.
            let was = base * foot.knee;
            // En sortie, le retard s'éteint avec la glissade.
            let rate = if self.slide.on { 13.0 } else { 13.0 / slide };
            pole = across(slerp(was, pole, ease(rate, delta)));
        }
        self.feet[i].knee = base.transpose() * pole;
        let knee = mid + pole * bow;
        self.aim(plan, leg.upper, [hip, knee], pole, leg.pole);
        self.aim(plan, leg.lower, [knee, reached], pole, leg.pole);
        let toes = ball + (reached - ankle);
        if let Some(shank) = leg.metapod {
            self.aim(plan, shank, [reached, toes], yaw.z_axis, Vec3::Z);
        }
        let upright = if slide > 0.0 { yaw.y_axis } else { Vec3::Y };
        let level = arc(upright, foot.normal) * yaw;
        let curl = if stepping {
            toes_up(plan, leg, &foot, toes)
        } else {
            foot.curl
        };
        self.place(plan, leg.paw, level * about_side(curl), toes);
    }

    /// La cuisse reste prise dans la peau du flanc : au-delà de sa borne, elle descend, et la cheville
    /// recule avec le genou. Pied posé, l'appui ne bouge pas : c'est le canon qui se couche. Pied levé
    /// (`free`), il suit la cheville. Rend la cheville et l'articulation des doigts.
    fn tucked(
        &self,
        plan: &BodyPlan,
        leg: &Leg,
        limb: [Vec3; 3],
        base: Mat3,
        (free, normal): (f64, Vec3),
    ) -> (Vec3, Vec3) {
        let [hip, ankle, ball] = limb;
        // Bouche au sol, glissade, nage et vol ont leur propre pli.
        if plan.shelled || self.gait.sprawled() {
            return (ankle, ball);
        }
        let share = thigh_share(plan, leg)
            * (1.0 - self.crouch)
            * (1.0 - self.slide.share())
            * (1.0 - self.wet)
            * (1.0 - self.soaring);
        let (a, b) = (plan.bones[leg.upper].length, plan.bones[leg.lower].length);
        let two = two_bones(a, b, ankle - hip);
        let pole = base * leg.pole;
        let pole = unit(pole - two.line * pole.dot(two.line));
        let thigh = two.line * two.along as f32 + pole * two.bow as f32;
        let inward = base.transpose();
        let angle = forward_angle(inward * thigh);
        let rest = forward_angle(plan.bones[leg.upper].direction).to_degrees();
        let most = (rest + THIGH_OVER_REST).max(THIGH_MOST) + THIGH_GALLOP * self.gait.gallop;
        let from = (most - THIGH_SOFT).to_radians();
        if share <= 0.0 || angle <= from {
            return (ankle, ball);
        }
        let wanted = lerp(angle, soft_cap(angle, from, most.to_radians()), share);
        let lower = |way: Vec3, by: f64| base * (about_side(by) * (inward * way));
        let knee = hip + lower(thigh, angle - wanted);
        // La jambe garde sa pente, mais le genou reste plié : la cheville ne passe pas devant.
        let mut shin = unit(ankle - knee) * b as f32;
        let ahead = forward_angle(inward * shin) - (wanted - THIGH_FLEX);
        // Part nulle au seuil : la retenue commence sans à-coup.
        let held = 1.0 - (-(angle - wanted) / 0.1).exp();
        shin = lower(shin, ahead.max(0.0) * held);
        let near = knee + shin;
        // Le pied levé suit, sans redescendre vers le sol, qui peut monter derrière lui.
        let mut moved = (near - ankle) * free as f32;
        moved.y = moved.y.max(0.0).max(climb(normal, moved));
        let ball_now = ball + moved;
        let shank = ankle - ball;
        if leg.metapod.is_none() {
            return (ankle + moved, ball_now);
        }
        let met = meet([knee, ball_now], [b, length(shank)], near);
        let leaned = unit(met - ball_now) * length(shank) as f32;
        let turn = angle_between(shank, leaned);
        let kept = soft_cap(turn, HOCK_LAID[0], HOCK_LAID[1]) / turn.max(1e-6);
        let laid = |part: f64| ball_now + slerp(shank, leaned, part);
        // Jamais au bout de la patte : le pied posé serait tiré.
        let (mut least, mut most) = (0.0, kept.min(1.0));
        let reach = (0.965 * (a + b)).max(distance(hip, ankle));
        if distance(hip, laid(most)) > reach {
            for _ in 0..10 {
                let half = 0.5 * (least + most);
                if distance(hip, laid(half)) > reach {
                    most = half;
                } else {
                    least = half;
                }
            }
            most = least;
        }
        (laid(most), ball_now)
    }

    /// Part de [`reciprocal`] dans la pose de cette patte : toute patte arrière dressée d'une bête, à l'arrêt, à toute allure
    /// et bouche au sol. En glissade, à la nage et en plané, rien.
    fn linked(&self, plan: &BodyPlan, leg: &Leg) -> f64 {
        if plan.shelled || leg.metapod.is_none() || !self.hocks {
            return 0.0;
        }
        thigh_share(plan, leg)
            * (1.0 - self.slide.share())
            * (1.0 - self.wet)
            * (1.0 - self.soaring)
    }

    /// Cheville d'une patte pliée à fond sous un tronc descendu : le métapode se couche, juste ce
    /// qu'il faut. L'appui ne bouge pas.
    fn crouched(&self, plan: &BodyPlan, leg: &Leg, limb: [Vec3; 3], base: Mat3) -> Vec3 {
        let [hip, mut ankle, ball] = limb;
        let whole = plan.bones[leg.upper].length + plan.bones[leg.lower].length;
        let least = whole * REACH_FOLD * self.crouch;
        let up = ankle - ball;
        let Some(low) = lying(plan, leg, up, base) else {
            return ankle;
        };
        if distance(ankle, hip) >= least {
            return ankle;
        }
        let (mut near, mut far) = (0.0, 1.0);
        for _ in 0..13 {
            let half = (near + far) * 0.5;
            ankle = ball + slerp(up, low, half);
            if distance(ankle, hip) < least {
                near = half;
            } else {
                far = half;
            }
        }
        ankle
    }

    /// Cheville d'une patte levée. La direction vient du chemin du pied, la longueur du pli du
    /// genou, prévu du lever à la pose : il se ferme, s'ouvre et arrive prêt à porter. Près de
    /// l'extension, une erreur d'un centimètre sur la longueur ferait claquer le genou.
    fn planned(
        &self,
        plan: &BodyPlan,
        leg: &Leg,
        foot: &Foot,
        hip: Vec3,
        ankle: Vec3,
        ball: Vec3,
    ) -> Vec3 {
        let (a, b) = (plan.bones[leg.upper].length, plan.bones[leg.lower].length);
        let (froude, sprawled) = (self.gait.froude, self.gait.sprawled());
        let t = foot.progress;
        let left = ((1.0 - t) * foot.duration) as f32;
        let hip_then = hip + Vec3::new(self.velocity.x, 0.0, self.velocity.z) * left;
        let mut arrival =
            foot.goal + foot.goal_normal * plan.bones[leg.paw].radius_head as f32 * 0.85;
        if let Some(shank) = leg.metapod {
            let shank = &plan.bones[shank];
            arrival += foot_frame(foot) * (shank.head - shank.tail);
        }
        let landing = fold_of(a, b, distance(arrival, hip_then).min((a + b) * TAUT));
        let bent = foot.flex_from.max(landing);
        let peak = if sprawled {
            // Étalée, elle passe par-dessus : l'arc du pied plie déjà le genou.
            bent + 0.15
        } else {
            let mut fold = lerp(0.50, 0.62, smoothstep(0.1, 1.2, froude));
            fold = lerp(fold, 0.85, self.gait.gallop);
            if leg.metapod.is_none() {
                fold *= 0.75;
            }
            soft_cap(bent + fold, 1.25, 1.65)
        };
        let ramp = |u: f64| u * u * u * (10.0 - 15.0 * u + 6.0 * u * u);
        let mut bend;
        if t < PEAK_AT {
            let u = t / PEAK_AT;
            let u3 = u * u * u;
            bend = lerp(foot.flex_from, peak, ramp(u));
            // Vitesse acquise au lever, éteinte au pli le plus fort.
            let push = u - 6.0 * u3 + 8.0 * u3 * u - 3.0 * u3 * u * u;
            bend += foot.flex_push * PEAK_AT * foot.duration * push;
        } else {
            bend = lerp(peak, landing, ramp((t - PEAK_AT) / (1.0 - PEAK_AT)));
        }
        // Fondus nuls au lever : le premier instant du pas prolonge exactement l'appui.
        let start = smoothstep(0.0, 0.35, t);
        if sprawled {
            let least = (a - b).abs() + 0.01 * (a + b);
            let asked = fold_of(a, b, clamp(distance(ankle, hip), least, a + b));
            // Plus plié, le genou crèverait la peau par-dessus le dos.
            bend = above(bend, soft_cap(asked, 1.6, 1.95), 0.01 + 0.5 * start);
        }
        let long = (a * a + b * b + 2.0 * a * b * bend.cos())
            .max(0.0001)
            .sqrt();
        let mut at = hip + unit(ankle - hip) * long as f32;
        // Le pied dégage le sol et ses pierres : il remonte s'il le faut, sans cassure.
        let [ball_y, at_y, ankle_y, spot_y] = [ball.y, at.y, ankle.y, foot.spot.y].map(f64::from);
        let mut under = foot.clear + ball_y - spot_y - (ball_y + at_y - ankle_y);
        if self.gait.is_fitted() {
            // Repoussé en amont, il trouve le sol plus haut.
            under += f64::from(climb(foot.normal, at - ankle));
        }
        let soft = (0.002 + 0.08 * start) * plan.hip_height;
        at.y = (at_y + above(0.0, under, soft)) as f32;
        let mut held = 1.0 - smoothstep(0.60, 1.0, t);
        if sprawled {
            // Au pas lent, l'arc du pied suffit.
            held *= smoothstep(0.15, 0.7, froude);
        }
        at = mix(ankle, at, held);
        // Jamais tendue à bout quand elle cherche le sol.
        let span = at - hip;
        let whole = length(span);
        let capped = soft_cap(whole, 0.89 * (a + b), 0.968 * (a + b));
        hip + unit(span) * lerp(whole, capped, smoothstep(0.42, 0.62, t)) as f32
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_knee_keeps_both_bone_lengths() {
        for way in [
            Vec3::new(0.1, -0.7, 0.2),
            Vec3::new(0.0, -0.3, 0.0),
            Vec3::new(3.0, -4.0, 0.0),
        ] {
            let limb = two_bones(0.5, 0.4, way);
            let pole = unit(Vec3::Z - limb.line * limb.line.z);
            let knee = limb.line * limb.along as f32 + pole * limb.bow as f32;
            let ankle = limb.line * limb.span as f32;
            assert!((length(knee) - 0.5).abs() < 1e-5);
            assert!((distance(knee, ankle) - 0.4).abs() < 1e-5);
            assert!(limb.span <= 0.9 * 0.985 + 1e-9);
        }
        assert!(two_bones(0.5, 0.4, Vec3::Y * 0.5).flex > two_bones(0.5, 0.4, Vec3::Y * 0.8).flex);
    }

    #[test]
    fn a_point_inside_the_trunk_is_pushed_out_of_it() {
        let tube = Tube {
            from: Vec3::ZERO,
            axis: Vec3::Z,
            side: Vec3::X,
            square: 1.0,
            radius: [0.2, 0.2],
        };
        let point = Vec3::new(0.05, -0.05, 0.5);
        let push = out_of_trunk(&[tube], point, 0.0);
        assert!(push.length() > 0.0);
        assert!(out_of_trunk(&[tube], point + push * 1.001, 0.0).length() < 1e-4);
        assert_eq!(out_of_trunk(&[tube], Vec3::Y, 0.0), Vec3::ZERO);
    }
}
