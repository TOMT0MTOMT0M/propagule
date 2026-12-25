//! Ce qui fait la tension d'un joueur : frôler un prédateur, se diviser pour mettre ses progrès
//! à l'abri, choisir une ébauche, et reprendre une sœur après la mort.

use super::*;
use crate::draft::{self, Draft};
use crate::rules::{
    drafts_for, drains_to_sister, graze_reward, size_refusal, MealRefusal, GRAZE_MEMORY,
    PHASE_GOAL_TIER, SURPLUS_SHARE,
};

/// Rencontre en cours avec un prédateur tout proche.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Brush {
    pub hunter: u32,
    /// Les membranes se sont touchées ; signalé une fois par rencontre.
    pub touched: bool,
}

/// `a` et `b` sont du même joueur (sa cellule ou une sœur), ou d'une même petite espèce (celles
/// qui ont une place) : elles ne se mangent pas.
pub(crate) fn kin(a: &Cell, b: &Cell) -> bool {
    let family = |c: &Cell| c.owner.or(c.sister_of);
    let flock = a.place.is_some() && b.place.is_some() && a.species == b.species;
    flock || family(a).is_some() && family(a) == family(b)
}

/// `eater` peut manger `prey`, sans tenir compte du répit de naissance. `window` : une proie
/// trop petite échappe à la bouche.
pub(crate) fn hunts(window: bool, eater: &Cell, prey: &Cell) -> bool {
    size_refusal(window, eater.body.radius, prey.body.radius).is_none() && !kin(eater, prey)
}

/// Un palier gagné non transmis, et au moins la moitié du suivant.
pub(super) fn is_surplus(lineage_tier: u8, cell: &Cell) -> bool {
    cell.tier > lineage_tier
        && (cell.tier > lineage_tier + 1 || cell.growth >= growth_needed(cell.tier) / SURPLUS_SHARE)
}

/// Distance de membrane à membrane, négative si elles se recouvrent.
fn gap(a: &Cell, b: &Cell) -> i32 {
    a.body.pos.to(b.body.pos).length() - a.body.radius - b.body.radius
}

impl World {
    /// Cellule vivante d'un joueur : rang du joueur, rang de la cellule.
    fn living(&self, id: PlayerId) -> Option<(usize, usize)> {
        let p = find(&self.players, id, |p| p.id)?;
        let c = find(&self.cells, self.players[p].cell, |c| c.id)?;
        Some((p, c))
    }

    /// Pourquoi la cellule `eater` ne peut pas avaler la cellule `prey` ; `None` si elle le peut,
    /// ou si l'une des deux n'existe plus. Mêmes règles que `step`.
    pub fn meal_refusal(&self, eater: u32, prey: u32) -> Option<MealRefusal> {
        let (eater, prey) = (self.cell(eater)?, self.cell(prey)?);
        if kin(eater, prey) {
            return Some(MealRefusal::Kin);
        }
        let window = self.config.complements.mouth_window;
        size_refusal(window, eater.body.radius, prey.body.radius)
            .or((prey.shield > 0).then_some(MealRefusal::Shielded))
    }

    /// Ébauches que donnerait une division maintenant ; 0 si elle est impossible.
    pub fn drafts_ready(&self, id: PlayerId) -> u8 {
        let Some((p, c)) = self.living(id) else {
            return 0;
        };
        let (player, cell) = (&self.players[p], &self.cells[c]);
        if !player.drafts.is_empty() || cell.tier <= player.lineage_tier {
            return 0;
        }
        drafts_for(is_surplus(player.lineage_tier, cell))
    }

    /// Le palier atteint devient celui de la lignée. Une sœur, au même corps, part avec le
    /// surcroît et une part de l'énergie ; le joueur reçoit des ébauches.
    pub(super) fn divide(&mut self, id: PlayerId) -> Result<(), RejectReason> {
        let count = usize::from(self.drafts_ready(id));
        let (p, c) = self.living(id).ok_or(RejectReason::NotReady)?;
        if count == 0 {
            return Err(RejectReason::NotReady);
        }
        let parent = &mut self.cells[c];
        parent.growth = 0;
        parent.energy -= drains_to_sister(parent.energy);
        let (species, tier, body) = (parent.species, parent.tier, parent.body);
        // Elle se détache derrière, et part dans l'autre sens.
        let behind = body.forward().with_length(2 * body.radius);
        let at = Vec2 {
            x: (body.pos.x - behind.x).clamp(0, self.size - 1),
            y: (body.pos.y - behind.y).clamp(0, self.size - 1),
        };
        let sister = self.spawn_cell(None, species, tier, at);
        if let Some(s) = self.cells.last_mut() {
            s.sister_of = Some(id);
            s.body.radius = body.radius;
            s.body.heading = body.heading.wrapping_add(1 << 31);
        }

        let mut drafts = draft::variants(&self.species[usize::from(species)].recipe);
        if self.config.complements.lived_drafts {
            self.keep_lived(p, &mut drafts, count);
        }
        while drafts.len() > count {
            let out = self.rng.below(drafts.len() as u32) as usize;
            drafts.remove(out);
        }
        self.players[p].lineage_tier = tier;
        self.players[p].experience = Experience::default();
        self.players[p].report.divisions += 1;
        if tier >= PHASE_GOAL_TIER {
            self.players[p].completed.get_or_insert(self.tick);
        }
        self.players[p].drafts.clone_from(&drafts);
        self.events.push(SimEvent::Divided {
            player: id,
            sister,
            tier,
            pos: body.pos,
        });
        if !drafts.is_empty() {
            self.events.push(SimEvent::Offered { player: id, drafts });
        }
        Ok(())
    }

