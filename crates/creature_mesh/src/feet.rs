//! Les pieds : ce que le gène `Foot`, le poids et le gène `Claws` font du dernier os d'une patte.
//!
//! Quatre pieds de mammifères. La **plante** pose le talon et cinq doigts. Sur les **doigts**, quatre
//! coussinets et une paume, le métapode redressé. Sur la **pointe**, un boulet, un paturon incliné et
//! un sabot, unique ou fendu. Au-delà de quelques centaines de kilos, une **colonne** : un fût évasé
//! posé à plat, des ongles au bord avant.
//!
//! La pose veut un dernier os presque à plat, dont l'articulation est à un rayon du sol. Aucun pied ne
//! change cette règle : la chair se loge autour de l'os. Le paturon suit donc le canon, et le sabot,
//! seul, le dernier os : la patte pivote dans le sabot, qui reste à plat. Griffes, ongles et sabots
//! sont de la corne, cousue à part : voir [`crate::horn`].

use crate::field::{Blend, Cut, Muscle, Section, Shape};
use crate::horn::{Claw, Horn, Ring};
use creature_core::tissue::{Claws, Foot};
use fast_surface_nets::glam::Vec3;

/// Poids (de 0 à 1, voir [`crate::anatomy::Build`]) à partir duquel un pied sans sabot devient une
/// colonne : environ 400 kg.
const COLUMN_FROM: f32 = 0.8;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    Sole,
    Toes,
    Hoof,
    Column,
}

impl Kind {
    pub fn of(foot: Foot, heavy: f32) -> Self {
        match foot {
            Foot::Unguligrade => Self::Hoof,
            _ if heavy > COLUMN_FROM => Self::Column,
            Foot::Digitigrade => Self::Toes,
            Foot::Plantigrade => Self::Sole,
        }
    }
}

/// Un pied posé : le repère du sol, les tailles, les gènes.
#[derive(Clone, Copy, Debug)]
pub struct Paw {
    pub kind: Kind,
    pub claws: Option<Claws>,
    /// L'os du pied, et celui qui y mène.
    pub bone: usize,
    pub above: usize,
    /// Articulation des doigts, et bout de l'os.
    pub joint: Vec3,
    pub tip: Vec3,
    /// Rayons de l'os aux deux bouts.
    pub radii: (f32, f32),
    /// Direction et longueur de l'os du dessus.
    pub down: Vec3,
    pub drop: f32,
    /// 1 à gauche, -1 pour la copie reflétée.
    pub outward: f32,
    /// 0 : une patte avant. 1 : une patte arrière.
    pub aft: f32,
}

/// Un pied bâti : la forme de son os, ce qui s'y ajoute, sa corne.
pub struct Built {
    pub own: Shape,
    pub details: Vec<Shape>,
    pub horns: Vec<Horn>,
}

fn section(width: f32, height: f32) -> Section {
    Section {
        width,
        height,
        ..Section::ROUND
    }
}

/// Un doigt qui monte à la jointure puis plonge vers son coussinet.
fn arch(toe: &mut Shape, rise: f32, dive: f32) {
    let long = toe.length;
    toe.bend = [rise, -dive].map(|k| {
        let bend = Vec3::Y * (k * long);
        bend - toe.axis * bend.dot(toe.axis)
    });
}

/// Une griffe au bout d'un doigt de rayon `toe` : un arc de `curve` degrés, qui ne perce pas le sol
/// (`sole`). `foot` : l'os qui la porte et son rayon.
pub fn claw(claws: Claws, foot: (usize, f32), sole: f32, root: Vec3, way: Vec3, toe: f32) -> Horn {
    // Une griffe n'est jamais plus épaisse que son doigt, ni plus longue que le pied.
    let long = (f32::from(claws.length_mm) * 1e-3).min(3.2 * foot.1);
    let thick = (f32::from(claws.width_mm) * 5e-4).min(0.62 * toe);
    let arc = f32::from(claws.curve).to_radians().min(2.4);
    // Elle monte autant qu'il faut pour que sa pointe reste au-dessus du sol.
    let room = (root.y - sole).max(0.0);
    let steepest = (0.9 * room / long.max(1e-5)).min(1.0).asin();
    let claw = Claw {
        long,
        thick,
        arc,
        slope: (0.2 + 0.4 * arc).min(steepest),
        sunk: 0.9 * toe,
    };
    Horn::claw(foot.0, root, way, Vec3::Y, claw)
}

