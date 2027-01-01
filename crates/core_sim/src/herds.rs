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
pub(crate) mod way;

pub(crate) use bodies::{blow_caps, closest};
pub use bodies::{is_player, Bodies, Body, Stride, PLAYER};
pub use mind::feast::{eats_flesh, Meal, Serve};
pub use sow::{squares_around, Group, Sowing, HERDS_VERSION, MOST, SIDE_MM};

use crate::fauna::{gap_at, may_press, Diet, Fauna, Temperament};
use crate::hunt::grip::End;
use crate::hunt::{Bite, Carcass, Eater, Hunt, Outcome, Quarry, Shape, Sight};
use crate::planet::WIDTH_MM;
use crate::shore::{plenty, Temper};
use crate::{Vec2, TICK_HZ};
use mind::feast::tuning::{COMES_FROM_MM, FRESH};
use mind::feast::Errand;
use mind::{Crowd, Herd};
use std::collections::BTreeMap;

/// Aucune bête plus loin du joueur : au-delà, le recentrage de l'origine casse les corps.
pub const FARTHEST_MM: i32 = 500_000;
/// Pas le plus long, en secondes : au-delà, une bête verrait un obstacle trop tard.
pub(crate) const LONGEST: f32 = 0.2;
/// Avance d'un groupe éveillé sur un groupe endormi, dans l'ordre des plus proches (mm).
const HELD_MM: i32 = 25_000;
/// Et celle d'un groupe venu pour une carcasse : il ne s'efface pas à mi-chemin devant un plus proche.
const HELD_OUT_MM: i32 = 50_000;
/// Une arrivée prend fin quand tout est prêt autour du joueur, ou après tant de secondes.
const ARRIVING: f32 = 60.0;

/// Un corps qu'on entend de moins loin est tapi : 2 m, contre 4 m debout sans bouger
/// (`vitals::Gait::noise`), à un quart près selon l'allure de la partie.
const HUSHED_MM: i32 = 3_000;

/// Morsures gardées pour qui ne les lit pas : les dernières.
const MOST_BITES: usize = 64;

/// Jours de la plus jeune vie présente, à partir de 1, où la naissance est protégée (règle 23). Ensuite
/// les espèces fortes y reprennent leurs carrés : un remplaçant éveillé ne cède sa place qu'endormi.
const SHELTERED_DAYS: u32 = 3;

/// Écart de `a` à `b` au plus court : l'est rejoint l'ouest.
pub fn apart(a: Vec2, b: Vec2) -> Vec2 {
    let half = i64::from(WIDTH_MM) / 2;
    let x = i64::from(b.x) - i64::from(a.x) + half;
    Vec2 {
        x: (x.rem_euclid(i64::from(WIDTH_MM)) - half) as i32,
        y: b.y.saturating_sub(a.y),
    }
}

/// Le joueur de ce numéro ; rien si c'est une bête.
fn player_of(players: &[Player], id: u32) -> Option<&Player> {
    players.iter().find(|p| p.id == id)
}

/// Le sol lu par l'appelant, à une place du monde en millimètres (`x` dans `0..WIDTH_MM`).
pub trait Terrain {
    fn height_mm(&mut self, x: i64, y: i64) -> i32;
    /// Eau au-dessus du sol ; nulle ou négative au sec.
    fn depth_mm(&mut self, x: i64, y: i64) -> i32;
    /// [`Terrain::depth_mm`] là où [`Terrain::height_mm`] vient de rendre `_height_mm` : la même
    /// valeur, au millimètre. À redéfinir quand l'eau se tire de cette hauteur sans relire le sol.
    fn depth_over(&mut self, x: i64, y: i64, _height_mm: i32) -> i32 {
        self.depth_mm(x, y)
    }
}

/// Ce que le corps de l'espèce donne à la règle. Se lit dans `creature_core::Capabilities`.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Build {
    /// Mètres, puis mètres par seconde.
    pub leg: f32,
    pub sprint: f32,
    /// Demi-longueur du corps : ce qui sépare deux bêtes qui se frôlent.
    pub radius: f32,
    /// Sa chair, en grammes entiers.
    pub mass_g: u64,
}

