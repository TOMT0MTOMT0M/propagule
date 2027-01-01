//! Les troupeaux du monde ouvert (spec 018, `docs/systemes/troupeaux.md`) pour Godot : quelles
//! bêtes vivent autour du joueur, leur corps, et ce que chacune veut faire. La règle
//! (`core_sim::herds`) rend une intention ; Godot mène le corps par son `Walker` et rend sa place
//! réelle (`moved`). Les places passent en millimètres entiers du monde.

mod feast;

use std::collections::BTreeMap;

use core_sim::fauna::{
    self as rules, births, gap_at, province_at, provinces, Diet, Fauna, Temperament, PROVINCES,
};
use core_sim::herds::{
    squares_around, Beast, Bodies, Body, Build, Group, Herds, Load, Player, Serve, Sowing, Terrain,
    MOST, PLAYER, SIDE_MM,
};
use core_sim::planet::grid::CELL_MM;
use core_sim::planet::height::Ground;
use core_sim::planet::{basin_at, cell_at, WorldMap, DEPTH_MM, WIDTH_MM};
use core_sim::shore::{Gait, Pressure, Temper};
use core_sim::Vec2;
use creature_core::{decode, Capabilities};
use creature_mesh::fauna::{Silhouette, SpeciesTraits};
use creature_mesh::looks::{deal, worn_by, Lands, Life, Look};
use creature_mesh::sheet::{Book, Draw, Found, SheetError};
use creature_mesh::species::{breed_from, Climate, Habitat, Reference, Species};
use godot::prelude::*;

use crate::country::{CountrySim, Land};
use crate::deal::temper_of;
use crate::fauna::{species_dictionary, standing_species};
use crate::world_ground::{Seen, WorldGround};
use feast::{read_place, Feast};

/// Cran du joueur : le ruban n'en donne pas encore.
const RUNG: u32 = 0;

/// Allures du joueur, en mm/s.
#[derive(Clone, Copy)]
struct Paces {
    walk: i32,
    cruise: i32,
}

impl Paces {
    /// Le bruit de `Wild::prey`, à l'allure de la partie (spec 026, règle 10) : le même tous les jours.
    fn noise_mm(self, speed: i32, crouching: bool, temper: Temper) -> i32 {
        let made = Gait::at(speed, self.walk, self.cruise, false).noise(crouching);
        made * Pressure::of(1, temper).ears / 100
    }
}

/// Pas de l'origine de Godot (mm), et tour du monde.
const STEP_MM: i64 = 1_536_000;
const TURN_MM: i64 = WIDTH_MM as i64;

/// Le niveau de l'eau, lu sur la carte et retenu par case le temps d'un pas ; les vasques, dans leur
/// vrai contour.
struct Water<'a> {
    map: &'a WorldMap,
    /// Le sol entier, pour ses vasques.
    whole: Option<&'a Ground<WorldMap>>,
    known: BTreeMap<usize, i32>,
    last: Option<(usize, i32)>,
}

impl<'a> Water<'a> {
    fn new(map: &'a WorldMap) -> Self {
        Self {
            map,
            whole: None,
            known: BTreeMap::new(),
            last: None,
        }
    }

    fn level_mm(&mut self, x: i64, y: i64) -> i32 {
        let at = Vec2 {
            x: x.rem_euclid(TURN_MM) as i32,
            y: y.clamp(0, i64::from(DEPTH_MM) - 1) as i32,
        };
        let basin = self.whole.and_then(|ground| basin_at(ground, at));
        basin
            .map_or(0, |basin| basin.level_mm)
            .max(self.lake_mm(at))
    }

    /// Eau au-dessus d'un sol de cette hauteur ; nulle ou négative au sec.
    fn over_mm(&mut self, x: i64, y: i64, height_mm: i32) -> i32 {
        self.level_mm(x, y) - height_mm
    }

    /// Le plus haut lac de la case et de ses huit voisines, ou la mer. L'eau dessinée déborde un peu
    /// de ses cases : mieux vaut éviter une bande de rive en trop.
    fn lake_mm(&mut self, at: Vec2) -> i32 {
        let cell = cell_at(at);
        if let Some((_, level)) = self.last.filter(|(last, _)| *last == cell) {
            return level;
        }
        let level = *self.known.entry(cell).or_insert_with(|| {
            // `cell_at` ramène l'est à l'ouest, et garde la dernière rangée aux pôles.
            let near = (0..9).filter_map(|k| {
                self.map.lake_level_mm(cell_at(Vec2 {
                    x: at.x + (k % 3 - 1) * CELL_MM,
                    y: at.y + (k / 3 - 1) * CELL_MM,
                }))
            });
            near.fold(0, i32::max)
        });
        self.last = Some((cell, level));
        level
    }
}

/// Le sol du ruban, lu dans les morceaux déjà posés autour du joueur : recalculer une hauteur
/// (`Ground::height_mm`) prend 7 µs, et une fuite en lit des milliers. L'eau : la mer, au niveau 0,
/// les lacs de la carte et les vasques.
struct Laid<'a> {
    seen: Seen<'a>,
    water: Water<'a>,
    /// Origine de la lecture : le pas le plus proche du joueur.
    origin: [i64; 2],
}

impl<'a> Laid<'a> {
    fn around(ground: &'a WorldGround, map: &'a WorldMap, player: Vec2) -> Self {
        let step = [player.x, player.y].map(|v| (i64::from(v) + STEP_MM / 2).div_euclid(STEP_MM));
        Self {
            seen: ground.seen_from(step.map(|v| v as i32)),
            water: Water {
                whole: ground.known(),
                ..Water::new(map)
            },
            origin: step.map(|v| v * STEP_MM),
        }
    }
}

impl Terrain for Laid<'_> {
    fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        // Le joueur peut être à plusieurs tours vers l'est : la même place, au plus près de lui.
        let dx = (x - self.origin[0] + TURN_MM / 2).rem_euclid(TURN_MM) - TURN_MM / 2;
        let [dx, dy] = [dx, y - self.origin[1]].map(|v| v as f32 / 1_000.0);
        (self.seen.height(dx, dy) * 1_000.0).round() as i32
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        let height = self.height_mm(x, y);
        self.depth_over(x, y, height)
    }

    fn depth_over(&mut self, x: i64, y: i64, height_mm: i32) -> i32 {
        self.water.over_mm(x, y, height_mm)
    }
}

/// Ce que [`HerdSim::open`] a trouvé dans les octets gardés.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Recalled {
    Nothing = 0,
    Read = 1,
    Damaged = 2,
    Newer = 3,
    /// Lus, sauf les fiches de [`Book::drop_damaged`].
    Worn = 4,
}

/// D'où vient le corps d'une espèce, dans cette séance.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Origin {
    Unknown = 0,
    Drawn = 1,
    Kept = 2,
    /// Tirée : sa fiche était abîmée ou d'un autre tirage, elle prend sa place.
    Replaced = 3,
    /// Tirée : sa fiche ne sert pas ici, et reste.
    OutOfReach = 4,
}

/// Ce que la partie demande pour une espèce, face à ce joueur.
fn asked(fauna: &Fauna, s: &rules::Species, player: &Reference) -> Option<Draw> {
    let level = gap_at(fauna.seed, s, RUNG);
    // Sans `..` : un trait ajouté aux règles ne passe pas inaperçu.
    let rules::SpeciesTraits {
        size,
        speed,
        defence,
        tempo,
        flesh,
        light,
    } = s.traits(level, player.mass_g);
    Some(Draw {
        seed: s.body_seed,
        climate: Climate {
            habitat: Habitat::from_code(s.habitat)?,
            fat: s.fat,
            fur: s.fur,
            limbs: s.limbs,
        },
        level,
        traits: SpeciesTraits {
            size,
            speed,
            defence,
            tempo,
            flesh,
            light,
        },
    })
}

/// La robe de chaque espèce, par numéro (spec 045, règle 24) : dans une même province, jamais deux qui se
/// confondent à cinquante mètres, et une gamme qui va à toutes les provinces où elle vit. Se recalcule de la
/// graine, sans bâtir de corps. Rend aussi le nombre de paires admises sous la même case, faute de place.
fn robes(fauna: &Fauna, biomes: &[u8; PROVINCES], player: &Reference) -> (Vec<(Look, Lands)>, u32) {
    let lives = lives(fauna, biomes, player);
    let range = |k: usize| fauna.species[k].range;
    let dealt = deal(&lives, |a, b| range(a) & range(b) != 0);
    let worn = lives.iter().map(|life| life.lands);
    (dealt.looks.into_iter().zip(worn).collect(), dealt.doubles)
}

