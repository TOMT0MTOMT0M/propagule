//! Niveaux de détail d'une peau : des listes de triangles plus courtes sur les MÊMES sommets.
//!
//! Une arête après l'autre, un sommet s'efface sur son voisin, le moins cher d'abord, au sens de
//! l'erreur quadratique de Garland et Heckbert (« Surface Simplification Using Quadric Error
//! Metrics », 1997). Rien n'est déplacé ni ajouté : positions, poids et robe restent ceux de la peau
//! entière, et la carte graphique ne reçoit que des index en plus. meshoptimizer procède de même ;
//! ce fichier n'en reprend que l'idée.
//!
//! Ce qui tient à chaque niveau :
//! - un bord ouvert (paupière) reste un bord : ses sommets ne glissent que le long de lui ;
//! - la peau d'un os ne disparaît jamais, et la couture entre deux os reste entre ces deux os ;
//! - aucune face ne se retourne ni ne se dédouble.
//!
//! Même peau, même résultat : aucun hasard, aucune table de hachage. Les effacements se suivent sur un
//! seul fil ; seuls les premiers avis et le relevé d'un niveau, où chaque sommet est indépendant, se
//! partagent entre plusieurs, et leur nombre ne change pas un bit.

use crate::coat::{Coat, Dressed};
use crate::field::WORKERS;
use crate::mesher::Stop;
use crate::refine::by_slices;
use crate::skin::SkinWeights;
use fast_surface_nets::glam::{DVec3, Quat, Vec3};
use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Chaque niveau vise la moitié des triangles du précédent.
const LEVELS: usize = 5;
/// Un niveau qui n'enlève pas au moins cette part de triangles ne vaut pas sa mémoire.
const LEAST_CUT: f32 = 0.2;
/// Poids d'un mètre d'écart de teinte, face à un mètre d'écart de forme.
const TINT: f64 = 0.3;
/// Aucun effacement au-delà de ce coût, en mètres, ou de cette part du corps s'il est grand : une peau qui n'a plus rien de moins cher à
/// donner s'arrête là, au lieu de perdre un doigt.
const DEAREST: f64 = 0.05;
const DEAREST_SHARE: f64 = 0.02;
/// Un bord ouvert se garde comme un pli vif : poids de ses plans, face à ceux de la peau.
const RIM: f64 = 10.0;
/// Cosinus sous lequel une face a trop tourné.
const TURNED: f32 = 0.25;
/// Pli de chaque articulation dans les poses d'essai, en radians.
const BEND: f32 = 0.5;
/// Le repos et quatre poses.
const POSES: usize = 5;
/// Tours entre deux lectures de l'arrêt.
const TURNS: usize = 256;

/// Une peau allégée. Écarts en mètres : le pire sommet de la peau entière face à la peau allégée.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Level {
    /// Triangles, dans le même sens que `CreatureMesh::indices` et sur les mêmes sommets.
    pub indices: Vec<u32>,
    /// Écart de forme au repos.
    pub gap: f32,
    /// Le pire écart de forme dans les poses d'essai, toutes articulations pliées de [`BEND`].
    pub posed: f32,
    /// Écart de teinte du motif, de 0 à 1, fois la distance au sommet gardé le plus proche.
    pub tint: f32,
    /// Ce que Godot compare au pixel (clé de `lods`) : le pire des trois, strictement croissant
    /// d'un niveau au suivant.
    pub reach: f32,
}

/// Les niveaux d'une peau, du plus fin au plus grossier ; il en manque si `stop` est levé.
pub(crate) fn levels(skin: &Dressed, stop: &Stop) -> Vec<Level> {
    levels_on(skin, stop, WORKERS)
}

