//! Les têtes sans fenêtre : profil, trois-quarts et face, avec ce que le shader peint par-dessus.
//!
//! `cargo run --release -p creature_mesh --example heads_board -- <dossier> <source> [numéros...]`
//!
//! `<source>` : `types` (chaque type de chaque famille, sur un même cou), un dossier de recettes, ou un bâti
//! (`loper`), et ses numéros de graine. Écrit `<nom>.ppm` par bête, trois vues de front, et dit combien de
//! triangles porte la tête à chaque niveau de détail.

use creature_core::{decode, Recipe, SplitMix64};
use creature_mesh::glam::Vec3;
use creature_mesh::heads::{Face, Form};
use creature_mesh::species::{species_of, Climate, Habitat, Reference};
use creature_mesh::{
    build, build_with_head, dress, families, mammals, CreatureMesh, Dressed, HeadKind, Pattern,
    Quality,
};
use std::error::Error;
use std::path::Path;

/// Côté d'une vue, en pixels, et finesse du calcul.
const SIDE: usize = 380;
const FINE: usize = 2;
const QUIET: Pattern = Pattern {
    feed: 0.03,
    kill: 0.06,
    axis: 1.0,
    steps: 1,
    seed: 1,
};

type Beast = (String, CreatureMesh);

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [folder, source, only @ ..] = args.as_slice() else {
        return Err("usage: heads_board <folder> <types|recipes|breed> [numbers...]".into());
    };
    std::fs::create_dir_all(folder)?;
    for (name, mesh) in beasts(source, only)? {
        let bones = head_bones(&mesh);
        let kind = mesh.skeleton.head.map(|f| (f.kind, f.form, f.mould));
        let dressed = dress(mesh, &QUIET).levelled();
        let on_head = |indices: &[u32]| {
            let own =
                |i: &u32| bones.contains(&usize::from(dressed.mesh.weights[*i as usize].bones[0]));
            indices.chunks(3).filter(|t| t.iter().all(own)).count()
        };
        let full = (
            on_head(&dressed.mesh.indices),
            dressed.mesh.indices.len() / 3,
        );
        let levels: Vec<usize> = dressed.levels.iter().map(|l| on_head(&l.indices)).collect();
        let whole: Vec<usize> = (dressed.levels.iter())
            .map(|l| l.indices.len() / 3)
            .collect();
        let eye = dressed.eyes.first().map_or(0.0, |e| 2000.0 * e.radius);
        println!(
            "{name}\t{kind:?}\t{}\t{}\t{levels:?}\t{whole:?}\teye {eye:.0} mm",
            full.0, full.1
        );
        write(
            &Path::new(folder).join(format!("{name}.ppm")),
            &dressed,
            &bones,
        )?;
    }
    Ok(())
}

fn beasts(source: &str, only: &[String]) -> Result<Vec<Beast>, Box<dyn Error>> {
    let kept = |name: &str| only.is_empty() || only.iter().any(|o| o == name);
    if source == "types" {
        let mut all = Vec::new();
        for kind in HeadKind::ALL {
            for hooked in [false, true] {
                if hooked && !matches!(kind, HeadKind::Short | HeadKind::Beak) {
                    continue;
                }
                for mould in 0..Face::typed(kind, hooked, 0).types() {
                    let face = Face::typed(kind, hooked, mould);
                    let mesh = build_with_head(&mammals::bust()?, face, Quality::Baked)?;
                    let diet = if hooked { "-carne" } else { "" };
                    all.push((format!("{kind:?}{diet}-{mould}"), mesh));
                }
            }
        }
        return Ok(all);
    }
    let mut recipes: Vec<(String, Recipe)> = Vec::new();
    if Path::new(source).is_dir() {
        for entry in std::fs::read_dir(source)? {
            let path = entry?.path();
            let name = path
                .file_stem()
                .unwrap_or_default()
                .to_string_lossy()
                .to_string();
            if path.extension().is_some_and(|e| e == "recipe") && kept(&name) {
                recipes.push((name, decode(&std::fs::read(&path)?)?));
            }
        }
    } else {
        let player = Reference::of(&families::fan_wing()?);
        for number in only {
            let seed = number.parse()?;
            let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
            if let Some(s) = species_of(source, seed, None, climate, 0, &player) {
                recipes.push((format!("{source}-{number}"), s.recipe));
            }
        }
    }
    recipes.sort_by(|a, b| a.0.cmp(&b.0));
    let made = recipes.into_iter();
    made.map(|(name, recipe)| Ok((name, build(&recipe, Quality::Baked)?)))
        .collect()
}

