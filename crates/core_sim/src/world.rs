use creature_core::cell::angle::UNIT;
use creature_core::cell::{encode, presets, random_cell, CellRecipe, CellStats, OrganelleKind};

use crate::behavior::{give_up, pursued, think, Manner, Mind, Temperament, THINK_PERIOD};
use crate::complements::{Complements, Death, Experience, Report, SiteModifiers};
use crate::forage::{grain_kind, scatter, Forage};
use crate::grid::Grid;
use crate::motion::Body;
use crate::rules::{
    appetite, breath, burst_cost, burst_floor, burst_ticks, can_eat, digestion_rate,
    energy_capacity, energy_from, food_matter, growth_needed, gut_capacity, matter_of, percent,
    swim_cost, tier_radius, too_small, touch_cost, upkeep, BURST_RECHARGE, BURST_VIGOR,
    CHASE_LIMIT, FOOD_RADIUS, MAX_TIER, PLAYER_START_TIER, STREAK_WINDOW, WINDED,
};
use crate::{Rng, Vec2, BIRTH_SHIELD, RESPAWN_DELAY, RNG_VERSION, RULES_VERSION, UNITS_PER_UM};

mod chronicle;
mod lineage;

use crate::draft::Draft;
pub(crate) use lineage::hunts;
use lineage::{is_surplus, Brush};

/// Tirages au plus pour trouver une place qui convient.
const PLACE_TRIES: u32 = 16;
/// Distance à tout prédateur, membrane à membrane, pour (re)naître.
const SAFE_GAP: i32 = 260 * UNITS_PER_UM;
/// Rien n'apparaît à moins de ce nombre de rayons d'un joueur, quand c'est possible.
const SIGHT_RADII: i32 = 12;
/// Un joueur ne naît pas à moins de ce nombre de rayons d'un bord, si le monde est assez grand.
const EDGE_RADII: i32 = 8;
/// Ce qui attend un joueur à sa naissance, dans sa vue (3,7 rayons de part et d'autre) : des
/// amas de nourriture et des proies, en alternance autour de lui.
const STARTER_CLUMPS: i32 = 4;
const STARTER_GRAINS: u32 = 7;
/// Une cellule atteint sa nouvelle taille progressivement, en une seconde environ.
const SWELL_DIVISOR: i32 = 10;

pub type PlayerId = u8;

