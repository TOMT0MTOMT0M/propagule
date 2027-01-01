//! godot_bridge — pont gdext. Seule crate qui dépend de Godot.
//! Rôle : héberger la partie locale, lire ce que le client a reçu, envoyer des commandes.
//! Interface : `docs/specs/001-preuve-phase-cellule.md`, « Interface du pont », complétée par
//! `docs/specs/004-recompenses-et-effort.md`. Corps des créatures : `docs/specs/005-corps-et-capacites.md`,
//! « Branchement ».

mod aloft;
mod banks;
mod body_rig;
mod bone_room;
mod carcass;
mod country;
mod creature;
mod deal;
mod fauna;
mod herds;
mod lakes;
mod one_world;
mod party;
mod planet_map;
mod pond;
mod pools;
mod presenter;
mod save_disk;
mod shore;
mod slope_places;
mod solo;
mod trame;
mod veil_cloth;
mod walker;
mod weather;
mod wild;
mod wing_bones;
mod world_ground;

use std::collections::BTreeMap;

use core_sim::rules::{self, APPETITE_STREAK, PLAYER_START_TIER};
use core_sim::{Complements, SiteModifiers, WorldConfig, TICK_HZ, UNITS_PER_UM};
use creature_core::cell::angle::UNIT;
use creature_core::cell::{self, CellRecipe, CellStats};
use godot::prelude::*;

use presenter::{position, CellPose};
use protocol::{Event, RejectReason, FULL, PREY};
use solo::{Opening, Solo, MAX_RIVALS, RIVALS};

struct PropaguleExtension;

#[gdextension]
unsafe impl ExtensionLibrary for PropaguleExtension {}

/// Point d'entrée du pont, instanciable depuis GDScript. Positions en micromètres, angles en
/// radians de +X vers +Y (le sens des aiguilles d'une montre à l'écran de Godot).
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct PropaguleBridge {
    base: Base<RefCounted>,
    solo: Option<Solo>,
    /// Recettes déjà converties ; Godot partage ensuite le même tampon.
    recipes: BTreeMap<u8, PackedByteArray>,
    /// Fenêtre des bouches allumée (spec 009).
    window: bool,
}

#[godot_api]
impl PropaguleBridge {
    /// Valeurs de `type` dans `events()`.
    #[constant]
    const EVENT_BORN: i64 = 0;
    #[constant]
    const EVENT_ATE: i64 = 1;
    #[constant]
    const EVENT_TIER_UP: i64 = 2;
    #[constant]
    const EVENT_TOUCHED: i64 = 3;
    #[constant]
    const EVENT_DIED: i64 = 4;
    #[constant]
    const EVENT_GRAZED: i64 = 5;
    #[constant]
    const EVENT_DIVIDED: i64 = 6;
    #[constant]
    const EVENT_DRAFTS: i64 = 7;
    #[constant]
    const EVENT_DRAFTED: i64 = 8;
    #[constant]
    const EVENT_REFUSED: i64 = 9;
    /// `kind` d'une proie dans `EVENT_ATE` ; 0 à 3 pour la nourriture.
    #[constant]
    const KIND_PREY: i64 = 4;

    /// Version du pont, pour la scène de fumée.
    #[func]
    fn bridge_version(&self) -> GString {
        GString::from(env!("CARGO_PKG_VERSION"))
    }

    /// Lance une partie locale avec trois lignées rivales tenues par des bots. Au retour, `player()` décrit déjà une cellule vivante.
    #[func]
    fn start_solo(&mut self, seed: i64) {
        self.start(seed, RIVALS);
    }

    /// Comme `start_solo`, avec une seule lignée rivale.
    #[func]
    fn start_solo_with_bot(&mut self, seed: i64) {
        self.start(seed, 1);
    }

    /// Comme `start_solo`, avec 0 à 11 lignées rivales.
    #[func]
    fn start_solo_with_rivals(&mut self, seed: i64, rivals: i64) {
        self.start(seed, rivals.clamp(0, MAX_RIVALS.into()) as u8);
    }

