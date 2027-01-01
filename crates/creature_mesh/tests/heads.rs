//! Les têtes : là où il en faut une, et nulle part ailleurs.

use creature_core::cell::{presets, random_cell, CellRecipe};
use creature_core::{Diet, LineKind, Recipe, Segment, SegmentKind, SplitMix64};
use creature_mesh::fauna::{hunter_body, species_body, Front, HunterKind, SpeciesTraits};
use creature_mesh::field::Field;
use creature_mesh::glam::Vec3;
use creature_mesh::heads::{Face, Form, Head, Marks};
use creature_mesh::skeleton::{Bone, Skeleton};
use creature_mesh::species::{draw, species_of, Climate, Habitat, Reference, Species};
use creature_mesh::{
    anatomy, brood, build, build_with_head, compose, dress, face, families, mammals, samples,
    Brawn, CreatureMesh, Flesh, HeadKind, Legs, Pattern, Quality, Shape, Size, Supports, Tail,
    TrameChoices,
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
    let player = Reference::ORDINARY;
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

/// Le corps du joueur porte la tête que sa recette écrit, à toutes les tailles de La Trame (spec 047,
/// règle 1) ; sans tête écrite, il n'en prend jamais une, quel que soit son régime.
#[test]
fn a_player_body_wears_what_its_recipe_writes() {
    let written = |body: &Recipe| body.head().map(|_| Form::Plain);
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
        // L'orbite d'un crâne coupe la ligne du flanc en deux.
        let flank: Vec<_> = (lines.iter().filter(|l| l.kind == LineKind::Flank))
            .flat_map(|l| &l.points)
            .collect();
        let ends = [flank.first(), flank.last()].map(|p| p.map(|p| p.place));
        for choices in extreme_choices() {
            for eyes in [None, ends[0], ends[1]] {
                // Certaines combinaisons n'existent pas : `compose` les refuse.
                let Ok(body) = compose(&cell, &TrameChoices { eyes, ..choices }) else {
                    continue;
                };
                plans[plan] += 1;
                let worn = face(&body).map(|f| f.form);
                if worn != written(&body) || body.head().is_some() != heir.head().is_some() {
                    let (diet, shape) = (choices.diet, choices.shape);
                    wrong.push(format!("cell {c} plan {plan} {diet:?} {shape:?}: {worn:?}"));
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
                let head = body.head();
                let body = Recipe::with_parts(segments, parts, Some(diet)).unwrap();
                let body = body.with_head(head);
                let worn = face(&body).map(|f| f.form);
                if worn != written(&body) {
                    wrong.push(format!("bare plan {plan} {diet:?} at {size}: {worn:?}"));
                }
            }
        }
    }
    let few = &wrong[..wrong.len().min(8)];
    let tried: usize = plans.iter().sum::<usize>() + 32;
    assert!(
        wrong.is_empty(),
        "{} of {tried} wear another head: {few:#?}",
        wrong.len()
    );
}

/// Les bêtes d'un bâti nommé, de la taille du joueur ; la salamandre géante est toujours plus petite que lui.
fn named(breed: &str, seeds: u64) -> Vec<Species> {
    let level = if breed == "hellbender" { -1 } else { 0 };
    let player = Reference::ORDINARY;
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
    let players = players.filter(|(_, body)| body.head().is_none());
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

/// Mondes regardés, et combien peuvent répéter une famille plus de sept fois : un sur quatre. Mesuré : 51 sur
/// 240 ; sur 24 mondes, le compte allait de 4 à 7 pour le même tirage. Ce compte borné remplace les mondes 2312 et
/// 7841, deux cas isolés regardés à part : ils ne disaient rien de la fréquence.
const WORLDS: u64 = 240;
const STRICT: u64 = 24;
const CROWDED: usize = 60;

/// Un monde ne montre pas vingt fois la même tête : la plus grande famille en a sept en moyenne, au plus.
#[test]
fn each_world_shows_several_families() {
    let player = Reference::ORDINARY;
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
            let worn = skeleton.head.unwrap();
            let (kind, mould) = (worn.kind, worn.mould);
            wrong.push(format!(
                "{} {} {kind:?} type {mould} {out:.3}",
                species.breed, species.seed
            ));
        }
    }
    assert!(wrong.is_empty(), "{} bones out: {wrong:#?}", wrong.len());
}

