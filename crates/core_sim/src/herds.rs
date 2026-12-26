//! Les troupeaux du monde ouvert (spec 018, règles 19 et 24 à 27 ; décision 127) : quels groupes
//! vivent où, lesquels sont éveillés autour du joueur, et ce que chaque bête veut faire.
//!
//! - [`Sowing`] : le semis, en entiers, fonction pure de la graine et de la carte ;
//! - [`Herds`] : les groupes éveillés et leur conduite, un pas à la fois ;
//! - [`Bodies`] : les corps, joueur compris, qui ne se traversent pas.
//!
//! La règle rend une intention (cap, allure, posture, regard) ; l'appelant déplace le corps et rend
//! sa place réelle par [`Herds::moved`]. Face au joueur, `fauna::react` décide, telle quelle.
//! Page : `docs/systemes/troupeaux.md`.

mod bodies;
mod mind;
mod sow;
mod way;

pub use bodies::{Bodies, Body, Stride, PLAYER};
pub use sow::{squares_around, Group, Sowing, HERDS_VERSION, MOST, SIDE_MM};

use crate::fauna::{gap_at, may_press, Diet, Fauna, Temperament};
use crate::planet::WIDTH_MM;
use crate::shore::Temper;
use crate::Vec2;
use mind::{Herd, Neighbour};
use std::collections::BTreeMap;

/// Aucune bête plus loin du joueur : au-delà, le recentrage de l'origine casse les corps.
pub const FARTHEST_MM: i32 = 500_000;
/// Pas le plus long, en secondes : au-delà, une bête verrait un obstacle trop tard.
const LONGEST: f32 = 0.2;
/// Avance d'un groupe éveillé sur un groupe endormi, dans l'ordre des plus proches (mm).
const HELD_MM: i32 = 25_000;
/// Une arrivée prend fin quand tout est prêt autour du joueur, ou après tant de secondes.
const ARRIVING: f32 = 60.0;

/// Jours de partie, à partir de 1, où la naissance est protégée (règle 23).
const SHELTERED_DAYS: u32 = 3;

/// Écart de `a` à `b` au plus court : l'est rejoint l'ouest.
pub fn apart(a: Vec2, b: Vec2) -> Vec2 {
    let half = i64::from(WIDTH_MM) / 2;
    let x = i64::from(b.x) - i64::from(a.x) + half;
    Vec2 {
        x: (x.rem_euclid(i64::from(WIDTH_MM)) - half) as i32,
        y: b.y - a.y,
    }
}

/// Le sol lu par l'appelant, à une place du monde en millimètres (`x` dans `0..WIDTH_MM`).
pub trait Terrain {
    fn height_mm(&mut self, x: i64, y: i64) -> i32;
    /// Eau au-dessus du sol ; nulle ou négative au sec.
    fn depth_mm(&mut self, x: i64, y: i64) -> i32;
}

/// Ce que le corps de l'espèce donne à la règle. Se lit dans `creature_core::Capabilities`.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Build {
    /// Mètres, puis mètres par seconde.
    pub leg: f32,
    pub sprint: f32,
    /// Demi-longueur du corps : ce qui sépare deux bêtes qui se frôlent.
    pub radius: f32,
}

/// Le joueur, tel que les bêtes le perçoivent.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Player {
    pub at: Vec2,
    /// Demi-longueur de son corps : une charge porte quand les deux corps se touchent.
    pub radius_mm: i32,
    /// Rayon où on l'entend (`Shore::noise`), en millimètres.
    pub noise_mm: i32,
    pub wounded: bool,
    pub sheltered: bool,
    pub in_water: bool,
    pub night: bool,
    pub young: bool,
    /// La bête qu'il vient d'attaquer.
    pub struck: Option<u32>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Posture {
    Graze = 0,
    Watch = 1,
    Walk = 2,
    Flee = 3,
    Threaten = 4,
    Charge = 5,
    Hunt = 6,
}

/// Ce qu'une bête veut, à ce pas.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Beast {
    /// Stable : la même bête garde son numéro et sa graine d'un chargement à l'autre.
    pub id: u32,
    pub group: u32,
    pub species: u32,
    pub seed: u64,
    /// Sa dernière place connue, dans le tour du joueur le plus proche : où poser son corps quand
    /// elle s'éveille.
    pub at: Vec2,
    /// Cap voulu, comme `Walker::heading` : 0 vers le sud (+Z), π/2 vers l'est. Toujours donné, même
    /// à l'arrêt : le corps tourne alors sur place.
    pub heading: f32,
    /// Allure voulue, en part de sa pointe.
    pub pace: f32,
    pub posture: Posture,
    /// Le coup porte : vrai au seul pas où une charge ou une chasse atteint le joueur.
    pub strikes: bool,
    /// Place du monde qu'elle regarde.
    pub gaze: Option<Vec2>,
    /// Elle regarde le joueur parce qu'elle l'a perçu ; faux quand elle lève la tête d'elle-même.
    pub wary: bool,
}

