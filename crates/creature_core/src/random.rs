//! Recettes aléatoires à graine, pour les tests et les mesures. Ce n'est pas le générateur
//! d'espèces du jeu.

use crate::recipe::{
    Direction, Recipe, RecipeError, Segment, SegmentKind, LENGTH_RANGE, MAX_SEGMENTS, RADIUS_RANGE,
};
use crate::tissue::Tissue;

/// Rayon minimal tiré ici. Plus haut que la borne du format, pour que le corpus reste le même.
const THINNEST: u16 = 8;

/// SplitMix64 de Sebastiano Vigna (domaine public). Figé : changer une constante change toutes
/// les créatures tirées d'une graine.
#[derive(Clone, Debug)]
pub struct SplitMix64(u64);

impl SplitMix64 {
    pub fn new(seed: u64) -> Self {
        Self(seed)
    }

    pub fn next_u64(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    /// Entier dans `lo..=hi`.
    pub fn range(&mut self, lo: i32, hi: i32) -> i32 {
        debug_assert!(lo <= hi);
        let span = (i64::from(hi) - i64::from(lo) + 1) as u64;
        (i64::from(lo) + (self.next_u64() % span) as i64) as i32
    }

    pub fn chance(&mut self, percent: i32) -> bool {
        self.range(0, 99) < percent
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Profile {
    /// Corps crédible : tronc, queue, cou, 0 à 4 paires de pattes, bras et antennes éventuels.
    Plausible,
    /// Arbre quelconque, valeurs tirées sur toute la plage permise.
    Extreme,
}

pub fn random_recipe(seed: u64, profile: Profile) -> Recipe {
    let mut rng = SplitMix64::new(seed);
    let mut segments = match profile {
        Profile::Plausible => plausible(&mut rng),
        Profile::Extreme => extreme(&mut rng),
    };
    // Trop d'os : on retire des feuilles en fin de liste. Trop grand : on réduit. Les deux
    // finissent toujours par passer (au pire, une racine seule de longueur minimale).
    loop {
        match Recipe::new(segments.clone()) {
            Ok(recipe) => return recipe,
            Err(RecipeError::ExtentTooLarge { .. }) if segments.iter().any(is_reducible) => {
                for s in &mut segments {
                    s.length = (s.length / 4 * 3).max(LENGTH_RANGE.0);
                    s.radius_start = (s.radius_start / 4 * 3).max(THINNEST);
                    s.radius_end = (s.radius_end / 4 * 3).max(THINNEST);
                }
            }
            Err(_) => {
                segments.pop();
            }
        }
    }
}

fn is_reducible(s: &Segment) -> bool {
    s.length > LENGTH_RANGE.0
}

struct Builder(Vec<Segment>);

impl Builder {
    #[allow(clippy::too_many_arguments)]
    fn add(
        &mut self,
        parent: Option<usize>,
        kind: SegmentKind,
        mirrored: bool,
        attach: i32,
        direction: [i32; 3],
        length: i32,
        radii: (i32, i32),
    ) -> usize {
        let radius = |r: i32| r.clamp(THINNEST.into(), RADIUS_RANGE.1.into()) as u16;
        self.0.push(Segment {
            parent: parent.map(|p| p as u8),
            kind,
            mirrored,
            attach: attach as u8,
            direction: Direction::from_vector(direction)
                .unwrap_or(Direction::from_vector([0, 0, 1]).expect("non-zero vector")),
            length: length.clamp(LENGTH_RANGE.0.into(), LENGTH_RANGE.1.into()) as u16,
            radius_start: radius(radii.0),
            radius_end: radius(radii.1),
            tissue: Tissue::default_for(kind),
        });
        self.0.len() - 1
    }
}

fn plausible(rng: &mut SplitMix64) -> Vec<Segment> {
    use SegmentKind::{Axis, Limb};
    let mut b = Builder(Vec::new());
    let girth = rng.range(60, 400);
    let vary = |rng: &mut SplitMix64, v: i32, percent: i32| {
        v * rng.range(100 - percent, 100 + percent) / 100
    };

    // Tronc, du bassin vers l'avant.
    let trunk_count = rng.range(2, 5);
    let mut trunk = Vec::new();
    let mut radius = girth;
    for _ in 0..trunk_count {
        let next = vary(rng, girth, 25);
        let direction = [0, rng.range(-12, 25), 127];
        let length = vary(rng, girth * 3 / 2, 25);
        let parent = trunk.last().copied();
        let attach = if parent.is_some() { 255 } else { 0 };
        trunk.push(b.add(
            parent,
            Axis,
            false,
            attach,
            direction,
            length,
            (radius, next),
        ));
        radius = next;
    }

    // Cou et tête.
    let mut front = trunk[trunk.len() - 1];
    let lift = rng.range(20, 127);
    let neck = rng.range(1, 3);
    for _ in 0..neck {
        let next = radius * rng.range(60, 85) / 100;
        let length = vary(rng, girth, 30);
        front = b.add(
            Some(front),
            Axis,
            false,
            255,
            [0, lift, 100],
            length,
            (radius, next),
        );
        radius = next;
    }
    let head = girth * rng.range(45, 80) / 100;
    let snout = head * rng.range(35, 80) / 100;
    front = b.add(
        Some(front),
        Axis,
        false,
        255,
        [0, rng.range(-50, 10), 127],
        girth,
        (head, snout),
    );

    // Queue.
    let mut tail = trunk[0];
    let mut tail_radius = girth * 3 / 4;
    for i in 0..rng.range(0, 4) {
        let next = tail_radius * 55 / 100;
        let direction = [0, rng.range(-40, 20), -127];
        let attach = if i == 0 { 0 } else { 255 };
        tail = b.add(
            Some(tail),
            Axis,
            false,
            attach,
            direction,
            girth,
            (tail_radius, next),
        );
        tail_radius = next;
    }

    // Paires de pattes réparties sur le tronc : cuisse, jambe, pied.
    let leg_pairs = rng.range(0, 4);
    let leg = girth * rng.range(180, 420) / 100;
    let thigh = girth * rng.range(28, 50) / 100;
    let spread = rng.range(25, 80);
    let knee = rng.range(-45, 45);
    for i in 0..leg_pairs {
        let slot = if leg_pairs == 1 {
            0
        } else {
            i * (trunk_count - 1) / (leg_pairs - 1)
        };
        let shared = leg_pairs > trunk_count;
        let attach = if shared { 60 + 60 * (i % 3) } else { 128 };
        let on = trunk[slot as usize];
        let upper = b.add(
            Some(on),
            Limb,
            true,
            attach,
            [spread, -127, knee],
            leg / 2,
            (thigh, thigh * 65 / 100),
        );
        let lower = b.add(
            Some(upper),
            Limb,
            false,
            255,
            [6, -127, -knee],
            leg / 2,
            (thigh * 65 / 100, thigh * 40 / 100),
        );
        b.add(
            Some(lower),
            Limb,
            false,
            255,
            [0, -15, 127],
            thigh,
            (thigh * 45 / 100, thigh * 35 / 100),
        );
    }

    // Bras et antennes.
    if rng.chance(35) {
        let r = thigh * 60 / 100;
        let on = trunk[trunk.len() - 1];
        let upper = b.add(
            Some(on),
            Limb,
            true,
            220,
            [100, -60, 60],
            leg / 3,
            (r, r * 7 / 10),
        );
        b.add(
            Some(upper),
            Limb,
            false,
            255,
            [10, -20, 127],
            leg / 3,
            (r * 7 / 10, r / 2),
        );
    }
    if rng.chance(40) {
        let base = b.add(
            Some(front),
            Limb,
            true,
            60,
            [60, 127, 10],
            girth,
            (head / 6, head / 8),
        );
        b.add(
            Some(base),
            Limb,
            false,
            255,
            [90, 80, 60],
            girth,
            (head / 8, head / 12),
        );
    }
    b.0
}

fn extreme(rng: &mut SplitMix64) -> Vec<Segment> {
    use SegmentKind::{Axis, Limb};
    let mut b = Builder(Vec::new());
    // Certaines créatures sont minuscules et trapues, d'autres filiformes ou énormes.
    let max_length = rng.range(20, 4000);
    let max_radius = rng.range(8, 1500);
    for i in 0..rng.range(1, MAX_SEGMENTS as i32) {
        let parent = (i > 0).then(|| {
            // Une fois sur deux, on prolonge le dernier segment : cela donne de longues chaînes.
            if rng.chance(50) {
                i as usize - 1
            } else {
                rng.range(0, i - 1) as usize
            }
        });
        let on_axis = parent.is_none_or(|p| b.0[p].kind == Axis);
        let kind = if parent.is_none() || (on_axis && rng.chance(40)) {
            Axis
        } else {
            Limb
        };
        let mirrored = kind == Limb && on_axis && rng.chance(30);
        let attach = if parent.is_some() {
            rng.range(0, 255)
        } else {
            0
        };
        let direction = std::array::from_fn(|_| rng.range(-127, 127));
        let length = rng.range(20, max_length);
        let radii = (rng.range(8, max_radius), rng.range(8, max_radius));
        b.add(parent, kind, mirrored, attach, direction, length, radii);
    }
    b.0
}