impl Paw {
    /// Hauteur de la semelle.
    fn sole(&self) -> f32 {
        (self.joint.y - self.radii.0).min(self.tip.y - self.radii.1)
    }

    /// Vers l'avant du pied, à plat ; puis vers dehors.
    fn frame(&self) -> (Vec3, Vec3) {
        let way = self.tip - self.joint;
        let ahead = Vec3::new(way.x, 0.0, way.z).normalize_or(Vec3::Z);
        (ahead, Vec3::Y.cross(ahead) * self.outward)
    }

    /// Un point du pied : avancée, écart vers dehors, hauteur au-dessus de la semelle.
    fn at(&self, ahead: f32, out: f32, high: f32) -> Vec3 {
        let (forward, lateral) = self.frame();
        let flat = Vec3::new(self.joint.x, self.sole(), self.joint.z);
        flat + forward * ahead + lateral * out + Vec3::Y * high
    }

    /// De combien serrer un pied large de `half` de chaque côté : deux pieds voisins ne se touchent
    /// pas par-dessus le plan médian, sinon leur peau n'en ferait qu'une.
    fn squeeze(&self, half: f32) -> f32 {
        let room = 0.7 * self.joint.x.abs().min(self.tip.x.abs());
        (room / half).clamp(0.6, 1.0)
    }

    /// Une forme du pied, coupée net au sol : un pied n'a pas de dessous rond.
    fn part(&self, a: Vec3, b: Vec3, radii: (f32, f32), up: Vec3, k: f32, soft: f32) -> Shape {
        let mut shape = Shape::cone(self.bone, a, b, radii, up, k);
        shape.cut = Some(Cut {
            at: Vec3::Y * self.sole(),
            out: Vec3::NEG_Y,
            soft,
        });
        shape
    }

    /// L'os du dessus s'arrête au boulet, un peu en arrière de l'aplomb : le paturon fait le reste.
    pub fn fetlock(&self) -> Option<Vec3> {
        let a = self.radii.0;
        let room = self.drop > 7.0 * a && self.slip() == 0.0;
        (self.kind == Kind::Hoof && room)
            .then(|| self.joint - self.down * (3.4 * a) - self.frame().0 * (0.8 * a))
    }

    pub fn build(&self) -> Built {
        let slip = self.slip();
        if slip == 0.0 {
            return self.posed();
        }
        // Un os bien plus long que son pied : la chair le suit à plat, et le pied est à son bout.
        let r = self.radii.0;
        let (start, end) = (self.at(0.0, 0.0, r), self.at(slip, 0.0, r));
        let own = self.part(start, end, (r, 0.95 * r), Vec3::Y, 0.4 * r, 0.1 * r);
        let far = Self {
            joint: end,
            drop: 0.0,
            ..*self
        };
        let mut built = far.posed();
        built.details.insert(0, built.own);
        Built { own, ..built }
    }

    /// Ce dont l'os dépasse le pied le plus long que ce type sache bâtir.
    fn slip(&self) -> f32 {
        let most = match self.kind {
            Kind::Hoof => 3.6,
            Kind::Toes => 3.3,
            Kind::Column => 2.8,
            Kind::Sole => f32::MAX,
        };
        let long = (self.tip - self.joint).length() + self.radii.1;
        (long - most * self.radii.0).max(0.0)
    }

    fn posed(&self) -> Built {
        match self.kind {
            Kind::Hoof => self.hoof(),
            Kind::Column => self.column(),
            Kind::Toes => self.toes(),
            Kind::Sole => self.plant(),
        }
    }

