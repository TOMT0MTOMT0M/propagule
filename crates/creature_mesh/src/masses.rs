//! La chair des membres d'appui et la section du tronc : ce qui fait lire un corps comme un
//! mammifère plutôt que comme des tubes emboîtés.
//!
//! Un membre est charnu en haut et sec en bas. L'avant et l'arrière ont chacun leurs masses, à
//! cheval sur le tronc : omoplate, triceps et pectoral devant ; croupe, cuisse en nappe, pli du
//! flanc et ischio-jambiers derrière, puis le tendon d'Achille. Rien ne dit dans la recette si une
//! patte est avant ou arrière : le sens de la cuisse le dit. Un coude pointe vers l'arrière, un
//! genou vers l'avant, et l'omoplate comme le bassin penchent du même côté que lui.
//!
//! Tout est continu : une patte qui s'écarte à l'horizontale perd ses masses peu à peu.

use crate::anatomy::Build;
use crate::field::{smoothstep, Blend, Muscle, Section, Shape};
use crate::skeleton::Bone;
use fast_surface_nets::glam::Vec3;

fn mix(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t.clamp(0.0, 1.0)
}

fn section(width: f32, height: f32) -> Section {
    Section {
        width,
        height,
        ..Section::ROUND
    }
}

fn muscle(at: f32, reach: f32, around: f32, front: f32, back: f32) -> Muscle {
    Muscle {
        at,
        reach,
        around,
        front,
        back,
    }
}

/// Courbe une masse vers l'os `[a, b]`, de rayon `near`, quand son milieu s'en décolle : une patte
/// très ouverte ne laisse pas de jour entre le muscle et l'os.
fn hug(shape: &mut Shape, [a, b]: [Vec3; 2], near: f32) {
    let (middle, radius) = shape.spine(0.5);
    let t = (middle - a).dot(b - a) / (b - a).length_squared().max(1e-8);
    let gap = a.lerp(b, t.clamp(0.0, 1.0)) - middle;
    let loose = gap.length() - near - 0.5 * radius;
    if loose > 0.0 && radius > 0.0 {
        let pull = gap.normalize_or_zero() * (4.0 * loose);
        shape.bend = [pull, -pull];
    }
}

/// Places du bassin et du coffre le long de l'axe principal, de 0 (racine) à 1 (tête).
#[derive(Clone, Copy, Debug)]
pub struct Zones {
    hips: f32,
    chest: f32,
}

impl Default for Zones {
    fn default() -> Self {
        Self {
            hips: 0.15,
            chest: 0.6,
        }
    }
}

impl Zones {
    /// Entre la première et la dernière attache d'une patte d'appui.
    pub fn between(attaches: impl Iterator<Item = f32>) -> Self {
        let own = Self::default();
        let (lo, hi) = attaches.fold((f32::MAX, f32::MIN), |(lo, hi), at| {
            (lo.min(at), hi.max(at))
        });
        if lo > hi {
            return own;
        }
        // Une seule paire, ou des paires serrées : le coffre garde sa distance au bassin.
        Self {
            hips: lo.min(0.6),
            chest: hi.max(lo.min(0.6) + 0.3),
        }
    }

    /// Section du tronc ou du cou : coffre haut et étroit, flanc, bassin, puis encolure.
    pub fn section(&self, build: &Build, radius: f32, at: f32) -> Section {
        let Build {
            lean,
            crawling,
            girth,
            heavy,
        } = *build;
        // 1 sur le tronc, 0 sur le cou.
        let trunk = smoothstep((radius / girth - 0.45) / 0.35);
        let t = (at - self.hips) / (self.chest - self.hips);
        let ribs = smoothstep((t - 0.3) / 0.45);
        let rump = 1.0 - smoothstep(t / 0.4);
        // Largeur sur hauteur, selon la carrure : moyenne, haute sur pattes, très lourde.
        let ratio = |chest: f32, flank: f32, hips: f32| {
            flank + (chest - flank) * ribs + (hips - flank) * rump
        };
        let shape = mix(ratio(0.78, 0.86, 0.82), ratio(0.62, 0.72, 0.76), lean);
        let shape = mix(shape, ratio(0.84, 0.94, 0.88), heavy) * (1.0 + 0.45 * crawling);
        let shape = mix(0.72, shape, trunk).sqrt();
        // Taille creusée du coureur, juste devant la cuisse.
        let waist = (1.0 - ((t - 0.32) / 0.3).powi(2)).max(0.0);
        // Les épines des vertèbres font le garrot.
        let withers = (1.0 - ((t - 0.95) / 0.4).powi(2)).max(0.0);
        Section {
            width: shape,
            height: 1.0 / shape,
            ridge: mix(0.03, 0.03 + 0.05 * withers, trunk),
            belly: (mix(0.05, 0.02, lean) - 0.08 * lean * waist) * trunk,
        }
    }
}

