//! Le banc de la chair : des corps en OBJ, au repos et en marche, et leurs os en JSON.
//!
//! `cargo run --release -p creature_mesh --example flesh_bench -- <dossier> [corps...]`
//! `cargo run --release -p creature_mesh --example flesh_bench -- <dossier> tetes`
//! `cargo run --release -p creature_mesh --example flesh_bench -- <dossier> gueules|compte <monde ou dossier de recettes> [numéros...]`
//! `cargo run --release -p creature_mesh --example flesh_bench -- <dossier> galop <monde>...`
//!
//! Par corps : `<nom>.obj` (repos), `<nom>-walk-0..5.obj` (un cycle de pas) et `<nom>.json` (os,
//! masse). Les corps : `runner`, `heavy`, `stalker`, `digger`, puis les quatre corps de départ du joueur.

use creature_core::{Body, Capabilities, Recipe, SegmentKind};
use creature_mesh::glam::{Affine3A, Mat3A, Vec3};
use creature_mesh::heads::Form;
use creature_mesh::rig::{Ability, BodyPlan, Flesh, Glance, Motion, Rig};
use creature_mesh::skeleton::Bone;
use creature_mesh::species::{draw, Reference};
use creature_mesh::{
    build, build_with_head, dress, families, mammals, CreatureMesh, Dressed, HeadKind, Pattern,
    Quality, Skeleton,
};
use std::error::Error;
use std::f32::consts::{PI, TAU};
use std::fmt::Write;
use std::path::Path;
use std::sync::Arc;

const STEP: f64 = 1.0 / 60.0;
const POSES: usize = 6;
/// Temps laissé à la marche pour s'établir, en images.
const WARM_UP: usize = 240;

/// Sans motif : seule la forme compte ici.
const QUIET: Pattern = Pattern {
    feed: 0.03,
    kill: 0.06,
    axis: 1.0,
    steps: 1,
    seed: 1,
};

