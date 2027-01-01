//! La conduite d'un groupe venu pour une carcasse (spec 054, règles 12 à 12 septies ; décision 339). C'est
//! le groupe entier qui vient, mange et rentre ; chaque bête a son assiette. De l'aller au retour, il ne
//! chasse, ne menace ni ne charge le joueur hors des cas d'[`Errand::verdict`], qui répond à la place de
//! `react`, sauf pour la fuite et pour rendre une morsure.
//!
//! Ce qu'est une carcasse et ce que fait une prise : [`crate::hunt`]. Rien n'en est retenu ici, que le
//! numéro de la prise en cours et la somme des bouchées.

use super::*;
use crate::hunt::{Carcass, Eater, End, Fate, Found, Place, Which};
use creature_core::carrion::BEARINGS;

/// Tous les réglages de la conduite, provisoires. Mètres et secondes.
pub mod tuning {
    use crate::hunt::grip::{GIVE_UP, MEAL_PPM};

    // Qui vient, d'où, quand.
    /// De la bête à la carcasse, en mm (compte du 1/01/2027 : une carcasse sur quatre attire un groupe).
    pub const COMES_FROM_MM: i32 = 120_000;
    /// Rien ne vient plus tôt après la mort.
    pub const FRESH: f32 = 20.0;
    /// Allure de l'aller, en part de la pointe : le trot dont une bête s'écarte déjà.
    pub const TROT: f32 = super::EASE_PACE;

    // Le repas.
    /// Deux repas par bête, en millionièmes de repas.
    pub const ENOUGH: u64 = 2 * MEAL_PPM;
    /// À table sans prise, avant qu'elle renonce (mâcher et avaler non comptés).
    pub const NO_PLACE: f32 = GIVE_UP as f32 / 1e6;
    /// Du museau au bord du corps couché, l'écart visé ; elle s'assied à tant de sa place : ceci, plus cette
    /// part de la patte, et pas plus que cela. Toujours moins que la portée de `hunt::grip`.
    pub const MUZZLE: f32 = 0.15;
    pub const SETTLE: (f32, f32, f32) = (0.1, 0.5, 0.35);
    /// Largeur d'une place autour du corps, en part de la demi-longueur d'une mangeuse, et en plus.
    pub const SEAT: (f32, f32) = (0.9, 0.2);
    /// Les places des flancs tiennent sur cette part du tronc : plus loin, ce serait le poitrail ou la croupe.
    pub const ALONG: f32 = 0.7;
    /// À table, son museau est à `MUZZLE` du tronc, plus cette part de sa patte au plus, ou de quoi s'asseoir
    /// (`SETTLE`) : le geste tend le cou, il ne va pas chercher un corps trop loin.
    pub const NECK: f32 = 0.5;
    /// Qui a fini, ou attend une place, se tient si loin derrière les autres.
    pub const BACK: f32 = 3.0;

    // Devant un joueur. Distances à la carcasse depuis le bord du corps couché, entre bêtes et joueur de
    // milieu à milieu.
    /// Il la tient quand il est plus près que ceci d'elle ou d'une mangeuse, et jusqu'à ce qu'il soit plus
    /// loin d'elle que cela ; à l'arrivée du groupe, cela suffit.
    pub const CLAIMED: f32 = 6.0;
    pub const FREE: f32 = 15.0;
    /// Le groupe s'arrête à tant de lui, à tant près ; une craintive, à sa distance d'écart si elle est plus
    /// grande. Arrêtée, une bête ne se rapproche que s'il est plus loin d'elle que `CLOSE_IN`.
    pub const STAND_OFF: f32 = 12.0;
    pub const SLACK: f32 = 1.0;
    pub const CLOSE_IN: f32 = 15.0;
    /// Une bête qui menace charge s'il vient plus près d'elle.
    pub const TOO_CLOSE: f32 = 6.0;
    /// D'elle-même, elle ne s'installe pas si près d'un joueur : ni à table, ni devant un autre qui tient la
    /// carcasse. C'est à lui de venir à moins de `TOO_CLOSE`.
    pub const ASIDE: f32 = TOO_CLOSE + SLACK;
    /// **La protection des premiers jours** : avant ce jour de la vie du joueur, personne ne charge celui
    /// qui reste sans avancer. 1 la retire.
    pub const BOLD_DAY: u32 = 4;
    /// Avant de charger celui qui reste, elle quitte sa menace le temps que la posture retombe (`EASE` de
    /// `herd_stance.gd`, 0,7 s), puis la reprend à neuf : posture et cri repartent, annonce entière. S'il
    /// s'éloigne de tant de la carcasse pendant ce temps, une fois par sortie, ou s'il n'en est plus à
    /// `CLAIMED`, elle ne charge pas, et le compte reprend à `AGAIN`.
    pub const BREATH: f32 = 0.8;
    pub const AWAY: f32 = 2.0;
    pub const AGAIN: f32 = 10.0;

    // `UNFED` ne court que pendant qu'un joueur tient la carcasse ; ensuite, `STUCK` et `NO_PLACE` jugent.
    // Trois durées liées : le repas du joueur (spec 054, règle 10 ; tenu par `dir-jeu`), la menace avant la
    // charge d'une plus forte, et l'attente avant de rentrer. Si l'une change, les autres suivent : un
    // repas doit pouvoir finir sous la menace, et la charge venir avant que le groupe se lasse.
    pub const PLAYER_MEAL: f32 = 20.0;
    pub const PATIENCE: f32 = 20.0;
    pub const UNFED: f32 = 45.0;
    const _: () = assert!(PATIENCE >= PLAYER_MEAL && UNFED > PATIENCE && AGAIN < PATIENCE);

    // Le voyage.
    /// Après une alerte, tant de secondes têtes levées avant de reprendre.
    pub const REGROUP: f32 = 2.0;
    /// Arrivé à tant du corps couché. Sans gagner un mètre pendant tant de secondes, à l'aller ou du départ du
    /// joueur à la table, il n'arrivera pas.
    pub const HERE: f32 = 6.0;
    pub const STUCK: f32 = 20.0;
    /// Rentré à tant de sa place ; et tant d'essais, chacun de deux fois le temps de la ligne droite et
    /// ceci au moins.
    pub const HOME: f32 = 15.0;
    pub const TRIES: u32 = 3;
    pub const TREK_MORE: f32 = 15.0;
}
use tuning::*;

