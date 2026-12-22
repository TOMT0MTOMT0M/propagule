use crate::wire::{DecodeError, Reader, Writer};

/// Plafond d'entités dans une zone d'intérêt.
pub const MAX_ENTITIES: usize = 4096;

/// Unités du protocole par micromètre : l'affichage n'a pas besoin de plus fin.
pub const WIRE_UNITS_PER_UM: i32 = 16;
/// Pas de cap par tour (environ 0,35°).
pub const HEADING_STEPS: u16 = 1024;
const HEADING_HALF: i32 = HEADING_STEPS as i32 / 2;
const MAX_WIRE_TIER: u8 = 15;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EntityKind {
    Cell,
    Food,
}

/// Ce qui ne change jamais pour un identifiant donné.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Identity {
    pub kind: EntityKind,
    /// Joueur propriétaire, 0 si aucun.
    pub owner: u8,
    /// Espèce d'une cellule, sorte d'une nourriture.
    pub species: u8,
}

impl Identity {
    pub const fn food(sort: u8) -> Self {
        Self {
            kind: EntityKind::Food,
            owner: 0,
            species: sort,
        }
    }
}

/// Ce qu'un client voit d'une entité. Longueurs en 16e de micromètre. Une nourriture n'a que
/// son identité et sa position.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct EntityState {
    pub id: u32,
    pub identity: Identity,
    pub x: i32,
    pub y: i32,
    /// Vitesse par pas de simulation.
    pub vx: i32,
    pub vy: i32,
    /// Cap, de +X vers +Y, dans `0..HEADING_STEPS`.
    pub heading: u16,
    /// Palier de taille, 0 à 15.
    pub tier: u8,
    pub radius: u16,
}

impl EntityState {
    /// Entité à l'origine, immobile et sans taille.
    pub fn blank(id: u32, identity: Identity) -> Self {
        Self {
            id,
            identity,
            x: 0,
            y: 0,
            vx: 0,
            vy: 0,
            heading: 0,
            tier: 0,
            radius: 0,
        }
    }
}

/// Contenu d'une zone d'intérêt à un pas donné, trié par identifiant.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct View {
    pub tick: u32,
    pub entities: Vec<EntityState>,
}

impl View {
    pub fn get(&self, id: u32) -> Option<&EntityState> {
        self.entities
            .binary_search_by_key(&id, |e| e.id)
            .ok()
            .map(|i| &self.entities[i])
    }

    /// Empreinte FNV-1a 64 du pas et de toutes les entités.
    pub fn hash(&self) -> u64 {
        let mut hash = 0xCBF2_9CE4_8422_2325u64;
        let mut write = |v: u32| {
            for byte in v.to_le_bytes() {
                hash = (hash ^ u64::from(byte)).wrapping_mul(0x0000_0100_0000_01B3);
            }
        };
        write(self.tick);
        for e in &self.entities {
            write(e.id);
            let Identity {
                kind,
                owner,
                species,
            } = e.identity;
            write(u32::from_le_bytes([kind as u8, owner, species, e.tier]));
            write(u32::from(e.heading) << 16 | u32::from(e.radius));
            for v in [e.x, e.y, e.vx, e.vy] {
                write(v as u32);
            }
        }
        hash
    }

    /// Empreinte repliée sur 32 bits, jointe à chaque instantané.
    pub fn checksum(&self) -> u32 {
        let h = self.hash();
        (h ^ (h >> 32)) as u32
    }
}

const NEW: u8 = 1;
const POS: u8 = 2;
const VEL: u8 = 4;
const HEADING: u8 = 8;
const SIZE: u8 = 16;
const FOOD: u8 = 32;

/// Écart d'une entité avec sa prédiction. Pour une entité nouvelle, l'écart est
/// pris contre une entité vide de cette identité.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct EntityDelta {
    pub id: u32,
    pub new: Option<Identity>,
    pub pos: Option<(i32, i32)>,
    pub vel: Option<(i32, i32)>,
    /// Rotation la plus courte, dans `-HEADING_STEPS / 2..HEADING_STEPS / 2`.
    pub heading: Option<i32>,
    /// Palier et rayon, en valeur absolue.
    pub size: Option<(u8, u16)>,
}

fn predict(base: &EntityState, ticks: u32) -> EntityState {
    let ticks = ticks as i32;
    EntityState {
        x: base.x.wrapping_add(base.vx.wrapping_mul(ticks)),
        y: base.y.wrapping_add(base.vy.wrapping_mul(ticks)),
        ..*base
    }
}

impl EntityDelta {
    /// `None` si la prédiction du client est déjà exacte.
    pub(crate) fn between(
        base: Option<&EntityState>,
        ticks: u32,
        now: &EntityState,
    ) -> Option<Self> {
        // Un identifiant ne change jamais d'identité ; si cela arrivait, l'entité est renvoyée
        // entière.
        let base = base.filter(|b| b.identity == now.identity);
        let from = base.map_or(EntityState::blank(now.id, now.identity), |b| {
            predict(b, ticks)
        });
        let pair = |ax: i32, ay: i32, bx: i32, by: i32| {
            (ax != bx || ay != by).then(|| (bx.wrapping_sub(ax), by.wrapping_sub(ay)))
        };
        let turn = i32::from(now.heading) - i32::from(from.heading);
        let turn = (turn + HEADING_HALF).rem_euclid(HEADING_HALF * 2) - HEADING_HALF;
        let size = (now.tier, now.radius);
        let delta = Self {
            id: now.id,
            new: base.is_none().then_some(now.identity),
            pos: pair(from.x, from.y, now.x, now.y),
            vel: pair(from.vx, from.vy, now.vx, now.vy),
            heading: (turn != 0).then_some(turn),
            size: (size != (from.tier, from.radius)).then_some(size),
        };
        (delta.mask() != 0).then_some(delta)
    }

