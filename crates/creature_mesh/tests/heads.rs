//! Les têtes : là où il en faut une, et nulle part ailleurs.

use creature_core::cell::{presets, random_cell, CellRecipe};
use creature_core::{Diet, LineKind, Recipe, Segment, SegmentKind, SplitMix64};
use creature_mesh::fauna::{hunter_body, species_body, Front, HunterKind, SpeciesTraits};
use creature_mesh::field::Field;
use creature_mesh::glam::Vec3;
use creature_mesh::heads::{Face, Form, Head};
use creature_mesh::skeleton::{Bone, Skeleton};
use creature_mesh::species::{draw, species_of, Climate, Habitat, Reference, Species};
use creature_mesh::{
    anatomy, brood, build, build_with_head, compose, dress, face, families, mammals, samples,
    Brawn, Flesh, HeadKind, Legs, Pattern, Quality, Shape, Size, Supports, Tail, TrameChoices,
};

const KINDS: [HeadKind; 5] = HeadKind::ALL;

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

fn shape(skeleton: &Skeleton) -> String {
    let pieces = anatomy::pieces(skeleton, 0.0);
    format!("{pieces:?} {:?}", anatomy::horns(skeleton).len())
}

/// Les têtes que ce corps prendrait.
fn heads_taken(body: &Recipe) -> usize {
    let mut skeleton = Skeleton::of(body);
    skeleton.head = None;
    let before = shape(&skeleton);
    let changes = |kind: &HeadKind| {
        skeleton.head = Some(Face::plain(*kind));
        shape(&skeleton) != before
    };
    KINDS.iter().copied().filter(changes).count()
}

/// Les espèces de six mondes, face au premier voilier.
fn world_species() -> Vec<Species> {
    let player = Reference::of(&families::fan_wing().unwrap());
    (0..6).flat_map(|world| draw(world, 20, &player)).collect()
}

/// Les choix du joueur poussés à bout : chaque régime, et des proportions extrêmes.
fn extreme_choices() -> Vec<TrameChoices> {
    let sizes = [None, Some(Size::Small), Some(Size::Large)];
    let builds = [
        (None, None, None),
        (Some(Flesh::Dry), Some(Brawn::Lean), Some(Legs::Long)),
        (Some(Flesh::Round), Some(Brawn::Strong), Some(Legs::Short)),
    ];
    let stands = [
        (None, None),
        (Some(Supports::Biped), Some(Tail::Long)),
        (Some(Supports::Quadruped), Some(Tail::Absent)),
    ];
    let mut all = Vec::new();
    for diet in [None, Some(Diet::Grazer), Some(Diet::Omnivore)] {
        for size in sizes {
            for (flesh, brawn, legs) in builds {
                for (supports, tail) in stands {
                    for (eyes_size, mouth_size, eye_pairs) in [(100, 100, 1), (200, 60, 2)] {
                        all.push(TrameChoices {
                            diet,
                            eyes_size,
                            mouth_size,
                            eye_pairs,
                            shape: Shape {
                                size,
                                legs,
                                brawn,
                                flesh,
                                leather: None,
                            },
                            supports,
                            tail,
                            ..TrameChoices::default()
                        });
                    }
                }
            }
        }
    }
    all
}

/// Une cellule étirée, comme le hasard n'en donne presque jamais : elle mène au chapelet.
fn slender(wider: u8) -> CellRecipe {
    let half = [
        255, 250, 236, 215, 190, 165, 144, 130, 126, 130, 144, 165, 190, 215, 236, 250, 255,
    ];
    let rim = std::array::from_fn(|i: usize| match half[i.min(32 - i)] {
        waist if waist < 200 => waist + wider,
        end => end,
    });
    CellRecipe::new(rim, presets::player().organelles().to_vec()).unwrap()
}