const HEADS: [(&str, HeadKind); 5] = [
    ("short", HeadKind::Short),
    ("long", HeadKind::Long),
    ("tube", HeadKind::Tube),
    ("tall", HeadKind::Tall),
    ("beak", HeadKind::Beak),
];

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [folder, wanted @ ..] = args.as_slice() else {
        return Err("usage: flesh_bench <folder> [body...]".into());
    };
    let folder = Path::new(folder);
    std::fs::create_dir_all(folder)?;
    let bodies = [
        ("runner", mammals::runner()?, Some(HeadKind::Tall)),
        ("heavy", mammals::heavy()?, Some(HeadKind::Tall)),
        ("stalker", mammals::stalker()?, Some(HeadKind::Long)),
        ("digger", mammals::digger()?, Some(HeadKind::Tube)),
        ("fan_wing", families::fan_wing()?, None),
        ("slab", families::slab()?, None),
        ("stilts", families::stilts()?, None),
        ("beads", families::beads()?, None),
    ];
    if wanted.first().is_some_and(|w| w == "tetes") {
        // Les cinq têtes sur un même cou, avec leurs yeux, quelle que soit la recette.
        let mut list = Vec::new();
        for (name, kind) in HEADS {
            let mesh = build_with_head(&mammals::bust()?, kind, Quality::Baked)?;
            list.push(write_face(folder, name, name, mesh)?);
        }
        std::fs::write(
            folder.join("faces.json"),
            format!("[{}]\n", list.join(",\n")),
        )?;
        return Ok(());
    }
    if let [first, sources @ ..] = wanted {
        if first == "gueules" {
            // Les bêtes d'un monde, ou les recettes d'un dossier, et où est leur tête : pour les voir de près.
            return Ok(muzzles(folder, &beasts(sources)?)?);
        }
        if first == "os" {
            // L'axe de chaque bête depuis la nuque, ce qui y pend et ses pièces : de quoi lire la famille.
            for (_, told, recipe) in beasts(sources)? {
                let all = recipe.segments();
                println!("{told} {:?}", recipe.diet());
                for (i, s) in all.iter().enumerate() {
                    let axis = s.kind == SegmentKind::Axis;
                    let on_axis =
                        s.parent.map(|p| all[usize::from(p)].kind) == Some(SegmentKind::Axis);
                    if !axis && !on_axis {
                        continue;
                    }
                    let way = s.direction.components();
                    print!(
                        "  {i} {:?} on {:?}@{} way {way:?} long {}",
                        s.kind, s.parent, s.attach, s.length
                    );
                    print!(
                        " r {}-{} mirrored {} armor {}",
                        s.radius_start, s.radius_end, s.mirrored, s.tissue.armor_mm
                    );
                    println!(
                        " {:?} {:?} veil {}",
                        s.tissue.foot,
                        s.tissue.joint,
                        s.tissue.veil.is_some()
                    );
                }
                for p in recipe.parts() {
                    println!(
                        "  {:?} {:?} size {} twin {}",
                        p.kind, p.place, p.size, p.mirrored
                    );
                }
            }
            return Ok(());
        }
        if first == "compte" {
            // Combien de bêtes par famille de têtes.
            let mut count = std::collections::BTreeMap::<String, Vec<String>>::new();
            for (name, _, recipe) in beasts(sources)? {
                let kind = creature_mesh::face(&recipe).map(|face| face.kind);
                count.entry(format!("{kind:?}")).or_default().push(name);
            }
            for (kind, names) in count {
                println!("{kind}: {} ({})", names.len(), names.join(" "));
            }
            return Ok(());
        }
    }
    if wanted.first().is_some_and(|w| w == "galop") {
        // Les bipèdes de la faune de ces mondes, à leur pointe : là où deux pieds voisins au repos
        // s'écartent le plus.
        for world in &wanted[1..] {
            for beast in draw(world.parse()?, 20, &Reference::of(&families::fan_wing()?)) {
                let recipe = &beast.recipe;
                let mesh = build(recipe, Quality::Baked)?;
                if feet(&mesh.skeleton) != 2 {
                    continue;
                }
                let name = format!("biped-{world}-{}", beast.number);
                let top = Capabilities::of(recipe).ground.sprint_mm_s as f64 / 1000.0;
                for (k, pose) in walk(recipe, &mesh.skeleton, Some(top))?.iter().enumerate() {
                    write_obj(&folder.join(format!("{name}-walk-{k}.obj")), &mesh, pose)?;
                }
                println!("{name}: {} kg, {top} m/s", Body::of(recipe).mass_g / 1000);
            }
        }
        return Ok(());
    }
    for (name, recipe, kind) in &bodies {
        if !wanted.is_empty() && !wanted.iter().any(|w| w == name) {
            continue;
        }
        let mesh = match kind {
            Some(kind) => build_with_head(recipe, *kind, Quality::Baked)?,
            None => build(recipe, Quality::Baked)?,
        };
        let still = vec![Affine3A::IDENTITY; mesh.skeleton.bones.len()];
        write_obj(&folder.join(format!("{name}.obj")), &mesh, &still)?;
        write_bones(&folder.join(format!("{name}.json")), recipe, &mesh.skeleton)?;
        let poses = walk(recipe, &mesh.skeleton, None)?;
        for (k, pose) in poses.iter().enumerate() {
            write_obj(&folder.join(format!("{name}-walk-{k}.obj")), &mesh, pose)?;
        }
        println!(
            "{name}: {} kg, {} triangles",
            Body::of(recipe).mass_g / 1000,
            mesh.triangle_count()
        );
    }
    Ok(())
}

/// Le maillage habillé, ses globes en plus : Godot les pose à part.
fn with_eyes(dressed: &Dressed) -> CreatureMesh {
    let mut mesh = dressed.mesh.clone();
    for eye in &dressed.eyes {
        let base = mesh.positions.len() as u32;
        let (rows, turns) = (12u32, 20u32);
        for i in 0..=rows {
            for k in 0..turns {
                let (high, wide) = (PI * i as f32 / rows as f32).sin_cos();
                let (sin, cos) = (TAU * k as f32 / turns as f32).sin_cos();
                let way = Vec3::new(high * cos, wide, high * sin);
                mesh.positions.push(eye.center + way * eye.radius);
                mesh.weights.push(mesh.weights[0]);
            }
        }
        for i in 0..rows {
            for k in 0..turns {
                let at = |i: u32, k: u32| base + i * turns + k % turns;
                let [a, b, c, d] = [at(i, k), at(i, k + 1), at(i + 1, k), at(i + 1, k + 1)];
                mesh.indices.extend([a, b, c, b, d, c]);
            }
        }
    }
    mesh
}

