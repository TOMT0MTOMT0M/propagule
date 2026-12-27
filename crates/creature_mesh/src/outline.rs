//! Le contour plein d'une bête vue de profil, tiré de sa recette seule (spec 035, règle 43).
//!
//! Les mêmes formes que la peau ([`anatomy::pieces`]), lues dans le plan de profil sur une petite grille :
//! en travers du corps, chaque forme est prise là où elle est la plus large, la copie reflétée d'un membre
//! tombe donc sur son original et ne se calcule pas. Le bord est suivi case par case, puis allégé sans
//! jamais se croiser. Aucune peau n'est construite.
//!
//! Même recette, même contour : aucun hasard, aucun fil, aucune table de hachage.

use crate::anatomy;
use crate::field::Shape;
use crate::skeleton::Skeleton;
use crate::veil;
use creature_core::tissue::{Veil, VeilKind};
use creature_core::{Recipe, SegmentKind, Side};
use fast_surface_nets::glam::{DVec2, Quat, Vec2, Vec3};
use std::ops::Range;

/// Cases dans la plus grande dimension : un pixel par case quand la bête en fait deux cents à l'écran.
const CELLS: f32 = 176.0;
/// Demi-épaisseur la plus fine, en cases : au-dessous, la grille perdrait un bout de patte.
const THIN: f32 = 0.75;
/// Écart du contour allégé au contour suivi, en cases.
const SLACK: f64 = 0.2;
/// Un îlot ou un jour plus petit que cette aire, en cases, ne se voit pas.
const SPECK: f64 = 10.0;
/// Une aile se montre levée puis couchée vers l'arrière, en radians : à plat, de profil, ce n'est qu'un trait.
const RAISE: f32 = 1.15;
const SWEEP: f32 = 0.5;
/// Cases d'un côté de la grille, au plus. Une toile bien plus large que le corps n'y tient pas.
const SIDE: usize = 1_024;
/// Loin de toute forme.
const FAR: f32 = 1.0e6;

/// Ce qu'on montre d'un corps à voiles.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Veils {
    /// Les os seuls : une aile est une main ouverte.
    Bare,
    /// Avec la toile, les nageoires et les palmures ; sans elles si elles font plus de cinq fois le corps.
    Drawn,
}

/// Un contour plein. En mètres : `x` vers l'avant, la tête est donc du côté des `x` positifs ; `y` vers le
/// haut, 0 au sol ; `x` = 0 sous le milieu de la masse.
#[derive(Clone, Debug, PartialEq)]
pub struct Outline {
    /// Des boucles fermées, sans répéter le premier point. Sens direct : un bord de la bête ; sens
    /// contraire : un jour au travers, entre deux pattes.
    pub rings: Vec<Vec<[f32; 2]>>,
    /// Le plein, jours retirés : rangs dans [`Outline::rings`] mises bout à bout.
    pub triangles: Vec<[u32; 3]>,
    /// Hauteur du corps debout et sa longueur, sans aile ni voile.
    pub height: f32,
    pub length: f32,
}