/// Aucun corps du joueur ne prend une tête, quel que soit son régime : en jeu il en a toujours un.
#[test]
fn a_player_body_never_wears_a_head() {
    let mut wrong: Vec<String> = Vec::new();
    let mut plans = [0; 4];
    let mut kept = [0; 4];
    let cells = [presets::player(), slender(0), slender(12)].into_iter();
    for (c, cell) in cells.chain((0..200).map(random_cell)).enumerate() {
        let (plan, heir) = families::heir(&cell).unwrap();
        if kept[plan] == 2 {
            continue;
        }
        kept[plan] += 1;
        // Les yeux aussi se posent ailleurs : au bout du flanc, puis à l'arrière.
        let lines = creature_core::trame_lines(&heir);
        let flank = lines.iter().find(|l| l.kind == LineKind::Flank).unwrap();
        let ends = [flank.points.first(), flank.points.last()].map(|p| p.map(|p| p.place));
        for choices in extreme_choices() {
            for eyes in [None, ends[0], ends[1]] {
                // Certaines combinaisons n'existent pas : `compose` les refuse.
                let Ok(body) = compose(&cell, &TrameChoices { eyes, ..choices }) else {
                    continue;
                };
                plans[plan] += 1;
                if let Some(worn) = face(&body) {
                    let (diet, shape) = (choices.diet, choices.shape);
                    wrong.push(format!(
                        "cell {c} plan {plan} {diet:?} {shape:?}: {:?}",
                        worn.form
                    ));
                }
            }
        }
    }
    assert!(
        plans.iter().all(|n| *n > 200),
        "too few bodies tried: {plans:?}"
    );
    // Les quatre plans du jeu tels quels, à toutes les tailles.
    for (plan, body) in families::all().unwrap().into_iter().enumerate() {
        for diet in [Diet::Grazer, Diet::Omnivore] {
            for size in [400, 620, 1_000, 1_350] {
                let build = samples::Build::uniform(size);
                let body = samples::rebuilt(&body, &build).unwrap();
                let (segments, parts) = (body.segments().to_vec(), body.parts().to_vec());
                let body = Recipe::with_parts(segments, parts, Some(diet)).unwrap();
                if let Some(worn) = face(&body) {
                    let form = worn.form;
                    wrong.push(format!("bare plan {plan} {diet:?} at {size}: {form:?}"));
                }
            }
        }
    }
    let few = &wrong[..wrong.len().min(8)];
    let tried: usize = plans.iter().sum::<usize>() + 32;
    assert!(
        wrong.is_empty(),
        "{} of {tried} wear a head: {few:#?}",
        wrong.len()
    );
}

/// Les bêtes d'un bâti nommé, de la taille du joueur ; la salamandre géante est toujours plus petite que lui.
fn named(breed: &str, seeds: u64) -> Vec<Species> {
    let level = if breed == "hellbender" { -1 } else { 0 };
    let player = Reference::of(&families::fan_wing().unwrap());
    let made = (0..seeds).filter_map(|seed| {
        let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
        species_of(breed, seed, None, climate, level, &player)
    });
    made.collect()
}

/// Un avant à pédoncules, un mât ou un dôme n'est pas une tête ; les autres avants étranges ont la leur.
#[test]
fn each_front_gives_its_own_head() {
    let mut all = world_species();
    for (breed, seeds) in [
        ("newt", 500),
        ("hellbender", 120),
        ("burrower", 60),
        ("hound", 120),
    ] {
        all.extend(named(breed, seeds));
    }
    let mut seen = std::collections::HashMap::<&str, usize>::new();
    let mut wrong: Vec<String> = Vec::new();
    for species in &all {
        let (front, wanted) = match species.front {
            Front::Stalks => ("stalks", None),
            Front::Dome | Front::Turret => ("mast", None),
            Front::Siphon => ("siphon", Some(Form::Trunk)),
            Front::Star => ("star", Some(Form::Star)),
            Front::Shield => ("shield", Some(Form::Frill)),
            Front::Bare if species.breed == "hellbender" => ("hellbender", Some(Form::Gape)),
            Front::Bare => ("bare", None),
            _ => ("skull", Some(Form::Plain)),
        };
        *seen.entry(front).or_default() += 1;
        let worn = face(&species.recipe).map(|f| f.form);
        if worn != wanted {
            let (breed, seed) = (species.breed, species.seed);
            wrong.push(format!("{breed} {front} {seed}: {worn:?}, not {wanted:?}"));
        }
    }
    for front in ["stalks", "siphon", "star", "shield", "hellbender", "skull"] {
        let n = seen.get(front).copied().unwrap_or(0);
        assert!(n >= 3, "only {n} {front}: {seen:?}");
    }
    let few = &wrong[..wrong.len().min(12)];
    assert!(wrong.is_empty(), "{} wrong: {few:#?}", wrong.len());
}