    fn apply_to(&self, from: EntityState) -> EntityState {
        let (dx, dy) = self.pos.unwrap_or_default();
        let (dvx, dvy) = self.vel.unwrap_or_default();
        let heading = i32::from(from.heading) + self.heading.unwrap_or(0);
        let (tier, radius) = self.size.unwrap_or((from.tier, from.radius));
        EntityState {
            x: from.x.wrapping_add(dx),
            y: from.y.wrapping_add(dy),
            vx: from.vx.wrapping_add(dvx),
            vy: from.vy.wrapping_add(dvy),
            heading: heading.rem_euclid(HEADING_HALF * 2) as u16,
            tier,
            radius,
            ..from
        }
    }

    fn mask(&self) -> u8 {
        let is_food = self.new.is_some_and(|i| i.kind == EntityKind::Food);
        [
            (self.new.is_some(), NEW),
            (self.pos.is_some(), POS),
            (self.vel.is_some(), VEL),
            (self.heading.is_some(), HEADING),
            (self.size.is_some(), SIZE),
            (is_food, FOOD),
        ]
        .into_iter()
        .filter(|(present, _)| *present)
        .map(|(_, bit)| bit)
        .sum()
    }

    pub(crate) fn write(&self, w: &mut Writer) {
        w.u8(self.mask());
        if let Some(identity) = self.new {
            if identity.kind == EntityKind::Cell {
                w.u8(identity.owner);
            }
            w.u8(identity.species);
        }
        for (x, y) in [self.pos, self.vel].into_iter().flatten() {
            w.var_signed(x);
            w.var_signed(y);
        }
        if let Some(turn) = self.heading {
            w.var_signed(turn);
        }
        if let Some((tier, radius)) = self.size {
            debug_assert!(tier <= MAX_WIRE_TIER);
            w.u8(tier);
            w.var(u32::from(radius));
        }
    }

    pub(crate) fn read(id: u32, r: &mut Reader) -> Result<Self, DecodeError> {
        let mask = r.u8()?;
        let known = NEW | POS | VEL | HEADING | SIZE | FOOD;
        // Une nourriture est toujours nouvelle et n'a qu'une position.
        let bad_food = mask & FOOD != 0 && mask & !(FOOD | POS) != NEW;
        if mask == 0 || mask & !known != 0 || bad_food {
            return Err(DecodeError::Invalid("entity mask"));
        }
        let new = match (mask & NEW != 0, mask & FOOD != 0) {
            (false, _) => None,
            (true, true) => Some(Identity::food(r.u8()?)),
            (true, false) => Some(Identity {
                kind: EntityKind::Cell,
                owner: r.u8()?,
                species: r.u8()?,
            }),
        };
        let mut pair = |bit: u8| -> Result<_, DecodeError> {
            if mask & bit == 0 {
                return Ok(None);
            }
            Ok(Some((r.var_signed()?, r.var_signed()?)))
        };
        let pos = pair(POS)?;
        let vel = pair(VEL)?;
        let heading = if mask & HEADING != 0 {
            let turn = r.var_signed()?;
            if !(-HEADING_HALF..HEADING_HALF).contains(&turn) {
                return Err(DecodeError::Invalid("heading"));
            }
            Some(turn)
        } else {
            None
        };
        let size = if mask & SIZE != 0 {
            let tier = r.u8()?;
            let radius = u16::try_from(r.var()?).map_err(|_| DecodeError::Invalid("radius"))?;
            if tier > MAX_WIRE_TIER {
                return Err(DecodeError::Invalid("tier"));
            }
            Some((tier, radius))
        } else {
            None
        };
        Ok(Self {
            id,
            new,
            pos,
            vel,
            heading,
            size,
        })
    }
}

/// Reconstruit une vue. `None` si le delta ne correspond pas à la base.
pub(crate) fn rebuild(
    base: &View,
    tick: u32,
    removed: &[u32],
    changed: &[EntityDelta],
) -> Option<View> {
    let ticks = tick.wrapping_sub(base.tick);
    let mut entities = Vec::with_capacity(base.entities.len() + changed.len());
    let mut removed = removed.iter().peekable();
    let mut changed = changed.iter().peekable();
    for old in &base.entities {
        while let Some(d) = changed.next_if(|d| d.id < old.id) {
            entities.push(d.apply_to(EntityState::blank(d.id, d.new?)));
        }
        let gone = removed.next_if(|&&id| id == old.id).is_some();
        let delta = changed.next_if(|d| d.id == old.id);
        match (gone, delta) {
            (true, None) => {}
            (true, Some(_)) => return None,
            (false, None) => entities.push(predict(old, ticks)),
            (false, Some(d)) => entities.push(d.apply_to(match d.new {
                Some(identity) => EntityState::blank(d.id, identity),
                None => predict(old, ticks),
            })),
        }
    }
    for d in changed {
        entities.push(d.apply_to(EntityState::blank(d.id, d.new?)));
    }
    (removed.next().is_none() && entities.len() <= MAX_ENTITIES).then_some(View { tick, entities })
}
