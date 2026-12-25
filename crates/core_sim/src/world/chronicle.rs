//! Lectures pour l'affichage et petites règles de la spec 009.

use super::*;
use crate::rules::PHASE_GOAL_TIER;

/// Tirage à part : le flux principal n'est pas dérangé.
const TEMPERAMENT_SALT: u64 = 0x5445_4D50_4552_414D;
/// Découpage du monde pour les zones habitées du classement.
const ZONES: i32 = 4;

/// Un caractère par numéro d'espèce ; le 0, forme des joueurs, reste ordinaire.
pub(super) fn draw_temperaments(seed: u64, wild: usize) -> Vec<Manner> {
    use Temperament::{Ambusher, Gregarious, Opportunist, Shy};
    let mut rng = Rng::new(seed ^ TEMPERAMENT_SALT);
    let (mut drawn, mut bag) = (vec![Manner::default()], Vec::new());
    for _ in 0..wild {
        if bag.is_empty() {
            bag = vec![Shy, Opportunist, Ambusher, Gregarious];
        }
        let out = rng.below(bag.len() as u32) as usize;
        drawn.push(bag.remove(out).into());
    }
    drawn
}

impl World {
    pub fn temperament(&self, species: u8) -> Temperament {
        self.manner(species).temperament
    }

    pub(super) fn manner(&self, species: u8) -> Manner {
        let known = self.manners.get(usize::from(species));
        known.copied().unwrap_or_default()
    }

    /// Le joueur porte un surcroît.
    pub fn surplus(&self, id: PlayerId) -> bool {
        let Some(p) = self.player(id) else {
            return false;
        };
        self.cell(p.cell)
            .is_some_and(|c| is_surplus(p.lineage_tier, c))
    }

    pub fn experience(&self, id: PlayerId) -> Option<Experience> {
        self.player(id).map(|p| p.experience)
    }

    /// Le quatrième palier est transmis à la lignée.
    pub fn phase_complete(&self, id: PlayerId) -> bool {
        self.player(id)
            .is_some_and(|p| p.lineage_tier >= PHASE_GOAL_TIER)
    }

    pub fn report(&self, id: PlayerId) -> Option<Report> {
        self.player(id).map(|p| Report {
            ticks: p.completed.unwrap_or(self.tick) - p.joined,
            ..p.report.clone()
        })
    }

    /// Points sur 100, du premier au dernier : descendance vivante (40), zones habitées (30),
    /// diversité des formes (30). Pour les lignées rivales.
    pub fn ranking(&self) -> Vec<(PlayerId, u32)> {
        let zone = |at: i32| (i64::from(at) * i64::from(ZONES) / i64::from(self.size)) as i32;
        let measures: Vec<(PlayerId, [usize; 3])> = self
            .players
            .iter()
            .map(|p| {
                let (mut alive, mut zones, mut forms) = (0, Vec::new(), Vec::new());
                let family = |c: &&Cell| c.owner.or(c.sister_of) == Some(p.id);
                for c in self.cells.iter().filter(family) {
                    alive += 1;
                    zones.push((zone(c.body.pos.x), zone(c.body.pos.y)));
                    forms.push(c.species);
                }
                zones.sort_unstable();
                zones.dedup();
                forms.sort_unstable();
                forms.dedup();
                (p.id, [alive, zones.len(), forms.len()])
            })
            .collect();
        let best = |k: usize| measures.iter().map(|m| m.1[k]).max().unwrap_or(0).max(1);
        let mut ranking: Vec<(PlayerId, u32)> = measures
            .iter()
            .map(|(id, m)| {
                let points = [40, 30, 30].iter().enumerate();
                let points = points.map(|(k, share)| share * m[k] / best(k));
                (*id, points.sum::<usize>() as u32)
            })
            .collect();
        ranking.sort_by_key(|&(id, points)| (std::cmp::Reverse(points), id));
        ranking
    }

    /// Cellules en surcroît, triées par identifiant.
    pub(super) fn glowing(&self) -> Vec<u32> {
        if !self.config.complements.surplus_effects {
            return Vec::new();
        }
        let mut ids: Vec<u32> = self
            .players
            .iter()
            .filter(|p| self.surplus(p.id))
            .map(|p| p.cell)
            .collect();
        ids.sort_unstable();
        ids
    }

