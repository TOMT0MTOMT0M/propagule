//! La table d'une espèce (spec 054, annexe, § 2) : ce que la règle sait de la chair d'un corps, et de la
//! bouche d'un mangeur. Lue sur la peau complète, une fois par espèce, dans le fil qui la bâtit.
//!
//! Elle part de flottants, donc d'une machine à l'autre elle peut différer d'un millimètre : celle de
//! l'hôte fait foi.

use super::place::{is_grounded, written_at, Hide, Ring, Touched, MOST_ALONG};
use super::{lay, BodyPlan, Flesh, Rest, Touch};
use crate::{Dressed, Stop};
use creature_core::carrion::{
    BoneFlesh, FleshTable, Mouth, MouthShape, Spot, BEARINGS, MOST_BONES, PLACES, SECTORS,
};
use creature_core::Recipe;
use fast_surface_nets::glam::Vec3;
use std::f32::consts::TAU;

/// Cuirasse, en mm, à partir de laquelle une peau est épaisse à percer.
const THICK_ARMOR: u8 = 3;
/// Part des sommets d'un os laissée de côté à chaque bout, en centièmes : un seul sommet égaré ferait la borne.
const STRAYS: usize = 1;
/// Moins de sommets que cela : les bornes de l'os sont ses deux bouts.
const FEWEST: usize = 8;

// L'os dessiné, tel que `bone_view.gd` le montre, en parts du rayon de la recette.
const SHAFT: f32 = 0.22;
const SHAFT_LONG: f32 = 0.11;
/// Où est le flanc des côtes, en part de ce qu'il y a de l'axe à la peau. La planche du banc E0 l'a fixé : c'est là
/// que l'image les montre, donc là que la gueule s'arrête. L'image prend ce nombre, jamais un autre.
pub const RIB_UNDER: f32 = 0.84;
/// La même part au bord de l'échine, d'où elles partent.
const RIB_ROOT: f32 = 0.62;
/// Où elles commencent et finissent, en radians au-dessus de l'horizontale.
const RIBS_FROM: f32 = 1.32;
const RIBS_TO: f32 = -0.9;
/// Les lombes, sans côtes : du bout des transverses, à mi-hauteur, jusqu'à la pointe des épines, en parts du rayon.
/// De là au flanc, les muscles du dos s'amincissent jusqu'à la paroi du ventre.
const LOIN_FROM: f32 = 0.125 * TAU;
const LOIN: (f32, f32) = (0.52, 0.7);
/// Le crâne, à la nuque puis au bout.
const SKULL: (f32, f32) = (0.58, 0.2);
/// Un bassin, une omoplate : une lame.
const BLADE: f32 = 0.2;
/// Au ventre, aucune côte : la gueule perce une paroi de cette part, jamais la cavité.
const BELLY_WALL: f32 = 0.2;
/// L'os dessiné reste sous la peau : au plus cette part de ce qu'il y a entre elle et l'axe.
const INSIDE: f32 = 0.85;

/// Ouverture d'une gueule, en radians, et ce qu'elle écarte les lèvres, en part de la bouche.
const GAPE: f32 = 0.42;
/// Où la largeur de la mâchoire se lit, de la lèvre (0) à la commissure (1) : le tiers avant. Ce sont les dents
/// de devant qui laissent le bord d'une morsure ; plus loin, la joue élargirait l'empreinte.
const JAW_AT: [f32; 4] = [0.08, 0.16, 0.25, 0.33];
/// Aucune bouche ni aucune chair ne passe ce nombre, en mm.
const MOST_MM: f32 = 3_000.0;
const MOST_EDGE: f32 = 30_000.0;

/// Ce qui arrête une gueule au bout de la chair. Pour la règle c'est tout un : il n'y a plus de chair (couche 2).
/// L'image y montre un os, des côtes, ou le sombre derrière une paroi.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Bottom {
    Bone,
    Ribs,
    Wall,
}

/// Le fond sous ce tour de cet os, en millièmes.
pub fn bottom(plan: &BodyPlan, bone: usize, turn_pm: f32) -> Bottom {
    let lift = lift(turn_pm);
    if !plan.trunk.contains(&bone) {
        Bottom::Bone
    } else if plan.ribbed().contains(&bone) {
        if lift < RIBS_TO {
            Bottom::Wall
        } else {
            Bottom::Ribs
        }
    } else if lift < LOIN_FROM {
        Bottom::Wall
    } else {
        Bottom::Bone
    }
}