/// Le tronc à une avancée donnée : centre, demi-hauteur, demi-largeur.
struct Slice {
    centre: Vec3,
    high: f32,
    wide: f32,
}

type Barrel<'a> = [(&'a Bone, [Section; 2])];

/// L'os de la colonne le plus proche en avancée, bornes comprises.
fn slice(barrel: &Barrel, z: f32) -> Slice {
    let cut = |(bone, ends): &(&Bone, [Section; 2])| {
        let deep = bone.tail.z - bone.head.z;
        let t = if deep.abs() < 1e-4 {
            0.5
        } else {
            ((z - bone.head.z) / deep).clamp(0.0, 1.0)
        };
        let s = smoothstep(t);
        let radius = mix(bone.radius_head, bone.radius_tail, t);
        let centre = bone.head.lerp(bone.tail, t);
        Slice {
            centre,
            high: radius * mix(ends[0].height, ends[1].height, s),
            wide: radius * mix(ends[0].width, ends[1].width, s),
        }
    };
    let far = |s: &Slice| (s.centre.z - z).abs();
    barrel
        .iter()
        .map(cut)
        .min_by(|a, b| far(a).total_cmp(&far(b)))
        .unwrap_or(Slice {
            centre: Vec3::new(0.0, 0.0, z),
            high: 0.0,
            wide: 0.0,
        })
}

/// Un membre d'appui et les repères de sa chair.
#[derive(Clone, Debug)]
pub struct Limb {
    /// Bassin ou omoplate, cuisse ou bras, jambe ou avant-bras, puis canon et pied.
    pub chain: Vec<usize>,
    /// 0 : un avant, le coude en arrière. 1 : un arrière, le genou en avant.
    pub(crate) aft: f32,
    /// 0 : cuisse à l'horizontale, rien à fondre. 1 : patte sous le corps.
    upright: f32,
    /// Rayons de la recette à la racine, au genou, au jarret et au canon.
    root: f32,
    knee_radius: f32,
    hock_radius: f32,
    /// Rayon du canon à sa tête, 0 sans canon.
    shank: f32,
    joint: Vec3,
    knee: Vec3,
    hock: Vec3,
    toes: Vec3,
    /// Vers dehors.
    side: Vec3,
    /// Haut de l'omoplate, ou crête du bassin.
    crest: Vec3,
    /// Pointe de la fesse.
    seat: Vec3,
    /// Le poitrail, du sternum entre les coudes au devant des épaules.
    breast: [Vec3; 2],
    /// De combien l'omoplate se courbe pour suivre la cage, et la demi-hauteur de cette cage.
    bow: f32,
    /// Rentrée de la racine du membre dans le tronc, vers le plan médian (négative).
    tuck: f32,
    depth: f32,
    /// Os de la colonne qui porte la patte.
    trunk: usize,
}