/// Ceux que la chair attire.
pub fn eats_flesh(diet: Diet) -> bool {
    matches!(diet, Diet::Hunter | Diet::Scavenger | Diet::Omnivore)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Leg {
    /// Vers la carcasse, et tout le temps qu'on y reste.
    Out,
    Back,
}

/// Le repas d'une bête.
#[derive(Clone, Copy, Debug, Default)]
struct Plate {
    /// En millionièmes de repas.
    eaten: u64,
    /// Elle a renoncé.
    quit: bool,
    /// Sa place, depuis le milieu de la carcasse.
    seat: Option<V2>,
    /// Sa gueule atteint le tronc d'où elle est.
    reaches: bool,
    /// Depuis quand elle attend une prise, gueule vide.
    waited: f32,
    asks: bool,
    /// La prise en cours, ou dont la fin n'est pas encore lue.
    grip: Option<u32>,
    /// Elle a chargé. À force égale, elle ne recharge plus de toute la sortie, même après un sommeil.
    spent: bool,
}

/// Un joueur qui compte devant la carcasse : à moins de [`FREE`] d'elle, ou contre une mangeuse.
#[derive(Clone, Copy, Debug)]
struct Near {
    id: u32,
    at: V2,
    /// De lui au bord du corps couché.
    gap: f32,
    /// À moins de [`CLAIMED`] d'une mangeuse.
    crowds: bool,
}

/// Ce que l'appelant répond à une bête qui demande sa place ([`super::super::Herds::serve`]).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Serve {
    /// Les dents touchent ici : la place qu'a rendue `Hunt::aim` ou `Hunt::any_place`, telle quelle. La redonner
    /// à `aim` ferait céder la tête une seconde fois.
    At(Place),
    /// Sans corps posé : la plus charnue de son côté.
    Any,
    /// Son geste a raté : elle renonce.
    Missed,
}

/// Un joueur, où qu'il soit.
#[derive(Clone, Copy, Debug)]
struct Person {
    id: u32,
    at: V2,
    /// Sa demi-longueur.
    wide: f32,
    /// Ni au gîte, ni dans l'eau.
    open: bool,
}

/// Celle qui va charger le joueur resté trop longtemps : un temps d'arrêt, puis l'annonce.
#[derive(Clone, Copy, Debug)]
struct Vow {
    id: u32,
    /// Le joueur qu'elle va charger.
    on: u32,
    /// Ce qui reste du temps d'arrêt.
    breath: f32,
    /// À combien de la carcasse il était.
    from: f32,
}

/// Une sortie : un groupe, une carcasse, et le retour. Le sommeil la garde.
#[derive(Clone, Debug)]
pub struct Errand {
    leg: Leg,
    flesh: Found,
    /// Son milieu, dans le repère du groupe, et son tronc.
    spot: V2,
    trunk: Trunk,
    plates: [Plate; MOST as usize],
    /// Tous les joueurs, et ceux qui comptent devant la carcasse.
    people: Vec<Person>,
    about: Vec<Near>,
    /// Celui qui la tient, et où il est.
    holder: Option<u32>,
    foe: V2,
    /// Depuis quand quelqu'un reste contre elle sous la menace, et qui va le charger pour cela.
    stayed: f32,
    vow: Option<Vow>,
    /// Il a déjà fait annuler une charge en reculant d'un pas.
    backed: bool,
    /// Distance à laquelle le groupe se tient de lui.
    keep: f32,
    /// Le groupe est arrivé, et depuis quand aucune des siennes n'a pris de bouchée, compté tant qu'un joueur
    /// tient la carcasse.
    arrived: bool,
    unfed: f32,
    /// Le plus près qu'il en a été, et le temps passé sans faire mieux.
    nearest: f32,
    vain: f32,
    /// Temps donné à cet essai de retour, et essais faits.
    trek: f32,
    tries: u32,
}

/// Ce qu'une bête à table attend de l'écran ([`super::super::Herds::meal`]).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Meal {
    pub on: Which,
    /// Sa gueule attend sa place : à l'appelant de répondre ([`super::super::Herds::serve`]).
    pub asks: bool,
    /// Ses dents tiennent.
    pub grips: bool,
}

/// Bord du corps couché dans cette direction du monde, en mètres, lu comme `FleshTable::edge_mm`.
fn rim(flesh: &Found, way: f32) -> f32 {
    let heading = flesh.carcass.heading_mrad as f32 / 1_000.0;
    let turned = (way - heading).rem_euclid(2.0 * PI) / (2.0 * PI) * BEARINGS as f32;
    let (k, part) = (turned as usize, turned.fract());
    let edge = |k: usize| f32::from(flesh.lying_mm[k % BEARINGS]) / 1_000.0;
    edge(k) * (1.0 - part) + edge(k + 1) * part
}

/// Son bord le plus lointain.
fn widest(flesh: &Found) -> f32 {
    f32::from(flesh.lying_mm.iter().copied().max().unwrap_or(0)) / 1_000.0
}

/// Où attendre autour du corps, en mètres depuis son milieu.
fn ring(rim: f32, build: &Build) -> f32 {
    rim + build.radius + MUZZLE
}

/// Le corps couché tel que le geste le voit : il ne mord que le tronc, centré sur la place de la carcasse.
/// Mètres ; les places et les points se comptent depuis son milieu.
#[derive(Clone, Copy, Debug)]
struct Trunk {
    /// Devant lui.
    ahead: V2,
    /// Du milieu au bout de la tête, à la croupe, et demi-largeur.
    front: f32,
    back: f32,
    girth: f32,
}

/// À quelle distance de sa place elle s'assied, pour cette patte.
fn settle(leg: f32) -> f32 {
    (SETTLE.0 + SETTLE.1 * leg).min(SETTLE.2)
}

/// Du museau au tronc, ce que le geste couvre pour cette patte : toujours de quoi manger là où elle s'assied.
fn stretch(leg: f32) -> f32 {
    MUZZLE + settle(leg).max(NECK * leg)
}