/// Le contour de cette bête, tête vers les `x` positifs. Sans boucle si rien ne se dessine.
pub fn outline(recipe: &Recipe, veils: Veils) -> Outline {
    let mut skeleton = Skeleton::of(recipe);
    let wings = raise_wings(recipe, &mut skeleton);
    let origin = under(&skeleton);
    let place = |p: Vec3| Vec2::new(p.z, p.y) - origin;

    let mut coarse = Bounds::default();
    for bone in &skeleton.bones {
        coarse.add(place(bone.head), bone.radius_head);
        coarse.add(place(bone.tail), bone.radius_tail);
    }
    let step = (coarse.extent() / CELLS).max(1e-4);
    let thin = THIN * step;

    let pieces = anatomy::pieces(&skeleton, 0.5 * step);
    let drawn = |bone: usize| skeleton.bones[bone].side == Side::Original;
    let twin = |shape: &Shape| !drawn(shape.bone) || (shape.leg > 0 && shape.leg.is_multiple_of(2));
    let shapes: Vec<Flat> = (pieces.iter())
        .map(|(shape, _)| shape)
        .filter(|shape| !shape.carve && !twin(shape))
        .map(|shape| Flat::of(shape, origin, thin, step))
        .collect();
    let mut horns: Vec<[Vec2; 3]> = Vec::new();
    for horn in anatomy::horns(&skeleton).iter().filter(|h| drawn(h.bone)) {
        for pair in horn.rings.windows(2) {
            let [a, b] = [&pair[0], &pair[1]];
            for (u, v) in [(a.high, b.high), (a.wide, b.wide)] {
                let [p, q, r, s] = [a.at + u, a.at - u, b.at - v, b.at + v].map(place);
                horns.extend([[p, q, r], [p, r, s]]);
            }
        }
    }
    let mut cloth: Vec<[Vec2; 3]> = Vec::new();
    if veils == Veils::Drawn {
        let sheet = veil::sheet(recipe, &skeleton);
        let own = |i: u32| {
            let held = &sheet.weights[i as usize].bones;
            drawn(usize::from(held[0])) && drawn(usize::from(held[1]))
        };
        let faces = sheet.indices.as_chunks::<3>().0.iter();
        cloth.extend(
            (faces.filter(|t| t.iter().all(|i| own(*i))))
                .map(|t| t.map(|i| place(sheet.positions[i as usize]))),
        );
    }

    let mut bounds = coarse;
    for flat in &shapes {
        // Un raccord gonfle la peau d'un quart de sa largeur au plus.
        bounds.add(flat.bounds.low, 0.25 * flat.melt);
        bounds.add(flat.bounds.high, 0.25 * flat.melt);
    }
    for p in horns.iter().flatten() {
        bounds.add(*p, thin);
    }
    let mut spread = bounds;
    for p in cloth.iter().flatten() {
        spread.add(*p, thin);
    }
    if Plane::holds(&spread, step) {
        bounds = spread;
    } else {
        // Coupée au bord de la grille, la toile aurait un bord droit qui n'existe pas.
        cloth.clear();
    }
    let mut plane = Plane::covering(&bounds, step);

    // Le corps debout d'abord : c'est lui qu'on mesure. Les ailes et les voiles s'y ajoutent.
    let (arms, still): (Vec<&Flat>, Vec<&Flat>) =
        (shapes.iter()).partition(|flat| wings[flat.shape.bone]);
    plane.flesh(&still);
    for triangle in &horns {
        plane.sheet(triangle, thin);
    }
    let body = plane.rings();
    let size = Bounds::of(body.iter().flatten().map(|p| p.as_vec2()));
    let more = !cloth.is_empty() || !arms.is_empty();
    let rings = if more {
        plane.flesh(&arms);
        for triangle in &cloth {
            plane.sheet(triangle, thin);
        }
        plane.rings()
    } else {
        body
    };
    let rings = lighten(rings, SLACK * f64::from(step));
    Outline {
        triangles: fill(&rings),
        rings: (rings.iter())
            .map(|ring| ring.iter().map(|p| p.as_vec2().to_array()).collect())
            .collect(),
        height: size.high.y.max(0.0),
        length: (size.high.x - size.low.x).max(0.0),
    }
}

