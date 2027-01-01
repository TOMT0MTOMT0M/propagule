//! La table de chair et la bouche de chaque corps, puis l'aller-retour d'une place sur sa peau couchée
//! (spec 054).
//!
//! `cargo run --release -p creature_mesh --example carrion -- <dossier de .recipe>…` : les corps du joueur,
//! puis chaque recette des dossiers. `--mouths=<sortie.tsv> --diets=<especes.csv>` : aussi la bouche de chaque
//! mangeur de chair. Rend une ligne par corps, puis une ligne de verdict.

use creature_core::carrion::{FleshTable, Grip};
use creature_core::{decode, Recipe, SplitMix64, Stats};
use creature_mesh::glam::Vec3;
use creature_mesh::rig::{body_flesh, eater_mouth, lay, BodyPlan, Flesh, Hide, Maw, Rest, Touch};
use creature_mesh::{build, dress, families, Dressed, Pattern, Quality, Stop};
use std::error::Error;
use std::path::PathBuf;
use std::time::Instant;

/// Le motif ne change pas la peau.
const PLAIN: Pattern = Pattern {
    feed: 0.037,
    kill: 0.0605,
    axis: 1.0,
    steps: 0,
    seed: 1,
};
/// La mâchoire retenue sur la planche des bouches, en mm, au tiers avant : espèce du monde 1, largeur.
const BOARD: [(&str, u16); 5] = [("15", 180), ("47", 165), ("49", 78), ("03", 66), ("21", 42)];
/// Les cous à regarder : un creux y descend jusqu'à l'os.
const NECKS: [&str; 3] = ["31", "15", "03"];
/// Triangles tirés par pose.
const DRAWN: usize = 150;