    /// La partie du jeu : règles de la spec 009 allumées. `options`, toutes facultatives :
    /// `seed`, `rivals`, `site` (1 à 9, 0 neutre), puis, pour reprendre une lignée, `recipe` et
    /// `tier`. La mare est tirée de la graine, du lieu et du corps du joueur (spec 021), voir
    /// `pond()`. `born` : le corps de naissance de la lignée reprise, à donner avec `recipe` pour
    /// retrouver la même mare ; vide, le corps commun. `pond: "fixed"` rend la mare fixe, pour
    /// les preuves.
    #[func]
    fn start_game(&mut self, options: VarDictionary) {
        let number = |key: &str, default: i64| {
            let value = options.get(key).unwrap_or_default();
            value.try_to::<i64>().unwrap_or(default)
        };
        let recipe = options.get("recipe").unwrap_or_default();
        let recipe = recipe.try_to::<PackedByteArray>().ok();
        let recipe = recipe.and_then(|r| decode(&r));
        let tier = number("tier", 0).clamp(0, 5) as u8;
        // Une clé absente (nil) se convertirait en tableau vide, donc en corps commun.
        let born = options.get("born").filter(|b| !b.is_nil());
        let born = born.and_then(|b| b.try_to::<PackedByteArray>().ok());
        let born = born.map(|b| decode(&b).unwrap_or_else(|| WorldConfig::default().player_recipe));
        let pond = options.get("pond").unwrap_or_default();
        let fixed_pond = pond.to_string() == "fixed";
        self.recipes.clear();
        self.window = true;
        self.solo = Some(Solo::open(
            number("seed", 1) as u64,
            Opening {
                rivals: number("rivals", RIVALS.into()).clamp(0, MAX_RIVALS.into()) as u8,
                complements: Complements::ALL,
                site: SiteModifiers::for_site(number("site", 0).clamp(0, 255) as u8),
                lineage: recipe
                    .filter(|_| tier >= PLAYER_START_TIER)
                    .map(|r| (r, tier)),
                born,
                fixed_pond,
            },
        ));
    }

    /// La mare de la partie (spec 021) : `version` (0 pour la mare fixe) ; `species`, une entrée
    /// par espèce sauvage : `species` (comme dans `cells`), `matter` (1 à 5), `shade` (0 à 1000
    /// dans les bornes de la matière), `tier` (palier de naissance) ; `rivals`, une par rivale :
    /// `owner` (comme dans `cells`), `name`, `hue` (degrés), `depth` (0 à 1000), vide pour la
    /// mare fixe. Ne change pas pendant la partie. Vide sans partie.
    #[func]
    fn pond(&self) -> VarDictionary {
        let Some(pond) = self.solo.as_ref().map(Solo::pond) else {
            return VarDictionary::new();
        };
        let mut species: Array<VarDictionary> = Array::new();
        let mut rivals: Array<VarDictionary> = Array::new();
        for s in &pond.species {
            species.push(&vdict! {
                "species" => i64::from(s.species),
                "matter" => i64::from(s.matter),
                "shade" => i64::from(s.shade),
                "tier" => i64::from(s.tier),
            });
        }
        for r in &pond.rivals {
            rivals.push(&vdict! {
                "owner" => i64::from(r.owner),
                "name" => r.name.as_str(),
                "hue" => i64::from(r.hue),
                "depth" => i64::from(r.depth),
            });
        }
        vdict! {
            "version" => i64::from(pond.version),
            "species" => &species,
            "rivals" => &rivals,
        }
    }

    /// Le palier voulu est transmis à la lignée : la phase est finie.
    #[func]
    fn phase_complete(&self) -> bool {
        let known = self.solo.as_ref().and_then(Solo::insight);
        known.is_some_and(|(world, me)| world.phase_complete(me))
    }

    /// Bilan de la partie : `seconds`, `food` (grains par sorte), `prey`, `divisions`,
    /// `organelles` (sortes gardées, dans l'ordre), `deaths`, `lost` (paliers), `touched`,
    /// `grazed`. Vide sans partie.
    #[func]
    fn report(&self) -> VarDictionary {
        let known = self.solo.as_ref().and_then(Solo::insight);
        let Some(report) = known.and_then(|(world, me)| world.report(me)) else {
            return VarDictionary::new();
        };
        let food: PackedInt32Array = report.eaten_food.iter().map(|n| *n as i32).collect();
        let organelles: PackedInt32Array = report.organelles.iter().map(|k| *k as i32).collect();
        let lost: i64 = report.deaths.iter().map(|d| i64::from(d.lost)).sum();
        vdict! {
            "seconds" => report.ticks as f32 / TICK_HZ as f32,
            "food" => &food,
            "prey" => i64::from(report.eaten_prey),
            "divisions" => i64::from(report.divisions),
            "organelles" => &organelles,
            "deaths" => report.deaths.len() as i64,
            "lost" => lost,
            "touched" => i64::from(report.touched),
            "grazed" => i64::from(report.grazed),
        }
    }