impl Trunk {
    fn new(flesh: &Found, front: f32, back: f32, girth: f32) -> Self {
        Self {
            ahead: toward(flesh.carcass.heading_mrad as f32 / 1_000.0),
            front,
            back,
            girth: girth.min(front).min(back),
        }
    }

    /// Tant que l'écran ne le montre pas : d'après l'encombrement couché, pattes et queue comprises.
    fn guessed(flesh: &Found) -> Self {
        let edge = |k: usize| f32::from(flesh.lying_mm[k]) / 1_000.0;
        let least = (0..BEARINGS).map(edge).fold(f32::MAX, f32::min);
        Self::new(flesh, edge(0), edge(BEARINGS / 2), least)
    }

    /// Le tronc est aussi long devant que derrière son milieu ; au-delà, c'est le cou.
    fn half(&self) -> f32 {
        self.front.min(self.back)
    }

    fn aside(&self) -> V2 {
        [self.ahead[1], -self.ahead[0]]
    }

    fn at(&self, along: f32, aside: f32) -> V2 {
        add(self.ahead.map(|v| v * along), self.aside(), aside)
    }

    /// De ce point au bord d'un corps qui va de `-back` à `front` ; négatif : dessus.
    fn gap_to(&self, from: V2, front: f32, back: f32) -> f32 {
        let (along, aside) = (dot(from, self.ahead), dot(from, self.aside()));
        let past = (along - front).max(-back - along) + self.girth;
        past.max(0.0).hypot(aside) - self.girth
    }

    /// De ce point au bord du tronc.
    fn gap(&self, from: V2) -> f32 {
        self.gap_to(from, self.half(), self.half())
    }

    /// Cap de ce point vers le tronc.
    fn facing(&self, from: V2) -> f32 {
        let most = self.half() - self.girth;
        let along = dot(from, self.ahead).clamp(-most, most);
        heading_of(sub(self.at(along, 0.0), from))
    }

    /// Largeur d'une place pour ce corps.
    fn wide(build: &Build) -> f32 {
        SEAT.0 * build.radius + SEAT.1
    }

    /// Les places le long des deux flancs, puis celles des deux bouts. Un bout d'où le geste n'atteindrait
    /// pas le tronc n'en est pas une : devant une longue encolure, on mordrait dans le vide.
    fn seats(&self, build: &Build) -> [Vec<V2>; 2] {
        let wide = Self::wide(build);
        let count = (2.0 * ALONG * self.half() / wide) as usize + 1;
        let off = self.girth + build.radius + MUZZLE;
        let row = (0..count).map(|k| (k as f32 - 0.5 * (count - 1) as f32) * wide);
        let flanks = row.flat_map(|along| [off, -off].map(|aside| self.at(along, aside)));
        let ends = [(1.0, self.front), (-1.0, self.back)].into_iter();
        let ends = ends.filter(|(_, end)| {
            end - self.half() + settle(build.leg) <= stretch(build.leg) - MUZZLE + 1e-3
        });
        let ends = ends.map(|(way, end)| self.at(way * (end + build.radius + MUZZLE), 0.0));
        [flanks.collect(), ends.collect()]
    }

    /// Par où aller de `from` à `seat` sans passer sur lui.
    fn round(&self, from: V2, seat: V2, build: &Build) -> V2 {
        let straight = sub(seat, from);
        let (far, ahead) = (length(straight), unit(straight));
        let most = far.min(self.front + self.back + 4.0 * build.radius);
        let steps = (most / 0.2) as u32;
        // Les derniers mètres seulement : plus loin, il n'y a que de l'herbe.
        let on = |k: u32| {
            self.gap_to(
                sub(seat, ahead.map(|v| v * 0.2 * k as f32)),
                self.front,
                self.back,
            ) < 0.0
        };
        if !(0..=steps).any(on) {
            return straight;
        }
        let here = [from, seat].map(|at| [dot(at, self.ahead), dot(at, self.aside())]);
        let clear = self.girth + build.radius;
        let by = if here[1][1].abs() < self.girth {
            // Vers un bout : par le flanc où elle est déjà.
            self.at(here[1][0], clear.copysign(here[0][1]))
        } else if here[0][0] + here[1][0] >= 0.0 {
            self.at(self.front + clear, 0.0)
        } else {
            self.at(-self.back - clear, 0.0)
        };
        sub(by, from)
    }
}

impl Plate {
    fn is_done(&self) -> bool {
        self.quit || self.eaten >= ENOUGH
    }
}

impl Errand {
    fn new(flesh: Found, spot: V2) -> Self {
        Self {
            leg: Leg::Out,
            flesh,
            spot,
            trunk: Trunk::guessed(&flesh),
            plates: [Plate::default(); MOST as usize],
            people: Vec::new(),
            about: Vec::new(),
            holder: None,
            foe: [0.0; 2],
            stayed: 0.0,
            vow: None,
            backed: false,
            keep: STAND_OFF,
            arrived: false,
            unfed: 0.0,
            nearest: f32::MAX,
            vain: 0.0,
            trek: 0.0,
            tries: 0,
        }
    }

    fn is_out(&self) -> bool {
        self.leg == Leg::Out
    }

    /// La carcasse ; rien sur le retour.
    pub fn target(&self) -> Option<Which> {
        self.is_out().then(|| self.flesh.carcass.which())
    }

    pub fn turn_back(&mut self) {
        (self.leg, self.tries) = (Leg::Back, 0);
        self.release();
        for plate in &mut self.plates {
            (plate.seat, plate.asks, plate.grip) = (None, false, None);
        }
    }

    /// Le corps montré dit son tronc, mieux que l'encombrement : on se replace, sauf les dents dans la chair.
    pub(super) fn measure(&mut self, shapes: &[Shape]) {
        let id = self.flesh.carcass.id;
        let Some(shape) = shapes.iter().find(|s| s.id == id) else {
            return;
        };
        let trunk = Trunk::new(&self.flesh, shape.front, shape.back, shape.girth);
        let old = self.trunk;
        let apart = (trunk.front - old.front).abs() + (trunk.back - old.back).abs();
        if apart + (trunk.girth - old.girth).abs() > 0.05 {
            self.trunk = trunk;
            for plate in self.plates.iter_mut().filter(|p| p.grip.is_none()) {
                plate.seat = None;
            }
        }
    }

