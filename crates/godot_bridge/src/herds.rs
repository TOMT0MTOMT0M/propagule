//! Les troupeaux du monde ouvert (spec 018, `docs/systemes/troupeaux.md`) pour Godot : quelles
//! bêtes vivent autour du joueur, leur corps, et ce que chacune veut faire. La règle
//! (`core_sim::herds`) rend une intention ; Godot mène le corps par son `Walker` et rend sa place
//! réelle (`moved`). Les places passent en millimètres entiers du monde.

use std::collections::BTreeMap;

use core_sim::fauna::{births, gap_at, province_at, provinces, Fauna, Temperament};
use core_sim::herds::{Beast, Build, Group, Herds, Load, Player, Sowing, Terrain, SIDE_MM};
use core_sim::planet::height::Ground;
use core_sim::planet::{WorldMap, WIDTH_MM};
use core_sim::shore::{Gait, Temper};
use core_sim::Vec2;
use creature_core::{decode, Capabilities};
use creature_mesh::fauna::{Silhouette, SpeciesTraits};
use creature_mesh::species::{Climate, Habitat, Reference, Species};
use godot::prelude::*;

use crate::fauna::{species_dictionary, standing_species};
use crate::world_ground::{Seen, WorldGround};

/// Cran du joueur et allure de la partie : le ruban n'en donne pas encore.
const RUNG: u32 = 0;
const TEMPER: Temper = Temper::Brisk;

/// Allures du joueur, en mm/s.
#[derive(Clone, Copy)]
struct Paces {
    walk: i32,
    cruise: i32,
}

impl Paces {
    /// Le bruit de `Shore::noise`, sans ce qui dépend de la rive (jour, creusement).
    fn noise_mm(self, speed: i32, crouching: bool) -> i32 {
        Gait::at(speed, self.walk, self.cruise, false).noise(crouching)
    }
}

/// Pas de l'origine de Godot (mm), et tour du monde.
const STEP_MM: i64 = 1_536_000;
const TURN_MM: i64 = WIDTH_MM as i64;

/// Le sol du ruban, lu dans les morceaux déjà posés autour du joueur : recalculer une hauteur
/// (`Ground::height_mm`) prend 7 µs, et une fuite en lit des milliers. La mer est la seule eau, au
/// niveau 0.
struct Laid<'a> {
    seen: Seen<'a>,
    /// Origine de la lecture : le pas le plus proche du joueur.
    origin: [i64; 2],
}

impl<'a> Laid<'a> {
    fn around(ground: &'a WorldGround, player: Vec2) -> Self {
        let step = [player.x, player.y].map(|v| (i64::from(v) + STEP_MM / 2).div_euclid(STEP_MM));
        Self {
            seen: ground.seen_from(step.map(|v| v as i32)),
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
        -self.height_mm(x, y)
    }
}

/// La faune de la partie, ses corps déjà tirés et ses groupes.
struct World {
    fauna: Fauna,
    player: Reference,
    paces: Paces,
    /// Demi-longueur de son corps, en mm.
    radius_mm: i32,
    bodies: BTreeMap<u32, Option<Species>>,
    sowing: Sowing,
    herds: Herds,
    /// Les espèces qui attaquent sont posées aussi.
    strong: bool,
}

impl World {
    fn new(
        seed: u64,
        ground: &Ground<WorldMap>,
        site: &str,
        player: &[u8],
        strong: bool,
    ) -> Option<Self> {
        let map = ground.map();
        let (_, birth) = births(map).into_iter().find(|(key, _)| *key == site)?;
        let (_, near) = (map.birthplaces().into_iter()).find(|(key, _)| *key == site)?;
        let player = decode(player).ok()?;
        let able = Capabilities::of(&player).ground;
        let fauna = Fauna::draw(seed, &provinces(map), birth)?;
        Some(Self {
            radius_mm: Silhouette::of(&player).length / 2,
            player: Reference::of(&player),
            paces: Paces {
                walk: able.walk_mm_s as i32,
                cruise: able.cruise_mm_s as i32,
            },
            bodies: BTreeMap::new(),
            sowing: Sowing::new(&fauna).around_birth(ground, ground.landing(near)),
            herds: Herds::new(&fauna, RUNG, TEMPER, Load::default()),
            strong,
            fauna,
        })
    }