    /// Sabot : un tronc de cône oblique, plus large en bas, coupé par le sol.
    fn hoof(&self) -> Built {
        let a = self.radii.0;
        let count = self.claws.map_or(2, |c| c.count);
        let (forward, lateral) = self.frame();
        let mut details = Vec::new();
        // La couronne, où le paturon entre dans la corne.
        let crown = self.at(0.6 * a, 0.0, 1.7 * a);
        if let Some(fetlock) = self.fetlock() {
            let mut pastern = Shape::cone(
                self.above,
                fetlock,
                crown,
                (0.9 * a, 0.84 * a),
                Vec3::Z,
                0.4 * a,
            );
            pastern.sections = [section(0.95, 1.05), section(1.1, 1.0)];
            pastern.blend = Blend {
                base: 0.4 * a,
                tip: 0.12 * a,
                from: 0.0,
                to: pastern.length,
            };
            details.push(pastern);
            // Le boulet déborde derrière : c'est ce qui casse la ligne de la patte.
            let back = fetlock - forward * (0.3 * a);
            let low = back - Vec3::Y * (0.5 * a) - forward * (0.1 * a);
            details.push(Shape::cone(
                self.above,
                back,
                low,
                (0.9 * a, 0.7 * a),
                Vec3::Z,
                0.6 * a,
            ));
            // Les ergots n'ont de place que derrière un sabot fendu.
            if count >= 3 {
                for side in [-1.0f32, 1.0] {
                    let root = low + lateral * (side * 0.48 * a) - forward * (0.4 * a);
                    let tip = root - Vec3::Y * (0.55 * a) - forward * (0.2 * a);
                    let radii = (0.4 * a, 0.26 * a);
                    details.push(Shape::cone(self.above, root, tip, radii, Vec3::Z, 0.1 * a));
                }
            }
        }
        // La chair que la corne enferme.
        let (top, low) = (
            self.at(0.5 * a, 0.0, 1.5 * a),
            self.at(0.9 * a, 0.0, 0.7 * a),
        );
        let core = self.part(top, low, (0.78 * a, 0.6 * a), Vec3::Y, 0.3 * a, 0.1 * a);
        // Une paroi, de la couronne enfouie à la sole : la pince avance, les talons restent droits.
        let wall = |out: f32, wide: f32, toe: f32, point: f32| {
            let side = out.signum() * if out == 0.0 { 0.0 } else { 1.0 };
            // La couronne descend vers les talons ; la sole est à plat.
            let ring = |high: f32, heel: f32, front: f32, slim: f32, drift: f32| Ring {
                at: self.at((front - heel) * 0.5 * a, out * drift * a, high * a),
                wide: lateral * (wide * slim * a),
                high: (forward - lateral * (0.1 * side) + Vec3::Y * (0.24 * high.min(1.5)))
                    * ((front + heel) * 0.5 * a),
                point,
            };
            let rings = vec![
                ring(1.62, 0.1, 1.15, 0.6, 0.7),
                ring(1.5, 0.3, mix(1.42, toe, 0.05), 0.9, 0.86),
                ring(1.3, 0.36, mix(1.42, toe, 0.18), 0.97, 0.9),
                ring(0.7, 0.4, mix(1.42, toe, 0.58), 1.0, 0.96),
                ring(0.06, 0.4, toe, 1.04, 1.0),
                ring(0.0, 0.36, toe - 0.06, 1.0, 1.0),
                ring(0.0, 0.2, toe - 0.35, 0.7, 1.0),
            ];
            Horn {
                bone: self.bone,
                rings,
            }
        };
        let horns = if count == 1 {
            vec![wall(0.0, 1.12, 2.15, 0.0)]
        } else {
            // Deux onglons, l'un contre l'autre, la pointe un peu rentrée.
            vec![wall(-0.52, 0.5, 2.4, 0.5), wall(0.52, 0.5, 2.4, 0.5)]
        };
        Built {
            own: core,
            details,
            horns,
        }
    }