/// De combien des hauteurs prises à pas égaux s'écartent au plus de la parabole qui passe au plus près.
fn off_curve(tops: &[f32]) -> f32 {
    let middle = 0.5 * (tops.len() - 1) as f32;
    // Trois polynômes orthogonaux sur ces pas : constant, droit, courbe.
    let square = |k: usize| (k as f32 - middle).powi(2);
    let mean = (0..tops.len()).map(square).sum::<f32>() / tops.len() as f32;
    let bases: [&dyn Fn(usize) -> f32; 3] =
        [&|_| 1.0, &|k| k as f32 - middle, &|k| square(k) - mean];
    let fit = |k: usize| -> f32 {
        let part = |base: &dyn Fn(usize) -> f32| {
            let (sum, size) = (0..tops.len()).fold((0.0, 0.0), |(sum, size), i| {
                (sum + tops[i] * base(i), size + base(i) * base(i))
            });
            sum / size * base(k)
        };
        bases.iter().map(|base| part(base)).sum()
    };
    (0..tops.len())
        .map(|k| (tops[k] - fit(k)).abs())
        .fold(0.0, f32::max)
}

/// Un profil propre, de l'œil au bout du museau : changements de sens au plus, et creux au plus, en part de la
/// hauteur de la tête.
const MOST_TURNS: usize = 2;
const DEEPEST: f32 = 0.08;

/// Saillie de la pommette d'une tête qui mord, en parts de la tête ; c'est aussi l'échelle d'un écart à un seuil nul.
const PROUD: f32 = 0.012;

/// La pointe la plus vive d'une joue, en parts de la tête : 0,029 sur les aperçus des mille têtes acceptées le 1er
/// janvier 2027, plus un dixième ; la peau du jeu, plus fine, en montre une à 0,035. La pommette refusée ce jour-là, une
/// épine derrière l'œil, montait à 0,104 ; sa saillie, elle, restait ordinaire.
const MOST_SPIKE: f32 = 0.032;

/// Un repère qui manque, et de quelle part de sa limite il la dépasse. Dans un compte entier, une part n'a pas de
/// sens : un de trop vaut 0, deux de trop sont hors de tout.
#[derive(Clone)]
struct Flaw {
    told: String,
    over: f32,
}

impl Flaw {
    /// `value` passe sous `least`, ou ne se mesure pas.
    fn below(what: &str, value: f32, least: f32) -> Option<Self> {
        let lost = value.is_nan() || value == f32::INFINITY;
        (lost || value < least).then(|| Self {
            told: format!("{what} {value:.3} < {least:.3}"),
            over: if lost {
                f32::INFINITY
            } else {
                (least - value) / if least == 0.0 { PROUD } else { least.abs() }
            },
        })
    }

    fn above(what: &str, value: f32, most: f32) -> Option<Self> {
        let lost = !value.is_finite();
        (lost || value > most).then(|| Self {
            told: format!("{what} {value:.3} > {most:.3}"),
            over: if lost {
                f32::INFINITY
            } else {
                (value - most) / most.abs()
            },
        })
    }
}

fn tell(flaws: &[Flaw]) -> String {
    let told: Vec<&str> = flaws.iter().map(|f| f.told.as_str()).collect();
    told.join(", ")
}

/// La joue d'un type de tête, d'après la fiche.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Cheek {
    Bare,
    Flat,
    Proud,
}

impl Cheek {
    /// De combien la pommette dépasse la tempe, au moins et au plus, en parts de la tête. Les plus : la plus forte des
    /// mille têtes acceptées le 1er janvier 2027 (0,060 sans saillie, 0,063 saillante), plus un dixième.
    fn bounds(self) -> (f32, f32) {
        match self {
            Self::Bare => (-0.01, 0.066),
            Self::Flat => (0.0, 0.066),
            Self::Proud => (PROUD, 0.07),
        }
    }
}

/// Une tête et sa peau, dans son repère : tout se lit en parts de la longueur de la tête, sur les triangles.
struct Bust {
    told: String,
    kind: HeadKind,
    /// Son rang dans les types de sa famille.
    mould: u8,
    /// La tête d'un chasseur.
    hooked: bool,
    head: Head,
    marks: Marks,
    base: Vec3,
    axis: Vec3,
    up: Vec3,
    side: Vec3,
    /// La longueur de l'os, puis celle de la tête.
    bone: f32,
    long: f32,
    /// D'où vient le cou : vers le haut de la tête, positif.
    neck: f32,
    skin: Vec<[Vec3; 3]>,
    /// La peau de la tête seule, sans le cou.
    own: Vec<[Vec3; 3]>,
}