    /// Garde `count` ébauches par tirage pondéré par le vécu, dans leur ordre d'origine.
    pub(super) fn keep_lived(&mut self, player: usize, drafts: &mut Vec<Draft>, count: usize) {
        let experience = self.players[player].experience;
        let mut left: Vec<usize> = (0..drafts.len()).collect();
        let mut kept = vec![false; drafts.len()];
        for _ in 0..count.min(drafts.len()) {
            let weight = |i: usize| experience.weight(drafts[i].kind);
            let total = left.iter().map(|&i| weight(i)).sum();
            let mut roll = self.rng.below(total);
            let mut at = 0;
            while roll >= weight(left[at]) {
                roll -= weight(left[at]);
                at += 1;
            }
            kept[left.remove(at)] = true;
        }
        let mut kept = kept.iter();
        drafts.retain(|_| kept.next() == Some(&true));
    }

    /// Par espèce sauvage, places d'aînée encore libres (`WorldConfig::elders`).
    pub(super) fn elder_places(&self) -> Vec<u32> {
        let quota = |w| self.config.elders.get(w).copied().flatten();
        let wild = self.config.wild.iter().enumerate();
        let mut places: Vec<u32> = wild.map(|(w, _)| quota(w).unwrap_or(u32::MAX)).collect();
        for c in &self.cells {
            if let Some(w) = self.wild_index(c.species) {
                let grown = c.tier > self.config.wild[w].tier;
                places[w] = places[w].saturating_sub(grown.into());
            }
        }
        places
    }

    /// Au départ, les premières cellules de chaque espèce prennent ses places d'aînée.
    pub(super) fn raise_elders(&mut self) {
        let wild = self.config.wild.iter().zip(&self.config.elders);
        for (species, (wild, elders)) in (1..).zip(wild) {
            let stats = &self.species[usize::from(species)].stats;
            let own = self.cells.iter_mut().filter(|c| c.species == species);
            for c in own.take(elders.unwrap_or(0) as usize) {
                c.tier = (wild.tier + 1).min(MAX_TIER);
                c.body.radius = tier_radius(c.tier);
                c.energy = energy_capacity(stats, c.body.radius) / 2;
            }
        }
    }

    pub(super) fn food_target(&self) -> u32 {
        (u64::from(self.config.food) * self.config.site.richness as u64 / 100) as u32
    }

    /// `cell` pourrait manger un joueur de ce rayon né en `pos`, et en est trop proche.
    pub(super) fn threatens(&self, cell: &Cell, pos: Vec2, radius: i32) -> bool {
        let gap = pos.to(cell.body.pos).length() - radius - cell.body.radius;
        let window = self.config.complements.mouth_window;
        gap <= SAFE_GAP
            && can_eat(cell.body.radius, radius)
            && !(window && too_small(cell.body.radius, radius))
    }

    /// Entre dans l'empreinte seulement si un complément ou un site est actif : sans eux, les
    /// parties gardent l'empreinte d'avant.
    pub(super) fn hash_complements(&self, h: &mut Fnv) {
        let (rules, site) = (self.config.complements, self.config.site);
        if rules == Complements::default() && site == SiteModifiers::default() {
            return;
        }
        for flag in [
            rules.mouth_window,
            rules.touch_damage,
            rules.surplus_effects,
            rules.temperaments,
            rules.lived_drafts,
        ] {
            h.write(i64::from(flag));
        }
        for v in [site.temperature, site.light, site.richness] {
            h.write(i64::from(v));
        }
        h.write_vec(site.current);
        for m in &self.manners {
            h.byte(m.temperament as u8);
        }
        if !self.config.manners.is_empty() {
            for m in &self.manners {
                for v in [m.vigilance, m.reach, m.pace] {
                    h.write(i64::from(v));
                }
            }
        }
        for p in &self.players {
            let e = p.experience;
            for v in [e.meals, e.prey, e.grazed, e.touched, e.famine] {
                h.write(i64::from(v));
            }
        }
    }
}