/// Un avant sans tête garde sa forme, même si le banc lui en impose une.
#[test]
fn headless_fronts_never_change() {
    let players = families::all().unwrap().into_iter().enumerate();
    let mut bodies: Vec<(String, Recipe)> = players
        .map(|(i, body)| (format!("player {i}"), body))
        .collect();
    bodies.extend((0..200).map(|seed| (format!("species {seed}"), species(seed))));
    let odd = world_species().into_iter().filter(|s| !s.front.is_skull());
    bodies.extend(odd.map(|s| (format!("world species {:?}", s.front), s.recipe)));
    let wrong = bodies.iter().filter(|(_, body)| heads_taken(body) > 0);
    let wrong: Vec<&String> = wrong.map(|(name, _)| name).collect();
    assert!(wrong.is_empty(), "{} changed: {wrong:?}", wrong.len());
}

/// Un crâne porte sa tête, chez les espèces du monde comme chez les chasseurs, et la recette dit
/// laquelle.
#[test]
fn every_skull_wears_a_head() {
    let skulls = world_species().into_iter().filter(|s| s.front.is_skull());
    let mut bodies: Vec<(String, Recipe)> = skulls
        .map(|s| (format!("{} {:?} {}", s.breed, s.front, s.seed), s.recipe))
        .collect();
    for seed in 0..40 {
        for kind in HunterKind::ALL {
            let body = hunter_body(kind, seed, 6_000, 13_000);
            bodies.push((format!("{kind:?} {seed}"), body));
        }
    }
    let bare = |body: &Recipe| body.diet().is_none() || heads_taken(body) < KINDS.len();
    let wrong = bodies.iter().filter(|(_, body)| bare(body));
    let wrong: Vec<&String> = wrong.map(|(name, _)| name).collect();
    assert!(wrong.is_empty(), "{} bare: {wrong:?}", wrong.len());
}

#[test]
fn face_sits_on_the_skin() {
    let quiet = Pattern {
        feed: 0.03,
        kill: 0.06,
        axis: 1.0,
        steps: 1,
        seed: 1,
    };
    let bust = mammals::bust().unwrap();
    for kind in KINDS {
        let mesh = build_with_head(&bust, kind, Quality::Baked).unwrap();
        let skin = Field::new(&anatomy::pieces(&mesh.skeleton, 0.0), 0.0);
        let dressed = dress(mesh, &quiet);
        let [left, right] = dressed.eyes.as_slice() else {
            panic!("{kind:?}: {} eyes", dressed.eyes.len());
        };
        let mirrored = right.center * Vec3::new(-1.0, 1.0, 1.0);
        assert!(
            left.center.distance(mirrored) < 1e-3,
            "{kind:?}: crooked eyes"
        );
        let deep = skin.value(left.center) / left.radius;
        assert!(
            (-1.0..0.6).contains(&deep),
            "{kind:?}: eye {deep} radii out"
        );
        let [x, y, z, radius] = dressed.nostril;
        let out = skin.value(Vec3::new(x, y, z)).abs();
        assert!(out < 2.0 * radius, "{kind:?}: nostril {out} m off the skin");
    }
}

