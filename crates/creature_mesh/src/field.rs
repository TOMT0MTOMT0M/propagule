//! Champ implicite : des formes allongées à section variable, réunies par une union lisse.
//!
//! Les formes sont pliées une à une dans l'accumulateur, des os vers les détails. La largeur du
//! raccord dépend de la position le long de la forme : large là où un membre sort du corps,
//! étroite vers son bout. Une patte fond donc dans le tronc, mais un pied qui frôle la queue n'y
//! laisse qu'un sillon adouci, sans pli franc.

use fast_surface_nets::glam::Vec3;

/// Valeur d'un point de grille loin de toute forme.
const FAR: f32 = 1.0e6;
/// Marge sur la pente du champ : la section variable le rend un peu plus raide qu'une distance.
const STEEPNESS: f32 = 1.5;
/// Côté des blocs de calcul de la grille, en points.
const BLOCK: usize = 4;
/// Fils de calcul.
pub(crate) const WORKERS: usize = 4;
/// Côté des cases de l'index de formes, en pas de grille.
const CELL: f32 = 6.0;

/// Section d'une forme à l'un de ses bouts, en multiples du rayon.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Section {
    /// Demi-axe latéral.
    pub width: f32,
    /// Demi-axe vertical (avant-arrière pour un membre vertical).
    pub height: f32,
    /// Arête étroite du côté « haut ».
    pub ridge: f32,
    /// Renflement large du côté « bas » ; négatif, il creuse.
    pub belly: f32,
}

impl Section {
    pub const ROUND: Self = Self {
        width: 1.0,
        height: 1.0,
        ridge: 0.0,
        belly: 0.0,
    };

    pub(crate) fn mix(&self, other: &Self, t: f32) -> Self {
        let mix = |a: f32, b: f32| a + (b - a) * t;
        Self {
            width: mix(self.width, other.width),
            height: mix(self.height, other.height),
            ridge: mix(self.ridge, other.ridge),
            belly: mix(self.belly, other.belly),
        }
    }
}

/// Renflement local le long d'une forme, en multiples du rayon.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Muscle {
    /// Centre et demi-portée, en fraction de la longueur.
    pub at: f32,
    pub reach: f32,
    /// Hauteur tout autour, puis en plus du côté haut (avant) et du côté bas (arrière).
    pub around: f32,
    pub front: f32,
    pub back: f32,
}

impl Muscle {
    /// D'un renflement à l'autre. Un muscle absent prend la place de celui qui le remplace.
    pub(crate) fn mix(&self, other: &Self, t: f32) -> Self {
        let (a, b) = match (self.reach > 0.0, other.reach > 0.0) {
            (true, false) => (self, self),
            (false, true) => (other, other),
            _ => (self, other),
        };
        let mix = |a: f32, b: f32| a + (b - a) * t;
        Self {
            at: mix(a.at, b.at),
            reach: mix(a.reach, b.reach),
            around: mix(self.around, other.around),
            front: mix(self.front, other.front),
            back: mix(self.back, other.back),
        }
    }
}

/// Largeur du raccord avec ce qui est déjà là : `base` jusqu'à `from` mètres du départ de la
/// forme, puis descente jusqu'à `tip` à `to` mètres.
#[derive(Clone, Copy, Debug)]
pub struct Blend {
    pub base: f32,
    pub tip: f32,
    pub from: f32,
    pub to: f32,
}

impl Blend {
    pub fn constant(k: f32) -> Self {
        Self {
            base: k,
            tip: k,
            from: 0.0,
            to: 1.0,
        }
    }

    pub(crate) fn mix(&self, other: &Self, t: f32) -> Self {
        let mix = |a: f32, b: f32| a + (b - a) * t;
        Self {
            base: mix(self.base, other.base),
            tip: mix(self.tip, other.tip),
            from: mix(self.from, other.from),
            to: mix(self.to, other.to),
        }
    }

    fn at(&self, s: f32) -> f32 {
        self.base + (self.tip - self.base) * smoothstep((s - self.from) / (self.to - self.from))
    }

    fn max(&self) -> f32 {
        self.base.max(self.tip)
    }
}