/// Ce qui est éveillé autour du joueur.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Load {
    /// Un groupe s'éveille plus près que `wake_mm`, s'endort plus loin que `sleep_mm`. Distances de
    /// sa bête la plus proche.
    pub wake_mm: i32,
    pub sleep_mm: i32,
    /// On sème et on demande les corps d'aussi loin : une peau pousse en 3,5 à 20 s.
    pub scout_mm: i32,
    /// Rien ne s'éveille plus près, sauf à l'arrivée ([`Herds::arrive`]).
    pub clear_mm: i32,
    pub beasts: usize,
    pub species: usize,
    /// Pour les preuves : cette espèce seulement.
    pub only: Option<u32>,
}

impl Default for Load {
    fn default() -> Self {
        Self {
            wake_mm: 130_000,
            sleep_mm: 170_000,
            scout_mm: 300_000,
            clear_mm: 90_000,
            beasts: 24,
            species: 8,
            only: None,
        }
    }
}

/// Ce que la règle sait d'une espèce.
#[derive(Clone, Copy, Debug)]
struct Kind {
    temperament: Temperament,
    diet: Diet,
    gap: i32,
    trust: i32,
    build: Option<Build>,
}

/// Les groupes autour du joueur.
pub struct Herds {
    kinds: Vec<Kind>,
    load: Load,
    temper: Temper,
    /// Jour de partie, à partir de 1.
    day: u32,
    /// Carrés semés ; `None` : personne n'y vit.
    laid: BTreeMap<u32, Option<Group>>,
    /// Espèce et places des bêtes d'un groupe qui s'est endormi.
    left: BTreeMap<u32, (u32, Vec<Vec2>)>,
    awake: BTreeMap<u32, Herd>,
    beasts: Vec<Beast>,
    /// Secondes d'arrivée qui restent : un groupe peut alors s'éveiller en vue.
    arriving: f32,
}

impl Herds {
    /// `rung` : le cran du joueur, qui donne l'écart de chaque espèce (règle 21).
    pub fn new(fauna: &Fauna, rung: u32, temper: Temper, load: Load) -> Self {
        let sleep_mm = load.sleep_mm.min(FARTHEST_MM);
        let kinds = (fauna.species.iter())
            .map(|s| Kind {
                temperament: s.temperament,
                diet: s.diet,
                gap: gap_at(fauna.seed, s, rung),
                trust: 0,
                build: None,
            })
            .collect();
        Self {
            kinds,
            load: Load {
                sleep_mm,
                wake_mm: load.wake_mm.min(sleep_mm),
                scout_mm: load.scout_mm.max(sleep_mm),
                ..load
            },
            temper,
            day: 1,
            laid: BTreeMap::new(),
            left: BTreeMap::new(),
            awake: BTreeMap::new(),
            beasts: Vec::new(),
            arriving: ARRIVING,
        }
    }

    /// Le joueur vient d'être posé ailleurs (voyage, retour à une sauvegarde) : tant que ses
    /// environs ne sont pas prêts, un groupe peut s'éveiller en vue. Sous-entendu à la création.
    pub fn arrive(&mut self) {
        self.arriving = ARRIVING;
    }

    /// Jour de partie, à partir de 1 ; le premier tant qu'on ne dit rien. Après le troisième, les
    /// espèces fortes reprennent leurs carrés près de la naissance (règle 23) : un remplaçant déjà
    /// éveillé reste, et ne cède sa place qu'une fois endormi.
    pub fn set_day(&mut self, day: u32) {
        self.day = day;
    }

    /// Confiance de l'espèce, de -100 à 100 : à l'appelant de la tenir (`fauna::trust_after`).
    pub fn set_trust(&mut self, species: u32, trust: i32) {
        if let Some(kind) = self.kinds.get_mut(species as usize) {
            kind.trust = trust;
        }
    }

    /// Les carrés à semer autour du joueur, le plus proche d'abord.
    pub fn lacking(&self, players: &[Player]) -> Vec<u32> {
        let mut squares: Vec<(i32, u32)> = players
            .iter()
            .flat_map(|p| squares_around(p.at, self.load.scout_mm))
            .filter(|(_, square)| !self.laid.contains_key(square))
            .collect();
        squares.sort_unstable();
        let mut found = Vec::new();
        for (_, square) in squares {
            if !found.contains(&square) {
                found.push(square);
            }
        }
        found
    }