/// Lève les ailes du squelette, et dit quels os en sont. Seuls `head` et `tail` changent : ce sont les seuls
/// que lisent les formes et la toile.
fn raise_wings(recipe: &Recipe, skeleton: &mut Skeleton) -> Vec<bool> {
    let bones = &mut skeleton.bones;
    // La racine de chaque membre : le premier os porté par l'axe.
    let mut root: Vec<usize> = Vec::with_capacity(bones.len());
    for (i, bone) in bones.iter().enumerate() {
        let on = |p: &usize| bone.kind == SegmentKind::Limb && bones[*p].kind == SegmentKind::Limb;
        root.push(bone.parent.filter(on).map_or(i, |p| root[p]));
    }
    let mut sail = vec![false; bones.len()];
    let mut walks = vec![false; bones.len()];
    for (i, bone) in bones.iter().enumerate() {
        let tissue = &recipe.segments()[bone.source].tissue;
        let flight = |v: Veil| matches!(v.kind, VeilKind::Membrane | VeilKind::Plumage);
        sail[root[i]] |= bone.kind == SegmentKind::Limb && tissue.veil.is_some_and(flight);
        // Des griffes : une patte, même tendue de toile. Elle reste au sol.
        walks[root[i]] |= tissue.claws.is_some();
    }
    let wings: Vec<bool> = root.iter().map(|r| sail[*r] && !walks[*r]).collect();
    for i in (0..bones.len()).filter(|i| wings[*i]) {
        let (hinge, out) = {
            let arm = &bones[root[i]];
            // La racine passe avant ses enfants : on lit sa place d'origine, gardée par `rest_global`.
            let hinge = Vec3::from(arm.rest_global.translation);
            let way = arm.rest_global.transform_vector3(Vec3::Y);
            (hinge, if way.x < 0.0 { -1.0 } else { 1.0 })
        };
        let turn = Quat::from_rotation_x(-SWEEP) * Quat::from_rotation_z(out * RAISE);
        let bone = &mut bones[i];
        bone.head = hinge + turn * (bone.head - hinge);
        bone.tail = hinge + turn * (bone.tail - hinge);
    }
    wings
}

/// Le point du profil (avant, haut) qui devient l'origine : au sol, sous le milieu de la masse.
fn under(skeleton: &Skeleton) -> Vec2 {
    let (mut weight, mut sum) = (0.0, 0.0);
    for b in &skeleton.bones {
        let (r, s) = (b.radius_head, b.radius_tail);
        let bulk = b.length() * (r * r + r * s + s * s);
        weight += bulk;
        sum += bulk * 0.5 * (b.head.z + b.tail.z);
    }
    // Le plus bas de tous les os, et pas seulement des membres : des bras levés ne portent pas un corps
    // couché sur son ventre.
    let low = (skeleton.bones.iter())
        .map(|b| (b.head.y - b.radius_head).min(b.tail.y - b.radius_tail))
        .fold(f32::MAX, f32::min);
    Vec2::new(sum / weight.max(1e-12), low)
}

#[derive(Clone, Copy, Debug)]
struct Bounds {
    low: Vec2,
    high: Vec2,
}

impl Default for Bounds {
    fn default() -> Self {
        Self {
            low: Vec2::splat(f32::MAX),
            high: Vec2::splat(f32::MIN),
        }
    }
}

impl Bounds {
    /// Vide : une boîte nulle à l'origine.
    fn of(points: impl Iterator<Item = Vec2>) -> Self {
        let mut bounds = Self::default();
        points.for_each(|p| bounds.add(p, 0.0));
        if bounds.low.x > bounds.high.x {
            bounds = Self {
                low: Vec2::ZERO,
                high: Vec2::ZERO,
            };
        }
        bounds
    }

    fn add(&mut self, p: Vec2, radius: f32) {
        self.low = self.low.min(p - Vec2::splat(radius));
        self.high = self.high.max(p + Vec2::splat(radius));
    }

    fn extent(&self) -> f32 {
        (self.high - self.low).max_element()
    }
}

/// Une forme du corps, prête à être lue de profil.
struct Flat<'a> {
    shape: &'a Shape,
    /// Ce que retire le passage au repère du contour.
    origin: Vec2,
    floor: f32,
    /// La forme et son raccord, dans le repère du contour.
    bounds: Bounds,
    /// L'axe de profil, et la plus grande distance de cet axe à la peau.
    from: Vec2,
    run: Vec2,
    fat: f32,
    /// Largeur du raccord ; au-delà de `reach` de la peau, la forme ne change plus le contour.
    melt: f32,
    reach: f32,
    /// Couchée en travers du corps, elle se lit aussi par ses deux bouts.
    across: bool,
}