fn main() -> Result<(), Box<dyn Error>> {
    let mut all: Vec<(String, Recipe)> = Vec::new();
    for (name, recipe) in ["fan", "slab", "stilts", "beads"]
        .iter()
        .zip(families::all()?)
    {
        all.push((name.to_string(), recipe));
    }
    let (mut mouths, mut diets) = (None, Vec::new());
    for arg in std::env::args().skip(1) {
        if let Some(path) = arg.strip_prefix("--mouths=") {
            mouths = Some(PathBuf::from(path));
            continue;
        }
        if let Some(path) = arg.strip_prefix("--diets=") {
            // Le relevé des espèces : une ligne chacune, dans l'ordre des recettes ; le régime en cinquième.
            let told = std::fs::read_to_string(path)?;
            let diet = |line: &str| line.split(',').nth(4).unwrap_or_default().to_string();
            diets = told.lines().skip(1).map(diet).collect();
            continue;
        }
        let folder = arg;
        let files = std::fs::read_dir(folder)?.map(|f| f.map(|f| f.path()));
        let mut files: Vec<PathBuf> = files.collect::<Result<_, _>>()?;
        files.retain(|f| f.extension().is_some_and(|e| e == "recipe"));
        files.sort();
        for file in files {
            let name = file.file_stem().unwrap_or_default().to_string_lossy();
            let recipe = decode(&std::fs::read(&file)?).map_err(|e| format!("{name}: {e:?}"))?;
            all.push((name.into_owned(), recipe));
        }
    }
    println!("body kg ms laying bones bare | flesh dm3, of body pm | spots left right down pm | jaw mouth gape shape | trip far, lost pm | gap mm 50 95 max, refused pm, wider | strip stiff kept pm, over under 95 mm, us");
    let mut rows = vec!["body\tdiet\tmass_g\tjaw_mm\tmouth_mm\tgape_mm\tshape".to_string()];
    let (mut without, mut worst_trip, mut refused, mut slowest) = (0, 0.0_f32, 0, 0);
    for (name, recipe) in &all {
        let skin = dress(build(recipe, Quality::Baked)?, &PLAIN);
        let start = Instant::now();
        let table = body_flesh(recipe, &skin, false, &Stop::default());
        let mouth = eater_mouth(&skin);
        let took = start.elapsed().as_millis();
        slowest = slowest.max(took);
        let diet = name.parse().ok().and_then(|n: usize| diets.get(n));
        rows.push(format!(
            "{name}\t{}\t{}\t{}\t{}\t{}\t{:?}",
            diet.map_or("Player", String::as_str),
            Stats::of(recipe).mass_g,
            mouth.jaw_mm,
            mouth.mouth_mm,
            mouth.gape_mm,
            mouth.shape
        ));
        let Some(table) = table else {
            println!("{name}: NO TABLE");
            without += 1;
            continue;
        };
        let stats = Stats::of(recipe);
        let trip = trips(recipe, &skin, &table)?;
        let strip = strips(recipe, &skin, &table)?;
        let spots = table.bones.iter().flat_map(|b| b.spots.iter().flatten());
        let spots: Vec<_> = spots.filter(|s| s.has_skin).collect();
        let down = |flank: usize| spots.iter().filter(|s| s.grounded[flank]).count() * 1_000;
        let bare = table.bones.iter().filter(|b| b.flesh_cm3 == 0).count();
        println!(
            "{name} {:.0} {took} {} {} {bare} | {:.1} {} | {} {} {} | {} {} {} {:?} | {:.0} {} | {} {} {} {} {:?} | {} {} {} {} {}",
            stats.mass_g as f64 * 1e-3,
            trip.laying,
            table.bones.len(),
            table.flesh_cm3() as f64 * 1e-3,
            table.flesh_cm3() * 1_000 / stats.mass_g.max(1),
            spots.len(),
            down(0) / spots.len().max(1),
            down(1) / spots.len().max(1),
            mouth.jaw_mm,
            mouth.mouth_mm,
            mouth.gape_mm,
            mouth.shape,
            trip.far * 1_000.0,
            trip.lost,
            trip.gaps[trip.gaps.len() / 2],
            trip.gaps[trip.gaps.len() * 95 / 100],
            trip.gaps[trip.gaps.len() - 1],
            trip.refused,
            trip.wider,
            strip.stiff,
            strip.kept,
            strip.over[strip.over.len() * 95 / 100],
            strip.under[strip.under.len() * 95 / 100],
            strip.slow,
        );
        if let Some((_, board)) = BOARD.iter().find(|(number, _)| number == name) {
            let off = (i32::from(mouth.jaw_mm) - i32::from(*board)) * 100 / i32::from(*board);
            let told = if off.abs() > 15 { "TO EXPLAIN" } else { "ok" };
            println!(
                "  JAW {name}: {} mm, board {board}, {off:+} % {told}",
                mouth.jaw_mm
            );
        }
        if name == NECKS[0] {
            trunk(recipe, &skin, &table)?;
            crossed(recipe, &skin, &table)?;
        }
        if NECKS.contains(&name.as_str()) {
            necks(recipe, &skin, &table)?;
        }
        worst_trip = worst_trip.max(trip.far);
        refused = refused.max(trip.refused);
    }
    if let Some(path) = mouths {
        // Les mangeurs de chair et le joueur : la règle cale dessus sa bouche médiane.
        let grazes = |row: &&String| row.contains("\tGrazer\t") || row.contains("\tSmallPrey\t");
        let kept: Vec<&String> = rows.iter().filter(|row| !grazes(row)).collect();
        let kept: Vec<&str> = kept.into_iter().map(String::as_str).collect();
        std::fs::write(path, kept.join("\n") + "\n")?;
    }
    println!(
        "CARRION: {} bodies, {without} without table, worst trip {:.0} mm, most refused {refused} pm, slowest {slowest} ms",
        all.len(),
        worst_trip * 1_000.0
    );
    Ok(())
}

/// La chair du cou à mi-os, en mm : à la nuque, au flanc gauche, à la gorge ; puis l'épaisseur du cou en travers.
fn necks(recipe: &Recipe, skin: &Dressed, table: &FleshTable) -> Result<(), Box<dyn Error>> {
    let plan = BodyPlan::read(recipe, &skin.mesh.skeleton)?;
    for &i in &plan.neck {
        let bone = &table.bones[i];
        let middle = bone.along_of(2);
        let flesh = [0, 250, 500].map(|turn| bone.near(middle, turn).map(|near| near.flesh_mm));
        println!(
            "  NECK bone {i}: nape, flank, throat {flesh:?} mm, across {:?}, bone {} mm",
            bone.across_mm(middle, 250),
            bone.bone_mm
        );
    }
    Ok(())
}