/// Un nom court, ce qu'on en dit et sa recette.
type Beast = (String, String, Recipe);

/// `2312` : les vingt bêtes de ce monde. Un dossier, puis des numéros : ses recettes, ou celles-là seulement.
fn beasts(sources: &[String]) -> Result<Vec<Beast>, Box<dyn Error>> {
    let [source, only @ ..] = sources else {
        return Err("a world or a folder of recipes".into());
    };
    let mut list = Vec::new();
    if let Ok(world) = source.parse() {
        for beast in draw(world, 20, &Reference::of(&families::fan_wing()?)) {
            let told = format!("{} {} {:?}", beast.number, beast.breed, beast.front);
            list.push((format!("{:02}", beast.number), told, beast.recipe));
        }
    } else {
        for entry in std::fs::read_dir(source)? {
            let path = entry?.path();
            if path.extension().is_some_and(|e| e == "recipe") {
                let name = path.file_stem().unwrap_or_default().to_string_lossy();
                let recipe = creature_core::decode(&std::fs::read(&path)?)?;
                list.push((name.to_string(), format!("espece {name}"), recipe));
            }
        }
    }
    list.retain(|(name, ..)| only.is_empty() || only.contains(name));
    list.sort_by(|a, b| a.0.cmp(&b.0));
    Ok(list)
}

/// Quatre bêtes à la fois.
fn muzzles(folder: &Path, list: &[Beast]) -> Result<(), String> {
    let next = std::sync::atomic::AtomicUsize::new(0);
    let rows = std::sync::Mutex::new(vec![String::new(); list.len()]);
    let work = || -> Result<(), String> {
        loop {
            let i = next.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
            let Some((name, told, recipe)) = list.get(i) else {
                return Ok(());
            };
            let mesh = build(recipe, Quality::Baked).map_err(|e| format!("{told}: {e:?}"))?;
            let row = write_face(folder, name, told, mesh).map_err(|e| e.to_string())?;
            rows.lock().map_err(|e| e.to_string())?[i] = row;
        }
    };
    std::thread::scope(|scope| {
        let all: Vec<_> = (0..4).map(|_| scope.spawn(work)).collect();
        all.into_iter()
            .try_for_each(|w| w.join().map_err(|_| "a worker panicked".to_string())?)
    })?;
    let rows = rows.into_inner().map_err(|e| e.to_string())?;
    let all = format!("[{}]\n", rows.join(",\n"));
    std::fs::write(folder.join("faces.json"), all).map_err(|e| e.to_string())
}

/// Le corps et ses yeux en OBJ ; rend où est sa tête, en JSON.
fn write_face(
    folder: &Path,
    name: &str,
    label: &str,
    mesh: CreatureMesh,
) -> Result<String, Box<dyn Error>> {
    let still = vec![Affine3A::IDENTITY; mesh.skeleton.bones.len()];
    let bones = mesh.skeleton.bones.iter();
    let axis = bones.filter(|b| b.kind == SegmentKind::Axis);
    let rank = |b: &Bone| b.tail.z + 0.5 * b.tail.y;
    let head = *axis
        .max_by(|a, b| rank(a).total_cmp(&rank(b)))
        .ok_or("no head")?;
    let worn = mesh.skeleton.head;
    let kind = worn.map(|face| (face.kind, face.form));
    // Au-delà d'un crâne à trompe, deux maillons.
    let trunk = worn.is_some_and(|face| face.form == Form::Trunk);
    let above = |b: &Bone| b.parent.map(|p| mesh.skeleton.bones[p]);
    let nape = above(&head).and_then(|b| above(&b)).filter(|_| trunk);
    let nape = nape.unwrap_or(head).head;
    let dressed = dress(mesh, &QUIET);
    let file = format!("face-{name}.obj");
    write_obj(&folder.join(&file), &with_eyes(&dressed), &still)?;
    println!("{label}: {kind:?}, nostril {:?}", dressed.nostril);
    Ok(format!(
        "{{\"file\": \"{file}\", \"label\": \"{label} {kind:?}\", \"nape\": {:?}, \"tip\": {:?}, \"mouth\": {:?}}}",
        nape.to_array(),
        head.tail.to_array(),
        dressed.mouth
    ))
}