impl Bust {
    /// La peau d'aperçu suffit presque toujours. Un repère qu'elle perd se cherche sur la peau cuite, celle du jeu ; `sure`
    /// y lit aussi une tête que l'aperçu dit saine.
    fn of(species: &Species, sure: bool) -> Option<(Self, Vec<Flaw>)> {
        let quick = Self::cast(species, Quality::Preview)?;
        if !sure && quick.flaws().is_empty() && quick.bumps().is_empty() {
            return Some((quick, Vec::new()));
        }
        // Les repères et le profil se lisent sur le maillage du jeu : la grille de l'aperçu les met en escalier.
        let baked = Self::cast(species, Quality::Baked)?;
        let flaws = [baked.flaws(), baked.bumps()].concat();
        Some((quick, flaws))
    }

    fn cast(species: &Species, quality: Quality) -> Option<Self> {
        let mesh = build(&species.recipe, quality).ok()?;
        Self::of_mesh(format!("{} {}", species.breed, species.seed), &mesh)
    }

    fn of_mesh(told: String, mesh: &CreatureMesh) -> Option<Self> {
        let worn = mesh.skeleton.head.filter(|f| f.form == Form::Plain)?;
        let bones = &mesh.skeleton.bones;
        let rank = |i: &usize| bones[*i].tail.z + 0.5 * bones[*i].tail.y;
        let i = (0..bones.len())
            .filter(|i| bones[*i].kind == SegmentKind::Axis)
            .max_by(|a, b| rank(a).total_cmp(&rank(b)))?;
        let head = Head::of(worn, i, &bones[i])?;
        let bone = &bones[i];
        let (base, long) = (bone.head, head.long());
        let axis = (bone.tail - bone.head).normalize();
        let up = (Vec3::Y - axis * axis.y).normalize();
        let near = |v: &Vec3| v.distance(base) < 1.6 * long;
        let corner = |t: &[u32], k: usize| mesh.positions[t[k] as usize];
        let skin = (mesh.indices.chunks(3))
            .map(|t| [corner(t, 0), corner(t, 1), corner(t, 2)])
            .filter(|t| t.iter().all(near))
            .collect();
        let mine = |k: &u32| usize::from(mesh.weights[*k as usize].bones[0]) == i;
        let own = (mesh.indices.chunks(3))
            .filter(|t| t.iter().all(mine))
            .map(|t| [corner(t, 0), corner(t, 1), corner(t, 2)])
            .collect();
        let above = bone.parent.map(|p| &bones[p]);
        let neck = above.map_or(0.0, |b| (b.head - b.tail).normalize().dot(up));
        Some(Self {
            told: format!("{told} type {}", worn.mould % worn.types()),
            kind: worn.kind,
            mould: worn.mould % worn.types(),
            hooked: worn.hooked,
            marks: head.marks(),
            head,
            base,
            axis,
            up,
            side: up.cross(axis),
            bone: bone.length(),
            long,
            neck,
            skin,
            own,
        })
    }

    fn at(&self, ahead: f32, high: f32) -> Vec3 {
        self.base + (self.axis * ahead + self.up * high) * self.long
    }

    /// Un point, en avancée, hauteur et écart.
    fn place(&self, p: Vec3) -> [f32; 3] {
        [self.axis, self.up, self.side].map(|way| (p - self.base).dot(way) / self.long)
    }

    /// Où la peau s'arrête en partant de l'intérieur : la première sortie, en parts de la tête.
    fn skin(&self, from: Vec3, way: Vec3) -> f32 {
        let mut nearest = f32::MAX;
        for [a, b, c] in &self.skin {
            let (u, v) = (*b - *a, *c - *a);
            let p = way.cross(v);
            let det = u.dot(p);
            // La peau vue de l'intérieur seulement.
            if det > -1e-12 {
                continue;
            }
            let t = from - *a;
            let (x, q) = (t.dot(p) / det, t.cross(u));
            let (y, far) = (way.dot(q) / det, v.dot(q) / det);
            if x >= 0.0 && y >= 0.0 && x + y <= 1.0 && far > 0.0 {
                nearest = nearest.min(far);
            }
        }
        nearest / self.long
    }

    /// La silhouette, dessus puis dessous, à intervalles réguliers : tout ce que la tête montre de côté, joues et
    /// arcades comprises.
    fn shown<const N: usize>(&self, from: f32, step: f32) -> [[f32; N]; 2] {
        let mut lines = [[f32::MIN; N]; 2];
        for t in &self.own {
            let p = t.map(|v| self.place(v));
            for (a, b) in [(p[0], p[1]), (p[1], p[2]), (p[2], p[0])] {
                let (a, b) = if a[0] < b[0] { (a, b) } else { (b, a) };
                let first = ((a[0] - from) / step).ceil().max(0.0) as usize;
                for k in first..N {
                    let at = from + step * k as f32;
                    if at > b[0] {
                        break;
                    }
                    let high = a[1] + (b[1] - a[1]) * (at - a[0]) / (b[0] - a[0]).max(1e-9);
                    lines[0][k] = lines[0][k].max(high);
                    lines[1][k] = lines[1][k].max(-high);
                }
            }
        }
        lines
    }

