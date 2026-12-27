//! Les ailes du banc, calculées par la vraie étoffe du jeu (`creature_mesh::veil_cloth`), avec les entrées
//! que lui donnent `veil_cloth.gd` (`setup`, `aim`) et `veil_rig.gd` (`advance`), au sol et sans vent.

use creature_mesh::glam::Vec3;
use creature_mesh::rig::{BodyPlan, Capsule, Fold, Frame};
use creature_mesh::veil::Sheet;
use creature_mesh::veil_cloth::{VeilBody, VeilCloth, VeilFrame, VeilShape, COLS, ROWS};

/// `WingPose.HINGE` : rang où un rayon se plie.
const HINGE: usize = 5;
const LAST: f32 = (ROWS - 1) as f32;

/// Une bande de la nappe au repos (`VeilSheet.blocks`).
struct Block {
    first: usize,
    across: usize,
    rows: usize,
    start: usize,
    /// Os du bord extérieur, rang par rang.
    pins: Vec<usize>,
    wing: bool,
}

struct One {
    /// Rang de l'aile dans le plan.
    wing: usize,
    pair: usize,
    side: f64,
    length: Vec<f32>,
    /// Pinces du flanc : os, et place depuis son départ au repos.
    pins: Vec<(usize, Vec3)>,
    solver: VeilCloth,
}

pub struct Wings {
    square: Vec<f32>,
    all: Vec<One>,
    origin: Option<Vec3>,
}

fn blocks(sheet: &Sheet) -> Vec<Block> {
    let bone = |n: usize, k: usize| usize::from(sheet.weights[n].bones[k]);
    let starts: Vec<usize> = (0..sheet.uv.len())
        .filter(|i| sheet.uv[*i] == [0.0, 0.0])
        .collect();
    let ends = starts
        .iter()
        .skip(1)
        .copied()
        .chain([sheet.positions.len()]);
    let made = starts.iter().zip(ends).map(|(&first, last)| {
        let across = 1
            + (first + 1..last)
                .take_while(|n| sheet.uv[*n][0] > 0.0)
                .count();
        let rows = (last - first) / across;
        Block {
            first,
            across,
            rows,
            start: bone(first, 0),
            pins: (0..rows)
                .map(|r| bone(first + r * across + across - 1, 1))
                .collect(),
            wing: sheet.panel[first][1] == 0.0,
        }
    });
    made.collect()
}

/// Point de la rangée `r` et de la colonne `c` du calcul, pris dans la bande.
fn knot(sheet: &Sheet, block: &Block, r: usize, c: usize) -> Vec3 {
    let row = block.first + block.row(r) * block.across;
    let u = (c * (block.across - 1)) as f32 / (COLS - 1) as f32;
    let k = (u as usize).min(block.across - 2);
    sheet.positions[row + k].lerp(sheet.positions[row + k + 1], u - k as f32)
}

impl Block {
    fn row(&self, r: usize) -> usize {
        (r as f32 * (self.rows - 1) as f32 / LAST).round() as usize
    }
}