/// La chair du tronc à mi-os, de la croupe au garrot : en dm³, puis en mm au dos, au flanc et au ventre.
fn trunk(recipe: &Recipe, skin: &Dressed, table: &FleshTable) -> Result<(), Box<dyn Error>> {
    let plan = BodyPlan::read(recipe, &skin.mesh.skeleton)?;
    for &i in &plan.trunk {
        let bone = &table.bones[i];
        let flesh = [0, 125, 250, 500].map(|turn| {
            let near = bone.near(bone.along_of(2), turn);
            near.map(|near| near.flesh_mm)
        });
        println!(
            "  TRUNK bone {i}, ribs {}: {:.1} dm3, back, high flank, flank, belly {flesh:?} mm",
            plan.ribbed().contains(&i),
            f64::from(bone.flesh_cm3) * 1e-3
        );
    }
    Ok(())
}

/// La lanière de la table, mesurée sur la vraie peau : ce que l'image devrait couper.
#[derive(Default)]
struct Strips {
    /// Ce que la table garde de trop, et ce qu'elle perd, en mm, triés.
    over: Vec<i64>,
    under: Vec<i64>,
    /// Part de la lanière voulue qui reste, en millièmes : sans céder, puis en cédant.
    stiff: u64,
    kept: u64,
    /// Le plus long calcul, en microsecondes.
    slow: u128,
}

/// Des prises au hasard sur un corps couché à gauche, la gueule dans un sens au hasard.
fn strips(recipe: &Recipe, skin: &Dressed, table: &FleshTable) -> Result<Strips, Box<dyn Error>> {
    let plan = BodyPlan::read(recipe, &skin.mesh.skeleton)?;
    let hide = Hide::of(&skin.mesh);
    let lift = Vec3::Y * skin.mesh.skeleton.ground_lift();
    let points: Vec<Vec3> = skin.mesh.positions.iter().map(|p| *p + lift).collect();
    let mut chance = SplitMix64::new(11);
    let mut all = Strips::default();
    // La peau seule : où elle touche le sol, la vraie ne le dit pas.
    let mut table = table.clone();
    for spot in table
        .bones
        .iter_mut()
        .flat_map(|b| b.spots.iter_mut().flatten())
    {
        spot.grounded = [false; 2];
    }
    let (mut wanted, mut stiff, mut kept) = (0, 0, 0);
    for _ in 0..DRAWN {
        let corner = chance.range(0, skin.mesh.indices.len() as i32 / 3 - 1) as usize * 3;
        let corners = [0, 1, 2].map(|k| skin.mesh.indices[corner + k] as usize);
        let at = corners.iter().map(|i| points[*i]).sum::<Vec3>() / 3.0;
        let out = corners.iter().map(|i| skin.mesh.normals[*i]).sum::<Vec3>();
        let out = out.normalize_or(Vec3::Y);
        let turn = chance.range(0, 999) as f32 * 0.001 * std::f32::consts::TAU;
        let side = out.any_orthonormal_vector();
        let way = side * turn.cos() + out.cross(side) * turn.sin();
        let maw = Maw {
            at,
            ahead: way,
            up: out,
        };
        let Some(place) = hide.under(&plan, &points, maw, |_| -10.0) else {
            continue;
        };
        let bone = &table.bones[place.bone];
        let Some(across) = bone.across_mm(place.along_pm, place.turn_pm) else {
            continue;
        };
        // La gueule d'un loup de ce poids-là, bornée au corps comme la règle le fait.
        let wide = (across * 4 / 5).min(160);
        let grip = Grip {
            bone: place.bone,
            at_mm: place.at_mm,
            way: place.way,
            long_mm: wide,
            tear_mm: 2 * wide,
        };
        let start = Instant::now();
        let strip = table.strip(grip, 1);
        all.slow = all.slow.max(start.elapsed().as_micros());
        let real = |way: [i8; 3], tear: u16| {
            let way = Vec3::from(way.map(f32::from)).normalize_or_zero();
            let ahead = (way - out * way.dot(out)).normalize_or(side);
            held(&points, &skin.mesh.normals, [at, out, ahead], wide, tear)
        };
        let gap = i64::from(strip.tear_mm) - i64::from(real(strip.way, strip.tear_mm));
        let more = i64::from(real(strip.way, grip.tear_mm)) - i64::from(strip.tear_mm);
        all.over.push(gap);
        all.under.push(more.max(0));
        wanted += u64::from(grip.tear_mm);
        stiff += u64::from(real(place.way, grip.tear_mm));
        kept += u64::from(strip.tear_mm);
    }
    all.over.push(0);
    all.under.push(0);
    all.over.sort_unstable();
    all.under.sort_unstable();
    all.stiff = stiff * 1_000 / wanted.max(1);
    all.kept = kept * 1_000 / wanted.max(1);
    Ok(all)
}