    /// Le compte des 20 s repart de zéro, et personne ne charge plus pour cela.
    fn let_off(&mut self) {
        (self.stayed, self.vow) = (0.0, None);
    }

    /// Assez d'essais pour rentrer : la sortie est finie où qu'il soit.
    pub(super) fn is_spent(&self) -> bool {
        self.leg == Leg::Back && self.tries >= tuning::TRIES
    }

    /// Une bête de ce rayon, là, est arrêtée par la carcasse : elle n'ira pas plus près.
    fn is_by(&self, at: V2, radius: f32) -> bool {
        self.rim_gap(at) <= 2.0 * radius + 2.0
    }

    /// Du bord du corps couché à cette place.
    fn rim_gap(&self, at: V2) -> f32 {
        let to = sub(at, self.spot);
        (length(to) - rim(&self.flesh, heading_of(to))).max(0.0)
    }

    /// Plus personne ne tient la carcasse.
    fn release(&mut self) {
        self.holder = None;
        self.about.clear();
        self.let_off();
    }

    /// Qui tient la carcasse : celui qui la tenait déjà, sinon la personne la plus proche de son bord, puis le
    /// plus petit numéro. Au gîte, en répit, morte ou dans l'eau, elle ne la tient pas. `threatened` : une des
    /// nôtres menace. `eating` : où sont celles à table.
    pub(super) fn watch(
        &mut self,
        delta: f32,
        seen: &[(u32, V2, &Player, Zeal)],
        threatened: bool,
        eating: &[V2],
        hunt: &Hunt,
    ) {
        self.people.clear();
        let people = seen.iter().map(|(id, at, player, _)| Person {
            id: *id,
            at: *at,
            wide: player.radius_mm as f32 / 1_000.0,
            open: !player.sheltered && !player.in_water,
        });
        self.people.extend(people);
        if !self.is_out() {
            return self.release();
        }
        let on = self.flesh.carcass.which();
        self.about.clear();
        let count = (seen.iter()).filter(|(_, _, p, _)| !p.sheltered && !p.in_water);
        self.about.extend(count.filter_map(|(id, at, player, _)| {
            let gap = hunt.edge_gap(player.at, on)?;
            let crowds = eating
                .iter()
                .any(|eater| length(sub(*eater, *at)) < CLAIMED);
            (gap < FREE || crowds).then_some(Near {
                id: *id,
                at: *at,
                gap,
                crowds,
            })
        }));
        let free = if self.holder.is_some() || !self.arrived {
            FREE
        } else {
            CLAIMED
        };
        let kept = self.about.iter().find(|n| Some(n.id) == self.holder);
        let claims = self.about.iter().filter(|n| n.gap < free || n.crowds);
        let Some(holder) = kept.or_else(|| nearest_of(claims)).copied() else {
            return self.release();
        };
        (self.holder, self.foe) = (Some(holder.id), holder.at);
        if let Some(vow) = &mut self.vow {
            vow.breath = (vow.breath - delta).max(0.0);
            let target = self.about.iter().find(|n| n.id == vow.on);
            let gap = target.map_or(f32::MAX, |n| n.gap);
            let back = !self.backed && gap >= vow.from + AWAY;
            if gap >= CLAIMED || back {
                self.backed |= gap < CLAIMED;
                (self.vow, self.stayed) = (None, AGAIN);
            }
        } else if threatened && self.about.iter().any(|n| n.gap < CLAIMED) {
            self.stayed += delta;
        }
    }

    /// Qui reste contre la carcasse : celui qui la tient, sinon le plus proche d'elle.
    fn staying(&self) -> Option<Near> {
        let close = || self.about.iter().filter(|n| n.gap < CLAIMED);
        let holder = close().find(|n| Some(n.id) == self.holder);
        holder.or_else(|| nearest_of(close())).copied()
    }