/// [`levels`], sur `workers` fils.
fn levels_on(skin: &Dressed, stop: &Stop, workers: usize) -> Vec<Level> {
    let mut cut = Cut::new(skin, stop, workers);
    let full = skin.mesh.indices.len() / 3;
    let mut last = (full, 0.0f32);
    let mut out = Vec::new();
    for k in 1..=LEVELS {
        cut.down_to(full >> k);
        if stop.raised() {
            break;
        }
        if cut.count as f32 > last.0 as f32 * (1.0 - LEAST_CUT) {
            break;
        }
        let mut level = cut.measure(workers);
        // Le prix est une moyenne sur les plans : un sommet peut avoir perdu plus. Un niveau qui
        // s'écarte vraiment trop ne sert pas, ni les suivants, faits de lui.
        let shape = level.gap.max(level.posed);
        if f64::from(shape) > cut.dearest || !level.tint.is_finite() {
            break;
        }
        let worst = shape.max(level.tint);
        level.reach = worst.max(last.1 * 1.001).max(1e-6);
        last = (cut.count, level.reach);
        out.push(level);
    }
    out
}

impl Dressed {
    /// La même peau, avec ses niveaux de détail : la dernière étape, visage posé.
    pub fn levelled(mut self) -> Self {
        self.levels = levels(&self, &Stop::default());
        self
    }

    /// [`Dressed::levelled`], qui rend `None` peu après que `stop` est levé.
    pub fn levelled_until(mut self, stop: &Stop) -> Option<Self> {
        self.levels = levels(&self, stop);
        (!stop.raised()).then_some(self)
    }
}

/// La peau entière au repos, puis dans quatre poses qui plient toutes les articulations. Un sommet
/// ne s'efface que s'il manque peu dans toutes : c'est ce qui tient les coudes et les genoux.
fn poses(skin: &Dressed) -> [Vec<Vec3>; POSES] {
    let skeleton = &skin.mesh.skeleton;
    let bends = [(Vec3::X, 0), (Vec3::X, 1), (Vec3::Z, 0), (Vec3::Z, 1)];
    std::array::from_fn(|pose| {
        let Some((axis, odd)) = pose.checked_sub(1).map(|k| bends[k]) else {
            return skin.mesh.positions.clone();
        };
        let turn = |i| if i % 2 == odd { BEND } else { -BEND };
        let turned: Vec<Quat> = (0..skeleton.bones.len())
            .map(|i| Quat::from_axis_angle(axis, turn(i)))
            .collect();
        skin.mesh.deform(&skeleton.skinning_matrices(&turned))
    })
}

/// Somme de carrés de distances à des plans, pondérée par leur aire.
#[derive(Clone, Copy, Default)]
struct Quadric {
    /// `xx, xy, xz, yy, yz, zz` de la forme quadratique, puis sa partie linéaire et sa constante.
    square: [f64; 6],
    line: DVec3,
    rest: f64,
    weight: f64,
}

impl Quadric {
    fn plane(normal: DVec3, point: DVec3, weight: f64) -> Self {
        let (n, d) = (normal, -normal.dot(point));
        Self {
            square: [
                n.x * n.x,
                n.x * n.y,
                n.x * n.z,
                n.y * n.y,
                n.y * n.z,
                n.z * n.z,
            ]
            .map(|v| v * weight),
            line: n * (d * weight),
            rest: d * d * weight,
            weight,
        }
    }

    fn add(&mut self, other: &Self) {
        for (a, b) in self.square.iter_mut().zip(other.square) {
            *a += b;
        }
        self.line += other.line;
        self.rest += other.rest;
        self.weight += other.weight;
    }

    /// Somme pondérée des carrés de distances de `p` aux plans.
    fn at(&self, p: DVec3) -> f64 {
        let [xx, xy, xz, yy, yz, zz] = self.square;
        let square = p.x * (xx * p.x + 2.0 * (xy * p.y + xz * p.z))
            + p.y * (yy * p.y + 2.0 * yz * p.z)
            + zz * p.z * p.z;
        square + 2.0 * self.line.dot(p) + self.rest
    }
}

/// Le voisinage d'un sommet dans la peau en cours.
struct Ring {
    /// Chaque voisin, et combien de faces portent l'arête : 2, ou 1 sur un bord.
    near: Vec<(u32, u32)>,
    /// Os dominants du sommet et de ses voisins.
    bones: Vec<u16>,
}

impl Ring {
    fn rim(&self) -> usize {
        self.near.iter().filter(|(_, n)| *n == 1).count()
    }

    fn faces_with(&self, v: u32) -> Option<u32> {
        self.near.iter().find(|(j, _)| *j == v).map(|(_, n)| *n)
    }
}