/// L'os du crâne et ce qui le prolonge.
fn head_bones(mesh: &CreatureMesh) -> Vec<usize> {
    let bones = &mesh.skeleton.bones;
    let axis = |i: &usize| bones[*i].kind == creature_core::SegmentKind::Axis;
    let rank = |i: &usize| bones[*i].tail.z + 0.5 * bones[*i].tail.y;
    let tip = (0..bones.len())
        .filter(axis)
        .max_by(|a, b| rank(a).total_cmp(&rank(b)))
        .unwrap_or(0);
    let trunk = (mesh.skeleton.head).is_some_and(|f| f.form == Form::Trunk);
    let up = |i: usize| bones[i].parent;
    let crown = up(tip).and_then(up).filter(|_| trunk).unwrap_or(tip);
    let mut kept = vec![crown];
    for (i, bone) in bones.iter().enumerate() {
        if bone.parent.is_some_and(|p| kept.contains(&p)) {
            kept.push(i);
        }
    }
    kept
}

fn write(path: &Path, dressed: &Dressed, bones: &[usize]) -> std::io::Result<()> {
    let mesh = &dressed.mesh;
    let head = &mesh.skeleton.bones[bones[0]];
    let own = |i: usize| bones.contains(&usize::from(mesh.weights[i].bones[0]));
    let (mut lo, mut hi) = (head.head, head.head);
    for i in (0..mesh.positions.len()).filter(|i| own(*i)) {
        (lo, hi) = (lo.min(mesh.positions[i]), hi.max(mesh.positions[i]));
    }
    let middle = 0.5 * (lo + hi);
    let reach = 0.56 * (hi - lo).max_element();
    let views = [
        Vec3::new(1.0, 0.08, 0.0),
        Vec3::new(0.72, 0.2, 0.68),
        Vec3::new(0.0, 0.05, 1.0),
    ];
    let mut out = format!("P6\n{} {SIDE}\n255\n", 3 * SIDE).into_bytes();
    let shots = views.map(|eye| shoot(dressed, middle, reach, eye.normalize()));
    for y in 0..SIDE {
        for shot in &shots {
            out.extend(shot[y * SIDE..(y + 1) * SIDE].iter().flatten());
        }
    }
    std::fs::write(path, out)
}