impl Limb {
    pub fn of(bones: &[Bone], chain: &[usize], barrel: &Barrel) -> Self {
        let (upper, lower) = (&bones[chain[1]], &bones[chain[2]]);
        let shank = (chain.len() > 4).then(|| &bones[chain[3]]);
        let way = (upper.tail - upper.head).normalize_or(Vec3::NEG_Y);
        let joint = upper.head;
        let side = Vec3::X * if joint.x < 0.0 { -1.0 } else { 1.0 };
        let aft = smoothstep(0.5 + 1.1 * way.z);
        let root = upper.radius_head;
        // Un point du flanc : avancée, hauteur en part de la demi-hauteur, enfoncement.
        let flank = |z: f32, h: f32, deep: f32| {
            let s = slice(barrel, z);
            let wide = (s.wide * (1.0 - h * h).max(0.0).sqrt() - deep).max(0.15 * s.wide);
            Vec3::new(
                0.0,
                s.centre.y + h * s.high,
                z.clamp(s.centre.z, z.max(s.centre.z)),
            ) + side * wide
        };
        let own = slice(barrel, joint.z);
        // L'omoplate monte presque au garrot, à 35° de la verticale ; le bassin va de la crête, devant
        // la hanche, à la pointe de la fesse, derrière elle.
        let peak = (0.9 - 0.7 * root / own.high.max(1e-4)).clamp(0.2, 0.8);
        let rise = (own.centre.y + peak * own.high - joint.y).max(0.0);
        let blade = flank(joint.z - 0.7 * rise, peak, 0.12 * root);
        // Le bassin reste sous la ligne du dos : ses muscles ne la soulèvent pas.
        let top = (0.72 - 0.75 * root / own.high.max(1e-4)).clamp(-0.2, 0.5);
        let ilium = flank(joint.z + 0.75 * own.high, top, 0.5 * root);
        let mut seat = flank(joint.z - 0.8 * own.high, top.min(0.1), 0.55 * root);
        seat.x = mix(seat.x, joint.x, 0.4);
        // La cage est bombée entre les deux bouts de l'omoplate : elle l'épouse.
        let middle = blade.lerp(joint, 0.5);
        let bulge = slice(barrel, middle.z);
        let h = ((middle.y - bulge.centre.y) / bulge.high.max(1e-4)).clamp(-0.9, 0.9);
        let skin = bulge.wide * (1.0 - h * h).sqrt() - 0.12 * root;
        let bow = (skin - middle.dot(side)).max(0.0);
        // La racine du membre affleure le flanc : ce qui dépasserait rentre dans le tronc.
        let half = root * mix(0.85 * 0.66, 1.15 * 0.55, aft);
        let tuck = (own.wide + root * mix(0.12, 0.25, aft) - half - joint.dot(side)).min(0.0);
        let chest = slice(barrel, lower.head.z);
        let breast = [
            Vec3::new(0.0, chest.centre.y - 0.5 * chest.high, lower.head.z)
                + side * (0.3 * chest.wide),
            Vec3::new(0.0, joint.y + 0.08 * chest.high, joint.z) + side * (0.3 * chest.wide),
        ];
        Self {
            chain: chain.to_vec(),
            aft,
            upright: smoothstep((-way.y - 0.35) / 0.4),
            root,
            knee_radius: lower.radius_head,
            hock_radius: lower.radius_tail,
            shank: shank.map_or(0.0, |b| b.radius_head),
            joint,
            knee: lower.head,
            hock: lower.tail,
            toes: shank.map_or(lower.tail, |b| b.tail),
            side,
            crest: blade.lerp(ilium, aft),
            seat,
            breast,
            bow,
            tuck,
            depth: chest.high,
            trunk: bones[chain[0]].parent.unwrap_or(0),
        }
    }

    /// Perpendiculaire à `along` dans le plan de la patte, vers l'arrière.
    fn behind(&self, along: Vec3) -> Vec3 {
        (Vec3::NEG_Z - along * along.dot(Vec3::NEG_Z)).normalize_or(Vec3::Y)
    }

