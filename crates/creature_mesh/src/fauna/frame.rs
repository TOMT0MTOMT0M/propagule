//! Du bâti ([`super::breeds`]) au squelette d'une bête : ses proportions propres, sa conformation, sa
//! tête, puis ses os. Les espèces du monde et les chasseurs de la rive passent tous par ici.

use super::arthropods::Kin;
use super::breeds::{Breed, Kit, Knot, Stance};
use super::{Builder, Face, Sketch, Stature, Tail, Trunk, AXIS, FEELER_BULK, LIMB, SPREAD_TOES};
use crate::fronts::{sprouts, Front, MAST};
use crate::samples::muscle;
use creature_core::tissue::{Claws, Foot, Joint, Organ, OrganKind, Veil, VeilKind};
use creature_core::SplitMix64;

/// Un os d'axe : direction, longueur et rayons en millièmes du rayon de référence.
#[derive(Clone, Copy, Debug)]
struct Link {
    way: [i32; 3],
    length: i32,
    radii: (i32, i32),
}

/// Une paire de pattes : l'os du tronc qui la porte et sa place dessus, puis ses os de la hanche au
/// bout du pied, en millièmes du rayon de référence.
#[derive(Clone, Debug)]
struct Limb {
    bone: usize,
    attach: i32,
    bones: Vec<([i32; 3], (i32, i32))>,
}

/// Le squelette d'une espèce, de l'arrière vers l'avant.
#[derive(Clone)]
pub(super) struct Frame {
    pub breed: &'static Breed,
    spine: Vec<Link>,
    neck: Vec<Link>,
    /// Rayon du crâne, et longueur de la tête en % de celle que l'avant demande.
    skull: i32,
    face: i32,
    pub droop: i32,
    tail: Vec<Link>,
    legs: Vec<Limb>,
    /// Garde au sol du bâti, en % du rayon de référence.
    pub clearance: i32,
}

impl std::fmt::Debug for Frame {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.breed.name)
    }
}

/// Un bâti tel qu'il a été lu sur son animal, avant toute variation : ce à quoi se mesure un corps fini.
/// Longueurs et rayons en millièmes du plus fort rayon du tronc. Le contrôle d'anatomie
/// (`anatomy.rs`) y compare chaque corps tiré ; les relevés aussi ([`super::breed_as_read`]).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct AsRead {
    /// Os du tronc, puis du cou.
    pub bones: (usize, usize),
    pub trunk: i32,
    pub neck: i32,
    /// Patte arrière : fémur, tibia, métatarse.
    pub hind: [i32; 3],
    /// Patte avant : humérus, avant-bras. Zéros chez un bipède.
    pub fore: [i32; 2],
    /// Rayon moyen de la cuisse arrière.
    pub thigh: i32,
    pub foot: Foot,
}

fn norm(v: [i32; 3]) -> i32 {
    let square = v.iter().map(|c| i64::from(*c).pow(2)).sum::<i64>();
    square.isqrt() as i32
}

impl Frame {
    pub fn of(breed: &'static Breed) -> Self {
        let most = breed.spine.iter().map(|k| k.2).max().unwrap_or(100);
        let pm = |v: i32| v * 1_000 / most;
        let links = |knots: Vec<Knot>| -> Vec<Link> {
            let link = |pair: &[Knot]| {
                let (a, b) = (pair[0], pair[1]);
                let way = [0, pm(b.0 - a.0), pm(b.1 - a.1)];
                Link {
                    way,
                    length: norm(way),
                    radii: (pm(a.2), pm(b.2)),
                }
            };
            knots.windows(2).map(link).collect()
        };
        let last = breed.spine[breed.spine.len() - 1];
        let neck = std::iter::once(last).chain(breed.neck.iter().copied());
        let mut root = breed.spine[0];
        // La queue naît plus fine que la croupe.
        root.2 = breed.tail.first().map_or(0, |k| k.2 * 4 / 3).min(root.2);
        let tail = std::iter::once(root).chain(breed.tail.iter().copied());
        let belly = breed.spine.iter().map(|k| k.0 - k.2).min().unwrap_or(0);
        Self {
            breed,
            spine: links(breed.spine.to_vec()),
            neck: links(neck.collect()),
            skull: pm(breed.skull),
            face: breed.face,
            droop: breed.droop,
            tail: links(tail.collect()),
            legs: breed.legs.iter().map(|s| limb(breed, s, most)).collect(),
            clearance: belly * 100 / most,
        }
    }

    pub(super) fn as_read(&self) -> AsRead {
        let whole = |links: &[Link]| links.iter().map(|l| l.length).sum();
        // Le premier os d'une patte est la hanche ([`limb`]).
        let bones = &self.legs[0].bones;
        let (_, (from, to)) = bones[1];
        AsRead {
            bones: (self.spine.len(), self.neck.len()),
            trunk: whole(&self.spine),
            neck: whole(&self.neck),
            hind: [1, 2, 3].map(|k| bones.get(k).map_or(0, |(way, _)| norm(*way))),
            fore: self.legs.get(1).map_or([0; 2], |limb| {
                [1, 2].map(|k| limb.bones.get(k).map_or(0, |(way, _)| norm(*way)))
            }),
            thigh: (from + to) / 2,
            foot: self.breed.foot,
        }
    }