impl<'a> Flat<'a> {
    fn of(shape: &'a Shape, origin: Vec2, floor: f32, step: f32) -> Self {
        let (low, high) = shape.bounds(floor, 0.0);
        let bow = 0.15 * (shape.bend[0].length() + shape.bend[1].length());
        let melt = shape.blend.base.max(shape.blend.tip).max(0.0);
        let flat = |p: Vec3| Vec2::new(p.z, p.y);
        let mut bounds = Bounds::default();
        bounds.add(flat(low) - origin, 0.0);
        bounds.add(flat(high) - origin, 0.0);
        Self {
            shape,
            origin,
            floor,
            bounds,
            from: flat(shape.start) - origin,
            run: flat(shape.axis) * shape.length,
            fat: 0.5 * (high - low).min_element() + bow,
            melt,
            reach: melt + 5.0 * step,
            across: shape.axis.x.abs() > 0.7,
        }
    }

    /// Distance signée à la peau de cette forme, et largeur de son raccord ; `None` trop loin pour compter.
    fn sample(&self, p: Vec2) -> Option<(f32, f32)> {
        let along = (p - self.from).dot(self.run) / self.run.length_squared().max(1e-12);
        let along = along.clamp(0.0, 1.0);
        let gap = p.distance(self.from + self.run * along) - self.fat;
        if gap > self.reach {
            return None;
        }
        let read = |t: f32| {
            // En travers du corps, la coupe la plus large passe par l'axe de la forme.
            let x = self.shape.spine(t).0.x;
            let at = Vec3::new(x, p.y + self.origin.y, p.x + self.origin.x);
            let s = self.shape.sample(at, self.floor);
            (s.distance, s.blend)
        };
        let mut best = read(along);
        if self.across {
            for t in [0.0, 1.0] {
                let other = read(t);
                if other.0 < best.0 {
                    best = other;
                }
            }
        }
        Some(best)
    }
}

/// Minimum lisse, comme celui du champ ; une largeur nulle donne le minimum tout court.
fn melt(a: f32, b: f32, k: f32) -> f32 {
    if k <= 1e-6 {
        return a.min(b);
    }
    let h = (k - (a - b).abs()).max(0.0) / k;
    a.min(b) - h * h * k * 0.25
}

/// Distance signée au contour, sur une grille dont le tour est toujours dehors.
struct Plane {
    origin: Vec2,
    step: f32,
    wide: usize,
    tall: usize,
    values: Vec<f32>,
}

impl Plane {
    /// La boîte et son tour tiennent-ils dans la plus grande grille ?
    fn holds(bounds: &Bounds, step: f32) -> bool {
        bounds.extent() / step + 10.0 < SIDE as f32
    }

    fn covering(bounds: &Bounds, step: f32) -> Self {
        let pad = Vec2::splat(4.0 * step);
        // Calée sur le pas : une toile en plus ne déplace pas les cases du corps.
        let low = ((bounds.low - pad) / step).floor() * step;
        let high = bounds.high + pad;
        let count = |length: f32| ((length / step).ceil() as usize + 1).clamp(2, SIDE);
        let (wide, tall) = (count(high.x - low.x), count(high.y - low.y));
        Self {
            origin: low,
            step,
            wide,
            tall,
            values: vec![FAR; wide * tall],
        }
    }

    fn at(&self, i: usize, j: usize) -> Vec2 {
        self.origin + Vec2::new(i as f32, j as f32) * self.step
    }

    /// Les cases que touche une boîte élargie de `pad`, sans le tour de la grille.
    fn window(&self, bounds: &Bounds, pad: f32) -> [Range<usize>; 2] {
        let low = (bounds.low - self.origin - Vec2::splat(pad)) / self.step;
        let high = (bounds.high - self.origin + Vec2::splat(pad)) / self.step;
        let side = |low: f32, high: f32, count: usize| {
            let from = (low.floor().max(1.0) as usize).min(count - 1);
            let to = (high.ceil().max(0.0) as usize + 1).min(count - 1);
            from..to.max(from)
        };
        [
            side(low.x, high.x, self.wide),
            side(low.y, high.y, self.tall),
        ]
    }