    /// Pose ce que [`Sowing::sow`] a rendu pour ce carré.
    pub fn lay(&mut self, square: u32, group: Option<Group>) {
        self.laid.insert(square, group);
    }

    /// Debug : pose ce groupe à la place de ce que son carré portait, et le laisse s'éveiller en vue.
    pub fn summon(&mut self, group: Group) {
        self.awake.remove(&group.id);
        self.left.remove(&group.id);
        self.laid.insert(group.id, Some(group));
        self.arrive();
    }

    /// Les espèces dont il faut bâtir le corps, la plus proche d'abord. Tant qu'il manque, l'espèce
    /// ne s'éveille pas : rien n'apparaît à moitié.
    pub fn wanted(&self, players: &[Player]) -> Vec<u32> {
        let mut species = self.within(players, self.load.scout_mm);
        species.truncate(self.load.species);
        species.retain(|s| self.kinds[*s as usize].build.is_none());
        species
    }

    /// Les espèces encore à portée, la plus proche d'abord : une absente peut rendre son corps
    /// ([`Herds::disembody`]). Un carré de marge sur [`Herds::wanted`], pour ne pas rebâtir sans fin.
    pub fn in_reach(&self, players: &[Player]) -> Vec<u32> {
        self.within(players, self.load.scout_mm + SIDE_MM)
    }

    fn within(&self, players: &[Player], reach: i32) -> Vec<u32> {
        let mut species = Vec::new();
        for (_, group) in self.near(players, reach) {
            if !species.contains(&group.species) {
                species.push(group.species);
            }
        }
        species
    }

    pub fn embody(&mut self, species: u32, build: Build) {
        if let Some(kind) = self.kinds.get_mut(species as usize) {
            kind.build = Some(build);
        }
    }

    /// Le corps de cette espèce est rendu : ses groupes s'endorment au pas suivant.
    pub fn disembody(&mut self, species: u32) {
        if let Some(kind) = self.kinds.get_mut(species as usize) {
            kind.build = None;
        }
    }

    /// Demi-longueur que la conduite prête à une bête éveillée, en mètres ([`Body::radius`]).
    pub fn radius_of(&self, id: u32) -> Option<f32> {
        let herd = self.awake.get(&(id / sow::MOST))?;
        self.kinds[herd.species()].build.map(|build| build.radius)
    }

    /// Place réelle d'une bête, rendue avant chaque pas. Cap en radians, vitesse en m/s.
    pub fn moved(&mut self, id: u32, at: Vec2, heading: f32, speed: f32) {
        if let Some(herd) = self.awake.get_mut(&(id / sow::MOST)) {
            herd.moved(id, at, heading, speed);
        }
    }

    /// Un pas. Les bêtes éveillées, par numéro croissant ; une absente s'est endormie.
    pub fn step(&mut self, delta: f32, players: &[Player], terrain: &mut impl Terrain) -> &[Beast] {
        self.beasts.clear();
        if players.is_empty() {
            return &self.beasts;
        }
        self.wake(players, terrain);
        let delta = delta.clamp(0.0, LONGEST);
        self.arrived(delta, players);

        for herd in self.awake.values_mut() {
            herd.sense(delta, &self.kinds[herd.species()], players);
        }
        // Deux menaces pressantes au plus, toutes espèces confondues : celles qui pressent déjà, puis
        // les plus proches (règle 25).
        let mut pressing: Vec<_> = (self.awake.values())
            .flat_map(Herd::pressing)
            .filter(|(.., reaction)| reaction.presses())
            .collect();
        pressing.sort_by_key(|(fresh, far, id, _)| (*fresh, *far, *id));
        let reactions: Vec<_> = pressing.iter().map(|p| p.3).collect();
        let allowed: Vec<u32> = (pressing.iter())
            .zip(may_press(self.temper, &reactions))
            .filter_map(|(p, may)| may.then_some(p.2))
            .collect();

        let crowd: Vec<Neighbour> = (self.awake.values())
            .flat_map(|herd| {
                let build = self.kinds[herd.species()].build;
                herd.crowd(build.map_or(0.0, |b| b.radius))
            })
            .collect();
        for herd in self.awake.values_mut() {
            let kind = &self.kinds[herd.species()];
            // `wake` n'éveille que des espèces bâties.
            let Some(build) = kind.build else {
                continue;
            };
            herd.act(delta, kind, &build, &allowed, &crowd, terrain);
            herd.tell(&build, players, &mut self.beasts);
        }
        &self.beasts
    }