    pub fn tail(&self) -> Tail {
        match self.tail.len() {
            0 => Tail::None,
            1..=3 => Tail::Short,
            _ => Tail::Long,
        }
    }

    /// Les proportions de l'espèce dans son bâti. Elles vont ensemble : une lourde tête demande une
    /// forte encolure et un garrot haut ; un coffre profond, une taille creusée.
    pub fn vary(&mut self, rng: &mut SplitMix64) {
        let by = |value: &mut i32, percent: i32| *value = *value * percent / 100;
        let (rump, belly, chest) = (rng.range(88, 112), rng.range(88, 108), rng.range(92, 110));
        let long = rng.range(88, 118);
        let last = self.spine.len() as i32;
        let here = |k: i32| {
            let t = 200 * k / last;
            if t < 100 {
                rump + (belly - rump) * t / 100
            } else {
                belly + (chest - belly) * (t - 100) / 100
            }
        };
        for (k, link) in self.spine.iter_mut().enumerate() {
            by(&mut link.length, long);
            by(&mut link.radii.0, here(k as i32));
            by(&mut link.radii.1, here(k as i32 + 1));
        }
        let nape = rng.range(88, 118) * chest / 100;
        // Une encolure épaisse est courte.
        let reach = rng.range(84, 124) * (300 - nape) / 200;
        for link in &mut self.neck {
            by(&mut link.length, reach);
            by(&mut link.radii.0, nape);
            by(&mut link.radii.1, nape);
        }
        by(&mut self.skull, rng.range(90, 114) * (200 + nape) / 300);
        self.face = self.face * rng.range(88, 116) / 100;
        self.droop += rng.range(-180, 180);
        let (trail, thick) = (rng.range(72, 128), rng.range(84, 124));
        for link in &mut self.tail {
            by(&mut link.length, trail);
            by(&mut link.radii.0, thick);
            by(&mut link.radii.1, thick);
        }
        let limbs = rng.range(90, 114);
        let foot = rng.range(84, 122);
        if self.breed.is_pointed() {
            // Pattes ramassées ou étalées, genou haut ou bas : le port de l'espèce.
            let (wide, knee) = (rng.range(76, 116), rng.range(70, 126));
            for limb in &mut self.legs {
                for (way, _) in limb.bones.iter_mut().skip(1) {
                    by(&mut way[0], wide);
                    by(&mut way[2], wide);
                }
                // Ce que le genou gagne, la jambe le redescend.
                let up = limb.bones[1].0[1];
                by(&mut limb.bones[1].0[1], knee);
                limb.bones[2].0[1] += up - limb.bones[1].0[1];
            }
        }
        for (k, limb) in self.legs.iter_mut().enumerate() {
            let own = limbs * if k == 0 { rng.range(94, 110) } else { 100 } / 100;
            let toe = limb.bones.len() - 1;
            for (i, (way, radii)) in limb.bones.iter_mut().enumerate() {
                by(&mut radii.0, own);
                by(&mut radii.1, own);
                if i == toe {
                    way.iter_mut().for_each(|c| by(c, foot));
                }
            }
        }
    }

    /// Les proportions propres de cette bête ramenées vers celles de `other`, le même bâti sans variation, en %
    /// du chemin.
    pub fn toward(&mut self, other: &Self, percent: i32) {
        let near = |own: &mut i32, other: i32| *own += (other - *own) * percent / 100;
        let links = |own: &mut [Link], other: &[Link]| {
            for (own, other) in own.iter_mut().zip(other) {
                near(&mut own.length, other.length);
                near(&mut own.radii.0, other.radii.0);
                near(&mut own.radii.1, other.radii.1);
            }
        };
        links(&mut self.spine, &other.spine);
        links(&mut self.neck, &other.neck);
        links(&mut self.tail, &other.tail);
        near(&mut self.skull, other.skull);
        near(&mut self.face, other.face);
        for (own, other) in self.legs.iter_mut().zip(&other.legs) {
            for ((way, radii), (to, wide)) in own.bones.iter_mut().zip(&other.bones) {
                way.iter_mut().zip(to).for_each(|(c, to)| near(c, *to));
                near(&mut radii.0, wide.0);
                near(&mut radii.1, wide.1);
            }
        }
    }

