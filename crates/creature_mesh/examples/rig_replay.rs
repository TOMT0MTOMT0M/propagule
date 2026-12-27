//! Rejoue des traces de `godot/locomotion/rig_trace.gd` et mesure l'écart aux os du GDScript :
//! `cargo run -p creature_mesh --release --example rig_replay -- fichier.rig|dossier...`
//!
//! Sort en erreur si un os s'écarte de plus d'un millimètre ou d'un demi-degré.

use creature_core::{decode, Capabilities};
use creature_mesh::glam::{Mat3, Vec2, Vec3};
use creature_mesh::rig::{
    Ability, Air, BodyPlan, Capsule, Flesh, Frame, Glance, Motion, Reach, Rig,
};
use creature_mesh::{build, dress, Pattern, Quality, Skeleton};
use std::collections::VecDeque;
use std::error::Error;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, Instant};

const MOST_MM: f64 = 1.0;
const MOST_DEG: f64 = 0.5;

struct Record {
    kind: char,
    values: Vec<f64>,
}

fn read(path: &Path) -> Result<Vec<Record>, Box<dyn Error>> {
    let bytes = std::fs::read(path)?;
    let mut rest = bytes.as_slice();
    let mut records = Vec::new();
    // Une trace coupée en plein enregistrement se lit jusque-là.
    while let [kind, a, b, c, d, tail @ ..] = rest {
        let count = u32::from_le_bytes([*a, *b, *c, *d]) as usize;
        let wide = if *kind == b'S' { 4 } else { 8 };
        let Some(data) = tail.get(..count * wide) else {
            break;
        };
        rest = &tail[count * wide..];
        let values = if wide == 4 {
            let singles = data.as_chunks::<4>().0.iter();
            singles.map(|v| f64::from(f32::from_le_bytes(*v))).collect()
        } else {
            let doubles = data.as_chunks::<8>().0.iter();
            doubles.map(|v| f64::from_le_bytes(*v)).collect()
        };
        records.push(Record {
            kind: char::from(*kind),
            values,
        });
    }
    Ok(records)
}

fn point(v: &[f64]) -> Vec3 {
    Vec3::new(v[0] as f32, v[1] as f32, v[2] as f32)
}

fn frame(v: &[f64]) -> Frame {
    Frame {
        origin: point(v),
        basis: Mat3::from_cols(point(&v[3..]), point(&v[6..]), point(&v[9..])),
    }
}

/// Pas de temps, mouvement, cible du regard. Ordre : `MOTION` de `rig_trace.gd`.
fn motion(v: &[f64]) -> (f64, Motion, Option<[f32; 3]>) {
    let look = point(&v[29..]);
    let motion = Motion {
        position: [v[1] as f32, v[2] as f32],
        heading: v[3],
        speed: v[4],
        turn_rate: v[5],
        acceleration: v[6],
        air: match v[7] as i32 {
            0 => Air::Ground,
            1 => Air::Coil,
            _ => Air::Flight,
        },
        height: v[8],
        rise: v[9],
        floor_height: v[10],
        coil: v[11],
        breath: v[12],
        swimming: v[14] != 0.0,
        flying: v[15] != 0.0,
        bank: v[16],
        pitch: v[17],
        flap: v[20],
        beat: v[21],
        tuck: v[22],
        brake: v[23],
        load: v[24],
        altitude: v[25],
        under: v[26] != 0.0,
        // Absent des traces d'avant le cou réparti.
        crest: v.get(43).copied().unwrap_or(0.0),
        ..Motion::default()
    };
    (v[0], motion, look.is_finite().then(|| look.to_array()))
}

/// Ce que la bouche doit atteindre, après la cible du regard.
fn reach(v: &[f64]) -> Reach {
    // Traces d'avant la bouche.
    if v.len() < 40 {
        return Reach::default();
    }
    let target = point(&v[36..]);
    Reach {
        rest: point(&v[32..]),
        bone: usize::try_from(v[35] as i64).ok(),
        target: target.is_finite().then_some(target),
        weight: v[39],
        // Absents des traces d'avant l'écartement des pattes.
        brace: v.get(40).is_some_and(|&on| on != 0.0),
        step: v
            .get(41..43)
            .map_or(Vec2::ZERO, |s| Vec2::new(s[0] as f32, s[1] as f32)),
    }
}

/// Écart de deux poses : millimètres, degrés.
fn gap(a: &Frame, b: &Frame) -> [f64; 2] {
    let turn = a.basis.transpose() * b.basis;
    let skew = Vec3::new(
        turn.y_axis.z - turn.z_axis.y,
        turn.z_axis.x - turn.x_axis.z,
        turn.x_axis.y - turn.y_axis.x,
    );
    let trace = turn.x_axis.x + turn.y_axis.y + turn.z_axis.z;
    let angle = f64::from(skew.length()).atan2(f64::from(trace) - 1.0);
    [
        f64::from(a.origin.distance(b.origin)) * 1000.0,
        angle.to_degrees(),
    ]
}