    /// Classement des lignées : `owner` (comme dans `cells`) et `points` sur 100.
    #[func]
    fn ranking(&self) -> Array<VarDictionary> {
        let mut out = Array::new();
        if let Some((world, _)) = self.solo.as_ref().and_then(Solo::insight) {
            for (id, points) in world.ranking() {
                out.push(&vdict! { "owner" => i64::from(id), "points" => i64::from(points) });
            }
        }
        out
    }

    /// Ce que la cellule a vécu, tel que la Trame le lit : à demander avant de fermer la partie,
    /// puis à passer à `TrameSim.budget` et `TrameSim.leanings`. Entiers et booléens : `tier`,
    /// `surplus`, `reserves` (% du plein), `grain_matter`, `prey_matter`, `retort`, `ember`,
    /// `fled`, `sought`, `charged`. Vide sans partie.
    #[func]
    fn cell_life(&self) -> VarDictionary {
        let known = self.solo.as_ref().and_then(Solo::insight);
        let life = known.and_then(|(world, me)| world.cell_life(me));
        life.map_or_else(VarDictionary::new, |l| trame::life_dictionary(&l))
    }

    /// Ce que la lignée garde d'une partie à l'autre : `recipe` et `tier`. Vide sans partie.
    #[func]
    fn lineage(&self) -> VarDictionary {
        let known = self.solo.as_ref().and_then(Solo::insight);
        let Some((world, player)) = known.and_then(|(w, me)| Some((w, w.player(me)?))) else {
            return VarDictionary::new();
        };
        let recipe = &world.species()[usize::from(player.species)].recipe;
        vdict! {
            "recipe" => &PackedByteArray::from(cell::encode(recipe).as_slice()),
            "tier" => i64::from(player.lineage_tier),
        }
    }

    /// Le joueur porte un surcroît : il luit, traîne et attire.
    #[func]
    fn surplus(&self) -> bool {
        let known = self.solo.as_ref().and_then(Solo::insight);
        known.is_some_and(|(world, me)| world.surplus(me))
    }

    /// Caractère d'une espèce : 0 ordinaire, 1 craintive, 2 opportuniste, 3 embusquée, 4 grégaire.
    #[func]
    fn temperament(&self, species: i64) -> i64 {
        let known = self.solo.as_ref().and_then(Solo::insight);
        known.map_or(0, |(world, _)| {
            world.temperament(species.clamp(0, 255) as u8) as i64
        })
    }

    /// Vécu depuis la dernière division, à lire avant `send_divide` : `meals`, `prey`, `grazed`,
    /// `touched`, `famine` (secondes).
    #[func]
    fn experience(&self) -> VarDictionary {
        let known = self.solo.as_ref().and_then(Solo::insight);
        let Some(e) = known.and_then(|(world, me)| world.experience(me)) else {
            return VarDictionary::new();
        };
        vdict! {
            "meals" => i64::from(e.meals),
            "prey" => i64::from(e.prey),
            "grazed" => i64::from(e.grazed),
            "touched" => i64::from(e.touched),
            "famine" => e.famine as f32 / TICK_HZ as f32,
        }
    }

    /// Part de la réserve perdue au contact d'une chasseuse, de 0 à 1.
    #[func]
    fn touch_loss(&self) -> f64 {
        if self.window {
            f64::from(rules::touch_cost(1_000)) / 1_000.0
        } else {
            0.0
        }
    }

    /// Direction voulue, longueur de 0 à 1. Elle reste valable jusqu'à la suivante.
    #[func]
    fn send_move(&mut self, direction: Vector2) {
        if let Some(solo) = &mut self.solo {
            solo.set_wish(direction.x, direction.y);
        }
    }

    /// Effort : `true` à l'appui, `false` au relâchement. Peut être appelé à chaque image.
    #[func]
    fn send_burst(&mut self, active: bool) {
        if let Some(solo) = &mut self.solo {
            solo.set_burst(active);
        }
    }

    /// Demande la division. Refusée (`EVENT_REFUSED`) si `player().drafts_ready` vaut 0.
    #[func]
    fn send_divide(&mut self) {
        if let Some(solo) = &mut self.solo {
            solo.divide();
        }
    }

