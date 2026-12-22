use creature_core::cell::angle::UNIT;
use creature_core::cell::{encode, presets, random_cell, CellRecipe, CellStats};

use crate::behavior::{think, THINK_PERIOD};
use crate::forage::{scatter, Forage};
use crate::grid::Grid;
use crate::motion::Body;
use crate::rules::{
    can_eat, digestion_rate, energy_capacity, growth_needed, gut_capacity, matter_of, swim_cost,
    tier_radius, upkeep, FOOD_MATTER, FOOD_RADIUS, MAX_TIER, PLAYER_MIN_TIER, PLAYER_START_TIER,
};
use crate::{Rng, Vec2, BIRTH_SHIELD, RESPAWN_DELAY, RNG_VERSION, UNITS_PER_UM};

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

/// Espèce : une recette et ce qu'elle implique. Son numéro est son rang dans la liste ;
/// l'espèce des joueurs est la 0.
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
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Food {
    pub id: u32,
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
    wish: Vec2,
    respawn_tick: u32,
}

/// Intention d'un joueur. Il ne commande que la direction : manger se fait au contact.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Action {
    /// Direction voulue, chaque axe dans -127..=127 ; longueur 127 = pleine poussée.
    Move { dx: i8, dy: i8 },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RejectReason {
    UnknownPlayer,
    OutOfBounds,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SimEvent {
    Spawned {
        player: PlayerId,
        cell: u32,
    },
    /// `target` : nourriture ou cellule avalée. `gained` : matière gardée.
    Ate {
        player: PlayerId,
        target: u32,
        gained: i32,
    },
    /// Mangé par une cellule de l'espèce `by`.
    Died {
        player: PlayerId,
        by: u8,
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
            food: 2_600,
            food_per_tick: 5,
            player_recipe: presets::player(),
            player_tier: PLAYER_START_TIER,
            wild: vec![
                species(presets::small(), 1, 360),
                species(presets::large(), 5, 28),
                // Deux espèces tirées d'une graine : une rivale et une géante.
                species(random_cell(11), 3, 40),
                species(random_cell(23), 7, 4),
            ],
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
}

impl World {
    pub fn new(seed: u64, config: WorldConfig) -> Self {
        assert!((64..=100_000).contains(&config.size_um), "world size");
        assert!(config.wild.len() < usize::from(u8::MAX), "species count");
        let recipes = config.wild.iter().map(|s| &s.recipe);
        let species = std::iter::once(&config.player_recipe)
            .chain(recipes)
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
            config,
        };
        for index in 0..world.config.wild.len() {
            for _ in 0..world.config.wild[index].count {
                world.spawn_wild(index);
            }
        }
        for _ in 0..world.config.food {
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

    /// Événements produits depuis le dernier appel.
    pub fn drain_events(&mut self) -> Vec<SimEvent> {
        std::mem::take(&mut self.events)
    }

    /// Ajoute un joueur et sa cellule. Sans effet s'il est déjà présent.
    pub fn join(&mut self, id: PlayerId) {
        let Err(index) = self.players.binary_search_by_key(&id, |p| p.id) else {
            return;
        };
        let player = Player {
            id,
            cell: 0,
            tier: self.config.player_tier.min(MAX_TIER),
            last_pos: Vec2::default(),
            wish: Vec2::default(),
            respawn_tick: 0,
        };
        self.players.insert(index, player);
        self.spawn_player_cell(index);
    }

    /// Retire un joueur et sa cellule.
    pub fn leave(&mut self, id: PlayerId) {
        if let Some(index) = find(&self.players, id, |p| p.id) {
            let player = self.players.remove(index);
            self.cells.retain(|c| c.id != player.cell);
        }
    }

    /// Enregistre l'intention d'un joueur, gardée jusqu'à la suivante, même s'il renaît.
    pub fn apply(&mut self, id: PlayerId, action: Action) -> Result<(), RejectReason> {
        let index = find(&self.players, id, |p| p.id).ok_or(RejectReason::UnknownPlayer)?;
        let Action::Move { dx, dy } = action;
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
            h.write(i64::from(c.shield));
        }
        h.write(self.food.len() as i64);
        for f in &self.food {
            h.write(i64::from(f.id));
            h.write_vec(f.pos);
        }
        self.forage.state().for_each(|v| h.write(i64::from(v)));
        h.write(self.players.len() as i64);
        for p in &self.players {
            for v in [u32::from(p.id), p.cell, u32::from(p.tier), p.respawn_tick] {
                h.write(i64::from(v));
            }
            h.write_vec(p.last_pos);
            h.write_vec(p.wish);
        }
        h.0
    }

    fn stats(&self, cell: &Cell) -> &CellStats {
        &self.species[usize::from(cell.species)].stats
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
        for i in 0..self.cells.len() {
            let cell = &self.cells[i];
            if let Some(owner) = cell.owner {
                if let Some(p) = find(&self.players, owner, |p| p.id) {
                    self.cells[i].wish = self.players[p].wish;
                }
            } else if self.tick.wrapping_add(cell.id).is_multiple_of(THINK_PERIOD) {
                let sated = self.sated(cell);
                self.cells[i].wish = think(
                    i,
                    &self.cells,
                    &cell_grid,
                    &self.food,
                    &food_grid,
                    sated,
                    self.size,
                    &mut self.rng,
                );
            }
        }
    }

    fn swim_and_spend(&mut self) {
        for c in &mut self.cells {
            c.shield = c.shield.saturating_sub(1);
            let stats = &self.species[usize::from(c.species)].stats;
            // À court d'énergie, la cellule nage encore, à demi-force.
            let vigor = if c.energy > 0 { UNIT } else { UNIT / 2 };
            let effort = c.body.swim(stats, c.wish, vigor);
            c.body.advance(self.size);
            let cost = upkeep(stats, c.body.radius) + swim_cost(stats, c.body.radius, effort);
            c.energy = (c.energy - cost).max(0);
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
                let (a, b) = (&self.cells[i].body, &self.cells[j].body);
                let overlap = self.girth(i) + self.girth(j) - a.pos.to(b.pos).length();
                if overlap <= 0 || can_eat(a.radius, b.radius) || can_eat(b.radius, a.radius) {
                    continue;
                }
                let mut apart = a.pos.to(b.pos);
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
                    self.swallow(i, self.food[f].id, FOOD_MATTER);
                }
            }
            // Une proie est prise quand son centre passe sous la membrane. `separate` a pu
            // déplacer les cellules depuis la construction de la grille, d'où la marge.
            for j in grid.near(pos, 2 * radius) {
                let prey = &self.cells[j];
                if j == i
                    || eaten[j]
                    || prey.shield > 0
                    || !can_eat(radius, prey.body.radius)
                    || pos.dist_sq(prey.body.pos) > i64::from(girth).pow(2)
                {
                    continue;
                }
                eaten[j] = true;
                let (id, matter, owner) = (prey.id, matter_of(prey.body.radius), prey.owner);
                self.swallow(i, id, matter);
                if let Some(p) = owner.and_then(|owner| find(&self.players, owner, |p| p.id)) {
                    let by = self.cells[i].species;
                    let p = &mut self.players[p];
                    p.cell = 0;
                    p.tier = prey_tier_after_death(p.tier);
                    p.respawn_tick = self.tick + RESPAWN_DELAY;
                    self.events.push(SimEvent::Died { player: p.id, by });
                }
            }
        }
        retain_unmarked(&mut self.food, &food_taken);
        retain_unmarked(&mut self.cells, &eaten);
    }

    fn swallow(&mut self, eater: usize, target: u32, matter: i32) {
        let cell = &self.cells[eater];
        let room = gut_capacity(self.stats(cell), cell.body.radius) - cell.gut;
        let gained = matter.min(room.max(0));
        let cell = &mut self.cells[eater];
        cell.gut += gained;
        if let Some(player) = cell.owner {
            self.events.push(SimEvent::Ate {
                player,
                target,
                gained,
            });
        }
    }

    fn digest_and_grow(&mut self) {
        for c in &mut self.cells {
            let stats = &self.species[usize::from(c.species)].stats;
            let digested = c.gut.min(digestion_rate(stats, c.body.radius));
            c.gut -= digested;
            c.growth += digested;

            // Une cellule sauvage ne dépasse sa taille de naissance que d'un palier.
            let max_tier = match (c.owner, c.species) {
                (None, s) if s > 0 => self.config.wild[usize::from(s) - 1].tier + 1,
                _ => MAX_TIER,
            }
            .min(MAX_TIER);
            let needed = growth_needed(c.tier);
            if c.tier >= max_tier {
                c.growth = c.growth.min(needed);
            } else if c.growth >= needed {
                c.growth -= needed;
                c.tier += 1;
            }
            let gap = tier_radius(c.tier) - c.body.radius;
            c.body.radius += gap / SWELL_DIVISOR + gap.signum();

            let capacity = energy_capacity(stats, c.body.radius);
            c.energy = (c.energy + digested).min(capacity);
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
        for _ in 0..self.config.food_per_tick {
            if (self.food.len() as u32) < self.config.food {
                self.spawn_food();
            }
        }
    }

    fn spawn_player_cell(&mut self, index: usize) {
        let tier = self.players[index].tier;
        let radius = tier_radius(tier);
        let margin = (radius * EDGE_RADII).min(self.size / 4);
        let pos = self.place(margin, |world, pos| {
            !world.cells.iter().any(|c| threatens(c, pos, radius))
        });
        let player = self.players[index].id;
        let cell = self.spawn_cell(Some(player), 0, tier, pos);
        self.players[index].cell = cell;
        self.players[index].last_pos = pos;
        self.events.push(SimEvent::Spawned { player, cell });
        if let Some(i) = find(&self.cells, cell, |c| c.id) {
            self.cells[i].shield = BIRTH_SHIELD;
        }
        self.clear_threats(index, pos, radius);
        self.lay_starter_meal(pos, tier);
    }

    /// Éloigne les prédateurs encore trop proches d'un joueur qui naît, sauf ceux qu'un autre
    /// joueur a sous les yeux.
    fn clear_threats(&mut self, newborn: usize, pos: Vec2, radius: i32) {
        let near: Vec<(u32, u8)> = self
            .cells
            .iter()
            .filter(|c| c.owner.is_none() && threatens(c, pos, radius))
            .filter(|c| {
                let mut others = self.players.iter().enumerate().filter(|p| p.0 != newborn);
                !others.any(|(_, p)| sees(p, c.body.pos))
            })
            .map(|c| (c.id, c.species))
            .collect();
        for (id, species) in near {
            self.cells.retain(|c| c.id != id);
            let species = usize::from(species) - 1;
            let tier = self.config.wild[species].tier.min(MAX_TIER);
            let far = SAFE_GAP + radius + tier_radius(tier);
            let place = self.place(0, |world, at| {
                pos.to(at).length() > far && world.out_of_sight(at)
            });
            self.spawn_cell(None, species as u8 + 1, tier, place);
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
                if self.food.len() as u32 >= self.config.food {
                    let far = |f: &Food| self.out_of_sight(f.pos);
                    let Some(i) = self.food.iter().position(far) else {
                        break;
                    };
                    self.food.remove(i);
                }
                let at = scatter(center, radius * 2 / 3, self.size, &mut self.rng);
                let id = self.take_id();
                self.food.push(Food { id, pos: at });
            }
        }

        let edible = |t: &u8| can_eat(radius, tier_radius(*t));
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
        let (species, prey_tier) = (index as u8 + 1, prey.tier.min(largest));
        for slot in 0..STARTER_CLUMPS {
            let far = |c: &Cell| {
                c.owner.is_none() && c.species == species && self.out_of_sight(c.body.pos)
            };
            let Some(i) = self.cells.iter().position(far) else {
                break;
            };
            self.cells.remove(i);
            let at = around(2 * slot + 1, radius * 33 / 10);
            let at = scatter(at, 0, self.size, &mut self.rng);
            self.spawn_cell(None, species, prey_tier, at);
        }
    }

    fn spawn_wild(&mut self, index: usize) {
        let tier = self.config.wild[index].tier.min(MAX_TIER);
        let pos = self.place(0, Self::out_of_sight);
        self.spawn_cell(None, index as u8 + 1, tier, pos);
    }

    fn spawn_food(&mut self) {
        let players = &self.players;
        let hidden = |pos| !players.iter().any(|p| sees(p, pos));
        let pos = self.forage.next(self.size, &mut self.rng, hidden);
        let id = self.take_id();
        self.food.push(Food { id, pos });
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

/// `cell` pourrait manger un joueur de ce rayon né en `pos`, et en est trop proche.
fn threatens(cell: &Cell, pos: Vec2, radius: i32) -> bool {
    let gap = pos.to(cell.body.pos).length() - radius - cell.body.radius;
    gap <= SAFE_GAP && can_eat(cell.body.radius, radius)
}

/// Un joueur mangé renaît un palier plus bas.
fn prey_tier_after_death(tier: u8) -> u8 {
    tier.saturating_sub(1).max(PLAYER_MIN_TIER.min(tier))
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