pub(crate) fn smoothstep(t: f32) -> f32 {
    let t = t.clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Une forme : une sphère qui glisse le long d'un axe légèrement courbe, avec rayon et section
/// variables.
#[derive(Clone, Copy, Debug)]
pub struct Shape {
    /// Os qui entraîne cette forme.
    pub bone: usize,
    pub start: Vec3,
    pub axis: Vec3,
    pub length: f32,
    /// Direction « haut » de la section, perpendiculaire à l'axe.
    pub up: Vec3,
    pub radius_a: f32,
    pub radius_b: f32,
    /// Écart des tangentes de l'axe et du rayon à la ligne droite, aux deux bouts (Hermite).
    pub bend: [Vec3; 2],
    pub swell: [f32; 2],
    pub sections: [Section; 2],
    pub muscles: [Muscle; 3],
    pub blend: Blend,
}

/// Ce que vaut une forme en un point.
#[derive(Clone, Copy, Debug)]
pub struct Sample {
    pub distance: f32,
    pub blend: f32,
    pub radius: f32,
}

impl Shape {
    pub fn cone(bone: usize, a: Vec3, b: Vec3, radii: (f32, f32), up: Vec3, k: f32) -> Self {
        let length = a.distance(b).max(1e-5);
        let axis = (b - a).try_normalize().unwrap_or(Vec3::Z);
        let up = (up - axis * up.dot(axis))
            .try_normalize()
            .unwrap_or_else(|| axis.any_orthonormal_vector());
        Self {
            bone,
            start: a,
            axis,
            length,
            up,
            radius_a: radii.0,
            radius_b: radii.1,
            bend: [Vec3::ZERO; 2],
            swell: [0.0; 2],
            sections: [Section::ROUND; 2],
            muscles: [Muscle::default(); 3],
            blend: Blend::constant(k),
        }
    }

    pub fn end(&self) -> Vec3 {
        self.start + self.axis * self.length
    }

    /// Centre et rayon de la sphère à la fraction `t` de l'axe.
    pub fn spine(&self, t: f32) -> (Vec3, f32) {
        let u = 1.0 - t;
        let (h0, h1) = (t * u * u, -t * t * u);
        (
            self.start + self.axis * (t * self.length) + self.bend[0] * h0 + self.bend[1] * h1,
            self.radius_a
                + (self.radius_b - self.radius_a) * t
                + self.swell[0] * h0
                + self.swell[1] * h1,
        )
    }

    /// Distance signée approchée. `floor` est le rayon minimal, pour que la grille voie les
    /// formes plus fines qu'elle.
    ///
    /// La position `s` le long de l'axe minimise `|p - c(s)| - r(s)`. Pour une capsule conique,
    /// c'est `s = y + x · g / √(1 - g²)`, avec `x` et `y` les coordonnées radiale et axiale de `p`
    /// et `g` la conicité. L'axe et le rayon étant courbes, on part de `s = y` et on corrige deux
    /// fois avec la pente et la tangente locales : deux os qui se prolongent partagent les deux,
    /// leur jonction ne marque donc pas la peau. Si la conicité moyenne atteint 1, la grosse
    /// sphère contient toute la forme.
    pub fn sample(&self, p: Vec3, floor: f32) -> Sample {
        let q = p - self.start;
        let taper = self.radius_b - self.radius_a;
        let y = q.dot(self.axis);
        let s = if taper.abs() < self.length {
            let radial = q - self.axis * y;
            let inverse = 1.0 / self.length;
            let mut s = y.clamp(0.0, self.length);
            for _ in 0..2 {
                let t = s * inverse;
                let u = 1.0 - t;
                let (h0, h1) = (t * u * u, -t * t * u);
                let (d0, d1) = (u * (1.0 - 3.0 * t), t * (3.0 * t - 2.0));
                let out = radial - self.bend[0] * h0 - self.bend[1] * h1;
                let turn = (self.bend[0] * d0 + self.bend[1] * d1) * inverse;
                let slope =
                    ((taper + self.swell[0] * d0 + self.swell[1] * d1) * inverse).clamp(-0.9, 0.9);
                s = (y + out.dot(turn) + out.length() * slope / (1.0 - slope * slope).sqrt())
                    .clamp(0.0, self.length);
            }
            s
        } else if taper > 0.0 {
            self.length
        } else {
            0.0
        };
        let t = s / self.length;
        let (centre, radius) = self.spine(t);
        let v = p - centre;
        let reach = v.length();
        let n = v / reach.max(1e-9);
        let high = n.dot(self.up);
        let along = n.dot(self.axis);
        let side2 = (1.0 - high * high - along * along).max(0.0);

        let section = self.sections[0].mix(&self.sections[1], smoothstep(t));
        let mut size = 1.0
            / (side2 / (section.width * section.width)
                + high * high / (section.height * section.height)
                + along * along)
                .sqrt();
        let (front, back) = (high.max(0.0), (-high).max(0.0));
        let crest = front * front * front;
        size += section.ridge * crest * crest * crest + section.belly * back * back;
        for m in &self.muscles {
            if m.reach > 0.0 {
                let h = 1.0 - ((t - m.at) / m.reach).powi(2);
                if h > 0.0 {
                    size += h * h * (m.around + m.front * front * front + m.back * back * back);
                }
            }
        }
        let radius = (radius * size).max(floor);
        Sample {
            distance: reach - radius,
            blend: self.blend.at(s),
            radius,
        }
    }

    /// Boîte englobante, prudente.
    pub fn bounds(&self, floor: f32, pad: f32) -> (Vec3, Vec3) {
        let [a, b] = &self.sections;
        let size = (a.width.max(b.width))
            .max(a.height.max(b.height))
            .max(a.height + a.ridge)
            .max(b.height + b.ridge)
            .max(a.height + a.belly)
            .max(b.height + b.belly)
            .max(1.0);
        let mut lo = Vec3::splat(f32::MAX);
        let mut hi = Vec3::splat(f32::MIN);
        const STEPS: usize = 8;
        for i in 0..=STEPS {
            let t = i as f32 / STEPS as f32;
            let (centre, radius) = self.spine(t);
            let bulge: f32 = self
                .muscles
                .iter()
                .filter(|m| m.reach > 0.0)
                .map(|m| {
                    let near = ((t - m.at).abs() - 0.5 / STEPS as f32).max(0.0) / m.reach;
                    let h = (1.0 - near * near).max(0.0);
                    h * h * (m.around + m.front.max(m.back)).max(0.0)
                })
                .sum();
            let r = Vec3::splat((radius * (size + bulge)).max(floor) + pad);
            lo = lo.min(centre - r);
            hi = hi.max(centre + r);
        }
        (lo, hi)
    }

    pub fn mean_radius(&self) -> f32 {
        (self.radius_a + self.radius_b) * 0.5
    }
}

/// Minimum lisse polynomial : égal à `min` dès que `|a - b| >= k`, plus bas de `k / 4` au plus.
fn smooth_min(a: f32, b: f32, k: f32) -> f32 {
    let h = (k - (a - b).abs()).max(0.0) / k;
    a.min(b) - h * h * k * 0.25
}

fn overlap((lo_a, hi_a): (Vec3, Vec3), (lo_b, hi_b): (Vec3, Vec3)) -> bool {
    lo_a.cmple(hi_b).all() && lo_b.cmple(hi_a).all()
}

/// Une forme, ou deux formes jumelles de part et d'autre du plan de symétrie. Les jumelles sont
/// réunies entre elles d'abord : le résultat reste exactement symétrique.
#[derive(Clone, Copy, Debug)]
struct Group {
    first: usize,
    twin: Option<usize>,
    lo: Vec3,
    hi: Vec3,
    /// Au-delà de cette distance, le groupe ne change plus la peau.
    reach: f32,
}

impl Group {
    /// Distance minorée à la boîte du groupe, négative dedans.
    fn gap(&self, p: Vec3) -> f32 {
        (self.lo - p).max(p - self.hi).max_element()
    }
}

#[derive(Clone, Debug)]
pub struct Field {
    pub shapes: Vec<Shape>,
    /// Rayon minimal de toute forme.
    pub floor: f32,
    groups: Vec<Group>,
}

impl Field {
    /// Chaque entrée est une forme et son éventuelle jumelle. L'ordre compte : une forme se
    /// raccorde à celles qui la précèdent.
    pub fn new(pieces: &[(Shape, Option<Shape>)], floor: f32) -> Self {
        let mut shapes = Vec::new();
        let mut groups = Vec::new();
        for (shape, twin) in pieces {
            let first = shapes.len();
            let (mut lo, mut hi) = shape.bounds(floor, 0.0);
            shapes.push(*shape);
            if let Some(twin) = twin {
                let (a, b) = twin.bounds(floor, 0.0);
                (lo, hi) = (lo.min(a), hi.max(b));
                shapes.push(*twin);
            }
            groups.push(Group {
                first,
                twin: twin.map(|_| first + 1),
                lo,
                hi,
                reach: shape.blend.max(),
            });
        }
        // Un raccord de largeur k a besoin de connaître ses voisines jusqu'à 1,25 k de leur peau.
        let widths: Vec<f32> = groups.iter().map(|g| g.reach).collect();
        let boxes: Vec<_> = groups.iter().map(|g| (g.lo, g.hi)).collect();
        for (i, group) in groups.iter_mut().enumerate() {
            let widest = widths[i..]
                .iter()
                .zip(&boxes[i..])
                .filter(|(k, (lo, hi))| {
                    let pad = Vec3::splat(1.25 * **k);
                    overlap(boxes[i], (*lo - pad, *hi + pad))
                })
                .fold(widths[i], |m, (k, _)| m.max(*k));
            group.reach = 1.25 * widest;
        }
        Self {
            shapes,
            floor,
            groups,
        }
    }

    fn group_sample(&self, group: &Group, p: Vec3) -> (f32, f32) {
        let a = self.shapes[group.first].sample(p, self.floor);
        match group.twin {
            Some(twin) => {
                let b = self.shapes[twin].sample(p, self.floor);
                // Moyenne pondérée vers la plus proche, symétrique.
                let k = if a.distance < b.distance {
                    a.blend
                } else {
                    b.blend
                };
                let narrow = a.blend.min(b.blend);
                (smooth_min(a.distance, b.distance, narrow), k)
            }
            None => (a.distance, a.blend),
        }
    }

    fn fold(&self, groups: impl Iterator<Item = usize>, p: Vec3) -> f32 {
        groups.fold(FAR, |value, g| {
            let group = &self.groups[g];
            if group.gap(p) > group.reach + value.max(0.0) {
                return value;
            }
            let (d, k) = self.group_sample(group, p);
            smooth_min(value, d, k)
        })
    }

    /// Valeur du champ en un point, toutes formes comprises.
    pub fn value(&self, p: Vec3) -> f32 {
        self.fold(0..self.groups.len(), p)
    }

    pub fn bounds(&self) -> (Vec3, Vec3) {
        let start = (Vec3::splat(f32::MAX), Vec3::splat(f32::MIN));
        self.groups.iter().fold(start, |(lo, hi), g| {
            // Un raccord gonfle la peau d'au plus k/4, et reach vaut 1,25 k.
            let pad = Vec3::splat(g.reach * 0.2);
            (lo.min(g.lo - pad), hi.max(g.hi + pad))
        })
    }

    /// Aire approchée de la peau, recouvrements compris.
    pub fn skin_area(&self) -> f32 {
        let area = |s: &Shape| {
            let (ra, rb) = (s.radius_a.max(self.floor), s.radius_b.max(self.floor));
            std::f32::consts::PI * ((ra + rb) * s.length + 2.0 * rb * rb)
        };
        self.shapes.iter().map(area).sum()
    }

    /// Échantillonne le champ sur une grille, par blocs. Une lecture au centre dit si la peau peut
    /// traverser le bloc ; sinon tout le bloc reçoit cette valeur, dont seul le signe compte.
    pub fn sample(&self, grid: &Grid) -> Vec<f32> {
        let mut values = vec![FAR; grid.len()];
        let layer = grid.size[0] as usize * grid.size[1] as usize * BLOCK;
        let slabs: Vec<_> = values.chunks_mut(layer).enumerate().collect();
        // Tranches réparties en alternance : les fils ont à peu près autant de peau chacun.
        let mut shares: Vec<Vec<_>> = (0..WORKERS).map(|_| Vec::new()).collect();
        for (i, slab) in slabs {
            shares[i % WORKERS].push((i * BLOCK, slab));
        }
        std::thread::scope(|scope| {
            for share in shares {
                scope.spawn(move || {
                    for (z, slab) in share {
                        self.sample_slab(grid, z, slab);
                    }
                });
            }
        });
        values
    }

    fn sample_slab(&self, grid: &Grid, z0: usize, slab: &mut [f32]) {
        let [width, height] = [grid.size[0] as usize, grid.size[1] as usize];
        let depth = slab.len() / (width * height);
        let half = grid.step * (BLOCK - 1) as f32 * 0.5;
        let radius = half * 3f32.sqrt() * STEEPNESS;
        // Les huit coins de toute cellule traversée par la peau doivent être justes.
        let band = radius + grid.step * 3f32.sqrt() * STEEPNESS;
        let mut near: Vec<usize> = Vec::new();
        for y0 in (0..height).step_by(BLOCK) {
            for x0 in (0..width).step_by(BLOCK) {
                let centre = grid.point([x0, y0, z0]) + Vec3::splat(half);
                near.clear();
                let mut middle = FAR;
                for (g, group) in self.groups.iter().enumerate() {
                    if group.gap(centre) > group.reach + band {
                        continue;
                    }
                    let (d, k) = self.group_sample(group, centre);
                    if d < group.reach + 2.0 * band {
                        near.push(g);
                    }
                    middle = smooth_min(middle, d, k);
                }
                let crossed = middle.abs() < band;
                for z in 0..depth {
                    for y in y0..(y0 + BLOCK).min(height) {
                        let row = (z * height + y) * width;
                        for x in x0..(x0 + BLOCK).min(width) {
                            slab[row + x] = if crossed {
                                self.fold(near.iter().copied(), grid.point([x, y, z0 + z]))
                            } else {
                                middle
                            };
                        }
                    }
                }
            }
        }
    }

    /// Index des formes utiles près de chaque point de l'espace.
    pub fn index(&self, grid: &Grid) -> FieldIndex<'_> {
        let cell = grid.step * CELL;
        let size = grid.size.map(|s| ((s as f32) / CELL).ceil() as usize + 1);
        let mut cells = vec![Vec::new(); size.iter().product()];
        let radius = cell * 0.5 * 3f32.sqrt() * STEEPNESS;
        for (g, group) in self.groups.iter().enumerate() {
            let pad = Vec3::splat(group.reach + grid.step * 2.0);
            let index = |p: Vec3| -> [usize; 3] {
                let c = ((p - grid.origin) / cell).max(Vec3::ZERO).to_array();
                std::array::from_fn(|a| (c[a] as usize).min(size[a] - 1))
            };
            let (from, to) = (index(group.lo - pad), index(group.hi + pad));
            for z in from[2]..=to[2] {
                for y in from[1]..=to[1] {
                    for x in from[0]..=to[0] {
                        let at = Vec3::new(x as f32, y as f32, z as f32) + Vec3::splat(0.5);
                        let (d, _) = self.group_sample(group, grid.origin + at * cell);
                        if d < radius + pad.x {
                            cells[(z * size[1] + y) * size[0] + x].push(g as u16);
                        }
                    }
                }
            }
        }
        FieldIndex {
            field: self,
            origin: grid.origin,
            cell,
            size,
            cells,
        }
    }
}

