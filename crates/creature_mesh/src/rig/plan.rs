//! Lecture d'un squelette : colonne, cou, tête, queue, pattes, bras, ailes. Rien n'est nommé dans
//! la recette, tout est déduit de la géométrie. Portage de `godot/locomotion/body_plan.gd`.
//!
//! Repère : +Z vers l'avant, +Y vers le haut, +X vers la gauche. L'axe Y de chaque os le suit. Le
//! corps est debout sur `y = 0` ([`Skeleton::ground_lift`] déjà ajouté).

use super::gait::Span;
use super::math::{arc, clamp, distance, flat_length, lerp, smoothstep, unit, Frame};
use super::RigError;
use crate::Skeleton;
use creature_core::{Recipe, SegmentKind, Side};
use fast_surface_nets::glam::Vec3;

#[derive(Clone, Debug)]
pub struct PlanBone {
    pub parent: Option<usize>,
    pub limb: bool,
    /// Bassin ou omoplate, soudé à la colonne.
    pub fused: bool,
    /// S'écarte de la bouche ([`crate::Bone::petal`]).
    pub petal: bool,
    /// 0 sur l'axe, 1 à gauche (+X), -1 pour la copie reflétée.
    pub side: f64,
    pub head: Vec3,
    pub tail: Vec3,
    pub radius_head: f64,
    pub radius_tail: f64,
    /// 0 rien, 1 membrane, 2 plumage, 3 palmure, 4 nageoire.
    pub veil: u8,
    pub rest: Frame,
    pub length: f64,
    pub direction: Vec3,
}

#[derive(Clone, Debug)]
pub struct Leg {
    pub bones: Vec<usize>,
    /// Os de l'axe qui porte la patte, puis bassin ou omoplate.
    pub trunk: usize,
    pub root: Option<usize>,
    pub upper: usize,
    pub lower: usize,
    /// Absent chez une patte étalée d'arthropode.
    pub metapod: Option<usize>,
    pub paw: usize,
    pub side: f64,
    pub girdle: usize,
    /// Point d'appui au repos : l'articulation des doigts.
    pub contact: Vec3,
    pub pole: Vec3,
    pub reach: f64,
    /// Portée utile : os longs presque tendus, métapode encore incliné.
    pub safe_reach: f64,
    /// Ce que l'épaule ou la hanche s'écarte de sa place de recette quand le tronc la recouvre.
    pub widen: f64,
}

/// Ce que l'omoplate glisse dans chaque sens, en hauteurs de hanche.
pub(super) const SHOULDER_SLIDE: f64 = 0.045;

impl Leg {
    /// Patte en colonne, de 0 à 1, selon la grosseur du pied rapportée à la hauteur de hanche. Un très
    /// gros animal marche presque tendu : il ne peut pas porter son poids sur des articulations
    /// pliées. Nulle, au bit près, pour toute patte ordinaire ou étalée.
    pub(super) fn columnar(&self, plan: &BodyPlan) -> f64 {
        if self.metapod.is_none() {
            return 0.0;
        }
        let stout = plan.bones[self.paw].radius_head / plan.hip_height;
        let under = f64::from(-plan.bones[self.upper].direction.y);
        smoothstep(0.095, 0.125, stout) * smoothstep(0.5, 0.75, under)
    }

    /// De la hanche à l'articulation des doigts quand la patte pousse : os longs presque tendus,
    /// canon redressé, jarret encore un peu ouvert.
    pub(super) fn stretch(&self, plan: &BodyPlan) -> f64 {
        let long = plan.bones[self.upper].length + plan.bones[self.lower].length;
        let shank = self.metapod.map_or(0.0, |i| plan.bones[i].length);
        (long * 0.955 + shank) * if shank > 0.0 { 0.985 } else { 1.0 }
    }
}

#[derive(Clone, Debug, Default)]
pub struct Wing {
    /// Bras, puis rayons du bord d'attaque vers le flanc, chacun de la racine au bout.
    pub spar: Vec<usize>,
    pub rays: Vec<Vec<usize>>,
    pub trunk: usize,
    pub side: f64,
    /// Rang d'avant en arrière : les paires battent en décalé.
    pub pair: usize,
}