/// D'un tour du tronc à une hauteur au-dessus de l'horizontale, en radians.
fn lift(turn_pm: f32) -> f32 {
    let turn = turn_pm.rem_euclid(1_000.0);
    0.25 * TAU - turn.min(1_000.0 - turn) * 0.001 * TAU
}

/// La table de ce corps. `dressed` : la peau complète, jamais une ébauche. `is_scaled` : couverture en
/// écailles ou en plaques, que la recette ne dit pas. `None` : calcul arrêté, aucune patte ni tronc lisible,
/// aucune chair, ou trop d'os. Pas de table, pas de prise.
pub fn body_flesh(
    recipe: &Recipe,
    dressed: &Dressed,
    is_scaled: bool,
    stop: &Stop,
) -> Option<FleshTable> {
    let mesh = &dressed.mesh;
    let mut plan = BodyPlan::read(recipe, &mesh.skeleton).ok()?;
    let eyes: Vec<usize> = dressed.eyes.iter().map(|eye| eye.bone).collect();
    plan.find_mast(&eyes);
    let placed = mesh.layout.segments();
    let count = plan.bones.len();
    if count > MOST_BONES || count != placed.len() || stop.raised() {
        return None;
    }
    let reader = Reader::new(plan, Hide::of(mesh), dressed.head);
    let mut hits = Vec::with_capacity(count);
    let mut bones = Vec::with_capacity(count);
    for (i, segment) in placed.iter().enumerate() {
        if stop.raised() {
            return None;
        }
        let along_pm = reader.bounds(i);
        let armor = recipe.segments()[segment.source].tissue.armor_mm;
        let mut bone = BoneFlesh {
            parent: segment.parent.map(|p| p as u8),
            length_mm: segment.length.clamp(1, i32::from(u16::MAX)) as u16,
            bone_mm: whole(reader.shaft(i), 1.0),
            along_pm,
            flesh_cm3: reader.volume(i),
            thick: is_scaled || armor >= THICK_ARMOR,
            spots: [[Spot::default(); SECTORS]; PLACES],
        };
        let found = reader.spots(i, &mut bone);
        bones.push(bone);
        hits.push(found);
    }
    let held = reader.hide.points.iter().zip(&mesh.weights);
    let touch = Touch::of(
        &reader.plan,
        held.map(|(p, w)| (*p, usize::from(w.bones[0]))),
    );
    let mut lying_mm = [[0; BEARINGS]; 2];
    for (flank, edges) in lying_mm.iter_mut().enumerate() {
        if stop.raised() {
            return None;
        }
        let posed = reader.laid(&touch, flank);
        *edges = edge(&posed);
        for (bone, found) in bones.iter_mut().zip(&hits) {
            let spots = bone.spots.iter_mut().flatten().zip(found);
            for (spot, touched) in spots {
                spot.grounded[flank] = touched.is_some_and(|t| reader.is_down(t, &posed));
            }
        }
    }
    let table = FleshTable { bones, lying_mm };
    table.is_sound().then_some(table)
}

/// La bouche de ce corps. Toujours une réponse : sans crâne, celle de la recette, en trou.
pub fn eater_mouth(dressed: &Dressed) -> Mouth {
    let mesh = &dressed.mesh;
    let skull = crate::anatomy::head(&mesh.skeleton);
    let shape = skull.as_ref().map_or(MouthShape::Hole, |h| h.mouth_shape());
    // Sous une trompe, la recette pose une bouche à la mesure de son bout : c'est la fente du crâne qui mord.
    let trunk = skull.as_ref().filter(|head| head.has_trunk());
    let [lip, corner] = match trunk {
        Some(head) => head.slit(),
        None => {
            let [z, y, long, slope] = dressed.mouth;
            // La commissure d'une fente courbe : `slit_height` de `skin_body.gdshaderinc` à son bout ouvert.
            let [sag, open] = dressed.smile;
            let slope = slope - 4.0 * sag * (1.0 - open);
            [
                Vec3::new(0.0, y, z),
                Vec3::new(0.0, y + slope * long, z - long),
            ]
        }
    };
    let bones = &mesh.skeleton.bones;
    let read = skull.as_ref().and_then(|_| jaw(dressed, lip, corner));
    let wide = read.unwrap_or_else(|| bones.get(dressed.head).map_or(0.0, |b| 2.0 * b.radius_tail));
    let long = lip.distance(corner);
    Mouth {
        jaw_mm: whole(wide, 1.0),
        mouth_mm: whole(long, 1.0),
        gape_mm: whole(2.0 * long * (0.5 * GAPE).sin(), 1.0),
        shape,
    }
}