/// Ce que la vraie peau porte de cette lanière, en mm, sur sa ligne du milieu : la peau se suit tous les 10 mm, et
/// s'arrête où elle a tourné de plus de 60°, ou à plus de 50 mm de tout sommet.
fn held(
    points: &[Vec3],
    normals: &[Vec3],
    [at, out, ahead]: [Vec3; 3],
    long: u16,
    tear: u16,
) -> u16 {
    let (mut high, mut kept) = (0.0, 0);
    let half = i32::from(long) / 2;
    let whole = half + i32::from(tear);
    let mut y = 0;
    while y < whole {
        y = (y + 10).min(whole);
        let over = at - ahead * (y as f32 * 0.001);
        let near = points.iter().zip(normals).filter_map(|(p, n)| {
            let off = *p - over;
            let up = off.dot(out);
            let flat = (off - out * up).length();
            (n.dot(out) > 0.0 && (up - high).abs() < 0.1).then_some((flat, up, n.dot(out)))
        });
        let Some((flat, up, facing)) = near.min_by(|a, b| a.0.total_cmp(&b.0)) else {
            break;
        };
        if y > half && (flat > 0.05 || facing < 0.5) {
            break;
        }
        (high, kept) = (up, y);
    }
    (kept - half).max(0) as u16
}

/// Une lanière en travers du flanc, puis en travers d'une cuisse : ce que la table en garde, et la vraie peau.
fn crossed(recipe: &Recipe, skin: &Dressed, table: &FleshTable) -> Result<(), Box<dyn Error>> {
    let plan = BodyPlan::read(recipe, &skin.mesh.skeleton)?;
    let lift = Vec3::Y * skin.mesh.skeleton.ground_lift();
    let points: Vec<Vec3> = skin.mesh.positions.iter().map(|p| *p + lift).collect();
    for (what, bone) in [("flank", plan.ribbed()[0]), ("thigh", plan.legs[0].upper)] {
        let spots = table.bones[bone].spots[2].iter();
        // Le point qui regarde le plus vers la droite : en l'air, corps couché à gauche.
        let Some(spot) = spots.filter(|s| s.has_skin).min_by_key(|s| s.way[0]) else {
            continue;
        };
        let out = Vec3::from(spot.way.map(f32::from)).normalize();
        let along = (plan.bones[bone].tail - plan.bones[bone].head).normalize();
        let across = out.cross(along).normalize_or(Vec3::Y);
        let grip = Grip {
            bone,
            at_mm: spot.at_mm,
            way: (across * 127.0).round().to_array().map(|v| v as i8),
            long_mm: 100,
            tear_mm: 250,
        };
        let strip = table.strip(grip, -1);
        let at = Vec3::from(spot.at_mm.map(f32::from)) * 0.001;
        let real = |way: [i8; 3], tear: u16| {
            let way = Vec3::from(way.map(f32::from));
            let ahead = (way - out * way.dot(out)).normalize_or(across);
            held(
                &points,
                &skin.mesh.normals,
                [at, out, ahead],
                grip.long_mm,
                tear,
            )
        };
        let turned = Vec3::from(strip.way.map(f32::from))
            .normalize()
            .angle_between(across);
        println!(
            "  STRIP across the {what}: 250 mm wanted, skin holds {} straight; head yields {:.0} degrees, {} mm kept, skin holds {}",
            real(grip.way, 250),
            turned.to_degrees(),
            strip.tear_mm,
            real(strip.way, 250)
        );
    }
    Ok(())
}

