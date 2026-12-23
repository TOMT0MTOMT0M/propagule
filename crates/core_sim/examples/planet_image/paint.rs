//! Peinture d'une carte physique, pixel par pixel, à partir de la carte du monde. Les flottants
//! ne servent qu'à l'image.

use core_sim::planet::grid::{CELL_MM, COLUMNS, ROWS};
use core_sim::planet::{cell_at, center_of, Biome, Water, WorldMap, WIDTH_MM};
use core_sim::Vec2;
use std::path::Path;

type Color = [f32; 3];

/// Cadre : coin nord-ouest et taille d'un pixel, en millimètres.
pub struct View {
    pub left: i32,
    pub top: i32,
    pub pixel: i32,
    pub wide: usize,
    pub tall: usize,
}

impl View {
    fn at(&self, x: usize, y: usize) -> Vec2 {
        Vec2 {
            x: self.left + x as i32 * self.pixel + self.pixel / 2,
            y: self.top + y as i32 * self.pixel + self.pixel / 2,
        }
    }
}

pub struct Picture {
    wide: usize,
    pixels: Vec<Color>,
}

impl Picture {
    pub fn save(&self, path: &Path) -> std::io::Result<()> {
        let tall = self.pixels.len() / self.wide;
        let mut bytes = format!("P6\n{} {tall}\n255\n", self.wide).into_bytes();
        for color in &self.pixels {
            bytes.extend(color.map(|c| (c * 255.0 + 0.5).clamp(0.0, 255.0) as u8));
        }
        std::fs::write(path, bytes)
    }
}

fn hex(code: u32) -> Color {
    [16, 8, 0].map(|shift| ((code >> shift) & 0xFF) as f32 / 255.0)
}

fn mix(a: Color, b: Color, t: f32) -> Color {
    let t = t.clamp(0.0, 1.0);
    std::array::from_fn(|i| a[i] + (b[i] - a[i]) * t)
}

fn ramp(stops: &[(f32, u32)], at: f32) -> Color {
    let next = stops.iter().position(|s| s.0 > at).unwrap_or(stops.len());
    if next == 0 || next == stops.len() {
        return hex(stops[next.min(stops.len() - 1)].1);
    }
    let ((a, from), (b, to)) = (stops[next - 1], stops[next]);
    mix(hex(from), hex(to), (at - a) / (b - a))
}

pub fn biome_color(biome: Biome) -> u32 {
    match biome {
        Biome::Ice => 0xF1F5F8,
        Biome::Tundra => 0xA9A68C,
        Biome::Taiga => 0x4B6B57,
        Biome::TemperateForest => 0x6B8F4E,
        Biome::Rainforest => 0x2F6B3C,
        Biome::Grassland => 0xB9B878,
        Biome::Maquis => 0x94995A,
        Biome::Savanna => 0xCDB266,
        Biome::Desert => 0xE6CFA0,
        Biome::Marsh => 0x5F8C7C,
        Biome::Coast => 0xDCD0A6,
        Biome::Volcanic => 0x6E5A56,
    }
}

const SEA: &[(f32, u32)] = &[
    (0.0, 0x9CCBD6),
    (12.0, 0x78B1C6),
    (40.0, 0x4F8DB0),
    (90.0, 0x2F6A97),
    (150.0, 0x1F4F7C),
    (240.0, 0x153A60),
];

/// Hauteur de chaque pixel, avec une marge d'un pixel, en mètres.
struct Heights {
    wide: usize,
    metres: Vec<f32>,
}

impl Heights {
    fn new(map: &WorldMap, view: &View) -> Heights {
        let wide = view.wide + 2;
        let mut metres = Vec::with_capacity(wide * (view.tall + 2));
        for y in 0..view.tall as i32 + 2 {
            for x in 0..wide as i32 {
                let at = Vec2 {
                    x: view.left + (x - 1) * view.pixel + view.pixel / 2,
                    y: view.top + (y - 1) * view.pixel + view.pixel / 2,
                };
                metres.push(map.altitude_mm(at) as f32 / 1000.0);
            }
        }
        Heights { wide, metres }
    }

    fn at(&self, x: usize, y: usize) -> f32 {
        self.metres[(y + 1) * self.wide + x + 1]
    }