    /// Ajoute de la chair. Le tronc se fond en un morceau ; chaque patte se fond dans le tronc pour son
    /// compte, jamais dans sa voisine, comme dans le champ de la peau.
    fn flesh(&mut self, shapes: &[&Flat]) {
        let mut legs: Vec<u8> = shapes.iter().map(|flat| flat.shape.leg).collect();
        legs.sort_unstable();
        legs.dedup();
        // Assez loin sous la peau pour qu'aucune forme de plus n'y change le bord.
        let deep = -2.5 * self.step;
        let mut trunk = std::mem::take(&mut self.values);
        for flat in shapes.iter().filter(|flat| flat.shape.leg == 0) {
            self.fold(&mut trunk, flat, deep);
        }
        let mut whole = trunk.clone();
        let mut own = trunk.clone();
        for leg in legs.into_iter().filter(|leg| *leg > 0) {
            let part = || shapes.iter().filter(move |flat| flat.shape.leg == leg);
            for flat in part() {
                self.fold(&mut own, flat, deep);
            }
            for flat in part() {
                let [across, up] = self.window(&flat.bounds, flat.reach);
                for j in up {
                    for i in across.clone() {
                        let k = j * self.wide + i;
                        whole[k] = whole[k].min(own[k]);
                        own[k] = trunk[k];
                    }
                }
            }
        }
        self.values = whole;
    }

    fn fold(&self, values: &mut [f32], flat: &Flat, deep: f32) {
        let [across, up] = self.window(&flat.bounds, flat.reach);
        for j in up {
            for i in across.clone() {
                let value = &mut values[j * self.wide + i];
                if *value > deep {
                    if let Some((distance, blend)) = flat.sample(self.at(i, j)) {
                        *value = melt(*value, distance, blend);
                    }
                }
            }
        }
    }

    /// Ajoute un triangle plat, épaissi de `thin` : vu par la tranche, il reste un trait.
    fn sheet(&mut self, triangle: &[Vec2; 3], thin: f32) {
        let bounds = Bounds::of(triangle.iter().copied());
        let [across, up] = self.window(&bounds, thin + 2.0 * self.step);
        for j in up {
            for i in across.clone() {
                let distance = to_triangle(self.at(i, j), triangle) - thin;
                let value = &mut self.values[j * self.wide + i];
                *value = value.min(distance);
            }
        }
    }