/// Accès rapide au champ en un point quelconque proche de la peau.
pub struct FieldIndex<'a> {
    pub field: &'a Field,
    origin: Vec3,
    cell: f32,
    size: [usize; 3],
    cells: Vec<Vec<u16>>,
}

impl FieldIndex<'_> {
    fn near(&self, p: Vec3) -> &[u16] {
        let c = ((p - self.origin) / self.cell).max(Vec3::ZERO).to_array();
        let [x, y, z]: [usize; 3] = std::array::from_fn(|a| (c[a] as usize).min(self.size[a] - 1));
        &self.cells[(z * self.size[1] + y) * self.size[0] + x]
    }

    /// Valeur et gradient, par quatre lectures en tétraèdre à la distance `h`.
    pub fn value_and_gradient(&self, p: Vec3, h: f32) -> (f32, Vec3) {
        const CORNERS: [Vec3; 4] = [
            Vec3::new(1.0, -1.0, -1.0),
            Vec3::new(-1.0, -1.0, 1.0),
            Vec3::new(-1.0, 1.0, -1.0),
            Vec3::new(1.0, 1.0, 1.0),
        ];
        let near = self.near(p);
        let mut value = 0.0;
        let mut gradient = Vec3::ZERO;
        for corner in CORNERS {
            let v = self
                .field
                .fold(near.iter().map(|g| usize::from(*g)), p + corner * h);
            value += v * 0.25;
            gradient += corner * v;
        }
        (value, gradient / (4.0 * h))
    }

    /// Appelle `f(forme, échantillon)` pour chaque forme utile près de `p`.
    pub fn for_each_shape(&self, p: Vec3, mut f: impl FnMut(&Shape, Sample)) {
        for g in self.near(p) {
            let group = &self.field.groups[usize::from(*g)];
            for i in std::iter::once(group.first).chain(group.twin) {
                let shape = &self.field.shapes[i];
                f(shape, shape.sample(p, self.field.floor));
            }
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Grid {
    pub origin: Vec3,
    pub step: f32,
    pub size: [u32; 3],
}

impl Grid {
    /// Grille couvrant la boîte avec deux points de marge de chaque côté, pour fermer la peau.
    pub fn covering((lo, hi): (Vec3, Vec3), step: f32) -> Self {
        let cells = (hi - lo) / step;
        Self {
            origin: lo - Vec3::splat(2.0 * step),
            step,
            size: cells.to_array().map(|c| c.ceil() as u32 + 5),
        }
    }

    pub fn len(&self) -> usize {
        self.size.iter().map(|s| *s as usize).product()
    }

    pub fn is_empty(&self) -> bool {
        self.len() == 0
    }

    fn point(&self, index: [usize; 3]) -> Vec3 {
        self.origin + Vec3::from(index.map(|c| c as f32)) * self.step
    }
}