    /// Pente vers l'est et vers le sud ; `floor` cache ce qui est plus bas.
    fn gradient(&self, x: usize, y: usize, pixel: i32, floor: f32) -> (f32, f32) {
        let i = (y + 1) * self.wide + x + 1;
        let get = |i: usize| self.metres[i].max(floor);
        let span = 2.0 * pixel as f32 / 1000.0;
        (
            (get(i + 1) - get(i - 1)) / span,
            (get(i + self.wide) - get(i - self.wide)) / span,
        )
    }
}

/// Relief ombré : soleil au nord-ouest, et deux lumières d'appoint pour les versants opposés.
fn shade((east, south): (f32, f32), strength: f32) -> f32 {
    let (nx, ny, nz) = (-east * strength, -south * strength, 1.0);
    let length = (nx * nx + ny * ny + 1.0).sqrt();
    let lit = |x: f32, y: f32, z: f32| ((nx * x + ny * y + nz * z) / length).max(0.0);
    let flat = 0.62 * 0.64 + 0.2 * 0.78 + 0.18 * 0.78;
    (0.62 * lit(-0.543, -0.543, 0.64) + 0.2 * lit(-0.62, 0.0, 0.78) + 0.18 * lit(0.0, -0.62, 0.78))
        / flat
}

/// Couleur du sol, fondue entre les cases voisines.
fn ground(map: &WorldMap, at: Vec2) -> Color {
    let half = CELL_MM / 2;
    let (fx, fy) = ((at.x - half) as f32, (at.y - half) as f32);
    let cell = CELL_MM as f32;
    let (tx, ty) = ((fx / cell).rem_euclid(1.0), (fy / cell).rem_euclid(1.0));
    let (mut sum, mut whole) = ([0.0; 3], 0.0);
    for (dx, wx) in [(-half, 1.0 - tx), (half, tx)] {
        for (dy, wy) in [(-half, 1.0 - ty), (half, ty)] {
            let near = cell_at(Vec2 {
                x: at.x + dx,
                y: at.y + dy,
            });
            if map.waters()[near] == Water::Sea && map.altitudes_mm()[near] <= 0 {
                continue;
            }
            let color = hex(biome_color(map.biomes()[near]));
            for i in 0..3 {
                sum[i] += color[i] * wx * wy;
            }
            whole += wx * wy;
        }
    }
    if whole < 0.01 {
        return hex(biome_color(Biome::Coast));
    }
    sum.map(|value| value / whole)
}

/// Bruit lissé de −1 à 1, en deux octaves. Pour l'image seulement.
fn ripple(x: f32, y: f32, salt: u32) -> f32 {
    let lattice = |x: i32, y: i32| {
        let mixed = (x as u32).wrapping_mul(0x9E37_79B1) ^ (y as u32).wrapping_mul(0x85EB_CA77);
        let mixed = (mixed ^ salt ^ (mixed >> 15)).wrapping_mul(0xC2B2_AE3D);
        ((mixed ^ (mixed >> 13)) & 0xFFFF) as f32 / 32_768.0 - 1.0
    };
    let octave = |x: f32, y: f32| {
        let (ix, iy) = (x.floor(), y.floor());
        let ease = |t: f32| t * t * (3.0 - 2.0 * t);
        let (tx, ty) = (ease(x - ix), ease(y - iy));
        let (ix, iy) = (ix as i32, iy as i32);
        let row = |iy: i32| lattice(ix, iy) * (1.0 - tx) + lattice(ix + 1, iy) * tx;
        row(iy) * (1.0 - ty) + row(iy + 1) * ty
    };
    octave(x, y) * 0.65 + octave(x * 2.3 + 17.0, y * 2.3 + 5.0) * 0.35
}

/// Point décalé d'une cinquantaine de mètres au plus : les limites de biome cessent de suivre
/// les carrés de 48 m, comme le fera le mélange des sols en jeu (lot 3).
fn warp(at: Vec2) -> Vec2 {
    let (x, y) = (at.x as f32 / 110_000.0, at.y as f32 / 110_000.0);
    Vec2 {
        x: at.x + (ripple(x, y, 1) * 62_000.0) as i32,
        y: at.y + (ripple(x, y, 2) * 62_000.0) as i32,
    }
}