    /// Les bords du plein, la bête à gauche du sens de marche.
    fn rings(&self) -> Vec<Vec<DVec2>> {
        const NONE: usize = usize::MAX;
        // Une arête par case vers la droite (paire) et une vers le haut (impaire).
        let mut next = vec![NONE; 2 * self.values.len()];
        let value = |i: usize, j: usize| self.values[j * self.wide + i];
        for j in 0..self.tall - 1 {
            for i in 0..self.wide - 1 {
                // Le tour de la case dans le sens direct, depuis le coin bas arrière.
                let corners = [
                    value(i, j),
                    value(i + 1, j),
                    value(i + 1, j + 1),
                    value(i, j + 1),
                ];
                let inside = corners.map(|v| v < 0.0);
                if inside == [true; 4] || inside == [false; 4] {
                    continue;
                }
                let at = j * self.wide + i;
                let edges = [2 * at, 2 * (at + 1) + 1, 2 * (at + self.wide), 2 * at + 1];
                let leaves = |k: usize| inside[k] && !inside[(k + 1) % 4];
                let enters = |k: usize| !inside[k] && inside[(k + 1) % 4];
                let split = (0..4).filter(|k| leaves(*k)).count() == 2;
                let joined = corners.iter().sum::<f32>() < 0.0;
                for k in (0..4).filter(|k| leaves(*k)) {
                    let to = if split {
                        Some((k + if joined { 1 } else { 3 }) % 4)
                    } else {
                        (0..4).find(|e| enters(*e))
                    };
                    if let Some(to) = to {
                        next[edges[k]] = edges[to];
                    }
                }
            }
        }
        let point = |edge: usize| {
            let (i, j) = (edge / 2 % self.wide, edge / 2 / self.wide);
            let (di, dj) = if edge.is_multiple_of(2) {
                (1, 0)
            } else {
                (0, 1)
            };
            let (a, b) = (value(i, j), value(i + di, j + dj));
            // Jamais au coin d'une case : deux bords n'y partagent pas un point.
            let t = f64::from(a / (a - b)).clamp(0.05, 0.95);
            let (p, q) = (self.at(i, j).as_dvec2(), self.at(i + di, j + dj).as_dvec2());
            p.lerp(q, t)
        };
        let least = SPECK * f64::from(self.step).powi(2);
        let mut rings = Vec::new();
        for start in 0..next.len() {
            let mut ring = Vec::new();
            let mut at = start;
            while next[at] != NONE {
                ring.push(point(at));
                at = std::mem::replace(&mut next[at], NONE);
            }
            if ring.len() > 3 && area(&ring).abs() >= least {
                rings.push(ring);
            }
        }
        rings
    }
}

/// Distance d'un point à un triangle, négative dedans. Un triangle vu par la tranche n'a pas de dedans.
fn to_triangle(p: Vec2, triangle: &[Vec2; 3]) -> f32 {
    let mut nearest = f32::MAX;
    let (mut left, mut right) = (true, true);
    for k in 0..3 {
        let (a, b) = (triangle[k], triangle[(k + 1) % 3]);
        let (run, to) = (b - a, p - a);
        let t = (to.dot(run) / run.length_squared().max(1e-12)).clamp(0.0, 1.0);
        nearest = nearest.min(to.distance(run * t));
        let turn = run.perp_dot(to);
        left &= turn > 0.0;
        right &= turn < 0.0;
    }
    if left || right {
        -nearest
    } else {
        nearest
    }
}

/// Aire d'une boucle, positive dans le sens direct.
fn area(ring: &[DVec2]) -> f64 {
    let mut sum = 0.0;
    for (k, a) in ring.iter().enumerate() {
        let b = ring[(k + 1) % ring.len()];
        sum += a.perp_dot(b);
    }
    0.5 * sum
}

fn cross(a: DVec2, b: DVec2, c: DVec2) -> f64 {
    (b - a).perp_dot(c - a)
}

/// Le point est-il dans le triangle, bord compris ?
fn holds(a: DVec2, b: DVec2, c: DVec2, p: DVec2) -> bool {
    let turns = [cross(a, b, p), cross(b, c, p), cross(c, a, p)];
    turns.iter().all(|t| *t >= 0.0) || turns.iter().all(|t| *t <= 0.0)
}

fn off_segment(a: DVec2, b: DVec2, p: DVec2) -> f64 {
    let run = b - a;
    let t = ((p - a).dot(run) / run.length_squared().max(1e-18)).clamp(0.0, 1.0);
    p.distance(a + run * t)
}