    /// Le profil du dessus et celui du dessous, de l'œil au bout du museau : combien de fois ils changent de sens,
    /// et leur creux le plus profond sous une corde. Tout se lit en parts de la hauteur de la tête. Un bec crochu s'arrête au bout de sa mandibule, son crochet n'est pas un creux.
    fn profile(&self) -> Option<[(usize, f32); 2]> {
        const STEPS: usize = 18;
        /// Un aller et retour plus petit ne se voit pas : c'est la maille.
        const SMALL: f32 = 0.015;
        let lip = self.place(self.head.mouth()[0]);
        let eye = self.place(self.head.eye().0)[0].max(0.3);
        let end = if self.kind == HeadKind::Beak {
            lip[0] - 0.03
        } else {
            0.95
        };
        let step = (end - eye) / (STEPS - 1) as f32;
        let lines = self.shown::<STEPS>(eye, step);
        if lines.iter().flatten().any(|h| *h == f32::MIN) {
            return None;
        }
        let tall = (0..STEPS)
            .map(|k| lines[0][k] + lines[1][k])
            .fold(0.0, f32::max);
        Some(lines.map(|line| {
            let (mut turns, mut way, mut last) = (0, 0.0, line[0]);
            for h in &line {
                let step = (h - last) / tall;
                if way == 0.0 && step.abs() > SMALL {
                    (way, last) = (step.signum(), *h);
                } else if step * way > 0.0 {
                    last = *h;
                } else if step * way < 0.0 && step.abs() > SMALL {
                    (turns, way, last) = (turns + 1, -way, *h);
                }
            }
            let mut hollow = 0.0f32;
            for i in 0..STEPS {
                for k in i + 2..STEPS {
                    for m in i + 1..k {
                        let part = (m - i) as f32 / (k - i) as f32;
                        hollow = hollow.max(line[i] + (line[k] - line[i]) * part - line[m]);
                    }
                }
            }
            (turns, hollow / tall)
        }))
    }

    /// Ce que ce profil a de trop.
    fn bumps(&self) -> Vec<Flaw> {
        let Some(lines) = self.profile() else {
            return vec![Flaw {
                told: "no profile".into(),
                over: f32::INFINITY,
            }];
        };
        let mut wrong = Vec::new();
        for (what, (turns, hollow)) in ["top", "under"].into_iter().zip(lines) {
            let turns = (turns > MOST_TURNS).then(|| Flaw {
                told: format!("{what} turns {turns} times"),
                over: if turns == MOST_TURNS + 1 {
                    0.0
                } else {
                    f32::INFINITY
                },
            });
            let hollow = Flaw::above(&format!("{what} hollow"), hollow, DEEPEST);
            wrong.extend(turns.into_iter().chain(hollow));
        }
        wrong
    }

    /// De combien l'arcade surplombe au moins le fond de l'orbite, en rayons de l'œil. Des choix d'image, pas des
    /// mesures publiées (spec 045, règle 16).
    fn least_brow(&self) -> f32 {
        match (self.kind, self.hooked) {
            // Un rapace, un chasseur à dents : le regard sort de sous l'arcade.
            (HeadKind::Beak | HeadKind::Short | HeadKind::Long, true) => 0.6,
            // Une oie, un héron, une autruche : le sourcil est presque plat.
            (HeadKind::Beak, false) => 0.35,
            // Un brouteur, un omnivore, une petite proie : l'œil affleure, l'arcade reste lisible.
            _ => 0.45,
        }
    }

    /// Ce que la fiche `docs/references/arcades-et-joues.md` (§ 1, colonne « Joue », et § 5) donne à ce type.
    fn cheek(&self) -> Cheek {
        match (self.kind, self.mould) {
            // Oiseaux, fourmilier, tatou, échidné, varan : aucune pommette.
            (HeadKind::Beak | HeadKind::Tube, _) | (HeadKind::Long, 3) => Cheek::Bare,
            // Chevaux, bélier, élan, gazelle, bœuf : une joue plate, jamais en creux sous la tempe.
            (HeadKind::Tall, _) => Cheek::Flat,
            // Tous les autres mordent ou broient : l'os y sort de la tempe.
            _ => Cheek::Proud,
        }
    }