    /// Reprend la forme d'un os de la patte : épaisseurs selon la hauteur, avant et arrière à part.
    pub fn dress(&self, i: usize, shape: &mut Shape, build: &Build) {
        let Some(place) = self.chain.iter().position(|b| *b == i) else {
            return;
        };
        let (aft, up) = (self.aft, self.upright);
        let blend = |a: Section, b: Section| a.mix(&b, aft);
        let toned = |shape: &mut Shape, fore: [Muscle; 3], hind: [Muscle; 3]| {
            for k in 0..3 {
                let own = shape.muscles[k];
                shape.muscles[k] = own.mix(&fore[k].mix(&hind[k], aft), up);
            }
        };
        match place {
            0 => {
                // Omoplate en lame, ou bassin oblique de la crête à la pointe de la fesse.
                let start = shape.start.lerp(self.crest, up);
                let end = shape.end().lerp(self.joint.lerp(self.seat, aft), up);
                let radii = (
                    mix(shape.radius_a, self.root * mix(0.7, 0.7, aft), up),
                    mix(shape.radius_b, self.root * mix(0.75, 0.6, aft), up),
                );
                let blade = Shape::cone(
                    shape.bone,
                    start,
                    end,
                    radii,
                    Vec3::Z.lerp(Vec3::Y, aft),
                    0.0,
                );
                let bow = self.side * (4.0 * self.bow * (1.0 - aft) * up);
                *shape = Shape {
                    bend: [bow, -bow],
                    blend: shape
                        .blend
                        .mix(&Blend::constant(self.root * mix(1.0, 0.7, aft)), up),
                    sections: [
                        Section::ROUND.mix(&blend(section(0.5, 1.15), section(0.62, 1.0)), up),
                        Section::ROUND.mix(&blend(section(0.72, 1.1), section(0.7, 1.0)), up),
                    ],
                    ..blade
                };
            }
            1 => {
                let start = shape.start + self.side * (self.tuck * up);
                let radii = (shape.radius_a, shape.radius_b);
                let line = Shape::cone(shape.bone, start, shape.end(), radii, shape.up, 0.0);
                (shape.start, shape.axis) = (line.start, line.axis);
                (shape.length, shape.up) = (line.length, line.up);
                shape.radius_a *= mix(1.0, mix(0.85, 1.15, aft), up);
                shape.radius_b = mix(shape.radius_b, self.knee_radius * mix(1.0, 1.02, aft), up);
                shape.swell = shape.swell.map(|s| s * (1.0 - up));
                shape.sections = [
                    shape.sections[0].mix(&blend(section(0.66, 1.2), section(0.55, 1.4)), up),
                    shape.sections[1].mix(&blend(section(0.85, 1.05), section(0.8, 1.1)), up),
                ];
                toned(
                    shape,
                    [
                        muscle(0.4, 0.4, 0.0, 0.08, 0.08),
                        Muscle::default(),
                        Muscle::default(),
                    ],
                    [
                        muscle(0.32, 0.4, 0.06, 0.1, 0.12),
                        Muscle::default(),
                        muscle(1.0, 0.18, 0.0, 0.05, 0.0),
                    ],
                );
            }
            2 => {
                // Le ventre du muscle au tiers supérieur, puis des tendons.
                shape.sections = [
                    shape.sections[0].mix(&blend(section(0.85, 1.1), section(0.78, 1.15)), up),
                    shape.sections[1].mix(&blend(section(0.92, 1.0), section(0.8, 1.1)), up),
                ];
                let dry = mix(0.16, 0.04, build.heavy);
                toned(
                    shape,
                    [
                        muscle(0.2, 0.3, 0.06, 0.1, 0.08),
                        muscle(0.68, 0.32, -dry, 0.0, 0.0),
                        Muscle::default(),
                    ],
                    [
                        muscle(0.2, 0.32, 0.04, 0.04, 0.2),
                        muscle(0.7, 0.3, -dry, 0.0, 0.0),
                        Muscle::default(),
                    ],
                );
            }
            3 if self.shank > 0.0 => {
                shape.sections = [
                    Section::ROUND.mix(&section(0.85, 1.1), up),
                    Section::ROUND.mix(&section(0.95, 1.05), up),
                ];
            }
            _ => {}
        }
    }

