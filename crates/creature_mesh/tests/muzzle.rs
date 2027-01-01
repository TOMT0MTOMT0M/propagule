//! Le vrai bout du museau (spec 047, règles 13 et 14), comparé à la peau : `Skeleton::muzzle` n'en construit aucune.

use creature_core::SplitMix64;
use creature_mesh::glam::Vec3;
use creature_mesh::heads::Form;
use creature_mesh::species::{species_of, Climate, Habitat, Reference, Species};
use creature_mesh::{build, families, Quality, Skeleton};

/// Écart admis entre le museau annoncé et la peau, en parts de l'os de tête.
const SAME: f32 = 0.08;

/// Les premières bêtes de ce bâti dont l'avant a cette forme : une fouilleuse sur quatre seulement porte une trompe.
fn beasts(breed: &str, form: Form, count: usize) -> Vec<Species> {
    let player = Reference::of(&families::fan_wing().unwrap());
    (0..200)
        .filter_map(|seed| {
            let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
            species_of(breed, seed, None, climate, 0, &player)
        })
        .filter(|s| (Skeleton::of(&s.recipe).head).is_some_and(|f| f.form == form))
        .take(count)
        .collect()
}

/// La peau que l'os `i` mène, sur le maillage.
fn skin_of(species: &Species, i: usize) -> Vec<Vec3> {
    let mesh = build(&species.recipe, Quality::Preview).unwrap();
    let own = |k: &usize| usize::from(mesh.weights[*k].bones[0]) == i;
    (0..mesh.positions.len())
        .filter(own)
        .map(|k| mesh.positions[k])
        .collect()
}

#[test]
fn the_muzzle_is_where_the_skin_ends() {
    let breeds = ["courser", "hound", "badger", "ratite", "tatou", "loper"];
    let (mut long, mut short) = (0, 0);
    let mut wrong = Vec::new();
    for species in breeds
        .iter()
        .flat_map(|breed| beasts(breed, Form::Plain, 8))
    {
        let skeleton = Skeleton::of(&species.recipe);
        let i = skeleton.front().unwrap();
        let bone = &skeleton.bones[i];
        let muzzle = skeleton.muzzle().unwrap();
        let axis = (bone.tail - bone.head).normalize();
        let along = |p: Vec3| (p - bone.head).dot(axis) / bone.length();
        let told = along(muzzle) + bone.radius_tail / bone.length();
        let skin = (skin_of(&species, i).into_iter().map(along)).fold(f32::MIN, f32::max);
        let past = muzzle != bone.tail;
        *(if past { &mut long } else { &mut short }) += 1;
        // Un museau court peut finir un peu avant le bout rond de son os ; aucun ne le dépasse sans le dire.
        if skin > told + SAME || (past && skin < told - SAME) {
            let name = format!("{} {}", species.breed, species.seed);
            wrong.push(format!(
                "{name}: told {told:.3}, skin {skin:.3}, past {past}"
            ));
        }
    }
    println!("{long} past their bone, {short} not");
    assert!(long >= 10 && short >= 10, "{long} and {short}");
    assert!(wrong.is_empty(), "{wrong:#?}");
}

#[test]
fn a_trunk_ends_where_its_last_link_ends() {
    let trunks = beasts("rooter", Form::Trunk, 8);
    assert!(trunks.len() >= 4, "only {} trunks", trunks.len());
    for species in trunks {
        let skeleton = Skeleton::of(&species.recipe);
        let i = skeleton.front().unwrap();
        let (bone, muzzle) = (&skeleton.bones[i], skeleton.muzzle().unwrap());
        let near =
            (skin_of(&species, i).into_iter().map(|p| p.distance(muzzle))).fold(f32::MAX, f32::min);
        let name = format!("{} {}", species.breed, species.seed);
        assert!(
            near < 2.0 * bone.radius_tail,
            "{name}: skin at {near:.3}, r {:.3}",
            bone.radius_tail
        );
    }
}