    /// De combien la pommette dépasse la tempe, au-dessus d'elle.
    fn cheekbone(&self) -> f32 {
        let [ahead, high, _] = self.place(self.marks.cheekbone);
        let wide = |high: f32| self.skin(self.at(ahead, high), self.side);
        wide(high) - wide(high + 0.11 * self.bone / self.long)
    }

    /// La plus forte pointe autour de la pommette : de combien la joue y sort plus que la ligne tendue entre deux points
    /// pris devant et derrière. Une pommette file en arête vers l'articulation ; une épine monte et retombe aussitôt.
    fn spike(&self) -> f32 {
        const AWAY: f32 = 0.05;
        let [ahead, high, _] = self.place(self.marks.cheekbone);
        let wide = |x: f32, h: f32| self.skin(self.at(x, h), self.side);
        let near = (-5..=5).flat_map(|i| (-2..=2).map(move |k| (i, k)));
        let tips = near.map(|(i, k)| {
            let (x, h) = (ahead + 0.02 * i as f32, high + 0.025 * k as f32);
            wide(x, h) - 0.5 * (wide(x - AWAY, h) + wide(x + AWAY, h))
        });
        tips.fold(f32::MIN, f32::max)
    }

    /// Jusqu'où va la peau de cette tête, vers l'avant et vers le haut, en longueurs de son os. Lu sur les triangles,
    /// jamais sur les mesures de `Head`.
    fn reach(&self) -> [f32; 2] {
        [self.axis, self.up].map(|way| {
            let along = self.own.iter().flatten().map(|p| (*p - self.base).dot(way));
            along.fold(f32::MIN, f32::max) / self.bone
        })
    }

    /// Les défauts de ce crâne : un par repère qui manque.
    fn flaws(&self) -> Vec<Flaw> {
        let mut flaws = Vec::new();
        let mut want = |what: &str, value: f32, least: f32| {
            flaws.extend(Flaw::below(what, value, least));
        };
        let (seat, way, r) = self.head.eye();
        // Du plan médian : sur une tête fine, l'orbite descend plus bas que le départ de l'œil.
        let from = seat - way * ((seat - self.base).dot(self.side) / way.dot(self.side));
        let r = r / self.long;
        let eye = self.place(from + way * (self.skin(from, way) * self.long));
        let up = (self.up - way * self.up.dot(way)).normalize();
        // 1. L'arcade surplombe le fond de l'orbite.
        let roof = (12..26)
            .map(|k| self.skin(from + up * (0.1 * k as f32 * r * self.long), way))
            // Au-dessus d'un crâne étroit, le rayon part déjà de l'air.
            .filter(|out| *out < 1.0)
            .fold(f32::MIN, f32::max);
        want("brow", (roof - self.skin(from, way)) / r, self.least_brow());
        // 2. La pommette : assez sortie pour son type, et jamais une épine derrière l'œil.
        let (least, most) = self.cheek().bounds();
        want("cheekbone", self.cheekbone(), least);
        // 3. L'angle de la mâchoire est en arrière de l'œil, et la peau le suit.
        let [jaw, low, _] = self.place(self.marks.jaw);
        want("jaw behind the eye", eye[0] - jaw, 0.05);
        // Sous un cou dressé, le rayon descend dans l'encolure : l'angle y est fondu.
        let under = self.skin(self.at(jaw, 0.0), -self.up).min(1.0);
        want("jaw", under + low, -0.03);
        // 4. Le chanfrein tient en une seule courbe, devant la cassure du front : ses hauteurs suivent une
        // parabole.
        let tops: Vec<f32> = (0..5)
            .map(|k| self.skin(self.at(0.68 + 0.045 * k as f32, -0.04), self.up))
            .collect();
        let bridge = Flaw::above("bridge", off_curve(&tops), 0.012);
        // 5. Le cou s'attache plus bas que le sommet du crâne, sauf s'il monte.
        if self.neck < 0.25 {
            let summit = (2..8)
                .map(|k| self.skin(self.at(0.05 * k as f32, 0.0), self.up))
                .fold(f32::MIN, f32::max);
            want("poll", summit - self.skin(self.at(0.0, 0.0), self.up), 0.01);
        }
        // 6. Oreille, articulation, commissure, dans cet ordre ; la bouche ne passe pas l'œil de beaucoup.
        let joint = self.place(self.marks.joint)[0];
        let corner = self.place(self.marks.corner)[0];
        want(
            "ear behind the joint",
            joint - self.place(self.head.crown().0)[0],
            0.01,
        );
        want("mouth before the joint", corner - joint, 0.1);
        want("mouth under the eye", corner - eye[0], -0.08);
        // Un long museau s'ouvre jusque sous l'œil, un brouteur au moins à mi-chemin.
        let lip = self.place(self.head.mouth()[0])[0];
        let farthest = match self.kind {
            HeadKind::Long => eye[0] + 0.06,
            HeadKind::Tall | HeadKind::Short => 0.5 * (eye[0] + lip),
            HeadKind::Tube | HeadKind::Beak => 1.0,
        };
        flaws.extend(bridge);
        flaws.extend(Flaw::above("cheekbone", self.cheekbone(), most));
        flaws.extend(Flaw::above("cheek spike", self.spike(), MOST_SPIKE));
        flaws.extend(Flaw::above("mouth too short", corner, farthest));
        flaws
    }

