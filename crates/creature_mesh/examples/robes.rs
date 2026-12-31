//! Planche des robes, sans Godot : le motif cuit et ses teintes sur le corps au repos, de profil.
//!
//! `cargo run --release -p creature_mesh --example robes -- <image.ppm> <première graine> <combien>` : des
//! espèces tirées, un milieu après l'autre. `… -- <image.ppm> motifs <graine>` : tous les motifs sur un
//! même corps. Ni poil, ni écailles, ni ombre portée : seulement où va quelle couleur.

use creature_core::SplitMix64;
use creature_mesh::glam::Vec3;
use creature_mesh::markings::Marks;
use creature_mesh::robe::Robe;
use creature_mesh::species::{species, Climate, Habitat, Reference, Species};
use creature_mesh::{build, families, grow_marked, Dressed, Pattern, Quality, Stop};
use std::error::Error;

const CELL: [usize; 2] = [600, 400];
const ACROSS: usize = 4;

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let player = Reference::of(&families::fan_wing()?);
    let drawn = |seed: u64| {
        let habitat = Habitat::from_code((seed % 13) as u8)?;
        let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
        species(seed, climate, (seed / 13 % 3) as i32 - 1, &player)
    };
    let (path, shown): (&str, Vec<(Species, Marks)>) = match args[..] {
        [path, "motifs", seed] => {
            let one = drawn(seed.parse()?).ok_or("aucun corps pour cette graine")?;
            let own = Robe::of(&one).marks.scale_pm;
            // Les huit motifs, puis ce qui les accompagne : chaussettes et raie, face et anneaux.
            let codes = (1..=8).chain([1 | 2 << 4 | 8 << 4, 1 | 4 << 4 | 1 << 4]);
            let marks = codes.map(|code: u32| Marks::from_code(code | own << 8));
            (path, marks.map(|m| (one.clone(), m)).collect())
        }
        [path, first, count] => {
            let first: u64 = first.parse()?;
            let all = (first..first + count.parse::<u64>()?).filter_map(drawn);
            (path, all.map(|s| (s.clone(), Robe::of(&s).marks)).collect())
        }
        _ => {
            return Err("robes <image.ppm> <graine> <combien> | <image.ppm> motifs <graine>".into())
        }
    };
    let rows = shown.len().div_ceil(ACROSS);
    let wide = CELL[0] * ACROSS;
    let mut image = vec![[176u8, 178, 172]; wide * CELL[1] * rows];
    for (k, (s, marks)) in shown.iter().enumerate() {
        let robe = Robe::of(s);
        println!(
            "{k:>2} graine {} {} {} {} {:.0} kg : {:?} fond {:?} marque {:?} ventre {:?} œil {:?}",
            s.seed,
            s.breed,
            s.climate.habitat.name(),
            s.cover.name(),
            s.mass_g as f32 / 1_000.0,
            marks,
            s.hide.base,
            s.hide.accent,
            s.belly,
            robe.eye.iris
        );
        let pattern = Pattern {
            feed: s.hide.feed_ppm as f32 * 1e-6,
            kill: s.hide.kill_ppm as f32 * 1e-6,
            axis: s.hide.axis_pm as f32 * 1e-3,
            steps: 3_000,
            seed: s.hide.seed.into(),
        };
        let mesh = build(&s.recipe, Quality::Baked)?;
        let start = std::time::Instant::now();
        let body = grow_marked(mesh, &pattern, *marks, &Stop::default()).ok_or("arrêté")?;
        println!("   peau en {} ms", start.elapsed().as_millis());
        let corner = [k % ACROSS * CELL[0], k / ACROSS * CELL[1]];
        stand(&body.wear(s.recipe.parts()), s, &robe, |x, y, color| {
            image[(corner[1] + y) * wide + corner[0] + x] = color;
        });
    }
    let mut bytes = format!("P6 {wide} {} 255\n", CELL[1] * rows).into_bytes();
    bytes.extend(image.iter().flatten());
    std::fs::write(path, bytes)?;
    Ok(())
}

