//! Planche des robes, sans Godot : le motif cuit et ses teintes sur le corps au repos, de profil.
//!
//! `cargo run --release -p creature_mesh --example robes -- <image.ppm> <première graine> <combien>` : des
//! espèces tirées, un milieu après l'autre. `… -- <image.ppm> motifs <graine>` : tous les motifs sur un
//! même corps. `… -- <image.ppm> pays <monde>` : huit espèces d'un même pays par rangée, pour quatre pays,
//! chacune avec sa vignette à la taille qu'elle a à cinquante mètres, et la même agrandie quatre fois ; puis
//! les deux robes les plus proches de chaque pays, lues sur les vignettes. Ni poil, ni écailles, ni ombre portée : seulement où va quelle couleur.

use creature_core::SplitMix64;
use creature_mesh::fauna::Stature;
use creature_mesh::glam::Vec3;
use creature_mesh::looks::{deal, Lands, Life};
use creature_mesh::markings::Marks;
use creature_mesh::robe::Robe;
use creature_mesh::species::{species, Climate, Habitat, Reference, Species};
use creature_mesh::{build, families, grow_marked, Dressed, Pattern, Quality, Stop};
use std::error::Error;

const CELL: [usize; 2] = [600, 400];
/// Pixels par mètre à cinquante mètres : 1080 lignes, champ de 58° (`walker.gd`).
const FAR: f32 = 19.5;
const SAND: [u8; 3] = [176, 178, 172];

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let player = Reference::of(&families::fan_wing()?);
    let drawn = |seed: u64| {
        let habitat = Habitat::from_code((seed % 13) as u8)?;
        let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
        species(seed, climate, (seed / 13 % 3) as i32 - 1, &player)
    };
    let across = if args.get(1) == Some(&"pays") { 8 } else { 4 };
    let (path, shown): (&str, Vec<(Species, Marks)>) = match args[..] {
        [path, "pays", world] => {
            let world: u64 = world.parse()?;
            let mut all = Vec::new();
            for habitat in [
                Habitat::Rainforest,
                Habitat::Savanna,
                Habitat::Desert,
                Habitat::Tundra,
            ] {
                let first = (world << 20) + u64::from(habitat.code()) * 1_000;
                all.extend(country(first, habitat, &player));
            }
            (path, all)
        }
        [path, "motifs", seed] => {
            let one = drawn(seed.parse()?).ok_or("aucun corps pour cette graine")?;
            let own = Robe::of(&one).marks.scale_pm;
            // Les motifs, puis ce qui les accompagne : chaussettes et raie, face et anneaux, masque, croupion.
            let alone = [
                1 | 2 << 4 | 8 << 4,
                1 | 4 << 4 | 1 << 4,
                1 | 1 << 24,
                1 | 1 << 25,
            ];
            let codes = (1..=12).chain(alone);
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
    let rows = shown.len().div_ceil(across);
    let wide = CELL[0] * across;
    let mut image = vec![SAND; wide * CELL[1] * rows];
    let mut thumbs: Vec<Vec<Vec<[u8; 3]>>> = Vec::new();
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
        // Sur un seul fil, comme en jeu : la peau avec son motif, et la même unie.
        let start = std::time::Instant::now();
        let plain = Marks::from_code(1);
        grow_marked(mesh.clone(), &pattern, plain, &Stop::default()).ok_or("arrêté")?;
        let alone = start.elapsed().as_millis();
        let body = grow_marked(mesh, &pattern, *marks, &Stop::default()).ok_or("arrêté")?;
        let whole = start.elapsed().as_millis() - alone;
        println!("   peau en {whole} ms, unie en {alone} ms");
        let corner = [k % across * CELL[0], k / across * CELL[1]];
        let body = body.wear(s.recipe.parts());
        let mut put = |x: usize, y: usize, color| {
            image[(corner[1] + y) * wide + corner[0] + x] = color;
        };
        stand(&body, s, &robe, &mut put);
        if across == 8 {
            let small = afar(&body, s, &robe);
            // Une ailée tient presque toute sa case : sa vignette agrandie reste petite.
            let zoom = (CELL[0] / 5 / small[0].len()).clamp(2, 4);
            for (y, row) in small.iter().enumerate() {
                for (x, color) in row.iter().enumerate() {
                    put(8 + x, CELL[1] - 8 - row_of(&small, y), *color);
                    for (dx, dy) in (0..zoom).flat_map(|a| (0..zoom).map(move |b| (a, b))) {
                        let at = CELL[1] - 8 - row_of(&small, y) * zoom + dy;
                        put(CELL[0] - 8 - (row.len() - x) * zoom + dx, at, *color);
                    }
                }
            }
            thumbs.push(small);
        }
    }
    for (row, group) in thumbs.chunks(across).enumerate() {
        let mut worst = (f32::MAX, 0, 0);
        for (i, a) in group.iter().enumerate() {
            for (j, b) in group[..i].iter().enumerate() {
                let far = unlike(a, b);
                if far < worst.0 {
                    worst = (far, j, i);
                }
            }
        }
        println!(
            "pays {row} : la paire la plus proche, {} et {}, {:.0} points de clarté",
            row * across + worst.1,
            row * across + worst.2,
            worst.0
        );
    }
    let mut bytes = format!("P6 {wide} {} 255\n", CELL[1] * rows).into_bytes();
    bytes.extend(image.iter().flatten());
    std::fs::write(path, bytes)?;
    Ok(())
}