    /// Garde l'ébauche de ce rang dans `drafts()`.
    #[func]
    fn send_choose(&mut self, index: i64) {
        if let (Some(solo), Ok(index)) = (&mut self.solo, u8::try_from(index)) {
            solo.choose(index);
        }
    }

    /// Change le palier du joueur, pour les captures. Partie locale seulement.
    #[func]
    fn force_tier(&mut self, tier: i64) {
        if let Some(solo) = &mut self.solo {
            solo.force_tier(tier.clamp(0, 255) as u8);
        }
    }

    /// Avance de `delta` secondes, un tiers de seconde au plus par appel.
    #[func]
    fn tick(&mut self, delta: f64) {
        if let Some(solo) = &mut self.solo {
            solo.advance(delta);
        }
    }

    /// Vide tant qu'aucune partie n'est lancée. `id` vaut 0 entre la mort et la renaissance.
    #[func]
    fn player(&self) -> VarDictionary {
        let Some(solo) = &self.solo else {
            return VarDictionary::new();
        };
        let player = solo.presenter.player();
        let me = solo.presenter.me();
        let gauge = |v: u16| f32::from(v) / f32::from(FULL);
        let seconds = |ticks: u32| ticks as f32 / TICK_HZ as f32;
        // Essoufflement de poursuite, lu dans le monde local : 0 à 1.
        let (winded, chase) = solo
            .insight()
            .and_then(|(world, _)| world.cell(player.cell.id))
            .map_or((0.0, 0.0), |c| {
                (
                    c.winded as f32 / rules::WINDED as f32,
                    c.chase as f32 / rules::CHASE_LIMIT as f32,
                )
            });
        vdict! {
            "winded" => winded.clamp(0.0, 1.0),
            "chase" => chase.clamp(0.0, 1.0),
            "id" => i64::from(player.cell.id),
            "pos" => vector(player.cell.pos),
            "heading" => player.cell.heading,
            "radius" => player.cell.radius,
            "tier" => i64::from(player.cell.tier),
            "energy" => player.energy,
            "progress" => gauge(me.progress),
            "gut" => gauge(me.gut),
            "protected" => me.shield > 0,
            "protected_left" => seconds(me.shield),
            "streak" => i64::from(me.streak),
            "appetite" => me.streak >= APPETITE_STREAK,
            "bursting" => me.burst > 0,
            "burst_left" => seconds(me.burst),
            "burst_wait" => seconds(me.recharge),
            "lineage_tier" => i64::from(me.lineage_tier),
            "drafts_ready" => i64::from(me.drafts_ready),
            "drafts_open" => i64::from(me.drafts_open),
        }
    }

    /// Ce qui est arrivé au joueur depuis le dernier appel, dans l'ordre. Chaque dictionnaire
    /// a un `type` (constantes `EVENT_*`) ; les autres champs en dépendent.
    #[func]
    fn events(&mut self) -> Array<VarDictionary> {
        let mut out = Array::new();
        if let Some(solo) = &mut self.solo {
            for event in solo.take_events() {
                if let Some(event) = event_dictionary(&event) {
                    out.push(&event);
                }
            }
        }
        out
    }

    /// Ébauches à départager : `kind` comme dans `cell_organelles`, et `recipe`.
    #[func]
    fn drafts(&self) -> Array<VarDictionary> {
        let mut out = Array::new();
        for draft in self.solo.iter().flat_map(|s| s.drafts()) {
            out.push(&vdict! {
                "kind" => i64::from(draft.kind),
                "recipe" => &PackedByteArray::from(draft.recipe.as_slice()),
            });
        }
        out
    }