/// Espèce : une recette et ce qu'elle implique. Son numéro est son rang dans la liste : 0 pour
/// la forme de départ des joueurs, puis les espèces sauvages, puis les formes nées des ébauches.
/// Une espèce ne change ni ne disparaît jamais.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Species {
    pub recipe: CellRecipe,
    pub stats: CellStats,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Cell {
    pub id: u32,
    /// Joueur propriétaire, `None` pour une cellule sauvage.
    pub owner: Option<PlayerId>,
    pub species: u8,
    pub tier: u8,
    pub body: Body,
    pub energy: i32,
    /// Matière avalée, pas encore digérée.
    pub gut: i32,
    /// Matière digérée depuis le dernier palier.
    pub growth: i32,
    /// Direction voulue, longueur 0 à 127.
    pub wish: Vec2,
    /// Pas de répit restants après une naissance de joueur.
    pub shield: u32,
    /// Joueur dont cette cellule libre est une sœur. Elle vit sa vie mais ne grandit pas.
    pub sister_of: Option<PlayerId>,
    /// Pas d'effort restants, 0 hors effort.
    pub burst: u32,
    /// Pas à attendre avant le prochain effort.
    pub recharge: u32,
    /// Proie poursuivie, 0 sans poursuite, et souffle déjà dépensé, en pas.
    pub quarry: u32,
    pub chase: u32,
    /// Pas d'essoufflement restants, après une poursuite trop longue.
    pub winded: u32,
    /// Place dans les groupes de son espèce, si elle en forme (`Grouping`).
    pub place: Option<u32>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Food {
    pub id: u32,
    /// Sorte, de 0 à `rules::FOOD_KINDS - 1`.
    pub kind: u8,
    pub pos: Vec2,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Player {
    pub id: PlayerId,
    /// Cellule vivante du joueur, 0 s'il attend sa réapparition.
    pub cell: u32,
    /// Dernier palier connu : taille de la zone de vue, y compris pendant l'attente.
    pub tier: u8,
    /// Dernière position connue : centre de vue pendant l'attente.
    pub last_pos: Vec2,
    /// Forme actuelle de la lignée, gardée après la mort.
    pub species: u8,
    /// Rang dans `WorldConfig::rivals` du corps avec lequel il est entré ; `None` : le corps
    /// commun. Ne change plus, même quand la forme change.
    pub rival: Option<u8>,
    /// Palier transmis par la dernière division : on y renaît.
    pub lineage_tier: u8,
    /// Bouchées enchaînées ; retombe à 0 après `STREAK_WINDOW` pas sans manger.
    pub streak: u32,
    /// Ébauches en attente d'un choix.
    pub drafts: Vec<Draft>,
    last_meal: u32,
    /// L'effort est demandé.
    pressing: bool,
    brush: Option<Brush>,
    /// Prédateurs déjà frôlés, et le pas où ils comptent de nouveau.
    grazed: Vec<(u32, u32)>,
    wish: Vec2,
    respawn_tick: u32,
    experience: Experience,
    report: Report,
    joined: u32,
    completed: Option<u32>,
}

/// Intention d'un joueur. Manger se fait au contact, sans commande.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Action {
    /// Direction voulue, chaque axe dans -127..=127 ; longueur 127 = pleine poussée.
    Move { dx: i8, dy: i8 },
    /// Effort tenu ou relâché. Demandé trop tôt, il part dès que possible s'il est encore tenu.
    Burst { active: bool },
    /// Se diviser, si `World::drafts_ready` n'est pas nul.
    Divide,
    /// Garder l'ébauche de ce rang.
    Choose { index: u8 },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RejectReason {
    UnknownPlayer,
    OutOfBounds,
    /// Pas de division possible, ou pas d'ébauche à choisir.
    NotReady,
}

/// Fait marquant pour un joueur. `pos` : où cela se passe.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SimEvent {
    /// `sister` : le joueur reprend une sœur vivante au lieu de naître ailleurs.
    Spawned {
        player: PlayerId,
        cell: u32,
        sister: bool,
        pos: Vec2,
    },
    Ate {
        player: PlayerId,
        /// Nourriture ou cellule avalée.
        target: u32,
        /// Sorte de nourriture, `None` pour une proie.
        food: Option<u8>,
        /// Matière de la bouchée, et ce que la panse a pu en garder.
        value: i32,
        gained: i32,
        /// Rang dans la série, à partir de 1.
        streak: u32,
        pos: Vec2,
    },
    TierUp {
        player: PlayerId,
        tier: u8,
        pos: Vec2,
    },
    /// La membrane d'un prédateur touche celle du joueur.
    Touched {
        player: PlayerId,
        hunter: u32,
        by: u8,
        pos: Vec2,
    },
    /// Le joueur s'est éloigné d'un prédateur frôlé. `gained` : énergie rendue.
    Grazed {
        player: PlayerId,
        hunter: u32,
        gained: i32,
        pos: Vec2,
    },
    /// Mangé par la cellule `hunter`, de l'espèce `by`.
    Died {
        player: PlayerId,
        hunter: u32,
        by: u8,
        /// Paliers perdus, faute de division.
        lost: u8,
        pos: Vec2,
    },
    Divided {
        player: PlayerId,
        sister: u32,
        tier: u8,
        pos: Vec2,
    },
    /// Ébauches à départager par `Action::Choose`.
    Offered {
        player: PlayerId,
        drafts: Vec<Draft>,
    },
    /// Ébauche gardée.
    Drafted {
        player: PlayerId,
        kind: OrganelleKind,
    },
}

/// Population sauvage d'une espèce.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SpeciesConfig {
    pub recipe: CellRecipe,
    /// Palier à la naissance ; une cellule sauvage peut en gagner un.
    pub tier: u8,
    pub count: u32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WorldConfig {
    /// Côté du monde carré, en micromètres (64 à 100 000).
    pub size_um: i32,
    pub food: u32,
    /// Nourritures ajoutées par pas, au plus, tant que `food` n'est pas atteint.
    pub food_per_tick: u32,
    pub player_recipe: CellRecipe,
    pub player_tier: u8,
    /// Les autres espèces, numérotées à partir de 1.
    pub wild: Vec<SpeciesConfig>,
    /// Conduite de chaque espèce de `wild`, dans l'ordre, si `complements.temperaments` est
    /// allumé. Vide : les caractères sont tirés de la graine, à l'allure ordinaire.
    pub manners: Vec<Manner>,
    /// Corps des lignées rivales : le premier joueur entré garde `player_recipe`, les suivants
    /// les prennent dans l'ordre. Au-delà, ou si la liste est vide, `player_recipe`.
    pub rivals: Vec<CellRecipe>,
    /// Aînées de chaque espèce de `wild`, dans l'ordre : combien de ses cellules portent le
    /// palier gagné, dès le départ et au plus. Une place libre va à la première qui a assez
    /// grandi. `None`, ou liste vide : toutes naissent jeunes et grandissent librement.
    pub elders: Vec<Option<u32>>,
    /// Règles ajoutées par la spec 009, éteintes par défaut.
    pub complements: Complements,
    /// Le lieu de naissance, neutre par défaut.
    pub site: SiteModifiers,
}

impl Default for WorldConfig {
    fn default() -> Self {
        let species = |recipe, tier, count| SpeciesConfig {
            recipe,
            tier,
            count,
        };
        Self {
            size_um: 2_048,
            food: 3_900,
            food_per_tick: 8,
            player_recipe: presets::player(),
            player_tier: PLAYER_START_TIER,
            wild: vec![
                species(presets::small(), 1, 360),
                species(presets::large(), 5, 28),
                // Deux espèces tirées d'une graine : une rivale et une géante.
                species(random_cell(11), 3, 40),
                species(random_cell(23), 7, 4),
            ],
            manners: Vec::new(),
            rivals: Vec::new(),
            elders: Vec::new(),
            complements: Complements::default(),
            site: SiteModifiers::default(),
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct World {
    config: WorldConfig,
    species: Vec<Species>,
    size: i32,
    tick: u32,
    rng: Rng,
    next_id: u32,
    // Les trois listes restent triées par identifiant croissant.
    cells: Vec<Cell>,
    food: Vec<Food>,
    forage: Forage,
    players: Vec<Player>,
    events: Vec<SimEvent>,
    /// Par numéro d'espèce, 0 compris ; vide sans la règle.
    manners: Vec<Manner>,
    /// Joueurs entrés depuis le début, partis compris.
    arrivals: usize,
}

impl World {
    pub fn new(seed: u64, config: WorldConfig) -> Self {
        assert!((64..=100_000).contains(&config.size_um), "world size");
        let shapes = config.wild.len() + config.rivals.len();
        assert!(shapes < usize::from(u8::MAX), "species count");
        let mut config = config;
        config.site = config.site.clamped();
        let manners = if !config.complements.temperaments {
            Vec::new()
        } else if config.manners.is_empty() {
            chronicle::draw_temperaments(seed, config.wild.len())
        } else {
            let own = config.manners.iter().copied();
            std::iter::once(Manner::default()).chain(own).collect()
        };
        let recipes = config.wild.iter().map(|s| &s.recipe);
        let species = std::iter::once(&config.player_recipe)
            .chain(recipes)
            .chain(&config.rivals)
            .map(|recipe| Species {
                recipe: recipe.clone(),
                stats: CellStats::of(recipe),
            })
            .collect();
        let size = config.size_um * UNITS_PER_UM;
        let mut rng = Rng::new(seed);
        let mut world = Self {
            size,
            forage: Forage::new(size, &mut rng),
            species,
            tick: 0,
            rng,
            next_id: 1,
            cells: Vec::new(),
            food: Vec::new(),
            players: Vec::new(),
            events: Vec::new(),
            manners,
            arrivals: 0,
            config,
        };
        for index in 0..world.config.wild.len() {
            for _ in 0..world.config.wild[index].count {
                world.spawn_wild(index);
            }
        }
        world.raise_elders();
        for _ in 0..world.food_target() {
            world.spawn_food();
        }
        world
    }

    pub fn tick(&self) -> u32 {
        self.tick
    }

    /// Côté du monde, en unités.
    pub fn size(&self) -> i32 {
        self.size
    }

    pub fn species(&self) -> &[Species] {
        &self.species
    }

    pub fn cells(&self) -> &[Cell] {
        &self.cells
    }

    pub fn food(&self) -> &[Food] {
        &self.food
    }

    pub fn player(&self, id: PlayerId) -> Option<&Player> {
        find(&self.players, id, |p| p.id).map(|i| &self.players[i])
    }

    pub fn cell(&self, id: u32) -> Option<&Cell> {
        find(&self.cells, id, |c| c.id).map(|i| &self.cells[i])
    }

    /// Énergie maximale d'une cellule à sa taille actuelle.
    pub fn energy_capacity(&self, cell: &Cell) -> i32 {
        energy_capacity(self.stats(cell), cell.body.radius)
    }

    /// Matière que la panse peut garder à la taille actuelle.
    pub fn gut_capacity(&self, cell: &Cell) -> i32 {
        gut_capacity(self.stats(cell), cell.body.radius)
    }

    /// Événements produits depuis le dernier appel.
    pub fn drain_events(&mut self) -> Vec<SimEvent> {
        std::mem::take(&mut self.events)
    }

    /// Ajoute un joueur et sa cellule. Sans effet s'il est déjà présent.
    pub fn join(&mut self, id: PlayerId) {
        let Err(index) = self.players.binary_search_by_key(&id, |p| p.id) else {
            return;
        };
        let tier = self.config.player_tier.min(MAX_TIER);
        let rival = self.arrivals.checked_sub(1);
        let rival = rival.filter(|r| *r < self.config.rivals.len());
        let species = rival.map_or(0, |r| self.config.wild.len() + 1 + r) as u8;
        self.arrivals += 1;
        let player = Player {
            id,
            cell: 0,
            tier,
            last_pos: Vec2::default(),
            species,
            rival: rival.map(|r| r as u8),
            lineage_tier: tier,
            streak: 0,
            drafts: Vec::new(),
            last_meal: 0,
            pressing: false,
            brush: None,
            grazed: Vec::new(),
            wish: Vec2::default(),
            respawn_tick: 0,
            experience: Experience::default(),
            report: Report::default(),
            joined: self.tick,
            completed: None,
        };
        self.players.insert(index, player);
        self.spawn_player_cell(index);
    }

    /// Retire un joueur, sa cellule et ses sœurs.
    pub fn leave(&mut self, id: PlayerId) {
        if let Some(index) = find(&self.players, id, |p| p.id) {
            let player = self.players.remove(index);
            self.cells
                .retain(|c| c.id != player.cell && c.sister_of != Some(id));
        }
    }

    /// Applique l'intention d'un joueur. Une direction est gardée jusqu'à la suivante, même s'il
    /// renaît ; une division ou un choix d'ébauche a lieu tout de suite.
    pub fn apply(&mut self, id: PlayerId, action: Action) -> Result<(), RejectReason> {
        let index = find(&self.players, id, |p| p.id).ok_or(RejectReason::UnknownPlayer)?;
        let (dx, dy) = match action {
            Action::Move { dx, dy } => (dx, dy),
            Action::Burst { active } => {
                self.players[index].pressing = active;
                return Ok(());
            }
            Action::Divide => return self.divide(id),
            Action::Choose { index } => return self.choose(id, index),
        };
        if dx == i8::MIN || dy == i8::MIN {
            return Err(RejectReason::OutOfBounds);
        }
        let wish = Vec2 {
            x: i32::from(dx),
            y: i32::from(dy),
        };
        // Le coin du carré (longueur 1,41) ne donne pas de poussée en plus.
        self.players[index].wish = if wish.length() > 127 {
            wish.with_length(127)
        } else {
            wish
        };
        Ok(())
    }

    /// Avance d'un pas fixe. L'ordre des phases fait partie des règles.
    pub fn step(&mut self) {
        self.tick += 1;
        self.respawn_players();
        self.decide();
        self.swim_and_spend();
        let grid = self.cell_grid();
        self.separate(&grid);
        self.graze(&grid);
        self.eat(&grid);
        self.digest_and_grow();
        self.starve_wild();
        self.repopulate();
        for p in &mut self.players {
            if let Some(i) = find(&self.cells, p.cell, |c| c.id) {
                p.last_pos = self.cells[i].body.pos;
                p.tier = self.cells[i].tier;
            }
        }
    }

    /// Empreinte FNV-1a 64 de tout l'état qui influence la suite.
    pub fn state_hash(&self) -> u64 {
        let mut h = Fnv::new();
        for v in [
            RULES_VERSION,
            RNG_VERSION,
            self.tick,
            self.next_id,
            self.config.food,
            self.config.food_per_tick,
            u32::from(self.config.player_tier),
        ] {
            h.write(i64::from(v));
        }
        h.write(i64::from(self.size));
        h.write(self.rng.state() as i64);
        for s in &self.species {
            encode(&s.recipe).iter().for_each(|b| h.byte(*b));
        }
        for s in &self.config.wild {
            h.write(i64::from(s.tier));
            h.write(i64::from(s.count));
        }
        h.write(self.cells.len() as i64);
        for c in &self.cells {
            h.write(i64::from(c.id));
            h.write(c.owner.map_or(-1, i64::from));
            for v in [c.species, c.tier] {
                h.write(i64::from(v));
            }
            h.write_vec(c.body.pos);
            h.write_vec(c.body.vel);
            h.write(i64::from(c.body.heading));
            for v in [c.body.spin, c.body.radius, c.energy, c.gut, c.growth] {
                h.write(i64::from(v));
            }
            h.write_vec(c.wish);
            h.write(c.sister_of.map_or(-1, i64::from));
            for v in [c.shield, c.burst, c.recharge, c.quarry, c.chase, c.winded] {
                h.write(i64::from(v));
            }
        }
        h.write(self.food.len() as i64);
        for f in &self.food {
            h.write(i64::from(f.id));
            h.write(i64::from(f.kind));
            h.write_vec(f.pos);
        }
        self.forage.state().for_each(|v| h.write(i64::from(v)));
        h.write(self.players.len() as i64);
        for p in &self.players {
            for v in [p.id, p.tier, p.species, p.lineage_tier, p.pressing.into()] {
                h.write(i64::from(v));
            }
            for v in [p.cell, p.respawn_tick, p.streak, p.last_meal] {
                h.write(i64::from(v));
            }
            h.write_vec(p.last_pos);
            h.write_vec(p.wish);
            lineage::hash_drafts(&mut h, &p.drafts);
            h.write(p.brush.map_or(-1, |b| i64::from(b.hunter)));
            h.write(p.brush.map_or(-1, |b| i64::from(b.touched)));
            h.write(p.grazed.len() as i64);
            for (hunter, until) in &p.grazed {
                h.write(i64::from(*hunter));
                h.write(i64::from(*until));
            }
        }
        if !self.config.rivals.is_empty() {
            h.write(self.arrivals as i64);
        }
        for elders in &self.config.elders {
            h.write(elders.map_or(-1, i64::from));
        }
        self.hash_complements(&mut h);
        h.0
    }

    fn stats(&self, cell: &Cell) -> &CellStats {
        &self.species[usize::from(cell.species)].stats
    }

    /// Rang d'une espèce sauvage dans `config.wild` ; `None` pour une forme de joueur.
    fn wild_index(&self, species: u8) -> Option<usize> {
        let index = usize::from(species).checked_sub(1)?;
        (index < self.config.wild.len()).then_some(index)
    }

    /// Une cellule sauvage repue laisse la nourriture aux autres.
    fn sated(&self, cell: &Cell) -> bool {
        cell.owner.is_none() && cell.energy > self.energy_capacity(cell) / 4 * 3
    }

    fn cell_grid(&self) -> Grid {
        Grid::new(self.size, self.cells.iter().map(|c| c.body.pos))
    }

    fn respawn_players(&mut self) {
        for index in 0..self.players.len() {
            let p = &self.players[index];
            if p.cell == 0 && self.tick >= p.respawn_tick {
                self.spawn_player_cell(index);
            }
        }
    }

    fn decide(&mut self) {
        let cell_grid = self.cell_grid();
        let food_grid = Grid::new(self.size, self.food.iter().map(|f| f.pos));
        let glowing = self.glowing();
        let window = self.config.complements.mouth_window;
        let places = self.places();
        for i in 0..self.cells.len() {
            let cell = &self.cells[i];
            let thinks = self.tick.wrapping_add(cell.id).is_multiple_of(THINK_PERIOD);
            if let Some(owner) = cell.owner {
                if let Some(p) = find(&self.players, owner, |p| p.id) {
                    self.cells[i].wish = self.players[p].wish;
                }
                if thinks {
                    let quarry = pursued(i, &self.cells, &cell_grid, window);
                    self.pursue(i, quarry);
                }
            } else if thinks {
                let manner = self.manner(cell.species);
                let mind = Mind {
                    manner,
                    sated: self.sated(cell),
                    hungry: cell.energy < self.energy_capacity(cell) / 2,
                    starving: cell.energy < self.energy_capacity(cell) / 4,
                    light: self.config.site.light,
                    winded: cell.winded > 0,
                    window,
                    glowing: &glowing,
                    post: self.post(cell, &places),
                };
                let (wish, quarry) = think(
                    i,
                    &self.cells,
                    &cell_grid,
                    &self.food,
                    &food_grid,
                    &mind,
                    self.size,
                    &mut self.rng,
                );
                self.cells[i].wish = manner.paced(wish);
                self.pursue(i, quarry);
            }
        }
    }

    /// Compte le souffle d'une poursuite, à chaque décision. Même règle pour tous ; au bout, une
    /// cellule sauvage se détourne, un joueur garde son cap mais ralentit.
    fn pursue(&mut self, index: usize, quarry: u32) {
        let target = find(&self.cells, quarry, |c| c.id).map(|i| self.cells[i].body.pos);
        let c = &mut self.cells[index];
        c.chase = if quarry != 0 && quarry == c.quarry && c.winded == 0 {
            c.chase + THINK_PERIOD
        } else {
            c.chase.saturating_sub(THINK_PERIOD)
        };
        c.quarry = quarry;
        if c.chase >= CHASE_LIMIT {
            (c.quarry, c.chase, c.winded) = (0, 0, WINDED);
            if let Some(at) = target.filter(|_| c.owner.is_none()) {
                c.wish = give_up(c.body.pos, at);
            }
        }
    }

    fn swim_and_spend(&mut self) {
        for c in &mut self.cells {
            c.shield = c.shield.saturating_sub(1);
            c.winded = c.winded.saturating_sub(1);
            let stats = &self.species[usize::from(c.species)].stats;
            let player = c.owner.and_then(|id| find(&self.players, id, |p| p.id));
            let pressing = player.is_some_and(|p| self.players[p].pressing);
            let pressing = pressing && c.wish != Vec2::default();
            let capacity = energy_capacity(stats, c.body.radius);
            c.recharge = c.recharge.saturating_sub(1);
            if c.burst == 0 && c.recharge == 0 && pressing && c.energy >= burst_floor(capacity) {
                c.burst = burst_ticks(stats);
            }
            // À court d'énergie, la cellule nage encore, à demi-force.
            let vigor = match (c.burst > 0, c.energy > 0) {
                (true, _) => BURST_VIGOR,
                (false, true) => breath(c.chase, c.winded > 0),
                (false, false) => UNIT / 2,
            };
            let heavy = self.config.complements.surplus_effects
                && player.is_some_and(|p| is_surplus(self.players[p].lineage_tier, c));
            let vigor = if heavy { vigor * 17 / 20 } else { vigor };
            let effort = c.body.swim(stats, c.wish, vigor);
            c.body.advance(self.size);
            let current = self.config.site.current;
            c.body.pos.x = (c.body.pos.x + current.x).clamp(0, self.size - 1);
            c.body.pos.y = (c.body.pos.y + current.y).clamp(0, self.size - 1);
            let upkeep = percent(upkeep(stats, c.body.radius), self.config.site.temperature);
            let mut cost = upkeep + swim_cost(stats, c.body.radius, effort);
            if c.burst > 0 {
                cost += burst_cost(capacity);
            }
            c.energy = (c.energy - cost).max(0);
            if c.burst > 0 {
                c.burst -= 1;
                if !pressing || c.energy == 0 {
                    c.burst = 0;
                }
                if c.burst == 0 {
                    c.recharge = BURST_RECHARGE;
                    // Tenir la touche ne relance pas l'effort : il faut appuyer de nouveau.
                    if let Some(p) = player {
                        self.players[p].pressing = false;
                    }
                }
            }
        }
    }

    /// Deux cellules qui ne peuvent pas se manger s'écartent en douceur.
    fn separate(&mut self, grid: &Grid) {
        for i in 0..self.cells.len() {
            let reach = self.cells[i].body.radius + tier_radius(MAX_TIER);
            for j in grid.near(self.cells[i].body.pos, reach) {
                // Chaque paire une fois, menée par le plus petit indice.
                if j <= i {
                    continue;
                }
                let (a, b) = (&self.cells[i], &self.cells[j]);
                let mut apart = a.body.pos.to(b.body.pos);
                let overlap = self.girth(i) + self.girth(j) - apart.length();
                let window = self.config.complements.mouth_window;
                if overlap <= 0 || hunts(window, a, b) || hunts(window, b, a) {
                    continue;
                }
                if apart == Vec2::default() {
                    apart.x = 1;
                }
                let push = apart.with_length(overlap / 8 + 1);
                for (k, sign) in [(i, -1), (j, 1)] {
                    let pos = &mut self.cells[k].body.pos;
                    pos.x = (pos.x + sign * push.x).clamp(0, self.size - 1);
                    pos.y = (pos.y + sign * push.y).clamp(0, self.size - 1);
                }
            }
        }
    }

    /// Rayon du disque de même aire que la cellule.
    fn girth(&self, index: usize) -> i32 {
        let cell = &self.cells[index];
        // aire / π, avec π = 3217 / 1024.
        let square = i64::from(self.stats(cell).area) * 1024 / 3217 * i64::from(UNIT);
        (i64::from(cell.body.radius) * square.isqrt() / i64::from(UNIT)) as i32
    }

    /// Manger se fait au contact, dans l'ordre des identifiants.
    fn eat(&mut self, grid: &Grid) {
        let food_grid = Grid::new(self.size, self.food.iter().map(|f| f.pos));
        let mut food_taken = vec![false; self.food.len()];
        let mut eaten = vec![false; self.cells.len()];
        for i in 0..self.cells.len() {
            if eaten[i] {
                continue;
            }
            let (pos, radius) = (self.cells[i].body.pos, self.cells[i].body.radius);
            let girth = self.girth(i);
            let touch = girth + FOOD_RADIUS;
            let hungry = !self.sated(&self.cells[i]);
            for f in food_grid.near(pos, touch) {
                if hungry
                    && !food_taken[f]
                    && pos.dist_sq(self.food[f].pos) <= i64::from(touch).pow(2)
                {
                    food_taken[f] = true;
                    let (id, kind) = (self.food[f].id, self.food[f].kind);
                    self.swallow(i, id, Some(kind), food_matter(kind), self.food[f].pos);
                }
            }
            // Une proie est prise quand son centre passe sous la membrane. `separate` a pu
            // déplacer les cellules depuis la construction de la grille, d'où la marge.
            for j in grid.near(pos, 2 * radius) {
                let prey = &self.cells[j];
                if j == i
                    || eaten[j]
                    || prey.shield > 0
                    || !hunts(self.config.complements.mouth_window, &self.cells[i], prey)
                    || pos.dist_sq(prey.body.pos) > i64::from(girth).pow(2)
                {
                    continue;
                }
                eaten[j] = true;
                let (id, matter, owner) = (prey.id, matter_of(prey.body.radius), prey.owner);
                let (at, tier) = (prey.body.pos, prey.tier);
                self.swallow(i, id, None, matter, at);
                if let Some(p) = owner.and_then(|owner| find(&self.players, owner, |p| p.id)) {
                    let p = &mut self.players[p];
                    p.cell = 0;
                    p.tier = p.lineage_tier;
                    p.respawn_tick = self.tick + RESPAWN_DELAY;
                    (p.streak, p.pressing, p.brush) = (0, false, None);
                    p.report.deaths.push(Death {
                        tick: self.tick,
                        by: self.cells[i].species,
                        lost: tier.saturating_sub(p.lineage_tier),
                    });
                    self.events.push(SimEvent::Died {
                        player: p.id,
                        hunter: self.cells[i].id,
                        by: self.cells[i].species,
                        lost: tier.saturating_sub(p.lineage_tier),
                        pos: at,
                    });
                }
            }
        }
        retain_unmarked(&mut self.food, &food_taken);
        retain_unmarked(&mut self.cells, &eaten);
    }

    fn swallow(&mut self, eater: usize, target: u32, food: Option<u8>, value: i32, pos: Vec2) {
        let cell = &self.cells[eater];
        let room = gut_capacity(self.stats(cell), cell.body.radius) - cell.gut;
        let gained = value.min(room.max(0));
        let cell = &mut self.cells[eater];
        cell.gut += gained;
        let owner = cell.owner;
        if let Some(p) = owner.and_then(|owner| find(&self.players, owner, |p| p.id)) {
            let p = &mut self.players[p];
            p.streak += 1;
            p.last_meal = self.tick;
            p.experience.meals += 1;
            match food {
                Some(kind) => p.report.eaten_food[usize::from(kind)] += 1,
                None => {
                    p.report.eaten_prey += 1;
                    p.experience.prey += 1;
                }
            }
            self.events.push(SimEvent::Ate {
                player: p.id,
                target,
                food,
                value,
                gained,
                streak: p.streak,
                pos,
            });
        }
    }

    fn digest_and_grow(&mut self) {
        for p in &mut self.players {
            if self.tick - p.last_meal > STREAK_WINDOW {
                p.streak = 0;
            }
        }
        let mut places = self.elder_places();
        for i in 0..self.cells.len() {
            let wild = self.wild_index(self.cells[i].species);
            let c = &mut self.cells[i];
            let stats = &self.species[usize::from(c.species)].stats;
            let player = c.owner.and_then(|id| find(&self.players, id, |p| p.id));
            let streak = player.map_or(0, |p| self.players[p].streak);
            let rate = appetite(digestion_rate(stats, c.body.radius), streak);
            let rate = percent(rate, self.config.site.temperature);
            let digested = c.gut.min(rate);
            c.gut -= digested;
            c.growth += digested;

            // Une cellule sauvage ne dépasse sa taille de naissance que d'un palier ; une sœur
            // garde la sienne.
            let max_tier = match (c.owner, wild) {
                (Some(_), _) => MAX_TIER,
                (None, Some(w)) => {
                    let born = self.config.wild[w].tier;
                    born + u8::from(c.tier > born || places[w] > 0)
                }
                (None, None) => c.tier,
            }
            .min(MAX_TIER);
            let needed = growth_needed(c.tier);
            if c.tier >= max_tier {
                c.growth = c.growth.min(needed);
            } else if c.growth >= needed {
                c.growth -= needed;
                c.tier += 1;
                if let Some(w) = wild.filter(|w| c.tier > self.config.wild[*w].tier) {
                    places[w] -= 1;
                }
                if let Some(player) = c.owner {
                    self.events.push(SimEvent::TierUp {
                        player,
                        tier: c.tier,
                        pos: c.body.pos,
                    });
                }
            }
            let gap = tier_radius(c.tier) - c.body.radius;
            c.body.radius += gap / SWELL_DIVISOR + gap.signum();

            let capacity = energy_capacity(stats, c.body.radius);
            c.energy = (c.energy + energy_from(digested, c.owner.is_some())).min(capacity);
            if let Some(p) = player.filter(|_| c.energy < capacity / 10) {
                self.players[p].experience.famine += 1;
            }
        }
    }

    fn starve_wild(&mut self) {
        self.cells
            .retain(|c| c.owner.is_some() || c.energy > 0 || c.gut > 0);
    }

    /// Remplace ce qui a été mangé, hors de la vue des joueurs quand c'est possible.
    fn repopulate(&mut self) {
        for index in 0..self.config.wild.len() {
            let species = index as u8 + 1;
            let wild = |c: &&Cell| c.owner.is_none() && c.species == species;
            let count = self.cells.iter().filter(wild).count() as u32;
            if count < self.config.wild[index].count {
                self.spawn_wild(index);
            }
        }
        let per_tick = self.config.food_per_tick * self.config.site.richness as u32;
        // Arrondi au-dessus : un site pauvre repousse quand même.
        for _ in 0..per_tick.div_ceil(100) {
            if (self.food.len() as u32) < self.food_target() {
                self.spawn_food();
            }
        }
    }

    fn spawn_player_cell(&mut self, index: usize) {
        let tier = self.players[index].tier;
        let radius = tier_radius(tier);
        let margin = (radius * EDGE_RADII).min(self.size / 4);
        let player = self.players[index].id;
        // La sœur la plus récente encore en vie laisse sa place ; à défaut, un endroit calme.
        let sisters = self.cells.iter();
        let sister = sisters.rev().find(|c| c.sister_of == Some(player));
        let sister = sister.map(|c| (c.id, c.body));
        let pos = match sister {
            Some((id, body)) => {
                self.cells.retain(|c| c.id != id);
                body.pos
            }
            None => self.place(margin, |world, pos| {
                !world.cells.iter().any(|c| world.threatens(c, pos, radius))
            }),
        };
        let cell = self.spawn_cell(Some(player), self.players[index].species, tier, pos);
        self.players[index].cell = cell;
        self.players[index].last_pos = pos;
        self.events.push(SimEvent::Spawned {
            player,
            cell,
            sister: sister.is_some(),
            pos,
        });
        if let Some(c) = self.cells.last_mut() {
            c.shield = BIRTH_SHIELD;
            if let Some((_, body)) = sister {
                c.body.heading = body.heading;
            }
        }
        self.clear_threats(index, pos, radius);
        self.lay_starter_meal(pos, tier);
    }

    /// Éloigne les prédateurs encore trop proches d'un joueur qui naît, sauf ceux qu'un autre
    /// joueur a sous les yeux.
    fn clear_threats(&mut self, newborn: usize, pos: Vec2, radius: i32) {
        let player = self.players[newborn].id;
        let near: Vec<(u32, u8, u8)> = self
            .cells
            .iter()
            .filter(|c| c.owner.is_none() && self.threatens(c, pos, radius))
            .filter(|c| c.sister_of != Some(player))
            .filter(|c| {
                let mut others = self.players.iter().enumerate().filter(|p| p.0 != newborn);
                !others.any(|(_, p)| sees(p, c.body.pos))
            })
            .map(|c| (c.id, c.species, c.tier))
            .collect();
        for (id, species, tier) in near {
            let wild = self.wild_index(species);
            let tier = wild.map_or(tier, |w| self.config.wild[w].tier.min(MAX_TIER));
            let far = SAFE_GAP + radius + tier_radius(tier);
            let place = self.place(0, |world, at| {
                pos.to(at).length() > far && world.out_of_sight(at)
            });
            if wild.is_some() {
                self.cells.retain(|c| c.id != id);
                self.spawn_cell(None, species, tier, place);
            } else if let Some(i) = find(&self.cells, id, |c| c.id) {
                // La sœur d'un autre joueur est déplacée telle quelle : c'est sa sauvegarde.
                self.cells[i].body.pos = place;
            }
        }
    }

    /// Amène près d'un joueur qui naît de la nourriture et des proies prises hors de vue : le
    /// compte du monde ne change pas.
    fn lay_starter_meal(&mut self, pos: Vec2, tier: u8) {
        let radius = tier_radius(tier);
        let start = self.rng.next_u64() as u16;
        // Les amas et les proies alternent sur le cercle.
        let around = |slot: i32, distance: i32| {
            let angle = (slot * 65_536 / (2 * STARTER_CLUMPS)) as u16;
            let arm = Vec2 { x: distance, y: 0 };
            let offset = arm.rotated(start.wrapping_add(angle));
            Vec2 {
                x: pos.x + offset.x,
                y: pos.y + offset.y,
            }
        };
        for clump in 0..STARTER_CLUMPS {
            let center = around(2 * clump, radius * 5 / 2);
            for _ in 0..STARTER_GRAINS {
                if self.food.len() as u32 >= self.food_target() {
                    let far = |f: &Food| self.out_of_sight(f.pos);
                    let Some(i) = self.food.iter().position(far) else {
                        break;
                    };
                    self.food.remove(i);
                }
                let at = scatter(center, radius * 2 / 3, self.size, &mut self.rng);
                let kind = grain_kind(&mut self.rng);
                let id = self.take_id();
                self.food.push(Food { id, kind, pos: at });
            }
        }

        let window = self.config.complements.mouth_window;
        let fits = |t: &u8| !(window && too_small(radius, tier_radius(*t)));
        let edible = |t: &u8| can_eat(radius, tier_radius(*t)) && fits(t);
        let Some(largest) = (0..tier).rev().find(edible) else {
            return;
        };
        // La plus petite espèce ; elle naît plus jeune si le joueur est tout petit.
        let wild = self.config.wild.iter().enumerate();
        let Some((index, prey)) = wild.min_by_key(|(_, s)| s.tier) else {
            return;
        };
        if prey.tier > tier {
            return;
        }
        let smallest = (0..tier).find(edible).unwrap_or(largest);
        let prey_tier = prey.tier.clamp(smallest, largest);
        // Un essaim étoffé se montre dès l'abord à sa taille.
        let grown = prey.tier + 1;
        let stout = self.config.elders.get(index) == Some(&Some(prey.count));
        let prey_tier = if stout && edible(&grown) && prey_tier == prey.tier {
            grown
        } else {
            prey_tier
        };
        let species = index as u8 + 1;
        let grouping = self.manner(species).grouping;
        // Quatre isolées, deux paires face à face, ou un seul groupe : à peu près le même repas.
        let step = grouping.size().min(STARTER_CLUMPS as u32);
        for slot in (0..STARTER_CLUMPS).step_by(step as usize) {
            let first = self.new_group(species);
            for rank in 0..grouping.size() {
                let far = |c: &Cell| {
                    c.owner.is_none() && c.species == species && self.out_of_sight(c.body.pos)
                };
                let Some(i) = self.cells.iter().position(far) else {
                    return;
                };
                self.cells.remove(i);
                // Les dernières nées sont celles du groupe, la meneuse d'abord.
                let ahead = if grouping.chained() { 1 } else { rank as usize };
                let at = if rank == 0 {
                    around(2 * slot + 1, radius * 33 / 10)
                } else {
                    let guide = &self.cells[self.cells.len() - ahead];
                    grouping.post(rank, &guide.body, 2 * tier_radius(prey_tier))
                };
                let at = scatter(at, 0, self.size, &mut self.rng);
                self.spawn_cell(None, species, prey_tier, at);
                if let Some(born) = self.cells.last_mut() {
                    born.place = first.map(|first| first + rank);
                }
            }
        }
    }

    fn spawn_wild(&mut self, index: usize) {
        let tier = self.birth_tier(index);
        let species = index as u8 + 1;
        let (place, beside) = self.free_place(species, tier_radius(tier));
        let pos = beside.unwrap_or_else(|| self.place(0, Self::out_of_sight));
        self.spawn_cell(None, species, tier, pos);
        if let Some(born) = self.cells.last_mut() {
            born.place = place;
        }
    }

    fn spawn_food(&mut self) {
        let players = &self.players;
        let hidden = |pos| !players.iter().any(|p| sees(p, pos));
        let (pos, kind) = self.forage.next(self.size, &mut self.rng, hidden);
        let id = self.take_id();
        self.food.push(Food { id, kind, pos });
    }

    fn out_of_sight(&self, pos: Vec2) -> bool {
        !self.players.iter().any(|p| sees(p, pos))
    }

    fn spawn_cell(&mut self, owner: Option<PlayerId>, species: u8, tier: u8, pos: Vec2) -> u32 {
        let id = self.take_id();
        let radius = tier_radius(tier);
        let stats = &self.species[usize::from(species)].stats;
        self.cells.push(Cell {
            id,
            owner,
            species,
            tier,
            energy: energy_capacity(stats, radius) / 2,
            gut: 0,
            growth: 0,
            wish: Vec2::default(),
            shield: 0,
            sister_of: None,
            burst: 0,
            recharge: 0,
            quarry: 0,
            chase: 0,
            winded: 0,
            place: None,
            body: Body {
                pos,
                heading: self.rng.next_u64() as u32,
                radius,
                ..Body::default()
            },
        });
        id
    }

    /// Identifiants toujours croissants : un `push` garde les listes triées.
    fn take_id(&mut self) -> u32 {
        let id = self.next_id;
        self.next_id += 1;
        id
    }

    /// Place tirée au hasard, à `margin` ou plus des bords, qui satisfait `fits`, ou la
    /// dernière tirée à défaut.
    fn place(&mut self, margin: i32, fits: impl Fn(&Self, Vec2) -> bool) -> Vec2 {
        let mut pos = Vec2::default();
        for _ in 0..PLACE_TRIES {
            pos = Vec2 {
                x: self.rng.range(margin, self.size - 1 - margin),
                y: self.rng.range(margin, self.size - 1 - margin),
            };
            if fits(self, pos) {
                break;
            }
        }
        pos
    }
}

/// Ce point est dans la vue du joueur, ou tout près.
fn sees(player: &Player, pos: Vec2) -> bool {
    let sight = i64::from(tier_radius(player.tier) * SIGHT_RADII);
    pos.dist_sq(player.last_pos) <= sight * sight
}

fn retain_unmarked<T>(items: &mut Vec<T>, marked: &[bool]) {
    let mut marks = marked.iter();
    items.retain(|_| marks.next() != Some(&true));
}

fn find<T, K: Ord>(sorted: &[T], key: K, by: impl Fn(&T) -> K) -> Option<usize> {
    sorted.binary_search_by_key(&key, by).ok()
}

struct Fnv(u64);

impl Fnv {
    fn new() -> Self {
        Self(0xCBF2_9CE4_8422_2325)
    }

    fn byte(&mut self, byte: u8) {
        self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x0000_0100_0000_01B3);
    }

    fn write(&mut self, value: i64) {
        value.to_le_bytes().iter().for_each(|b| self.byte(*b));
    }

    fn write_vec(&mut self, v: Vec2) {
        self.write(i64::from(v.x));
        self.write(i64::from(v.y));
    }
}