    /// Les masses qu'aucun os ne porte seul. Même nombre des deux côtés du corps ; un rayon nul :
    /// une masse que ce membre n'a pas.
    pub fn masses(&self, build: &Build) -> [Shape; 7] {
        let [_, upper, lower, ..] = self.chain[..] else {
            unreachable!("a limb has four bones at least");
        };
        let girdle = self.chain[0];
        let (hind, fore) = (self.aft * self.upright, (1.0 - self.aft) * self.upright);
        let thigh = (self.knee - self.joint).normalize_or(Vec3::NEG_Y);
        let leg = (self.hock - self.knee).normalize_or(Vec3::NEG_Y);
        let (r, k) = (self.root, self.knee_radius);
        let flat = |bone,
                    a: Vec3,
                    b: Vec3,
                    (ra, rb): (f32, f32),
                    wide: [f32; 2],
                    share: f32,
                    soft: f32| {
            let up = self.behind((b - a).normalize_or(Vec3::NEG_Y));
            let mut shape = Shape::cone(bone, a, b, (ra * share, rb * share), -up, soft * share);
            shape.sections = wide.map(|w| section(w, 1.1));
            shape
        };
        // Devant : du bord arrière de l'omoplate à la pointe du coude.
        let elbow = self.knee + self.behind(leg) * (0.75 * k) - leg * (0.35 * k);
        let armpit = self.joint.lerp(self.crest, 0.55) + self.behind(thigh) * (0.35 * r);
        let triceps = flat(
            upper,
            armpit,
            elbow,
            (0.85 * r, 0.62 * k),
            [0.55, 0.7],
            fore,
            0.7 * r,
        );
        // Le poitrail, bombé devant les épaules ; il suit le tronc, pas la patte.
        let [keel, front] = self.breast;
        let deep = self.depth;
        let pectoral = flat(
            self.trunk,
            keel,
            front,
            (0.36 * deep, 0.38 * deep),
            [0.8, 0.85],
            fore,
            0.35 * deep,
        );
        // Derrière : de la pointe de la fesse à l'arrière du haut de la jambe.
        let calf =
            self.knee + leg * (0.2 * self.knee.distance(self.hock)) + self.behind(leg) * (0.3 * k);
        let mut ham = flat(
            upper,
            self.seat,
            calf,
            (0.72 * r, 0.6 * k),
            [0.62, 0.7],
            hind,
            0.8 * r,
        );
        hug(&mut ham, [self.joint, self.knee], 0.6 * r.min(k * 1.4));
        // Le pli du flanc : de la crête du bassin au devant du genou.
        let front = self.knee - self.behind(thigh) * (0.25 * k);
        let fold = flat(
            upper,
            self.crest,
            front,
            (0.55 * r, 0.5 * k),
            [0.55, 0.7],
            hind,
            r,
        );
        // Le fessier remplit l'angle entre le bassin et la cuisse.
        let rump = flat(
            girdle,
            self.crest.lerp(self.seat, 0.45),
            self.joint.lerp(self.knee, 0.35) + self.side * self.tuck,
            (0.8 * r, 0.8 * r),
            [0.6, 0.6],
            hind,
            0.8 * r,
        );
        let a = self.shank;
        let shin = (self.toes - self.hock).normalize_or(Vec3::NEG_Y);
        // Le tendon d'Achille, du mollet à la pointe du talon, qui dépasse derrière et en haut.
        let spur = mix(1.0, 0.6, build.heavy) * a;
        let heel = self.hock + self.behind(shin) * (0.95 * spur) - shin * (0.8 * spur);
        let slack = self.knee
            + leg * (0.5 * self.knee.distance(self.hock))
            + self.behind(leg) * (0.75 * self.hock_radius);
        let dry = mix(0.42, 0.6, build.heavy);
        let mut achilles = flat(
            lower,
            slack,
            heel,
            (dry * a, 0.5 * a),
            [0.8, 0.9],
            hind,
            0.35 * a,
        );
        hug(
            &mut achilles,
            [self.knee, self.hock],
            0.8 * self.hock_radius,
        );
        let bone = if self.shank > 0.0 {
            self.chain[3]
        } else {
            lower
        };
        let point = flat(
            bone,
            heel,
            self.hock + shin * (0.8 * a),
            (0.5 * a, 0.75 * a),
            [0.9, 0.9],
            hind,
            0.5 * a,
        );
        [triceps, pectoral, ham, fold, rump, achilles, point]
    }
}