/// Huit espèces d'un pays, dans les robes que [`deal`] leur donne.
fn country(first: u64, habitat: Habitat, player: &Reference) -> Vec<(Species, Marks)> {
    let mut all: Vec<Species> = (first..)
        .filter_map(|seed| {
            let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
            species(seed, climate, (seed % 3) as i32 - 1, player)
        })
        .take(8)
        .collect();
    let life = |s: &Species| Life {
        seed: s.seed,
        traits: s.traits,
        habitat,
        lands: Lands::of(habitat),
        scavenges: false,
        shielded: s.stature == Stature::Armoured,
    };
    let dealt = deal(&all.iter().map(life).collect::<Vec<_>>(), |_, _| true);
    for (s, look) in all.iter_mut().zip(dealt.looks) {
        s.wear(look, Lands::of(habitat));
    }
    all.into_iter()
        .map(|s| (s.clone(), Robe::of(&s).marks))
        .collect()
}

/// Rang d'une ligne depuis le bas de sa vignette.
fn row_of(small: &[Vec<[u8; 3]>], y: usize) -> usize {
    small.len() - y
}

/// Le même profil à cinquante mètres : la moyenne de ce que couvre chaque pixel, en lumière.
fn afar(body: &Dressed, s: &Species, robe: &Robe) -> Vec<Vec<[u8; 3]>> {
    let mut big = vec![SAND; CELL[0] * CELL[1]];
    stand(body, s, robe, &mut |x, y, color| {
        big[y * CELL[0] + x] = color
    });
    let (_, fit) = frame(body);
    let step = fit / FAR;
    let [wide, tall] = CELL.map(|side| (side as f32 / step) as usize);
    let light = |v: u8| (f32::from(v) / 255.0).powf(2.2);
    let shade = |x: usize, y: usize| {
        let range = |at: usize| (at as f32 * step) as usize..((at + 1) as f32 * step) as usize;
        let (mut sum, mut count) = ([0.0; 3], 0.0);
        for (v, u) in range(y).flat_map(|v| range(x).map(move |u| (v, u))) {
            for (k, own) in big[v * CELL[0] + u].iter().enumerate() {
                sum[k] += light(*own);
            }
            count += 1.0;
        }
        sum.map(|v: f32| ((v / count).powf(1.0 / 2.2) * 255.0) as u8)
    };
    (0..tall)
        .map(|y| (0..wide).map(|x| shade(x, y)).collect())
        .collect()
}