    /// Toutes les cellules visibles, celle du joueur comprise.
    #[func]
    fn cells(&mut self) -> Array<VarDictionary> {
        let Some(solo) = &self.solo else {
            return Array::new();
        };
        let mut out = Array::new();
        let me = solo.presenter.player().cell;
        for cell in solo.presenter.cells() {
            // La recette arrive avant toute vue ; si elle manque, il n'y a rien à dessiner.
            let Some(bytes) = solo.recipe(cell.species) else {
                continue;
            };
            let recipe = self
                .recipes
                .entry(cell.species)
                .or_insert_with(|| PackedByteArray::from(bytes));
            let mut entry = cell_dictionary(&cell, &me, recipe, self.window);
            // Pourquoi le joueur ne peut pas avaler cette cellule (`rules::MealRefusal`) :
            // 0 mangeable ou disparue, 1 trop grosse, 2 trop petite, 3 même lignée, 4 protégée.
            let refusal = solo
                .insight()
                .and_then(|(world, _)| world.meal_refusal(me.id, cell.id))
                .map_or(0, |r| r as i64);
            entry.set("refusal", refusal);
            // Sœur d'une lignée : le joueur qui l'a laissée en se divisant, 0 pour les autres.
            let kin = solo
                .insight()
                .and_then(|(world, _)| world.cell(cell.id)?.sister_of)
                .unwrap_or(0);
            entry.set("kin", i64::from(kin));
            out.push(&entry);
        }
        out
    }

    #[func]
    fn food(&self) -> PackedVector2Array {
        let solo = self.solo.iter();
        solo.flat_map(|s| s.presenter.food())
            .map(|(pos, _)| vector(pos))
            .collect()
    }

    /// Sorte de chaque nourriture, 0 à 3, dans l'ordre de `food()`.
    #[func]
    fn food_kinds(&self) -> PackedByteArray {
        let solo = self.solo.iter();
        solo.flat_map(|s| s.presenter.food())
            .map(|(_, kind)| kind)
            .collect()
    }

    /// Contour de la membrane, dans le cercle de rayon 1, à partir de l'avant. Vide si la
    /// recette est invalide.
    #[func]
    fn cell_outline(&self, recipe: PackedByteArray, points: i64) -> PackedVector2Array {
        let Some(recipe) = decode(&recipe) else {
            return PackedVector2Array::new();
        };
        let points = points.clamp(3, 4_096);
        (0..points)
            .map(|i| unit_vector(recipe.rim_point((i * 65_536 / points) as u16)))
            .collect()
    }

    /// Organites : `kind` 0 battant, 1 cornue, 2 grenier, 3 braise. Vide si la recette est
    /// invalide.
    #[func]
    fn cell_organelles(&self, recipe: PackedByteArray) -> Array<VarDictionary> {
        let mut out = Array::new();
        let Some(recipe) = decode(&recipe) else {
            return out;
        };
        for o in recipe.organelles() {
            out.push(&vdict! {
                "kind" => o.kind as i64,
                "pos" => unit_vector(recipe.position(o)),
                "size" => cell::size_units(o) as f32 / UNIT as f32,
                "angle" => f32::from(o.angle) / 256.0 * std::f32::consts::TAU,
            });
        }
        out
    }

    /// Ce que la forme donne à un corps de ce rayon (en µm), avec les formules des règles :
    /// `thrust`, `digestion`, `reserve` (énergie maximale), `burst` (secondes d'effort),
    /// `mass`, `upkeep` (entretien). Sert à comparer deux ébauches. Vide si invalide.
    #[func]
    fn cell_traits(&self, recipe: PackedByteArray, radius: f64) -> VarDictionary {
        let Some(recipe) = decode(&recipe) else {
            return VarDictionary::new();
        };
        let stats = CellStats::of(&recipe);
        let radius = sim_radius(radius.clamp(1.0, 1_000.0) as f32);
        let thrust: i32 = stats.beaters.iter().map(|b| b.strength).sum();
        vdict! {
            "thrust" => i64::from(thrust),
            "digestion" => i64::from(rules::digestion_rate(&stats, radius)),
            "reserve" => i64::from(rules::energy_capacity(&stats, radius)),
            "burst" => rules::burst_ticks(&stats) as f32 / TICK_HZ as f32,
            "mass" => i64::from(stats.mass),
            "upkeep" => i64::from(rules::upkeep(&stats, radius)),
        }
    }

    /// Empreinte de l'état du serveur local, pour les tests. 0 sans partie.
    #[func]
    fn debug_state_hash(&self) -> i64 {
        self.solo.as_ref().map_or(0, |s| s.state_hash() as i64)
    }

    fn start(&mut self, seed: i64, rivals: u8) {
        self.recipes.clear();
        self.window = false;
        self.solo = Some(Solo::start(seed as u64, rivals));
    }
}

fn decode(recipe: &PackedByteArray) -> Option<CellRecipe> {
    cell::decode(recipe.as_slice()).ok()
}