/// Ce que la robe de chaque espèce sait d'elle, par numéro.
fn lives(fauna: &Fauna, biomes: &[u8; PROVINCES], player: &Reference) -> Vec<Life> {
    let life = |s: &rules::Species| {
        let draw = asked(fauna, s, player);
        Life {
            seed: s.body_seed,
            traits: draw.as_ref().map(|d| d.traits).unwrap_or_default(),
            fars: worn_by(draw.as_ref().map_or("", |d| {
                breed_from(d.seed, &d.traits, d.climate.habitat, d.level, player)
            })),
            habitat: draw.map_or(Habitat::Grassland, |d| d.climate.habitat),
            lands: lands(biomes, s),
            scavenges: s.diet == Diet::Scavenger,
        }
    };
    fauna.species.iter().map(life).collect()
}

/// Les milieux de toutes ses provinces.
fn lands(biomes: &[u8; PROVINCES], s: &rules::Species) -> Lands {
    let home = Habitat::from_code(s.habitat).unwrap_or(Habitat::Grassland);
    (0..PROVINCES)
        .filter(|p| s.lives_in(*p))
        .filter_map(|p| Habitat::from_code(biomes[p]))
        .fold(Lands::of(home), Lands::with)
}

/// La faune de la partie, ses corps déjà tirés et ses groupes.
struct World {
    fauna: Fauna,
    /// La case de la robe de chaque espèce et les milieux où elle vit, par numéro.
    robes: Vec<(Look, Lands)>,
    /// Paires d'une même province sous la même case, faute de place.
    doubles: u32,
    /// Le joueur de référence, et les espèces que la partie garde.
    book: Book,
    /// Le bloc d'un jeu plus récent, rendu tel quel : rien de cette séance ne le remplace.
    sealed: Option<Vec<u8>>,
    recalled: Recalled,
    /// Fiches illisibles à l'ouverture, sorties du livre.
    worn: Vec<u32>,
    paces: Paces,
    /// Demi-longueur de son corps, en mm.
    radius_mm: i32,
    bodies: BTreeMap<u32, Option<Species>>,
    origins: BTreeMap<u32, Origin>,
    sowing: Sowing,
    herds: Herds,
    /// Pour les preuves : seules les espèces paisibles sont posées.
    peaceful: bool,
}

impl World {
    /// `kept` : ce qu'a rendu [`Self::kept`], ou rien. Des octets qu'on ne lit pas laissent un livre neuf.
    fn new(
        seed: u64,
        ground: &Ground<WorldMap>,
        site: &str,
        player: &[u8],
        peaceful: bool,
        kept: &[u8],
        temper: Temper,
    ) -> Option<Self> {
        let map = ground.map();
        let (_, birth) = births(map).into_iter().find(|(key, _)| *key == site)?;
        let (_, near) = (map.birthplaces().into_iter()).find(|(key, _)| *key == site)?;
        let player = decode(player).ok()?;
        let able = Capabilities::of(&player).ground;
        let atlas = provinces(map);
        let fauna = Fauna::draw(seed, &atlas, birth)?;
        let fresh = || Book::new(&Reference::of(&player));
        let (mut book, mut recalled) = match Book::read(kept) {
            _ if kept.is_empty() => (fresh(), Recalled::Nothing),
            Ok(book) => (book, Recalled::Read),
            Err(SheetError::Damaged) => (fresh(), Recalled::Damaged),
            Err(SheetError::Newer(_)) => (fresh(), Recalled::Newer),
        };
        let worn = book.drop_damaged();
        if !worn.is_empty() {
            recalled = Recalled::Worn;
        }
        let biomes = atlas.each_ref().map(|province| province.biome);
        let (robes, doubles) = robes(&fauna, &biomes, &book.player());
        Some(Self {
            radius_mm: Silhouette::of(&player).length / 2,
            robes,
            doubles,
            book,
            worn,
            sealed: (recalled == Recalled::Newer).then(|| kept.to_vec()),
            recalled,
            paces: Paces {
                walk: able.walk_mm_s as i32,
                cruise: able.cruise_mm_s as i32,
            },
            bodies: BTreeMap::new(),
            origins: BTreeMap::new(),
            sowing: Sowing::new(&fauna).around_birth(ground, ground.landing(near)),
            herds: Herds::new(&fauna, RUNG, temper, Load::default()),
            peaceful,
            fauna,
        })
    }

    /// Le joueur tel que les bêtes le perçoivent : l'heure est au pays, le jour à sa vie.
    fn player(&self, land: &Land, prey: Prey, at: Vec2, noise_mm: i32) -> Player {
        Player {
            at,
            radius_mm: self.radius_mm,
            noise_mm,
            in_water: prey.in_water,
            water_mm: prey.water_mm,
            sheltered: prey.sheltered,
            wounded: prey.wounded,
            night: land.country.clock().is_night(),
            day: land.seen_day(),
            ..Player::default()
        }
    }

    /// Une espèce qui fuit ou s'approche en paix.
    fn is_peaceful(&self, number: u32) -> bool {
        let species = self.fauna.species.get(number as usize);
        species
            .is_some_and(|s| matches!(s.temperament, Temperament::Fearful | Temperament::Sociable))
    }

    /// Ce qu'un carré porte ici : son groupe et ses remplaçants (règle 23) ; avec `peaceful`, les
    /// paisibles seulement, dans le même ordre.
    fn allowed(&self, mut group: Group) -> Option<Group> {
        if !self.peaceful {
            return Some(group);
        }
        let mut others = std::mem::take(&mut group.instead);
        others.retain(|g| self.is_peaceful(g.species));
        if !self.is_peaceful(group.species) {
            if others.is_empty() {
                return None;
            }
            group = others.remove(0);
        }
        group.instead = others;
        Some(group)
    }

    fn kept(&self) -> Vec<u8> {
        self.sealed.clone().unwrap_or_else(|| self.book.write())
    }

    /// Le corps d'une espèce qui va vivre dans le monde : la partie le garde.
    fn adopt(&mut self, number: u32) -> Option<&Species> {
        self.body(number)?;
        let asked = self.fauna.species.get(number as usize)?.body_seed;
        let made = self.bodies.get(&number)?.as_ref()?;
        self.book.keep(made, asked);
        Some(made)
    }

    /// Le corps d'une espèce : celui que la partie garde, sinon tiré face au joueur de référence.
    /// `None` si aucune graine ne tient.
    fn body(&mut self, number: u32) -> Option<&Species> {
        let (fauna, book, worn) = (&self.fauna, &self.book, &self.worn);
        let robes = &self.robes;
        let origins = &mut self.origins;
        let player = &book.player();
        let made = self.bodies.entry(number).or_insert_with(|| {
            let s = fauna.species.get(number as usize)?;
            let draw = asked(fauna, s, player)?;
            let origin = match book.find(number, &draw) {
                Found::Kept(kept) => {
                    origins.insert(number, Origin::Kept);
                    return Some(*kept);
                }
                Found::Nothing if !worn.contains(&number) => Origin::Drawn,
                Found::OutOfReach => Origin::OutOfReach,
                Found::Nothing | Found::Stale => Origin::Replaced,
            };
            origins.insert(number, origin);
            let mut made =
                standing_species(draw.seed, &draw.traits, draw.climate, draw.level, player)?;
            made.number = number;
            let (look, lands) = robes[number as usize];
            made.wear(look, lands);
            Some(made)
        });
        made.as_ref()
    }

    fn build(&mut self, number: u32) -> Option<Build> {
        let body = self.body(number)?;
        let able = Capabilities::of(&body.recipe).ground;
        Some(Build {
            leg: able.leg_length_mm as f32 / 1_000.0,
            sprint: able.sprint_mm_s as f32 / 1_000.0,
            radius: body.size.length as f32 / 2_000.0,
            mass_g: body.mass_g,
        })
    }
}

/// La faune qui vit autour du joueur, dans le monde de `ground`.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub(crate) struct HerdSim {
    base: Base<RefCounted>,
    ground: Option<Gd<WorldGround>>,
    country: Option<Gd<CountrySim>>,
    world: Option<World>,
    prey: Prey,
    bodies: Bodies,
    /// L'allure que la prochaine partie ouverte recevra.
    temper: Temper,
    feast: Feast,
    /// Ce que `carcasses` a rendu, et pour quel `flesh_count`.
    carcasses: (u32, Array<VarDictionary>),
}

/// L'état du joueur qui change la conduite des bêtes (`HerdSim.set_prey`). La nuit est au pays.
#[derive(Clone, Copy, Default)]
struct Prey {
    sheltered: bool,
    wounded: bool,
    in_water: bool,
    water_mm: i32,
}

impl HerdSim {
    /// Le joueur, pour ce qui ne dépend que de sa place et de son jour.
    fn at(&self, player: Vector2i) -> Player {
        let held = self.country.as_ref().map(|country| country.bind());
        let land = held.as_ref().and_then(|held| held.land.as_ref());
        Player {
            at: place(player),
            day: land.map_or(0, Land::seen_day),
            ..Player::default()
        }
    }
}

