//! Le contour plein d'une bête (spec 035, règle 43, lot B2).

use creature_core::tissue::{Veil, VeilKind};
use creature_core::{Direction, Recipe, SegmentKind};
use creature_mesh::anatomy::pieces;
use creature_mesh::fauna::{hunter_body, HunterKind};
use creature_mesh::glam::Vec3;
use creature_mesh::heads::Head;
use creature_mesh::outline::{outline, Outline, Veils};
use creature_mesh::species::{draw, species_of, Climate, Habitat, Reference};
use creature_mesh::{families, mammals, samples, Skeleton};

/// Tous les bâtis de la faune (`fauna/breeds.rs`), sauf ceux des seuls chasseurs, que `hunter_body` tire.
/// Un bâti neuf s'ajoute ici.
const BREEDS: [&str; 42] = [
    "ant",
    "badger",
    "bounder",
    "browser",
    "bruin",
    "bulwark",
    "burrower",
    "camelid",
    "courser",
    "delver",
    "duiker",
    "glider",
    "grazer",
    "hellbender",
    "hound",
    "hulk",
    "jerboa",
    "loper",
    "mantis",
    "monitor",
    "newt",
    "otter",
    "pelican",
    "prowler",
    "ratite",
    "rooter",
    "scarab",
    "scolopendra",
    "scorpion",
    "sloper",
    "soarer",
    "spider",
    "springer",
    "stalker",
    "stilt",
    "strider",
    "tatou",
    "tortoise",
    "trundler",
    "wader",
    "wallower",
    "weasel",
];

/// Un corps de chaque bâti, les chasseurs, les corps du joueur, et deux mondes entiers.
fn everyone() -> Vec<(String, Recipe)> {
    let player = Reference::of(&families::fan_wing().unwrap());
    let climate = Climate {
        habitat: Habitat::from_code(4).unwrap(),
        fat: 1,
        fur: 1,
        limbs: 1,
    };
    let mut all: Vec<(String, Recipe)> = Vec::new();
    for breed in BREEDS {
        // Un bâti ne tient pas à tous les niveaux ni à toutes les graines.
        let found = (0..600).find_map(|k| {
            let level = [0, -1, 1][k as usize % 3];
            species_of(breed, k / 3, None, climate, level, &player)
        });
        let found = found.unwrap_or_else(|| panic!("{breed}: no body"));
        all.push((breed.into(), found.recipe));
    }
    for (kind, (min, max)) in
        (HunterKind::ALL.into_iter()).zip([(10_000, 13_000), (6_000, 8_500), (8_000, 11_000)])
    {
        for seed in 0..4 {
            let body = hunter_body(kind, seed, min, max);
            all.push((format!("{kind:?} {seed}"), body));
        }
    }
    let known = (families::all().unwrap().into_iter()).chain(samples::all().unwrap());
    let beasts = [mammals::runner(), mammals::heavy(), mammals::digger()].map(Result::unwrap);
    for (k, body) in known.chain(beasts).enumerate() {
        all.push((format!("model {k}"), body));
    }
    for world in [3, 41] {
        for s in draw(world, 20, &player) {
            all.push((format!("{world}/{} {}", s.number, s.breed), s.recipe));
        }
    }
    all
}

type Point = [f64; 2];