    /// Le profil, dessus et dessous, en parts de l'os : une tête deux fois plus longue n'est pas la même.
    /// Le dessous part de plus loin : chez une bête à cou dressé, la gorge s'y perd.
    fn outline(&self) -> Vec<f32> {
        let unit = self.bone / self.long;
        let [above, below] = self.shown::<7>(0.3 * unit, 0.1 * unit);
        let line: Vec<f32> = (above.iter().chain(&below[2..]))
            .map(|h| h / unit)
            .collect();
        assert!(
            line.iter().all(|h| h.abs() < 1.0),
            "{}: {line:?}",
            self.told
        );
        line
    }
}

/// Au moins `each` têtes ordinaires de chaque famille, toutes graines confondues.
fn busts(each: usize) -> Vec<(Bust, Vec<Flaw>)> {
    const BREEDS: [&str; 10] = [
        "courser", "stalker", "hound", "prowler", "otter", "badger", "monitor", "loper", "ratite",
        "tatou",
    ];
    let mut taken = std::collections::HashMap::<HeadKind, usize>::new();
    let mut chosen: Vec<Species> = Vec::new();
    let player = Reference::ORDINARY;
    'seeds: for seed in 0..6_000 {
        for breed in BREEDS {
            let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
            let Some(species) = species_of(breed, seed, None, climate, 0, &player) else {
                continue;
            };
            let Some(worn) = face(&species.recipe).filter(|f| f.form == Form::Plain) else {
                continue;
            };
            let count = taken.entry(worn.kind).or_default();
            if *count < each {
                *count += 1;
                chosen.push(species);
            }
        }
        if KINDS.iter().all(|k| taken.get(k) == Some(&each)) {
            break 'seeds;
        }
    }
    // Une tête sur dix se lit sur la peau du jeu, même quand l'aperçu la dit saine.
    let chosen: Vec<(usize, Species)> = chosen.into_iter().enumerate().collect();
    let share = chosen.len().div_ceil(4);
    std::thread::scope(|scope| {
        let work = chosen.chunks(share);
        let read = |(k, species): &(usize, Species)| Bust::of(species, k % 10 == 0);
        let all: Vec<_> = work
            .map(|part| scope.spawn(move || part.iter().filter_map(read).collect::<Vec<_>>()))
            .collect();
        all.into_iter().flat_map(|w| w.join().unwrap()).collect()
    })
}

/// Chaque type de chaque famille a un profil propre, moyen comme aux bouts de chaque variation : ni massue, ni
/// boule, ni goitre.
#[test]
fn every_type_keeps_a_clean_profile() {
    let bust = mammals::bust().unwrap();
    let mut faces: Vec<Face> = Vec::new();
    for kind in KINDS {
        for hooked in [false, true] {
            if hooked && !matches!(kind, HeadKind::Short | HeadKind::Beak) {
                continue;
            }
            for mould in 0..Face::typed(kind, hooked, 0).types() {
                let mean = Face::typed(kind, hooked, mould);
                faces.push(mean);
                for (axis, push) in (0..5).flat_map(|axis| [(axis, -1.0), (axis, 1.0)]) {
                    let mut face = mean;
                    face.turn[axis] = push;
                    faces.push(face);
                }
            }
        }
    }
    let share = faces.len().div_ceil(4);
    let wrong: Vec<String> = std::thread::scope(|scope| {
        let work: Vec<_> = (faces.chunks(share))
            .map(|part| {
                let bust = &bust;
                scope.spawn(move || {
                    let mut wrong = Vec::new();
                    for face in part {
                        let mesh = build_with_head(bust, *face, Quality::Preview).unwrap();
                        let told = format!("{:?} {} {:?}", face.kind, face.hooked, face.turn);
                        let head = Bust::of_mesh(told, &mesh).unwrap();
                        let bumps = head.bumps();
                        if face.turn == [0.0; 5] {
                            println!("{}: {:.3?}", head.told, head.profile());
                        }
                        if !bumps.is_empty() {
                            wrong.push(format!("{}: {}", head.told, tell(&bumps)));
                        }
                    }
                    wrong
                })
            })
            .collect();
        work.into_iter().flat_map(|w| w.join().unwrap()).collect()
    });
    assert!(
        wrong.is_empty(),
        "{} rough profiles: {wrong:#?}",
        wrong.len()
    );
}

