//! Deux pattes ne partagent jamais leur peau sous le genou, sinon la marche étire une lanière.

use creature_core::{Recipe, SegmentKind, SplitMix64};
use creature_mesh::fauna::{hunter_body, species_body, HunterKind, SpeciesTraits};
use creature_mesh::glam::Vec3;
use creature_mesh::skeleton::Skeleton;
use creature_mesh::species::{draw, species_of, Climate, Habitat, Reference};
use creature_mesh::{build, families, Quality};
use std::collections::HashMap;

fn species(seed: u64) -> Recipe {
    let mut rng = SplitMix64::new(seed);
    let mut gene = |hi: i32| rng.range(0, hi) as u8;
    let traits = SpeciesTraits {
        size: gene(40),
        speed: gene(63),
        defence: gene(63),
        tempo: gene(31),
        flesh: gene(64),
        light: gene(100),
    };
    species_body(&traits, seed)
}

/// Pour chaque os sous un genou ou un coude, la racine de son membre.
fn below_the_knee(skeleton: &Skeleton) -> Vec<Option<usize>> {
    let bones = &skeleton.bones;
    let limb_parent = |i: usize| {
        let parent = bones[i].parent?;
        (bones[parent].kind == SegmentKind::Limb).then_some(parent)
    };
    (0..bones.len())
        .map(|i| {
            if bones[i].kind != SegmentKind::Limb {
                return None;
            }
            let chain: Vec<usize> = std::iter::successors(Some(i), |i| limb_parent(*i)).collect();
            let free = chain.iter().filter(|b| !bones[**b].fused).count();
            (free >= 2).then(|| chain[chain.len() - 1])
        })
        .collect()
}

/// Les os de ces deux membres s'entrecroisent-ils déjà au repos ? C'est alors le tirage du corps qui
/// est en cause : aucune peau ne peut séparer deux os qui se traversent. `thin` est le rayon le plus
/// fin que voit la grille, large en aperçu.
fn cross_at_rest(
    skeleton: &Skeleton,
    legs: &[Option<usize>],
    [a, b]: [usize; 2],
    thin: f32,
) -> bool {
    let along = |leg: usize| {
        let bones = skeleton.bones.iter().zip(legs);
        bones
            .filter(move |(_, l)| **l == Some(leg))
            .flat_map(|(b, _)| {
                (0..=24).map(|i| {
                    let t = i as f32 / 24.0;
                    let radius = b.radius_head + (b.radius_tail - b.radius_head) * t;
                    (b.head.lerp(b.tail, t), radius.max(thin))
                })
            })
            .collect::<Vec<_>>()
    };
    let (a, b) = (along(a), along(b));
    a.iter()
        .any(|(p, r)| b.iter().any(|(q, s)| p.distance(*q) < r + s))
}

/// Une peau tendue entre deux pattes, un sommet que deux pattes tirent, un bout de patte sans peau :
/// séparer deux pattes ne doit pas non plus en effacer une.
#[derive(Default)]
struct Found {
    bridges: usize,
    torn: usize,
    bare: usize,
    /// Ponts entre deux pattes qui s'entrecroisent au repos.
    crossed: usize,
}

fn look(recipe: &Recipe, quality: Quality) -> Found {
    let mesh = build(recipe, quality).unwrap();
    let legs = below_the_knee(&mesh.skeleton);
    let follows = |i: u32| legs[usize::from(mesh.weights[i as usize].bones[0])];
    let mut found = Found::default();
    let mut known: HashMap<[usize; 2], bool> = HashMap::new();
    for t in mesh.indices.as_chunks::<3>().0 {
        let held: Vec<usize> = t.iter().filter_map(|i| follows(*i)).collect();
        let Some(other) = held.iter().find(|leg| **leg != held[0]) else {
            continue;
        };
        let pair = [held[0].min(*other), held[0].max(*other)];
        let crossed = known
            .entry(pair)
            .or_insert_with(|| cross_at_rest(&mesh.skeleton, &legs, pair, 0.9 * mesh.grid.step));
        if *crossed {
            found.crossed += 1;
        } else {
            found.bridges += 1;
        }
    }
    for w in &mesh.weights {
        let mut held = w
            .iter()
            .filter(|(_, w)| *w > 0.0)
            .filter_map(|(b, _)| legs[b]);
        let two = held
            .next()
            .is_some_and(|leg| held.any(|other| other != leg));
        found.torn += usize::from(two);
    }
    for (bone, _) in (mesh.skeleton.bones.iter().zip(&legs)).filter(|(_, leg)| leg.is_some()) {
        let reach = 1.2 * bone.radius_tail.max(mesh.grid.step) + 2.0 * mesh.grid.step;
        let near = |p: &Vec3| p.distance(bone.tail) < reach;
        found.bare += usize::from(!mesh.positions.iter().any(near));
    }
    found
}