struct Trips {
    /// Le pire aller-retour, en mètres, et les visées sans réponse, en millièmes.
    far: f32,
    lost: usize,
    /// Du point touché à celui de la table, en mm, triés ; ce que la règle refuserait, en millièmes.
    gaps: Vec<i64>,
    refused: usize,
    /// Ce que refuserait une borne plus large, en millièmes : 100 mm ou un tiers, 120 mm ou la moitié.
    wider: [usize; 2],
    /// Le plus long couchage, en ms : la table en fait deux.
    laying: u128,
}

/// Le corps couché sur ses deux flancs, à plat et à 15° : une gueule à un centimètre de triangles tirés au
/// hasard, la place qu'elle trouve, puis cette place remontrée.
fn trips(recipe: &Recipe, skin: &Dressed, table: &FleshTable) -> Result<Trips, Box<dyn Error>> {
    let plan = BodyPlan::read(recipe, &skin.mesh.skeleton)?;
    let hide = Hide::of(&skin.mesh);
    let lift = Vec3::Y * skin.mesh.skeleton.ground_lift();
    let held = skin.mesh.positions.iter().zip(&skin.mesh.weights);
    let touch = Touch::of(
        &plan,
        held.map(|(p, w)| (*p + lift, usize::from(w.bones[0]))),
    );
    let mut chance = SplitMix64::new(7);
    let (mut far, mut lost, mut refused) = (0.0_f32, 0, 0);
    let (mut gaps, mut wider) = (Vec::new(), [0; 2]);
    let mut laying = 0;
    let mut tried = 0;
    for (side, tan) in [(-1.0, 0.0), (1.0, 0.0), (-1.0, 0.268), (1.0, 0.268_f32)] {
        let rest = Rest {
            at: Vec3::ZERO,
            heading: 0.6,
            side,
            seed: 11,
        };
        let height = |p: Vec3| -tan * p.z;
        let normal = Vec3::new(0.0, 1.0, tan).normalize();
        let ground =
            &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, height(from), from.z), normal));
        let start = Instant::now();
        let laid = lay(&plan, &Flesh::bare(&plan), &touch, &rest, ground);
        laying = laying.max(start.elapsed().as_millis());
        let posed = hide.posed(&plan, &laid.pose);
        let mut left = DRAWN;
        while left > 0 {
            let corner = chance.range(0, skin.mesh.indices.len() as i32 / 3 - 1) as usize * 3;
            let [a, b, c] = [0, 1, 2].map(|k| posed[skin.mesh.indices[corner + k] as usize]);
            let out = (b - a).cross(c - a).normalize_or_zero();
            let at = (a + b + c) / 3.0 + out * 0.01;
            // Une gueule ne vient pas de sous terre.
            if out.y < -0.5 || at.y - height(at) < 0.06 {
                left -= 1;
                continue;
            }
            left -= 1;
            tried += 1;
            let maw = Maw {
                at,
                ahead: -out,
                up: Vec3::Y,
            };
            let Some(place) = hide.under(&plan, &posed, maw, height) else {
                lost += 1;
                continue;
            };
            let Some((back, _)) = hide.show(&posed, place.at_mm) else {
                lost += 1;
                continue;
            };
            far = far.max(back.distance(place.point));
            let bone = &table.bones[place.bone];
            let near = bone.near(place.along_pm, place.turn_pm);
            let across = bone.across_mm(place.along_pm, place.turn_pm);
            let (Some(near), Some(across)) = (near, across) else {
                refused += 1;
                wider = wider.map(|w| w + 1);
                continue;
            };
            let pairs = near.at_mm.iter().zip(place.at_mm);
            let gap = pairs.map(|(a, b)| (i64::from(*a) - i64::from(b)).pow(2));
            let gap = gap.sum::<i64>().isqrt();
            refused += usize::from(gap > 60.max(i64::from(across) / 5));
            for (wider, (least, part)) in wider.iter_mut().zip([(100, 3), (120, 2)]) {
                *wider += usize::from(gap > i64::max(least, i64::from(across) / part));
            }
            gaps.push(gap);
        }
    }
    gaps.push(0);
    gaps.sort_unstable();
    Ok(Trips {
        far,
        lost: lost * 1_000 / tried.max(1),
        gaps,
        refused: refused * 1_000 / tried.max(1),
        wider: wider.map(|w| w * 1_000 / tried.max(1)),
        laying,
    })
}