/// Écart de deux vignettes, en points de clarté : sur une grille de quatre par deux posée sur le corps, puis
/// d'un pixel à l'autre. La silhouette ne compte pas : c'est la robe seule qu'on juge.
fn unlike(a: &[Vec<[u8; 3]>], b: &[Vec<[u8; 3]>]) -> f32 {
    let read = |of: &[Vec<[u8; 3]>]| {
        // La moyenne de chaque case d'une grille de quatre par deux posée sur le corps.
        let (tall, wide) = (of.len(), of[0].len());
        let mut grid = [(0.0_f32, 0.0_f32); 8];
        for (y, row) in of.iter().enumerate() {
            for (x, c) in row.iter().enumerate() {
                if *c != SAND {
                    let slot = &mut grid[(y * 2 / tall) * 4 + x * 4 / wide];
                    let [r, g, b] = c.map(f32::from);
                    *slot = (slot.0 + 0.299 * r + 0.587 * g + 0.114 * b, slot.1 + 1.0);
                }
            }
        }
        grid.map(|(sum, count)| (count > 0.0).then(|| sum / count))
    };
    // Ce que le motif fait bouger d'un pixel à l'autre, une fois la case ôtée.
    let busy = |of: &[Vec<[u8; 3]>]| {
        let (mut sum, mut count) = (0.0_f32, 0.0_f32);
        for (row, next) in of.iter().zip(&of[1..]) {
            for (x, c) in row.iter().enumerate().skip(1) {
                let near = [row[x - 1], next[x]];
                if *c != SAND && !near.contains(&SAND) {
                    let light = |c: [u8; 3]| 0.299 * f32::from(c[0]) + 0.701 * f32::from(c[1]);
                    sum += near
                        .map(|n| (light(*c) - light(n)).powi(2))
                        .iter()
                        .sum::<f32>();
                    count += 2.0;
                }
            }
        }
        (sum / count.max(1.0)).sqrt()
    };
    let pairs = read(a).into_iter().zip(read(b));
    let both: Vec<f32> = pairs.filter_map(|(a, b)| Some((a? - b?).abs())).collect();
    let mean = both.iter().map(|v| v * v).sum::<f32>() / both.len().max(1) as f32;
    (mean + (busy(a) - busy(b)).powi(2)).sqrt()
}

/// Le haut du corps à gauche, et les pixels par mètre qui le font tenir dans sa case.
fn frame(body: &Dressed) -> ([Vec3; 2], f32) {
    let (mut low, mut high) = (Vec3::MAX, Vec3::MIN);
    for p in &body.mesh.positions {
        (low, high) = (low.min(*p), high.max(*p));
    }
    let size = high - low;
    let fit = ((CELL[0] - 30) as f32 / size.z).min((CELL[1] - 30) as f32 / size.y);
    ([low, high], fit)
}

/// Le corps de profil, la tête à gauche, éclairé d'en haut.
fn stand(body: &Dressed, s: &Species, robe: &Robe, touch: &mut impl FnMut(usize, usize, [u8; 3])) {
    let points = &body.mesh.positions;
    let ([low, high], fit) = frame(body);
    let size = high - low;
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
                // La touche vive, où la peignent les shaders : devant de la face à plumes, ou gorge.
                if let (Some(vivid), true) = (robe.throat, body.mouth[2] > 0.0) {
                    let [front, line, long, _] = body.mouth;
                    let back = (front - mix(&|i| points[i].z)) / long;
                    let here = if s.hide.down {
                        1.0 - step(1.15, 1.55, back)
                    } else {
                        let above = (mix(&|i| points[i].y) - line) / long;
                        (1.0 - step(1.7, 3.2, back))
                            * (1.0 - step(0.32, 0.62, dorsal))
                            * (1.0 - step(0.35, 0.8, above))
                    };
                    color = color.lerp(linear(vivid), 0.88 * here);
                }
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