fn turn(a: Point, b: Point, c: Point) -> f64 {
    (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
}

fn sides(shape: &Outline) -> Vec<[Point; 2]> {
    let mut sides = Vec::new();
    for ring in &shape.rings {
        for (k, a) in ring.iter().enumerate() {
            sides.push([*a, ring[(k + 1) % ring.len()]].map(|p| p.map(f64::from)));
        }
    }
    sides
}

/// Aire du plein : les bords comptent en plus, les jours en moins.
fn full(shape: &Outline) -> f64 {
    let half = |[a, b]: &[Point; 2]| 0.5 * (a[0] * b[1] - a[1] * b[0]);
    sides(shape).iter().map(half).sum()
}

fn assert_sound(shape: &Outline, told: &str) {
    assert!(!shape.rings.is_empty(), "{told}: nothing drawn");
    for ring in &shape.rings {
        assert!(ring.len() > 2, "{told}: a ring of {}", ring.len());
        assert!(ring.iter().flatten().all(|v| v.is_finite()), "{told}");
    }
    let sides = sides(shape);
    assert!(
        (16..1_500).contains(&sides.len()),
        "{told}: {}",
        sides.len()
    );
    for (k, [a, b]) in sides.iter().enumerate() {
        assert_ne!(a, b, "{told}: a side without length");
        for [c, d] in &sides[k + 1..] {
            let crossed = turn(*a, *b, *c) * turn(*a, *b, *d) < 0.0
                && turn(*c, *d, *a) * turn(*c, *d, *b) < 0.0;
            assert!(!crossed, "{told}: {a:?} {b:?} crosses {c:?} {d:?}");
        }
    }
    // Les triangles couvrent le plein, et rien d'autre.
    let points: Vec<Point> = (shape.rings.iter().flatten())
        .map(|p| p.map(f64::from))
        .collect();
    let mut filled = 0.0;
    for t in &shape.triangles {
        let [a, b, c] = t.map(|i| points[i as usize]);
        assert!(turn(a, b, c) > 0.0, "{told}: a triangle inside out");
        filled += 0.5 * turn(a, b, c);
    }
    let full = full(shape);
    assert!(full > 0.0, "{told}: inside out");
    assert!(
        (filled / full - 1.0).abs() < 1e-3,
        "{told}: {filled} {full}"
    );
}

/// Hauteur et longueur des capsules du squelette, ailes exclues. La tête compte telle que [`creature_mesh::heads`] la
/// construit : un crâne, un museau ou un bec dépasse son os, c'est voulu.
fn frame(recipe: &Recipe) -> [f32; 2] {
    let skeleton = Skeleton::of(recipe);
    let skull = built_head(&skeleton);
    let bones = skeleton.bones;
    let limb = |i: usize| bones[i].kind == SegmentKind::Limb;
    let root = |mut i: usize| {
        while let Some(p) = bones[i].parent.filter(|p| limb(*p)) {
            i = p;
        }
        i
    };
    let tissue = |i: usize| &recipe.segments()[bones[i].source].tissue;
    let of = |r: usize| {
        (0..bones.len())
            .filter(move |i| limb(*i))
            .filter(move |i| root(*i) == r)
    };
    let flies = |i: usize| {
        let sail = |k: usize| {
            let kind = tissue(k).veil.map(|v| v.kind);
            matches!(kind, Some(VeilKind::Membrane | VeilKind::Plumage))
        };
        limb(i) && of(root(i)).any(sail) && of(root(i)).all(|k| tissue(k).claws.is_none())
    };
    let mut low = [f32::MAX; 2];
    let mut high = [f32::MIN; 2];
    for (_, b) in bones.iter().enumerate().filter(|(i, _)| !flies(*i)) {
        for (p, r) in [(b.head, b.radius_head), (b.tail, b.radius_tail)] {
            for (k, v) in [p.y, p.z].into_iter().enumerate() {
                low[k] = low[k].min(v - r);
                high[k] = high[k].max(v + r);
            }
        }
    }
    for (p, [up, along]) in skull {
        for (k, (v, r)) in [(p.y, up), (p.z, along)].into_iter().enumerate() {
            low[k] = low[k].min(v - r);
            high[k] = high[k].max(v + r);
        }
    }
    [high[0] - low[0], high[1] - low[1]]
}

/// Une tête, en longueurs de son os, au plus : le type le plus long en fait 1,6.
const LONGEST: f32 = 1.65;

/// Les sphères des formes pleines de la tête : centre, puis rayon vers le haut et vers l'avant.
fn built_head(skeleton: &Skeleton) -> Vec<(Vec3, [f32; 2])> {
    const STEPS: usize = 12;
    let bones = &skeleton.bones;
    let axis = (0..bones.len()).filter(|i| bones[*i].kind == SegmentKind::Axis);
    let tip = axis.max_by(|a, b| bones[*a].tail.z.total_cmp(&bones[*b].tail.z));
    let (Some(_), Some(tip)) = (skeleton.head, tip) else {
        return Vec::new();
    };
    // Le crâne se construit sur les mesures de `Head` : sans ce plafond, une tête deux fois trop longue passerait.
    let long =
        (skeleton.head.and_then(|f| Head::of(f, tip, &bones[tip]))).map_or(0.0, |h| h.long());
    let bone = bones[tip].head.distance(bones[tip].tail);
    assert!(
        long <= LONGEST * bone,
        "a head of {long:.3} on a bone of {bone:.3}"
    );
    let pieces = pieces(skeleton, 0.0);
    let own = pieces.iter().map(|(shape, _)| shape);
    own.filter(|s| !s.carve && s.bone == tip)
        .flat_map(|s| {
            (0..=STEPS).map(|k| {
                let t = k as f32 / STEPS as f32;
                let (centre, r) = s.spine(t);
                let tall = s.sections[0].height * (1.0 - t) + s.sections[1].height * t;
                (centre, [r * tall, r])
            })
        })
        .collect()
}

/// Le plus gros rayon de l'axe là où la chair peut le dépasser : à son point le plus haut, ou sous le plus haut
/// du contour (le garrot, la croupe, la tête).
fn summit(recipe: &Recipe, shape: &Outline) -> f32 {
    let bones = Skeleton::of(recipe).bones;
    let axis = bones.iter().filter(|b| b.kind == SegmentKind::Axis);
    let ends: Vec<(Vec3, f32)> = axis
        .flat_map(|b| [(b.head, b.radius_head), (b.tail, b.radius_tail)])
        .collect();
    let top = shape.rings.iter().flatten();
    let top = top.max_by(|a, b| a[1].total_cmp(&b[1])).unwrap()[0];
    let high = ends.iter().map(|(p, r)| p.y + r).fold(f32::MIN, f32::max);
    let near = ends
        .iter()
        .map(|(p, _)| (p.z - top).abs())
        .fold(f32::MAX, f32::min);
    let at_top = |(p, r): &&(Vec3, f32)| p.y + r >= high || (p.z - top).abs() <= near;
    ends.iter()
        .filter(at_top)
        .map(|(_, r)| *r)
        .fold(0.0, f32::max)
}

/// Épaisseur du tronc d'une bête basse, sur sa hauteur.
const DEEP: f32 = 0.3;

/// La plus forte épaisseur du tronc.
fn depth(recipe: &Recipe) -> f32 {
    let bones = Skeleton::of(recipe).bones;
    let axis = bones.iter().filter(|b| b.kind == SegmentKind::Axis);
    axis.map(|b| 2.0 * b.radius_head.max(b.radius_tail))
        .fold(0.0, f32::max)
}

/// Chaque bête a un contour fermé, sans croisement, rempli juste ; et ses mesures sont celles de ses os, à
/// 5 % : sa hauteur contre leur hauteur, sa longueur contre leur longueur.
///
/// Une exception, le garrot et la croupe d'une bête basse, dont le tronc fait au moins trois dixièmes de la hauteur
/// ([`DEEP`]) : la chair du dos passe au-dessus de la vertèbre qu'elle couvre, d'une demi-épaisseur de cet os au
/// plus. Deux contours sur cinq au plus en ont besoin.
#[test]
fn every_beast_has_a_sound_outline_at_its_own_size() {
    let all = everyone();
    let mut wrong: Vec<String> = Vec::new();
    let mut withers = 0;
    for (name, recipe) in &all {
        let [height, length] = frame(recipe);
        for veils in [Veils::Bare, Veils::Drawn] {
            let shape = outline(recipe, veils);
            assert_sound(&shape, &format!("{name} {veils:?}"));
            let (up, along) = (shape.height - height, shape.length - length);
            if along.abs() > 0.05 * length {
                wrong.push(format!("{name}: length {} for {length}", shape.length));
            }
            let deep = depth(recipe) >= DEEP * height;
            if deep && up > 0.05 * height && up < 0.5 * summit(recipe, &shape) {
                withers += 1;
            } else if up.abs() > 0.05 * height {
                wrong.push(format!(
                    "{name}: height {} for {height}, length {length}",
                    shape.height
                ));
            }
        }
    }
    let count = 2 * all.len();
    println!("{count} outlines, {withers} with withers past 5 %");
    assert!(withers * 5 <= 2 * count, "{withers} of {count} past 5 %");
    assert!(wrong.is_empty(), "off their bones:\n{}", wrong.join("\n"));
}

#[test]
fn the_same_recipe_gives_the_same_outline() {
    for recipe in families::all().unwrap() {
        for veils in [Veils::Bare, Veils::Drawn] {
            assert_eq!(outline(&recipe, veils), outline(&recipe.clone(), veils));
        }
    }
}

/// Une toile ajoute du plein à qui vole, sans changer la taille annoncée ; elle ne change rien aux autres.
#[test]
fn veils_fill_the_wings_and_nothing_else() {
    let of = |recipe: &Recipe| [Veils::Bare, Veils::Drawn].map(|v| outline(recipe, v));
    let [bare, drawn] = of(&families::fan_wing().unwrap());
    assert!(full(&drawn) > 1.3 * full(&bare));
    let near = |a: f32, b: f32| (a / b - 1.0).abs() < 0.005;
    assert!(near(bare.height, drawn.height) && near(bare.length, drawn.length));
    let [bare, drawn] = of(&samples::quadruped().unwrap());
    assert_eq!(bare, drawn);
}

/// La tête est du côté des `x` positifs, et les pieds sont au sol.
#[test]
fn beasts_face_forward_with_their_feet_on_the_ground() {
    let shape = outline(&samples::quadruped().unwrap(), Veils::Drawn);
    let points = || shape.rings.iter().flatten();
    let top = points().max_by(|a, b| a[1].total_cmp(&b[1])).unwrap();
    assert!(top[0] > 0.0, "the head is at {top:?}");
    let low = points().map(|p| p[1]).fold(f32::MAX, f32::min);
    assert!(low.abs() < 0.03 * shape.height, "the feet are at {low}");
}

/// Le bas du contour.
fn sole(shape: &Outline) -> f32 {
    let points = shape.rings.iter().flatten();
    points.map(|p| p[1]).fold(f32::MAX, f32::min)
}

/// Des membres levés ne portent rien : c'est le ventre qui est au sol.
#[test]
fn a_body_with_no_leg_lies_on_the_ground() {
    let mut segments = samples::quadruped().unwrap().segments().to_vec();
    for limb in segments.iter_mut().filter(|s| s.kind == SegmentKind::Limb) {
        limb.direction = Direction::from_vector([500, 1_000, 0]).unwrap();
    }
    let recipe = Recipe::new(segments).unwrap();
    let shape = outline(&recipe, Veils::Drawn);
    assert_sound(&shape, "no leg");
    let low = sole(&shape);
    assert!(low.abs() < 0.03 * shape.height, "the belly is at {low}");
}

/// Une toile trop large pour la grille n'est pas coupée au bord : les os seuls.
#[test]
fn a_veil_far_wider_than_the_body_is_left_out() {
    let mut segments = samples::quadruped().unwrap().segments().to_vec();
    for s in &mut segments {
        s.length = (s.length / 8).max(20);
        s.radius_start = (s.radius_start / 8).max(3);
        s.radius_end = (s.radius_end / 8).max(3);
    }
    let with = |width: u16| {
        let mut segments = segments.clone();
        let axis = segments.iter_mut().find(|s| s.kind == SegmentKind::Axis);
        axis.unwrap().tissue.veil = Some(Veil {
            kind: VeilKind::Fin,
            width_start: width,
            width_end: width,
        });
        let recipe = Recipe::new(segments).unwrap();
        [Veils::Bare, Veils::Drawn].map(|v| outline(&recipe, v))
    };
    let [bare, drawn] = with(60);
    assert!(full(&drawn) > full(&bare), "a small fin shows");
    let [bare, drawn] = with(4_000);
    assert_sound(&drawn, "a huge fin");
    assert_eq!(bare, drawn);
}