/// L'écart des deux flancs sur la ligne des lèvres, le plus grand du tiers avant de la bouche.
fn jaw(dressed: &Dressed, lip: Vec3, corner: Vec3) -> Option<f32> {
    let mesh = &dressed.mesh;
    let triangles = mesh.indices.as_chunks::<3>().0.iter();
    let near: Vec<[Vec3; 3]> = triangles
        .map(|t| t.map(|i| mesh.positions[i as usize]))
        .filter(|t| {
            // Rien d'autre que ce qui touche la bande de la bouche.
            let (low, high) = (lip.min(corner), lip.max(corner));
            let under = t[0].max(t[1]).max(t[2]);
            let over = t[0].min(t[1]).min(t[2]);
            under.y >= low.y && under.z >= low.z && over.y <= high.y && over.z <= high.z
        })
        .collect();
    let wide = JAW_AT.iter().filter_map(|part| {
        let from = lip.lerp(corner, *part);
        let flank = |way: Vec3| {
            let hits = near.iter().filter_map(|t| cross(from, way, *t));
            hits.map(|h| h.0).reduce(f32::min)
        };
        Some(flank(Vec3::X)? + flank(Vec3::NEG_X)?)
    });
    wide.reduce(f32::max)
}

/// Un corps au repos, lu os par os.
struct Reader {
    plan: BodyPlan,
    hide: Hide,
    rings: Vec<Ring>,
    /// Les triangles que porte chaque os.
    faces: Vec<Vec<usize>>,
    skull: usize,
}

impl Reader {
    fn new(plan: BodyPlan, hide: Hide, skull: usize) -> Self {
        let mut faces = vec![Vec::new(); plan.bones.len()];
        for (k, face) in hide.faces.iter().enumerate() {
            if let Some(own) = faces.get_mut(face.bone as usize) {
                own.push(k);
            }
        }
        Self {
            rings: (0..plan.bones.len()).map(|i| Ring::of(&plan, i)).collect(),
            plan,
            hide,
            faces,
            skull,
        }
    }

    /// D'où à où l'os porte de la peau, en millièmes de sa longueur.
    fn bounds(&self, i: usize) -> [i16; 2] {
        let corners = self.faces[i]
            .iter()
            .flat_map(|k| self.hide.faces[*k].corners);
        let mut along: Vec<f32> = corners
            .map(|c| self.rings[i].read(self.hide.points[c as usize]).0)
            .collect();
        if along.len() < FEWEST {
            return [0, 1_000];
        }
        along.sort_by(f32::total_cmp);
        let stray = along.len() * STRAYS / 100;
        let ends = [along[stray], along[along.len() - 1 - stray]];
        let [low, high] = ends.map(|v| v.round().clamp(-MOST_ALONG, MOST_ALONG) as i16);
        if low < high {
            [low, high]
        } else {
            [0, 1_000]
        }
    }

    /// Le rayon de l'os dessiné, au milieu de son fût.
    fn shaft(&self, i: usize) -> f32 {
        let bone = &self.plan.bones[i];
        let mean = 0.5 * (bone.radius_head + bone.radius_tail) as f32;
        (mean * SHAFT).min(bone.length as f32 * SHAFT_LONG)
    }

    /// De l'axe au fond de la chair, vers ce tour, sous une peau à `skin` de l'axe.
    fn core(&self, i: usize, (along, turn): (f32, f32), skin: f32) -> f32 {
        let bone = &self.plan.bones[i];
        let t = (along * 0.001).clamp(0.0, 1.0);
        let mix = |(a, b): (f32, f32), t: f32| a + (b - a) * t;
        let r = mix((bone.radius_head as f32, bone.radius_tail as f32), t);
        let wall = skin * (1.0 - BELLY_WALL);
        let lift = lift(turn);
        let loin = !self.plan.ribbed().contains(&i);
        let core = match bottom(&self.plan, i, turn) {
            _ if i == self.skull => r * mix(SKULL, t),
            Bottom::Wall if loin => mix((wall, r * LOIN.0), (lift / LOIN_FROM).max(0.0)),
            Bottom::Wall => wall,
            Bottom::Ribs => {
                let part = (RIBS_FROM - lift) / (RIBS_FROM - RIBS_TO);
                let bow = (part.max(0.0) * 0.375 * TAU).sin();
                skin * mix((RIB_ROOT, RIB_UNDER), bow)
            }
            Bottom::Bone if self.plan.trunk.contains(&i) => r * mix(LOIN, lift / LOIN_FROM - 1.0),
            Bottom::Bone if bone.fused => r * BLADE,
            Bottom::Bone => self.shaft(i),
        };
        core.min(INSIDE * skin)
    }