    /// Qui tient ce carré : le groupe éveillé tel quel ; sinon celui du semis, ou, près de la
    /// naissance les premiers jours, le premier de ses remplaçants que le joueur ne craint pas.
    fn tenant<'a>(&self, sown: &'a Group) -> Option<&'a Group> {
        let mut all = std::iter::once(sown).chain(&sown.instead);
        if let Some(herd) = self.awake.get(&sown.id) {
            return all.find(|group| group.species as usize == herd.species());
        }
        if self.day > SHELTERED_DAYS || !sown.sheltered || sown.stays {
            return Some(sown);
        }
        all.find(|group| self.kinds[group.species as usize].gap <= 0)
    }

    /// Distance du joueur à la bête la plus proche de ce groupe : où elles sont, où elles se sont
    /// endormies, sinon à leurs places.
    fn far(&self, players: &[Player], group: &Group) -> i32 {
        let least = |places: &[Vec2]| places.iter().map(|at| nearest(players, *at)).min();
        let far = if let Some(herd) = self.awake.get(&group.id) {
            least(&herd.places())
        } else {
            match self.left.get(&group.id) {
                Some((species, places)) if *species == group.species => least(places),
                _ => least(&group.places),
            }
        };
        far.unwrap_or(i32::MAX)
    }

    /// Groupes à cette distance au plus, du plus proche au plus lointain.
    fn near(&self, players: &[Player], reach: i32) -> Vec<(i32, &Group)> {
        let mut near: Vec<(i32, &Group)> = (self.laid.values().flatten())
            .filter_map(|sown| self.tenant(sown))
            .filter(|group| self.load.only.is_none_or(|only| only == group.species))
            .map(|group| (self.far(players, group), group))
            .filter(|(far, _)| *far <= reach)
            .collect();
        near.sort_by_key(|(far, group)| (*far, group.id));
        near
    }

    /// L'arrivée est finie quand plus rien ne manque à portée d'éveil.
    fn arrived(&mut self, delta: f32, players: &[Player]) {
        if self.arriving <= 0.0 {
            return;
        }
        self.arriving -= delta;
        let wake_mm = self.load.wake_mm;
        let sown = (players.iter())
            .flat_map(|p| squares_around(p.at, wake_mm))
            .all(|(_, square)| self.laid.contains_key(&square));
        let built =
            (self.within(players, wake_mm).iter()).all(|s| self.kinds[*s as usize].build.is_some());
        if sown && built {
            self.arriving = 0.0;
        }
    }

    /// Endort et éveille ce qu'il faut : les groupes les plus proches, sous les deux plafonds.
    fn wake(&mut self, players: &[Player], terrain: &mut impl Terrain) {
        let (mut beasts, mut species) = (0, Vec::new());
        let (mut chosen, mut woken) = (Vec::new(), Vec::new());
        let mut near = self.near(players, self.load.sleep_mm);
        near.retain(|(far, group)| {
            let there =
                *far <= self.load.wake_mm && (*far >= self.load.clear_mm || self.arriving > 0.0);
            let built = self.kinds[group.species as usize].build.is_some();
            built && (there || self.awake.contains_key(&group.id))
        });
        // Un éveillé garde de l'avance.
        near.sort_by_key(|(far, group)| {
            let awake = self.awake.contains_key(&group.id);
            (far - if awake { HELD_MM } else { 0 }, group.id)
        });
        for (_, group) in near {
            let new = !species.contains(&group.species);
            beasts += group.places.len();
            if beasts > self.load.beasts || (new && species.len() == self.load.species) {
                break;
            }
            if new {
                species.push(group.species);
            }
            chosen.push(group.id);
            if !self.awake.contains_key(&group.id) {
                woken.push(group.clone());
            }
        }
        let left = &mut self.left;
        self.awake.retain(|id, herd| {
            let stays = chosen.contains(id);
            if !stays {
                left.insert(*id, (herd.species() as u32, herd.places()));
            }
            stays
        });
        for group in woken {
            if let Some(build) = self.kinds[group.species as usize].build {
                let left = self.left.remove(&group.id);
                let places = left.and_then(|(s, places)| (s == group.species).then_some(places));
                let herd = Herd::new(&group, places, &build, terrain);
                self.awake.insert(group.id, herd);
            }
        }
        // Un carré quitté s'oublie, et ses bêtes retrouvent leur place.
        let far = self.load.scout_mm + 2 * SIDE_MM;
        let kept: Vec<u32> = (players.iter())
            .flat_map(|p| squares_around(p.at, far))
            .map(|(_, square)| square)
            .collect();
        let awake = &self.awake;
        self.laid
            .retain(|square, _| kept.contains(square) || awake.contains_key(square));
        let laid = &self.laid;
        self.left.retain(|square, _| laid.contains_key(square));
    }
}

/// Distance du joueur le plus proche, en millimètres.
fn nearest(players: &[Player], at: Vec2) -> i32 {
    let far = players.iter().map(|p| apart(p.at, at).length());
    far.min().unwrap_or(i32::MAX)
}