#[godot_api]
impl HerdSim {
    /// L'allure choisie pour cette vie : 0 calme, 1 vive, 2 rude ; tout autre nombre, vive, comme
    /// `WildSim`. À dire avant `open`, qui la donne aux bêtes ; sans cet appel, vive.
    #[func]
    fn set_temper(&mut self, temper: i64) {
        self.temper = temper_of(temper);
    }

    /// L'allure que les bêtes ont reçue à l'ouverture (0 à 2) ; -1 sans faune. Pour les preuves.
    #[func]
    fn temper(&self) -> i64 {
        let world = self.world.as_ref();
        world.map_or(-1, |w| w.herds.temper() as i64)
    }

    /// Tire la faune de la partie sur la carte de `ground`, qui doit être prête. `country` : son pays,
    /// déjà ouvert ; les bêtes y lisent la graine, le jour et la nuit. `site` : le lieu de
    /// naissance (`low_streets`…). `player` : la recette du joueur au départ, dont dépend la taille
    /// des espèces. `peaceful` : aucune espèce qui attaque, pour les preuves. `kept` : les espèces que la
    /// partie garde, ce qu'a rendu `kept()`, ou rien ; `recalled` dit ce qu'on y a lu. Faux si le reste
    /// manque ; il n'y a alors aucune bête. Prend jusqu'à 90 ms : pendant le chargement.
    #[func]
    fn open(
        &mut self,
        ground: Gd<WorldGround>,
        country: Gd<CountrySim>,
        site: GString,
        player: PackedByteArray,
        peaceful: bool,
        kept: PackedByteArray,
    ) -> bool {
        let seed = country.bind().land.as_ref().map(|land| land.country.seed());
        self.world = (ground.bind().known().zip(seed)).and_then(|(known, seed)| {
            World::new(
                seed,
                known,
                &site.to_string(),
                player.as_slice(),
                peaceful,
                kept.as_slice(),
                self.temper,
            )
        });
        self.feast.forget_kinds();
        if let Some(world) = &mut self.world {
            self.feast.renew(&mut world.herds);
        }
        let doubles = self.world.as_ref().map_or(0, |world| world.doubles);
        if doubles > 0 {
            godot_print!("HERDS: {doubles} pairs share a robe in one province");
        }
        self.ground = Some(ground);
        self.country = Some(country);
        self.world.is_some()
    }

    /// Ce que `open` a lu des espèces gardées : 0 rien à lire, 1 toutes, 2 octets abîmés, 3 octets d'un jeu
    /// plus récent, 4 toutes sauf `worn`. À 2 et 3 les espèces se tirent de la graine ; à 3, `kept` rendra
    /// ces octets tels quels.
    #[func]
    fn recalled(&self) -> i64 {
        let world = self.world.as_ref();
        world.map_or(Recalled::Nothing, |w| w.recalled) as i64
    }

    /// Les espèces dont la fiche était illisible à l'ouverture : la première bête bâtie la remplace.
    #[func]
    fn worn(&self) -> PackedInt32Array {
        let world = self.world.as_ref();
        world.map_or_else(PackedInt32Array::new, |w| {
            w.worn.iter().map(|k| *k as i32).collect()
        })
    }

    /// D'où vient le corps que `body` ou `adopt` a rendu : 0 pas encore demandé, 1 tiré, 2 relu de sa
    /// fiche, 3 tiré à la place d'une fiche abîmée ou d'un autre tirage, 4 tiré à côté d'une fiche qui
    /// reste (corps refusé, ou jeu plus récent).
    #[func]
    fn origin(&self, species: i64) -> i64 {
        let known = |w: &World| w.origins.get(&u32::try_from(species).ok()?).copied();
        self.world
            .as_ref()
            .and_then(known)
            .unwrap_or(Origin::Unknown) as i64
    }

    /// Les espèces à garder avec la partie, et le joueur à qui elles se mesurent. Vide sans faune.
    #[func]
    fn kept(&self) -> PackedByteArray {
        let world = self.world.as_ref();
        world.map_or_else(PackedByteArray::new, |w| w.kept().as_slice().into())
    }

    /// Comme `body`, pour une espèce qui va vivre dans le monde : la partie garde ce corps.
    #[func]
    fn adopt(&mut self, species: i64) -> VarDictionary {
        self.told(species, World::adopt)
    }

    /// Les espèces dont il faut bâtir le corps, la plus proche du joueur d'abord.
    #[func]
    fn wanted(&self, player: Vector2i) -> PackedInt32Array {
        let here = [self.at(player)];
        let wanted = self.world.iter().flat_map(|w| w.herds.wanted(&here));
        wanted.map(|number| number as i32).collect()
    }

    /// Les espèces encore à portée : un corps bâti d'une autre peut se rendre par `disembody`.
    #[func]
    fn in_reach(&self, player: Vector2i) -> PackedInt32Array {
        let here = [self.at(player)];
        let near = self.world.iter().flat_map(|w| w.herds.in_reach(&here));
        near.map(|number| number as i32).collect()
    }

