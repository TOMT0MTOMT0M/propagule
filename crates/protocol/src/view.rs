use crate::wire::{DecodeError, Reader, Writer};

/// Plafond d'entités dans une zone d'intérêt.
pub const MAX_ENTITIES: usize = 4096;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EntityKind {
    Creature,
    Food,
}

/// Ce qu'un client voit d'une entité.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct EntityState {
    pub id: u32,
    pub kind: EntityKind,
    /// Joueur propriétaire, 0 si aucun.
    pub owner: u8,
    pub x: i32,
    pub y: i32,
    /// Vitesse en unités par pas.
    pub vx: i32,
    pub vy: i32,
    /// Énergie grossière, 0 à 15. L'énergie exacte n'est envoyée qu'au
    /// propriétaire (`SelfState`).
    pub energy: u8,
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
            write(u32::from_le_bytes([e.kind as u8, e.owner, e.energy, 0]));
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
const ENERGY: u8 = 8;
const FOOD: u8 = 16;

/// Écart d'une entité avec sa prédiction. Pour une entité nouvelle, l'écart est
/// pris contre zéro et `kind`/`owner` sont significatifs.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct EntityDelta {
    pub id: u32,
    pub new: Option<(EntityKind, u8)>,
    pub pos: Option<(i32, i32)>,
    pub vel: Option<(i32, i32)>,
    pub energy: Option<u8>,
}

fn predict(base: &EntityState, ticks: u32) -> EntityState {
    let ticks = ticks as i32;
    EntityState {
        x: base.x.wrapping_add(base.vx.wrapping_mul(ticks)),
        y: base.y.wrapping_add(base.vy.wrapping_mul(ticks)),
        ..*base
    }
}

fn blank(id: u32, kind: EntityKind, owner: u8) -> EntityState {
    EntityState {
        id,
        kind,
        owner,
        x: 0,
        y: 0,
        vx: 0,
        vy: 0,
        energy: 0,
    }
}

impl EntityDelta {
    /// `None` si la prédiction du client est déjà exacte.
    pub(crate) fn between(
        base: Option<&EntityState>,
        ticks: u32,
        now: &EntityState,
    ) -> Option<Self> {
        // Un identifiant ne change jamais de nature ni de propriétaire ; si cela
        // arrivait, l'entité est renvoyée entière.
        let base = base.filter(|b| b.kind == now.kind && b.owner == now.owner);
        let from = base.map_or(blank(now.id, now.kind, now.owner), |b| predict(b, ticks));
        let pair = |ax: i32, ay: i32, bx: i32, by: i32| {
            (ax != bx || ay != by).then(|| (bx.wrapping_sub(ax), by.wrapping_sub(ay)))
        };
        let delta = Self {
            id: now.id,
            new: base.is_none().then_some((now.kind, now.owner)),
            pos: pair(from.x, from.y, now.x, now.y),
            vel: pair(from.vx, from.vy, now.vx, now.vy),
            energy: (from.energy != now.energy).then_some(now.energy),
        };
        (delta.new.is_some()
            || delta.pos.is_some()
            || delta.vel.is_some()
            || delta.energy.is_some())
        .then_some(delta)
    }

    fn apply_to(&self, from: EntityState) -> EntityState {
        let (dx, dy) = self.pos.unwrap_or_default();
        let (dvx, dvy) = self.vel.unwrap_or_default();
        EntityState {
            x: from.x.wrapping_add(dx),
            y: from.y.wrapping_add(dy),
            vx: from.vx.wrapping_add(dvx),
            vy: from.vy.wrapping_add(dvy),
            energy: self.energy.unwrap_or(from.energy),
            ..from
        }
    }

    pub(crate) fn write(&self, w: &mut Writer) {
        let mut mask = 0;
        if let Some((kind, _)) = self.new {
            mask |= NEW;
            if kind == EntityKind::Food {
                mask |= FOOD;
            }
        }
        for (present, bit) in [
            (self.pos.is_some(), POS),
            (self.vel.is_some(), VEL),
            (self.energy.is_some(), ENERGY),
        ] {
            if present {
                mask |= bit;
            }
        }
        w.u8(mask);
        if let Some((EntityKind::Creature, owner)) = self.new {
            w.u8(owner);
        }
        for (x, y) in [self.pos, self.vel].into_iter().flatten() {
            w.var_signed(x);
            w.var_signed(y);
        }
        if let Some(energy) = self.energy {
            w.u8(energy);
        }
    }

    pub(crate) fn read(id: u32, r: &mut Reader) -> Result<Self, DecodeError> {
        let mask = r.u8()?;
        if mask == 0 || mask >= 32 || (mask & FOOD != 0 && mask & NEW == 0) {
            return Err(DecodeError::Invalid("entity mask"));
        }
        let new = match (mask & NEW != 0, mask & FOOD != 0) {
            (false, _) => None,
            (true, true) => Some((EntityKind::Food, 0)),
            (true, false) => Some((EntityKind::Creature, r.u8()?)),
        };
        let mut pair = |bit: u8| -> Result<_, DecodeError> {
            if mask & bit == 0 {
                return Ok(None);
            }
            Ok(Some((r.var_signed()?, r.var_signed()?)))
        };
        let pos = pair(POS)?;
        let vel = pair(VEL)?;
        let energy = if mask & ENERGY != 0 {
            let e = r.u8()?;
            if e > 15 {
                return Err(DecodeError::Invalid("energy"));
            }
            Some(e)
        } else {
            None
        };
        Ok(Self {
            id,
            new,
            pos,
            vel,
            energy,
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
            let (kind, owner) = d.new?;
            entities.push(d.apply_to(blank(d.id, kind, owner)));
        }
        let gone = removed.next_if(|&&id| id == old.id).is_some();
        let delta = changed.next_if(|d| d.id == old.id);
        match (gone, delta) {
            (true, None) => {}
            (true, Some(_)) => return None,
            (false, None) => entities.push(predict(old, ticks)),
            (false, Some(d)) => entities.push(d.apply_to(match d.new {
                Some((kind, owner)) => blank(d.id, kind, owner),
                None => predict(old, ticks),
            })),
        }
    }
    for d in changed {
        let (kind, owner) = d.new?;
        entities.push(d.apply_to(blank(d.id, kind, owner)));
    }
    (removed.next().is_none() && entities.len() <= MAX_ENTITIES).then_some(View { tick, entities })
}