/// Niveau du lac le plus proche du point, en mètres.
fn lake_level(map: &WorldMap, at: Vec2) -> Option<f32> {
    let half = CELL_MM / 2;
    [(-half, -half), (half, -half), (-half, half), (half, half)]
        .into_iter()
        .filter_map(|(dx, dy)| {
            map.lake_level_mm(cell_at(Vec2 {
                x: at.x + dx,
                y: at.y + dy,
            }))
        })
        .max()
        .map(|level| level as f32 / 1000.0)
}

pub fn biomes(map: &WorldMap, view: &View) -> Picture {
    let heights = Heights::new(map, view);
    let close = view.pixel < 10_000;
    let mut pixels = Vec::with_capacity(view.wide * view.tall);
    for y in 0..view.tall {
        for x in 0..view.wide {
            let (at, height) = (view.at(x, y), heights.at(x, y));
            let lake = lake_level(map, at).filter(|&level| height < level);
            let color = if let Some(level) = lake {
                ramp(
                    &[(0.0, 0x7FB9CF), (3.0, 0x4B90B8), (16.0, 0x2C6C9A)],
                    level - height,
                )
            } else if height <= 0.0 {
                let light = shade(heights.gradient(x, y, view.pixel, -400.0), 0.8);
                let color = ramp(SEA, -height).map(|c| c * (0.85 + 0.15 * light));
                // Liseré clair au ras de la côte.
                mix(hex(0xC9E3E2), color, 0.35 - height / 3.0)
            } else {
                let strength = if close { 2.4 } else { 1.6 };
                let light = shade(heights.gradient(x, y, view.pixel, 0.0), strength);
                let mut color = ground(map, warp(at));
                // Les hauteurs pâlissent, comme sur une carte physique.
                color = mix(color, hex(0xD9CFC2), (height - 120.0) / 900.0);
                let mut color = mix(hex(0x1E2A3C), color, 0.25 + 0.75 * light.min(1.0));
                color = mix(color, [1.0; 3], (light - 1.0) * 0.55);
                if close && contour(&heights, x, y, 20.0) {
                    color = mix(color, hex(0x3B2F22), 0.22);
                }
                color
            };
            pixels.push(color);
        }
    }
    let mut picture = Picture {
        wide: view.wide,
        pixels,
    };
    rivers(map, view, &mut picture);
    picture
}

/// Une courbe de niveau passe-t-elle entre ce pixel et ses voisins ?
fn contour(heights: &Heights, x: usize, y: usize, step: f32) -> bool {
    let band = |x: usize, y: usize| (heights.at(x, y) / step).floor();
    x > 0 && y > 0 && (band(x, y) != band(x - 1, y) || band(x, y) != band(x, y - 1))
}

/// Rivières en courbes lissées, plus larges quand le débit augmente. Le trait est plus large que
/// la vraie rivière, pour se voir.
fn rivers(map: &WorldMap, view: &View, picture: &mut Picture) {
    let scale = CELL_MM as f32 / view.pixel as f32;
    let is_river = |cell: usize| map.waters()[cell] == Water::River;
    // Affluent principal de chaque case : c'est de lui que vient la courbe.
    let mut main = vec![usize::MAX; COLUMNS * ROWS];
    for cell in (0..COLUMNS * ROWS).filter(|&cell| is_river(cell)) {
        let below = map.downstream(cell);
        if main[below] == usize::MAX || map.discharge(main[below]) < map.discharge(cell) {
            main[below] = cell;
        }
    }
    // Centre un peu décalé, ramené du bon côté de la couture, en pixels.
    let place = |cell: usize, near: i32| {
        let at = center_of(cell);
        let turn = (f64::from(near - at.x) / f64::from(WIDTH_MM)).round() as i32;
        let (x, y) = (at.x as f32 / 48_000.0, at.y as f32 / 48_000.0);
        (
            (at.x + turn * WIDTH_MM - view.left) as f32 / view.pixel as f32
                + ripple(x * 1.7, y * 1.7, 3) * 0.33 * scale,
            (at.y - view.top) as f32 / view.pixel as f32
                + ripple(x * 1.7, y * 1.7, 4) * 0.33 * scale,
        )
    };
    let middle = |a: (f32, f32), b: (f32, f32)| ((a.0 + b.0) / 2.0, (a.1 + b.1) / 2.0);
    let bend = |a: (f32, f32), b: (f32, f32), c: (f32, f32), t: f32| {
        let at = |a: f32, b: f32, c: f32| {
            a * (1.0 - t) * (1.0 - t) + 2.0 * b * t * (1.0 - t) + c * t * t
        };
        (at(a.0, b.0, c.0), at(a.1, b.1, c.1))
    };
    let curve_of = |cell: usize, near: i32| {
        let here = place(cell, near);
        let start = match main[cell] {
            usize::MAX => here,
            above => middle(place(above, near), here),
        };
        (start, here, middle(here, place(map.downstream(cell), near)))
    };
    for cell in (0..COLUMNS * ROWS).filter(|&cell| is_river(cell)) {
        if map.biomes()[cell] == Biome::Ice {
            continue;
        }
        let (below, near) = (map.downstream(cell), center_of(cell).x);
        let (start, here, end) = curve_of(cell, near);
        let flow = map.discharge(cell) as f32;
        let width = (0.05 + (flow / 420.0).sqrt() * 0.06).min(0.6) * scale;
        let radius = (width / 2.0).max(0.45);
        let strength = (0.25 + flow / 2_500.0).min(0.95);
        let mut from = start;
        for step in 1..=6 {
            let to = bend(start, here, end, step as f32 / 6.0);
            stroke(picture, from, to, radius, strength);
            from = to;
        }
        if is_river(below) && main[below] != cell {
            let (a, b, c) = curve_of(below, near);
            stroke(picture, end, bend(a, b, c, 0.5), radius, strength);
        }
    }
}