fn vector([x, y]: [f32; 2]) -> Vector2 {
    Vector2::new(x, y)
}

fn unit_vector((x, y): (i32, i32)) -> Vector2 {
    Vector2::new(x as f32, y as f32) / UNIT as f32
}

/// `None` pour ce qui ne concerne pas l'affichage du joueur.
fn event_dictionary(event: &Event) -> Option<VarDictionary> {
    type Bridge = PropaguleBridge;
    let at = |pos: &(i32, i32)| vector(position(*pos));
    Some(match event {
        Event::Spawned { cell, sister, pos } => vdict! {
            "type" => Bridge::EVENT_BORN,
            "id" => i64::from(*cell),
            "sister" => *sister,
            "pos" => at(pos),
        },
        Event::Ate {
            target,
            kind,
            value,
            gained,
            streak,
            pos,
        } => vdict! {
            "type" => Bridge::EVENT_ATE,
            "id" => i64::from(*target),
            "kind" => if *kind == PREY { Bridge::KIND_PREY } else { i64::from(*kind) },
            "value" => i64::from(*value),
            "gained" => i64::from(*gained),
            "streak" => i64::from(*streak),
            "pos" => at(pos),
        },
        Event::TierUp { tier, pos } => vdict! {
            "type" => Bridge::EVENT_TIER_UP,
            "tier" => i64::from(*tier),
            "pos" => at(pos),
        },
        Event::Touched { hunter, by, pos } => vdict! {
            "type" => Bridge::EVENT_TOUCHED,
            "id" => i64::from(*hunter),
            "species" => i64::from(*by),
            "pos" => at(pos),
        },
        Event::Died {
            hunter,
            by,
            lost,
            pos,
        } => vdict! {
            "type" => Bridge::EVENT_DIED,
            "id" => i64::from(*hunter),
            "species" => i64::from(*by),
            "lost" => i64::from(*lost),
            "pos" => at(pos),
        },
        Event::Grazed {
            hunter,
            gained,
            pos,
        } => vdict! {
            "type" => Bridge::EVENT_GRAZED,
            "id" => i64::from(*hunter),
            "gained" => i64::from(*gained),
            "pos" => at(pos),
        },
        Event::Divided { sister, tier, pos } => vdict! {
            "type" => Bridge::EVENT_DIVIDED,
            "id" => i64::from(*sister),
            "tier" => i64::from(*tier),
            "pos" => at(pos),
        },
        Event::Offered { drafts } => vdict! {
            "type" => Bridge::EVENT_DRAFTS,
            "count" => drafts.len() as i64,
        },
        Event::Drafted { kind } => vdict! {
            "type" => Bridge::EVENT_DRAFTED,
            "kind" => i64::from(*kind),
        },
        Event::CommandRejected { reason, .. } => vdict! {
            "type" => Bridge::EVENT_REFUSED,
            "reason" => match reason {
                RejectReason::UnknownPlayer => 0i64,
                RejectReason::OutOfBounds => 1,
                RejectReason::TooFast => 2,
                RejectReason::NotReady => 3,
            },
        },
        Event::Species { .. } | Event::PlayerJoined { .. } | Event::PlayerLeft { .. } => {
            return None;
        }
    })
}

fn sim_radius(micrometers: f32) -> i32 {
    (micrometers * UNITS_PER_UM as f32) as i32
}

/// `threat` : assez grande pour manger le joueur ; `edible` : assez petite pour être mangée.
/// Une sœur (même lignée, voir `EVENT_DIVIDED`) n'est ni l'un ni l'autre : à l'appelant de
/// l'écarter, le protocole ne le dit pas.
fn cell_dictionary(
    cell: &CellPose,
    me: &CellPose,
    recipe: &PackedByteArray,
    window: bool,
) -> VarDictionary {
    let (size, mine) = (sim_radius(cell.radius), sim_radius(me.radius));
    let other = me.id != 0 && cell.id != me.id;
    let takes = |a: i32, b: i32| rules::can_eat(a, b) && !(window && rules::too_small(a, b));
    vdict! {
        "threat" => other && takes(size, mine),
        "edible" => other && takes(mine, size),
        "id" => i64::from(cell.id),
        "species" => i64::from(cell.species),
        "owner" => i64::from(cell.owner),
        "pos" => vector(cell.pos),
        "heading" => cell.heading,
        "radius" => cell.radius,
        "recipe" => recipe,
    }
}