fn write_bones(path: &Path, recipe: &Recipe, skeleton: &Skeleton) -> Result<(), Box<dyn Error>> {
    let mut out = format!(
        "{{\"mass_kg\": {:.1}, \"lift\": {}, \"bones\": [",
        Body::of(recipe).mass_g as f64 / 1000.0,
        skeleton.ground_lift()
    );
    for (i, b) in skeleton.bones.iter().enumerate() {
        let comma = if i == 0 { "" } else { "," };
        write!(
            out,
            "{comma}\n{{\"head\": {:?}, \"tail\": {:?}, \"r\": [{}, {}], \"limb\": {}, \"side\": \"{:?}\"}}",
            b.head.to_array(),
            b.tail.to_array(),
            b.radius_head,
            b.radius_tail,
            b.kind == creature_core::SegmentKind::Limb,
            b.side
        )?;
    }
    out.push_str("]}\n");
    Ok(std::fs::write(path, out)?)
}

/// Combien d'os de patte finissent au sol.
fn feet(skeleton: &Skeleton) -> usize {
    let low = -skeleton.ground_lift();
    let limbs = skeleton
        .bones
        .iter()
        .filter(|b| b.kind == SegmentKind::Limb);
    limbs
        .filter(|b| b.tail.y - b.radius_tail < 0.97 * low)
        .count()
}

/// Matrices de peau de six instants d'un cycle, le corps ramené à l'origine. Sans vitesse donnée,
/// un pas tranquille.
fn walk(
    recipe: &Recipe,
    skeleton: &Skeleton,
    speed: Option<f64>,
) -> Result<Vec<Vec<Affine3A>>, Box<dyn Error>> {
    let plan = Arc::new(BodyPlan::read(recipe, skeleton)?);
    let able = Capabilities::of(recipe);
    let capsules = Flesh::bare(&plan);
    let mut rig = Rig::new(Arc::clone(&plan), Ability::of(&able), capsules)?;
    let flat = &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y));
    let whim = &mut || Glance {
        pause: 9.0,
        to: [0.0, 0.0],
    };
    let mut motion = Motion {
        breath: 1.0,
        ..Motion::default()
    };
    // Le même pas à toutes les tailles (nombre de Froude).
    motion.speed = speed.unwrap_or_else(|| rig.gait().speed_at(0.12));
    rig.reset(&motion, flat);
    let mut cycle = 1.0;
    let mut poses = Vec::new();
    let mut image = 0;
    while poses.len() < POSES {
        motion.position[1] += (motion.speed * STEP) as f32;
        rig.advance(&motion, STEP, None, flat, whim);
        if image == WARM_UP {
            cycle = (1.0 / rig.gait().frequency.max(0.05)).min(6.0);
        }
        let due = WARM_UP + (poses.len() as f64 * cycle / POSES as f64 / STEP) as usize;
        if image >= WARM_UP && image >= due {
            let back = Vec3::new(0.0, 0.0, -motion.position[1]);
            let frames = rig.pose().iter().zip(&skeleton.bones);
            poses.push(
                frames
                    .map(|(frame, bone)| {
                        let posed = Affine3A {
                            matrix3: Mat3A::from(frame.basis),
                            translation: (frame.origin + back).into(),
                        };
                        posed * bone.rest_global.inverse()
                    })
                    .collect(),
            );
        }
        image += 1;
    }
    Ok(poses)
}

fn write_obj(path: &Path, mesh: &CreatureMesh, pose: &[Affine3A]) -> Result<(), Box<dyn Error>> {
    let mut obj = String::new();
    for p in mesh.deform(pose) {
        writeln!(obj, "v {} {} {}", p.x, p.y, p.z)?;
    }
    for t in mesh.indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| i + 1);
        writeln!(obj, "f {a} {b} {c}")?;
    }
    Ok(std::fs::write(path, obj)?)
}