/// Un effacement candidat : coût, sommet, voisin qui le remplace, et l'âge de l'avis.
type Wish = Reverse<(u64, u32, u32, u32)>;

struct Cut<'a> {
    /// La peau dans chaque pose ; la première est le repos.
    poses: [Vec<Vec3>; POSES],
    normals: &'a [Vec3],
    weights: &'a [SkinWeights],
    coat: &'a [Coat],
    /// Faces de la peau entière, réécrites à mesure ; `None` une fois effacées.
    faces: Vec<Option<[u32; 3]>>,
    count: usize,
    /// Faces autour de chaque sommet.
    around: Vec<Vec<u32>>,
    /// Une par pose.
    quadrics: Vec<[Quadric; POSES]>,
    /// Écart de teinte déjà porté par chaque sommet gardé, en mètres.
    debt: Vec<f64>,
    /// Le sommet qui remplace chacun ; lui-même s'il est gardé.
    heir: Vec<u32>,
    /// Écart le plus grand admis, en mètres.
    dearest: f64,
    stop: &'a Stop,
    age: Vec<u32>,
    wishes: BinaryHeap<Wish>,
}

impl<'a> Cut<'a> {
    fn new(skin: &'a Dressed, stop: &'a Stop, workers: usize) -> Self {
        let mesh = &skin.mesh;
        let count = mesh.positions.len();
        let faces: Vec<Option<[u32; 3]>> = (mesh.indices.as_chunks::<3>().0.iter())
            .map(|t| (t[0] != t[1] && t[1] != t[2] && t[2] != t[0]).then_some(*t))
            .collect();
        let mut around = vec![Vec::new(); count];
        for (f, t) in faces.iter().enumerate() {
            for v in t.iter().flatten() {
                around[*v as usize].push(f as u32);
            }
        }
        let low = mesh.positions.iter().fold(Vec3::MAX, |a, p| a.min(*p));
        let high = mesh.positions.iter().fold(Vec3::MIN, |a, p| a.max(*p));
        let size = f64::from((high - low).max_element());
        let mut cut = Self {
            poses: poses(skin),
            normals: &mesh.normals,
            weights: &mesh.weights,
            coat: &skin.coat,
            count: faces.iter().flatten().count(),
            faces,
            around,
            quadrics: vec![[Quadric::default(); POSES]; count],
            debt: vec![0.0; count],
            heir: (0..count as u32).collect(),
            dearest: DEAREST.max(size * DEAREST_SHARE),
            stop,
            age: vec![0; count],
            wishes: BinaryHeap::with_capacity(count * 2),
        };
        cut.weigh();
        let mut first = vec![None; count];
        by_slices(&mut first, 1, workers, |start, slice| {
            for (k, best) in slice.iter_mut().enumerate() {
                if cut.halted(k) {
                    return;
                }
                *best = cut.best((start + k) as u32);
            }
        });
        // Rangés dans l'ordre des sommets, comme sur un seul fil.
        for (v, best) in first.into_iter().enumerate() {
            cut.note(v as u32, best);
        }
        cut
    }

    /// L'arrêt, lu un tour sur [`TURNS`].
    fn halted(&self, turn: usize) -> bool {
        turn.is_multiple_of(TURNS) && self.stop.raised()
    }

    fn point(&self, v: u32) -> Vec3 {
        self.poses[0][v as usize]
    }

    fn weigh(&mut self) {
        for (k, points) in self.poses.iter().enumerate() {
            if self.stop.raised() {
                return;
            }
            for t in self.faces.iter().flatten() {
                let [a, b, c] = t.map(|v| points[v as usize].as_dvec3());
                let area = (b - a).cross(c - a);
                let size = area.length();
                if size <= 0.0 {
                    continue;
                }
                let plane = Quadric::plane(area / size, a, size);
                t.iter()
                    .for_each(|v| self.quadrics[*v as usize][k].add(&plane));
            }
        }
        // Une arête de bord tient la peau dans le plan dressé sur elle.
        for v in 0..self.normals.len() as u32 {
            for (other, _) in self.ring(v).near.iter().filter(|(_, n)| *n == 1) {
                let (a, b) = (self.point(v).as_dvec3(), self.point(*other).as_dvec3());
                let up = self.normals[v as usize].as_dvec3();
                let side = (b - a).cross(up).normalize_or_zero();
                let plane = Quadric::plane(side, a, (b - a).length_squared() * RIM);
                self.quadrics[v as usize][0].add(&plane);
            }
        }
    }