fn stroke(picture: &mut Picture, a: (f32, f32), b: (f32, f32), radius: f32, strength: f32) {
    let tall = picture.pixels.len() / picture.wide;
    let span = |a: f32, b: f32, most: usize| {
        let low = (a.min(b) - radius - 1.0).max(0.0) as usize;
        let high = (a.max(b) + radius + 2.0).max(0.0) as usize;
        low..high.min(most)
    };
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let length = (dx * dx + dy * dy).max(1e-6);
    for y in span(a.1, b.1, tall) {
        for x in span(a.0, b.0, picture.wide) {
            let (px, py) = (x as f32 + 0.5 - a.0, y as f32 + 0.5 - a.1);
            let t = ((px * dx + py * dy) / length).clamp(0.0, 1.0);
            let far = ((px - t * dx).powi(2) + (py - t * dy).powi(2)).sqrt();
            let cover = (radius + 0.5 - far).clamp(0.0, 1.0) * strength;
            let pixel = &mut picture.pixels[y * picture.wide + x];
            *pixel = mix(*pixel, hex(0x3C7FAE), cover);
        }
    }
}

pub fn altitudes(map: &WorldMap, view: &View) -> Picture {
    const LAND: &[(f32, u32)] = &[
        (0.0, 0x5C8A5A),
        (30.0, 0x8DAE6B),
        (80.0, 0xCFC98A),
        (170.0, 0xC79E62),
        (320.0, 0x99683F),
        (480.0, 0x8A7068),
        (650.0, 0xF4F2F0),
    ];
    let heights = Heights::new(map, view);
    paint(view, |x, y| {
        let height = heights.at(x, y);
        let light = shade(heights.gradient(x, y, view.pixel, -400.0), 1.2);
        let color = if height <= 0.0 {
            ramp(SEA, -height)
        } else {
            ramp(LAND, height)
        };
        color.map(|c| c * (0.35 + 0.65 * light))
    })
}

pub fn slopes(map: &WorldMap, view: &View) -> Picture {
    let heights = Heights::new(map, view);
    paint(view, |x, y| {
        if heights.at(x, y) <= 0.0 {
            return hex(0xC8D6DF);
        }
        let (east, south) = heights.gradient(x, y, view.pixel, 0.0);
        hex(
            match (east * east + south * south).sqrt().atan().to_degrees() {
                ..10.0 => 0x3E7D5A,
                ..20.0 => 0x9CBF73,
                ..30.0 => 0xF0D27A,
                ..35.0 => 0xE08A3C,
                _ => 0xA8261E,
            },
        )
    })
}

fn paint(view: &View, color: impl Fn(usize, usize) -> Color) -> Picture {
    let pixels = (0..view.wide * view.tall)
        .map(|i| color(i % view.wide, i / view.wide))
        .collect();
    Picture {
        wide: view.wide,
        pixels,
    }
}