    /// Colonne : le fût s'évase jusqu'au sol, un coussin derrière, des ongles plats devant.
    fn column(&self) -> Built {
        let r = self.radii.0;
        let (forward, lateral) = self.frame();
        let (top, low) = (self.at(0.0, 0.0, 1.5 * r), self.at(0.3 * r, 0.0, 0.2 * r));
        let mut stump = self.part(top, low, (0.98 * r, 1.16 * r), Vec3::Z, 0.7 * r, 0.18 * r);
        stump.sections = [section(1.0, 1.0), section(1.0, 1.05)];
        let mut details = Vec::new();
        let (top, low) = (
            self.at(-0.4 * r, 0.0, 0.8 * r),
            self.at(-0.4 * r, 0.0, 0.2 * r),
        );
        details.push(self.part(top, low, (0.6 * r, 0.78 * r), Vec3::Z, 0.25 * r, 0.12 * r));
        let mut horns = Vec::new();
        let count = self.claws.map_or(3, |c| c.count).clamp(3, 5);
        let last = f32::from(count - 1);
        let centre = self.at(0.3 * r, 0.0, 0.0);
        for k in 0..count {
            // Du doigt du milieu, le plus gros, vers les côtés.
            let turn = (f32::from(k) - last * 0.5) * 2.0 / last;
            let angle = turn * 1.15;
            let way = forward * angle.cos() + lateral * angle.sin();
            let across = way.cross(Vec3::Y);
            let wide = 1.35 / f32::from(count) * (1.0 - 0.16 * turn.abs()) * r;
            // Le doigt gonfle la peau, l'ongle est posé dessus.
            let knuckle = centre + way * (0.8 * r) + Vec3::Y * (0.62 * r);
            let pad = centre + way * (0.98 * r) + Vec3::Y * (0.2 * r);
            let radii = (0.75 * wide, 0.95 * wide);
            details.push(self.part(knuckle, pad, radii, way, 0.16 * r, 0.1 * r));
            // Un ongle : une plaque bombée, large comme le doigt, qui descend jusqu'au sol.
            let ring = |high: f32, proud: f32, size: f32| {
                // La peau du doigt recule en montant.
                let back = (high - 0.2) / 0.42;
                let skin = mix(0.98, 0.8, back) * r + mix(0.95, 0.75, back) * wide;
                Ring {
                    at: centre + way * (skin + (proud - 0.45) * wide) + Vec3::Y * (high * r),
                    wide: across * (0.88 * size * wide),
                    high: way * (0.58 * wide),
                    point: 0.0,
                }
            };
            horns.push(Horn {
                bone: self.bone,
                rings: vec![
                    ring(0.62, -0.3, 0.6),
                    ring(0.56, -0.06, 0.82),
                    ring(0.42, 0.02, 0.96),
                    ring(0.2, 0.06, 1.0),
                    ring(0.03, 0.12, 1.0),
                    ring(0.01, 0.08, 0.95),
                ],
            });
        }
        Built {
            own: stump,
            details,
            horns,
        }
    }

    fn claw(&self, claws: Claws, root: Vec3, way: Vec3, toe: f32) -> Horn {
        claw(
            claws,
            (self.bone, self.radii.0),
            self.sole(),
            root,
            way,
            toe,
        )
    }

    /// Sur les doigts : des doigts arqués serrés l'un contre l'autre, une paume, un ergot devant.
    fn toes(&self) -> Built {
        // L'avant porte plus que l'arrière : il est plus large.
        let r = self.radii.0 * (1.12 - 0.14 * self.aft);
        let long = ((self.tip - self.joint).length() + self.radii.1).min(3.3 * r);
        let (forward, lateral) = self.frame();
        let (ankle, ball) = (
            self.at(-0.1 * r, 0.0, 1.15 * r),
            self.at(0.42 * long, 0.0, 0.7 * r),
        );
        let mut palm = self.part(ankle, ball, (0.95 * r, 0.7 * r), Vec3::Y, 0.5 * r, 0.15 * r);
        let tight = self.squeeze(1.75 * r);
        palm.sections = [section(1.0, 1.0), section(1.75 * tight, 0.95)];
        let mut details = Vec::new();
        let mut horns = Vec::new();
        // Coussinet de la paume, sous l'articulation.
        let (back, front) = (self.at(0.0, 0.0, 0.36 * r), self.at(0.5 * r, 0.0, 0.36 * r));
        let mut pad = self.part(
            back,
            front,
            (0.5 * r, 0.42 * r),
            Vec3::Y,
            0.15 * r,
            0.12 * r,
        );
        pad.sections = [section(1.3, 0.85), section(1.6 * tight, 0.85)];
        details.push(pad);
        let count = self.claws.map_or(4, |c| c.count).clamp(2, 5);
        let last = f32::from(count - 1);
        let thick = (2.1 / f32::from(count)).clamp(0.42, 0.66) * r * tight;
        for k in 0..count {
            let place = f32::from(k) - last * 0.5;
            let side = place / (last * 0.5);
            let turn = 0.16 * side;
            let way = forward * turn.cos() + lateral * turn.sin();
            // Les doigts du milieu avancent le plus.
            let reach = long * (1.0 - 0.24 * side * side);
            let out = place * thick * 1.56;
            let root = self.at(0.35 * r, out * 0.85, 0.95 * r);
            let tip = self.at(0.0, out, 0.72 * thick) + way * reach;
            let radii = (0.9 * thick, 0.9 * thick);
            let mut toe = self.part(root, tip, radii, Vec3::Y, 0.2 * r, 0.12 * thick);
            arch(&mut toe, 0.55, 0.9);
            toe.muscles[0] = Muscle {
                at: 0.5,
                reach: 0.25,
                around: 0.0,
                front: 0.12,
                back: -0.1,
            };
            details.push(toe);
            if let Some(claws) = self.claws {
                let root = tip + way * (0.75 * thick) + Vec3::Y * (0.3 * thick);
                horns.push(self.claw(claws, root, way, thick));
            }
        }
        // L'ergot, à l'intérieur du poignet, ne touche pas le sol.
        if self.aft < 0.5 && self.drop > 5.0 * r {
            let root = self.joint - self.down * (2.0 * r) - lateral * (0.55 * r);
            let tip = root - Vec3::Y * (0.7 * r) - lateral * (0.3 * r) + forward * (0.2 * r);
            let radii = (0.34 * r, 0.24 * r);
            details.push(Shape::cone(self.above, root, tip, radii, Vec3::Z, 0.2 * r));
        }
        Built {
            own: palm,
            details,
            horns,
        }
    }