    fn ring(&self, v: u32) -> Ring {
        let mut ring = Ring {
            near: Vec::with_capacity(16),
            bones: Vec::with_capacity(4),
        };
        let main = |v: u32| self.weights[v as usize].bones[0];
        ring.bones.push(main(v));
        for f in &self.around[v as usize] {
            for j in self.faces[*f as usize].iter().flatten() {
                if *j == v {
                    continue;
                }
                if let Some(known) = ring.near.iter_mut().find(|(k, _)| k == j) {
                    known.1 += 1;
                    continue;
                }
                ring.near.push((*j, 1));
                if !ring.bones.contains(&main(*j)) {
                    ring.bones.push(main(*j));
                }
            }
        }
        ring
    }

    /// Écart de teinte si `b` remplace `a`, en mètres : la différence, fois le trajet.
    fn drift(&self, a: u32, b: u32) -> f64 {
        let tone = |v: u32| self.coat[v as usize].pattern;
        let way = self.point(a).distance(self.point(b));
        f64::from((tone(a) - tone(b)).abs() * way) * TINT
    }

    /// Ce que coûte `b` à la place de `a`, en mètres carrés : la pire des poses, et la teinte.
    fn price(&self, a: u32, b: u32) -> f64 {
        let (from, to) = (&self.quadrics[a as usize], &self.quadrics[b as usize]);
        let shape = (0..POSES)
            .map(|k| {
                let there = self.poses[k][b as usize].as_dvec3();
                let sum = from[k].at(there) + to[k].at(there);
                sum.max(0.0) / (from[k].weight + to[k].weight).max(1e-30)
            })
            .fold(0.0, f64::max);
        let drift = self.debt[a as usize] + self.drift(a, b);
        shape + drift * drift
    }

    /// `b` peut-il remplacer `a` sans déchirer, retourner ni dédoubler la peau ?
    fn allowed(&self, a: u32, b: u32, ring: &Ring) -> bool {
        let other = self.ring(b);
        // Chaque os garde sa peau, et chaque couture reste entre les mêmes os.
        if other.bones[0] != ring.bones[0] || ring.bones.iter().any(|k| !other.bones.contains(k)) {
            return false;
        }
        // Les seuls voisins communs sont les bouts des faces qui s'effacent.
        let shared = (ring.near.iter())
            .filter(|(j, _)| other.faces_with(*j).is_some())
            .count();
        if ring.faces_with(b) != Some(shared as u32) {
            return false;
        }
        let kept = self.around[a as usize]
            .iter()
            .filter_map(|f| self.faces[*f as usize])
            .filter(|t| !t.contains(&b));
        let mut some = false;
        for old in kept {
            some = true;
            let new = old.map(|v| if v == a { b } else { v });
            let twin = (self.around[b as usize].iter())
                .filter_map(|f| self.faces[*f as usize])
                .any(|t| new.iter().all(|v| t.contains(v)));
            if twin {
                return false;
            }
            let area = |t: [u32; 3]| {
                let [p, q, r] = t.map(|v| self.point(v));
                (q - p).cross(r - p)
            };
            let (was, is) = (area(old), area(new));
            if is.dot(was) <= TURNED * is.length() * was.length() {
                return false;
            }
            // De proche en proche, une face pourrait tourner : la peau entière dit le bon côté.
            let out: Vec3 = new.iter().map(|v| self.normals[*v as usize]).sum();
            if is.dot(out) <= 0.0 {
                return false;
            }
        }
        some
    }

    /// Un avis neuf sur `v`, qui périme les précédents.
    fn wish(&mut self, v: u32) {
        let best = self.best(v);
        self.note(v, best);
    }

    fn note(&mut self, v: u32, best: Option<(u64, u32)>) {
        self.age[v as usize] += 1;
        if let Some((cost, b)) = best {
            self.wishes
                .push(Reverse((cost, v, b, self.age[v as usize])));
        }
    }