#[derive(Clone, Debug)]
pub struct Girdle {
    /// Os de l'axe qui porte la paire, et point d'attache au repos.
    pub bone: usize,
    pub point: Vec3,
    /// Hauteur debout : celle de la recette, abaissée si les pattes seraient tendues.
    pub stand: f64,
    pub legs: Vec<usize>,
}

#[derive(Clone, Debug, Default)]
pub struct BodyPlan {
    pub bones: Vec<PlanBone>,
    pub trunk: Vec<usize>,
    pub neck: Vec<usize>,
    pub head: usize,
    /// Où finirait l'os de tête si sa chair finissait avec lui ([`Skeleton::muzzle`]) : le bout de cet os, ou plus
    /// loin sur un long museau. Son rayon est `radius_tail`.
    pub muzzle: Vec3,
    /// Le corps porte un vrai crâne ([`Skeleton::has_skull`]).
    pub skull: bool,
    /// Os porté et dressé qui réunit tous les yeux ([`Self::find_mast`]) : c'est lui qui regarde.
    /// Aucun : la tête.
    pub mast: Option<usize>,
    pub tail: Vec<usize>,
    pub legs: Vec<Leg>,
    pub arms: Vec<Vec<usize>>,
    pub wings: Vec<Wing>,
    pub girdles: Vec<Girdle>,
    /// Pattes articulées ([`Skeleton::shelled`]) : elles partent en éventail, l'écart des hanches ne dit
    /// rien de celui des pieds, et le corps ne galope pas.
    pub shelled: bool,
    /// Os portés, parents d'abord : ni colonne, ni membre animé, ni aile.
    pub carried: Vec<usize>,
    /// Ceux que porte une aile, posés après elle.
    pub wing_carried: Vec<usize>,
    /// Milieu des ceintures au repos : c'est lui que suit la position donnée par la simulation.
    pub center: Vec3,
    pub hip_height: f64,
    /// Un membre dont le bout descend jusque-là porte ([`Self::read_reach`]).
    reach: f64,
}

impl BodyPlan {
    pub fn read(recipe: &Recipe, skeleton: &Skeleton) -> Result<Self, RigError> {
        let lift = Vec3::new(0.0, skeleton.ground_lift(), 0.0);
        let bones = skeleton.bones.iter().map(|b| {
            let (head, tail) = (b.head + lift, b.tail + lift);
            let direction = unit(tail - head);
            let tissue = recipe.segments().get(b.source).map(|s| s.tissue);
            PlanBone {
                parent: b.parent,
                limb: b.kind == SegmentKind::Limb,
                fused: b.fused,
                petal: b.petal,
                side: match (b.kind, b.side) {
                    (SegmentKind::Axis, _) => 0.0,
                    (_, Side::Original) => 1.0,
                    (_, Side::Mirror) => -1.0,
                },
                head,
                tail,
                radius_head: f64::from(b.radius_head),
                radius_tail: f64::from(b.radius_tail),
                veil: tissue.and_then(|t| t.veil).map_or(0, |v| v.kind.code()),
                rest: Frame {
                    origin: head,
                    basis: arc(Vec3::Y, direction),
                },
                length: distance(head, tail),
                direction,
            }
        });
        let mut plan = Self {
            bones: bones.collect(),
            shelled: skeleton.shelled,
            ..Self::default()
        };
        if plan.bones.is_empty() {
            return Err(RigError::NoTrunk);
        }
        plan.read_axis();
        plan.muzzle = skeleton.muzzle().unwrap_or_default() + lift;
        plan.skull = skeleton.has_skull();
        if plan.trunk.is_empty() {
            return Err(RigError::NoTrunk);
        }
        plan.read_limbs();
        if plan.legs.is_empty() {
            return Err(RigError::NoLegs);
        }
        plan.read_carried();
        Ok(plan)
    }

    /// Os porteur de chaque œil ([`crate::coat::Eye::bone`]), que le squelette ne connaît pas :
    /// s'ils sont tous sur un même os porté et dressé, c'est un mât (`_find_mast` de
    /// `creature.gd`). À appeler avant [`super::Rig::new`].
    pub fn find_mast(&mut self, eyes: &[usize]) {
        self.mast = eyes.first().copied().filter(|bone| {
            eyes.iter().all(|eye| eye == bone)
                && self.carried.contains(bone)
                && self.bones[*bone].direction.y > 0.7
        });
    }