    /// La chair que porte l'os, en cm³ : sous chaque triangle, le coin qui va de la peau à l'axe, moins
    /// l'os. Chaque triangle est à un seul os : rien n'est compté deux fois.
    fn volume(&self, i: usize) -> u32 {
        let ring = &self.rings[i];
        let under = self.faces[i].iter().map(|k| {
            let [a, b, c] = self.hide.corners(*k, &self.hide.points);
            let area = (b - a).cross(c - a) * 0.5;
            let middle = (a + b + c) / 3.0;
            let off = middle - ring.head;
            let out = off - ring.axis * off.dot(ring.axis);
            let skin = out.length().max(1e-6);
            let core = self.core(i, ring.read(middle), skin) / skin;
            f64::from(0.5 * out.dot(area) * (1.0 - core * core))
        });
        (under.sum::<f64>() * 1e6).round().clamp(0.0, 4e9) as u32
    }

    /// De ce point de l'axe à la peau de l'os, dans cette direction, et où.
    fn skin(&self, i: usize, from: Vec3, way: Vec3) -> Option<(f32, Touched)> {
        let hits = self.faces[i].iter().filter_map(|k| {
            let (far, parts) = cross(from, way, self.hide.corners(*k, &self.hide.points))?;
            Some((far, Touched { face: *k, parts }))
        });
        hits.reduce(|a, b| if b.0 < a.0 { b } else { a })
    }

    /// Les 40 points de l'os ; rend le triangle touché par chacun, dans l'ordre de `spots`.
    fn spots(&self, i: usize, bone: &mut BoneFlesh) -> Vec<Option<Touched>> {
        let ring = &self.rings[i];
        let mut found = Vec::with_capacity(PLACES * SECTORS);
        let along: [i16; PLACES] = std::array::from_fn(|place| bone.along_of(place));
        for (row, along) in bone.spots.iter_mut().zip(along) {
            let along = f32::from(along);
            let from = ring.point(along);
            for (sector, spot) in row.iter_mut().enumerate() {
                let turn = 125.0 * sector as f32;
                let hit = self.skin(i, from, ring.way(turn));
                if let Some((skin, touched)) = hit {
                    let flesh = skin - self.core(i, (along, turn), skin);
                    let way = self.hide.smooth_normal(touched) * 127.0;
                    *spot = Spot {
                        at_mm: written_at(self.hide.at(touched, &self.hide.points)),
                        way: way.round().to_array().map(|v| v as i8),
                        flesh_mm: whole(flesh, 0.0),
                        has_skin: true,
                        grounded: [false; 2],
                    };
                }
                found.push(hit.map(|h| h.1));
            }
        }
        found
    }

    /// La peau du corps couché à plat sur ce flanc, à l'origine, tourné vers +Z.
    fn laid(&self, touch: &Touch, flank: usize) -> Vec<Vec3> {
        let rest = Rest {
            at: Vec3::ZERO,
            heading: 0.0,
            side: if flank == 0 { -1.0 } else { 1.0 },
            seed: 0,
        };
        let flat = &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y));
        let laid = lay(&self.plan, &Flesh::bare(&self.plan), touch, &rest, flat);
        self.hide.posed(&self.plan, &laid.pose)
    }

    fn is_down(&self, touched: Touched, posed: &[Vec3]) -> bool {
        let high = self.hide.at(touched, posed).y;
        let hip = self.plan.hip_height as f32;
        is_grounded(high, self.hide.normal(touched.face, posed), hip)
    }
}

/// Le point le plus loin du centre dans chaque direction, à 15° près : 0 vers +Z, puis vers +X.
fn edge(posed: &[Vec3]) -> [u16; BEARINGS] {
    let mut far = [0.0_f32; BEARINGS];
    for p in posed {
        let turn = p.x.atan2(p.z) / TAU * BEARINGS as f32;
        let k = turn.round().rem_euclid(BEARINGS as f32) as usize % BEARINGS;
        far[k] = far[k].max(p.x.hypot(p.z));
    }
    far.map(|f| (f * 1_000.0).ceil().min(MOST_EDGE) as u16)
}