/// Le joueur, tel que les bêtes le perçoivent.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Player {
    /// Le même toute la partie, et jamais redonné à un autre : la rancune, la charge due et la gueule en
    /// recharge y tiennent. [`PLAYER`], ou un numéro que [`is_player`] reconnaît.
    pub id: u32,
    pub at: Vec2,
    /// Demi-longueur de son corps : une charge porte quand les deux corps se touchent.
    pub radius_mm: i32,
    /// Rayon où on l'entend (`Shore::noise`), en millimètres.
    pub noise_mm: i32,
    pub wounded: bool,
    pub sheltered: bool,
    /// À la nage, ou dans plus de `HUNTER_DEPTH` d'eau : hors d'atteinte de toutes, sauf des plus fortes.
    pub in_water: bool,
    /// L'eau où il est, en millimètres ; nulle en vol. Une bête courte sur pattes ne l'y suit pas plus loin
    /// que `way::rush_mm`.
    pub water_mm: i32,
    pub night: bool,
    pub young: bool,
    /// La bête qu'il vient d'attaquer.
    pub struck: Option<u32>,
    /// Jour de sa vie, à partir de 1 : les bêtes se retiennent jusqu'au quatrième. Zéro, pour les essais
    /// sans vie : celui de [`Herds::set_day`].
    pub day: u32,
}

impl Default for Player {
    fn default() -> Self {
        Self {
            id: PLAYER,
            at: Vec2::default(),
            radius_mm: 0,
            noise_mm: 0,
            wounded: false,
            sheltered: false,
            in_water: false,
            water_mm: 0,
            night: false,
            young: false,
            struck: None,
            day: 0,
        }
    }
}