impl Wings {
    /// `lift` : du repère de la nappe à celui du plan.
    pub fn new(sheet: &Sheet, plan: &BodyPlan, capsules: &[Capsule], lift: Vec3) -> Self {
        let blocks = blocks(sheet);
        let square: Vec<f32> = plan
            .bones
            .iter()
            .map(|b| (b.length * b.length).max(1e-6) as f32)
            .collect();
        let long = |i: usize| plan.bones[i].length as f32;
        let mut all = Vec::new();
        for (index, wing) in plan.wings.iter().enumerate() {
            let mut mine: Vec<&Block> = Vec::new();
            for pair in wing.rays.windows(2) {
                mine.extend(blocks.iter().filter(|b| {
                    b.wing && pair[0].contains(&b.start) && pair[1].contains(&b.pins[0])
                }));
            }
            mine.extend(blocks.iter().filter(|b| b.wing && b.start == wing.spar[0]));
            assert_eq!(
                mine.len(),
                wing.rays.len(),
                "the sheet does not match its rays"
            );
            let (mut width, mut thread) = (Vec::new(), Vec::new());
            for block in &mine {
                for r in 0..ROWS {
                    let at = |r: usize, c: usize| knot(sheet, block, r, c);
                    width.push((1..COLS).map(|c| at(r, c).distance(at(r, c - 1))).sum());
                    for c in 0..COLS {
                        thread.push(if r > 0 {
                            at(r, c).distance(at(r - 1, c))
                        } else {
                            0.0
                        });
                    }
                }
            }
            let length: Vec<f32> = wing
                .rays
                .iter()
                .map(|ray| ray.iter().map(|i| long(*i)).sum())
                .collect();
            let last = length[length.len() - 1];
            let whole = wing.spar.iter().map(|i| long(*i)).sum::<f32>() + last;
            let flank = mine[mine.len() - 1];
            let (mut rim, mut pins) = (Vec::new(), Vec::new());
            for r in 0..ROWS {
                let mut left = whole * r as f32 / LAST;
                let mut seat = [-1.0, 0.0];
                for (k, i) in wing.spar.iter().enumerate() {
                    if left <= long(*i) {
                        seat = [k as f32, left / long(*i)];
                        break;
                    }
                    left -= long(*i);
                }
                if seat[0] < 0.0 {
                    seat[1] = (left / last).clamp(0.0, 1.0);
                }
                rim.push(seat);
                let row = flank.row(r);
                let edge = flank.first + row * flank.across + flank.across - 1;
                let bone = flank.pins[row];
                pins.push((bone, sheet.positions[edge] + lift - plan.bones[bone].head));
            }
            let shape = VeilShape {
                side: wing.side as f32,
                fore: wing.pair == 0,
                scale: plan.hip_height as f32,
                length: length.clone(),
                spar: wing.spar.len() + 1,
                width,
                long: thread,
                rim,
            };
            let legs = plan.legs.iter().filter(|l| l.side * wing.side > 0.0);
            let legs = legs.flat_map(|l| l.root.into_iter().chain([l.upper, l.lower]));
            let body = VeilBody {
                square: square.clone(),
                thick: capsules.iter().map(|c| c.thick).collect(),
                taper: capsules.iter().map(|c| c.taper).collect(),
                near: plan
                    .trunk
                    .iter()
                    .chain(&plan.tail)
                    .copied()
                    .chain(legs)
                    .collect(),
                front: plan.neck.iter().copied().chain([plan.head]).collect(),
            };
            all.push(One {
                wing: index,
                pair: wing.pair,
                side: wing.side,
                length,
                pins,
                solver: VeilCloth::new(shape, body).expect("a sound wing"),
            });
        }
        // L'arrière d'abord : l'aile de devant se couche sur elle.
        all.sort_by_key(|one| std::cmp::Reverse(one.pair));
        Self {
            square,
            all,
            origin: None,
        }
    }