    /// La conformation du tronc : ventre rond, coffre profond, dos voûté.
    pub fn shape(&mut self, trunk: Trunk) {
        let last = self.spine.len() as i32;
        let mut at = 0;
        let whole = self.spine.iter().map(|l| l.length).sum::<i32>().max(1);
        for (k, link) in self.spine.iter_mut().enumerate() {
            let k = k as i32;
            let percent = |k: i32| {
                let t = 100 * k / last;
                match trunk {
                    // Le ventre au milieu, les deux bouts rentrés.
                    Trunk::Barrel => 97 + 13 * (100 - (2 * t - 100).abs()) / 100,
                    // La taille au tiers arrière, le coffre à l'avant.
                    Trunk::Keel if t < 45 => 97 - 9 * t / 45,
                    Trunk::Keel => 88 + 19 * (t - 45).min(35) / 35,
                    _ => 100,
                }
            };
            link.radii.0 = link.radii.0 * percent(k) / 100;
            link.radii.1 = link.radii.1 * percent(k + 1) / 100;
            if trunk == Trunk::Arch {
                let middle = (at + link.length / 2) * 1_000 / whole;
                link.way[1] += link.length * (500 - middle) * 62 / 100_000;
            }
            at += link.length;
        }
    }

    /// Un tronc en anneaux : chacun s'ouvre vers l'arrière et coiffe le précédent.
    pub fn ring(&mut self, place: i32) {
        let flare = 108 + place / 16;
        let mut rings = Vec::new();
        for link in &self.spine {
            let (from, to) = link.radii;
            let middle = (from + to) / 2;
            for (a, b) in [(from, middle), (middle, to)] {
                rings.push(Link {
                    way: link.way,
                    length: link.length / 2,
                    radii: (a * flare / 100, b * 88 / 100),
                });
            }
        }
        self.spine = rings;
        for limb in &mut self.legs {
            let half = usize::from(limb.attach >= 128);
            limb.bone = 2 * limb.bone + half;
            limb.attach = (2 * limb.attach - 255 * half as i32).clamp(0, 255);
        }
    }

    /// Une queue grasse : large à la croupe, plus large encore au tiers, puis en pointe.
    pub fn fatten(&mut self, place: i32) {
        let rump = self.spine[0].radii.0;
        let last = self.tail.len() as i32;
        let wide = |k: i32| {
            let t = 100 * k / last;
            let share = if t < 30 {
                78 + 16 * t / 30
            } else {
                94 - 84 * (t - 30) / 70
            };
            rump * share / 100 * (88 + place / 6) / 100
        };
        for (k, link) in self.tail.iter_mut().enumerate() {
            link.length = link.length * 74 / 100;
            link.radii = (wide(k as i32), wide(k as i32 + 1));
        }
    }
}

fn limb(breed: &Breed, s: &Stance, most: i32) -> Limb {
    // Le point de la colonne à cette avancée, et l'os qui le porte.
    let bones = breed.spine.len() - 1;
    let bone = (0..bones - 1)
        .find(|k| s.at <= breed.spine[k + 1].1)
        .unwrap_or(bones - 1);
    let (a, b) = (breed.spine[bone], breed.spine[bone + 1]);
    let attach = ((s.at - a.1) * 255 / (b.1 - a.1)).clamp(0, 255);
    let mut from = [0, a.0 + (b.0 - a.0) * attach / 255, s.at];
    let pm = |v: i32| v * 1_000 / most;
    let own = |v: i32| v * s.hip / 1_000;
    let thick = |v: i32| pm(own(v) * s.thick / 100);
    let part = |([x, y, z], (start, end)): &([i32; 3], (i32, i32))| {
        let out = own(*x);
        let to = [s.out + out, own(*y), s.at + own(*z) + out * s.splay / 1_000];
        let way = std::array::from_fn(|k| pm(to[k] - from[k]));
        from = to;
        (way, (thick(*start), thick(*end)))
    };
    Limb {
        bone,
        attach,
        bones: s.limb.iter().map(part).collect(),
    }
}

/// Longueur de la tête, rayon de la nuque et rayon du bout, en % du rayon du crâne du bâti : ce que le
/// régime a fait du crâne. `crate::heads` relit l'avant sur ces proportions (`NARROW`, `SLENDER`, `TAPERED`,
/// `STUBBY`) : les changer change la famille de tête. Trompe, étoile et bouclier ont la leur ; pédoncules,
/// mât et dôme n'en ont pas.
fn head_of(front: Front) -> (i32, i32, i32) {
    match front {
        // Un brouteur : longue rangée de molaires, bout large.
        Front::Wedge => (450, 88, 60),
        Front::Snout => (410, 82, 52),
        // Un félin : la mâchoire courte serre plus fort.
        Front::Short => (350, 80, 54),
        Front::Gnaw => (345, 76, 50),
        Front::Broad => (400, 88, 60),
        Front::Taper => (480, 84, 28),
        Front::Siphon => (270, 100, 58),
        Front::Star => (280, 100, 44),
        Front::Shield => (290, 100, 60),
        // Un crabe n'a pas de cou : une tête courte et large.
        Front::Stalks | Front::Turret | Front::Dome | Front::Bare => (165, 100, 82),
    }
}