/// Le plan et l'avant tiré commandent la tête (spec 023, règle 15) : une bête à sabots a une tête haute, un
/// félin carné n'a jamais un museau de loup, un avant en tube n'est jamais court.
#[test]
fn the_head_follows_the_plan() {
    let mut wrong: Vec<String> = Vec::new();
    let (mut hoofed, mut cats, mut tubes) = (0, 0, 0);
    let hoofs = ["courser", "camelid", "rooter", "sloper", "duiker", "hulk"];
    // Tous les bâtis à avant court, sauf ceux qui ont un bec : un arrondi rare ne se voit qu'au nombre.
    let clawed = [
        "stalker", "weasel", "badger", "hound", "prowler", "otter", "burrower", "jerboa", "glider",
    ];
    for breed in hoofs.into_iter().chain(clawed) {
        let hoof = hoofs.contains(&breed);
        let seeds = if hoof { 60 } else { 400 };
        for species in named(breed, seeds).iter().filter(|s| s.front.is_skull()) {
            let kind = face(&species.recipe).unwrap().kind;
            let cat = !hoof
                && species.front == Front::Short
                && species.recipe.diet() == Some(Diet::Omnivore);
            let tube = !hoof && species.front == Front::Taper;
            hoofed += usize::from(hoof);
            cats += usize::from(cat);
            tubes += usize::from(tube);
            let fits = match kind {
                HeadKind::Tall => !cat && !tube,
                HeadKind::Long | HeadKind::Tube => !hoof && !cat,
                HeadKind::Short => !hoof && !tube,
                HeadKind::Beak => !hoof && !cat,
            };
            if !fits {
                let (front, seed) = (species.front, species.seed);
                wrong.push(format!("{breed} {front:?} {seed}: {kind:?}"));
            }
        }
    }
    let tried = (hoofed, cats, tubes);
    assert!(
        hoofed > 100 && cats > 500 && tubes > 100,
        "too few: {tried:?}"
    );
    let few = &wrong[..wrong.len().min(12)];
    assert!(
        wrong.is_empty(),
        "{} wrong of {tried:?}: {few:#?}",
        wrong.len()
    );
}

/// Mondes regardés, et combien peuvent répéter une famille plus de sept fois : un sur quatre. Mesuré : 50 sur
/// 240 ; sur 24 mondes, le compte allait de 4 à 7 pour le même tirage.
const WORLDS: u64 = 240;
const STRICT: u64 = 24;
const CROWDED: usize = 60;

/// Un monde ne montre pas vingt fois la même tête : la plus grande famille en a sept en moyenne, au plus.
#[test]
fn each_world_shows_several_families() {
    let player = Reference::of(&families::fan_wing().unwrap());
    let (mut whole, mut crowded) = (0, 0);
    for world in 0..WORLDS {
        let mut count = std::collections::HashMap::<HeadKind, usize>::new();
        for species in draw(world, 20, &player) {
            if let Some(face) = face(&species.recipe) {
                *count.entry(face.kind).or_default() += 1;
            }
        }
        let most = count.values().copied().max().unwrap_or(0);
        whole += most;
        crowded += usize::from(most > 7);
        // Le hasard peut répéter une famille.
        let fair = world >= STRICT || count.len() >= 4 && most <= 10;
        assert!(fair, "world {world}: {count:?}");
    }
    let mean = whole as f64 / WORLDS as f64;
    println!("HEADS: largest family {mean:.2} on average, {crowded} of {WORLDS} worlds over 7");
    assert!(mean <= 7.0, "{mean:.2} on average");
    assert!(crowded <= CROWDED, "{crowded} worlds over 7");
}

/// Le globe est dans l'orbite creusée, même sur une tête fine que la grille grossière voit à peine.
#[test]
fn a_coarse_eye_stays_in_its_socket() {
    let quiet = Pattern {
        feed: 0.03,
        kill: 0.06,
        axis: 1.0,
        steps: 1,
        seed: 1,
    };
    let mut all: Vec<Species> = ["wader", "stilt", "weasel", "jerboa"]
        .into_iter()
        .flat_map(|breed| named(breed, 12))
        .chain(world_species())
        .filter(|s| s.front.is_skull())
        .collect();
    // Les plus fines d'abord.
    let nape = |s: &Species| {
        let skeleton = Skeleton::of(&s.recipe);
        let bones = &skeleton.bones;
        let mouth = s.recipe.parts().iter().find(|p| p.place.angle == 128);
        let on = usize::from(mouth.unwrap().place.segment);
        bones.iter().position(|b| b.source == on).unwrap()
    };
    let thin = |s: &Species| Skeleton::of(&s.recipe).bones[nape(s)].radius_head;
    all.sort_by(|a, b| thin(a).total_cmp(&thin(b)));
    let mut wrong: Vec<String> = Vec::new();
    for species in all.iter().take(24) {
        let mesh = build(&species.recipe, Quality::Preview).unwrap();
        let i = nape(species);
        let head = Head::of(mesh.skeleton.head.unwrap(), i, &mesh.skeleton.bones[i]).unwrap();
        let (from, way, radius) = head.eye();
        let length = mesh.skeleton.bones[i].length();
        let dressed = dress(mesh, &quiet);
        let off = (dressed.eyes.iter())
            .map(|eye| {
                let rel = eye.center - from;
                (rel - way * rel.dot(way)).length()
            })
            .fold(f32::MAX, f32::min);
        if off > 1.2 * radius {
            let (breed, front) = (species.breed, species.front);
            wrong.push(format!(
                "{breed} {front:?}: eye {:.1} radii aside, {:.2} of the head",
                off / radius,
                off / length
            ));
        }
    }
    assert!(wrong.is_empty(), "{} eyes out: {wrong:#?}", wrong.len());
}

