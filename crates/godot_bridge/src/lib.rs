//! godot_bridge — pont gdext. Seule crate qui dépend de Godot.
//! Rôle : héberger la partie locale, lire ce que le client a reçu, envoyer des commandes.
//! Interface : `docs/specs/001-preuve-phase-cellule.md`, « Interface du pont », complétée par
//! `docs/specs/004-recompenses-et-effort.md`. Corps des créatures : `docs/specs/005-corps-et-capacites.md`,
//! « Branchement ».

mod creature;
mod presenter;
mod solo;
mod walker;

use std::collections::BTreeMap;

use core_sim::rules::{self, APPETITE_STREAK};
use core_sim::{TICK_HZ, UNITS_PER_UM};
use creature_core::cell::angle::UNIT;
use creature_core::cell::{self, CellRecipe, CellStats};
use godot::prelude::*;

use presenter::{position, CellPose};
use protocol::{Event, RejectReason, FULL, PREY};
use solo::{Solo, MAX_RIVALS, RIVALS};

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
        vdict! {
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
            out.push(&cell_dictionary(&cell, &me, recipe));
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
fn cell_dictionary(cell: &CellPose, me: &CellPose, recipe: &PackedByteArray) -> VarDictionary {
    let (size, mine) = (sim_radius(cell.radius), sim_radius(me.radius));
    let other = me.id != 0 && cell.id != me.id;
    vdict! {
        "threat" => other && rules::can_eat(size, mine),
        "edible" => other && rules::can_eat(mine, size),
        "id" => i64::from(cell.id),
        "species" => i64::from(cell.species),
        "owner" => i64::from(cell.owner),
        "pos" => vector(cell.pos),
        "heading" => cell.heading,
        "radius" => cell.radius,
        "recipe" => recipe,
    }
}