    /// Une espèce qui fuit ou s'approche en paix. Les autres attendent le lot qui les montre
    /// (`strong`).
    fn is_peaceful(&self, number: u32) -> bool {
        let species = self.fauna.species.get(number as usize);
        species
            .is_some_and(|s| matches!(s.temperament, Temperament::Fearful | Temperament::Sociable))
    }

    /// Ce qu'un carré porte ici : son groupe et ses remplaçants (règle 23), les paisibles seulement
    /// sans `strong`, dans le même ordre.
    fn allowed(&self, mut group: Group) -> Option<Group> {
        if self.strong {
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

    /// Le corps d'une espèce face au joueur de départ ; `None` si aucune graine ne tient.
    fn body(&mut self, number: u32) -> Option<&Species> {
        let (fauna, player) = (&self.fauna, &self.player);
        let made = self.bodies.entry(number).or_insert_with(|| {
            let s = fauna.species.get(number as usize)?;
            let gap = gap_at(fauna.seed, s, RUNG);
            let from = s.traits(gap, player.mass_g);
            // Sans `..` : un trait ajouté aux règles ne passe pas inaperçu.
            let core_sim::fauna::SpeciesTraits {
                size,
                speed,
                defence,
                tempo,
                flesh,
                light,
            } = from;
            let traits = SpeciesTraits {
                size,
                speed,
                defence,
                tempo,
                flesh,
                light,
            };
            let climate = Climate {
                habitat: Habitat::from_code(s.habitat)?,
                fat: s.fat,
                fur: s.fur,
                limbs: s.limbs,
            };
            let mut made = standing_species(s.body_seed, &traits, climate, gap, player)?;
            made.number = number;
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
        })
    }
}

/// La faune qui vit autour du joueur, dans le monde de `ground`.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct HerdSim {
    base: Base<RefCounted>,
    ground: Option<Gd<WorldGround>>,
    world: Option<World>,
}

#[godot_api]
impl HerdSim {
    /// Tire la faune de la partie sur la carte de `ground`, qui doit être prête. `site` : le lieu de
    /// naissance (`low_streets`…). `player` : la recette du joueur au départ, dont dépend la taille
    /// des espèces. `strong` : pose aussi les espèces qui attaquent. Faux si l'un manque ; il n'y a
    /// alors aucune bête. Prend jusqu'à 90 ms : pendant le chargement.
    #[func]
    fn open(
        &mut self,
        ground: Gd<WorldGround>,
        seed: i64,
        site: GString,
        player: PackedByteArray,
        strong: bool,
    ) -> bool {
        self.world = (ground.bind().known()).and_then(|known| {
            World::new(
                seed as u64,
                known,
                &site.to_string(),
                player.as_slice(),
                strong,
            )
        });
        self.ground = Some(ground);
        self.world.is_some()
    }

    /// Jour de partie, à partir de 1 : à l'ouverture, puis à chaque aube. Les espèces fortes
    /// reviennent près de la naissance après le troisième.
    #[func]
    fn set_day(&mut self, day: i64) {
        if let (Some(world), Ok(day)) = (&mut self.world, u32::try_from(day)) {
            world.herds.set_day(day);
        }
    }

    /// Les espèces dont il faut bâtir le corps, la plus proche du joueur d'abord.
    #[func]
    fn wanted(&self, player: Vector2i) -> PackedInt32Array {
        let wanted = self.world.iter().flat_map(|w| w.herds.wanted(&at(player)));
        wanted.map(|number| number as i32).collect()
    }