    /// Le corps de cette espèce est rendu : ses bêtes s'endorment au pas suivant.
    #[func]
    fn disembody(&mut self, species: i64) {
        if let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) {
            world.herds.disembody(number);
        }
    }

    /// Le joueur vient d'être posé ailleurs : ses environs peuvent s'éveiller même tout près.
    #[func]
    fn arrive(&mut self) {
        if let Some(world) = &mut self.world {
            world.herds.arrive();
        }
    }

    /// Le joueur est à l'abri dans un gîte, blessé, hors d'atteinte dans l'eau, et l'eau où il est (`safe`,
    /// `in_water` et `water_mm` de `WildSim.tick`) : dit aux bêtes à chaque `step`, jusqu'au prochain appel.
    /// Tout est faux ou nul au départ, et le reste sans vie ouverte.
    #[func]
    fn set_prey(&mut self, sheltered: bool, wounded: bool, in_water: bool, water_mm: i64) {
        self.prey = Prey {
            sheltered,
            wounded,
            in_water,
            water_mm: water_mm.clamp(0, i64::from(i32::MAX)) as i32,
        };
    }

    /// Ce que mange cette bête, à lire après `step` : `id` et `day` de la carcasse, comme dans `carcasses`,
    /// `asks` (sa gueule attend une place : mener le geste, puis `serve`) et `grips` (ses dents tiennent ; la
    /// prise est dans `grips`). Vide si elle n'est pas à table.
    #[func]
    fn meal(&self, beast: i64) -> VarDictionary {
        let (Some(world), Ok(beast)) = (&self.world, u32::try_from(beast)) else {
            return VarDictionary::new();
        };
        let Some(meal) = world.herds.meal(beast) else {
            return VarDictionary::new();
        };
        vdict! {
            "id" => i64::from(meal.on.id),
            "day" => i64::from(meal.on.day),
            "asks" => meal.asks,
            "grips" => meal.grips,
        }
    }

    /// Ce groupe (`group` de `step`) est en sortie vers une carcasse, retour compris, même endormi.
    #[func]
    fn is_out(&self, group: i64) -> bool {
        let (Some(world), Ok(group)) = (&self.world, u32::try_from(group)) else {
            return false;
        };
        world.herds.is_out(group)
    }

    /// La réponse à `asks`, quand les dents touchent. `touched` faux : le geste a manqué, elle renonce. `place` :
    /// une place comme celles d'`aim` ; vide, sans corps montré, la règle prend la plus charnue de son côté.
    /// Rend le numéro de la prise ; un refus a aussi le sien, il vient par `ends` et elle demande encore. 0 :
    /// rien n'est parti (elle ne demandait rien, elle renonce, ou place illisible).
    #[func]
    fn serve(&mut self, beast: i64, touched: bool, place: VarDictionary) -> i64 {
        let answer = if !touched {
            Some(Serve::Missed)
        } else if place.is_empty() {
            Some(Serve::Any)
        } else {
            read_place(&place).map(Serve::At)
        };
        let (Some(world), Ok(beast), Some(answer)) =
            (&mut self.world, u32::try_from(beast), answer)
        else {
            return 0;
        };
        world.herds.serve(beast, answer).map_or(0, i64::from)
    }

    /// Dans l'eau dite par `set_prey`, le joueur et une bête de cette espèce peuvent-ils s'atteindre ? Sinon
    /// elle ne l'attaque pas, et la morsure du joueur sur elle manque. Le gîte n'est pas compté.
    #[func]
    fn can_reach(&self, species: i64) -> bool {
        let player = Player {
            in_water: self.prey.in_water,
            water_mm: self.prey.water_mm,
            ..Player::default()
        };
        let world = self.world.as_ref().zip(u32::try_from(species).ok());
        world.is_some_and(|(world, number)| world.herds.can_reach(number, &player))
    }

    /// Nombre d'espèces de la faune de la partie, numérotées à partir de 0. Pour le debug.
    #[func]
    fn species_count(&self) -> i64 {
        self.world
            .as_ref()
            .map_or(0, |w| w.fauna.species.len() as i64)
    }

    /// Debug : pose un groupe de `count` bêtes (1 à 8) de cette espèce autour de `at`, à la place du
    /// groupe du carré. Il s'éveille quand son corps est bâti (`wanted`, puis `embody`). Faux sans
    /// faune ou pour une espèce inconnue.
    #[func]
    fn summon(&mut self, species: i64, at: Vector2i, count: i64) -> bool {
        let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) else {
            return false;
        };
        if number as usize >= world.fauna.species.len() {
            return false;
        }
        let middle = place(at);
        let square = squares_around(middle, 0).first().map(|(_, square)| *square);
        let Some(square) = square else {
            return false;
        };
        let count = count.clamp(1, i64::from(MOST)) as i32;
        let places = (0..count).map(|k| Vec2 {
            x: (middle.x + (k % 3 - 1) * 2_500).rem_euclid(WIDTH_MM),
            y: middle.y + (k / 3) * 2_500,
        });
        world.herds.summon(Group {
            id: square,
            species: number,
            seed: u64::from(square) << 8 | u64::from(number),
            at: middle,
            places: places.collect(),
            instead: Vec::new(),
            sheltered: false,
            stays: true,
        });
        true
    }

    /// Le corps d'une espèce, aux clés de `FaunaSim.species`, avec `diet` (0 broute, 1 petite proie,
    /// 2 chasse, 3 charogne, 4 de tout) et `temperament` (0 craintive, 1 territoriale, 2 chasseuse,
    /// 3 sociable), `gap`, son écart, de -2 à 2, `player_g`, la masse du joueur de référence, figée avec
    /// la partie, et `name`, le nom de l'espèce. Vide si elle n'en a pas.
    #[func]
    fn body(&mut self, species: i64) -> VarDictionary {
        self.told(species, World::body)
    }

    fn told(
        &mut self,
        species: i64,
        find: impl FnOnce(&mut World, u32) -> Option<&Species>,
    ) -> VarDictionary {
        let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) else {
            return VarDictionary::new();
        };
        let (seed, known) = (world.fauna.seed, world.fauna.species.get(number as usize));
        // Le nom vient de la règle, pas du corps : une bête relue de sa fiche garde le sien.
        let nature = known.map(|s| (s.name(), s.diet, s.temperament, gap_at(seed, s, RUNG)));
        let player_g = world.book.player().mass_g;
        let (Some((name, diet, temperament, gap)), Some(body)) = (nature, find(world, number))
        else {
            return VarDictionary::new();
        };
        let mut out = species_dictionary(body);
        out.set("name", name.as_str());
        out.set("player_g", player_g as i64);
        out.set("diet", diet as i64);
        out.set("temperament", temperament as i64);
        out.set("gap", i64::from(gap));
        out
    }

    /// La peau de cette espèce est prête : ses bêtes peuvent s'éveiller.
    #[func]
    fn embody(&mut self, species: i64) {
        let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) else {
            return;
        };
        if let Some(build) = world.build(number) {
            world.herds.embody(number, build);
        }
    }

    /// Place réelle d'une bête, à rendre avant chaque pas. Cap en radians, vitesse en m/s.
    #[func]
    fn moved(&mut self, id: i64, at: Vector2i, heading: f64, speed: f64) {
        if let Some(world) = &mut self.world {
            let (heading, speed) = (heading as f32, speed as f32);
            world.herds.moved(id as u32, place(at), heading, speed);
        }
    }

    /// Les corps ne se traversent pas (`docs/systemes/collisions-des-corps.md`) : à chaque image, avant
    /// que les corps n'avancent. Quatre entiers par corps dans `places` : numéro (-1, le joueur),
    /// place, signes (1 vole, 2 couché ou figé, 4 au gîte). Seize nombres dans `shapes` : cap à la fin
    /// du pas, vitesse, direction voulue (x, z, en m/s), avant, arrière, demi-largeur, pieds, hauteur du
    /// dos, masse, patte, dehors du décor (x, z : long de 1 s'il le touche, de moitié s'il n'est que
    /// tout près), pieds au-dessus du sol, glissade (x, z, en m/s).
    /// Rend huit nombres par corps, dans l'ordre reçu : 1 si la règle le connaît (0 : le reste ne dit
    /// rien), le pas qu'il fera (x, z), d'où quelque chose l'arrête (x, z, de longueur 0 à 1), son
    /// enfoncement, combien de corps il traverse et le plus profond enfoncement avec eux. Vide sans
    /// monde.
    #[func]
    fn part(
        &mut self,
        delta: f64,
        places: PackedInt32Array,
        shapes: PackedFloat32Array,
    ) -> PackedFloat32Array {
        let (Some(ground), Some(world)) = (&self.ground, &mut self.world) else {
            return PackedFloat32Array::new();
        };
        let ground = ground.bind();
        let Some(known) = ground.known() else {
            return PackedFloat32Array::new();
        };
        let bodies: Vec<Body> = (places.as_slice().as_chunks::<PLACE>().0.iter())
            .zip(shapes.as_slice().as_chunks::<SHAPE>().0)
            .filter_map(|(place, shape)| {
                let radius = if place[0] < 0 {
                    world.radius_mm as f32 / 1_000.0
                } else {
                    world.herds.radius_of(place[0] as u32)?
                };
                Some(solid(place, shape, radius))
            })
            .collect();
        self.feast.meet(&bodies);
        let Some(middle) = bodies.last().map(|body| body.at) else {
            return PackedFloat32Array::new();
        };
        let mut terrain = Laid::around(&ground, known.map(), middle);
        let strides = self.bodies.part(delta as f32, &bodies, &mut terrain);
        let told = places
            .as_slice()
            .as_chunks::<PLACE>()
            .0
            .iter()
            .flat_map(|place| {
                let id = number_of(place[0]);
                let found = strides.binary_search_by_key(&id, |stride| stride.id);
                found.map_or([0.0; 8], |k| {
                    let stride = &strides[k];
                    let ([x, z], [a, b]) = (stride.by, stride.against);
                    let crossing = stride.crossing as f32;
                    [1.0, x, z, a, b, stride.depth, crossing, stride.crossed]
                })
            });
        let told = told.collect();
        // Morsures et prises se lisent sur ces corps, au pas des bêtes.
        world.herds.see(&self.bodies);
        told
    }

    /// Le joueur mange cette morte (-1 : plus aucune), et son museau peut passer de `by` mètres
    /// par-dessus elle : ce que sa tête, sans cou, dépasse de son poitrail. À dire à chaque image du
    /// repas, avant `part` ; ni la morsure ni la prise ne lisent autre chose qu'avant.
    #[func]
    fn lean_over(&mut self, id: i64, by: f64) {
        let meal = u32::try_from(id).ok().map(|on| (on, by as f32));
        self.bodies.lean(PLAYER, meal);
    }

    /// Un pas, à l'heure du pays et au jour de la vie qui s'y joue. `speed` (m/s) et
    /// `crouching` : ce que le joueur laisse percevoir. Une fiche par bête éveillée : `id` (stable), `group`, `species`, `seed`, `at` (où poser son corps quand elle
    /// apparaît), `heading` (cap voulu, donné même à l'arrêt), `pace` (allure voulue, de 0 à 1, en
    /// part de sa pointe), `posture` (0 broute, 1 guette, 2 marche, 3 fuit, 4 menace, 5 charge,
    /// 6 chasse, 7 morte, 8 mange : `meal`), `strikes` (son coup porte, à ce pas seulement), `wary` (elle regarde le joueur parce
    /// qu'elle l'a perçu ; faux quand elle lève la tête d'elle-même) et, si elle regarde quelque chose,
    /// `gaze` (sa place). Une bête absente s'est endormie.
    #[func]
    fn step(
        &mut self,
        delta: f64,
        player: Vector2i,
        speed: f64,
        crouching: bool,
    ) -> Array<VarDictionary> {
        let (Some(ground), Some(world)) = (&self.ground, &mut self.world) else {
            return Array::new();
        };
        let held = self.country.as_ref().map(|country| country.bind());
        let Some(land) = held.as_ref().and_then(|held| held.land.as_ref()) else {
            return Array::new();
        };
        world.herds.set_day(land.country.clock().day());
        let ground = ground.bind();
        let Some(known) = ground.known() else {
            return Array::new();
        };
        let speed = (speed * 1_000.0) as i32;
        let noise = (world.paces).noise_mm(speed, crouching, world.herds.temper());
        let players = [world.player(land, self.prey, place(player), noise)];
        // Un carré par image : le semis d'un carré prend de 0,3 à 1 ms.
        if let Some(square) = world.herds.lacking(&players).first() {
            let group = world.sowing.sow(known, *square);
            let group = group.and_then(|group| world.allowed(group));
            world.herds.lay(*square, group);
        }
        let mut terrain = Laid::around(&ground, known.map(), players[0].at);
        let beasts = world.herds.step(delta as f32, &players, &mut terrain);
        let beasts = beasts.iter().map(told).collect();
        self.feast.gather(&world.herds);
        beasts
    }

    /// Pour les preuves : ne garde que l'espèce paisible de la province de `near`, et rend la place
    /// de son groupe le plus proche. Zéro s'il n'y en a pas à `rings` carrés de 128 m à la ronde.
    /// Les corps sont à redonner par `embody` ; bouches et tables de chair le sont ici.
    #[func]
    fn show_only_peaceful(&mut self, near: Vector2i, rings: i64) -> Vector2i {
        let (Some(ground), Some(world)) = (&self.ground, &mut self.world) else {
            return Vector2i::ZERO;
        };
        let ground = ground.bind();
        let near = place(near);
        let rings = rings.clamp(0, i64::from(i32::MAX / SIDE_MM)) as i32;
        let found = ground.known().and_then(|known| {
            let species = world.sowing.peaceful(province_at(near))?;
            world.sowing.nearest(known, species, near, rings)
        });
        let Some(group) = found else {
            return Vector2i::ZERO;
        };
        let load = Load {
            only: Some(group.species),
            ..Load::default()
        };
        world.herds = Herds::new(&world.fauna, RUNG, world.herds.temper(), load);
        self.feast.renew(&mut world.herds);
        Vector2i::new(group.at.x, group.at.y)
    }
}