    /// Les joueurs que cette bête contourne : tous, sauf celui qu'elle presse ; de loin, ceux qui se tiennent
    /// à côté de qui garde la carcasse. `radius` : le sien.
    pub(super) fn people(&self, m: &Mind, radius: f32) -> impl Iterator<Item = Around> + '_ {
        let (here, presses) = (m.at, m.reaction.presses());
        let pressed = presses.then_some(m.foe_id);
        let holder = self.holder.filter(|_| !presses);
        let people = self.people.iter().copied();
        people
            .filter(move |p| Some(p.id) != pressed && length(sub(p.at, here)) < 14.0)
            .map(move |p| {
                let wary = p.open && holder.is_some_and(|holder| holder != p.id);
                let least = if wary { ASIDE - ROOM } else { 0.0 };
                Around {
                    at: p.at,
                    velocity: [0.0; 2],
                    reach: (p.wide + radius).max(least),
                    person: true,
                }
            })
    }

    /// Le joueur le plus proche de cette place, à moins de `within`, autre que `but`. Au gîte ou dans l'eau, il
    /// ne compte pas.
    fn beside(&self, at: V2, but: Option<u32>, within: f32) -> Option<V2> {
        let far = |p: &&Person| length(sub(p.at, at));
        let others = self.people.iter().filter(|p| p.open && Some(p.id) != but);
        let close = others.filter(|p| far(p) < within);
        let nearest = close.min_by(|a, b| far(a).total_cmp(&far(b)).then(a.id.cmp(&b.id)));
        nearest.map(|p| p.at)
    }

    /// Un autre que celui qui tient la carcasse, près d'elle lui aussi, barre le chemin de cette bête.
    fn is_barred(&self, at: V2) -> bool {
        let mut others = self.about.iter().filter(|n| Some(n.id) != self.holder);
        others.any(|n| length(sub(n.at, at)) < ASIDE + SLACK)
    }

    /// `ease` : la distance d'écart de l'espèce, si elle en a une.
    pub(super) fn keep_off(&mut self, ease: Option<f32>) {
        self.keep = ease.map_or(STAND_OFF, |ease| ease.max(STAND_OFF));
    }

    /// Cette bête marque le temps d'arrêt avant sa dernière annonce.
    fn is_breathing(&self, id: u32) -> bool {
        self.vow.is_some_and(|vow| vow.id == id && vow.breath > 0.0)
    }

    /// Ce qu'une bête fait de ce joueur pendant la sortie, d'après ce que `reaction` en ferait. `many` :
    /// le groupe compte deux bêtes au moins.
    pub(super) fn verdict(
        &self,
        m: &Mind,
        kind: &Kind,
        many: bool,
        far: f32,
        player: &Player,
        reaction: Reaction,
    ) -> Reaction {
        let same = m.foe_id == player.id;
        // Elle rend une morsure, même si elle court depuis plus longtemps qu'elle ne nous en veut.
        let answers = m.resents(player.id) || (same && m.answers && m.pressing > 0.0);
        if reaction == Reaction::Flee || answers {
            return reaction;
        }
        // Craintive, sociable ou en paix avec nous, elle attend.
        let fierce = matches!(
            kind.temperament,
            Temperament::Territorial | Temperament::Hunting
        );
        let dares = fierce && !at_peace(kind) && (kind.gap >= 1 || (kind.gap == 0 && many));
        let runs = same && m.pressing > 0.0;
        let holds = self.holder == Some(player.id);
        // Près d'elle, celui qui tient la carcasse compte toujours ; un autre, si elle menace déjà, même loin
        // de la carcasse.
        let comes = far < TOO_CLOSE && (holds || m.warned > 0.0);
        let open = !player.sheltered && !player.in_water;
        let close = self.holder.is_some() && open && (comes || (runs && far < TOO_CLOSE));
        let counts = close || self.about.iter().any(|near| near.id == player.id);
        if !counts || !dares || m.rest > 0.0 {
            return Reaction::Ignore;
        }
        let vowed = (self.vow).is_some_and(|vow| vow.id == m.id && vow.on == player.id);
        // En route, elle vient d'abord jusqu'à sa distance. Arrêtée par la carcasse, ou par un autre joueur,
        // elle est arrivée.
        let by = (kind.build).is_some_and(|build| self.is_by(m.at, build.radius));
        let blocked = by || self.is_barred(m.at);
        let reach = if blocked {
            f32::MAX
        } else if m.pace > 0.0 {
            STAND_OFF + SLACK
        } else {
            CLOSE_IN
        };
        if (far > reach && !runs && !vowed) || self.is_breathing(m.id) {
            return Reaction::Ignore;
        }
        // À force égale, une seule charge par sortie.
        let spent = kind.gap == 0 && self.plates[(m.id % MOST) as usize].spent;
        // Trop près d'un autre, elle s'en écarte avant de se mettre à menacer : il ne s'est pas approché d'elle.
        let steps = m.warned <= 0.0 && self.beside(m.at, Some(player.id), ASIDE).is_some();
        if !spent && (runs || vowed || comes) {
            Reaction::Charge
        } else if !steps && (holds || (same && m.warned > 0.0)) {
            Reaction::Threaten
        } else {
            Reaction::Ignore
        }
    }

    /// Cette bête ne se détourne pas de cette autre : la carcasse qu'elle vise et, près d'elle, les siennes.
    /// Les corps s'arrêtent d'eux-mêmes (`bodies.rs`).
    pub(super) fn overlooks(&self, m: &Mind, other: u32) -> bool {
        let close = || self.rim_gap(m.at) < HERE;
        self.is_out()
            && (other == self.flesh.carcass.id
                || (self.holder.is_none() && other / MOST == m.id / MOST && close()))
    }

    pub(super) fn trek(&self) -> f32 {
        self.trek
    }
}

impl Herd {
    /// La carcasse vers laquelle il va, ou où il mange. Rien s'il n'a plus de vivante.
    pub fn target(&self) -> Option<Which> {
        self.up().next()?;
        self.errand.as_ref()?.target()
    }

    /// En sortie, retour compris.
    pub fn is_out(&self) -> bool {
        self.errand.is_some()
    }

    /// Rien ne le retient : au calme, et aucune des siennes n'en a après le joueur.
    pub fn is_free(&self) -> bool {
        let busy =
            |m: &Mind| m.reaction.presses() || m.reaction == Reaction::Flee || m.struck > 0.0;
        self.errand.is_none()
            && !self.leaving
            && matches!(self.mood, Mood::Calm | Mood::Shift)
            && self.up().next().is_some()
            && !self.up().any(busy)
    }

    /// La carcasse la plus proche d'une de ses bêtes, que `fits` admet, et à combien d'elle, en mm.
    pub fn nearest_flesh(
        &self,
        hunt: &Hunt,
        within_mm: i32,
        fits: impl Fn(&Carcass) -> bool,
    ) -> Option<(i32, Found)> {
        let found = self.up().filter_map(|m| {
            let at = self.world(m.at);
            let found = hunt.nearest_flesh(at, within_mm, &fits)?;
            Some((apart(at, found.carcass.at).length(), found))
        });
        found.min_by_key(|(far, found)| (*far, found.carcass.id))
    }

    pub fn set_out(&mut self, flesh: Found) {
        self.errand = Some(Errand::new(flesh, self.rel(flesh.carcass.at)));
        self.homing = false;
        // Une charge d'avant le départ ne compte pas dans la sortie, sauf celle que doit une plaie.
        for mind in self.up_mut().filter(|m| !m.hurt) {
            mind.charged = false;
        }
    }

    /// Sa carcasse est vidée, ou n'est plus là : il rentre. Sur le retour, elle ne compte plus : revenir encore
    /// sur ses pas remettrait ses essais à zéro, et la sortie ne finirait jamais.
    pub fn refresh(&mut self, hunt: &Hunt) {
        if let Some(errand) = self.errand.as_mut().filter(|errand| errand.is_out()) {
            let old = errand.flesh.carcass;
            let same = |c: &Carcass| c.which() == old.which();
            if hunt.nearest_flesh(old.at, 0, same).is_none() {
                errand.turn_back();
            }
        }
    }

