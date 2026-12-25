//! Lectures pour l'affichage et petites règles de la spec 009.

use super::*;
use crate::behavior::Post;
use crate::rules::{size_refusal, PHASE_GOAL_TIER};
use crate::Grouping;

/// Tirage à part : le flux principal n'est pas dérangé.
const TEMPERAMENT_SALT: u64 = 0x5445_4D50_4552_414D;
/// Une remplaçante naît dans son groupe si aucun chasseur n'est à cette distance, de membrane à
/// membrane : de quoi le remarquer et fuir.
const NEWBORN_GAP: i32 = 80 * UNITS_PER_UM;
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

    /// Places tenues dans les groupes : (espèce, place, rang de la cellule), trié.
    pub(super) fn places(&self) -> Vec<(u8, u32, usize)> {
        let cells = self.cells.iter().enumerate();
        let mut places: Vec<_> = cells
            .filter_map(|(i, c)| Some((c.species, c.place?, i)))
            .collect();
        places.sort_unstable();
        places
    }

    /// Celle que suit la place `place` : la vivante juste devant dans une file, la première
    /// vivante du groupe ailleurs. `None` pour une meneuse.
    fn guide(&self, species: u8, place: u32, places: &[(u8, u32, usize)]) -> Option<&Cell> {
        let grouping = self.manner(species).grouping;
        let first = place - place % grouping.size();
        let from = places.partition_point(|&(s, p, _)| (s, p) < (species, first));
        let to = places.partition_point(|&(s, p, _)| (s, p) < (species, place));
        let ahead = &places[from..to];
        let guide = if grouping.chained() {
            ahead.last()
        } else {
            ahead.first()
        };
        guide.map(|&(_, _, i)| &self.cells[i])
    }

    /// Poste d'une cellule dans son groupe, et l'intention de celle qu'elle suit.
    pub(super) fn post(&self, cell: &Cell, places: &[(u8, u32, usize)]) -> Option<Post> {
        let place = cell.place?;
        let guide = self.guide(cell.species, place, places)?;
        let grouping = self.manner(cell.species).grouping;
        let reach = cell.body.radius + guide.body.radius;
        let post = grouping.post(place % grouping.size(), &guide.body, reach);
        Some(Post {
            at: post,
            guide: guide.body.pos,
            wish: guide.wish,
        })
    }

    /// Première place d'un groupe tout neuf, après tous les autres.
    pub(super) fn new_group(&self, species: u8) -> Option<u32> {
        let size = Some(self.manner(species).grouping).filter(|g| *g != Grouping::Alone)?;
        let own = self.cells.iter().filter(|c| c.species == species);
        let last = own.filter_map(|c| c.place).max();
        Some(last.map_or(0, |last| (last / size.size() + 1) * size.size()))
    }

    /// Première place libre d'une espèce qui forme des groupes, et où naître pour la tenir. Un
    /// groupe en vue d'un joueur ne se complète pas : on passe au suivant, ou on en fonde un.
    pub(super) fn free_place(&self, species: u8, radius: i32) -> (Option<u32>, Option<Vec2>) {
        let grouping = self.manner(species).grouping;
        if grouping == Grouping::Alone {
            return (None, None);
        }
        let places = self.places();
        let held = |place| {
            let at = places.binary_search_by_key(&(species, place), |&(s, p, _)| (s, p));
            at.is_ok()
        };
        for place in (0..).filter(|place| !held(*place)) {
            // Une meneuse avalée est remplacée près de son groupe, s'il en reste.
            let after = places.partition_point(|&(s, p, _)| (s, p) < (species, place));
            let after = places.get(after).filter(|&&(s, p, _)| {
                (s, p / grouping.size()) == (species, place / grouping.size())
            });
            let after = || after.map(|&(_, _, i)| &self.cells[i]);
            let Some(guide) = self.guide(species, place, &places).or_else(after) else {
                return (Some(place), None);
            };
            let reach = radius + guide.body.radius;
            let post = grouping.post(place % grouping.size(), &guide.body, reach);
            let post = Vec2 {
                x: post.x.clamp(0, self.size - 1),
                y: post.y.clamp(0, self.size - 1),
            };
            // Ni sous les yeux d'un joueur, ni sous la bouche d'un chasseur : une place reprise
            // sans fin au même endroit le nourrirait.
            let window = self.config.complements.mouth_window;
            let hunted = self.cells.iter().any(|c| {
                size_refusal(window, c.body.radius, radius).is_none()
                    && post.to(c.body.pos).length() < c.body.radius + radius + NEWBORN_GAP
            });
            if self.out_of_sight(post) && !hunted {
                return (Some(place), Some(post));
            }
        }
        (None, None)
    }

    /// Palier d'une cellule sauvage à la naissance. Quand la dernière aînée d'une espèce meurt,
    /// sa remplaçante naît aînée : grandir prend des minutes, et un palier du joueur resterait
    /// sans concurrente.
    pub(super) fn birth_tier(&self, index: usize) -> u8 {
        let tier = self.config.wild[index].tier.min(MAX_TIER);
        let quota = self.config.elders.get(index).copied().flatten();
        let grown = |c: &Cell| self.wild_index(c.species) == Some(index) && c.tier > tier;
        let missing = quota.is_some_and(|q| q > 0) && !self.cells.iter().any(grown);
        (tier + u8::from(missing)).min(MAX_TIER)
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
                for v in [m.vigilance, m.reach, m.pace, m.grouping as i32] {
                    h.write(i64::from(v));
                }
            }
            for c in &self.cells {
                h.write(c.place.map_or(-1, i64::from));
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
