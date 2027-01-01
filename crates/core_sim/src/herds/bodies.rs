//! Deux corps ne se traversent pas : ce que chacun fait de son pas quand un autre est devant.
//! Des capsules au sol, un partage selon les masses, un écart borné par seconde. Aucun dégât,
//! aucune conduite. Page : `docs/systemes/collisions-des-corps.md`. Flottants : du mouvement, rien
//! qui se sauvegarde.

use super::way::{add, dot, length, sub, toward, Eyes, V2};
use super::{apart, Terrain};
use crate::hunt::Shape;
use crate::planet::WIDTH_MM;
use crate::shore::HUNTER_DEPTH;
use crate::Vec2;
use std::collections::BTreeMap;
use std::f32::consts::PI;

/// Le numéro du joueur, après toutes les bêtes ; à plusieurs, celui de l'hôte.
pub const PLAYER: u32 = u32::MAX;
/// Les autres joueurs en prennent un parmi tant, juste avant.
const PLAYERS: u32 = 1 << 16;

/// Ce numéro est celui d'un joueur, pas d'une bête.
pub const fn is_player(id: u32) -> bool {
    id > PLAYER - PLAYERS
}

/// Part légère de la masse des deux corps ramenée à 0 et à 1 : à quatre fois plus lourd, on ne
/// bouge plus.
const SPLIT: (f32, f32) = (0.2, 0.8);
const HEAVIEST: f32 = 4.0;
/// Écart de deux corps déjà l'un dans l'autre, et poussée à masses égales (m/s).
const GLIDE: f32 = 1.5;
/// Recouvrement toléré : part de la plus petite demi-largeur, et plafond (m).
const SLACK: (f32, f32) = (0.1, 0.05);
/// On ne corrige rien de plus petit (m) : l'arrondi des places.
const LEAST: f32 = 0.001;
/// À moins de tant du contact, on touche encore (m).
const TOUCH: f32 = 0.02;
/// Part du plus petit des deux corps qui doit se recouvrir en hauteur.
const LEVEL: f32 = 0.2;
/// Une morte pas plus haute que cette part de sa patte s'enjambe, au lieu d'arrêter.
const OVER: f32 = 0.5;
/// Secondes sans issue avant de passer à travers, et part de son pas sous laquelle on n'avance pas.
const PINNED: f32 = 0.7;
const HELD: f32 = 0.25;
/// En dessous (m/s), un corps ne veut aller nulle part.
const WILL: f32 = 0.2;
/// Des pieds plus haut que cette part de patte au-dessus du sol ne posent plus.
const PERCHED: f32 = 0.3;
/// Corps traversés à la fois, au plus, et personne : ni une bête, ni un second joueur.
const MANY: usize = 4;
const NOBODY: u32 = u32::MAX / 2;
/// Morceaux d'un pas trop long pour ces corps, au plus.
const CUTS: usize = 4;
/// Mémoire d'un sol où l'on ne se laisse pas pousser (s).
const EDGE_FOR: f32 = 0.3;
/// D'un sol déjà mauvais, on regarde à tant de mètres du côté où l'on est poussé s'il empire, et de
/// combien au moins (part de pente, ou mètres d'eau) : les hauteurs sont au millimètre.
const PROBE: f32 = 0.3;
const WORSE: f32 = 0.005;
/// Passes au plus. On s'arrête après une passe entière où aucune paire ne dépassait son enfoncement
/// permis de plus de `LEAST` ; une paire que personne ne peut écarter les fait donc toutes. Il en
/// faut 32 pour dix bêtes qui se pressent (1,4 cm de recouvrement ; 12 cm avec huit).
const PASSES: usize = 32;
/// Un décor dit plus court que cela n'est que tout près ([`Body::wall`]).
const TOUCHED: f32 = 0.75;
/// Entre le joueur et une bête, le contact ne se fait jamais plus loin que les demi-longueurs de la
/// conduite et ceci (m) : un coup porte à 0,3 m de plus qu'elles (`mind.rs`, `TOUCH`).
const BLOW: f32 = 0.25;
/// Le repas fini, une tête d'un bloc se retire de sa morte à cette allure (m/s) : des petits pas, que
/// les pieds suivent.
const DRAWS_BACK: f32 = 0.3;
/// Une bête tuée glisse tant de secondes de sa vitesse, vue tous les tant de mètres.
const SLIDE: f32 = 0.35;
const SLIDE_STEP: f32 = 0.1;
/// Tuée où rien ne tient, on cherche autour : tant de tours, un tous les tant de mètres (8 m).
const RINGS: usize = 16;
const RING: f32 = 0.5;
/// Elle ne remonte jamais de plus que cela pour y être couchée (mm).
const CLIMB: i32 = 550;

/// Un corps, tel que son maillage le montre. Mètres, secondes, kilogrammes.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Body {
    pub id: u32,
    /// Milieu des ceintures, dans n'importe quel tour du monde.
    pub at: Vec2,
    /// Cap à la fin du pas, et vitesse le long de ce cap.
    pub heading: f32,
    pub speed: f32,
    /// Glissade sur une pente, en plus (m/s).
    pub drift: [f32; 2],
    /// Où il voudrait aller, en m/s.
    pub will: [f32; 2],
    /// Du milieu au poitrail ou au museau, du milieu à la croupe, et demi-largeur du tronc.
    pub front: f32,
    pub back: f32,
    pub girth: f32,
    /// Demi-longueur que connaît la conduite : elle dit d'où un coup porte.
    pub radius: f32,
    /// Altitude des pieds, leur hauteur au-dessus du sol, et celle du dos au-dessus d'eux.
    pub feet: f32,
    pub lift: f32,
    pub tall: f32,
    pub mass: f32,
    pub leg: f32,
    /// Vers le dehors du décor : long de 1 s'il le touche, de moitié s'il n'en est que tout près (on
    /// ne l'y pousse pas, mais rien n'est fermé) ; nul sinon.
    pub wall: [f32; 2],
    /// Il vole : rien ne le touche.
    pub aloft: bool,
    /// Couché ou figé : il arrête les autres et ne bouge pas. Un corps bien plus haut l'enjambe.
    pub fixed: bool,
    /// Au gîte : arrêté par une bête, il n'a pas d'autre issue.
    pub housed: bool,
}

impl Body {
    /// Ce qu'une morsure en lit ([`crate::hunt`]). Des pieds à peine levés posent encore.
    pub fn shape(&self) -> Shape {
        let perched = self.lift > PERCHED * self.leg;
        Shape {
            id: self.id,
            at: self.at,
            heading: self.heading,
            front: self.front,
            back: self.back,
            girth: self.girth,
            radius: self.radius,
            feet: self.feet,
            lift: if perched { self.lift } else { 0.0 },
            tall: self.tall,
        }
    }

    /// Flanc sur lequel un coup venu de là la couche : -1 le gauche, 1 le droit.
    pub(crate) fn falls_on(&self, from: Vec2) -> i8 {
        let by = apart(self.at, from);
        let left = [self.heading.cos(), -self.heading.sin()];
        if dot([by.x as f32, by.y as f32], left) < 0.0 {
            -1
        } else {
            1
        }
    }

    /// Où elle se couche, tuée à ce pas (spec 026, règle 27) : un peu plus loin si elle courait,
    /// jamais sur une paroi, dans l'eau profonde ni dans un autre corps de `others`. Si rien ne tient là
    /// où elle est, la place la plus proche ; à moins d'une longueur de corps de plus, l'aval l'emporte.
    pub(crate) fn rest_place(&self, others: &[Body], terrain: &mut impl Terrain) -> Vec2 {
        let spine = |body: &Body, at: V2| {
            let along = toward(body.heading);
            let end = |far: f32| (far - body.girth).max(0.0);
            [
                add(at, along, end(body.front)),
                add(at, along, -end(body.back)),
            ]
        };
        let near: Vec<(&Body, V2)> = others
            .iter()
            .filter(|other| other.id != self.id && !other.aloft && level(self, other))
            .map(|other| {
                let by = apart(self.at, other.at);
                (other, [by.x, by.y].map(|v| v as f32 / 1_000.0))
            })
            .collect();
        let gap = |p: V2| {
            let gaps = near.iter().map(|(other, at)| {
                length(closest(spine(self, p), spine(other, *at))) - self.girth - other.girth
            });
            gaps.fold(f32::MAX, f32::min)
        };
        // Celui qui vient de mordre la touche déjà.
        let least = gap([0.0; 2]).min(0.0) - LEAST;
        let mut eyes = Eyes {
            terrain,
            origin: self.at,
            leg: self.leg,
            rushes: false,
        };
        let here = ground_mm(&mut eyes, [0.0; 2]);
        let highest = here.saturating_add(CLIMB);
        let mut fits = |p: V2, highest: i32| gap(p) >= least && holds(&mut eyes, p, highest);
        let by = if fits([0.0; 2], here) {
            let rush = add(self.drift, toward(self.heading), self.speed);
            let way = unit(rush);
            let far = if dot(way, self.wall) < -0.01 {
                0.0
            } else {
                (SLIDE * length(rush)).min(self.front + self.back)
            };
            let steps = (far / SLIDE_STEP).ceil();
            let along = (1..=steps as usize).map(|k| way.map(|v| v * far * k as f32 / steps));
            along.take_while(|p| fits(*p, highest)).last()
        } else {
            let mut nearest = |highest: i32, within: f32| {
                let rings = (1..=RINGS).map(|ring| ring as f32 * RING);
                let mut around = rings.take_while(|far| *far < within).flat_map(|far| {
                    (0..16).map(move |k| toward(k as f32 * PI / 8.0).map(|v| v * far))
                });
                around.find(|p| fits(*p, highest))
            };
            nearest(highest, f32::MAX).map(|place| {
                let within = length(place) + self.front + self.back;
                nearest(here, within).unwrap_or(place)
            })
        };
        let mm = by.unwrap_or_default().map(|v| (v * 1_000.0).round() as i32);
        let x = i64::from(self.at.x) + i64::from(mm[0]);
        Vec2 {
            x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
            y: self.at.y.saturating_add(mm[1]),
        }
    }
}