/// Nombres par corps dans `HerdSim.part`.
const PLACE: usize = 4;
const SHAPE: usize = 16;

fn number_of(id: i32) -> u32 {
    u32::try_from(id).unwrap_or(PLAYER)
}

fn solid(place: &[i32], shape: &[f32], radius: f32) -> Body {
    Body {
        id: number_of(place[0]),
        at: Vec2 {
            x: place[1],
            y: place[2],
        },
        heading: shape[0],
        speed: shape[1],
        will: [shape[2], shape[3]],
        front: shape[4],
        back: shape[5],
        girth: shape[6],
        radius,
        feet: shape[7],
        tall: shape[8],
        mass: shape[9],
        leg: shape[10],
        wall: [shape[11], shape[12]],
        lift: shape[13],
        drift: [shape[14], shape[15]],
        aloft: place[3] & 1 != 0,
        fixed: place[3] & 2 != 0,
        housed: place[3] & 4 != 0,
    }
}

fn place(at: Vector2i) -> Vec2 {
    Vec2 { x: at.x, y: at.y }
}

fn told(b: &Beast) -> VarDictionary {
    let mut out = vdict! {
        "id" => i64::from(b.id),
        "group" => i64::from(b.group),
        "species" => i64::from(b.species),
        "seed" => b.seed as i64,
        "at" => Vector2i::new(b.at.x, b.at.y),
        "heading" => b.heading,
        "pace" => b.pace,
        "posture" => b.posture as i64,
        "strikes" => b.strikes,
        "wary" => b.wary,
    };
    if let Some(gaze) = b.gaze {
        out.set("gaze", Vector2i::new(gaze.x, gaze.y));
    }
    out
}

#[cfg(test)]
#[path = "../examples/allure/draw.rs"]
mod survey;

#[cfg(test)]
mod tests {
    use super::*;
    use core_sim::country::Country;
    use core_sim::herds::{apart, Posture};
    use core_sim::planet::grid::CELLS;
    use core_sim::planet::{basins_near, center_of, Basin};
    use core_sim::vitals::{DAWN, NIGHT};
    use core_sim::wild::{Senses, Wild, WildConfig};
    use creature_core::{encode, Recipe};
    use creature_mesh::families;
    use creature_mesh::sheet::Sheet;
    use creature_mesh::species::{lightness, species_of, LEAST_PELT_LIGHT};
    use std::sync::OnceLock;

    #[test]
    fn a_lake_is_deep_and_dry_land_is_not() {
        let ground = Ground::world(1);
        let map = ground.map();
        let mut water = Water::new(map);
        let mut depth = |cell: usize| {
            let [x, y] = [center_of(cell).x, center_of(cell).y].map(i64::from);
            // Un tour plus loin, c'est la même place.
            let level = water.level_mm(x + TURN_MM, y);
            assert_eq!(level, water.level_mm(x, y));
            level - ground.height_mm(x, y)
        };
        let lakes: Vec<usize> = (0..CELLS)
            .filter(|cell| map.lake_level_mm(*cell).is_some())
            .collect();
        let deepest = lakes.iter().map(|cell| depth(*cell)).max();
        assert!(deepest > Some(2_000), "{deepest:?}");
        // À 5 km au moins de tout lac, bien au-dessus de la mer : au sec.
        let dry = (0..CELLS).step_by(97).find(|cell| {
            let far = |lake: &usize| apart(center_of(*cell), center_of(*lake)).length();
            let at = center_of(*cell);
            ground.height_mm(at.x.into(), at.y.into()) > 5_000
                && lakes.iter().all(|lake| far(lake) > 5_000_000)
        });
        assert!(depth(dry.expect("dry land")) < -5_000);
        // De part et d'autre de la couture, et aux deux bords : la même règle, sans déborder.
        for (x, y) in [(0, 0), (TURN_MM - 1, i64::from(DEPTH_MM) - 1), (-1, -1)] {
            assert!(Water::new(map).level_mm(x, y) >= 0);
        }
        let seam = lakes.iter().map(|cell| center_of(*cell));
        for at in seam.filter(|at| at.x < CELL_MM) {
            let level = map.lake_level_mm(cell_at(at)).unwrap_or(0);
            assert!(Water::new(map).level_mm(-1, at.y.into()) >= level);
        }
    }