    /// Il s'endort : ce qu'il a mangé et où il allait se gardent.
    pub fn pause(&mut self) -> Option<Errand> {
        let mut errand = self.errand.take()?;
        for plate in &mut errand.plates {
            // Ses dents ne tiennent plus rien : l'appelant lâche pour elle.
            *plate = Plate {
                eaten: plate.eaten,
                quit: plate.quit,
                spent: plate.spent,
                ..Plate::default()
            };
        }
        errand.release();
        (errand.nearest, errand.vain) = (f32::MAX, 0.0);
        Some(errand)
    }

    pub fn resume(&mut self, errand: Errand) {
        self.errand = Some(errand);
    }

    /// Un joueur vient de mordre l'une des siennes : elles répondent comme toujours (spec 026, règles 21 à
    /// 25), puis le groupe rentre.
    pub(super) fn break_truce(&mut self) {
        if let Some(errand) = self.errand.as_mut().filter(|errand| errand.is_out()) {
            errand.turn_back();
        }
    }

    /// Il est resté 20 s sous la menace : la plus proche de celles qui le menacent va le charger. Celle qui
    /// ne le peut plus (trop loin, blessée, morte) laisse la place à une autre.
    pub(super) fn vow(&mut self, kind: &Kind, players: &[Player]) {
        let Some(errand) = &self.errand else {
            return;
        };
        let keeps = errand.vow.is_some_and(|vow| {
            let mut all = self.up();
            vow.breath > 0.0 || all.any(|m| m.id == vow.id && m.reaction.presses())
        });
        if keeps {
            return;
        }
        let bold = |near: &Near| {
            kind.gap >= 1 && player_by(players, near.id).is_some_and(|p| p.day >= BOLD_DAY)
        };
        let stays = (errand.staying()).filter(|near| errand.stayed >= PATIENCE && bold(near));
        let threatens = |m: &&Mind| m.reaction == Reaction::Threaten && m.warned > 0.0;
        let next = stays.and_then(|near| {
            let far = |m: &Mind| length(sub(near.at, m.at));
            let all = self.up().filter(threatens);
            let first = all.min_by(|a, b| far(a).total_cmp(&far(b)).then(a.id.cmp(&b.id)))?;
            Some(Vow {
                id: first.id,
                on: near.id,
                breath: BREATH,
                from: near.gap,
            })
        });
        let Some(errand) = &mut self.errand else {
            return;
        };
        errand.vow = next;
        let leaves = |m: &&mut Mind| next.is_some_and(|vow| vow.id == m.id);
        if let Some(mind) = self.up_mut().find(leaves) {
            mind.reaction = Reaction::Ignore;
        }
    }

    /// Deux menaces au plus par groupe, sans limite en Rude : celles qui pressent déjà, puis les plus
    /// proches. Celle qui va charger garde sa place, même pendant son temps d'arrêt.
    pub(super) fn hold_back(&mut self, temper: Temper) {
        let vow = self.errand.as_ref().and_then(|errand| errand.vow);
        let vowed = |id: u32| vow.is_some_and(|vow| vow.id == id);
        let mut pressing: Vec<_> = (self.pressing())
            .filter(|(_, _, id, reaction)| reaction.presses() && !vowed(*id))
            .map(|(fresh, far, id, _)| (fresh, far, id))
            .collect();
        pressing.sort_unstable();
        let most = Pressure::of(1, temper).most as usize - usize::from(vow.is_some());
        for (.., id) in pressing.into_iter().skip(most) {
            let more = self.up_mut().find(|m| m.id == id && m.struck <= 0.0);
            if let Some(mind) = more {
                mind.reaction = Reaction::Ignore;
            }
        }
    }

    /// L'humeur pendant une sortie. Une fuite la finit : il ne reste qu'à rentrer. Sur le retour, chaque
    /// nouvelle fuite compte comme un essai : devant un joueur qui reste en travers, il finit par renoncer.
    pub(super) fn follow_errand(&mut self, delta: f32, build: &Build, errand: &mut Errand) {
        let fled = self.mood == Mood::Flight;
        if self.flees(delta) {
            if errand.is_out() {
                errand.turn_back();
            } else if !fled {
                errand.tries += 1;
            }
            return;
        }
        if self.mood == Mood::Wary && self.clock < REGROUP {
            return;
        }
        match errand.leg {
            Leg::Out => {
                self.leaving = false;
                self.enter(Mood::Feed);
                self.seat(build, errand);
            }
            // Celles qui rendent une morsure finissent d'abord.
            Leg::Back if self.up().any(|m| m.struck > 0.0 || m.pressing > 0.0) => {
                self.enter(Mood::Wary);
            }
            Leg::Back if self.mood == Mood::Shift && self.leaving => {}
            Leg::Back => self.head_home(build, errand),
        }
    }

    /// D'une traite jusqu'à sa place, si loin qu'elle soit. Celle qui doit rendre une morsure la rend.
    fn head_home(&mut self, build: &Build, errand: &mut Errand) {
        // Il marchait peut-être déjà vers un autre coin.
        self.enter(Mood::Calm);
        self.enter(Mood::Shift);
        (self.corner, self.leaving, self.homing) = (self.home, true, true);
        let far = length(sub(self.home, self.inmost()));
        errand.trek = (2.0 * far / build.stroll().max(0.1)).max(TREK) + TREK_MORE;
        for rank in 0..self.minds.len() {
            let goal = self.slot(rank, build);
            let mind = &mut self.minds[rank];
            if !mind.is_up() {
                continue;
            }
            if mind.struck <= 0.0 {
                mind.forget();
                mind.stand(Posture::Watch);
            }
            mind.goal = Some(goal);
        }
    }

    /// Un essai de retour s'est arrêté là. Vrai s'il est rentré.
    pub(super) fn is_back(&self, errand: &mut Errand) -> bool {
        errand.tries += 1;
        errand.leg == Leg::Back && length(sub(self.home, self.inmost())) <= HOME
    }