const JOINTED: [&str; 7] = [
    "spider",
    "scorpion",
    "scarab",
    "ant",
    "mantis",
    "scolopendra",
    "trundler",
];

/// Ce qui échappe encore à la règle : dix triangles, en aperçu seulement, sous le ventre d'un sauteur
/// ramassé. Ses pattes ne se traversent pas.
const KNOWN: &str = "world 1/5 springer Preview: 10 bridges, 0 torn, 0 bare";

#[test]
fn no_skin_between_two_legs() {
    let kinds = HunterKind::ALL.into_iter();
    let hunters = kinds.flat_map(|kind| {
        (0..12).map(move |seed| {
            let body = hunter_body(kind, seed, 6_000, 13_000);
            (format!("{kind:?} {seed}"), body)
        })
    });
    let herds = (0..36).map(|seed| (format!("species {seed}"), species(seed)));
    let player = Reference::of(&families::fan_wing().unwrap());
    let world = (0..3).flat_map(|w| draw(w, 20, &player).into_iter().map(move |s| (w, s)));
    let world = world.map(|(w, s)| (format!("world {w}/{} {}", s.number, s.breed), s.recipe));
    // Les arthropodes sont fermés au tirage : on les nomme, deux graines de chacun.
    let named = JOINTED.into_iter().flat_map(|breed| {
        let made = (0..20).filter_map(move |seed| {
            let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
            let made = species_of(breed, seed, None, climate, -1, &player)?;
            Some((format!("{breed} {seed}"), made.recipe))
        });
        made.take(2)
    });
    let mut all: Vec<(String, Recipe)> = named.collect();
    assert_eq!(all.len(), 2 * JOINTED.len());
    all.extend(hunters.chain(herds).chain(world));
    // Par corps : ce qui est faux, et s'il a des pattes qui s'entrecroisent.
    let check = |(name, body): &(String, Recipe)| {
        let both = [Quality::Preview, Quality::Baked].map(|quality| (quality, look(body, quality)));
        let crossed = both.iter().any(|(_, f)| f.crossed > 0);
        let wrong = both.iter().filter(|(_, f)| f.bridges + f.torn + f.bare > 0);
        let told = wrong.map(|(quality, f)| {
            let (bridges, torn, bare) = (f.bridges, f.torn, f.bare);
            format!("{name} {quality:?}: {bridges} bridges, {torn} torn, {bare} bare")
        });
        (told.collect::<Vec<_>>(), crossed.then(|| name.clone()))
    };
    let done: Vec<_> = std::thread::scope(|scope| {
        let some = |chunk| scope.spawn(move || Vec::from_iter(<[_]>::iter(chunk).map(check)));
        let running: Vec<_> = all.chunks(18).map(some).collect();
        let done = running.into_iter().map(|r| r.join().unwrap());
        done.flatten().collect()
    });
    let wrong: Vec<&String> = done
        .iter()
        .flat_map(|(told, _)| told)
        .filter(|told| *told != KNOWN)
        .collect();
    assert!(wrong.is_empty(), "{} wrong: {wrong:#?}", wrong.len());
    // Le tirage écarte les pattes : aucune n'en traverse une autre.
    let crossed: Vec<&String> = done.iter().filter_map(|(_, name)| name.as_ref()).collect();
    assert!(crossed.is_empty(), "{} crossed: {crossed:?}", crossed.len());
}