/// Où le rayon sort par ce triangle : la distance et la part de chaque coin. Une face vue de dehors ne compte
/// pas.
fn cross(from: Vec3, way: Vec3, [a, b, c]: [Vec3; 3]) -> Option<(f32, [f32; 3])> {
    let (e, f) = (b - a, c - a);
    let normal = e.cross(f);
    let out = normal.dot(way);
    // Presque rasant : rien à lire.
    if out <= 1e-3 * normal.length() {
        return None;
    }
    let far = (a - from).dot(normal) / out;
    let off = from + way * far - a;
    let size = normal.length_squared();
    let v = off.cross(f).dot(normal) / size;
    let w = e.cross(off).dot(normal) / size;
    // Un cheveu de marge : un rayon qui passe juste sur une arête ne traverse pas la peau.
    let inside = v >= -1e-4 && w >= -1e-4 && v + w <= 1.0 + 1e-4;
    (far > 0.0 && inside).then_some((far, [1.0 - v - w, v, w]))
}

/// Des mètres aux millimètres, entre `least` et la borne commune.
fn whole(metres: f32, least: f32) -> u16 {
    (metres * 1_000.0).round().clamp(least, MOST_MM) as u16
}

#[cfg(test)]
mod tests {
    use super::super::bite_tests::bodies;
    use super::*;

    /// « Plus de chair » dans la table veut dire que la gueule est au fond, entre les points aussi : sur un os,
    /// des côtes ou la paroi du ventre.
    #[test]
    fn the_end_of_the_flesh_is_the_real_bottom() {
        let mut seen: [Vec<f32>; 3] = Default::default();
        for (recipe, skin) in bodies() {
            let table = body_flesh(&recipe, &skin, false, &Stop::default()).unwrap();
            let plan = BodyPlan::read(&recipe, &skin.mesh.skeleton).unwrap();
            let reader = Reader::new(plan, Hide::of(&skin.mesh), skin.head);
            for (i, bone) in table.bones.iter().enumerate() {
                for step in 0..9 {
                    let along = bone.along_of(0) + (bone.along_of(4) - bone.along_of(0)) / 8 * step;
                    for turn in (0..1_000).step_by(25) {
                        let ring = &reader.rings[i];
                        let way = ring.way(f32::from(turn));
                        let Some((far, _)) = reader.skin(i, ring.point(f32::from(along)), way)
                        else {
                            continue;
                        };
                        let Some(near) = bone.near(along, turn) else {
                            continue;
                        };
                        let place = (f32::from(along), f32::from(turn));
                        let flesh = far - reader.core(i, place, far);
                        let gap = (f32::from(near.flesh_mm) * 0.001 - flesh) / far;
                        seen[bottom(&reader.plan, i, place.1) as usize].push(gap.abs());
                    }
                }
            }
        }
        for (gaps, what) in seen.iter_mut().zip(["bone", "ribs", "wall"]) {
            gaps.sort_by(f32::total_cmp);
            let at = |part: usize| gaps[gaps.len() * part / 100];
            println!(
                "{what}: {} places, gap 50 {} 90 {} 99 {}",
                gaps.len(),
                at(50),
                at(90),
                at(99)
            );
            assert!(at(50) < 0.05 && at(90) < 0.2, "{what}");
        }
    }

    /// Les lombes : au dos des vertèbres, au flanc et au ventre la paroi ; et la cage s'arrête où l'image l'arrête.
    #[test]
    fn a_loin_has_no_ribs() {
        for (recipe, skin) in bodies() {
            let plan = BodyPlan::read(&recipe, &skin.mesh.skeleton).unwrap();
            let ribs = |i: usize| (0..1_000).any(|t| bottom(&plan, i, t as f32) == Bottom::Ribs);
            for (k, &i) in plan.trunk.iter().enumerate() {
                assert_eq!(ribs(i), plan.trunk.len() < 3 || k > 0);
                let ends = [0.0, 250.0, 500.0].map(|turn| bottom(&plan, i, turn));
                let loin = [Bottom::Bone, Bottom::Wall, Bottom::Wall];
                let chest = [Bottom::Ribs, Bottom::Ribs, Bottom::Wall];
                assert_eq!(ends, if ribs(i) { chest } else { loin });
            }
            assert_eq!(bottom(&plan, plan.head, 500.0), Bottom::Bone);
        }
    }
}