    /// Une place à chacune, la plus proche d'elle : le long des flancs d'abord, aux bouts quand ils sont
    /// pleins. Les autres attendent qu'une place se libère.
    fn seat(&self, build: &Build, errand: &mut Errand) {
        let held = errand.holder.is_some();
        let mut coming = Vec::new();
        for (rank, mind) in self.minds.iter().enumerate() {
            // Un joueur est venu près de sa place pendant qu'elle y allait : elle en prend une autre.
            let beset = |seat| (errand.beside(add(errand.spot, seat, 1.0), None, ASIDE)).is_some();
            let walks = mind.posture != Posture::Feed;
            let moves = walks && errand.plates[rank].seat.is_some_and(beset);
            let plate = &mut errand.plates[rank];
            let waits = held || !mind.is_up() || plate.is_done();
            if waits || moves {
                plate.seat = None;
            }
            if !waits && plate.seat.is_none() {
                let from = sub(mind.at, errand.spot);
                coming.push(((length(from) * 1_000.0) as i32, rank, from));
            }
        }
        if coming.is_empty() {
            return;
        }
        coming.sort_by_key(|(far, rank, _)| (*far, *rank));
        let wide = 0.95 * Trunk::wide(build);
        let [flanks, ends] = errand.trunk.seats(build);
        let mut taken: Vec<V2> = errand.plates.iter().filter_map(|p| p.seat).collect();
        for (_, rank, from) in coming {
            let free = |at: &&V2| {
                let apart = taken.iter().all(|t| length(sub(*t, **at)) >= wide);
                apart && (errand.beside(add(errand.spot, **at, 1.0), None, ASIDE)).is_none()
            };
            let far = |at: &V2| length(sub(*at, from));
            let nearest = |seats: &[V2]| {
                let free = seats.iter().filter(free);
                free.min_by(|a, b| far(a).total_cmp(&far(b))).copied()
            };
            let seat = nearest(&flanks).or_else(|| nearest(&ends));
            taken.extend(seat);
            errand.plates[rank].seat = seat;
        }
    }

    /// Une bête en route vers la carcasse, à table, ou qui attend.
    pub(super) fn dine<T: Terrain>(&self, m: &mut Mind, errand: &Errand, on: &mut Turn<T>) {
        let (trunk, spot) = (errand.trunk, errand.spot);
        let plate = errand.plates[(m.id % MOST) as usize];
        if self.clock < m.reflex {
            return look_at(m, spot);
        }
        if !on.leave_bad_ground(m, self.home) {
            return;
        }
        if errand.is_breathing(m.id) {
            return m.watch(errand.foe);
        }
        if errand.holder.is_some() {
            return self.stand_off(m, errand, on);
        }
        let build = on.build;
        let to = sub(spot, m.at);
        let far = length(to);
        let trot = (TROT * build.sprint).max(build.stroll());
        let Some(seat) = plate.seat.filter(|_| !plate.is_done()) else {
            // Derrière les autres, tête levée.
            let keep = ring(widest(&errand.flesh), build) + build.radius + BACK;
            let band = if m.pace > 0.0 { 0.3 } else { 1.5 };
            if (far - keep).abs() <= band {
                return look_at(m, spot);
            }
            let wish = if far > keep { to } else { to.map(|v| -v) };
            let speed = if far > keep + HERE {
                trot
            } else {
                build.stroll()
            };
            m.posture = Posture::Walk;
            m.gaze = Gaze::Ahead;
            m.go(wish, speed, on.around, on.eyes, on.delta);
            return;
        };
        let from = sub(m.at, spot);
        let off = length(sub(seat, from));
        // Du museau au tronc.
        let gap = trunk.gap(from) - build.radius;
        let close = gap <= stretch(build.leg);
        let near = settle(build.leg);
        let stays = m.posture == Posture::Feed && (close || plate.grip.is_some());
        let mut sits = off <= near || stays;
        if !sits {
            let speed = if gap > HERE { trot } else { build.stroll() };
            let wish = trunk.round(from, seat, build);
            m.posture = Posture::Walk;
            m.gaze = Gaze::Ahead;
            let goes = m.go(wish, speed.min(0.3 + off), on.around, on.eyes, on.delta);
            if !goes && gap < HERE {
                // Une voisine ou la morte l'arrête, pas un mur : elle mange d'ici si elle y atteint, et si
                // personne n'est contre elle.
                m.shunned.clear();
                m.bumped = false;
                sits = close && errand.beside(m.at, None, TOO_CLOSE + 0.5 * SLACK).is_none();
            }
        }
        if sits {
            m.stand(Posture::Feed);
            m.course = trunk.facing(from);
            m.gaze = Gaze::Ahead;
            m.since_look = 0.0;
        }
    }

    /// Devant le joueur qui tient la carcasse, celle qui ne menace pas : à distance de lui, et à l'écart de
    /// tout autre, tête levée.
    fn stand_off<T: Terrain>(&self, m: &mut Mind, errand: &Errand, on: &mut Turn<T>) {
        let build = on.build;
        let away = sub(m.at, errand.foe);
        let far = length(away);
        let keep = errand.keep;
        let (near, distant) = if m.pace > 0.0 {
            (keep, keep + 0.3)
        } else {
            (keep - SLACK, CLOSE_IN.max(keep + SLACK))
        };
        let short = !errand.is_by(m.at, build.radius) && !errand.is_barred(m.at);
        let aside = if m.pace > 0.0 { ASIDE + 0.3 } else { ASIDE };
        let other = errand.beside(m.at, errand.holder, aside);
        let mut off = (far - keep).abs();
        let wish = if let Some(other) = other {
            let from = sub(m.at, other);
            off = aside - length(from);
            // Des deux à la fois, s'il est trop près des deux.
            add(unit(from), unit(away), if far < near { 1.0 } else { 0.0 })
        } else if far < near {
            away
        } else if far > distant && short {
            sub(errand.spot, m.at)
        } else {
            return m.watch(errand.foe);
        };
        let trot = (TROT * build.sprint).max(build.stroll());
        let speed = trot.min(0.5 + off);
        m.posture = Posture::Walk;
        m.gaze = Gaze::Player(errand.foe);
        m.since_look = 0.0;
        m.go(wish, speed, on.around, on.eyes, on.delta);
    }