    /// Les espèces encore à portée : un corps bâti d'une autre peut se rendre par `disembody`.
    #[func]
    fn in_reach(&self, player: Vector2i) -> PackedInt32Array {
        let near = self
            .world
            .iter()
            .flat_map(|w| w.herds.in_reach(&at(player)));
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

    /// Le corps d'une espèce, aux clés de `FaunaSim.species`, et `diet` : 0 broute, 1 petite proie,
    /// 2 chasse, 3 charogne, 4 de tout ; `gap` : son écart, de -2 à 2. Vide si elle n'en a pas.
    #[func]
    fn body(&mut self, species: i64) -> VarDictionary {
        let (Some(world), Ok(number)) = (&mut self.world, u32::try_from(species)) else {
            return VarDictionary::new();
        };
        let (seed, known) = (world.fauna.seed, world.fauna.species.get(number as usize));
        let known = known.map(|s| (s.diet, gap_at(seed, s, RUNG)));
        let (Some((diet, gap)), Some(body)) = (known, world.body(number)) else {
            return VarDictionary::new();
        };
        let mut out = species_dictionary(body);
        out.set("diet", diet as i64);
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

    /// Un pas. `speed` (m/s), `crouching` et `in_water` : ce que le joueur laisse percevoir. Une fiche
    /// par bête éveillée : `id` (stable), `group`, `species`, `seed`, `at` (où poser son corps quand elle
    /// apparaît), `heading` (cap voulu, donné même à l'arrêt), `pace` (allure voulue, de 0 à 1, en
    /// part de sa pointe), `posture` (0 broute, 1 guette, 2 marche, 3 fuit, 4 menace, 5 charge,
    /// 6 chasse), `strikes` (son coup porte, à ce pas seulement) et, si elle regarde quelque chose,
    /// `gaze` (sa place). Une bête absente s'est endormie.
    #[func]
    fn step(
        &mut self,
        delta: f64,
        player: Vector2i,
        speed: f64,
        crouching: bool,
        in_water: bool,
    ) -> Array<VarDictionary> {
        let (Some(ground), Some(world)) = (&self.ground, &mut self.world) else {
            return Array::new();
        };
        let ground = ground.bind();
        let Some(known) = ground.known() else {
            return Array::new();
        };
        let players = [Player {
            at: place(player),
            radius_mm: world.radius_mm,
            noise_mm: world.paces.noise_mm((speed * 1_000.0) as i32, crouching),
            in_water,
            ..Player::default()
        }];
        // Un carré par image : le semis d'un carré prend de 0,3 à 1 ms.
        if let Some(square) = world.herds.lacking(&players).first() {
            let group = world.sowing.sow(known, *square);
            let group = group.and_then(|group| world.allowed(group));
            world.herds.lay(*square, group);
        }
        let mut terrain = Laid::around(&ground, players[0].at);
        let beasts = world.herds.step(delta as f32, &players, &mut terrain);
        beasts.iter().map(told).collect()
    }

    /// Pour les preuves : ne garde que l'espèce paisible de la province de `near`, et rend la place
    /// de son groupe le plus proche. Zéro s'il n'y en a pas à `rings` carrés de 128 m à la ronde.
    /// Les corps sont à redonner par `embody`.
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
        world.herds = Herds::new(&world.fauna, RUNG, TEMPER, load);
        Vector2i::new(group.at.x, group.at.y)
    }
}

/// Le joueur, pour ce qui ne dépend que de sa place.
fn at(player: Vector2i) -> [Player; 1] {
    [Player {
        at: place(player),
        ..Player::default()
    }]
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
    };
    if let Some(gaze) = b.gaze {
        out.set("gaze", Vector2i::new(gaze.x, gaze.y));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_player_is_heard_as_on_the_shore() {
        let paces = Paces {
            walk: 1_500,
            cruise: 4_000,
        };
        let heard = [0, 1_500, 3_000, 6_000].map(|v| paces.noise_mm(v, false));
        assert_eq!(heard, [4_000, 8_000, 14_000, 25_000]);
        assert_eq!(paces.noise_mm(1_500, true), 2_000);
    }
}