/// Une vue à plat : soleil haut de côté, ciel, et l'ombre des creux lue sur la profondeur.
fn shoot(dressed: &Dressed, middle: Vec3, reach: f32, eye: Vec3) -> Vec<[u8; 3]> {
    let n = SIDE * FINE;
    let right = Vec3::Y.cross(eye).normalize();
    let up = eye.cross(right);
    let scale = 0.5 * n as f32 / reach;
    let mut depth = vec![f32::MIN; n * n];
    let mut hits = vec![(Vec3::ZERO, Vec3::ZERO, 0u8); n * n];
    let mut draw = |t: [Vec3; 3], normals: [Vec3; 3], what: u8| {
        let p = t.map(|v| {
            let v = v - middle;
            let half = 0.5 * n as f32;
            (
                half + v.dot(right) * scale,
                half - v.dot(up) * scale,
                v.dot(eye),
            )
        });
        let low = |f: fn(&(f32, f32, f32)) -> f32| p.iter().map(f).fold(f32::MAX, f32::min);
        let top = |f: fn(&(f32, f32, f32)) -> f32| p.iter().map(f).fold(f32::MIN, f32::max);
        let area = (p[1].0 - p[0].0) * (p[2].1 - p[0].1) - (p[2].0 - p[0].0) * (p[1].1 - p[0].1);
        if area.abs() < 1e-9 || top(|p| p.0) < 0.0 || top(|p| p.1) < 0.0 {
            return;
        }
        let range = |lo: f32, hi: f32| lo.max(0.0) as usize..=(hi.max(0.0) as usize).min(n - 1);
        for y in range(low(|p| p.1), top(|p| p.1)) {
            for x in range(low(|p| p.0), top(|p| p.0)) {
                let (fx, fy) = (x as f32 + 0.5, y as f32 + 0.5);
                let w = |a: usize, b: usize| {
                    ((p[b].0 - p[a].0) * (fy - p[a].1) - (fx - p[a].0) * (p[b].1 - p[a].1)) / area
                };
                let w = [w(1, 2), w(2, 0), w(0, 1)];
                if w.iter().any(|w| *w < -1e-4) {
                    continue;
                }
                let z: f32 = (0..3).map(|k| w[k] * p[k].2).sum();
                if z > depth[y * n + x] {
                    depth[y * n + x] = z;
                    let mix = |v: [Vec3; 3]| v[0] * w[0] + v[1] * w[1] + v[2] * w[2];
                    hits[y * n + x] = (mix(t), mix(normals), what);
                }
            }
        }
    };
    let mesh = &dressed.mesh;
    for t in mesh.indices.chunks(3) {
        let at = |v: &[Vec3]| std::array::from_fn(|k| v[t[k] as usize]);
        draw(at(&mesh.positions), at(&mesh.normals), 1);
    }
    for eye in &dressed.eyes {
        globe(eye.center, eye.radius, &mut draw);
    }
    let sun = (right * -0.45 + Vec3::Y * 0.8 + eye * 0.45).normalize();
    let shade = |i: usize| -> [f32; 3] {
        let (at, normal, what) = hits[i];
        if what == 0 {
            return [0.93, 0.92, 0.89];
        }
        let normal = normal.normalize_or(eye);
        let light = 0.95 * normal.dot(sun).max(0.0) + 0.3 + 0.16 * normal.y;
        let (x, y) = (i % n, i / n);
        let mut hidden = 0.0;
        for (k, wide) in [(0, 4), (1, 8), (2, 14)] {
            for (dx, dy) in [
                (1i64, 0i64),
                (-1, 0),
                (0, 1),
                (0, -1),
                (1, 1),
                (-1, -1),
                (1, -1),
                (-1, 1),
            ] {
                let (u, v) = (x as i64 + dx * wide, y as i64 + dy * wide);
                if u >= 0 && v >= 0 && u < n as i64 && v < n as i64 {
                    let rise =
                        (depth[v as usize * n + u as usize] - depth[i]) * scale / wide as f32;
                    hidden += (rise - 0.3).clamp(0.0, 1.0) / (24.0 + k as f32);
                }
            }
        }
        let light = light * (1.0 - 0.75 * hidden);
        if what == 2 {
            return [
                0.10 + 0.3 * light.powi(8),
                0.07 + 0.3 * light.powi(8),
                0.05 + 0.3 * light.powi(8),
            ];
        }
        let paint = 1.0 - 0.8 * painted(dressed, at);
        [0.72, 0.58, 0.44].map(|c| c * light * paint)
    };
    (0..SIDE * SIDE)
        .map(|i| {
            let (x, y) = (i % SIDE * FINE, i / SIDE * FINE);
            let mut sum = [0.0; 3];
            for k in 0..FINE * FINE {
                let c = shade((y + k / FINE) * n + x + k % FINE);
                (0..3).for_each(|j| sum[j] += c[j] / (FINE * FINE) as f32);
            }
            sum.map(|c| (255.0 * c.clamp(0.0, 1.0).powf(0.85)) as u8)
        })
        .collect()
}

/// La fente et les narines que `skin_pixel.gdshaderinc` peint sur la peau.
fn painted(dressed: &Dressed, at: Vec3) -> f32 {
    let [front, high, long, slope] = dressed.mouth;
    let mut dark = 0.0f32;
    if long > 0.0 {
        let back = front - at.z;
        let line = high + slope * back;
        let d = (at.y - line) / (long * 0.022);
        let t = ((back / long - 0.86) / 0.14).clamp(0.0, 1.0);
        // Sur une tête sculptée, la ligne s'arrête à une demi-longueur devant la lèvre.
        let ahead = ((back / long + 0.55) / 0.15).clamp(0.0, 1.0);
        dark =
            (-d * d).exp() * (1.0 - t * t * (3.0 - 2.0 * t)) * ahead * ahead * (3.0 - 2.0 * ahead);
    }
    let [x, y, z, r] = dressed.nostril;
    if r > 0.0 {
        let v = (Vec3::new(at.x.abs(), at.y, at.z) - Vec3::new(x, y, z)) / r;
        let t = (((v * Vec3::new(1.0, 1.35, 0.8)).length() - 0.55) / 0.45).clamp(0.0, 1.0);
        dark = dark.max(1.0 - t * t * (3.0 - 2.0 * t));
    }
    dark
}

fn globe(center: Vec3, radius: f32, draw: &mut impl FnMut([Vec3; 3], [Vec3; 3], u8)) {
    use std::f32::consts::{PI, TAU};
    let (rows, turns) = (12, 20);
    let way = |i: usize, k: usize| {
        let (high, wide) = (PI * i as f32 / rows as f32).sin_cos();
        let (sin, cos) = (TAU * k as f32 / turns as f32).sin_cos();
        Vec3::new(high * cos, wide, high * sin)
    };
    for i in 0..rows {
        for k in 0..turns {
            let q = [way(i, k), way(i, k + 1), way(i + 1, k), way(i + 1, k + 1)];
            for t in [[q[0], q[1], q[2]], [q[1], q[3], q[2]]] {
                draw(t.map(|w| center + w * radius), t, 2);
            }
        }
    }
}