/// Le pas qu'un corps fera.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Stride {
    pub id: u32,
    /// Ce qui le sépare de sa place à la fin du pas (m).
    pub by: [f32; 2],
    /// Vers le dehors du corps qui l'arrête, de longueur 0 (celui-ci cède) à 1 (il ne cède rien).
    pub against: [f32; 2],
    /// Enfoncement à la fin du pas dans son plus proche voisin, marge comprise (m) ; négatif :
    /// l'air entre eux ; -1 si personne n'est là. Ceux qu'il traverse n'y comptent pas. Pour les
    /// preuves, comme les deux suivants.
    pub depth: f32,
    /// Combien de corps il traverse ou le traversent, et le plus profond enfoncement avec eux ; -1
    /// sans aucun.
    pub crossing: u32,
    pub crossed: f32,
}

/// Ce qu'on retient d'un corps d'un pas à l'autre.
#[derive(Clone, Copy, Debug)]
struct Memory {
    /// Depuis quand il est sans issue, et qui l'arrêtait au début.
    pinned: f32,
    by: [u32; MANY],
    /// Ceux qu'il traverse.
    through: [u32; MANY],
    edge: V2,
    edge_for: f32,
}

impl Default for Memory {
    fn default() -> Self {
        Self {
            pinned: 0.0,
            by: [NOBODY; MANY],
            through: [NOBODY; MANY],
            edge: [0.0; 2],
            edge_for: 0.0,
        }
    }
}

/// Un corps pendant le calcul, dans le repère du premier.
#[derive(Clone, Copy, Debug)]
struct Moving {
    at: V2,
    /// Les deux bouts de l'axe de la capsule, depuis le milieu.
    ends: [V2; 2],
    girth: f32,
    reach: f32,
    /// Son propre élan sur un morceau de pas, ce qu'il en fera, et les morceaux déjà faits.
    own: V2,
    step: V2,
    gone: V2,
    walls: [V2; 2],
    /// Vers le dehors d'un corps qui ne lui cède rien et contre lequel on l'a poussé.
    prop: V2,
    through: [u32; MANY],
}

#[derive(Clone, Copy, Debug)]
struct Pair {
    a: usize,
    b: usize,
    /// Jusqu'où vont l'avant puis l'arrière de l'un et de l'autre, l'un pour l'autre (m).
    caps: [[f32; 2]; 2],
    /// Enfoncement permis à la fin du pas (m).
    allowed: f32,
}

/// Jusqu'où vont, l'un pour l'autre, le joueur et une bête dont les bouts vont à `far` : ils restent à
/// portée d'un coup, et le plus long des deux y perd du museau.
pub(crate) fn blow_caps(far: [f32; 2], radius: [f32; 2]) -> [f32; 2] {
    let past = far[0] + far[1] - (radius[0] + radius[1] + BLOW);
    if past <= 0.0 {
        return far;
    }
    let over = [0, 1].map(|k| (far[k] - radius[k]).max(0.0));
    let all = over[0] + over[1];
    [0, 1].map(|k| far[k] - past * over[k] / all)
}

/// Une tête d'un bloc sur la morte qu'elle mange ([`Bodies::lean`]).
#[derive(Clone, Copy, Debug)]
struct Lean {
    eater: u32,
    on: u32,
    /// Ce que son museau passe encore par-dessus elle (m).
    by: f32,
    /// Le repas dure.
    held: bool,
}

impl Pair {
    fn new(a: usize, b: usize, bodies: &[Body], moving: &[Moving], leans: &[Lean]) -> Self {
        let mut caps = [moving[a].reach, moving[b].reach];
        if is_player(bodies[a].id) != is_player(bodies[b].id) {
            caps = blow_caps(caps, [bodies[a].radius, bodies[b].radius]);
        }
        let mut caps = caps.map(|far| [far; 2]);
        for (k, eater, on) in [(0, a, b), (1, b, a)] {
            let is_meal = |lean: &&Lean| lean.eater == bodies[eater].id && lean.on == bodies[on].id;
            if let Some(lean) = leans.iter().find(is_meal) {
                // Ce qu'un coup a déjà ôté au museau n'est pas ôté deux fois ; la croupe reste entière.
                caps[k][0] = caps[k][0].min(bodies[eater].front - lean.by);
            }
        }
        Self {
            a,
            b,
            caps,
            allowed: 0.0,
        }
    }
}

/// La règle, et la mémoire de ceux qui sont coincés.
#[derive(Default)]
pub struct Bodies {
    memory: BTreeMap<u32, Memory>,
    // Réutilisés d'un pas à l'autre : rien n'est alloué par paire.
    sorted: Vec<Body>,
    moving: Vec<Moving>,
    pairs: Vec<Pair>,
    /// Les paires dont l'un traverse l'autre : la règle ne les écarte pas.
    crossed: Vec<Pair>,
    /// Qui touche qui, et la direction qui écarte le premier du second.
    contacts: Vec<(usize, usize, V2)>,
    strides: Vec<Stride>,
    leans: Vec<Lean>,
}

impl Bodies {
    /// Ce mangeur mange cette morte, et son museau peut passer de tant de mètres par-dessus elle : ce
    /// qu'une tête sans cou dépasse du poitrail. Pour cette paire seulement, et tant que l'autre corps
    /// est `fixed` ; [`Body::front`], où se lisent morsure et prise, ne change pas. `None` : le repas
    /// est fini, et il se retire à petits pas. À redire à chaque image du repas.
    pub fn lean(&mut self, eater: u32, meal: Option<(u32, f32)>) {
        let meal = meal.filter(|(_, by)| by.is_finite() && *by > 0.0);
        for lean in self.leans.iter_mut().filter(|lean| lean.eater == eater) {
            lean.held = false;
        }
        let Some((on, by)) = meal else {
            return;
        };
        self.leans
            .retain(|lean| (lean.eater, lean.on) != (eater, on));
        self.leans.push(Lean {
            eater,
            on,
            by,
            held: true,
        });
    }

    /// Le pas de chaque corps, par numéro croissant. `bodies` : dans n'importe quel ordre, chaque
    /// numéro une fois.
    pub fn part(&mut self, delta: f32, bodies: &[Body], terrain: &mut impl Terrain) -> &[Stride] {
        self.strides.clear();
        self.sorted.clear();
        self.sorted.extend_from_slice(bodies);
        self.sorted.sort_unstable_by_key(|b| b.id);
        let sorted = &self.sorted;
        self.memory
            .retain(|id, _| sorted.binary_search_by_key(id, |b| b.id).is_ok());
        let find = |id: u32| {
            let k = sorted.binary_search_by_key(&id, |b| b.id).ok()?;
            Some(&sorted[k])
        };
        self.leans.retain_mut(|lean| {
            let (Some(eater), Some(on)) = (find(lean.eater), find(lean.on)) else {
                return false;
            };
            lean.by = lean.by.min(eater.front);
            // Couché, il ne peut pas se retirer : il le fera en se levant.
            if !lean.held && !eater.fixed {
                lean.by -= DRAWS_BACK * delta;
            }
            lean.by > 0.0 && on.fixed
        });
        let Some(origin) = sorted.first().map(|b| b.at) else {
            return &self.strides;
        };
        self.moving.clear();
        for body in sorted {
            let memory = self.memory.get(&body.id).copied().unwrap_or_default();
            self.moving.push(Moving::new(body, origin, delta, &memory));
        }
        let cuts = self.cuts();
        let part = delta / cuts as f32;
        for m in &mut self.moving {
            m.own = m.own.map(|v| v / cuts as f32);
        }
        for _ in 0..cuts {
            self.moving.iter_mut().for_each(Moving::go_on);
            self.pair_up(part);
            // Une poussée vers un mauvais sol : ce côté devient une paroi, et l'on recommence.
            for last in [false, true] {
                for _ in 0..PASSES {
                    let mut moved = false;
                    for pair in &self.pairs {
                        moved |= separate(pair, &self.sorted, &mut self.moving, part);
                    }
                    if !moved {
                        break;
                    }
                }
                if !self.keep_off_bad_ground(origin, terrain, last) || last {
                    break;
                }
                for m in &mut self.moving {
                    m.start();
                }
            }
        }
        self.tell(origin, terrain, delta);
        &self.strides
    }

    /// Les corps du dernier pas, par numéro croissant.
    pub(crate) fn seen(&self) -> &[Body] {
        &self.sorted
    }

    /// En combien de morceaux couper le pas : un corps mince et rapide n'en saute pas un autre.
    fn cuts(&self) -> usize {
        let mut most = 1.0_f32;
        for b in 1..self.sorted.len() {
            for a in 0..b {
                let (m, n) = (&self.moving[a], &self.moving[b]);
                let (rush, wide) = (length(sub(m.own, n.own)), m.girth + n.girth);
                if rush > 0.5 * wide && self.are_near(a, b) {
                    most = most.max(rush / (0.5 * wide).max(1e-3));
                }
            }
        }
        (most.ceil() as usize).min(CUTS)
    }

