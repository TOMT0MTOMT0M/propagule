use crate::{
    Rng, EAT_COOLDOWN, EAT_RANGE, MAX_ENERGY, PLAYER_SPEED, RESPAWN_DELAY, RNG_VERSION,
    UNITS_PER_METER,
};

const WILD_SPEED: i32 = 30;
/// Une créature sauvage corrige son cap tous les `STEER_PERIOD` pas.
const STEER_PERIOD: u32 = 8;
const START_ENERGY: i32 = MAX_ENERGY / 2;
const BIRTH_ENERGY: i32 = 80_000;
const FOOD_ENERGY: i32 = 25_000;
const BASE_COST: i32 = 20;
/// Une unité d'énergie de plus par tranche de `MOVE_COST_DIV` unités de vitesse.
const MOVE_COST_DIV: i32 = 2;

pub type PlayerId = u8;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Vec2 {
    pub x: i32,
    pub y: i32,
}

impl Vec2 {
    pub fn dist_sq(self, other: Vec2) -> i64 {
        let dx = i64::from(self.x) - i64::from(other.x);
        let dy = i64::from(self.y) - i64::from(other.y);
        dx * dx + dy * dy
    }

    /// Vecteur de même direction et de longueur au plus `length`.
    fn with_length(self, length: i32) -> Vec2 {
        let len = Vec2::default().dist_sq(self).isqrt();
        if len == 0 {
            return Vec2::default();
        }
        let scale = |v: i32| (i64::from(v) * i64::from(length) / len) as i32;
        Vec2 {
            x: scale(self.x),
            y: scale(self.y),
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Creature {
    pub id: u32,
    /// Joueur propriétaire, `None` pour une créature sauvage.
    pub owner: Option<PlayerId>,
    pub pos: Vec2,
    pub vel: Vec2,
    pub energy: i32,
    /// Nourriture visée par une créature sauvage (0 = aucune).
    target: u32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Food {
    pub id: u32,
    pub pos: Vec2,
    pub energy: i32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Player {
    pub id: PlayerId,
    /// Créature vivante du joueur, 0 s'il attend sa réapparition.
    pub creature: u32,
    /// Dernière position connue : centre de vue tant que le joueur est mort.
    pub last_pos: Vec2,
    wish: Vec2,
    eat: u32,
    next_eat_tick: u32,
    respawn_tick: u32,
}

/// Intention d'un joueur. Le monde vérifie portée, cadence et existence.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Action {
    /// Direction voulue, chaque axe dans -127..=127 ; 127 = pleine vitesse.
    Move {
        dx: i8,
        dy: i8,
    },
    Eat {
        food: u32,
    },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RejectReason {
    NoCreature,
    OutOfBounds,
    UnknownTarget,
    OutOfRange,
    Cooldown,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SimEvent {
    Spawned {
        player: PlayerId,
        creature: u32,
    },
    Ate {
        player: PlayerId,
        food: u32,
        gained: i32,
    },
    Died {
        player: PlayerId,
    },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WorldConfig {
    /// Côté du monde carré, en mètres (1 à 100 000).
    pub size_m: i32,
    pub wild: u32,
    pub food: u32,
    /// Nourritures ajoutées par pas, au plus, tant que `food` n'est pas atteint.
    pub food_per_tick: u32,
}

impl Default for WorldConfig {
    fn default() -> Self {
        Self {
            size_m: 512,
            wild: 400,
            food: 1500,
            food_per_tick: 1,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct World {
    config: WorldConfig,
    size: i32,
    tick: u32,
    rng: Rng,
    next_id: u32,
    // Les trois listes restent triées par identifiant croissant.
    creatures: Vec<Creature>,
    food: Vec<Food>,
    players: Vec<Player>,
    events: Vec<SimEvent>,
}

impl World {
    pub fn new(seed: u64, config: WorldConfig) -> Self {
        assert!((1..=100_000).contains(&config.size_m), "world size");
        let mut world = Self {
            size: config.size_m * UNITS_PER_METER,
            tick: 0,
            rng: Rng::new(seed),
            next_id: 1,
            creatures: Vec::new(),
            food: Vec::new(),
            players: Vec::new(),
            events: Vec::new(),
            config,
        };
        for _ in 0..world.config.wild {
            world.spawn_wild();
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

    pub fn creatures(&self) -> &[Creature] {
        &self.creatures
    }

    pub fn food(&self) -> &[Food] {
        &self.food
    }

    pub fn player(&self, id: PlayerId) -> Option<&Player> {
        find(&self.players, id, |p| p.id).map(|i| &self.players[i])
    }

    pub fn creature(&self, id: u32) -> Option<&Creature> {
        find(&self.creatures, id, |c| c.id).map(|i| &self.creatures[i])
    }

    /// Événements produits depuis le dernier appel.
    pub fn drain_events(&mut self) -> Vec<SimEvent> {
        std::mem::take(&mut self.events)
    }

    /// Ajoute un joueur et sa créature. Sans effet s'il est déjà présent.
    pub fn join(&mut self, id: PlayerId) {
        let Err(index) = self.players.binary_search_by_key(&id, |p| p.id) else {
            return;
        };
        let player = Player {
            id,
            creature: 0,
            last_pos: Vec2::default(),
            wish: Vec2::default(),
            eat: 0,
            next_eat_tick: 0,
            respawn_tick: 0,
        };
        self.players.insert(index, player);
        self.spawn_player_creature(index);
    }

    /// Retire un joueur et sa créature.
    pub fn leave(&mut self, id: PlayerId) {
        if let Some(index) = find(&self.players, id, |p| p.id) {
            let player = self.players.remove(index);
            self.creatures.retain(|c| c.id != player.creature);
        }
    }

    /// Enregistre l'intention d'un joueur ; elle prend effet au prochain `step`.
    pub fn apply(&mut self, id: PlayerId, action: Action) -> Result<(), RejectReason> {
        let index = find(&self.players, id, |p| p.id).ok_or(RejectReason::NoCreature)?;
        let creature = self
            .creature(self.players[index].creature)
            .ok_or(RejectReason::NoCreature)?;
        match action {
            Action::Move { dx, dy } => {
                if dx == i8::MIN || dy == i8::MIN {
                    return Err(RejectReason::OutOfBounds);
                }
                self.players[index].wish = Vec2 {
                    x: i32::from(dx),
                    y: i32::from(dy),
                };
            }
            Action::Eat { food } => {
                let target = find(&self.food, food, |f| f.id).ok_or(RejectReason::UnknownTarget)?;
                if !in_reach(creature.pos, self.food[target].pos) {
                    return Err(RejectReason::OutOfRange);
                }
                if self.tick < self.players[index].next_eat_tick {
                    return Err(RejectReason::Cooldown);
                }
                self.players[index].eat = food;
            }
        }
        Ok(())
    }

    /// Avance d'un pas fixe. L'ordre des phases fait partie des règles.
    pub fn step(&mut self) {
        self.tick += 1;
        self.respawn_players();
        self.steer();
        self.eat();
        self.move_and_spend();
        self.births_and_deaths();
        for _ in 0..self.config.food_per_tick {
            if (self.food.len() as u32) < self.config.food {
                self.spawn_food();
            }
        }
    }

    /// Empreinte FNV-1a 64 de tout l'état qui influence la suite.
    pub fn state_hash(&self) -> u64 {
        let mut h = Fnv::new();
        for v in [RNG_VERSION, self.tick, self.next_id, self.config.wild] {
            h.write(i64::from(v));
        }
        h.write(i64::from(self.size));
        h.write(i64::from(self.config.food));
        h.write(i64::from(self.config.food_per_tick));
        h.write(self.rng.state() as i64);
        h.write(self.creatures.len() as i64);
        for c in &self.creatures {
            h.write(i64::from(c.id));
            h.write(c.owner.map_or(-1, i64::from));
            h.write_vec(c.pos);
            h.write_vec(c.vel);
            h.write(i64::from(c.energy));
            h.write(i64::from(c.target));
        }
        h.write(self.food.len() as i64);
        for f in &self.food {
            h.write(i64::from(f.id));
            h.write_vec(f.pos);
            h.write(i64::from(f.energy));
        }
        h.write(self.players.len() as i64);
        for p in &self.players {
            h.write(i64::from(p.id));
            h.write(i64::from(p.creature));
            h.write_vec(p.last_pos);
            h.write_vec(p.wish);
            for v in [p.eat, p.next_eat_tick, p.respawn_tick] {
                h.write(i64::from(v));
            }
        }
        h.0
    }

    fn respawn_players(&mut self) {
        for index in 0..self.players.len() {
            let p = &self.players[index];
            if p.creature == 0 && self.tick >= p.respawn_tick {
                self.spawn_player_creature(index);
            }
        }
    }

    fn steer(&mut self) {
        for c in &mut self.creatures {
            if let Some(owner) = c.owner {
                if let Some(i) = find(&self.players, owner, |p| p.id) {
                    let wish = self.players[i].wish;
                    let len = Vec2::default().dist_sq(wish).isqrt().min(127) as i32;
                    c.vel = wish.with_length(PLAYER_SPEED * len / 127);
                }
                continue;
            }
            if !(self.tick.wrapping_add(c.id)).is_multiple_of(STEER_PERIOD) {
                continue;
            }
            let target = find(&self.food, c.target, |f| f.id).or_else(|| {
                (0..self.food.len()).min_by_key(|&i| (self.food[i].pos.dist_sq(c.pos), i))
            });
            match target.map(|i| &self.food[i]) {
                Some(food) => {
                    c.target = food.id;
                    let to = Vec2 {
                        x: food.pos.x - c.pos.x,
                        y: food.pos.y - c.pos.y,
                    };
                    c.vel = to.with_length(WILD_SPEED);
                }
                None => {
                    c.target = 0;
                    c.vel = Vec2::default();
                }
            }
        }
    }

    fn eat(&mut self) {
        // Ordre des identifiants : le plus ancien mange le premier.
        for c in &mut self.creatures {
            let owner = c
                .owner
                .and_then(|owner| find(&self.players, owner, |p| p.id));
            let wanted = match owner {
                Some(i) => std::mem::take(&mut self.players[i].eat),
                None => c.target,
            };
            let Some(f) = find(&self.food, wanted, |f| f.id) else {
                continue;
            };
            if !in_reach(c.pos, self.food[f].pos) {
                continue;
            }
            let food = self.food.remove(f);
            let before = c.energy;
            c.energy = (c.energy + food.energy).min(MAX_ENERGY);
            c.target = 0;
            if let Some(i) = owner {
                self.players[i].next_eat_tick = self.tick + EAT_COOLDOWN;
                self.events.push(SimEvent::Ate {
                    player: self.players[i].id,
                    food: food.id,
                    gained: c.energy - before,
                });
            }
        }
    }

    fn move_and_spend(&mut self) {
        let max = self.size - 1;
        for c in &mut self.creatures {
            let speed = c.vel.x.abs() + c.vel.y.abs();
            c.energy -= BASE_COST + speed / MOVE_COST_DIV;
            for (pos, vel) in [(&mut c.pos.x, &mut c.vel.x), (&mut c.pos.y, &mut c.vel.y)] {
                let next = *pos + *vel;
                *pos = next.clamp(0, max);
                if *pos != next {
                    *vel = 0;
                }
            }
        }
        for p in &mut self.players {
            if let Some(i) = find(&self.creatures, p.creature, |c| c.id) {
                p.last_pos = self.creatures[i].pos;
            }
        }
    }

    fn births_and_deaths(&mut self) {
        let (tick, players, events) = (self.tick, &mut self.players, &mut self.events);
        self.creatures.retain(|c| {
            if c.energy > 0 {
                return true;
            }
            if let Some(p) = players.iter_mut().find(|p| p.creature == c.id) {
                p.creature = 0;
                p.wish = Vec2::default();
                p.eat = 0;
                p.respawn_tick = tick + RESPAWN_DELAY;
                events.push(SimEvent::Died { player: p.id });
            }
            false
        });

        let mut wild = self.creatures.iter().filter(|c| c.owner.is_none()).count() as u32;
        let max = self.config.wild.saturating_mul(2);
        let mut births = Vec::new();
        for c in &mut self.creatures {
            if c.owner.is_none() && c.energy >= BIRTH_ENERGY && wild < max {
                c.energy /= 2;
                births.push((c.pos, c.energy));
                wild += 1;
            }
        }
        for (pos, energy) in births {
            self.spawn_creature(None, pos, energy);
        }
        // Immigration : évite l'extinction dans ce monde minimal.
        if wild < self.config.wild / 2 {
            self.spawn_wild();
        }
    }

    fn spawn_player_creature(&mut self, index: usize) {
        let pos = self.random_pos();
        let player = self.players[index].id;
        let creature = self.spawn_creature(Some(player), pos, START_ENERGY);
        self.players[index].creature = creature;
        self.players[index].last_pos = pos;
        self.events.push(SimEvent::Spawned { player, creature });
    }

    fn spawn_wild(&mut self) {
        let pos = self.random_pos();
        let energy = self.rng.range(START_ENERGY / 2, START_ENERGY);
        self.spawn_creature(None, pos, energy);
    }

    fn spawn_creature(&mut self, owner: Option<PlayerId>, pos: Vec2, energy: i32) -> u32 {
        let id = self.take_id();
        self.creatures.push(Creature {
            id,
            owner,
            pos,
            vel: Vec2::default(),
            energy,
            target: 0,
        });
        id
    }

    fn spawn_food(&mut self) {
        let pos = self.random_pos();
        let id = self.take_id();
        self.food.push(Food {
            id,
            pos,
            energy: FOOD_ENERGY,
        });
    }

    /// Identifiants toujours croissants : un `push` garde les listes triées.
    fn take_id(&mut self) -> u32 {
        let id = self.next_id;
        self.next_id += 1;
        id
    }

    fn random_pos(&mut self) -> Vec2 {
        Vec2 {
            x: self.rng.range(0, self.size - 1),
            y: self.rng.range(0, self.size - 1),
        }
    }
}

fn in_reach(a: Vec2, b: Vec2) -> bool {
    a.dist_sq(b) <= i64::from(EAT_RANGE) * i64::from(EAT_RANGE)
}

fn find<T, K: Ord>(sorted: &[T], key: K, by: impl Fn(&T) -> K) -> Option<usize> {
    sorted.binary_search_by_key(&key, by).ok()
}

struct Fnv(u64);

impl Fnv {
    fn new() -> Self {
        Self(0xCBF2_9CE4_8422_2325)
    }

    fn write(&mut self, value: i64) {
        for byte in value.to_le_bytes() {
            self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x0000_0100_0000_01B3);
        }
    }

    fn write_vec(&mut self, v: Vec2) {
        self.write(i64::from(v.x));
        self.write(i64::from(v.y));
    }
}