/// Retire les points qui ne disent rien. Un point ne part que si tout ce qu'il a déjà remplacé reste à moins
/// de `slack` du nouveau bord, et si aucun autre point n'est dans le triangle qu'il ferme : deux bords qui ne
/// se croisaient pas ne se croisent donc jamais.
fn lighten(rings: Vec<Vec<DVec2>>, slack: f64) -> Vec<Vec<DVec2>> {
    // Les points sont arrondis d'abord : ce qu'on vérifie est ce qu'on rend.
    let rings: Vec<Vec<DVec2>> = (rings.into_iter())
        .map(|ring| ring.iter().map(|p| p.as_vec2().as_dvec2()).collect())
        .collect();
    let mut kept: Vec<Vec<usize>> = rings.iter().map(|r| (0..r.len()).collect()).collect();
    // D'abord ce qui coûte le moins : les longs bords droits gardent leurs vrais coins.
    for part in [0.15, 0.4, 0.7, 1.0] {
        let slack = slack * part;
        let mut changed = true;
        while changed {
            changed = false;
            for (r, ring) in rings.iter().enumerate() {
                let mut k = 0;
                while k < kept[r].len() && kept[r].len() > 4 {
                    let count = kept[r].len();
                    let (from, own, to) = (
                        kept[r][(k + count - 1) % count],
                        kept[r][k],
                        kept[r][(k + 1) % count],
                    );
                    let (a, b, c) = (ring[from], ring[own], ring[to]);
                    let run = (to + ring.len() - from) % ring.len();
                    let near =
                        (1..run).all(|s| off_segment(a, c, ring[(from + s) % ring.len()]) <= slack);
                    if near && is_clear(&rings, &kept, [a, b, c], [(r, from), (r, own), (r, to)]) {
                        kept[r].remove(k);
                        changed = true;
                    }
                    // Le voisin attend le tour d'après : sinon un côté se viderait avant l'autre.
                    k += 1;
                }
            }
        }
    }
    let of = |(ring, kept): (&Vec<DVec2>, &Vec<usize>)| kept.iter().map(|k| ring[*k]).collect();
    rings.iter().zip(&kept).map(of).collect()
}

/// Aucun point gardé, hors les trois sommets, n'est dans ce triangle.
fn is_clear(
    rings: &[Vec<DVec2>],
    kept: &[Vec<usize>],
    [a, b, c]: [DVec2; 3],
    own: [(usize, usize); 3],
) -> bool {
    let (low, high) = (a.min(b).min(c), a.max(b).max(c));
    for (r, ring) in kept.iter().enumerate() {
        for k in ring {
            let p = rings[r][*k];
            let boxed = p.cmpge(low).all() && p.cmple(high).all();
            if boxed && !own.contains(&(r, *k)) && holds(a, b, c, p) {
                return false;
            }
        }
    }
    true
}

/// Remplit les boucles de triangles, jours exclus, par oreilles (Meisters, « Polygons Have Ears », 1975).
fn fill(rings: &[Vec<DVec2>]) -> Vec<[u32; 3]> {
    let points: Vec<DVec2> = rings.iter().flatten().copied().collect();
    let mut starts = Vec::with_capacity(rings.len());
    let mut count = 0;
    for ring in rings {
        starts.push(count);
        count += ring.len();
    }
    let areas: Vec<f64> = rings.iter().map(|r| area(r)).collect();
    // Chaque jour va au plus petit bord qui l'entoure.
    let mut holes: Vec<Vec<usize>> = vec![Vec::new(); rings.len()];
    for h in (0..rings.len()).filter(|r| areas[*r] < 0.0) {
        let around = (0..rings.len())
            .filter(|r| areas[*r] > 0.0 && surrounds(&rings[*r], rings[h][0]))
            .min_by(|a, b| areas[*a].total_cmp(&areas[*b]));
        if let Some(around) = around {
            holes[around].push(h);
        }
    }
    let span = |r: usize| starts[r]..starts[r] + rings[r].len();
    let mut out = Vec::new();
    for r in (0..rings.len()).filter(|r| areas[*r] > 0.0) {
        let mut line: Vec<usize> = span(r).collect();
        let mut waiting: Vec<Vec<usize>> = holes[r].iter().map(|h| span(*h).collect()).collect();
        while let Some((hole, on, from)) = bridge(&points, &line, &waiting) {
            let hole = waiting.remove(hole);
            let mut tour: Vec<usize> = line[..=on].to_vec();
            tour.extend((0..=hole.len()).map(|k| hole[(from + k) % hole.len()]));
            tour.extend(&line[on..]);
            line = tour;
        }
        clip(&points, line, &mut out);
    }
    out
}