    /// Le corps du joueur prend la forme de l'ébauche ; les autres se résorbent.
    pub(super) fn choose(&mut self, id: PlayerId, index: u8) -> Result<(), RejectReason> {
        let p = find(&self.players, id, |p| p.id).ok_or(RejectReason::UnknownPlayer)?;
        if self.players[p].drafts.is_empty() {
            return Err(RejectReason::NotReady);
        }
        let draft = self.players[p].drafts.get(usize::from(index));
        let draft = draft.cloned().ok_or(RejectReason::OutOfBounds)?;
        self.players[p].drafts.clear();
        self.players[p].report.organelles.push(draft.kind);
        // Plus de numéro libre (255 formes dans une partie) : le corps ne change pas.
        if let Some(species) = self.species_of(&draft.recipe) {
            self.players[p].species = species;
            if let Some((_, c)) = self.living(id) {
                self.cells[c].species = species;
                let capacity = self.energy_capacity(&self.cells[c]);
                self.cells[c].energy = self.cells[c].energy.min(capacity);
            }
        }
        self.events.push(SimEvent::Drafted {
            player: id,
            kind: draft.kind,
        });
        Ok(())
    }

    /// Numéro de l'espèce de joueur qui a cette recette, ajoutée au besoin.
    fn species_of(&mut self, recipe: &CellRecipe) -> Option<u8> {
        let known = (0..self.species.len())
            .find(|s| self.wild_index(*s as u8).is_none() && self.species[*s].recipe == *recipe);
        if let Some(species) = known {
            return Some(species as u8);
        }
        let species = u8::try_from(self.species.len()).ok()?;
        self.species.push(Species {
            recipe: recipe.clone(),
            stats: CellStats::of(recipe),
        });
        Some(species)
    }

    /// Passer tout près d'un prédateur puis s'en éloigner rend de l'énergie, une fois par
    /// minute et par prédateur.
    pub(super) fn graze(&mut self, grid: &Grid) {
        for p in 0..self.players.len() {
            let tick = self.tick;
            self.players[p].grazed.retain(|(_, until)| *until > tick);
            let Some(c) = find(&self.cells, self.players[p].cell, |c| c.id) else {
                continue;
            };
            let me = &self.cells[c];
            let (player, pos, radius) = (self.players[p].id, me.body.pos, me.body.radius);
            if me.shield > 0 {
                self.players[p].brush = None;
                continue;
            }
            let window = self.config.complements.mouth_window;
            let Some(brush) = self.players[p].brush else {
                let reach = radius / 3;
                let close = grid
                    .near(pos, radius + reach + tier_radius(MAX_TIER))
                    .filter(|&j| hunts(window, &self.cells[j], me))
                    .map(|j| (gap(me, &self.cells[j]), self.cells[j].id))
                    .filter(|(gap, _)| *gap <= reach);
                self.players[p].brush = close.min().map(|(_, hunter)| Brush {
                    hunter,
                    touched: false,
                });
                continue;
            };
            let hunter = find(&self.cells, brush.hunter, |c| c.id).map(|h| &self.cells[h]);
            let Some(hunter) = hunter.filter(|h| hunts(window, h, me)) else {
                self.players[p].brush = None;
                continue;
            };
            let (gap, by) = (gap(me, hunter), hunter.species);
            let hunter = brush.hunter;
            if gap <= 0 && !brush.touched {
                self.players[p].brush = Some(Brush {
                    touched: true,
                    ..brush
                });
                self.events.push(SimEvent::Touched {
                    player,
                    hunter,
                    by,
                    pos,
                });
                self.players[p].experience.touched += 1;
                self.players[p].report.touched += 1;
                if self.config.complements.touch_damage {
                    let loss = touch_cost(self.energy_capacity(&self.cells[c]));
                    self.cells[c].energy = (self.cells[c].energy - loss).max(0);
                }
            } else if gap > radius {
                self.players[p].brush = None;
                self.players[p].experience.grazed += 1;
                self.players[p].report.grazed += 1;
                if self.players[p].grazed.iter().any(|(id, _)| *id == hunter) {
                    continue;
                }
                self.players[p].grazed.push((hunter, tick + GRAZE_MEMORY));
                let capacity = self.energy_capacity(me);
                let gained = graze_reward(capacity).min(capacity - me.energy).max(0);
                self.cells[c].energy += gained;
                self.events.push(SimEvent::Grazed {
                    player,
                    hunter,
                    gained,
                    pos,
                });
            }
        }
    }

    /// Change le palier d'un joueur sans jouer. Pour les captures et les tests, jamais pour une
    /// partie : le palier de la lignée ne bouge pas, une division devient donc possible.
    pub fn force_tier(&mut self, id: PlayerId, tier: u8) {
        let Some((p, c)) = self.living(id) else {
            return;
        };
        let tier = tier.min(MAX_TIER);
        let cell = &mut self.cells[c];
        let grew = tier > cell.tier;
        (cell.tier, cell.growth, cell.body.radius) = (tier, 0, tier_radius(tier));
        let pos = cell.body.pos;
        self.cells[c].energy = self.energy_capacity(&self.cells[c]) / 2;
        self.players[p].tier = tier;
        if grew {
            let player = id;
            self.events.push(SimEvent::TierUp { player, tier, pos });
        }
    }
}

/// Écrit les ébauches en attente dans l'empreinte du monde.
pub(super) fn hash_drafts(h: &mut Fnv, drafts: &[Draft]) {
    h.write(drafts.len() as i64);
    for d in drafts {
        h.write(d.kind as i64);
        encode(&d.recipe).iter().for_each(|b| h.byte(*b));
    }
}
