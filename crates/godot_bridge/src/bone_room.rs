//! Ce que chaque os porte de la peau ou d'une nappe au repos : la boucle par sommet de
//! `godot/creature/scripts/living_skin.gd` (`_met_here`), au bit près. La boîte de tri en découle.

use godot::prelude::*;

use crate::creature::CreatureBody;

/// Coins, par os, des sommets qu'il porte ; à l'envers (`INFINITY` puis `-INFINITY`) s'il n'en porte
/// aucun. Quatre places par sommet. `None` si les tableaux ne vont pas ensemble.
fn met(points: &[Vector3], bones: &[i32], weights: &[f32]) -> Option<(Vec<Vector3>, Vec<Vector3>)> {
    if [bones.len(), weights.len()] != [points.len() * 4; 2] {
        return None;
    }
    let (mut low, mut high) = (Vec::new(), Vec::new());
    let slots = bones.as_chunks::<4>().0.iter();
    let slots = slots.zip(weights.as_chunks::<4>().0);
    for (point, (bones, weights)) in points.iter().zip(slots) {
        for (bone, weight) in bones.iter().zip(weights) {
            if *weight <= 0.0 {
                continue;
            }
            let bone = usize::try_from(*bone).ok()?;
            if bone >= low.len() {
                low.resize(bone + 1, Vector3::splat(f32::INFINITY));
                high.resize(bone + 1, Vector3::splat(-f32::INFINITY));
            }
            low[bone] = each(low[bone], *point, |a, b| if a < b { a } else { b });
            high[bone] = each(high[bone], *point, |a, b| if a > b { a } else { b });
        }
    }
    Some((low, high))
}

/// Comme `Vector3.min` et `Vector3.max` du moteur : à égalité, le second. `f32::min` laisse le signe
/// d'un zéro au hasard.
fn each(a: Vector3, b: Vector3, pick: impl Fn(f32, f32) -> f32) -> Vector3 {
    Vector3::new(pick(a.x, b.x), pick(a.y, b.y), pick(a.z, b.z))
}

#[godot_api(secondary)]
impl CreatureBody {
    /// Ce que chaque os porte au repos : `low` et `high`, les coins de sa boîte (à l'envers : rien), et
    /// `swell`, le plus grand gonflement de `muscle`. `points`, `bones`, `weights` : une peau ou une
    /// nappe, quatre places par sommet. Vide si les tableaux ne vont pas ensemble.
    #[func]
    fn bone_room(
        points: PackedVector3Array,
        bones: PackedInt32Array,
        weights: PackedFloat32Array,
        muscle: PackedVector2Array,
    ) -> VarDictionary {
        let Some((low, high)) = met(points.as_slice(), bones.as_slice(), weights.as_slice()) else {
            godot_error!("CreatureBody.bone_room : des tableaux ne vont pas ensemble");
            return VarDictionary::new();
        };
        let swell =
            (muscle.as_slice().iter())
                .fold(0.0_f32, |most, one| if most > one.y { most } else { one.y });
        vdict! {
            "low" => &PackedVector3Array::from(low),
            "high" => &PackedVector3Array::from(high),
            "swell" => swell,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn each_bone_holds_the_box_of_its_weighted_vertices() {
        let points = [Vector3::new(1.0, -2.0, 0.0), Vector3::new(-1.0, 3.0, -0.0)];
        let bones = [2, 0, 5, 0, 2, 2, 0, 0];
        let weights = [0.7, 0.3, 0.0, 0.0, 0.5, 0.5, 0.0, 0.0];
        let (low, high) = met(&points, &bones, &weights).unwrap();
        // Un os sans poids n'agrandit pas la liste ; un os sauté reste à l'envers.
        assert_eq!(low.len(), 3);
        assert_eq!((low[0], high[0]), (points[0], points[0]));
        assert!(low[1].x > high[1].x);
        assert_eq!(low[2], Vector3::new(-1.0, -2.0, 0.0));
        assert_eq!(high[2], Vector3::new(1.0, 3.0, 0.0));
        // À égalité, le dernier venu : le zéro négatif du second point.
        assert!(low[2].z.is_sign_negative() && high[2].z.is_sign_negative());
        assert!(met(&points, &bones[..4], &weights).is_none());
    }
}