    /// La plante : talon rond, voûte, avant-pied large, cinq doigts presque de front.
    fn plant(&self) -> Built {
        let r = self.radii.0;
        let long = (self.tip - self.joint).length() + self.radii.1;
        let (forward, lateral) = self.frame();
        // Court, l'os n'est que les doigts : le talon recule pour que la plante existe.
        let heel_at = -mix(0.4, 1.1, 2.6 - long / r) * r;
        let ball_at = 0.62 * long;
        let wide = (0.31 * (long - heel_at)).max(0.95 * r);
        let wide = wide * self.squeeze(1.15 * wide);
        let (instep, ball) = (
            self.at(0.0, 0.0, 1.05 * r),
            self.at(ball_at, 0.0, 0.42 * wide),
        );
        let mut foot = self.part(
            instep,
            ball,
            (0.98 * r, 0.52 * wide),
            Vec3::Y,
            0.6 * r,
            0.12 * r,
        );
        foot.sections = [section(0.95, 1.0), section(1.8, 0.95)];
        let mut details = Vec::new();
        let (top, low) = (
            self.at(heel_at * 0.7, 0.0, 1.0 * r),
            self.at(heel_at, 0.0, 0.45 * r),
        );
        details.push(self.part(top, low, (0.66 * r, 0.72 * r), Vec3::Z, 0.5 * r, 0.14 * r));
        let mut horns = Vec::new();
        // La semelle, du talon à l'avant-pied.
        let (back, front) = (
            self.at(heel_at, 0.0, 0.3 * r),
            self.at(ball_at, 0.0, 0.3 * wide),
        );
        let mut sole = self.part(
            back,
            front,
            (0.6 * r, 0.42 * wide),
            Vec3::Y,
            0.4 * r,
            0.12 * r,
        );
        sole.sections = [section(1.1, 0.8), section(2.1, 0.85)];
        details.push(sole);
        let count = self.claws.map_or(5, |c| c.count).clamp(3, 5);
        let last = f32::from(count - 1);
        let step = 2.0 * wide / f32::from(count);
        let thick = 0.54 * step;
        for k in 0..count {
            let place = f32::from(k) - last * 0.5;
            let side = place / (last * 0.5);
            let turn = 0.2 * side;
            let way = forward * turn.cos() + lateral * turn.sin();
            let out = place * step;
            // Un arc à peine marqué ; le doigt de dedans, le pouce, est le plus court.
            let arc = 1.0 - 0.1 * side * side - 0.1 * (-side).max(0.0);
            let root = self.at(ball_at - 0.4 * thick, out * 0.9, 0.95 * thick);
            let tip = self.at(long * arc, out * 1.06, 0.75 * thick);
            let radii = (0.95 * thick, 0.88 * thick);
            let mut toe = self.part(root, tip, radii, Vec3::Y, 0.25 * thick, 0.12 * thick);
            arch(&mut toe, 0.4, 0.6);
            details.push(toe);
            if let Some(claws) = self.claws {
                let root = tip + way * (0.7 * thick) + Vec3::Y * (0.3 * thick);
                horns.push(self.claw(claws, root, way, thick));
            }
        }
        Built {
            own: foot,
            details,
            horns,
        }
    }
}

fn mix(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t.clamp(0.0, 1.0)
}