impl Player {
    /// Il est tapi. Se lit dans son bruit : rien d'autre ne se tait à ce point, et l'on ne court pas
    /// tapi.
    pub fn crouched(&self) -> bool {
        self.noise_mm < HUSHED_MM
    }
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
    /// Morte, couchée : sa place et son cap ne changent plus ; le côté est dans sa carcasse
    /// ([`Hunt::carcasses`]).
    Down = 7,
    /// À table, contre une carcasse, tête basse ([`Herds::meal`]). Pas un danger, malgré son numéro.
    Feed = 8,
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
    /// Curieuse, elle marche vers le joueur ; `Walk` seul vaut aussi pour celle qui s'écarte.
    pub comes: bool,
    /// Une plaie est ouverte ; l'allure en tient déjà compte.
    pub wounded: bool,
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

impl Kind {
    /// Le joueur est dans une eau où cette bête ne vient pas le frapper : elle ne l'attaque pas, et il ne peut
    /// pas la mordre (spec 026, règles 11, 20 et 25). Rien n'arrête les plus fortes.
    fn is_out_of_reach(&self, player: &Player) -> bool {
        let deep = |build: Build| player.water_mm > way::rush_mm(build.leg);
        self.gap <= 1 && (player.in_water || self.build.is_some_and(deep))
    }
}

/// Les groupes autour du joueur.
pub struct Herds {
    kinds: Vec<Kind>,
    load: Load,
    temper: Temper,
    /// Jour du pays, à partir de 1.
    day: u32,
    /// Carrés semés ; `None` : personne n'y vit.
    laid: BTreeMap<u32, Option<Group>>,
    /// Espèce et places des bêtes d'un groupe qui s'est endormi.
    left: BTreeMap<u32, (u32, Vec<Vec2>)>,
    awake: BTreeMap<u32, Herd>,
    beasts: Vec<Beast>,
    /// Secondes d'arrivée qui restent : un groupe peut alors s'éveiller en vue.
    arriving: f32,
    hunt: Hunt,
    /// Les corps de l'image, joueur compris ([`Herds::see`]).
    bodies: Vec<Body>,
    /// Les mêmes corps, tels qu'une gueule les lit ; refaits à chaque pas par `snap`.
    shapes: Vec<Shape>,
    crowd: Crowd,
    bites: Vec<Bite>,
    /// Les prises finies à ce pas, refus compris.
    ends: Vec<End>,
    /// Les groupes dont un joueur a blessé ou tué une bête, et le jour : jusqu'à l'aube, ils ne
    /// viennent plus voir personne. Le sommeil du groupe n'y change rien.
    soured: BTreeMap<u32, u32>,
    /// Les groupes partis pour une carcasse, et le jour : une sortie par jour, réussie ou non.
    fetched: BTreeMap<u32, u32>,
    /// Espèce et sortie d'un groupe qui s'est endormi avant d'être rentré.
    paused: BTreeMap<u32, (u32, Errand)>,
    /// Temps des plaies qui ne fait pas encore un pas, en millionièmes de pas.
    spent: u64,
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
            hunt: Hunt::new(),
            bodies: Vec::new(),
            shapes: Vec::new(),
            crowd: Crowd::default(),
            bites: Vec::new(),
            ends: Vec::new(),
            soured: BTreeMap::new(),
            fetched: BTreeMap::new(),
            paused: BTreeMap::new(),
            spent: 0,
        }
    }

    /// L'allure de la partie, reçue par [`Herds::new`].
    pub fn temper(&self) -> Temper {
        self.temper
    }

    /// Ce qu'une bouchée retire à une carcasse ([`crate::hunt::mouthful_g`]) à l'allure de la partie : un
    /// cinquième de bouchées de plus en Calme, de moins en Rude. C'est la bouchée
    /// d'une gueule ordinaire : la sienne, et ce qui reste sous ses dents, font les grammes ([`Hunt::grip`]).
    pub fn mouthful_g(&self, eater_g: u64, bites_per_meal: u8) -> u64 {
        let whole = u128::from(crate::hunt::mouthful_g(eater_g, bites_per_meal));
        // Ce que la rive offre au premier jour, cent en Vive.
        let share = u128::from(plenty(1, self.temper).unsigned_abs());
        u64::try_from((whole * 100 / share).max(1)).unwrap_or(u64::MAX)
    }

    /// Sa gueule est prête. À lire avant de finir le répit ([`crate::wild::Wild`]) : sinon un appui trop
    /// tôt le ferait perdre sans mordre.
    pub fn can_bite(&self, by: u32) -> bool {
        self.hunt.is_ready(by)
    }

    /// L'intention de mordre, d'un joueur ([`Player::id`]) ou d'une bête. Faux si sa gueule n'est pas prête.
    /// Le contact se cherche aux pas suivants, sur les corps de [`Herds::see`] ; un joueur au gîte ou
    /// dans l'eau et tout ce qui vole mordent alors dans le vide (spec 026, règle 20).
    #[must_use]
    pub fn bite(&mut self, by: u32) -> bool {
        self.hunt.open_jaws(by)
    }

    /// Les morsures finies depuis le dernier appel, manquées comprises ; les 64 dernières au plus.
    pub fn bites(&mut self) -> Vec<Bite> {
        std::mem::take(&mut self.bites)
    }

    /// Ce que cette bête mange, et si sa gueule attend une place ; rien si elle n'est pas à table.
    pub fn meal(&self, id: u32) -> Option<Meal> {
        self.awake.get(&(id / sow::MOST))?.meal(id)
    }

    /// Ce groupe est en sortie vers une carcasse, retour compris, même endormi.
    pub fn is_out(&self, group: u32) -> bool {
        self.awake.get(&group).is_some_and(Herd::is_out) || self.paused.contains_key(&group)
    }

    /// Ce corps en mangeur, tel qu'il était au dernier pas, pour `Hunt::aim` et `Hunt::grip` : une bête
    /// éveillée ou un joueur. Rien tant que `Hunt` n'a pas reçu sa bouche.
    pub fn eater(&self, id: u32) -> Option<Eater> {
        let species = if is_player(id) {
            0
        } else {
            self.species_of(id)?
        };
        eater_of(&self.hunt, &self.shapes, id, species)
    }

    /// La réponse à [`Meal::asks`], quand les dents touchent ; sans réponse, elle renonce au bout d'un moment.
    /// Une bête sans corps dans [`Herds::see`] ne demande rien : la règle l'a déjà servie.
    /// Rend le numéro de la prise, même refusée (`End::is_refusal`, et sa fin dit pourquoi : ni geste ni son, et
    /// elle demande encore) ;
    /// rien si cette bête ne demandait rien, ou si elle renonce.
    pub fn serve(&mut self, id: u32, serve: Serve) -> Option<u32> {
        let meal = self.meal(id)?;
        let eater = self.eater(id);
        let herd = self.awake.get_mut(&(id / sow::MOST))?;
        let place = match serve {
            Serve::Missed => {
                herd.served(id, None);
                return None;
            }
            _ if !meal.asks => return None,
            Serve::At(place) => place,
            Serve::Any => self.hunt.any_place(&eater?, meal.on).ok()?,
        };
        let grip_no = self.hunt.grip(&eater?, meal.on, place);
        if self.hunt.grip_of(id).is_some() {
            herd.served(id, Some(grip_no));
        }
        Some(grip_no)
    }

    /// Dans l'eau où il est, ce joueur et une bête de cette espèce peuvent-ils s'atteindre ? Sinon, elle ne
    /// l'attaque pas, et sa morsure sur elle manque. Faux pour une espèce inconnue ; le gîte n'est pas compté.
    pub fn can_reach(&self, species: u32, player: &Player) -> bool {
        let kind = self.kinds.get(species as usize);
        kind.is_some_and(|kind| !kind.is_out_of_reach(player))
    }

    /// Les prises sur une carcasse finies à ce pas, refus compris ; le pas suivant les remplace. Seul
    /// [`Herds::step`] vide [`Hunt::take_ends`] : tous les autres lisent ici.
    pub fn ends(&self) -> &[End] {
        &self.ends
    }

    /// Plaies et carcasses.
    pub fn hunt(&self) -> &Hunt {
        &self.hunt
    }

    /// Pour manger, ou pour que la mort compte ([`Hunt::set_deadly`]).
    pub fn hunt_mut(&mut self) -> &mut Hunt {
        &mut self.hunt
    }

    /// Les corps de cette image, à donner entre [`Bodies::part`] et [`Herds::step`]. Sans eux, ce pas
    /// ne voit aucun contact.
    pub fn see(&mut self, bodies: &Bodies) {
        self.bodies.clear();
        self.bodies.extend_from_slice(bodies.seen());
    }

    /// Le joueur vient d'être posé ailleurs (voyage, retour à une sauvegarde) : tant que ses
    /// environs ne sont pas prêts, un groupe peut s'éveiller en vue. Sous-entendu à la création.
    pub fn arrive(&mut self) {
        self.arriving = ARRIVING;
    }

    /// Jour du pays, à partir de 1 ; le premier tant qu'on ne dit rien.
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
        self.paused.remove(&group.id);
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

    /// Espèce d'une bête éveillée : [`Bite::on`] n'est qu'un numéro.
    pub fn species_of(&self, id: u32) -> Option<u32> {
        let herd = self.awake.get(&(id / sow::MOST))?;
        Some(herd.species() as u32)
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
        self.ends.clear();
        if players.is_empty() {
            return &self.beasts;
        }
        let mut players = players.to_vec();
        for player in players.iter_mut().filter(|p| p.day == 0) {
            player.day = self.day;
        }
        let players = &players[..];
        let places: Vec<Vec2> = players.iter().map(|p| p.at).collect();
        let sight = Sight {
            players: &places,
            reach_mm: self.load.sleep_mm,
        };
        self.hunt.dawn(self.day, sight);
        self.soured.retain(|_, day| *day == self.day);
        self.fetched.retain(|_, day| *day == self.day);
        for herd in self.awake.values_mut() {
            herd.settle(&self.hunt);
        }
        self.wake(players, terrain);
        let delta = delta.clamp(0.0, LONGEST);
        self.arrived(delta, players);
        self.snap(delta, players, sight, terrain);
        self.call_to_table();

        for (id, herd) in &mut self.awake {
            let kind = &self.kinds[herd.species()];
            let soured = self.soured.contains_key(id);
            herd.sense(delta, kind, self.temper, players, &self.hunt, soured);
            herd.look_up(&self.shapes);
        }
        // Deux menaces pressantes au plus hors allure Rude, toutes espèces confondues : celles qui
        // pressent déjà, puis les plus proches (règle 25).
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

        self.crowd.all.clear();
        for herd in self.awake.values() {
            let build = self.kinds[herd.species()].build;
            let radius = build.map_or(0.0, |b| b.radius);
            self.crowd.all.extend(herd.crowd(radius));
        }
        for herd in self.awake.values_mut() {
            let kind = &self.kinds[herd.species()];
            // `wake` n'éveille que des espèces bâties.
            let Some(build) = kind.build else {
                continue;
            };
            herd.act(delta, kind, &build, &allowed, &mut self.crowd, terrain);
            herd.note_charges(kind.gap, &mut self.hunt);
            herd.tell(&build, players, &self.hunt, &mut self.beasts);
        }
        self.chew(delta);
        &self.beasts
    }

    /// Les carcasses vidées renvoient leur groupe, les fraîches en appellent un (spec 054, règle 12) : le plus
    /// proche d'abord, un seul à la fois par carcasse.
    fn call_to_table(&mut self) {
        let hunt = &self.hunt;
        let mut taken = Vec::new();
        for herd in self.awake.values_mut() {
            taken.extend(herd.target());
            herd.refresh(hunt);
        }
        if hunt.carcasses().all(|c| c.grams == 0) {
            return;
        }
        let least = (FRESH * TICK_HZ as f32) as u32;
        loop {
            let calls = self.awake.iter().filter_map(|(id, herd)| {
                let stays = self.fetched.contains_key(id) || self.soured.contains_key(id);
                if stays || !eats_flesh(self.kinds[herd.species()].diet) || !herd.is_free() {
                    return None;
                }
                // Ni les siens, ni une morte de sa propre espèce.
                let fits = |c: &Carcass| {
                    c.species != herd.species() as u32
                        && c.id / sow::MOST != *id
                        && !taken.contains(&c.which())
                        && hunt.flesh(c.which()).is_some_and(|f| f.age() >= least)
                };
                let (far, found) = herd.nearest_flesh(hunt, COMES_FROM_MM, fits)?;
                Some((far, *id, found))
            });
            let Some((_, id, found)) = calls.min_by_key(|(far, id, _)| (*far, *id)) else {
                return;
            };
            if let Some(herd) = self.awake.get_mut(&id) {
                herd.set_out(found);
            }
            self.fetched.insert(id, self.day);
            taken.push(found.carcass.which());
        }
    }

    /// Toute bête qui n'est plus à table lâche ; les autres avalent, ou attendent leur prise.
    fn chew(&mut self, delta: f32) {
        let beasts = &self.beasts;
        let eats = |id: u32| {
            let found = beasts.binary_search_by_key(&id, |b| b.id);
            found.is_ok_and(|k| beasts[k].posture == Posture::Feed)
        };
        let eaters = self.hunt.grips().map(|grip| grip.eater);
        let away: Vec<u32> = eaters.filter(|id| !is_player(*id) && !eats(*id)).collect();
        for id in away {
            self.hunt.let_go(id);
        }
        let mut unposed = Vec::new();
        for herd in self.awake.values().filter(|herd| herd.is_out()) {
            if let Some(build) = &self.kinds[herd.species()].build {
                unposed.extend(herd.unposed(&self.shapes, build));
            }
        }
        // Lus comme les autres jusqu'au prochain pas, qui refait la liste.
        self.shapes.extend_from_slice(&unposed);
        let (hunt, ends, shapes) = (&self.hunt, &self.ends, &self.shapes);
        for herd in self.awake.values_mut().filter(|herd| herd.is_out()) {
            let species = herd.species() as u32;
            herd.chew(delta, hunt, ends, |id| eater_of(hunt, shapes, id, species));
        }
        // Personne à l'écran ne posera leur gueule (spec 054, règle 12 quater) : la règle la sert, une fois.
        for id in unposed.iter().map(|shape| shape.id) {
            if self.meal(id).is_some_and(|meal| meal.asks) {
                self.serve(id, Serve::Any);
                if self.hunt.grip_of(id).is_none() {
                    self.serve(id, Serve::Missed);
                }
            }
        }
    }

    /// Les morsures de l'image, et ce qu'elles font : une plaie, une réponse, une chute (spec 026,
    /// règles 21 à 24 et 27). Laisse dans `shapes` les corps, tels qu'une gueule les lit.
    fn snap(&mut self, delta: f32, players: &[Player], sight: Sight, terrain: &mut impl Terrain) {
        self.spent += (f64::from(delta) * 1e6).round() as u64 * u64::from(TICK_HZ);
        let ticks = (self.spent / 1_000_000) as u32;
        self.hunt.advance(ticks);
        self.spent %= 1_000_000;

        let bodies = std::mem::take(&mut self.bodies);
        self.shapes.clear();
        self.shapes.extend(bodies.iter().map(Body::shape));
        let near: Vec<Quarry> = (self.shapes.iter())
            .filter_map(|shape| {
                let herd = self.awake.get(&(shape.id / sow::MOST))?;
                herd.stands(shape.id).then(|| Quarry {
                    shape: *shape,
                    gap: self.kinds[herd.species()].gap,
                    species: herd.species() as u32,
                })
            })
            .collect();
        // Règle 20 : ni en vol, ni du gîte, ni de l'eau. Un joueur mort est au gîte.
        let bitten_from = |body: &&Body| {
            let player = player_of(players, body.id);
            !body.aloft && player.is_none_or(|p| !p.sheltered && !p.in_water)
        };
        let jaws: Vec<Shape> = (bodies.iter().filter(bitten_from))
            .map(Body::shape)
            .collect();
        // Ni une bête qui ne peut pas le suivre dans l'eau où il est.
        let kinds = &self.kinds;
        let may = |by: u32, on: &Quarry| {
            let out = |player: &Player| kinds[on.species as usize].is_out_of_reach(player);
            !player_of(players, by).is_some_and(out)
        };
        let bites = (self.hunt).snap_where(delta, self.day, &jaws, &near, may);
        // Les prises en cours : une fois par pas, et nulle part ailleurs.
        self.hunt.pull(delta, &self.shapes);
        self.ends = self.hunt.take_ends();
        for bite in &bites {
            let Some(on) = bite.on else {
                continue;
            };
            let find = |id: u32| bodies.iter().find(|b| b.id == id);
            let (Some(prey), Some(biter)) = (find(on), find(bite.by)) else {
                continue;
            };
            let group = on / sow::MOST;
            let Some(herd) = self.awake.get(&group) else {
                continue;
            };
            let kind = &self.kinds[herd.species()];
            // Une bête ne nous fait accuser de rien ; entre bêtes, la réponse à une morsure attend la
            // règle 68 de la spec 018.
            let ours = is_player(bite.by);
            if ours && matches!(bite.outcome, Outcome::Wounded | Outcome::Killed) {
                self.soured.insert(group, self.day);
            }
            if bite.outcome == Outcome::Killed {
                let carcass = Carcass {
                    id: prey.id,
                    species: herd.species() as u32,
                    seed: herd.seed_of(prey.id),
                    at: prey.rest_place(&bodies, terrain),
                    heading_mrad: (way::turn(0.0, prey.heading) * 1_000.0).round() as i32,
                    side: prey.falls_on(biter.at),
                    grams: kind.build.map_or(1, |b| b.mass_g.max(1)),
                    day: self.day,
                    by: bite.by,
                };
                self.hunt.lay_down(carcass, sight);
                // Une carcasse de trop en retire une autre, peut-être d'un autre groupe.
                for herd in self.awake.values_mut() {
                    herd.settle(&self.hunt);
                }
                if let Some(herd) = self.awake.get_mut(&group) {
                    herd.lose(prey.id, kind, bite.by, (!ours).then_some(biter.at));
                }
            } else if let Some(herd) = self.awake.get_mut(&group).filter(|_| ours) {
                herd.answer(prey.id, kind, bite.by, &self.hunt);
            }
        }
        self.bites.extend(bites);
        let extra = self.bites.len().saturating_sub(MOST_BITES);
        self.bites.drain(..extra);
        self.bodies = bodies;
        self.bodies.clear();
    }

    /// Qui tient ce carré : le groupe éveillé tel quel ; sinon celui du semis, ou, près de la
    /// naissance les premiers jours, le premier de ses remplaçants que le joueur ne craint pas.
    /// `youngest` : le jour de la plus jeune vie présente.
    fn tenant<'a>(&self, sown: &'a Group, youngest: u32) -> Option<&'a Group> {
        let mut all = std::iter::once(sown).chain(&sown.instead);
        if let Some(herd) = self.awake.get(&sown.id) {
            return all.find(|group| group.species as usize == herd.species());
        }
        if youngest > SHELTERED_DAYS || !sown.sheltered || sown.stays {
            return Some(sown);
        }
        all.find(|group| self.kinds[group.species as usize].gap <= 0)
    }

    /// Les places des bêtes de ce groupe : où elles sont, où elles se sont endormies, sinon celles
    /// du semis ; pour une morte, celle de son corps, s'il est encore là.
    fn present<'a>(&'a self, group: &'a Group) -> impl Iterator<Item = Vec2> + 'a {
        let herd = self.awake.get(&group.id);
        let places: &[Vec2] = match self.left.get(&group.id) {
            _ if herd.is_some() => &[],
            Some((species, places)) if *species == group.species => places,
            _ => &group.places,
        };
        let asleep = places.iter().enumerate().filter_map(move |(rank, at)| {
            let (id, _) = group.beast(rank);
            if self.hunt.is_missing(id, group.species) {
                body_of(&self.hunt, id, group.species).map(|body| body.at)
            } else {
                Some(*at)
            }
        });
        herd.into_iter().flat_map(Herd::present).chain(asleep)
    }

    /// Distance du joueur à la bête la plus proche de ce groupe ; sans fin s'il n'y en a plus.
    fn far(&self, players: &[Player], group: &Group) -> i32 {
        let far = self.present(group).map(|at| nearest(players, at)).min();
        far.unwrap_or(i32::MAX)
    }

    /// Groupes à cette distance au plus, du plus proche au plus lointain.
    fn near(&self, players: &[Player], reach: i32) -> Vec<(i32, &Group)> {
        let day = |p: &Player| if p.day == 0 { self.day } else { p.day };
        let youngest = players.iter().map(day).min().unwrap_or(1);
        let mut near: Vec<(i32, &Group)> = (self.laid.values().flatten())
            .filter_map(|sown| self.tenant(sown, youngest))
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
            let held = match self.awake.get(&group.id) {
                Some(herd) if herd.is_out() => HELD_OUT_MM,
                Some(_) => HELD_MM,
                None => 0,
            };
            (far - held, group.id)
        });
        for (_, group) in near {
            let new = !species.contains(&group.species);
            beasts += self.present(group).count();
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
        let (left, paused, hunt) = (&mut self.left, &mut self.paused, &mut self.hunt);
        self.awake.retain(|id, herd| {
            let stays = chosen.contains(id);
            if !stays {
                let species = herd.species() as u32;
                left.insert(*id, (species, herd.places()));
                // Endormie, elle n'a plus de corps : la règle de la prise ne la lâcherait pas.
                for beast in id * sow::MOST..(id + 1) * sow::MOST {
                    hunt.let_go(beast);
                }
                if let Some(errand) = herd.pause() {
                    paused.insert(*id, (species, errand));
                }
            }
            stays
        });
        for group in woken {
            if let Some(build) = self.kinds[group.species as usize].build {
                let left = self.left.remove(&group.id);
                let places = left.and_then(|(s, places)| (s == group.species).then_some(places));
                let mut herd = Herd::new(&group, places, &build, terrain);
                herd.settle(&self.hunt);
                // Il reprend où il en était : vers la carcasse s'il y reste de la chair, sinon chez lui.
                let paused = self.paused.remove(&group.id);
                let same = paused.filter(|(species, _)| *species == group.species);
                if let Some((_, mut errand)) = same {
                    // Un autre groupe a pu prendre sa place entre-temps. Sur le retour, il n'en a plus.
                    let target = errand.target();
                    if target.is_some() && self.awake.values().any(|h| h.target() == target) {
                        errand.turn_back();
                    }
                    herd.resume(errand);
                }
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
        (self.paused).retain(|square, _| laid.contains_key(square));
    }
}

/// Ce corps de l'image, en mangeur.
fn eater_of(hunt: &Hunt, shapes: &[Shape], id: u32, species: u32) -> Option<Eater> {
    let shape = shapes.iter().find(|shape| shape.id == id)?;
    hunt.eater(shape, species)
}

/// Le corps couché de cette bête, s'il est encore là.
fn body_of(hunt: &Hunt, id: u32, species: u32) -> Option<&Carcass> {
    hunt.carcasses()
        .find(|body| body.id == id && body.species == species)
}

/// Distance du joueur le plus proche, en millimètres.
fn nearest(players: &[Player], at: Vec2) -> i32 {
    let far = players.iter().map(|p| apart(p.at, at).length());
    far.min().unwrap_or(i32::MAX)
}