/// Les réponses enregistrées, rendues dans l'ordre où elles ont été demandées.
#[derive(Default)]
struct World {
    casts: VecDeque<Vec<f64>>,
    last: Vec<f64>,
    glances: VecDeque<Glance>,
    /// Rayons et tirages demandés en trop, puis jamais demandés, et pire écart de départ (m).
    extra: usize,
    unused: usize,
    astray: f64,
}

impl World {
    fn load(&mut self, records: &[Record]) {
        self.unused += self.casts.len() + self.glances.len();
        self.casts.clear();
        self.glances.clear();
        for r in records {
            match r.kind {
                'C' => self.casts.push_back(r.values.clone()),
                'W' => self.glances.push_back(Glance {
                    pause: r.values[0],
                    to: [r.values[1] as f32, r.values[2] as f32],
                }),
                _ => break,
            }
        }
    }

    fn cast(&mut self, from: Vec3) -> Option<(Vec3, Vec3)> {
        match self.casts.pop_front() {
            Some(cast) => {
                let off = f64::from(point(&cast).distance(from));
                self.astray = self.astray.max(off);
                self.last = cast;
            }
            None => self.extra += 1,
        }
        let hit = self.last.get(6).is_some_and(|hit| *hit != 0.0);
        hit.then(|| (point(&self.last[7..]), point(&self.last[10..])))
    }

    fn glance(&mut self) -> Glance {
        self.glances.pop_front().unwrap_or_else(|| {
            self.extra += 1;
            Glance::default()
        })
    }
}

fn values(records: &[Record], kind: char) -> Result<&[f64], String> {
    let found = records.iter().find(|r| r.kind == kind);
    found
        .map(|r| r.values.as_slice())
        .ok_or_else(|| format!("no `{kind}` record"))
}

/// Le corps tel que Rust le relit de la recette, vérifié contre ce que Godot a enregistré.
fn body(records: &[Record]) -> Result<Rig, Box<dyn Error>> {
    let bytes: Vec<u8> = values(records, 'R')?.iter().map(|b| *b as u8).collect();
    let recipe = decode(&bytes)?;
    let mut plan = BodyPlan::read(&recipe, &Skeleton::of(&recipe))?;
    // La trace ne dit pas où sont les yeux : on refait la peau (en ébauche, mêmes os).
    let bare_skin = Pattern {
        feed: 0.037,
        kill: 0.06,
        axis: 1.0,
        steps: 0,
        seed: 1,
    };
    let skin = dress(build(&recipe, Quality::Preview)?, &bare_skin);
    plan.find_mast(&skin.eyes.iter().map(|eye| eye.bone).collect::<Vec<_>>());
    let rest = values(records, 'B')?;
    if rest.len() != plan.bones.len() * 13 {
        return Err("bone count differs".into());
    }
    let mut worst = [0.0_f64; 2];
    for (bone, v) in plan.bones.iter().zip(rest.as_chunks::<13>().0) {
        if bone.parent.map_or(-1.0, |p| p as f64) != v[0] {
            return Err("bone parents differ".into());
        }
        let off = gap(&bone.rest, &frame(&v[1..]));
        worst = [worst[0].max(off[0]), worst[1].max(off[1])];
    }
    let able = Ability::of(&Capabilities::of(&recipe));
    let h = values(records, 'H')?;
    let recorded = Ability {
        gallop_from: h[2],
        jump_speed: h[5],
        dive_speed: h[7],
        paddles: h[10] != 0.0,
        mass: h[6],
    };
    if able != recorded {
        return Err(format!("abilities differ: {able:?} {recorded:?}").into());
    }
    let soft = values(records, 'K')?[1..].as_chunks::<6>().0.iter();
    let bare = Flesh::bare(&plan);
    let grown = soft
        .clone()
        .zip(&bare)
        .filter(|(v, b)| v[1] as f32 != b.thick);
    let outs = plan.legs.iter();
    let outs = outs.map(|l| f64::from((l.contact.x - plan.bones[l.upper].head.x).abs()));
    let spread = outs.fold(0.0, f64::max);
    print!(
        "{} os, repos à {:.5} mm {:.4}°, {} capsules mesurées, {} pattes, {} ailes, mât {:?}, étalé {}, rame {}",
        plan.bones.len(),
        worst[0],
        worst[1],
        grown.count(),
        plan.legs.len(),
        plan.wings.len(),
        plan.mast,
        spread > 0.5 * plan.hip_height,
        able.paddles,
    );
    let capsules = soft.map(|v| Capsule {
        thick: v[1] as f32,
        taper: v[2] as f32,
    });
    Ok(Rig::new(Arc::new(plan), able, capsules.collect())?)
}