/// Le petit a la tête de l'adulte : rien ne se lit en millimètres. Une recette réduite est pourtant arrondie
/// au millimètre : sur une tête étroite, quelques proportions tombent de l'autre côté d'un seuil. L'avant, lui,
/// ne change jamais.
#[test]
fn a_child_has_the_head_of_its_parent() {
    let mut wrong: Vec<String> = Vec::new();
    let mut rounded: Vec<String> = Vec::new();
    let (mut compared, mut skipped) = (0, 0);
    let mut check = |told: String, grown: Option<Face>, young: Option<Face>| {
        compared += 1;
        let form = |f: Face| (f.form, f.blind);
        if young.map(form) != grown.map(form) {
            wrong.push(format!("{told}: {young:?}, not {grown:?}"));
        } else if young.map(|f| f.kind) != grown.map(|f| f.kind) {
            rounded.push(told);
        }
    };
    for species in world_species() {
        let told = format!("{} {:?} {}", species.breed, species.front, species.seed);
        let grown = face(&species.recipe);
        for size in [500, 700, 850] {
            // Un corps trop petit pour le format n'existe pas en jeu.
            let build = samples::Build::uniform(size);
            let Ok(small) = samples::rebuilt(&species.recipe, &build) else {
                skipped += 1;
                continue;
            };
            // À 3 mm, le plancher du format écrase le museau d'une bête minuscule.
            let floor = |s: &Segment| s.kind == SegmentKind::Axis && s.radius_end <= 3;
            if small.segments().iter().any(floor) {
                skipped += 1;
                continue;
            }
            check(format!("{told} at {size}"), grown, face(&small));
        }
        for child in brood::litter(&species.recipe, brood::Habits::default(), species.seed) {
            let nature = child.nature;
            check(format!("{told} {nature:?}"), grown, face(&child.recipe));
        }
    }
    let few = &wrong[..wrong.len().min(8)];
    assert!(wrong.is_empty(), "{} changed: {few:#?}", wrong.len());
    assert!(
        compared >= 400 && skipped <= compared / 5,
        "{compared} compared, {skipped} skipped"
    );
    assert!(
        rounded.len() * 25 <= compared,
        "{} of {compared} rounded: {rounded:#?}",
        rounded.len()
    );
}

/// Le crâne et le menton que l'affichage du squelette dessine (`bone_view.gd`) restent dans la chair.
#[test]
fn the_shown_jaw_stays_in_the_flesh() {
    let mut wrong: Vec<String> = Vec::new();
    for species in world_species().iter().filter(|s| s.front.is_skull()) {
        let skeleton = Skeleton::of(&species.recipe);
        let skin = Field::new(&anatomy::pieces(&skeleton, 0.0), 0.0);
        let rank = |b: &Bone| b.tail.z + 0.5 * b.tail.y;
        let tip = (skeleton.bones.iter())
            .filter(|b| b.kind == SegmentKind::Axis)
            .max_by(|a, b| rank(a).total_cmp(&rank(b)))
            .unwrap();
        let axis = (tip.tail - tip.head).normalize();
        let up = (Vec3::Y - axis * axis.y).normalize();
        let chin = tip.head + axis * (0.95 * tip.length()) - up * (0.1 * tip.radius_tail);
        let out = skin.value(tip.tail).max(skin.value(chin)) / tip.length();
        if out > 0.0 {
            let kind = skeleton.head.unwrap().kind;
            wrong.push(format!("{} {kind:?} {out:.3}", species.breed));
        }
    }
    assert!(wrong.is_empty(), "{} bones out: {wrong:#?}", wrong.len());
}