    /// Une image. `height` : hauteur du sol sous un point.
    pub fn step(
        &mut self,
        plan: &BodyPlan,
        pose: &[Frame],
        folds: &[Fold],
        height: impl Fn(Vec3) -> f32,
    ) {
        let origin = pose[plan.trunk[plan.trunk.len() - 1]].origin;
        let jump = origin - self.origin.unwrap_or(origin);
        self.origin = Some(origin);
        let from: Vec<Vec3> = pose.iter().map(|f| f.origin).collect();
        let long = self.square.iter().map(|s| s.sqrt());
        let axis: Vec<Vec3> = pose
            .iter()
            .zip(long)
            .map(|(f, l)| f.basis.y_axis * l)
            .collect();
        for k in 0..self.all.len() {
            let below = {
                let one = &self.all[k];
                let mut under = self.all[..k].iter();
                under.find(|o| o.side * one.side > 0.0 && o.pair == one.pair + 1)
            };
            let below = below.map_or(Vec::new(), |o| o.solver.points().to_vec());
            let one = &mut self.all[k];
            let fold = folds
                .iter()
                .find(|f| f.wing == one.wing)
                .expect("a fold per wing");
            let aim = aim(fold, &one.length, origin);
            let floors: Vec<f32> = (0..2 * one.length.len())
                .map(|n| {
                    height(aim[n / 2 * ROWS + if n % 2 == 0 { HINGE } else { ROWS - 1 }] + origin)
                })
                .collect();
            let pins: Vec<Vec3> = one
                .pins
                .iter()
                .map(|(bone, off)| {
                    let turned = pose[*bone].basis * plan.bones[*bone].rest.basis.transpose();
                    pose[*bone].origin + turned * *off - origin
                })
                .collect();
            let axes = [fold.frame.x_axis, fold.frame.y_axis, fold.frame.z_axis];
            let frame = VeilFrame {
                delta: 1.0 / 60.0,
                origin,
                jump,
                axes,
                fan: fold.fan as f32,
                open: fold.open as f32,
                rate: fold.rate as f32,
                spar: &fold.spar,
                aim: &aim,
                pins: &pins,
                from: &from,
                axis: &axis,
                floors: &floors,
                below: &below,
                air: Vec3::ZERO,
                push: Vec3::ZERO,
                soak: 0.0,
                load: 0.0,
                speed: 0.0,
            };
            one.solver.step(&frame).expect("a sound frame");
        }
    }

    /// Les nappes, panneau par panneau : `ROWS` × `COLS` points du monde chacun.
    pub fn panels(&self) -> Vec<Vec<Vec3>> {
        let origin = self.origin.unwrap_or(Vec3::ZERO);
        let sheets = self
            .all
            .iter()
            .flat_map(|one| one.solver.points().chunks(ROWS * COLS));
        sheets
            .map(|panel| panel.iter().map(|p| *p + origin).collect())
            .collect()
    }

    /// Le point de toile le plus haut au-dessus du sol.
    pub fn highest(&self, height: impl Fn(Vec3) -> f32) -> f32 {
        let all = self.panels().into_iter().flatten();
        all.map(|p| p.y - height(p)).fold(f32::MIN, f32::max)
    }
}

/// Où vont les rayons (`VeilCloth.aim`), sans charge.
fn aim(fold: &Fold, length: &[f32], origin: Vec3) -> Vec<Vec3> {
    let wrist = fold.spar[fold.spar.len() - 1] - origin;
    let open = fold.open as f32;
    let mut aim = Vec::with_capacity(length.len() * ROWS);
    for (k, long) in length.iter().enumerate() {
        let mut place = wrist;
        for i in 0..ROWS {
            if i > 0 {
                let way = if i <= HINGE {
                    fold.inner[k]
                } else {
                    fold.outer[k]
                };
                place += way * (long / LAST);
            }
            let s = i as f32 / LAST;
            let lead = 1.0 - k as f32 / (length.len() - 1).max(1) as f32;
            let swept = 0.11 * lead * open * long * s * s;
            aim.push(
                place + fold.frame.y_axis * (-0.05 * open * long * s * s)
                    - fold.frame.z_axis * swept,
            );
        }
    }
    aim
}

/// Triangles d'un panneau, à partir du rang `first`.
pub fn faces(first: usize) -> impl Iterator<Item = [usize; 3]> {
    (0..ROWS - 1).flat_map(move |r| {
        (0..COLS - 1).flat_map(move |c| {
            let n = first + r * COLS + c;
            [[n, n + 1, n + COLS], [n + 1, n + COLS + 1, n + COLS]]
        })
    })
}

/// Vrai pour un triangle de nageoire ou de palmure, que porte le squelette.
pub fn is_fin(sheet: &Sheet, face: &[u32; 3]) -> bool {
    sheet.panel[face[0] as usize][1] != 0.0
}