    /// Ces deux-là pourraient se toucher pendant ce pas.
    fn are_near(&self, a: usize, b: usize) -> bool {
        let (one, two) = (&self.sorted[a], &self.sorted[b]);
        let (m, n) = (&self.moving[a], &self.moving[b]);
        let near = m.reach + n.reach + length(m.own) + length(n.own) + 0.2;
        !one.aloft
            && !two.aloft
            && level(one, two)
            && !is_stepped_over(one, two)
            && length(sub(m.at, n.at)) <= near
    }

    fn pair_up(&mut self, delta: f32) {
        self.pairs.clear();
        for b in 1..self.sorted.len() {
            for a in 0..b {
                if !self.are_near(a, b) {
                    continue;
                }
                let mut pair = Pair::new(a, b, &self.sorted, &self.moving, &self.leans);
                let (depth, _) = overlap(&self.sorted, &self.moving, &pair, false);
                pair.allowed = (depth - GLIDE * delta).max(0.0);
                self.pairs.push(pair);
            }
        }
        // Il ne traverse que ceux qui l'arrêtaient, tant qu'il pousse et les touche encore.
        for i in 0..self.moving.len() {
            let pushes = length(self.sorted[i].will) > WILL;
            for k in 0..MANY {
                let other = self.moving[i].through[k];
                let holds = other != NOBODY
                    && pushes
                    && self.pairs.iter().any(|pair| {
                        let ids = [self.sorted[pair.a].id, self.sorted[pair.b].id];
                        (pair.a == i && ids[1] == other || pair.b == i && ids[0] == other)
                            && overlap(&self.sorted, &self.moving, pair, false).0 > -TOUCH
                    });
                if !holds {
                    self.moving[i].through[k] = NOBODY;
                }
            }
        }
        let (moving, sorted, crossed) = (&self.moving, &self.sorted, &mut self.crossed);
        crossed.clear();
        self.pairs.retain(|pair| {
            let passes = moving[pair.a].through.contains(&sorted[pair.b].id)
                || moving[pair.b].through.contains(&sorted[pair.a].id);
            if passes {
                crossed.push(*pair);
            }
            !passes
        });
    }

    /// Personne n'est poussé dans l'eau profonde ni sur une paroi ; ni plus loin dedans, s'il y est
    /// déjà. Rend vrai s'il y a eu un refus ; à la `last` fois, il ne reste à ce corps que son propre
    /// élan.
    fn keep_off_bad_ground(
        &mut self,
        origin: Vec2,
        terrain: &mut impl Terrain,
        last: bool,
    ) -> bool {
        let mut refused = false;
        for (body, m) in self.sorted.iter().zip(&mut self.moving) {
            let aside = sub(m.step, m.own);
            if length(aside) <= LEAST {
                continue;
            }
            let leg = body.leg;
            let mut eyes = Eyes {
                terrain,
                origin,
                leg,
                rushes: false,
            };
            if !eyes.bad(add(m.at, m.step, 1.0)) {
                continue;
            }
            let (kept, shoved) = m.split();
            let way = if !eyes.bad(m.at) && !eyes.bad(add(m.at, m.own, 1.0)) {
                unit(aside)
            } else {
                // Être retenu n'est pas être poussé ; et on le pousse librement vers un sol meilleur.
                let (from, way) = (add(m.at, kept, 1.0), unit(shoved));
                let (here, there) = (eyes.ill(from), eyes.ill(add(from, way, PROBE)));
                let worse = (0..2).any(|k| there[k] > here[k] + WORSE);
                if length(shoved) <= LEAST || !worse {
                    continue;
                }
                way
            };
            refused = true;
            m.walls[1] = way.map(|v| -v);
            let memory = self.memory.entry(body.id).or_default();
            (memory.edge, memory.edge_for) = (m.walls[1], EDGE_FOR);
            if last {
                m.step = kept;
            }
        }
        refused
    }

    /// Les pas, qui arrête qui, et qui n'a plus d'issue.
    fn tell(&mut self, origin: Vec2, terrain: &mut impl Terrain, delta: f32) {
        self.strides.extend(
            (self.sorted.iter().zip(&self.moving)).map(|(body, m)| Stride {
                id: body.id,
                by: add(m.gone, m.step, 1.0),
                against: [0.0; 2],
                depth: -1.0,
                crossing: 0,
                crossed: -1.0,
            }),
        );
        for pair in &self.crossed {
            let (depth, _) = overlap(&self.sorted, &self.moving, pair, true);
            for i in [pair.a, pair.b] {
                self.strides[i].crossing += 1;
                self.strides[i].crossed = self.strides[i].crossed.max(depth);
            }
        }
        self.contacts.clear();
        for pair in &self.pairs {
            let (depth, normal) = overlap(&self.sorted, &self.moving, pair, true);
            for i in [pair.a, pair.b] {
                self.strides[i].depth = self.strides[i].depth.max(depth);
            }
            if depth >= -TOUCH {
                self.contacts.push((pair.a, pair.b, normal));
                self.contacts.push((pair.b, pair.a, normal.map(|v| -v)));
            }
        }
        for &(i, j, normal) in &self.contacts {
            let mut firm = self.firmness(i, j, normal);
            // Celui qui cède s'arrête contre un troisième : c'est ce dernier qu'on pousse.
            for &(from, behind, way) in &self.contacts {
                if from == j && behind != i && dot(way, normal) > 0.5 {
                    firm = firm.max(self.firmness(i, behind, normal));
                }
            }
            let against = &mut self.strides[i].against;
            if firm > length(*against) {
                *against = normal.map(|v| v * firm);
            }
        }
        for i in 0..self.sorted.len() {
            let shut = self.is_shut(i, origin, terrain, delta);
            let id = self.sorted[i].id;
            let way = unit(self.sorted[i].will);
            let memory = self.memory.entry(id).or_default();
            memory.edge_for = (memory.edge_for - delta).max(0.0);
            memory.through = self.moving[i].through;
            if !shut {
                memory.pinned = 0.0;
                continue;
            }
            if memory.pinned <= 0.0 {
                memory.by = [NOBODY; MANY];
                let ahead = (self.contacts.iter()).filter(|c| c.0 == i && dot(c.2, way) < 0.1);
                for (slot, contact) in memory.by.iter_mut().zip(ahead) {
                    *slot = self.sorted[contact.1].id;
                }
            }
            memory.pinned += delta;
            if memory.pinned >= PINNED {
                memory.pinned = 0.0;
                // Avec ceux dont il n'est pas encore sorti : les oublier le renverrait en arrière.
                for other in memory.by {
                    if !memory.through.contains(&other) {
                        if let Some(slot) = memory.through.iter_mut().find(|k| **k == NOBODY) {
                            *slot = other;
                        }
                    }
                }
            }
        }
    }

    /// De 0 (`j` cède tout) à 1 (il ne cède rien) devant `i`. `normal` : de `j` vers `i`.
    fn firmness(&self, i: usize, j: usize, normal: V2) -> f32 {
        let [(first, _), (_, yields)] = shares(i, j, &self.sorted, &self.moving, normal);
        if yields || self.sorted[i].fixed {
            first
        } else {
            1.0
        }
    }

    /// Ce corps pousse sans avancer, et rien ne lui laisse le passage : devant lui un corps, et de
    /// quoi l'empêcher de le longer. Un corps dans son dos ne compte pas.
    fn is_shut(&self, i: usize, origin: Vec2, terrain: &mut impl Terrain, delta: f32) -> bool {
        let (body, m) = (&self.sorted[i], &self.moving[i]);
        let wish = length(body.will);
        let done = add(m.gone, m.step, 1.0);
        let way = unit(body.will);
        // Qui cède recule à `GLIDE` à masses égales : au sprint, pousser à cette allure, c'est avancer.
        if wish <= WILL || dot(done, way) >= HELD * wish.min(GLIDE) * delta {
            return false;
        }
        let far = usize::from(length(body.wall) < TOUCHED);
        let walls = || m.walls.iter().copied().skip(far);
        let near = || (self.contacts.iter()).filter(|c| c.0 == i).map(|c| c.2);
        // Entre bêtes, une cohue seule ne ferme rien : elles se marcheraient dessus en se pressant.
        let ahead = || near().filter(|n| is_player(body.id) && dot(*n, way) < 0.1);
        let here = add(m.at, m.step, 1.0);
        let mut eyes = Eyes {
            terrain,
            origin,
            leg: body.leg,
            rushes: false,
        };
        for normal in near().filter(|n| dot(*n, way) < -0.1) {
            if body.housed || walls().chain(ahead()).any(|w| closes(normal, w, way)) {
                return true;
            }
            // Le sol qui ne porte pas ferme un côté, comme un tronc ; de front, il faut les deux.
            let along = add(way, normal, -dot(way, normal));
            let side = [-normal[1], normal[0]];
            let ways = if length(along) > 0.1 {
                [unit(along); 2]
            } else {
                [side, side.map(|v| -v)]
            };
            if !eyes.bad(here)
                && ways
                    .iter()
                    .all(|w| eyes.bad(add(here, *w, m.girth + body.leg)))
            {
                return true;
            }
        }
        false
    }
}

impl Moving {
    fn new(body: &Body, origin: Vec2, delta: f32, memory: &Memory) -> Self {
        let by = apart(origin, body.at);
        let ahead = toward(body.heading);
        let girth = body.girth;
        let end = |far: f32| (far - girth).max(0.0);
        let edge = if memory.edge_for > 0.0 {
            memory.edge
        } else {
            [0.0; 2]
        };
        Self {
            at: [by.x as f32 / 1_000.0, by.y as f32 / 1_000.0],
            ends: [
                ahead.map(|v| v * end(body.front)),
                ahead.map(|v| -v * end(body.back)),
            ],
            girth,
            reach: end(body.front).max(end(body.back)) + girth,
            own: add(body.drift.map(|v| v * delta), ahead, body.speed * delta),
            step: [0.0; 2],
            gone: [0.0; 2],
            walls: [unit(body.wall), edge],
            prop: [0.0; 2],
            through: memory.through,
        }
    }