fn replay(path: &Path) -> Result<bool, Box<dyn Error>> {
    let records = read(path)?;
    print!("{} : ", path.display());
    let mut rig = body(&records)?;
    let mut world = World::default();
    let mut gaps: [Vec<f64>; 2] = [Vec::new(), Vec::new()];
    let mut worst = [(0.0, 0, 0); 2];
    let mut first = None;
    let mut frames = 0;
    // Images où le corps marche, galope, est en l'air, vole, est dans l'eau, tend la bouche : ce
    // que la trace prouve vraiment.
    let mut seen = [0; 6];
    let mut spent = Duration::ZERO;
    for (n, record) in records.iter().enumerate() {
        match record.kind {
            'Z' => {
                world.load(&records[n + 1..]);
                let (_, motion, _) = motion(&record.values);
                rig.reset(&motion, &mut |from, _| world.cast(from));
            }
            'M' => {
                world.load(&records[n + 1..]);
                let (delta, motion, look) = motion(&record.values);
                let reach = reach(&record.values);
                rig.reach(reach);
                let world = std::cell::RefCell::new(&mut world);
                let start = Instant::now();
                rig.advance(
                    &motion,
                    delta,
                    look,
                    &mut |from, _| world.borrow_mut().cast(from),
                    &mut || world.borrow_mut().glance(),
                );
                spent += start.elapsed();
                frames += 1;
                let afloat = motion.swimming || motion.under;
                let grounded = motion.air != Air::Flight && !afloat;
                for (count, on) in seen.iter_mut().zip([
                    grounded && motion.speed > 0.12,
                    grounded && rig.gait().gallop > 0.5,
                    motion.air == Air::Flight && !motion.flying,
                    motion.flying,
                    afloat,
                    reach.target.is_some() && reach.weight > 0.0,
                ]) {
                    *count += i32::from(on);
                }
            }
            'S' => {
                for (i, v) in record.values.as_chunks::<12>().0.iter().enumerate() {
                    let off = gap(&rig.pose()[i], &frame(v));
                    for d in 0..2 {
                        if off[d].is_nan() || off[d] > worst[d].0 {
                            worst[d] = (off[d], frames, i);
                        }
                        gaps[d].push(off[d]);
                    }
                    if first.is_none() && !(off[0] <= MOST_MM && off[1] <= MOST_DEG) {
                        first = Some((frames, i));
                    }
                }
            }
            _ => {}
        }
    }
    let [mm, deg] = gaps.map(|mut list| {
        list.sort_by(f64::total_cmp);
        list.get(list.len() / 2).copied().unwrap_or(f64::NAN)
    });
    println!(
        "\n  {frames} images, {:.1} µs/image | mm : max {:.4} (image {}, os {}), médian {mm:.5} | \
         ° : max {:.4} (image {}, os {}), médian {deg:.5}",
        spent.as_secs_f64() * 1e6 / f64::from(frames.max(1)),
        worst[0].0,
        worst[0].1,
        worst[0].2,
        worst[1].0,
        worst[1].1,
        worst[1].2,
    );
    println!(
        "  rayons et tirages : {} en trop, {} non demandés, départ à {:.4} mm au pire",
        world.extra,
        world.unused,
        world.astray * 1000.0
    );
    let [walk, gallop, jump, fly, swim, mouth] = seen;
    println!(
        "  vu : marche {walk}, galop {gallop}, saut {jump}, vol {fly}, eau {swim}, bouche {mouth}"
    );
    if let Some((image, bone)) = first {
        println!("  DÉPASSÉ d'abord à l'image {image}, os {bone}");
    }
    Ok(first.is_none() && frames > 0)
}

fn main() -> Result<(), Box<dyn Error>> {
    let mut files: Vec<PathBuf> = Vec::new();
    for arg in std::env::args_os().skip(1).map(PathBuf::from) {
        if arg.is_dir() {
            let inside = std::fs::read_dir(&arg)?.filter_map(|e| e.ok().map(|e| e.path()));
            files.extend(inside.filter(|p| p.extension().is_some_and(|e| e == "rig")));
        } else {
            files.push(arg);
        }
    }
    files.sort();
    if files.is_empty() {
        return Err("usage: rig_replay <trace.rig | folder>...".into());
    }
    let mut good = true;
    for file in &files {
        good &= replay(file)?;
    }
    println!("{}", if good { "RIG: PASS" } else { "RIG: FAIL" });
    if good {
        Ok(())
    } else {
        Err("some bones are off".into())
    }
}