/// Largeur de pied, en %, que demande un sol mou : neige, vase, sable.
const SOFT_GROUND: i32 = 150;

/// Écart d'une jambe au plan médian, au moins, en millièmes du rayon de référence.
const LEG_APART: i32 = 220;

impl Builder<'_> {
    fn size(&self, pm: i32) -> i32 {
        self.s.girth * pm / 1_000
    }

    fn link(&mut self, on: (usize, u8), way: [i32; 3], length: i32, radii: (i32, i32)) -> usize {
        let radius = |pm: i32| self.size(pm).clamp(3, 1_500) as u16;
        let radii = (radius(radii.0), radius(radii.1));
        let length = self.size(length).clamp(20, 4_000) as u16;
        self.d.add(AXIS, on, way, length, radii)
    }

    pub(super) fn framed_trunk(&mut self, frame: &Frame) {
        let fit = &self.s.fit;
        let (rump, mut chest) = fit.trunk;
        if self.s.stance == 1 {
            // Sur deux pattes, un poitrail lourd fait un œuf : la force va aux cuisses.
            chest = chest.min(98);
        }
        let last = frame.spine.len() as i32;
        let heavy = |k: usize| (rump + (chest - rump) * k as i32 / last) * fit.fat / 100;
        for (k, link) in frame.spine.iter().enumerate() {
            let radii = (
                link.radii.0 * heavy(k) / 100,
                link.radii.1 * heavy(k + 1) / 100,
            );
            let on = self.trunk.last().map_or((0, 0), |last| (*last, 255));
            let i = self.link(on, link.way, link.length * self.s.stretch / 100, radii);
            let tissue = &mut self.d.segments[i].tissue;
            if self.s.tail == Tail::Blade {
                self.s.fit.drive(tissue);
            } else {
                (tissue.push.bulk, tissue.pull.bulk) = (18, 18);
            }
            self.trunk.push(i);
        }
        // Large plutôt que rond : le flanc d'une tortue, les épaules et les hanches d'un bœuf.
        for (along, reach, up, from, to) in frame.breed.flanks {
            let on = self.slot(*along);
            let r = self.girth_at(on);
            let reach = if frame.breed.stature == Stature::Myriapod {
                // La carapace du cloporte, en % du tronc : elle reste large quand la mise à la taille affine le tronc.
                self.trunk_length() * reach / 100
            } else {
                r * reach * self.s.fit.lobes / 10_000
            };
            self.lobe(on, [1_000, *up, 0], reach, (r * from / 100, r * to / 100));
        }
        let flank: &[(i32, i32, i32)] = match self.s.trunk {
            _ if !frame.breed.flanks.is_empty() => &[],
            Trunk::Slab => &[(220, 118, -40), (500, 128, -60), (780, 116, -40)],
            Trunk::Yoke => &[(200, 74, 40), (800, 92, 40)],
            _ => &[],
        };
        for (along, reach, up) in flank {
            let on = self.slot(*along);
            let r = self.girth_at(on);
            let radii = if self.s.trunk == Trunk::Slab {
                (r * 70 / 100, r * 34 / 100)
            } else {
                (r * 78 / 100, r * 48 / 100)
            };
            let reach = r * reach * self.s.fit.lobes / 10_000 * frame.breed.wide / 100;
            self.lobe(on, [1_000, *up, 0], reach, radii);
        }
    }

    /// Un cou qui part du haut du poitrail, puis une tête au bout. Rend le segment de la bouche.
    pub(super) fn framed_head(&mut self, frame: &Frame, face: &Face) -> usize {
        let front = self.trunk[self.trunk.len() - 1];
        let (long, brawn) = (self.s.fit.neck * self.s.fit.half() / 100, self.s.fit.brawn);
        let thick = |r: i32| r * (100 + brawn) / 200;
        let mut at = (front, 255);
        let last = frame.neck.len().max(1) as i32;
        // Un cou raccourci s'amincit aussi vers la tête, sans quoi il fait un tuyau.
        let slim = |r: i32, k: i32| r - r * (100 - long).clamp(0, 40) * k / (2 * 100 * last);
        let mut r = frame.skull * (300 + brawn) / 400;
        let kin = Kin::of(frame.breed);
        if kin.is_some() && frame.neck.is_empty() {
            // Une tête sans cou sort du corps : jamais une boule au bout d'un tronc affiné.
            let end = i32::from(self.d.segments[front].radius_end);
            r = r.min(end * 1_600 / self.s.girth);
        }
        let (length, mut nape_pc, mut end) = head_of(face.front);
        if let Some(kin) = kin {
            (nape_pc, end) = kin.head();
        }
        let length = r * length * frame.face / 10_000;
        // Le cou finit plus fin que la nuque : sinon il avale la tête, dont il ne reste qu'un bec.
        let most = |k: i32| r * nape_pc / 100 * (92 + 50 * (last - k)) / 100;
        for (k, link) in frame.neck.iter().enumerate() {
            let k = k as i32;
            let start = slim(thick(link.radii.0), k);
            let radii = (
                if k == 0 { start } else { start.min(most(k)) },
                slim(thick(link.radii.1), k + 1).min(most(k + 1)),
            );
            let mut reach = link.length * long / 100;
            if kin == Some(Kin::Ant) {
                // Une taille entre la tête et le corps, jamais un cou.
                reach = reach.min(length / 2);
            }
            at = (self.link(at, link.way, reach, radii), 255);
        }
        let nape = at.0;
        let way = [0, face.rise, 1_000];
        let skull = self.link(at, way, length, (r * nape_pc / 100, r * end / 100));
        self.skull = Some(skull);
        // Ce qui pousse naît de l'os à cet endroit : l'étoile du bout, le reste du crâne.
        let grown = match face.front {
            Front::Star => r * end * 105 / 100_000,
            Front::Shield => r * 78 / 1_000,
            _ => r * 9 / 100,
        };
        let mut last = skull;
        for s in sprouts(face.front, grown, face.rise, face.stalk, face.count) {
            let on = match (s.on, face.front) {
                (None, _) => (last, 255),
                // Une collerette part de la nuque.
                (Some(_), Front::Shield) => (skull, 40),
                (Some(attach), _) => (skull, attach),
            };
            last = self.lobe(on, s.way, s.length, s.radii);
        }
        let mast = (face.front == Front::Turret).then(|| {
            let (way, length, radii) = MAST;
            let by = |v: i32| v * r / 1_000;
            self.axis((nape, 200), way, by(length), (by(radii.0), by(radii.1)))
        });
        for look in &face.looks {
            self.eye(look, skull, mast);
        }
        let (head, attach) = if face.front == Front::Siphon {
            (self.proboscis(skull, r * end / 100), 255)
        } else {
            (skull, 205)
        };
        let mouth = match face.front.gape().filter(|_| kin.is_none()) {
            Some(share) => self.d.jaws(head, attach, share),
            None => self.d.mouth(head, attach, face.mouth.1),
        };
        self.parts.push(mouth);
        head
    }

    /// Un nez de tapir : deux maillons qui prolongent le museau et retombent.
    fn proboscis(&mut self, skull: usize, r: i32) -> usize {
        let mut at = (skull, 255);
        let droop = self.s.face.rise;
        for (k, (drop, long, from, to)) in [(500, 150, 96, 74), (1_300, 170, 74, 62)]
            .iter()
            .enumerate()
        {
            let way = [0, droop - drop, 1_000 - 250 * k as i32];
            let radii = (r * from / 100, r * to / 100);
            at = (self.link(at, way, r * long / 100, radii), 255);
        }
        at.0
    }

    pub(super) fn framed_tail(&mut self, frame: &Frame) {
        let (half, trail) = (self.s.fit.half(), self.s.fit.trail);
        let mut at = (self.trunk[0], 0);
        for link in &frame.tail {
            let radii = (link.radii.0 * trail / 100, link.radii.1 * trail / 100);
            at = (
                self.link(at, link.way, link.length * half / 100, radii),
                255,
            );
        }
    }

    /// Les pattes, posées au sol de part et d'autre du poids.
    pub(super) fn framed_legs(&mut self, frame: &Frame, ground: i32, target: i32) -> Option<()> {
        let mm = |v: [i32; 3]| v.map(|c| self.s.girth * c / 1_000);
        let fat = self.s.fit.fat;
        let mut plans: Vec<Plan> = Vec::new();
        for limb in &frame.legs {
            let on = (self.trunk[limb.bone], limb.attach as u8);
            let mut bones: Vec<([i32; 3], (i32, i32))> =
                limb.bones.iter().map(|(v, r)| (mm(*v), *r)).collect();
            // La hanche suit le flanc.
            bones[0].0[0] = bones[0].0[0] * (100 + fat) / 200;
            plans.push(Plan { on, bones });
        }
        if plans.len() == 1 {
            // Deux pattes : l'attache glisse le long du tronc jusqu'à ce que les pieds tombent sous
            // le poids.
            let foot = self.settled(&plans[0], ground)?.foot_z;
            let from = self.point(plans[0].on)[2] + target - foot;
            let near = (2..17).map(|t| self.slot(t * 50));
            let slot = near.min_by_key(|s| (self.point(*s)[2] - from).abs())?;
            // La hanche garde sa hauteur sous la colonne à sa nouvelle place.
            plans[0].on = slot;
        }
        let mut landed = Vec::new();
        for plan in &plans {
            landed.push(self.settled(plan, ground)?);
        }
        let feet = |k: usize| landed[k].foot_z;
        let last = landed.len() - 1;
        let mut off = target - (feet(0) + feet(last)) / 2;
        if last > 0 {
            // Des pattes d'aplomb, tant que le poids tombe entre elles.
            let loose = (feet(last) - feet(0)).abs() / 5;
            off -= off.clamp(-loose, loose);
        }
        let drop = landed[0].drop.max(1);
        let lean = (off * 1_000 / drop).clamp(-320, 320);
        for (plan, landing) in plans.iter().zip(landed) {
            self.framed_leg(frame, plan, &landing, lean);
        }
        Some(())
    }

    /// Les os de cette patte, posés au sol : la hanche suit le tronc, la jambe s'allonge ou se raccourcit
    /// d'une pièce, tous ses angles gardés, et le pied reste à plat.
    fn settled(&self, plan: &Plan, ground: i32) -> Option<Landing> {
        let start = self.point(plan.on);
        let last = plan.bones.len() - 1;
        let fall = -(plan.bones[1..last].iter().map(|(way, _)| way[1])).sum::<i32>();
        let ball = ground + self.bone_radii(plan, last, 1_000).0;
        let drop = start[1] + plan.bones[0].0[1] - ball;
        let scale = drop * 1_000 / fall.max(1);
        if !(400..=2_200).contains(&scale) {
            return None;
        }
        let mut ways: Vec<[i32; 3]> = plan.bones.iter().map(|(way, _)| *way).collect();
        for way in &mut ways[1..last] {
            *way = way.map(|c| c * scale / 1_000);
        }
        let radii = self.bone_radii(plan, last, scale);
        ways[last][1] = radii.1 - radii.0;
        // Deux jambes ne se frôlent pas par-dessus le plan médian, sans quoi leur peau n'en ferait
        // qu'une. La cuisse écarte le genou, au plus juste : plus loin, elle ferait une boule au flanc.
        // Le tibia écarte le reste.
        let mut out = start[0] + ways[0][0];
        let mut lacking = [0; 2];
        for (k, way) in ways.iter().enumerate().skip(1) {
            out += way[0];
            let wide = self.bone_radii(plan, k, scale).1;
            let (part, share) = if k == 1 { (0, 135) } else { (1, 150) };
            lacking[part] = lacking[part].max((wide * share / 100).max(self.size(LEG_APART)) - out);
        }
        ways[1][0] += lacking[0];
        ways[if last > 2 { 2 } else { 1 }][0] += (lacking[1] - lacking[0]).max(0);
        let foot_z = start[2] + ways[..last].iter().map(|w| w[2]).sum::<i32>() + ways[last][2] / 2;
        Some(Landing {
            ways,
            foot_z,
            drop,
            scale,
        })
    }

    /// Rayons d'un os de patte, en mm : la cuisse d'un bloc, puis de plus en plus la jambe et le pied,
    /// qui cassent les premiers.
    ///
    /// Une cuisse raccourcie est moins épaisse, sans quoi elle fait une boule sous le ventre.
    fn bone_radii(&self, plan: &Plan, k: usize, scale: i32) -> (i32, i32) {
        let (thigh, tread) = (self.s.thigh, self.s.tread);
        let last = plan.bones.len() as i32 - 1;
        let own = |r: i32, joint: i32| {
            let low = 100 + (tread - 100) * [0, 12, 60, 100, 45][joint.min(4) as usize] / 100;
            let short = if joint < 2 {
                (scale / 10).clamp(70, 106)
            } else {
                100
            };
            let wide = if joint > last {
                ((100 + self.s.fit.sole) / 2).min(116)
            } else {
                100
            };
            // Un pied n'a pas la force d'une cuisse à montrer.
            let thigh = if joint > 2 && thigh > 112 {
                // Sauf si la bête est si lourde qu'il céderait.
                112 + (thigh - 112) * 3 / 5
            } else {
                thigh
            };
            (self.size(r) * thigh / 100 * low / 100 * wide / 100 * short / 100).max(3)
        };
        let (start, end) = plan.bones[k].1;
        (own(start, k as i32), own(end, k as i32 + 1))
    }

    /// Le pied de l'allure du bâti : sabot du coureur des plaines, doigts du chasseur, plante du
    /// fouisseur. Sur la neige et la vase, une bête qui ne court pas pose tout le pied.
    fn tread_of(&self, breed: &Breed) -> Foot {
        let slow = matches!(
            breed.stature,
            Stature::Rump | Stature::Long | Stature::Withers | Stature::Massive
        );
        match breed.foot {
            Foot::Digitigrade if slow && self.s.fit.sole >= SOFT_GROUND => Foot::Plantigrade,
            foot => foot,
        }
    }

    fn framed_leg(&mut self, frame: &Frame, plan: &Plan, landing: &Landing, lean: i32) {
        let last = plan.bones.len() - 1;
        let mut at = plan.on;
        let tread = self.tread_of(frame.breed);
        for (k, way) in landing.ways.iter().enumerate() {
            let mut way = *way;
            if k > 0 && k < last {
                way[2] += -way[1] * lean / 1_000;
            }
            let radii = self.bone_radii(plan, k, landing.scale);
            let radii = (radii.0 as u16, radii.1 as u16);
            let i = self
                .d
                .add(LIMB, at, way, norm(way).clamp(20, 4_000) as u16, radii);
            let (push, pull) = (self.d.push, self.d.pull);
            let s = &mut self.d.segments[i];
            s.mirrored = k == 0;
            s.tissue.joint = match k {
                0 => Joint::Fused,
                1 => Joint::Ball,
                _ => Joint::Hinge,
            };
            (s.tissue.push, s.tissue.pull) = (push, pull);
            s.tissue.foot = tread;
            if frame.breed.is_pointed() && k + 1 >= last {
                // Un tube de cuticule : le bout est fin, et il porte.
                s.tissue.bone = if k == last { 235 } else { 205 };
            }
            at = (i, 255);
        }
        let girth = self.s.girth;
        // Des ongles sur un pilier, des griffes ailleurs.
        let claw = if frame.breed.stature == Stature::Massive {
            9
        } else {
            18
        };
        let foot = &mut self.d.segments[at.0].tissue;
        if self.s.fit.web > 0 {
            let wide = girth * self.s.fit.web / 100;
            foot.veil = Some(Veil {
                kind: VeilKind::Web,
                width_start: (wide / 3) as u16,
                width_end: wide as u16,
            });
        }
        if frame.breed.is_pointed() {
            // Un tarse finit par deux crochets : ni doigts, ni pelotes.
            foot.claws = Some(Claws {
                count: 2,
                length_mm: (girth * 13 / 100) as u8,
                width_mm: (girth / 20).max(2) as u8,
                curve: 60,
            });
            return;
        }
        foot.claws = Some(Claws {
            count: SPREAD_TOES.0 + (self.s.fin.1 % SPREAD_TOES.1) as u8,
            length_mm: (girth * claw / 100) as u8,
            width_mm: (girth * claw / 225).max(2) as u8,
            curve: 35,
        });
        if self.s.organs.contains(&OrganKind::Pads) {
            foot.organ = Some(Organ {
                kind: OrganKind::Pads,
                size: self.s.organ_size as u8,
            });
        }
    }

    /// Ce que ce bâti porte à l'avant : crochets, antennes, pinces, bras ravisseurs. Rayons et longueurs
    /// en % du rayon du corps là où ils naissent.
    pub(super) fn kit(&mut self, breed: &Breed) {
        let Some(skull) = self.skull else { return };
        for kit in breed.kit {
            match kit {
                Kit::Mouth => {
                    let r = self.girth_at((skull, 0));
                    for piece in Kin::of(breed).map_or(&[][..], Kin::mouth) {
                        let mut on = (skull, piece.on);
                        for (way, length, radii) in piece.links {
                            let of = |pc: i32| (r * pc / 100).max(1);
                            on = (
                                self.lobe(on, *way, of(*length), (of(radii.0), of(radii.1))),
                                255,
                            );
                        }
                    }
                }
                Kit::Jowls => {
                    let r = self.girth_at((skull, 110));
                    let radii = (r * 70 / 100, r * 50 / 100);
                    self.lobe((skull, 110), [1_000, -340, 300], r * 74 / 100, radii);
                }
                Kit::Antennae => self.antennae((skull, Kin::of(breed).map_or(200, Kin::brow))),
                Kit::Pincers(long) => {
                    // Fines devant un ventre plein : tout suit la longueur du tronc.
                    let long = self.trunk_length() * long / 100;
                    let r = self.girth_at(self.slot(900)).max(1);
                    let thick = |pm: i32| long * pm / 10 / r;
                    let hand = self.reach_out(
                        self.slot(900),
                        &[
                            ([1_000, 60, 640], long * 27 / 100, (thick(52), thick(42))),
                            ([760, 200, 1_000], long * 30 / 100, (thick(42), thick(38))),
                            ([-60, -200, 1_000], long * 22 / 100, (thick(40), thick(100))),
                        ],
                    );
                    // Deux mors qui s'écartent puis reviennent l'un vers l'autre, soudés : la pince reste
                    // ouverte.
                    for side in [-1, 1] {
                        let mut at = (hand, 220);
                        for (out, share, from, to) in [(900, 14, 54, 38), (-280, 15, 38, 12)] {
                            let radii = (
                                self.radius(long * from / 1_000),
                                self.radius(long * to / 1_000),
                            );
                            let length = self.mm(long * share / 100);
                            let i = self.d.add(LIMB, at, [side * out, 0, 1_000], length, radii);
                            self.d.segments[i].tissue.joint = Joint::Fused;
                            at = (i, 255);
                        }
                    }
                }
                Kit::Sickles(long) => {
                    let long = self.trunk_length() * long / 100;
                    // Portés par le prothorax ; son dernier os reste libre : la tête tourne.
                    let up = |i: usize| self.d.segments[i].parent.map_or(i, usize::from);
                    let on = (up(up(skull)), 255);
                    self.reach_out(
                        on,
                        &[
                            ([600, -500, 700], long * 13 / 100, (36, 32)),
                            ([260, 330, 1_000], long * 33 / 100, (36, 42)),
                            ([-120, -1_000, 260], long * 29 / 100, (34, 18)),
                            ([-60, 400, -800], long * 10 / 100, (15, 6)),
                        ],
                    );
                }
            }
        }
    }

    /// Deux antennes coudées : un long premier article, puis le fouet.
    fn antennae(&mut self, on: (usize, u8)) {
        let mut at = on;
        for (k, (way, length, radii)) in [
            ([620, 520, 700], 80, (11, 8)),
            ([420, -120, 1_000], 130, (8, 4)),
        ]
        .into_iter()
        .enumerate()
        {
            let radii = (self.radius(radii.0), self.radius(radii.1));
            let i = self.d.add(LIMB, at, way, self.mm(length), radii);
            let s = &mut self.d.segments[i];
            s.mirrored = k == 0;
            s.tissue.joint = Joint::Ball;
            (s.tissue.push.bulk, s.tissue.pull.bulk) = (FEELER_BULK, FEELER_BULK);
            at = (i, 255);
        }
    }

    /// Longueur du tronc, en % du rayon de référence.
    fn trunk_length(&self) -> i32 {
        let whole = self.trunk.iter().map(|i| self.d.segments[*i].length);
        whole.map(i32::from).sum::<i32>() * 100 / self.s.girth
    }

    /// Un bras de l'avant du corps, né en `on`, qui ne porte pas ; longueurs en % du rayon de référence,
    /// rayons en % de celui du tronc à l'avant. Rend son dernier os.
    fn reach_out(&mut self, on: (usize, u8), bones: &[([i32; 3], i32, (i32, i32))]) -> usize {
        let r = self.girth_at(self.slot(900));
        let mut at = on;
        for (k, (way, length, radii)) in bones.iter().enumerate() {
            let radii = (
                self.radius(r * radii.0 / 100),
                self.radius(r * radii.1 / 100),
            );
            let i = self.d.add(LIMB, at, *way, self.mm(*length), radii);
            let s = &mut self.d.segments[i];
            s.mirrored = k == 0;
            s.tissue.joint = [Joint::Fused, Joint::Ball, Joint::Hinge, Joint::Hinge][k];
            s.tissue.push = muscle(60, 90, 150, 60);
            s.tissue.pull = muscle(60, 90, 150, 60);
            at = (i, 255);
        }
        at.0
    }

    /// Les petits bras d'un sauteur, tenus contre le poitrail. `armed` : des bras de bête forte.
    pub(super) fn forearms(&mut self, armed: bool) {
        let on = self.slot(880);
        let r = self.girth_at(on);
        let grown = if armed { 135 } else { 100 };
        let mut at = on;
        for (k, (way, length, radii)) in [
            ([1_000, -560, 100], 66, (34, 32)),
            ([420, -1_000, -420], 78, (32, 22)),
            ([-60, -620, 1_000], 76, (21, 14)),
            ([-120, -760, 700], 30, (14, 11)),
        ]
        .into_iter()
        .enumerate()
        {
            let of = |v: i32| v * r / 100;
            let grown = if k == 0 { 100 } else { grown };
            let length = self.mm(of(length) * grown / 100);
            let radii = (
                self.radius(of(radii.0) * grown / 100),
                self.radius(of(radii.1) * grown / 100),
            );
            let i = self.d.add(LIMB, at, way, length, radii);
            let s = &mut self.d.segments[i];
            s.mirrored = k == 0;
            s.tissue.joint = [Joint::Fused, Joint::Ball, Joint::Hinge, Joint::Hinge][k];
            s.tissue.push = muscle(70, 90, 150, 60);
            s.tissue.pull = muscle(60, 90, 150, 60);
            at = (i, 255);
        }
        let long = if armed { 26 } else { 11 };
        self.d.segments[at.0].tissue.claws = Some(Claws {
            count: 3,
            length_mm: (self.s.girth * long / 100).min(255) as u8,
            width_mm: (self.s.girth * 7 / 100).max(2) as u8,
            curve: 130,
        });
    }
}

struct Plan {
    on: (usize, u8),
    /// En mm pour les directions, en millièmes du rayon de référence pour les rayons.
    bones: Vec<([i32; 3], (i32, i32))>,
}

struct Landing {
    ways: Vec<[i32; 3]>,
    foot_z: i32,
    /// De la hanche au pied, et ce qu'il en est du bâti, en millièmes.
    drop: i32,
    scale: i32,
}

impl Sketch {
    pub(super) fn breed(&self) -> Option<&'static Breed> {
        self.frame.as_ref().map(|f| f.breed)
    }
}