    /// Le décor le retient, et il ne fait que longer ce qui le pousse vers `way`.
    fn is_squeezed(&self, way: V2) -> bool {
        self.is_backed(way) && dot(self.own, way) > -0.5 * length(self.own)
    }

    fn start(&mut self) {
        (self.step, self.prop) = (self.own, [0.0; 2]);
    }

    /// Le morceau d'avant est fait ; le suivant repart de son propre élan.
    fn go_on(&mut self) {
        self.at = add(self.at, self.step, 1.0);
        self.gone = add(self.gone, self.step, 1.0);
        self.start();
    }

    /// Les bouts de l'axe, pour une capsule qui ne va pas plus loin que `far`, devant puis derrière.
    fn within(&self, far: [f32; 2]) -> [V2; 2] {
        [0, 1].map(|k| {
            let (end, most) = (self.ends[k], (far[k] - self.girth).max(0.0));
            end.map(|v| v * (most / length(end).max(1e-6)).min(1.0))
        })
    }

    /// Ce qui reste de son élan dans son pas, et ce que les autres y ont ajouté.
    fn split(&self) -> (V2, V2) {
        let kept = dot(self.step, self.own) / dot(self.own, self.own).max(1e-9);
        let own = self.own.map(|v| v * kept.clamp(0.0, 1.0));
        (own, sub(self.step, own))
    }

    /// Le décor, ou un corps qui ne cède rien, l'empêche d'aller par là.
    fn is_backed(&self, way: V2) -> bool {
        (self.walls.iter().chain([&self.prop])).any(|wall| dot(*wall, way) < -0.2)
    }
}

fn unit(v: V2) -> V2 {
    let l = length(v);
    if l > 1e-6 {
        v.map(|c| c / l)
    } else {
        [0.0; 2]
    }
}

/// La place du monde de ce point, comme `Terrain` la veut.
fn spot(origin: Vec2, p: V2) -> (i64, i64) {
    let mm = p.map(|v| (v * 1_000.0).round() as i64);
    let x = i64::from(origin.x) + mm[0];
    (
        x.rem_euclid(i64::from(WIDTH_MM)),
        i64::from(origin.y) + mm[1],
    )
}

fn ground_mm<T: Terrain>(eyes: &mut Eyes<T>, p: V2) -> i32 {
    let (x, y) = spot(eyes.origin, p);
    eyes.terrain.height_mm(x, y)
}

/// Un corps couché tient là : 35° au plus, l'eau où l'on chasse encore, et pas plus haut que `highest`.
fn holds<T: Terrain>(eyes: &mut Eyes<T>, p: V2, highest: i32) -> bool {
    let (x, y) = spot(eyes.origin, p);
    let ground = eyes.terrain.height_mm(x, y);
    ground <= highest
        && eyes.terrain.depth_over(x, y, ground) <= HUNTER_DEPTH
        && eyes.ill(p)[0] <= 0.0
}

/// Les deux corps sont à la même hauteur : au-dessus du sol, quelle que soit la pente entre eux ;
/// à la même altitude si ni l'un ni l'autre ne pose.
fn level(a: &Body, b: &Body) -> bool {
    let is_up = |body: &Body| body.lift > PERCHED * body.leg;
    let (one, two) = if is_up(a) && is_up(b) {
        (a.feet, b.feet)
    } else {
        (a.lift, b.lift)
    };
    let shared = (one + a.tall).min(two + b.tall) - one.max(two);
    shared > LEVEL * a.tall.min(b.tall)
}

/// L'un des deux est une bête couchée ou figée, assez basse pour que l'autre passe au-dessus.
fn is_stepped_over(a: &Body, b: &Body) -> bool {
    let under = |low: &Body, high: &Body| {
        low.fixed && !high.fixed && !is_player(low.id) && low.tall <= OVER * high.leg
    };
    under(a, b) || under(b, a)
}

/// Arrêté par `normal`, un corps qui longe ce qui l'arrête bute sur `other`, ou l'a dans le dos.
fn closes(normal: V2, other: V2, way: V2) -> bool {
    let along = add(way, normal, -dot(way, normal));
    dot(other, normal) < -0.3 || dot(other, along) < -0.1
}

/// Ce que chacun des deux prend de l'écart, selon sa masse, et s'il se laisse pousser. `normal` va
/// du second vers le premier.
fn shares(
    one: usize,
    two: usize,
    bodies: &[Body],
    moving: &[Moving],
    normal: V2,
) -> [(f32, bool); 2] {
    let (a, b) = (&bodies[one], &bodies[two]);
    let light = b.mass / (a.mass + b.mass).max(1e-3);
    let first = match (a.fixed, b.fixed) {
        (true, _) => 0.0,
        (_, true) => 1.0,
        _ => ((light - SPLIT.0) / (SPLIT.1 - SPLIT.0)).clamp(0.0, 1.0),
    };
    // Contre le décor, on ne recule pas : l'autre cède, même plus lourd.
    let still = [
        a.fixed || moving[one].is_backed(normal),
        b.fixed || moving[two].is_backed(normal.map(|v| -v)),
    ];
    [
        (first, !still[0] && (first > 0.0 || still[1])),
        (1.0 - first, !still[1] && (first < 1.0 || still[0])),
    ]
}

/// Enfoncement de deux corps au-delà de la marge (négatif : l'air entre eux), et direction qui
/// écarte le premier du second ; avant le pas, ou une fois `stepped`.
fn overlap(bodies: &[Body], moving: &[Moving], pair: &Pair, stepped: bool) -> (f32, V2) {
    let (m, n) = (&moving[pair.a], &moving[pair.b]);
    let k = if stepped { 1.0 } else { 0.0 };
    let (p, q) = (add(m.at, m.step, k), add(n.at, n.step, k));
    let one = m.within(pair.caps[0]).map(|e| add(p, e, 1.0));
    let two = n.within(pair.caps[1]).map(|e| add(q, e, 1.0));
    let across = closest(one, two);
    let gap = length(across);
    let wide = m.girth + n.girth;
    let slack = (SLACK.0 * m.girth.min(n.girth)).min(SLACK.1);
    let way = if gap > 0.05 * wide {
        unit(across)
    } else {
        // Les axes se croisent : de milieu à milieu, et au même point, chacun d'un côté.
        let middle = |ends: [V2; 2]| add(ends[0], ends[1], 1.0).map(|v| v * 0.5);
        let between = sub(middle(one), middle(two));
        if length(between) > 0.01 {
            unit(between)
        } else {
            let ahead = toward(bodies[pair.a].heading);
            [ahead[1], -ahead[0]]
        }
    };
    (wide - slack - gap, way)
}

/// Le plus court chemin du second segment au premier ; nul s'ils se croisent.
pub(crate) fn closest(one: [V2; 2], two: [V2; 2]) -> V2 {
    let side = |[p, q]: [V2; 2], at: V2| {
        let (along, to) = (sub(q, p), sub(at, p));
        along[0] * to[1] - along[1] * to[0]
    };
    let crosses =
        side(one, two[0]) * side(one, two[1]) < 0.0 && side(two, one[0]) * side(two, one[1]) < 0.0;
    if crosses {
        return [0.0; 2];
    }
    let to = |at: V2, [p, q]: [V2; 2]| {
        let along = sub(q, p);
        let part = dot(sub(at, p), along) / dot(along, along).max(1e-9);
        sub(at, add(p, along, part.clamp(0.0, 1.0)))
    };
    let from_two = [to(one[0], two), to(one[1], two)];
    let from_one = [to(two[0], one), to(two[1], one)].map(|v| v.map(|c| -c));
    let mut best = from_two[0];
    for way in [from_two[1], from_one[0], from_one[1]] {
        if length(way) < length(best) {
            best = way;
        }
    }
    best
}

/// Ramène deux corps à l'enfoncement permis, chacun selon sa part. Faux s'ils y sont déjà.
fn separate(pair: &Pair, bodies: &[Body], moving: &mut [Moving], delta: f32) -> bool {
    let (depth, normal) = overlap(bodies, moving, pair, true);
    let excess = depth - pair.allowed;
    if excess <= LEAST {
        return false;
    }
    for (this, other, way) in [
        (pair.a, pair.b, normal),
        (pair.b, pair.a, normal.map(|v| -v)),
    ] {
        // Poussé par un troisième contre celui-ci, qui ne cède rien : au troisième de céder.
        let m = &moving[this];
        let sent = -dot(m.step, way) - (-dot(m.own, way)).max(0.0);
        if sent > LEAST && !shares(this, other, bodies, moving, way)[1].1 {
            moving[this].prop = way;
        }
    }
    let [(first, one_yields), (_, two_yields)] = shares(pair.a, pair.b, bodies, moving, normal);
    let back = normal.map(|v| -v);
    let (one, two) = (bodies[pair.a].mass, bodies[pair.b].mass);
    // Jamais plus vite que ne vient celui qui pousse : un tas à l'arrêt s'écarte à `GLIDE`.
    let comes = |m: &Moving, way: V2| dot(m.step, way).max(0.0) / delta;
    let shove = |by: f32, of: f32, comes: f32| {
        let most = GLIDE * (by / of.max(1e-3)).clamp(1.0, HEAVIEST);
        most.min(GLIDE + comes) * delta
    };
    let for_one = shove(two, one, comes(&moving[pair.b], normal));
    let for_two = shove(one, two, comes(&moving[pair.a], back));
    // Le premier prend sa part, le second le reste, et ce qui dépasse revient au premier.
    let mut left = excess;
    // Serré contre le décor en passant, c'est l'autre qui s'écarte d'abord, même plus lourd.
    if moving[pair.a].is_squeezed(normal) {
        left -= moving[pair.b].yield_to(back, left, two_yields, for_two);
    } else if moving[pair.b].is_squeezed(back) {
        left -= moving[pair.a].yield_to(normal, left, one_yields, for_one);
    }
    left -= moving[pair.a].yield_to(normal, left * first, one_yields, for_one);
    left -= moving[pair.b].yield_to(back, left, two_yields, for_two);
    moving[pair.a].yield_to(normal, left, one_yields, for_one);
    true
}

