//! Les os de rendu des rayons d'aile : quel sommet suit quel tronçon de rayon. C'est la boucle par
//! sommet de `godot/locomotion/veil_rig.gd` (`add_bones`), au bit près : `GDScript` y mêle des vecteurs
//! en `f32` et des nombres en `f64`, et les mêmes passages de l'un à l'autre sont gardés ici.

use godot::builtin::Vector3;

/// Un os d'un rayon au repos.
struct Link {
    head: Vector3,
    way: Vector3,
    length: f64,
}

/// Un rayon : ses os de la racine au bout, son premier os de rendu, sa longueur.
pub(crate) struct Ray {
    links: Vec<Link>,
    first: i32,
    length: f64,
}

impl Ray {
    /// `None` si un os n'existe pas.
    pub(crate) fn new(
        chain: &[i32],
        heads: &[Vector3],
        tails: &[Vector3],
        first: i32,
        length: f32,
    ) -> Option<Self> {
        let link = |bone: &i32| {
            let bone = usize::try_from(*bone).ok()?;
            let (head, tail) = (*heads.get(bone)?, *tails.get(bone)?);
            let along = minus(tail, head);
            Some(Link {
                head,
                way: unit(along),
                length: f64::from(dot(along, along).sqrt()),
            })
        };
        Some(Self {
            links: chain.iter().map(link).collect::<Option<_>>()?,
            first,
            length: f64::from(length),
        })
    }

    /// Place du point le long du rayon, de 0 à 1 (`_seat`).
    fn seat(&self, point: Vector3) -> f64 {
        let (mut best, mut gap, mut before) = (0.0, f64::INFINITY, 0.0);
        for link in &self.links {
            let t = f64::from(dot(minus(point, link.head), link.way));
            let t = t.clamp(0.0, link.length);
            let step = t as f32;
            let near = Vector3::new(
                link.head.x + link.way.x * step,
                link.head.y + link.way.y * step,
                link.head.z + link.way.z * step,
            );
            let away = minus(near, point);
            let away = f64::from(dot(away, away));
            if away < gap {
                gap = away;
                best = before + t;
            }
            before += link.length;
        }
        best / self.length
    }
}

/// Confie aux os de rendu la peau que portent les rayons. `rays` : chaque rayon et ses os ; `joints` :
/// les rangs où un rayon ploie, le dernier au bout. Quatre places par sommet.
pub(crate) fn share_out(
    points: &[Vector3],
    bones: &mut [i32],
    weights: &[f32],
    rays: &[(Vec<i32>, Ray)],
    joints: &[i32],
) {
    let mut owner: Vec<Option<&Ray>> = Vec::new();
    for (chain, ray) in rays {
        for bone in chain.iter().filter_map(|b| usize::try_from(*b).ok()) {
            if owner.len() <= bone {
                owner.resize(bone + 1, None);
            }
            owner[bone] = Some(ray);
        }
    }
    let rows = f64::from(joints.last().copied().unwrap_or(0));
    let inner = joints.get(1..joints.len().saturating_sub(1));
    let inner = inner.unwrap_or_default();
    let slots = bones.as_chunks_mut::<4>().0.iter_mut();
    let slots = slots.zip(weights.as_chunks::<4>().0);
    for (point, (bones, weights)) in points.iter().zip(slots) {
        for (bone, weight) in bones.iter_mut().zip(weights) {
            let ray = usize::try_from(*bone).ok().and_then(|b| *owner.get(b)?);
            let Some(ray) = ray.filter(|_| *weight > 0.0) else {
                continue;
            };
            let seat = ray.seat(*point) * rows;
            let passed = (inner.iter())
                .take_while(|joint| seat > f64::from(**joint))
                .count();
            *bone = ray.first + passed as i32;
        }
    }
}

/// Les os et les poids que lit le shader de peau : un os de rang `limit` ou plus n'y compte pas.
pub(crate) fn for_shader(bones: &[i32], weights: &[f32], limit: i32) -> (Vec<f32>, Vec<f32>) {
    let held = bones
        .iter()
        .map(|b| if *b >= limit { 0.0 } else { *b as f32 });
    let pull = (bones.iter().zip(weights)).map(|(b, w)| if *b >= limit { 0.0 } else { *w });
    (held.collect(), pull.collect())
}

fn minus(a: Vector3, b: Vector3) -> Vector3 {
    Vector3::new(a.x - b.x, a.y - b.y, a.z - b.z)
}

fn dot(a: Vector3, b: Vector3) -> f32 {
    a.x * b.x + a.y * b.y + a.z * b.z
}

/// Comme `Vector3.normalized()` du moteur, qui divise : multiplier par l'inverse change le dernier bit.
fn unit(v: Vector3) -> Vector3 {
    let square = dot(v, v);
    if square == 0.0 {
        return Vector3::ZERO;
    }
    let length = square.sqrt();
    Vector3::new(v.x / length, v.y / length, v.z / length)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Deux os bout à bout sur l'axe x, 2 m en tout ; os 1 et 2, rendus par les os 10 à 13.
    fn ray() -> (Vec<i32>, Ray) {
        let heads = [Vector3::ZERO, Vector3::ZERO, Vector3::new(1.0, 0.0, 0.0)];
        let ends = [1.0, 1.0, 2.0].map(|x| Vector3::new(x, 0.0, 0.0));
        let chain = vec![1, 2];
        let ray = Ray::new(&chain, &heads, &ends, 10, 2.0).unwrap();
        (chain, ray)
    }

    #[test]
    fn a_vertex_follows_the_stretch_it_sits_on() {
        // Joints à 3/9, 5/9 et 7/9 de 2 m : 0,67, 1,11 et 1,56 m.
        let points = [-1.0, 0.6, 0.7, 1.2, 1.6, 9.0].map(|x| Vector3::new(x, 0.3, 0.0));
        let mut bones = [1, 0, 2, 5].repeat(points.len());
        let weights = [0.5, 0.3, 0.2, 0.0].repeat(points.len());
        share_out(&points, &mut bones, &weights, &[ray()], &[0, 3, 5, 7, 9]);
        let found: Vec<_> = bones.chunks(4).map(<[i32]>::to_vec).collect();
        let kept = [10, 10, 11, 12, 13, 13].map(|b| vec![b, 0, b, 5]);
        assert_eq!(found, kept);
    }

    #[test]
    fn a_weightless_slot_keeps_its_bone_and_a_missing_bone_is_refused() {
        let mut bones = [1, 1, 1, 1];
        let weights = [1.0, 0.0, 0.0, 0.0];
        share_out(
            &[Vector3::ZERO],
            &mut bones,
            &weights,
            &[ray()],
            &[0, 3, 5, 7, 9],
        );
        assert_eq!(bones, [10, 1, 1, 1]);
        assert!(Ray::new(&[7], &[Vector3::ZERO], &[Vector3::ZERO], 0, 1.0).is_none());
    }

    #[test]
    fn the_shader_never_sees_a_render_bone() {
        let (held, pull) = for_shader(&[3, 79, 80, 95], &[0.4, 0.3, 0.2, 0.1], 80);
        assert_eq!(held, [3.0, 79.0, 0.0, 0.0]);
        assert_eq!(pull, [0.4, 0.3, 0.0, 0.0]);
    }
}