/// Chaque triangle en quatre, `times` fois : la même peau, aux mailles plus fines.
fn finer(skin: Vec<[Vec3; 3]>, times: u32) -> Vec<[Vec3; 3]> {
    (0..times).fold(skin, |skin, _| {
        let split = |[a, b, c]: [Vec3; 3]| {
            let (ab, bc, ca) = ((a + b) * 0.5, (b + c) * 0.5, (c + a) * 0.5);
            [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]
        };
        skin.into_iter().flat_map(split).collect()
    })
}

/// Le cas faux de la joue : l'épine refusée sur image le 1er janvier 2027, remise sur des têtes saines, derrière la
/// pommette. Elle ne change pas la saillie de la pommette : seule la pointe la dénonce.
#[test]
fn a_thorn_behind_the_eye_is_refused() {
    /// Recul, demi-largeur et hauteur de l'épine, en parts de la tête.
    const BACK: f32 = 0.08;
    const WIDE: f32 = 0.06;
    const HIGH: f32 = 0.08;
    /// Autour de la pommette, les mailles de l'aperçu (0,11 tête) passent à un huitième : plus fines que l'épine.
    const NEAR: f32 = 0.3;
    let mut tried = 0;
    for (mut bust, flaws) in busts(1) {
        if !flaws.is_empty() || bust.spike() > MOST_SPIKE {
            continue;
        }
        let proud = bust.cheekbone();
        let [ahead, high, _] = bust.place(bust.marks.cheekbone);
        // Le bord de la partie affinée reste plat : l'épine ne l'atteint pas.
        let (close, rest): (Vec<_>, Vec<_>) = bust.skin.iter().copied().partition(|t| {
            t.iter().any(|p| {
                let [x, h, _] = bust.place(*p);
                (x - ahead).hypot(h - high) < NEAR
            })
        });
        let thorned = finer(close, 3).into_iter().chain(rest).map(|t| {
            t.map(|p| {
                let [x, h, out] = bust.place(p);
                let far = (x - ahead + BACK).hypot(h - high) / WIDE;
                let push = if out > 0.0 {
                    HIGH * (1.0 - far).max(0.0)
                } else {
                    0.0
                };
                p + bust.side * (push * bust.long)
            })
        });
        bust.skin = thorned.collect();
        let told = tell(&bust.flaws());
        assert!((bust.cheekbone() - proud).abs() < 0.01, "{}", bust.told);
        assert!(told.contains("cheek spike"), "{}: {told}", bust.told);
        tried += 1;
    }
    // Une tête par famille ; moins d'une sur cent est écartée d'avance.
    assert!(tried >= 3, "only {tried} heads tried");
}

/// Jusqu'où la peau d'une tête de cette famille va, vers l'avant et vers le haut, en longueurs de son os, au plus : la
/// plus longue et la plus haute des mille têtes acceptées le 1er janvier 2027, plus un vingtième.
fn most_reach(kind: HeadKind) -> [f32; 2] {
    let far = match kind {
        HeadKind::Short => [1.40, 0.56],
        HeadKind::Long => [1.48, 0.50],
        HeadKind::Tube => [1.67, 0.52],
        HeadKind::Tall => [1.49, 0.42],
        HeadKind::Beak => [1.70, 0.40],
    };
    far.map(|v| v * 1.05)
}