impl Moving {
    /// Recule de `want` vers `way` : son propre élan d'abord, sans limite ; puis, s'il se laisse
    /// pousser, `shove` au plus de ce côté-là pendant ce pas. Rend ce qu'il a pris.
    fn yield_to(&mut self, way: V2, want: f32, yields: bool, shove: f32) -> f32 {
        let back = (-dot(self.step, way)).max(0.0);
        let room = if yields {
            // La somme des poussées, de quelque côté qu'elles viennent, ne dépasse pas `shove`.
            let (own, aside) = self.split();
            let along = dot(aside, way);
            let most = along * along - dot(aside, aside) + shove * shove;
            (-dot(own, way)).max(0.0) + (most.max(0.0).sqrt() - along).max(0.0)
        } else {
            0.0
        };
        let taken = want.min(back.max(room)).max(0.0);
        self.step = add(self.step, way, taken);
        // Rien ne le mène contre son décor plus que lui-même.
        for wall in self.walls {
            let into = dot(self.step, wall) - dot(self.own, wall).min(0.0);
            self.step = add(self.step, wall, (-into).max(0.0));
        }
        taken
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const DT: f32 = 1.0 / 60.0;
    const EAST: f32 = std::f32::consts::FRAC_PI_2;
    const STAGE: Vec2 = Vec2 {
        x: 20_000_000,
        y: 16_000_000,
    };

    /// Un sol à deux mètres, qui monte de `slope` vers l'est ; la mer à l'est de `shore` mètres, et de
    /// part et d'autre d'une chaussée de `bank` mètres de demi-largeur.
    #[derive(Clone, Copy)]
    struct Land {
        shore: f32,
        bank: f32,
        slope: f32,
        /// Pente des versants d'une gorge au fond plat d'un mètre de large ; nulle : pas de gorge.
        sides: f32,
        /// Un vallon : sa pente à un mètre de l'axe, de plus en plus raide en s'en écartant.
        bowl: f32,
    }

    const FLAT: Land = Land {
        shore: 1e6,
        bank: 1e6,
        slope: 0.0,
        sides: 0.0,
        bowl: 0.0,
    };

    impl Terrain for Land {
        fn height_mm(&mut self, x: i64, y: i64) -> i32 {
            let east = (x - i64::from(STAGE.x)) as f32 / 1_000.0;
            let south = (y - i64::from(STAGE.y)) as f32 / 1_000.0;
            if east > self.shore || south.abs() > self.bank {
                -2_000
            } else {
                let up =
                    (south.abs() - 0.5).max(0.0) * self.sides + 0.5 * self.bowl * south * south;
                2_000 + ((east * self.slope + up) * 1_000.0) as i32
            }
        }

        fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
            -self.height_mm(x, y)
        }
    }

    /// Une bête de 1,4 m de long, à (x, z) mètres de `STAGE`, tournée vers l'est.
    fn body(id: u32, x: f32, z: f32, mass: f32) -> Body {
        Body {
            id,
            at: place(STAGE, [x, z]),
            heading: EAST,
            speed: 0.0,
            drift: [0.0; 2],
            will: [0.0; 2],
            front: 0.7,
            back: 0.6,
            girth: 0.25,
            radius: 0.7,
            feet: 2.0,
            lift: 0.0,
            tall: 0.9,
            mass,
            leg: 0.5,
            wall: [0.0; 2],
            aloft: false,
            fixed: false,
            housed: false,
        }
    }

    fn walks(mut body: Body, speed: f32) -> Body {
        body.speed = speed;
        body.will = toward(body.heading).map(|v| v * speed);
        body
    }

    fn place(from: Vec2, by: V2) -> Vec2 {
        let mm = by.map(|v| (v * 1_000.0).round() as i32);
        Vec2 {
            x: (from.x + mm[0]).rem_euclid(WIDTH_MM),
            y: from.y + mm[1],
        }
    }

    fn east(body: &Body) -> f32 {
        apart(STAGE, body.at).x as f32 / 1_000.0
    }

    /// Avance tout le monde ; rend le plus long écart à son propre pas, en m/s.
    fn run(rule: &mut Bodies, bodies: &mut [Body], shore: f32, steps: usize) -> f32 {
        let mut land = Land { shore, ..FLAT };
        (0..steps).fold(0.0, |fastest, _| {
            step(rule, bodies, &mut land, DT).0.max(fastest)
        })
    }

    /// Une image ; rend l'écart comme `run`, et le plus profond recouvrement, traversées comprises.
    fn step(rule: &mut Bodies, bodies: &mut [Body], land: &mut Land, delta: f32) -> (f32, f32) {
        let strides = rule.part(delta, bodies, land).to_vec();
        let mut fastest = 0.0_f32;
        for body in bodies.iter_mut() {
            let stride = strides.iter().find(|s| s.id == body.id).expect("a stride");
            let own = toward(body.heading).map(|v| v * body.speed * delta);
            fastest = fastest.max((length(stride.by) - length(own)) / delta);
            body.at = place(body.at, stride.by);
            body.feet = 2.0 + body.lift + east(body) * land.slope;
        }
        (fastest, deepest(bodies))
    }

    fn deepest(bodies: &[Body]) -> f32 {
        let memory = Memory::default();
        let moving: Vec<Moving> = (bodies.iter())
            .map(|b| Moving::new(b, bodies[0].at, 0.0, &memory))
            .collect();
        let pairs = (1..bodies.len()).flat_map(|b| (0..b).map(move |a| (a, b)));
        pairs.fold(f32::MIN, |most, (a, b)| {
            let pair = Pair::new(a, b, bodies, &moving, &[]);
            most.max(overlap(bodies, &moving, &pair, false).0)
        })
    }

    #[test]
    fn the_heavier_gives_less() {
        // Le joueur marche à 2 m/s, deux secondes, dans une bête à l'arrêt trois mètres devant.
        let push = |mass: f32, speed: f32| {
            let mut all = [
                walks(body(PLAYER, 0.0, 0.0, 40.0), speed),
                body(8, 3.0, 0.0, mass),
            ];
            let shoved = run(&mut Bodies::default(), &mut all, 1e6, 120);
            assert!(
                deepest(&all) < 0.02,
                "through a {mass} kg beast: {}",
                deepest(&all)
            );
            (east(&all[0]), east(&all[1]) - 3.0, shoved)
        };
        let (at, moved, _) = push(200.0, 2.0);
        assert!((1.6..1.8).contains(&at) && moved == 0.0, "{at} {moved}");
        let (_, equal, _) = push(40.0, 2.0);
        assert!((0.9..1.4).contains(&equal), "{equal}");
        let (at, light, _) = push(8.0, 2.0);
        assert!(at > 3.9 && light > 2.0, "{at} {light}");
        // Au galop, elle ne part pas plus vite que six mètres par seconde.
        let (_, light, shoved) = push(8.0, 12.0);
        assert!(
            light > 8.0 && (4.0..6.1).contains(&shoved),
            "{light} {shoved}"
        );
    }

    #[test]
    fn a_glancing_body_slides_along_a_flank() {
        let mut all = [
            walks(body(PLAYER, -1.5, 0.4, 40.0), 3.0),
            body(8, 0.0, 0.0, 400.0),
        ];
        let mut rule = Bodies::default();
        for k in 0..90 {
            let (_, depth) = step(&mut rule, &mut all, &mut { FLAT }, DT);
            assert!(depth < 0.02, "step {k}: {depth} m deep");
        }
        assert!(east(&all[0]) > 2.0, "{}", east(&all[0]));
        // Parti à 40 cm de son axe, il a dû s'écarter pour passer.
        let aside = apart(STAGE, all[0].at).y;
        assert!(aside > 420, "{aside} mm aside");
        assert_eq!(all[1].at, STAGE);
    }

    #[test]
    fn ten_in_a_heap_part_and_then_keep_still() {
        let mut heap: Vec<Body> = (0..10)
            .map(|k| {
                let (x, z) = ((k % 4) as f32 * 0.3, (k / 4) as f32 * 0.2);
                let mut beast = body(k, x, z, 30.0 + 7.0 * k as f32);
                beast.heading = k as f32 * 0.7;
                beast
            })
            .collect();
        // Deux d'entre elles au même point, au même cap.
        (heap[9].at, heap[9].heading) = (heap[0].at, heap[0].heading);
        let mut shuffled = heap.clone();
        shuffled.reverse();
        shuffled.swap(2, 7);
        let (mut rule, mut other) = (Bodies::default(), Bodies::default());
        let fastest = run(&mut rule, &mut heap, 1e6, 480);
        run(&mut other, &mut shuffled, 1e6, 480);
        assert!(fastest < 4.6, "thrown at {fastest} m/s");
        assert!(deepest(&heap) < 0.01, "{}", deepest(&heap));
        shuffled.sort_by_key(|b| b.id);
        assert_eq!(heap, shuffled);
        let before = heap.clone();
        run(&mut rule, &mut heap, 1e6, 120);
        assert_eq!(heap, before, "it trembles");
    }