    /// Les os du tronc qui portent des côtes : tous, sauf les lombes, le premier, dès que le tronc en a trois.
    /// La chair de la table et les os que montre l'image s'arrêtent à la même cage : c'est d'ici qu'elle se lit.
    pub fn ribbed(&self) -> &[usize] {
        &self.trunk[usize::from(self.trunk.len() > 2)..]
    }

    fn read_axis(&mut self) {
        // La tête est le bout d'axe le plus en avant, la queue le plus en arrière.
        let (mut front, mut rear) = (0, 0);
        for (i, bone) in self.bones.iter().enumerate() {
            if !bone.limb {
                if bone.tail.z > self.bones[front].tail.z {
                    front = i;
                }
                if bone.tail.z < self.bones[rear].tail.z {
                    rear = i;
                }
            }
        }
        let spine = self.path_from_root(front);
        self.read_reach(&spine);
        let mut last_loaded = 0;
        for (i, bone) in self.bones.iter().enumerate() {
            // Ni la chair soudée ni ce que porte la tête (antennes) ne charge la colonne : le cou
            // reste un cou.
            let on_head = bone.parent == Some(front) && !self.stands(&self.chain_from(i));
            if bone.limb && !on_head && !self.is_carried_limb(i) {
                let at = spine.iter().position(|s| Some(*s) == bone.parent);
                last_loaded = last_loaded.max(at.unwrap_or(0));
            }
        }
        self.head = front;
        for (i, bone) in spine[..spine.len() - 1].iter().enumerate() {
            if i <= last_loaded {
                self.trunk.push(*bone);
            } else {
                self.neck.push(*bone);
            }
        }
        if rear != 0 {
            self.tail = self.path_from_root(rear).split_off(1);
        }
    }

    /// Le huitième de la hauteur debout, au-dessus du point le plus bas : la règle de
    /// `creature_core::stats::supports`. Ce que la queue ajoute au-dessus du corps ne compte pas.
    fn read_reach(&mut self, spine: &[usize]) {
        let mut tail = vec![false; self.bones.len()];
        let (mut low, mut high) = (f64::MAX, f64::MIN);
        for (i, bone) in self.bones.iter().enumerate() {
            let from_rump = bone.parent == Some(spine[0]) && bone.tail.z < bone.head.z;
            let on_tail = bone.parent.is_some_and(|p| tail[p]);
            tail[i] = !bone.limb && !spine.contains(&i) && (from_rump || on_tail);
            let ends = [(bone.head, bone.radius_head), (bone.tail, bone.radius_tail)];
            for (end, radius) in ends {
                low = low.min(f64::from(end.y) - radius);
                if !tail[i] {
                    high = high.max(f64::from(end.y) + radius);
                }
            }
        }
        self.reach = low + (high - low) / 8.0;
    }

    /// Ce membre porte-t-il ? Une pince ou une faux tenue près du sol n'est pas une patte.
    fn stands(&self, chain: &[usize]) -> bool {
        let (root, tip) = (&self.bones[chain[0]], &self.bones[chain[chain.len() - 1]]);
        f64::from(tip.tail.y) - tip.radius_tail <= self.reach && root.head.y > tip.tail.y
    }

    fn path_from_root(&self, at: usize) -> Vec<usize> {
        let mut path: Vec<usize> =
            std::iter::successors(Some(at), |i| self.bones[*i].parent).collect();
        path.reverse();
        path
    }