/// Spec 045, règle 16 : les six repères du crâne se lisent sur la peau, dans chaque famille. Et deux têtes d'une
/// même famille n'ont pas le même profil.
///
/// La faune est tirée au hasard : moins d'une tête sur cent peut manquer un repère de peu, aucune de beaucoup. C'est un
/// choix de la direction, pas une mesure.
#[test]
fn every_skull_shows_its_marks() {
    const EACH: usize = 200;
    /// Moins d'une tête sur tant peut manquer un repère, et de cette part de sa limite au plus.
    const ONE_IN: usize = 100;
    const MOST_OVER: f32 = 0.15;
    /// Et tant pour un même type, au plus : un type haut n'en reçoit qu'une trentaine.
    const MOST_ALIKE: usize = 2;
    let all = busts(EACH);
    let spike = all.iter().map(|(b, _)| b.spike()).fold(f32::MIN, f32::max);
    println!("sharpest cheek {spike:.4}");
    // Un profil qui ne se lit plus est une faute, jamais un profil sans bosse.
    let blind = Bust {
        own: Vec::new(),
        ..busts(1).remove(0).0
    };
    assert!(blind.bumps().iter().any(|f| f.over == f32::INFINITY));
    let mut alike = std::collections::BTreeMap::<String, usize>::new();
    let mut told: Vec<(f32, String)> = Vec::new();
    let gap = |a: &[f32], b: &[f32]| {
        a.iter().zip(b).map(|(x, y)| (x - y).abs()).sum::<f32>() / a.len() as f32
    };
    let mut families: Vec<Vec<Vec<f32>>> = Vec::new();
    for kind in KINDS {
        let family: Vec<_> = all.iter().filter(|(b, _)| b.kind == kind).collect();
        assert!(family.len() >= EACH, "only {} {kind:?}", family.len());
        for (bust, flaws) in &family {
            if !flaws.is_empty() {
                let worst = flaws.iter().map(|f| f.over).fold(0.0, f32::max);
                let line = format!("{kind:?} {}: {} ({worst:.2} over)", bust.told, tell(flaws));
                told.push((worst, line));
                let same = format!("{kind:?} {} type {}", bust.hooked, bust.mould);
                *alike.entry(same).or_default() += 1;
            }
        }
        // La peau ne dépasse l'os que de ce que les têtes acceptées dépassent.
        let most = most_reach(kind);
        let mut far = [f32::MIN; 2];
        for (bust, _) in &family {
            let reach = bust.reach();
            far = [far[0].max(reach[0]), far[1].max(reach[1])];
            assert!(
                reach[0] <= most[0] && reach[1] <= most[1],
                "{}: {reach:.3?} past {most:?}",
                bust.told
            );
        }
        println!("{kind:?}: {far:.3?} bones ahead and above at most");
        // L'écart moyen d'un profil au profil moyen de sa famille.
        let lines: Vec<Vec<f32>> = family.iter().map(|(b, _)| b.outline()).collect();
        let count = lines.len() as f32;
        let spread: f32 = (0..lines[0].len())
            .map(|k| {
                let mean = lines.iter().map(|l| l[k]).sum::<f32>() / count;
                lines.iter().map(|l| (l[k] - mean).abs()).sum::<f32>() / count
            })
            .sum::<f32>()
            / lines[0].len() as f32;
        // Et l'écart moyen entre deux d'entre elles, tirées au hasard.
        let pairs = (0..lines.len()).flat_map(|i| (0..i).map(move |k| (i, k)));
        let apart = pairs.map(|(i, k)| gap(&lines[i], &lines[k])).sum::<f32>()
            / (count * (count - 1.0) / 2.0);
        println!("{kind:?}: spread {spread:.4}, two heads apart {apart:.4}");
        assert!(
            spread > 0.01,
            "{kind:?}: every head is the same, {spread:.4}"
        );
        families.push(lines);
    }
    // Deux têtes de familles différentes.
    for (i, a) in families.iter().enumerate() {
        for (k, b) in families.iter().enumerate().skip(i + 1) {
            let sum: f32 = a.iter().flat_map(|x| b.iter().map(|y| gap(x, y))).sum();
            let apart = sum / (a.len() * b.len()) as f32;
            println!("{:?} and {:?}: apart {apart:.4}", KINDS[i], KINDS[k]);
        }
    }
    told.sort_by(|a, b| b.0.total_cmp(&a.0));
    let lines: Vec<&String> = told.iter().map(|(_, line)| line).collect();
    println!(
        "{} skulls of {} miss a mark: {lines:#?}",
        told.len(),
        all.len()
    );
    alike.retain(|_, count| *count > MOST_ALIKE);
    assert!(alike.is_empty(), "too many of one type: {alike:?}");
    let bad = told.iter().filter(|(over, _)| *over > MOST_OVER).count();
    assert!(bad == 0, "{bad} skulls are far off: {:#?}", &lines[..bad]);
    assert!(
        told.len() * ONE_IN < all.len(),
        "{} skulls of {} miss a mark",
        told.len(),
        all.len()
    );
}