    #[test]
    fn a_wall_wins_and_nobody_stays_stuck() {
        // Le dos au mur, le joueur ne bouge pas : la bête cinq fois plus lourde s'arrête.
        let mut hero = body(PLAYER, 0.0, 0.0, 40.0);
        hero.wall = [-1.0, 0.0];
        let beast = walks(body(8, -3.0, 0.0, 200.0), 2.0);
        let mut all = [hero, beast];
        run(&mut Bodies::default(), &mut all, 1e6, 180);
        assert_eq!(all[0].at, STAGE);
        assert!((-1.4..-1.1).contains(&east(&all[1])), "{}", east(&all[1]));

        // Entre une paroi et une bête qui barre la seule issue : il passe, en moins d'une seconde.
        let mut hero = walks(body(PLAYER, 0.0, 0.0, 40.0), 2.0);
        hero.wall = [1.0, 0.0];
        let mut across = body(8, 1.1, 0.0, 400.0);
        across.heading = 0.0;
        let mut all = [hero, across];
        let mut rule = Bodies::default();
        run(&mut rule, &mut all, 1e6, 30);
        assert!(east(&all[0]) < 0.3);
        run(&mut rule, &mut all, 1e6, 30 + 90);
        assert!(east(&all[0]) > 2.0, "{}", east(&all[0]));
        assert_eq!(all[1], across);
        // Passé, elle est de nouveau solide.
        all[0].wall = [0.0; 2];
        all[0] = walks(
            Body {
                heading: -EAST,
                ..all[0]
            },
            2.0,
        );
        run(&mut rule, &mut all, 1e6, 180);
        assert!(east(&all[0]) > 1.8, "{}", east(&all[0]));
        // Sans paroi, on ne force jamais le passage.
        let mut all = [walks(body(PLAYER, 0.0, 0.0, 40.0), 2.0), across];
        run(&mut Bodies::default(), &mut all, 1e6, 600);
        assert!(east(&all[0]) < 0.3);
    }

    #[test]
    fn a_trunk_nearby_does_not_open_the_player() {
        // Une bête prise de biais entre le joueur couché et un tronc : elle passe si elle le touche,
        // pas s'il n'est que tout près.
        let crossed = |wall: f32| {
            let mut asleep = body(PLAYER, 1.9, 0.15, 40.0);
            asleep.fixed = true;
            let mut beast = walks(body(8, 0.0, 0.0, 40.0), 1.0);
            beast.wall = [0.0, wall];
            let mut all = [beast, asleep];
            let mut rule = Bodies::default();
            (0..240).any(|_| {
                step(&mut rule, &mut all, &mut { FLAT }, DT);
                rule.strides[0].crossing > 0
            })
        };
        assert!(crossed(1.0), "it never got out");
        assert!(!crossed(0.5), "through the player, with room to go round");
    }

    #[test]
    fn nobody_is_pushed_into_the_sea() {
        let mut all = [
            walks(body(PLAYER, 0.0, 0.0, 400.0), 2.0),
            body(8, 2.0, 0.0, 40.0),
        ];
        let mut rule = Bodies::default();
        for k in 0..300 {
            let (_, depth) = step(&mut rule, &mut all, &mut Land { shore: 3.0, ..FLAT }, DT);
            assert!(depth < 0.05, "step {k}: {depth} m deep");
        }
        // Elle a cédé jusqu'au bord ; là, c'est lui qui s'arrête.
        assert!((2.1..3.0).contains(&east(&all[1])), "{}", east(&all[1]));
        assert!(east(&all[0]) < 2.0, "{}", east(&all[0]));
    }

    #[test]
    fn a_blow_always_reaches_what_it_touches() {
        // Un long museau et une longue croupe : au contact, sous tous les angles, les milieux ne
        // sont jamais plus loin que les deux demi-longueurs de la conduite et 0,3 m.
        let mut long = body(8, 0.0, 0.0, 400.0);
        (long.front, long.back) = (2.5, 1.9);
        for k in 0..32 {
            let mut hero = body(PLAYER, 0.0, 0.0, 40.0);
            hero.heading = k as f32 * 0.61;
            let from = toward(k as f32 * std::f32::consts::TAU / 32.0);
            hero.at = place(STAGE, from.map(|v| v * 3.6));
            let mut all = [long, hero];
            let mut rule = Bodies::default();
            for turn in 0..150 {
                // Il vient droit sur le milieu de la bête, quel que soit son cap.
                let to = apart(all[1].at, STAGE);
                all[1].drift = unit([to.x as f32, to.y as f32]).map(|v| v * 2.0);
                all[1].will = all[1].drift;
                let (_, depth) = step(&mut rule, &mut all, &mut { FLAT }, DT);
                assert!(depth < 0.02, "angle {k}, step {turn}: {depth} m deep");
                let far = apart(all[0].at, all[1].at).length();
                assert!(depth < -TOUCH || far < 1_700, "{far} mm apart, angle {k}");
            }
            assert!(deepest(&all) > -0.01, "angle {k}: {}", deepest(&all));
        }
    }

    /// Quatre secondes, le joueur à ce repas-là ; rend l'écart comme `run`.
    fn eats(rule: &mut Bodies, all: &mut [Body], meal: Option<(u32, f32)>) -> f32 {
        (0..240).fold(0.0, |fastest, _| {
            rule.lean(PLAYER, meal);
            step(rule, all, &mut { FLAT }, DT).0.max(fastest)
        })
    }

    /// Une morte à trois mètres devant le joueur, en travers.
    fn lying() -> Body {
        let mut dead = body(8, 3.0, 0.0, 40.0);
        (dead.heading, dead.fixed) = (0.0, true);
        dead
    }

    #[test]
    fn a_head_without_a_neck_leans_over_the_one_it_eats() {
        // Il marche vers le flanc d'une morte ; puis il s'arrête.
        let dead = lying();
        // Museau et flanc se touchent, à la marge près.
        let flush = 3.0 - 0.7 - 0.25 + 0.025;
        for (meal, past) in [(None, 0.0), (Some((9, 0.3)), 0.0), (Some((8, 0.3)), 0.3)] {
            let mut all = [walks(body(PLAYER, 0.0, 0.0, 40.0), 1.0), dead];
            let mut rule = Bodies::default();
            eats(&mut rule, &mut all, meal);
            let far = east(&all[0]) - flush;
            assert!((far - past).abs() < 0.01, "{meal:?}: {far} m past the skin");
            // Le repas fini, il se retire sans être jeté dehors.
            all[0] = walks(all[0], 0.0);
            let fastest = eats(&mut rule, &mut all, None);
            assert!(fastest < 0.5, "{meal:?}: thrown at {fastest} m/s");
            let far = east(&all[0]) - flush;
            assert!(far.abs() < 0.01, "{meal:?}: still {far} m past the skin");
            assert_eq!(all[1].at, dead.at);
        }
    }

    #[test]
    fn a_long_snout_is_not_cut_twice() {
        // Un coup lui ôte déjà 25 cm ; le repas s'arrête au poitrail, à 80 cm, pas plus loin.
        let mut hero = walks(body(PLAYER, 0.0, 0.0, 40.0), 1.0);
        hero.front = 1.2;
        let mut all = [hero, lying()];
        eats(&mut Bodies::default(), &mut all, Some((8, 0.4)));
        let far = east(&all[0]) - (3.0 - 0.8 - 0.25 + 0.025);
        assert!(far.abs() < 0.01, "{far} m past the chest");
    }

    #[test]
    fn a_rump_never_leans() {
        // À reculons, la croupe s'arrête au ras de la peau.
        let mut hero = body(PLAYER, 0.0, 0.0, 40.0);
        (hero.heading, hero.back, hero.radius) = (-EAST, 1.2, 1.2);
        (hero.drift, hero.will) = ([1.0, 0.0], [1.0, 0.0]);
        let mut all = [hero, lying()];
        eats(&mut Bodies::default(), &mut all, Some((8, 0.5)));
        let far = east(&all[0]) - (3.0 - 1.2 - 0.25 + 0.025);
        assert!(far.abs() < 0.01, "{far} m past the skin");
    }

    #[test]
    fn who_slept_on_his_meal_draws_back_when_he_rises() {
        let mut all = [walks(body(PLAYER, 0.0, 0.0, 40.0), 1.0), lying()];
        let mut rule = Bodies::default();
        eats(&mut rule, &mut all, Some((8, 0.3)));
        all[0] = walks(all[0], 0.0);
        all[0].fixed = true;
        let there = all[0].at;
        eats(&mut rule, &mut all, None);
        assert_eq!(all[0].at, there);
        all[0].fixed = false;
        let fastest = eats(&mut rule, &mut all, None);
        assert!(fastest < 0.5, "thrown at {fastest} m/s");
        let far = east(&all[0]) - (3.0 - 0.7 - 0.25 + 0.025);
        assert!(far.abs() < 0.01, "still {far} m past the skin");
    }

    #[test]
    fn only_a_dead_one_is_leant_over() {
        // Vivante, elle se fait pousser comme par n'importe qui.
        let push = |meal: Option<(u32, f32)>| {
            let mut all = [
                walks(body(PLAYER, 0.0, 0.0, 40.0), 1.0),
                body(8, 3.0, 0.0, 40.0),
            ];
            let mut rule = Bodies::default();
            for _ in 0..240 {
                rule.lean(PLAYER, meal);
                step(&mut rule, &mut all, &mut { FLAT }, DT);
            }
            all
        };
        assert_eq!(push(Some((8, 0.3))), push(None));
    }