    /// Le meilleur voisin où effacer `v`, s'il y en a un, et son coût.
    fn best(&self, v: u32) -> Option<(u64, u32)> {
        let ring = self.ring(v);
        let rim = ring.rim();
        // Un pli où trois faces partagent une arête, ou un coin de bord : on n'y touche pas.
        if ring.near.is_empty() || ring.near.iter().any(|(_, n)| *n > 2) || !matches!(rim, 0 | 2) {
            return None;
        }
        let mut open: Vec<(u64, u32)> = (ring.near.iter())
            .filter(|(_, n)| rim == 0 || *n == 1)
            // Positif : l'ordre des bits est celui des nombres.
            .map(|(b, _)| (self.price(v, *b), *b))
            .filter(|(price, _)| *price <= self.dearest * self.dearest)
            .map(|(price, b)| (price.to_bits(), b))
            .collect();
        open.sort_unstable();
        open.into_iter().find(|(_, b)| self.allowed(v, *b, &ring))
    }

    fn down_to(&mut self, target: usize) {
        let mut turn = 0;
        while self.count > target && !self.halted(turn) {
            turn += 1;
            let Some(Reverse((_, a, b, age))) = self.wishes.pop() else {
                return;
            };
            if self.age[a as usize] != age || self.heir[a as usize] != a {
                continue;
            }
            // Le tour de `b` a pu changer depuis.
            if self.allowed(a, b, &self.ring(a)) {
                self.collapse(a, b);
            } else {
                self.wish(a);
            }
        }
    }

    fn collapse(&mut self, a: u32, b: u32) {
        self.debt[b as usize] =
            (self.debt[b as usize]).max(self.debt[a as usize] + self.drift(a, b));
        let given = self.quadrics[a as usize];
        for (kept, more) in self.quadrics[b as usize].iter_mut().zip(&given) {
            kept.add(more);
        }
        self.heir[a as usize] = b;
        for f in std::mem::take(&mut self.around[a as usize]) {
            let Some(t) = self.faces[f as usize] else {
                continue;
            };
            if t.contains(&b) {
                self.faces[f as usize] = None;
                self.count -= 1;
                for v in t {
                    self.around[v as usize].retain(|k| *k != f);
                }
            } else {
                self.faces[f as usize] = Some(t.map(|v| if v == a { b } else { v }));
                self.around[b as usize].push(f);
            }
        }
        self.wish(b);
        for (v, _) in self.ring(b).near {
            self.wish(v);
        }
    }

    /// Relève le niveau en cours. Chaque sommet se compare aux faces proches de celui qui le
    /// remplace, jamais à toute la peau : l'écart rendu est exact ou trop grand.
    fn measure(&self, workers: usize) -> Level {
        let mut parts = vec![Level::default(); workers];
        by_slices(&mut parts, 1, workers, |worker, part| {
            part[0] = self.worst((worker..self.heir.len()).step_by(workers));
        });
        // Des maximums : ni l'ordre ni le partage n'y changent rien.
        let whole = Level {
            indices: self.faces.iter().flatten().flatten().copied().collect(),
            ..Level::default()
        };
        parts.iter().fold(whole, |level, part| Level {
            gap: level.gap.max(part.gap),
            posed: level.posed.max(part.posed),
            tint: level.tint.max(part.tint),
            ..level
        })
    }