    fn ground() -> &'static Ground<WorldMap> {
        static GROUND: OnceLock<Ground<WorldMap>> = OnceLock::new();
        GROUND.get_or_init(|| Ground::world(1))
    }

    fn world_at(site: &str, player: &Recipe, kept: &[u8]) -> World {
        tempered(site, player, kept, Temper::default())
    }

    fn tempered(site: &str, player: &Recipe, kept: &[u8], temper: Temper) -> World {
        World::new(1, ground(), site, &encode(player), false, kept, temper).unwrap()
    }

    fn world(player: &Recipe, kept: &[u8]) -> World {
        world_at("meltwater_pool", player, kept)
    }

    fn born() -> Recipe {
        families::slab().unwrap()
    }

    /// Les robes de la vraie faune, dans deux cents vies par lieu de naissance : jamais deux fois la même
    /// case dans une province, et chaque espèce reçoit les milieux de toutes ses provinces.
    #[test]
    fn no_two_robes_of_a_province_look_alike() {
        let atlas = provinces(ground().map());
        let biomes = atlas.each_ref().map(|province| province.biome);
        let player = Reference::of(&born());
        let (mut species, mut crowded, mut mixed) = (0, 0, 0);
        for (_, birth) in births(ground().map()) {
            for seed in 0..200 {
                let Some(fauna) = Fauna::draw(seed, &atlas, birth) else {
                    continue;
                };
                let (worn, doubles) = robes(&fauna, &biomes, &player);
                assert_eq!((worn.clone(), doubles), robes(&fauna, &biomes, &player));
                let mut same = 0;
                for (a, one) in fauna.species.iter().enumerate() {
                    let lives: Vec<Habitat> = (0..PROVINCES)
                        .filter(|p| one.lives_in(*p))
                        .map(|p| Habitat::from_code(biomes[p]).unwrap())
                        .collect();
                    assert!(lives.iter().all(|h| worn[a].1.iter().any(|own| own == *h)));
                    let cold = |h: &Habitat| matches!(h, Habitat::Ice | Habitat::Tundra);
                    assert_eq!(worn[a].1.is_cold(), lives.iter().all(cold));
                    mixed += u32::from(lives.iter().any(cold) && !lives.iter().all(cold));
                    let met = |b: &usize| fauna.species[*b].range & one.range != 0;
                    same += (0..a)
                        .filter(met)
                        .filter(|b| worn[*b].0 == worn[a].0)
                        .count();
                }
                assert_eq!(same, doubles as usize, "{birth} {seed}");
                species += fauna.species.len();
                crowded += doubles;
            }
        }
        println!("ROBES: {species} species, {mixed} partly cold, {crowded} doubles");
        assert_eq!(crowded, 0);
        assert!(mixed > 0);
    }

    /// La cause de chaque robe du monde 1, à comparer d'un code à l'autre : la case que la graine voulait, celle
    /// qu'elle a, et la voisine qui lui a pris la sienne.
    /// `cargo test --release -p godot_bridge why_each_robe -- --ignored --nocapture`
    #[test]
    #[ignore = "a table to read, not a proof"]
    fn why_each_robe() {
        let world = world(&born(), &[]);
        let biomes = provinces(ground().map()).map(|province| province.biome);
        let lives = lives(&world.fauna, &biomes, &Reference::of(&born()));
        for (at, life) in lives.iter().enumerate() {
            let (wish, worn) = (Look::of(life), world.robes[at].0);
            let met =
                |k: &usize| world.fauna.species[*k].range & world.fauna.species[at].range != 0;
            let rival = (0..at).filter(met).find(|k| world.robes[*k].0 == wish);
            let told = |look: Look| format!("{:?} {:?}", look.far(), look.tier());
            println!("ROBE\t{at}\t{}\t{}\t{rival:?}", told(wish), told(worn));
        }
    }

    /// Les corps d'une vie, rencontrés dans un sens puis dans l'autre : les mêmes robes. Aucune ne passe la
    /// clarté d'un sable hors du froid, et deux bêtes à poil d'une province se distinguent.
    #[test]
    fn a_robe_never_depends_on_who_was_met_first() {
        let (mut one, mut other) = (world(&born(), &[]), world(&born(), &[]));
        let all = count(&one);
        let there: Vec<Option<Species>> = (0..all).map(|k| one.body(k).cloned()).collect();
        for k in (0..all).rev() {
            let back = other.body(k).map(whole);
            assert_eq!(back, there[k as usize].as_ref().map(whole), "{k}");
        }
        for (a, s) in there.iter().enumerate() {
            let Some(s) = s else { continue };
            let light = lightness(s.hide.base);
            let fair = one.robes[a].1.is_cold() || light < 155 || !s.hide.down;
            assert!(fair, "{a}: {:?}", s.hide.base);
            for (b, o) in there[..a].iter().enumerate() {
                let Some(o) = o else { continue };
                let met = one.fauna.species[a].range & one.fauna.species[b].range != 0;
                if met && s.hide.down && o.hide.down {
                    let gap = (light - lightness(o.hide.base)).abs();
                    assert!(gap >= LEAST_PELT_LIGHT || s.far() != o.far(), "{a} {b}");
                }
            }
        }
    }

    /// La plus grande graine de robe tient dans la fiche : relue, la case est la même.
    #[test]
    fn the_highest_robe_seed_reads_back() {
        let mut made = world(&born(), &[]).body(0).unwrap().clone();
        for code in 0..Look::COUNT {
            made.hide.seed = (i32::MAX as u32 - Look::COUNT) / Look::COUNT * Look::COUNT + code;
            let sheet = Sheet::of(&made, 1, &Reference::of(&born()));
            let again = Sheet::read(&sheet.write()).unwrap().species().unwrap();
            assert_eq!((again.look(), again.hide), (made.look(), made.hide));
        }
    }

    /// Le relevé de l'allure (`examples/allure`) mesure les bêtes du jeu, pas d'autres : même faune, même
    /// graine retenue, même recette, face à deux joueurs, sur un lieu entier. Une graine sautée est rare, une
    /// ou deux sur cent : on parcourt les lieux jusqu'à en tenir une.
    #[test]
    fn a_survey_draws_the_beasts_of_the_game() {
        let mut skipped = 0;
        for (site, _) in core_sim::fauna::births(ground().map()) {
            for player in [born(), families::fan_wing().unwrap()] {
                let mut game = world_at(site, &player, &[]);
                let own = Reference::of(&player);
                assert_eq!(game.book.player(), own);
                let fauna = survey::fauna(1, ground().map(), site).unwrap();
                assert_eq!(fauna, game.fauna);
                let worn = survey::robes(&fauna, ground().map(), &own);
                assert_eq!(worn, game.robes);
                for s in &fauna.species {
                    let order = survey::Order::of(&fauna, s, &own).unwrap();
                    let first = order.standing(&own, worn[s.number as usize]).next();
                    let played = game.body(s.number);
                    let told = |b: &Species| (b.seed, encode(&b.recipe), b.cover, b.hide, b.mass_g);
                    let (turn, found) = first.unzip();
                    let same = found.as_ref().map(told) == played.map(told);
                    assert!(same, "{site} {}", s.number);
                    skipped += turn.unwrap_or(0);
                }
            }
            if skipped > 0 {
                return;
            }
        }
        panic!("no seed was skipped in ten places: the step between seeds is not proved");
    }

    /// Une vie neuve dans un pays au douzième jour : les bêtes reçoivent le jour de cette vie, dès
    /// l'ouverture et à chaque pas, par le chemin de `HerdSim::step`. Sans vie, celui du pays.
    #[test]
    fn the_beasts_are_told_the_day_of_the_life_not_of_the_country() {
        let world = world(&born(), &[]);
        let mut land = Land::new(Country::from_day(1, 12));
        let seen = |land: &Land| world.player(land, Prey::default(), Vec2::default(), 0);
        assert_eq!(seen(&land).day, 12);
        land.country.force_time(NIGHT);
        let mut wild = land.settle(None, || Wild::new(WildConfig::default()));
        assert_eq!(land.country.clock().day(), 13);
        assert_eq!((seen(&land).day, seen(&land).night), (1, false));
        for day in 2..5 {
            land.country.force_time(DAWN - 1);
            land.tick(&mut wild, &Senses::default());
            assert_eq!(seen(&land).day, day);
        }
        let old = Wild::load(WildConfig::default(), &wild.save());
        let mut land = Land::new(land.country);
        land.settle(old, || unreachable!());
        assert_eq!((seen(&land).day, land.country.clock().day()), (4, 16));
    }

    /// Chaque chose dite par `HerdSim.set_prey` arrive à sa place, et à elle seule.
    #[test]
    fn the_beasts_are_told_each_thing_about_the_player_in_its_place() {
        let world = world(&born(), &[]);
        let land = Land::new(Country::from_day(1, 12));
        for k in 0..4 {
            let prey = Prey {
                sheltered: k == 0,
                wounded: k == 1,
                in_water: k == 2,
                water_mm: i32::from(k == 3),
            };
            let seen = world.player(&land, prey, Vec2::default(), 0);
            let wet = seen.water_mm > 0;
            let told = [seen.sheltered, seen.wounded, seen.in_water, wet];
            assert_eq!(told, [0, 1, 2, 3].map(|i| i == k));
        }
    }

    /// Ce que Godot lit d'une espèce, et le reste.
    fn whole(s: &Species) -> String {
        format!("{s:?}")
    }

    fn count(w: &World) -> u32 {
        w.fauna.species.len() as u32
    }

    /// Une partie sauvée puis rouverte : les mêmes bêtes, tous champs compris, et le même bloc.
    #[test]
    fn a_reopened_life_has_the_same_beasts() {
        let mut first = world(&born(), &[]);
        assert_eq!(first.recalled, Recalled::Nothing);
        let empty = first.kept();
        assert_eq!(Book::read(&empty).unwrap().player(), Reference::of(&born()));
        // Regarder un corps, comme le menu de debug, ne le garde pas.
        assert!(first.body(0).is_some());
        assert_eq!(first.kept(), empty);

        let met = |w: &mut World| -> Vec<Option<String>> {
            (0..count(w)).map(|k| w.adopt(k).map(whole)).collect()
        };
        let drawn = met(&mut first);
        assert!(first.origins.values().all(|o| *o == Origin::Drawn));
        let kept = first.kept();
        println!(
            "KEPT: {} species of {}, {} bytes",
            first.book.len(),
            count(&first),
            kept.len()
        );
        assert_eq!(first.book.len(), drawn.iter().flatten().count());
        assert!(kept.len() < 100_000);

        // Une robe qu'aucun tirage ne rend : la bête ne peut venir que de sa fiche.
        let mut book = Book::new(&first.book.player());
        let dyed: Vec<Option<String>> = (0..count(&first))
            .map(|k| {
                let mut made = first.body(k)?.clone();
                made.hide.base = [k as u8, 255, 1];
                let asked = first.fauna.species[k as usize].body_seed;
                assert!(book.keep(&made, asked));
                Some(whole(&made))
            })
            .collect();
        for (kept, before) in [(kept, drawn), (book.write(), dyed)] {
            let mut again = world(&born(), &kept);
            assert_eq!(again.recalled, Recalled::Read);
            assert_eq!(again.kept(), kept);
            assert_eq!(met(&mut again), before);
            assert_eq!(again.kept(), kept);
            let bodies = again.bodies.iter().filter(|(_, body)| body.is_some());
            for (number, _) in bodies {
                assert_eq!(again.origins[number], Origin::Kept);
            }
        }
    }

    /// Le livre de deux petites bêtes d'un bâti qu'aucune graine ne rend ici, l'un fermé au tirage.
    fn forged() -> (Vec<u8>, [(u32, String); 2]) {
        let mut first = world(&born(), &[]);
        let player = first.book.player();
        let small: Vec<u32> = (0..count(&first))
            .filter(|k| {
                first.fauna.species[*k as usize].start == -1
                    && first.body(*k).is_some_and(|s| s.level < 0)
            })
            .collect();
        let mut book = Book::new(&player);
        let mut forge = |number: u32, breed: &str| {
            let drawn = first.body(number).unwrap().clone();
            let mut made = (0..200)
                .find_map(|seed| {
                    species_of(breed, seed, None, drawn.climate, -1, &player)
                        .filter(|s| encode(&s.recipe) != encode(&drawn.recipe))
                })
                .unwrap();
            // Le tirage demande toujours les mêmes traits ; c'est le corps qui n'est plus le même.
            (made.number, made.traits) = (number, drawn.traits);
            let asked = first.fauna.species[number as usize].body_seed;
            assert!(book.keep(&made, asked));
            (number, whole(&made))
        };
        let both = [forge(small[0], "spider"), forge(small[1], "courser")];
        (book.write(), both)
    }

    /// Le tirage a changé depuis : la bête gardée ne vient plus d'aucune graine, elle reste. Un
    /// arthropode, fermé au tirage, reste aussi. Et le joueur de référence est celui du premier jour, même
    /// si ses statistiques ont bougé.
    #[test]
    fn a_kept_beast_outlives_the_draw() {
        let (kept, [(spider, eight), (other, four)]) = forged();
        let player = Reference::of(&born());
        for player_now in [born(), families::fan_wing().unwrap()] {
            let mut again = world(&player_now, &kept);
            assert_eq!(again.recalled, Recalled::Read);
            assert_eq!(again.book.player(), player);
            assert_eq!(again.body(spider).map(whole).as_ref(), Some(&eight));
            assert_eq!(again.adopt(other).map(whole).as_ref(), Some(&four));
            assert_eq!(again.kept(), kept);
        }
    }

    /// La faune a changé, et le numéro porte une autre espèce, à la même graine demandée : la bête neuve
    /// prend la place, et l'autre reste.
    #[test]
    fn another_species_never_wears_a_kept_sheet() {
        let (kept, [(spider, eight), (other, four)]) = forged();
        let becomes = |change: fn(&mut core_sim::fauna::Species)| {
            let turned = |kept: &[u8]| {
                let mut w = world(&born(), kept);
                change(&mut w.fauna.species[spider as usize]);
                w
            };
            let mut moved = turned(&kept);
            let fresh = moved.adopt(spider).map(whole).unwrap();
            assert_ne!(fresh, eight);
            assert_eq!(moved.origins[&spider], Origin::Replaced);
            let mut after = turned(&moved.kept());
            assert_eq!(after.body(spider).map(whole), Some(fresh));
            assert_eq!(after.origins[&spider], Origin::Kept);
            assert_eq!(after.body(other).map(whole).as_ref(), Some(&four));
        };
        // Un autre régime.
        becomes(|s| {
            s.diet = core_sim::fauna::Diet::Hunter;
            s.nature.flesh = 64 - s.nature.flesh.min(20);
        });
        // Le même, un cran plus loin : l'écart de la fiche ne bouge pas, la taille demandée si.
        becomes(|s| {
            assert_eq!(s.start, -1);
            s.start = -2;
        });
    }

    /// La même graine de partie née ailleurs : les mêmes graines de corps, une autre faune. Ce que ferait
    /// une planète de plus. Compte les fiches qui auraient servi sans les traits.
    #[test]
    fn another_fauna_finds_no_sheet_of_the_first() {
        let mut first = world(&born(), &[]);
        for k in 0..count(&first) {
            first.adopt(k);
        }
        let kept = first.kept();
        for site in ["low_streets", "two_water_lake", "silent_ring"] {
            let mut other = world_at(site, &born(), &kept);
            let both = count(&first).min(count(&other));
            let (mut seeds, mut looser, mut served) = (0, 0, 0);
            for k in 0..both {
                let (a, b) = (
                    &first.fauna.species[k as usize],
                    &other.fauna.species[k as usize],
                );
                let gap = |w: &World, s| gap_at(w.fauna.seed, s, RUNG).clamp(-1, 1);
                let same = (a.habitat, a.fat, a.fur, a.limbs, gap(&first, a))
                    == (b.habitat, b.fat, b.fur, b.limbs, gap(&other, b));
                seeds += u32::from(a.body_seed == b.body_seed);
                looser += u32::from(same);
                let player_g = first.book.player().mass_g;
                let asked = |w: &World, s: &core_sim::fauna::Species| {
                    s.traits(gap_at(w.fauna.seed, s, RUNG), player_g)
                };
                let alike = same && asked(&first, a) == asked(&other, b);
                other.body(k);
                let origin = other.origins[&k];
                assert_eq!(origin == Origin::Kept, alike, "{site} {k} {origin:?}");
                served += u32::from(alike);
            }
            println!(
                "OTHER FAUNA {site}: {both} numbers, {seeds} same seeds, \
                 {looser} sheets without the traits, {served} with them"
            );
            assert_eq!(seeds, both);
        }
    }

    /// Abîmé : les bêtes se tirent de la graine et la partie en garde de neuves. Plus récent : pareil,
    /// et ses octets restent les siens.
    #[test]
    fn an_unread_book_never_stops_a_life() {
        let mut first = world(&born(), &[]);
        let drawn = first.adopt(0).map(whole);
        let kept = first.kept();
        let mut bent = kept.clone();
        bent[60] ^= 1;
        for bytes in [&bent[..], &kept[..kept.len() - 1], &kept[..9], &[7; 300]] {
            let mut again = world(&born(), bytes);
            assert_eq!(again.recalled, Recalled::Damaged);
            assert_eq!(again.adopt(0).map(whole), drawn);
            assert_eq!(again.kept(), kept);
        }
        let mut newer = kept.clone();
        newer[4] += 1;
        let newer = sealed(newer);
        let mut again = world(&born(), &newer);
        assert_eq!(again.recalled, Recalled::Newer);
        assert_eq!(again.adopt(0).map(whole), drawn);
        assert_eq!(again.kept(), newer);

        // Une seule fiche abîmée dans un livre sain : elle se dit, puis se remplace.
        let mut torn = kept.clone();
        // Après l'en-tête du livre et de la fiche : la version de la fiche, à zéro.
        torn[41 + 8] = 0;
        let mut again = world(&born(), &sealed(torn));
        assert_eq!(
            (again.recalled, &again.worn[..]),
            (Recalled::Worn, &[0][..])
        );
        assert_eq!(again.adopt(0).map(whole), drawn);
        assert_eq!(again.origins[&0], Origin::Replaced);
        assert_eq!(again.kept(), kept);
    }

    /// Les mêmes octets, somme refaite.
    fn sealed(mut bytes: Vec<u8>) -> Vec<u8> {
        bytes.truncate(bytes.len() - 8);
        let sum = bytes.iter().fold(0xCBF2_9CE4_8422_2325_u64, |sum, byte| {
            (sum ^ u64::from(*byte)).wrapping_mul(0x0000_0100_0000_01B3)
        });
        bytes.extend(sum.to_le_bytes());
        bytes
    }

    /// La conduite voit l'eau d'une vasque comme celle d'un lac : elle n'y mène pas une bête qui y
    /// perdrait pied (`a_pool_turns_a_herd_aside`, dans `core_sim`).
    #[test]
    fn a_basin_is_deep_for_the_beasts() {
        let ground = Ground::world(1);
        let map = ground.map();
        let births = map.birthplaces();
        let pools = births
            .iter()
            .flat_map(|(_, at)| basins_near(&ground, *at, 300_000));
        let mut water = Water {
            whole: Some(&ground),
            ..Water::new(map)
        };
        let mut count = 0;
        for basin in pools {
            let [x, y] = [basin.at.x, basin.at.y].map(i64::from);
            let depth = water.level_mm(x, y) - ground.height_mm(x, y);
            assert!(depth >= 50, "{basin:?} : {depth} mm");
            assert_eq!(water.level_mm(x - TURN_MM, y), water.level_mm(x, y));
            count += 1;
        }
        assert!(count > 8, "{count}");
    }

    fn ground_mm(ground: &Ground<WorldMap>, cell: usize) -> i32 {
        let at = center_of(cell);
        ground.height_mm(at.x.into(), at.y.into())
    }

    /// La profondeur tirée d'une hauteur connue, au sec, dans un lac et dans une vasque : le niveau de
    /// la carte moins cette hauteur. `Laid` ne se bâtit pas ici (`WorldGround` veut le moteur) ; son
    /// `depth_mm` passe par ce même calcul.
    #[test]
    fn a_known_height_gives_the_depth() {
        let ground = Ground::world(1);
        let map = ground.map();
        let mut water = Water {
            whole: Some(&ground),
            ..Water::new(map)
        };
        let lake =
            (0..CELLS).find(|cell| map.lake_level_mm(*cell) > Some(ground_mm(&ground, *cell)));
        let dry = (0..CELLS).find(|cell| {
            let at = center_of(*cell);
            Water::new(map).lake_mm(at) == 0 && ground_mm(&ground, *cell) > 5_000
        });
        let births = map.birthplaces();
        let mut pools = births
            .iter()
            .flat_map(|(_, at)| basins_near(&ground, *at, 300_000));
        let pool = pools.next().expect("a basin").at;
        let [lake, dry] = [lake, dry].map(|cell| center_of(cell.expect("a cell")));
        for (at, is_wet) in [(dry, false), (lake, true), (pool, true)] {
            let [x, y] = [at.x, at.y].map(i64::from);
            let height = ground.height_mm(x, y);
            let depth = water.over_mm(x, y, height);
            assert_eq!(depth, water.level_mm(x, y) - height);
            assert_eq!(depth > 0, is_wet, "{at:?} : {depth} mm");
        }
    }

    #[test]
    #[ignore = "mesure, à lancer avec --release --nocapture"]
    fn water_cost() {
        let ground = Ground::world(1);
        let map = ground.map();
        // Le même monde, pour choisir les places sans rien lire d'avance dans `ground`.
        let scout = Ground::world(1);
        let lake = (0..CELLS).find(|cell| map.lake_level_mm(*cell).is_some());
        let births = map.birthplaces();
        let near = births
            .iter()
            .flat_map(|(_, at)| basins_near(&scout, *at, 300_000));
        let crowd = |basin: &Basin| basins_near(&scout, basin.at, 60_000).len();
        let pool = near.max_by_key(crowd).expect("a basin");
        println!("{} vasques à 60 m de {:?}", crowd(&pool), pool.at);
        // Un pas de fuite au pire : 1 050 lectures sur 60 m autour du groupe, cache vide.
        let step = |at: Vec2, whole: Option<&Ground<WorldMap>>| {
            let mut water = Water {
                whole,
                ..Water::new(std::hint::black_box(map))
            };
            let reads = (0..1_050_i64).map(|k| {
                let (x, y) = ((k * 7_919) % 120_000, (k * 104_729) % 120_000);
                let place = [i64::from(at.x) + x - 60_000, i64::from(at.y) + y - 60_000];
                i64::from(water.level_mm(place[0], place[1]))
            });
            reads.sum::<i64>()
        };
        let lake = center_of(lake.expect("a lake"));
        for (name, at) in [("lac", lake), ("vasques", pool.at)] {
            for (with, whole) in [("sans", None), ("avec", Some(&ground))] {
                // Le premier pas lit les tronçons de rivière que personne n'a encore lus.
                let first = std::time::Instant::now();
                step(at, whole);
                let first = first.elapsed();
                let start = std::time::Instant::now();
                let sum: i64 = (0..1_000).map(|_| step(at, whole)).sum();
                println!(
                    "{name}, {with} vasques : {:?} par pas de 1 050 lectures, le premier {first:?} ({sum})",
                    start.elapsed() / 1_000
                );
            }
        }
    }

    #[test]
    fn the_player_is_heard_as_on_the_shore() {
        let paces = Paces {
            walk: 1_500,
            cruise: 4_000,
        };
        let heard = |temper| [0, 1_500, 3_000, 6_000].map(|v| paces.noise_mm(v, false, temper));
        assert_eq!(heard(Temper::Calm), [3_200, 6_400, 11_200, 20_000]);
        assert_eq!(heard(Temper::Brisk), [4_000, 8_000, 14_000, 25_000]);
        assert_eq!(heard(Temper::Harsh), [5_000, 10_000, 17_500, 31_250]);
        assert_eq!(paces.noise_mm(1_500, true, Temper::Brisk), 2_000);
    }

    /// Un sol plat et sec.
    struct Flat;

    impl Terrain for Flat {
        fn height_mm(&mut self, _: i64, _: i64) -> i32 {
            5_000
        }

        fn depth_mm(&mut self, _: i64, _: i64) -> i32 {
            -5_000
        }
    }

    /// Une minute au quatrième jour, à dix mètres de cinq chasseuses plus fortes que nous : tout ce que
    /// rend chaque pas, les pas d'annonce de la première, et le plus de menaces à la fois.
    fn a_minute_near_hunters(mut herds: Herds, species: u32) -> (Vec<Vec<Beast>>, usize, usize) {
        let at = Vec2 {
            x: 20_000_000,
            y: 16_000_000,
        };
        let me = Player {
            at,
            radius_mm: 600,
            noise_mm: 8_000,
            day: 4,
            ..Player::default()
        };
        for square in herds.lacking(&[me]) {
            herds.lay(square, None);
        }
        let square = squares_around(at, 0)[0].1;
        let near = |rank: i32| Vec2 {
            x: at.x + 10_000,
            y: at.y + (rank - 2) * 2_500,
        };
        let group = Group {
            id: square,
            species,
            seed: 77,
            at: near(2),
            places: (0..5).map(near).collect(),
            instead: vec![],
            sheltered: false,
            stays: false,
        };
        herds.lay(square, Some(group));
        let build = Build {
            leg: 0.6,
            sprint: 8.0,
            radius: 0.7,
            mass_g: 20_000,
        };
        herds.embody(species, build);
        let steps = (0..60 * 30).map(|_| herds.step(1.0 / 30.0, &[me], &mut Flat).to_vec());
        let steps: Vec<Vec<Beast>> = steps.collect();
        let warns = |b: &Beast| b.posture == Posture::Threaten;
        let first = steps
            .iter()
            .flatten()
            .find(|b| warns(b))
            .expect("a threat")
            .id;
        let hers = steps.iter().flatten().filter(|b| b.id == first);
        let warned = hers.skip_while(|b| !warns(b)).take_while(|b| warns(b));
        let pressing = |s: &Vec<Beast>| s.iter().filter(|b| b.posture >= Posture::Threaten).count();
        let most = steps.iter().map(pressing).max().unwrap_or(0);
        let warned = warned.count();
        (steps, warned, most)
    }

    /// L'allure de la vie arrive aux bêtes. Vive : au bit près, celles d'avant. D'une allure à l'autre,
    /// la même faune, le même semis et les mêmes octets gardés ; seule la conduite change.
    #[test]
    fn the_beasts_live_at_the_temper_of_the_life() {
        let at = |temper| tempered("meltwater_pool", &born(), &[], temper);
        let brisk = at(Temper::Brisk);
        let hunts = |s: &&core_sim::fauna::Species| {
            s.temperament == Temperament::Hunting && gap_at(brisk.fauna.seed, s, RUNG) > 0
        };
        let hunter = brisk.fauna.species.iter().position(|s| hunts(&s)).unwrap() as u32;
        let before = Herds::new(&brisk.fauna, RUNG, Temper::Brisk, Load::default());
        let usual = a_minute_near_hunters(before, hunter);
        let home = ground().map().birthplaces()[0].1;
        let sown = |w: &World| -> Vec<String> {
            let squares = squares_around(home, 600_000).into_iter();
            let groups = squares.map(|(_, square)| w.sowing.sow(ground(), square));
            groups.map(|group| format!("{group:?}")).collect()
        };
        let mut kept = Vec::new();
        for (temper, meal, warning, most) in [
            (Temper::Calm, 12, 2.2, 2),
            (Temper::Brisk, 10, 1.6, 2),
            (Temper::Harsh, 8, 1.6, 5),
        ] {
            let mut world = at(temper);
            assert_eq!(world.herds.temper(), temper);
            let bite = world.herds.mouthful_g(20_000, 10);
            let whole = brisk.herds.mouthful_g(20_000, 10);
            assert_eq!((whole * 10 + bite / 2) / bite, meal, "{temper:?}");
            assert_eq!(sown(&world), sown(&brisk), "{temper:?}");
            assert_eq!(world.fauna, brisk.fauna);
            world.adopt(0);
            kept.push(world.kept());
            let (steps, warned, pressing) = a_minute_near_hunters(world.herds, hunter);
            println!("TEMPER {temper:?}: warned {warned} steps, {pressing} at once");
            assert_eq!(steps == usual.0, temper == Temper::Brisk);
            let who = |s: &[Beast]| -> Vec<_> { s.iter().map(|b| (b.id, b.seed, b.at)).collect() };
            assert_eq!(who(&steps[0]), who(&usual.0[0]));
            assert!(
                (warned as f32 / 30.0 - warning).abs() < 0.1,
                "{temper:?} {warned}"
            );
            assert_eq!(pressing, most, "{temper:?}");
        }
        assert!(kept.iter().all(|bytes| *bytes == kept[0]));
    }
}