    #[test]
    fn above_below_asleep_and_across_the_seam() {
        let meet = |change: fn(&mut Body, &mut Body), at: Vec2| {
            let mut hero = walks(body(PLAYER, 0.0, 0.0, 40.0), 2.0);
            let mut beast = body(8, 0.0, 0.0, 40.0);
            (hero.at, beast.at) = (at, place(at, [2.0, 0.0]));
            change(&mut hero, &mut beast);
            let mut all = [hero, beast];
            run(&mut Bodies::default(), &mut all, 1e6, 120);
            [at, beast.at]
                .iter()
                .zip(&all)
                .map(|(from, b)| apart(*from, b.at).x)
                .collect::<Vec<_>>()
        };
        let free = 3_960..4_020;
        for change in [
            (|hero, _| hero.aloft = true) as fn(&mut Body, &mut Body),
            // Il saute par-dessus ; puis il nage sous une bête qui flotte.
            |hero, _| (hero.feet, hero.lift) = (2.8, 0.8),
            |hero, beast| {
                (hero.feet, hero.lift) = (4.0, 2.0);
                (beast.feet, beast.lift) = (4.8, 2.8);
            },
        ] {
            let moved = meet(change, STAGE);
            assert!(free.contains(&moved[0]) && moved[1] == 0, "{moved:?}");
        }
        // À un mètre à l'ouest de la couture : comme ailleurs.
        let seam = Vec2 {
            x: WIDTH_MM - 1_000,
            ..STAGE
        };
        let there = meet(|_, _| {}, seam);
        assert_eq!(there, meet(|_, _| {}, STAGE));
        assert!(there[1] > 500, "{there:?}");
        // Couché, il ne bouge pas, si lourde que soit la bête.
        let mut asleep = body(PLAYER, 0.0, 0.0, 40.0);
        asleep.fixed = true;
        let mut all = [walks(body(8, -3.0, 0.0, 900.0), 3.0), asleep];
        run(&mut Bodies::default(), &mut all, 1e6, 180);
        assert_eq!(all[1].at, STAGE);
        assert!(east(&all[0]) < -1.0);
    }

    /// Une grande passe au-dessus d'une petite morte ; une bête de la même taille y bute, et une petite
    /// vivante l'arrête toujours.
    #[test]
    fn a_tall_one_steps_over_a_small_carcass() {
        let past = |tall: f32, fixed: bool| {
            let mut giant = walks(body(1, -4.0, 0.0, 900.0), 2.0);
            (giant.leg, giant.tall, giant.girth) = (1.6, 2.4, 0.6);
            let mut small = body(2, 0.0, 0.0, 4.0);
            (small.tall, small.fixed) = (tall, fixed);
            let mut bodies = [giant, small];
            run(&mut Bodies::default(), &mut bodies, 1e6, 240);
            (east(&bodies[0]), east(&bodies[1]))
        };
        let (giant, small) = past(0.3, true);
        assert!(giant > 3.5 && small == 0.0, "{giant} {small}");
        let (giant, small) = past(1.0, true);
        assert!(giant < 0.0 && small == 0.0, "{giant} {small}");
        let (_, small) = past(0.3, false);
        assert!(small > 0.1, "{small}");
        // Un joueur de 118 kg et une morte de 3,7 kg.
        let mut hero = walks(body(PLAYER, -2.0, 0.0, 118.0), 2.0);
        (hero.leg, hero.tall) = (0.8, 1.2);
        let mut small = body(2, 0.0, 0.0, 3.7);
        (small.tall, small.fixed) = (0.2, true);
        let mut bodies = [hero, small];
        run(&mut Bodies::default(), &mut bodies, 1e6, 180);
        assert!(east(&bodies[0]) > 2.0, "{}", east(&bodies[0]));
    }

    #[test]
    fn a_slope_changes_nothing() {
        for degrees in [20.0_f32, 30.0, 35.0] {
            let slope = degrees.to_radians().tan();
            let mut land = Land { slope, ..FLAT };
            // Nez à nez, puis nez contre flanc ; un plus lourd, puis un égal qui pousse aussi.
            for (heading, mass) in [(-EAST, 200.0), (0.0, 200.0), (-EAST, 40.0)] {
                let mut other = body(8, 2.5, 0.0, mass);
                other.heading = heading;
                if mass < 100.0 {
                    other = walks(other, 2.0);
                }
                other.feet += 2.5 * slope;
                let mut all = [walks(body(PLAYER, 0.0, 0.0, 40.0), 2.0), other];
                let mut rule = Bodies::default();
                for _ in 0..180 {
                    step(&mut rule, &mut all, &mut land, DT);
                }
                assert!(deepest(&all) < 0.02, "{degrees} degrees: {}", deepest(&all));
                let before = all;
                for _ in 0..3_600 {
                    step(&mut rule, &mut all, &mut land, DT);
                    for (was, is) in before.iter().zip(&all) {
                        let far = apart(was.at, is.at).length();
                        assert!(far <= 3, "{degrees} degrees: {far} mm to and fro");
                    }
                }
            }
        }
    }

    #[test]
    fn squeezed_along_a_lake_one_still_runs() {
        // Le joueur, puis une bête en fuite, serrés vers l'eau par un corps bien plus lourd : de côté,
        // puis de biais.
        for (runner, pusher) in [(PLAYER, 8), (8, PLAYER)] {
            for (drift, heading) in [(1.5, 0.0), (0.0, 0.25)] {
                let mut run = body(runner, 0.0, 0.0, 40.0);
                run.heading = 0.0;
                let mut push = body(pusher, -0.6, 0.0, 200.0);
                (push.heading, push.drift) = (heading, [drift, 0.0]);
                let mut all = [walks(run, 5.0), walks(push, 5.0)];
                let mut land = Land { shore: 1.6, ..FLAT };
                let (mut rule, mut depth) = (Bodies::default(), -1.0_f32);
                for k in 0..180 {
                    let was = all[0].at;
                    depth = depth.max(step(&mut rule, &mut all, &mut land, DT).1);
                    let on = apart(was, all[0].at).y as f32 / 1_000.0 / DT;
                    assert!(on > 4.0, "{heading}, step {k}: {on} m/s");
                }
                assert!(east(&all[0]) < 1.6, "{heading}: {}", east(&all[0]));
                assert!(depth < 0.05, "{heading}: {depth}");
            }
        }
    }

    #[test]
    fn one_passes_only_through_who_was_in_the_way() {
        let across = |id: u32, x: f32| {
            let mut beast = body(id, x, 0.0, 400.0);
            beast.heading = 0.0;
            beast
        };
        let mut hero = walks(body(PLAYER, 0.0, 0.0, 40.0), 2.0);
        hero.wall = [1.0, 0.0];
        // Passé la première, la seconde arrête.
        let mut all = [hero, across(8, 1.1), across(9, 3.6)];
        let mut rule = Bodies::default();
        run(&mut rule, &mut all, 1e6, 60);
        all[0].wall = [0.0; 2];
        run(&mut rule, &mut all, 1e6, 300);
        assert!((2.4..2.8).contains(&east(&all[0])), "{}", east(&all[0]));
        // Au milieu de la première, il ne pousse plus : il glisse dehors.
        let mut all = [hero, across(8, 1.1)];
        let mut rule = Bodies::default();
        run(&mut rule, &mut all, 1e6, 75);
        assert!(deepest(&all) > 0.2, "{}", deepest(&all));
        (all[0].speed, all[0].will, all[0].wall) = (0.0, [0.0; 2], [0.0; 2]);
        let fastest = run(&mut rule, &mut all, 1e6, 60);
        assert!(deepest(&all) < 0.01 && fastest < 1.55, "{fastest}");
        // Un corps dans le dos ne ferme rien : on peut longer celui de devant.
        hero.wall = [0.0; 2];
        let mut all = [hero, across(8, 1.0), across(9, -0.9)];
        run(&mut Bodies::default(), &mut all, 1e6, 600);
        assert!(east(&all[0]) < 0.3, "{}", east(&all[0]));
        // Deux lourdes côte à côte devant : pas de passage, on passe.
        let mut all = [hero, body(8, 1.6, 0.27, 400.0), body(9, 1.6, -0.27, 400.0)];
        run(&mut Bodies::default(), &mut all, 1e6, 60);
        assert!(east(&all[0]) < 0.7, "{}", east(&all[0]));
        run(&mut Bodies::default(), &mut all, 1e6, 180);
        assert!(east(&all[0]) > 2.0, "{}", east(&all[0]));
    }

    #[test]
    fn two_in_a_row_let_us_out_on_the_far_side() {
        // Sur une chaussée, deux géantes en travers, l'une derrière l'autre : on n'est pas encore sorti
        // de la première quand la seconde arrête. On traverse les deux, sans retour en arrière.
        let across = |id: u32, x: f32| {
            let mut beast = body(id, x, 0.0, 400.0);
            beast.heading = 0.0;
            beast
        };
        let (first, second) = (across(8, 3.2), across(9, 3.8));
        let mut all = [walks(body(PLAYER, 0.0, 0.0, 40.0), 2.0), first, second];
        let mut land = Land { bank: 1.0, ..FLAT };
        let mut rule = Bodies::default();
        let (mut most, mut deep) = (0, -1.0_f32);
        for k in 0..360 {
            let was = east(&all[0]);
            step(&mut rule, &mut all, &mut land, DT);
            let is = east(&all[0]);
            assert!(is > was - 0.002, "step {k}: from {was} back to {is}");
            let hero = rule.strides.last().expect("the player");
            assert!(hero.depth < 0.02, "step {k}: {} m deep", hero.depth);
            (most, deep) = (most.max(hero.crossing), deep.max(hero.crossed));
        }
        assert!(east(&all[0]) > 5.5, "{}", east(&all[0]));
        assert!(most == 2 && deep > 0.2, "{most} crossed, {deep} m deep");
        assert_eq!([all[1], all[2]], [first, second]);
    }