    fn children(&self, at: usize) -> impl Iterator<Item = usize> + '_ {
        (at + 1..self.bones.len()).filter(move |i| self.bones[*i].parent == Some(at))
    }

    /// L'os et la suite de ses premiers enfants.
    fn chain_from(&self, at: usize) -> Vec<usize> {
        std::iter::successors(Some(at), |i| self.children(*i).next()).collect()
    }

    /// Chair soudée d'un bout à l'autre : aucune articulation, donc rien à animer.
    fn is_carried_limb(&self, at: usize) -> bool {
        self.bones[at].limb
            && self.bones[at].fused
            && self.children(at).all(|child| self.is_carried_limb(child))
    }

    fn read_limbs(&mut self) {
        let mut standing: Vec<Vec<usize>> = Vec::new();
        for i in 0..self.bones.len() {
            let on_axis = self.bones[i].parent.is_some_and(|p| !self.bones[p].limb);
            if !self.bones[i].limb || !on_axis || self.is_carried_limb(i) || self.read_wing(i) {
                continue;
            }
            let chain = self.chain_from(i);
            if self.stands(&chain) {
                standing.push(chain);
            } else {
                self.arms.push(chain);
            }
        }
        // De l'arrière vers l'avant : l'ordre des paires fait la vague de l'allure. Tri par
        // insertion : la tolérance de la comparaison n'en fait pas un ordre total.
        for i in 1..standing.len() {
            let mut k = i;
            while k > 0 && self.goes_before(&standing[k], &standing[k - 1]) {
                standing.swap(k, k - 1);
                k -= 1;
            }
        }
        for chain in standing {
            // Cuisse, jambe et pied : en dessous, la cinématique inverse n'a rien à plier.
            if chain.len() >= if self.bones[chain[0]].fused { 4 } else { 3 } {
                self.add_leg(chain);
            } else {
                self.arms.push(chain);
            }
        }
        let count = self.legs.len() as f64;
        for leg in &self.legs {
            self.hip_height += f64::from(self.bones[leg.upper].head.y) / count;
        }
        for girdle in &self.girdles {
            self.center += girdle.point / self.girdles.len() as f32;
        }
    }

    fn goes_before(&self, a: &[usize], b: &[usize]) -> bool {
        let (a, b) = (&self.bones[a[0]], &self.bones[b[0]]);
        let (za, zb) = (f64::from(a.tail.z), f64::from(b.tail.z));
        za < zb - 0.001 || ((za - zb).abs() <= 0.001 && a.side > b.side)
    }

    /// Le reste : tout os que la colonne, la tête, la queue, les membres et les ailes ne posent
    /// pas.
    fn read_carried(&mut self) {
        let mut posed = vec![false; self.bones.len()];
        let mut winged = posed.clone();
        let axis = [&self.trunk, &self.neck, &self.tail];
        let legs = self.legs.iter().map(|leg| &leg.bones);
        for i in axis.into_iter().chain(&self.arms).chain(legs).flatten() {
            posed[*i] = true;
        }
        posed[self.head] = true;
        for wing in &self.wings {
            for i in wing.rays.iter().chain([&wing.spar]).flatten() {
                winged[*i] = true;
            }
        }
        for (i, bone) in self.bones.iter().enumerate() {
            if posed[i] || winged[i] {
                continue;
            }
            // Un os sans parent est la racine de la colonne, déjà posée.
            if bone.parent.is_some_and(|p| winged[p]) {
                winged[i] = true;
                self.wing_carried.push(i);
            } else if bone.parent.is_some() {
                self.carried.push(i);
            }
        }
    }

    /// Un membre à voile qui se divise en rayons est une aile.
    fn read_wing(&mut self, root: usize) -> bool {
        let mut wing = Wing::default();
        let mut at = root;
        loop {
            wing.spar.push(at);
            let next: Vec<usize> = self.children(at).collect();
            if let [only] = next[..] {
                at = only;
                continue;
            }
            wing.rays = next
                .into_iter()
                .map(|start| self.chain_from(start))
                .collect();
            break;
        }
        if wing.rays.is_empty() || ![1, 2].contains(&self.bones[root].veil) {
            return false;
        }
        wing.trunk = self.bones[root].parent.unwrap_or(0);
        wing.side = self.bones[root].side;
        wing.rays
            .sort_by(|a, b| self.sweep_of(a[0]).total_cmp(&self.sweep_of(b[0])));
        for other in &mut self.wings {
            if other.side == wing.side {
                if self.bones[other.spar[0]].head.z > self.bones[root].head.z {
                    wing.pair += 1;
                } else {
                    other.pair += 1;
                }
            }
        }
        self.wings.push(wing);
        true
    }

    /// D'avant en arrière, entre la première et la dernière paire : ce qui, sous le corps, mesure la
    /// pente. Les hanches, ou les pieds au repos quand ils partent en éventail.
    pub fn footing(&self) -> f64 {
        let (rear, front) = (&self.girdles[0], &self.girdles[self.girdles.len() - 1]);
        if !self.shelled {
            return f64::from(front.point.z) - f64::from(rear.point.z);
        }
        let foot = |girdle: &Girdle| {
            let feet = girdle.legs.iter().map(|k| self.legs[*k].contact.z);
            f64::from(feet.sum::<f32>()) / girdle.legs.len() as f64
        };
        foot(front) - foot(rear)
    }

    /// Ce que balaie cette paire de pattes.
    pub(super) fn span(&self, pair: usize) -> Span {
        let girdle = &self.girdles[pair];
        let leg = &self.legs[girdle.legs[0]];
        let hip = self.bones[leg.upper].head;
        Span {
            reach: leg.stretch(self),
            height: girdle.stand - 0.85 * self.bones[leg.paw].radius_head,
            spread: f64::from((leg.contact.x - hip.x).abs()) - leg.widen,
            ahead: f64::from(leg.contact.z - hip.z),
            slide: if pair > 0 && leg.metapod.is_some() {
                SHOULDER_SLIDE * self.hip_height
            } else {
                0.0
            },
            column: leg.columnar(self),
        }
    }

    /// Angle d'un os d'aile vu de dessus : 0 vers le côté, PI/2 vers l'arrière.
    pub fn sweep_of(&self, index: usize) -> f64 {
        let way = self.bones[index].direction;
        f64::from(-way.z).atan2(f64::from(way.x.abs()))
    }

    fn add_leg(&mut self, chain: Vec<usize>) {
        let bones = &self.bones;
        let first = usize::from(bones[chain[0]].fused);
        let (upper, lower) = (chain[first], chain[first + 1]);
        let paw = chain[chain.len() - 1];
        let trunk = bones[chain[0]].parent.unwrap_or(0);
        let side = bones[upper].side;
        let mut contact = bones[paw].head;
        let metapod = (chain.len() > first + 3).then(|| chain[first + 2]);
        let (hip, knee, ankle) = (bones[upper].head, bones[upper].tail, bones[lower].tail);
        let line = unit(ankle - hip);
        let long = bones[upper].length + bones[lower].length;
        let (mut reach, mut safe_reach) = (long, long * 0.955);
        if let Some(shank) = metapod {
            reach += bones[shank].length;
            safe_reach += bones[shank].length * 0.93;
        }
        let opens = self
            .girdles
            .last()
            .is_none_or(|g| self.legs[g.legs[0]].side == side);
        if opens {
            let bent = long * 0.93;
            let side_step = flat_length(ankle - hip);
            let below = f64::from(ankle.y) - f64::from(contact.y) + bones[paw].radius_head;
            let high = (bent * bent - side_step * side_step).max(0.01 * bent * bent);
            // Une paire peut tenir à un os hors du tronc (base de queue), que la pose de la colonne
            // ne place pas encore : la ceinture suit alors le premier ancêtre qui est du tronc.
            let mut bone = trunk;
            while let (false, Some(parent)) = (self.trunk.contains(&bone), bones[bone].parent) {
                bone = parent;
            }
            self.girdles.push(Girdle {
                bone,
                point: Vec3::new(0.0, hip.y, hip.z),
                stand: f64::from(hip.y).min(high.sqrt() + below),
                legs: Vec::new(),
            });
        }
        // Un membre attaché trop près de l'axe sort du ventre au lieu du flanc : on l'écarte
        // jusqu'aux trois quarts de l'épaisseur du tronc, pied compris.
        let barrel = &bones[trunk];
        let deep = f64::from(barrel.tail.z) - f64::from(barrel.head.z);
        let along = (f64::from(hip.z) - f64::from(barrel.head.z)) / deep.max(0.0001);
        let girth = lerp(
            barrel.radius_head,
            barrel.radius_tail,
            clamp(along, 0.0, 1.0),
        );
        let widen = clamp(
            0.75 * girth - f64::from(hip.x.abs()),
            0.0,
            0.07 * f64::from(hip.y),
        );
        contact.x = (f64::from(contact.x) + widen * side) as f32;
        let girdle = self.girdles.len() - 1;
        self.girdles[girdle].legs.push(self.legs.len());
        self.legs.push(Leg {
            trunk,
            root: (first == 1).then(|| chain[0]),
            upper,
            lower,
            metapod,
            paw,
            side,
            girdle,
            contact,
            pole: unit((knee - hip) - line * (knee - hip).dot(line)),
            reach,
            safe_reach,
            widen,
            bones: chain,
        });
    }
}