/// Le corps de profil, la tête à gauche, éclairé d'en haut.
fn stand(body: &Dressed, s: &Species, robe: &Robe, mut touch: impl FnMut(usize, usize, [u8; 3])) {
    let points = &body.mesh.positions;
    let (mut low, mut high) = (Vec3::MAX, Vec3::MIN);
    for p in points {
        (low, high) = (low.min(*p), high.max(*p));
    }
    let size = high - low;
    let fit = ((CELL[0] - 30) as f32 / size.z).min((CELL[1] - 30) as f32 / size.y);
    let left = (CELL[0] as f32 - size.z * fit) * 0.5;
    let place = |p: Vec3| {
        let (x, y) = ((high.z - p.z) * fit + left, (high.y - p.y) * fit + 15.0);
        Vec3::new(x, y, p.x)
    };
    let linear = |c: [u8; 3]| Vec3::from(c.map(|v| (f32::from(v) / 255.0).powf(2.2)));
    let (base, mark) = (linear(s.hide.base), linear(s.hide.accent));
    let belly = linear(s.belly);
    let step = |low: f32, high: f32, v: f32| {
        let t = ((v - low) / (high - low)).clamp(0.0, 1.0);
        t * t * (3.0 - 2.0 * t)
    };
    let mut depth = vec![f32::MIN; CELL[0] * CELL[1]];
    for t in body.mesh.indices.as_chunks::<3>().0 {
        let own = t.map(|i| i as usize);
        let [a, b, c] = own.map(|i| place(points[i]));
        let area = (b - a).truncate().perp_dot((c - a).truncate());
        if area.abs() < 1e-9 {
            continue;
        }
        let (lo, hi) = (a.min(b).min(c), a.max(b).max(c));
        for y in lo.y.max(0.0) as usize..=(hi.y as usize).min(CELL[1] - 1) {
            for x in lo.x.max(0.0) as usize..=(hi.x as usize).min(CELL[0] - 1) {
                let at = Vec3::new(x as f32 + 0.5, y as f32 + 0.5, 0.0);
                let v = (c - at).truncate().perp_dot((a - at).truncate()) / area;
                let w = (a - at).truncate().perp_dot((b - at).truncate()) / area;
                let share = [1.0 - v - w, v, w];
                let near = a.z * share[0] + b.z * share[1] + c.z * share[2];
                let slot = &mut depth[y * CELL[0] + x];
                if share.iter().any(|k| *k < 0.0) || near <= *slot {
                    continue;
                }
                *slot = near;
                let mix = |of: &dyn Fn(usize) -> f32| -> f32 {
                    (0..3).map(|k| of(own[k]) * share[k]).sum()
                };
                let pattern = mix(&|i| body.coat[i].pattern);
                let dorsal = mix(&|i| body.coat[i].dorsal);
                let up = mix(&|i| body.mesh.normals[i].y);
                let marked = step(0.42, 0.58, pattern);
                let under = 1.0 - step(0.10, 0.50, dorsal);
                let mut color = base.lerp(mark, marked * (1.0 - under * 0.75));
                color = color.lerp(belly, under * (1.0 - 0.45 * marked));
                color *= 1.0 - robe.back_pm as f32 * 0.001 * step(0.48, 0.95, dorsal);
                let lit = color * (0.55 + 0.45 * up.max(-0.6)) * 1.25;
                let lit = lit
                    .to_array()
                    .map(|v| (v.clamp(0.0, 1.0).powf(1.0 / 2.2) * 255.0) as u8);
                touch(x, y, lit);
            }
        }
    }
    let iris = robe.eye.iris;
    for eye in body.eyes.iter().filter(|e| e.center.x > 0.0) {
        let (at, r) = (place(eye.center), eye.radius * fit);
        for y in (at.y - r).max(0.0) as usize..=((at.y + r) as usize).min(CELL[1] - 1) {
            for x in (at.x - r).max(0.0) as usize..=((at.x + r) as usize).min(CELL[0] - 1) {
                let off = ((x as f32 - at.x) / r).hypot((y as f32 - at.y) / r);
                if off < 1.0 {
                    touch(x, y, if off < 0.45 { [6, 5, 5] } else { iris });
                }
            }
        }
    }
}