    #[test]
    fn a_sprint_never_runs_through_who_gives_way() {
        // Des bêtes de notre poids, côte à côte : elles cèdent, on ne passe jamais à travers. Deux ou
        // quatre, dans notre sens ou en travers. La dernière ligne, un peu plus lourde, ne recule qu'à
        // 0,4 m/s : c'est elle qu'on traversait quand le seuil suivait la vitesse voulue.
        for (count, heading, apart, girth, mass) in [
            (2, EAST, 0.27, 0.25, 40.0),
            (4, EAST, 0.27, 0.25, 40.0),
            (2, 0.0, 0.7, 0.25, 40.0),
            (4, 0.0, 0.7, 0.25, 40.0),
            (4, EAST, 0.2, 0.2, 60.0),
        ] {
            for speed in [2.0_f32, 7.0, 12.0] {
                let mut hero = walks(body(PLAYER, 0.0, 0.0, 40.0), speed);
                // Large : il ne se faufile pas entre elles avant que le délai ne passe.
                hero.girth = 0.45;
                let mut all = vec![hero];
                for k in 0..count {
                    let z = apart * (2 * k + 1 - count) as f32;
                    let mut beast = body(8 + k as u32, 1.9, z, mass);
                    (beast.heading, beast.girth) = (heading, girth);
                    all.push(beast);
                }
                let title = format!("{count} of {mass} kg, heading {heading}, {speed} m/s");
                let mut rule = Bodies::default();
                for k in 0..180 {
                    let (_, depth) = step(&mut rule, &mut all, &mut { FLAT }, DT);
                    let hero = rule.strides.last().expect("the player");
                    assert_eq!(hero.crossing, 0, "{title}, step {k}");
                    assert!(depth < 0.05, "{title}, step {k}: {depth} m deep");
                }
                assert!(east(&all[0]) > 1.0, "{title}: {}", east(&all[0]));
            }
        }
    }

    #[test]
    fn nobody_is_pushed_further_into_bad_ground() {
        // Une berge qui descend : la bête a déjà perdu pied, un plus lourd vient dans son dos.
        let shelving = Land {
            slope: -0.5,
            ..FLAT
        };
        let deep = [
            walks(body(PLAYER, 3.0, 0.0, 400.0), 2.0),
            body(8, 5.0, 0.0, 40.0),
        ];
        // Un vallon : elle est sur un versant de 45°, il l'y pousse.
        let bowl = Land { bowl: 1.0, ..FLAT };
        let mut heavy = body(PLAYER, 0.0, -1.0, 400.0);
        heavy.heading = 0.0;
        let steep = [walks(heavy, 2.0), body(8, 0.0, 1.0, 40.0)];
        for (mut land, mut all) in [(shelving, deep), (bowl, steep)] {
            let from = all[1].at;
            let (mut rule, mut depth) = (Bodies::default(), -1.0_f32);
            for _ in 0..300 {
                depth = depth.max(step(&mut rule, &mut all, &mut land, DT).1);
            }
            let far = apart(from, all[1].at).length();
            assert!(far <= 10, "pushed {far} mm further");
            assert!((-0.02..0.05).contains(&depth), "{depth}");
        }
        // Du même versant vers le fond, elle se laisse pousser.
        let mut heavy = body(PLAYER, 0.0, 3.0, 400.0);
        heavy.heading = std::f32::consts::PI;
        let mut all = [walks(heavy, 2.0), body(8, 0.0, 1.0, 40.0)];
        let (mut rule, mut land) = (Bodies::default(), bowl);
        for _ in 0..90 {
            step(&mut rule, &mut all, &mut land, DT);
        }
        let south = apart(STAGE, all[1].at).y;
        assert!(south < 500, "{south} mm");
    }

    #[test]
    fn who_cannot_give_way_stops_us() {
        // Une légère, écrasée entre nous et une géante, arrête comme la géante.
        let mut giant = body(9, 3.2, 0.0, 400.0);
        giant.heading = 0.0;
        let hero = walks(body(PLAYER, 0.0, 0.0, 40.0), 2.0);
        let mut all = [hero, body(8, 1.8, 0.0, 8.0), giant];
        let mut rule = Bodies::default();
        run(&mut rule, &mut all, 1e6, 180);
        let at = east(&all[0]);
        assert!(deepest(&all) < 0.05, "{}", deepest(&all));
        let told = rule.part(DT, &all, &mut { FLAT }).last().copied();
        let against = told.expect("the player").against;
        assert!(against[0] < -0.9, "{against:?}");
        run(&mut rule, &mut all, 1e6, 60);
        assert!((east(&all[0]) - at).abs() < 0.01);
        // Sur une chaussée entre deux eaux, une géante en travers : on passe.
        let mut land = Land { bank: 1.0, ..FLAT };
        let mut all = [hero, giant];
        let mut rule = Bodies::default();
        for _ in 0..240 {
            step(&mut rule, &mut all, &mut land, DT);
        }
        assert!(east(&all[0]) > 4.0, "{}", east(&all[0]));
    }

    #[test]
    fn a_steep_side_is_a_wall() {
        let mut giant = body(9, 3.2, 0.0, 400.0);
        giant.heading = 0.0;
        // Au fond d'une gorge, une géante en travers : on passe entre deux versants de 45°, pas entre
        // deux de 20°, que l'on peut longer.
        for (degrees, passes) in [(45.0_f32, true), (20.0, false)] {
            let sides = degrees.to_radians().tan();
            let mut land = Land { sides, ..FLAT };
            let mut all = [walks(body(PLAYER, 0.0, 0.0, 40.0), 2.0), giant];
            let mut rule = Bodies::default();
            for _ in 0..75 {
                step(&mut rule, &mut all, &mut land, DT);
            }
            assert!(east(&all[0]) < 2.4, "{degrees} degrees: too soon");
            for _ in 0..225 {
                step(&mut rule, &mut all, &mut land, DT);
            }
            assert_eq!(east(&all[0]) > 4.0, passes, "{degrees} degrees");
            assert_eq!(all[1].at, giant.at);
        }
        // Un plus lourd ne pousse pas une légère sur le versant : il s'arrête.
        let mut heavy = walks(body(PLAYER, 0.0, -2.5, 400.0), 2.0);
        heavy.heading = 0.0;
        heavy = walks(heavy, 2.0);
        let mut all = [body(8, 0.0, 0.0, 40.0), heavy];
        let mut land = Land { sides: 1.0, ..FLAT };
        let (mut rule, mut depth) = (Bodies::default(), -1.0_f32);
        for _ in 0..300 {
            depth = depth.max(step(&mut rule, &mut all, &mut land, DT).1);
        }
        let south = apart(STAGE, all[0].at).y;
        assert!((100..700).contains(&south), "{south} mm");
        assert!(depth < 0.05, "{depth}");
    }

    #[test]
    fn no_frame_rate_lets_one_through() {
        for rate in [25.0_f32, 30.0, 60.0, 120.0] {
            for wide in [0.07, 0.25] {
                // Mince, à 12 m/s, contre un flanc aussi mince ou plus large ; en courant, puis en glissant.
                for slides in [false, true] {
                    let mut hero = walks(body(PLAYER, 0.0, 0.0, 5.0), 12.0);
                    (hero.front, hero.back, hero.girth) = (0.3, 0.25, 0.07);
                    if slides {
                        (hero.speed, hero.drift) = (0.0, [12.0, 0.0]);
                    }
                    let mut wall = body(8, 3.0, 0.0, 400.0);
                    (wall.heading, wall.girth) = (0.0, wide);
                    let mut all = [hero, wall];
                    let mut rule = Bodies::default();
                    for _ in 0..(3.0 * rate) as usize {
                        step(&mut rule, &mut all, &mut { FLAT }, 1.0 / rate);
                    }
                    let nose = east(&all[0]) + 0.3;
                    let flank = 3.0 - wide;
                    assert!(
                        (nose - flank).abs() < 0.03,
                        "{rate} images/s: {nose}, {flank}"
                    );
                }
            }
        }
    }

    #[test]
    fn a_herd_that_pushes_stays_apart() {
        // Dix bêtes qui veulent toutes la même place, dix secondes.
        for rate in [30.0_f32, 60.0] {
            let mut herd: Vec<Body> = (0..10)
                .map(|k| {
                    let from = toward(k as f32 * 0.63).map(|v| v * (3.0 + 0.4 * k as f32));
                    let mut beast = body(k, 0.0, 0.0, 30.0 + 9.0 * k as f32);
                    beast.at = place(STAGE, from);
                    beast
                })
                .collect();
            let mut rule = Bodies::default();
            let (mut fastest, mut depth) = (0.0_f32, -1.0_f32);
            for _ in 0..(10.0 * rate) as usize {
                for beast in &mut herd {
                    let to = apart(beast.at, STAGE);
                    // Un corps tourne : 2 rad/s au plus.
                    let off = (to.x as f32).atan2(to.y as f32) - beast.heading;
                    let off = off.sin().atan2(off.cos());
                    beast.heading += off.clamp(-2.0 / rate, 2.0 / rate);
                    *beast = walks(*beast, 1.5);
                }
                let (shoved, deep) = step(&mut rule, &mut herd, &mut { FLAT }, 1.0 / rate);
                (fastest, depth) = (fastest.max(shoved), depth.max(deep));
            }
            assert!(fastest < 4.6, "{rate} images/s: thrown at {fastest} m/s");
            assert!(
                (-0.05..0.05).contains(&depth),
                "{rate} images/s: {depth} m deep"
            );
        }
    }
}