fn surrounds(ring: &[DVec2], p: DVec2) -> bool {
    let mut inside = false;
    for (k, a) in ring.iter().enumerate() {
        let b = ring[(k + 1) % ring.len()];
        if (a.y > p.y) != (b.y > p.y) && p.x < a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x) {
            inside = !inside;
        }
    }
    inside
}

/// Le plus court pont entre le bord et un jour, qui ne traverse rien : rang du jour, rang sur le bord, rang
/// sur le jour. `None` quand il n'y a plus de jour.
fn bridge(points: &[DVec2], line: &[usize], holes: &[Vec<usize>]) -> Option<(usize, usize, usize)> {
    let mut best = None;
    let mut least = f64::MAX;
    for (h, hole) in holes.iter().enumerate() {
        for from in 0..hole.len() {
            for on in 0..line.len() {
                let away = points[hole[from]].distance_squared(points[line[on]]);
                if away >= least {
                    continue;
                }
                let faces = |ring: &[usize], k: usize, to: usize| {
                    let count = ring.len();
                    let (before, after) = (ring[(k + count - 1) % count], ring[(k + 1) % count]);
                    is_between(points, [before, ring[k], after], to)
                };
                let open = faces(line, on, hole[from]) && faces(hole, from, line[on]);
                let ends = [hole[from], line[on]];
                let mut rings = std::iter::once(line).chain(holes.iter().map(Vec::as_slice));
                if open && rings.all(|ring| !is_cut(points, ring, ends)) {
                    least = away;
                    best = Some((h, on, from));
                }
            }
        }
    }
    best
}

/// `to` est-il du côté du plein, vu du sommet `corner[1]` ?
fn is_between(points: &[DVec2], corner: [usize; 3], to: usize) -> bool {
    let [a, b, c] = corner.map(|i| points[i]);
    let p = points[to];
    let (after, before) = (cross(b, c, p) > 0.0, cross(b, p, a) > 0.0);
    if cross(a, b, c) > 0.0 {
        after && before
    } else {
        after || before
    }
}

/// Un côté de cette boucle traverse-t-il ce segment ?
fn is_cut(points: &[DVec2], ring: &[usize], ends: [usize; 2]) -> bool {
    let [p, q] = ends.map(|i| points[i]);
    (0..ring.len()).any(|k| {
        let side = [ring[k], ring[(k + 1) % ring.len()]];
        let [a, b] = side.map(|i| points[i]);
        let shared = side.iter().any(|i| ends.contains(i));
        !shared
            && (cross(a, b, p) >= 0.0) != (cross(a, b, q) >= 0.0)
            && (cross(p, q, a) >= 0.0) != (cross(p, q, b) >= 0.0)
    })
}

/// Découpe une boucle dans le sens direct, une oreille après l'autre.
fn clip(points: &[DVec2], mut line: Vec<usize>, out: &mut Vec<[u32; 3]>) {
    let mut at = 0;
    // Tours sans oreille trouvée : passé un tour entier, on prend la moins mauvaise, pour toujours finir.
    let mut idle = 0;
    while line.len() > 2 {
        let count = line.len();
        let k = at % count;
        let ids = [
            line[(k + count - 1) % count],
            line[k],
            line[(k + 1) % count],
        ];
        let [a, b, c] = ids.map(|i| points[i]);
        let turn = cross(a, b, c);
        let flat = turn.abs() <= 1e-14;
        let ear = turn > 0.0
            && !(line.iter()).any(|i| {
                let p = points[*i];
                !ids.contains(i) && holds(a, b, c, p)
            });
        if !(flat || ear || idle > count) {
            at = k + 1;
            idle += 1;
            continue;
        }
        if turn > 1e-14 {
            out.push(ids.map(|i| i as u32));
        }
        line.remove(k);
        // La voisine d'après d'abord : sans cela, toutes les oreilles partiraient du même sommet.
        at = if k + 1 < line.len() { k + 1 } else { 0 };
        idle = 0;
    }
}