    /// À la fin d'un pas : a-t-il fini, se lasse-t-il, avance-t-il encore ?
    pub(super) fn judge_errand(&self, delta: f32, build: &Build, errand: &mut Errand) {
        if !errand.is_out() {
            return;
        }
        let charges = self.up().any(|m| m.pressing > 0.0);
        if charges || self.up().any(|m| m.strikes) {
            // Après une charge, le compte repart de zéro. Celle qui frappe dès sa première image est déjà finie.
            errand.let_off();
        }
        for mind in self.up() {
            errand.plates[(mind.id % MOST) as usize].spent |= mind.charged;
        }
        let near = self.up().map(|m| errand.rim_gap(m.at));
        let near = near.fold(f32::MAX, f32::min) - build.radius;
        let (foe, faces) = (errand.foe, CLOSE_IN.max(errand.keep + SLACK));
        let faced = |m: &Mind| length(sub(m.at, foe)) <= faces || errand.is_barred(m.at);
        let held = errand.holder.is_some();
        let arrives = near <= HERE || (held && self.up().any(faced));
        errand.arrived |= arrives;
        let waits = errand.arrived && held;
        let grips = errand.plates.iter().any(|plate| plate.grip.is_some());
        if waits && !grips {
            errand.unfed += delta;
        }
        if waits || grips || self.up().any(|m| m.posture == Posture::Feed) {
            // Aller à table, ou à une autre place, sera un nouveau trajet.
            (errand.nearest, errand.vain) = (f32::MAX, 0.0);
        } else if near < errand.nearest - 1.0 {
            (errand.nearest, errand.vain) = (near, 0.0);
        } else if self.mood == Mood::Feed {
            errand.vain += delta;
        }
        let done = |m: &Mind| errand.plates[(m.id % MOST) as usize].is_done();
        let ends = self.up().all(done) || errand.unfed > UNFED || errand.vain > STUCK;
        // Une charge partie va à son terme : il rentre après elle.
        if ends && !charges {
            errand.turn_back();
        }
    }

    /// Les corps supposés de celles à table que l'écran ne montre pas : la taille que connaît la conduite, sur un
    /// sol plat.
    pub fn unposed<'a>(
        &'a self,
        shapes: &'a [Shape],
        build: &'a Build,
    ) -> impl Iterator<Item = Shape> + 'a {
        let eats = self.up().filter(|m| m.posture == Posture::Feed);
        let unposed = eats.filter(move |m| shapes.iter().all(|shape| shape.id != m.id));
        unposed.map(move |m| Shape {
            id: m.id,
            at: self.world(m.at),
            heading: m.heading,
            front: build.radius,
            back: build.radius,
            girth: 0.35 * build.radius,
            radius: build.radius,
            feet: 0.0,
            lift: 0.0,
            tall: 1.5 * build.leg,
        })
    }

    /// Après le pas des bêtes : les prises finies nourrissent, et qui est à table, gueule vide, attend la
    /// suivante ou renonce. `ends` : toutes les fins de prise de cette image ; `eater` : une bête, telle que
    /// la règle de la chair la lit.
    pub fn chew(
        &mut self,
        delta: f32,
        hunt: &Hunt,
        ends: &[End],
        eater: impl Fn(u32) -> Option<Eater>,
    ) {
        let Some(errand) = self.errand.as_mut().filter(|errand| errand.is_out()) else {
            return;
        };
        let on = errand.flesh.carcass.which();
        for mind in &self.minds {
            let (trunk, spot) = (errand.trunk, errand.spot);
            let plate = &mut errand.plates[(mind.id % MOST) as usize];
            if let Some(no) = plate.grip {
                if hunt.grip_of(mind.id).is_some_and(|grip| grip.grip_no == no) {
                    continue;
                }
                plate.grip = None;
                let end = ends.iter().find(|end| end.grip_no == no);
                if let Some(Fate::Gave { meal_ppm, .. }) = end.map(|end| end.fate) {
                    plate.eaten += u64::from(meal_ppm);
                    errand.unfed = 0.0;
                }
            }
            // La règle compte aussi la tête et les pattes ; le geste, le tronc seul, et une fois tournée.
            let near = |eater: &Eater| {
                let muzzle = add(mind.at, toward(eater.shape.heading), eater.shape.front);
                let leg = f32::from(eater.feeder.hip_mm) / 1_000.0;
                // Cinq centimètres de plus qu'assise : elle se tourne en mangeant.
                trunk.gap(sub(muzzle, spot)) <= stretch(leg) + 0.05
            };
            plate.reaches = plate.seat.is_some()
                && eater(mind.id).is_some_and(|e| near(&e) && hunt.is_in_reach(&e, on));
            let waits = mind.posture == Posture::Feed && !plate.is_done();
            let empty = waits && hunt.can_grip(mind.id);
            plate.asks = empty && plate.reaches;
            if empty {
                plate.waited += delta;
                plate.quit = plate.waited > NO_PLACE;
            }
        }
    }

    pub fn meal(&self, id: u32) -> Option<Meal> {
        let errand = self.errand.as_ref().filter(|errand| errand.is_out())?;
        self.rank(id).filter(|m| m.posture == Posture::Feed)?;
        let plate = errand.plates[(id % MOST) as usize];
        Some(Meal {
            on: errand.flesh.carcass.which(),
            asks: plate.asks,
            grips: plate.grip.is_some(),
        })
    }

    /// Ses dents tiennent, sous ce numéro de prise ; rien : son geste a raté, elle renonce.
    pub fn served(&mut self, id: u32, grip: Option<u32>) {
        if let Some(errand) = &mut self.errand {
            let plate = &mut errand.plates[(id % MOST) as usize];
            (plate.asks, plate.grip, plate.waited) = (false, grip, 0.0);
            plate.quit = grip.is_none();
        }
    }
}

fn player_by(players: &[Player], id: u32) -> Option<&Player> {
    players.iter().find(|p| p.id == id)
}

/// Le plus proche de la carcasse, puis le plus petit numéro.
fn nearest_of<'a>(all: impl Iterator<Item = &'a Near>) -> Option<&'a Near> {
    all.min_by(|a, b| a.gap.total_cmp(&b.gap).then(a.id.cmp(&b.id)))
}

/// Arrêtée, tête levée vers cette place.
fn look_at(m: &mut Mind, at: V2) {
    m.stand(Posture::Watch);
    m.gaze = Gaze::Afar(at);
    m.since_look = 0.0;
    let to = heading_of(sub(at, m.at));
    if turn(m.heading, to).abs() > 1.2 {
        m.course = to;
    }
}