    /// Les pires écarts de ces sommets, sans les triangles.
    fn worst(&self, vertices: impl Iterator<Item = usize>) -> Level {
        let mut level = Level::default();
        let mut near: Vec<u32> = Vec::new();
        for i in vertices {
            let mut heir = self.heir[i];
            if heir as usize == i {
                continue;
            }
            while self.heir[heir as usize] != heir {
                heir = self.heir[heir as usize];
            }
            near.clear();
            near.extend(&self.around[heir as usize]);
            for (j, _) in self.ring(heir).near {
                near.extend(&self.around[j as usize]);
            }
            near.sort_unstable();
            near.dedup();
            // La face la plus proche dans une pose : l'écart, ses sommets, leurs parts.
            let landed = |points: &[Vec3]| {
                let p = points[i];
                let faces = near.iter().filter_map(|f| self.faces[*f as usize]);
                let reached = faces.map(|t| {
                    let corners = t.map(|v| points[v as usize]);
                    let share = nearest(p, corners);
                    (blend(share, corners).distance(p), t, share)
                });
                (reached.filter(|r| r.0.is_finite())).min_by(|x, y| x.0.total_cmp(&y.0))
            };
            for points in &self.poses[1..] {
                level.posed = level
                    .posed
                    .max(landed(points).map_or(f32::INFINITY, |l| l.0));
            }
            // Aucune face où retomber : un écart qu'on ne sait pas dire.
            let Some((gap, t, share)) = landed(&self.poses[0]) else {
                level.gap = f32::INFINITY;
                continue;
            };
            level.gap = level.gap.max(gap);
            let tone: f32 = (t.iter().zip(share))
                .map(|(v, k)| self.coat[*v as usize].pattern * k)
                .sum();
            let p = self.point(i as u32);
            let way = (t.iter().map(|v| self.point(*v).distance(p))).fold(f32::MAX, f32::min);
            let tint = (tone - self.coat[i].pattern).abs() * way;
            level.tint = level.tint.max(tint);
        }
        level
    }
}

fn blend(share: [f32; 3], [a, b, c]: [Vec3; 3]) -> Vec3 {
    a * share[0] + b * share[1] + c * share[2]
}

/// Parts des trois sommets au point du triangle le plus proche de `p`, par régions (Ericson,
/// « Real-Time Collision Detection », 5.1.5).
fn nearest(p: Vec3, [a, b, c]: [Vec3; 3]) -> [f32; 3] {
    let (ab, ac) = (b - a, c - a);
    let (d1, d2) = (ab.dot(p - a), ac.dot(p - a));
    if d1 <= 0.0 && d2 <= 0.0 {
        return [1.0, 0.0, 0.0];
    }
    let (d3, d4) = (ab.dot(p - b), ac.dot(p - b));
    if d3 >= 0.0 && d4 <= d3 {
        return [0.0, 1.0, 0.0];
    }
    let (d5, d6) = (ab.dot(p - c), ac.dot(p - c));
    if d6 >= 0.0 && d5 <= d6 {
        return [0.0, 0.0, 1.0];
    }
    let on_ab = d1 * d4 - d3 * d2;
    if on_ab <= 0.0 && d1 >= 0.0 && d3 <= 0.0 {
        let t = (d1 / (d1 - d3)).clamp(0.0, 1.0);
        return [1.0 - t, t, 0.0];
    }
    let on_ac = d5 * d2 - d1 * d6;
    if on_ac <= 0.0 && d2 >= 0.0 && d6 <= 0.0 {
        let t = (d2 / (d2 - d6)).clamp(0.0, 1.0);
        return [1.0 - t, 0.0, t];
    }
    let on_bc = d3 * d6 - d5 * d4;
    if on_bc <= 0.0 && d4 >= d3 && d5 >= d6 {
        let t = ((d4 - d3) / ((d4 - d3) + (d5 - d6))).clamp(0.0, 1.0);
        return [0.0, 1.0 - t, t];
    }
    let whole = on_ab + on_ac + on_bc;
    // Un triangle plat, sans dedans.
    if whole <= 0.0 {
        return [1.0, 0.0, 0.0];
    }
    let (v, w) = (on_ac / whole, on_ab / whole);
    // Sur un triangle presque plat, l'arrondi peut sortir du triangle.
    let v = v.clamp(0.0, 1.0);
    let w = w.clamp(0.0, 1.0 - v);
    [1.0 - v - w, v, w]
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{build, dress, families, Pattern, Quality};

    #[test]
    fn levels_ignore_the_number_of_workers() {
        let pattern = Pattern {
            feed: 0.037,
            kill: 0.0605,
            axis: 1.7,
            steps: 101,
            seed: 9,
        };
        for recipe in families::all().unwrap() {
            let skin = dress(build(&recipe, Quality::Preview).unwrap(), &pattern);
            // `Debug` écrit chaque flottant sans perte.
            let told = |workers| format!("{:?}", levels_on(&skin, &Stop::default(), workers));
            let alone = told(1);
            assert!(alone.contains("indices"));
            assert!([2, 3, 4, 7].iter().all(|n| told(*n) == alone));
        }
    }
}
