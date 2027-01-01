//! La prise sur une carcasse (spec 054, annexe, § 3 et 5) : elle tient, puis cède ou lâche.
//!
//! Une seule horloge, celle de [`Hunt::pull`]. Le joueur, un bot et une bête passent par les mêmes appels.
//! Toute prise finit une fois, et une seule, dans la file de [`Hunt::take_ends`].

use super::flesh::{factor_pm, Flesh, Layer, Place};
use super::{is_sound, micros, offset, offset_mm, Carcass, Hunt, Shape, LONG_REACH, REACH, SPREAD};
use crate::herds::way::{add, dot, length, toward, V2};
use crate::herds::{is_player, Herds};
use crate::Vec2;
use creature_core::carrion::{flank, FleshTable, Mouth, MouthShape, BEARINGS};
use std::sync::Arc;

// ---------------------------------------------------------------- à régler

/// Un à-coup, en µs.
pub const TUG: u32 = 900_000;
/// De la fin d'une prise à la suivante du même mangeur, en µs : il mâche et avale.
pub const SWALLOW: u32 = 3_000_000;
/// Une bête sans place pendant ce temps renonce, en µs, sans compter [`SWALLOW`]. À l'appelant de le tenir.
pub const GIVE_UP: u32 = 12_000_000;
/// Le cou se tend : la portée gagne cette part de la hauteur de hanche.
const STRETCH: f32 = 0.6;
/// Pour garder la prise : tant de fois la portée, dans toutes les directions.
const SLACK: f32 = 1.5;

/// Bouchées de base d'un repas, qui pèse un huitième du mangeur : `Herds::mouthful_g(masse, BITES)`.
pub const BITES: u8 = 3;
/// Un repas entier, en millionièmes.
pub const MEAL_PPM: u64 = 1_000_000;

/// Dernières fins gardées, une par mangeur.
const MOST_ENDS: usize = 64;
/// Fins en attente d'être lues. Au-delà, le plus ancien refus s'oublie, ou la plus ancienne fin.
const MOST_TOLD: usize = 256;
/// Pas du contact entre la gueule et le bord du corps couché, en mètres, et nombre de pas au plus.
const GRAIN: f32 = 0.05;
const MOST_GRAINS: f32 = 400.0;

// ---------------------------------------------------------------- les types

/// Ce que le corps d'un mangeur donne à la règle : par espèce, et pour chaque joueur.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Feeder {
    pub mouth: Mouth,
    pub mass_g: u64,
    /// Bouchée de base, à l'allure de la partie : `Herds::mouthful_g(mass_g, BITES)`.
    pub base_g: u64,
    /// Hauteur de hanche.
    pub hip_mm: u16,
    /// Son régime prend la chair.
    pub eats_flesh: bool,
}

impl Feeder {
    /// Avec la bouchée de l'allure de cette partie. À refaire si la masse change.
    pub fn new(herds: &Herds, mouth: Mouth, mass_g: u64, hip_mm: u16, eats_flesh: bool) -> Self {
        Self {
            mouth,
            mass_g,
            base_g: herds.mouthful_g(mass_g, BITES),
            hip_mm,
            eats_flesh,
        }
    }
}

/// Un mangeur à cet instant ([`Hunt::eater`]).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Eater {
    pub shape: Shape,
    pub feeder: Feeder,
}

/// Une carcasse : le numéro d'une bête ressert, le jour tranche.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub struct Which {
    pub id: u32,
    pub day: u32,
}

/// L'état d'une prise, à lire à chaque pas.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Grip {
    /// Croît toujours.
    pub grip_no: u32,
    pub eater: u32,
    pub on: Which,
    pub place: Place,
    /// L'à-coup en cours, à partir de 0, sur `tugs`, de 1 à 4.
    pub tug: u8,
    pub tugs: u8,
    /// Dans l'à-coup, de 0 à 1000.
    pub pull_pm: u16,
    /// Sous les dents quand la prise a commencé, et si c'est de la peau épaisse : fixés jusqu'à la fin.
    /// `thick` est toujours faux dans la chair ou sur l'os.
    pub layer: Layer,
    pub thick: bool,
    /// L'empreinte que la gueule pose, déjà bornée par l'os (règle 5) : celle de la bouchée neuve ou de la
    /// marque qu'elle laissera. Une bouchée posée de biais sur un os peut encore s'élargir en cédant. Dans un creux
    /// ouvert, la sienne, pas le creux entier. Fixée au départ ; nulle pour un refus.
    pub wide_mm: u16,
    pub long_mm: u16,
    pub mouth: MouthShape,
}

/// Un seul compteur pour les prises et pour la chair : deux changements n'ont jamais le même numéro.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(super) struct Numbers {
    last: u32,
    /// Celui du dernier changement de la liste des carcasses ou d'une chair.
    listed: u32,
}

impl Numbers {
    fn next(&mut self) -> u32 {
        self.last += 1;
        self.last
    }

    /// La liste ou une chair vient de changer. Le seul endroit qui le note.
    fn changed(&mut self) -> u32 {
        self.listed = self.next();
        self.listed
    }
}

/// Pourquoi une prise a lâché, ou n'a pas pris.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Why {
    /// [`Hunt::let_go`] : touche relâchée, fuite, menace, coup reçu par un joueur, mort.
    Released = 0,
    /// Une bête vient d'être mordue, ou tuée.
    Hurt = 1,
    /// La gueule est trop loin, ou tournée ailleurs.
    Far = 2,
    /// Plus de chair : un autre a pris la dernière.
    Emptied = 3,
    /// Plus de carcasse de ce numéro et de ce jour.
    Gone = 4,
    /// Son espèce n'a pas de table, ou pas encore.
    Unknown = 5,
    /// Ce régime ne prend pas la chair.
    Diet = 6,
    /// Il avale encore, ou sa gueule mord.
    Busy = 7,
    /// La place n'est pas sur la peau.
    Place = 8,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Fate {
    /// Cédé. Le mangeur se nourrit au même pas : `meal_ppm`, en millionièmes de repas, à donner à
    /// `Wild::feed_flesh` pour un joueur.
    Gave {
        /// La bouchée sous la gueule. Rien sur un os sans épaisseur de chair, ou déjà vidé par un autre.
        rank: Option<u8>,
        /// La lanière de cette bouchée, celle du lambeau : 0 pour une bouche en trou.
        torn_mm: u16,
        grams: u64,
        meal_ppm: u32,
    },
    /// Lâché, avec le rang de la marque de dents, s'il y en a une.
    LetGo { mark: Option<u8>, why: Why },
}

/// Comment une prise a fini. Un refus n'a jamais commencé : `tugs` y vaut 0, rien ne se joue, et il ne se lit
/// que dans la file de [`Hunt::take_ends`].
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct End {
    pub grip_no: u32,
    pub eater: u32,
    pub on: Which,
    pub place: Place,
    /// L'à-coup où elle a fini, sur `tugs`.
    pub tug: u8,
    pub tugs: u8,
    pub layer: Layer,
    pub thick: bool,
    /// Comme dans [`Grip`].
    pub wide_mm: u16,
    pub long_mm: u16,
    pub mouth: MouthShape,
    pub fate: Fate,
}

impl End {
    /// La prise n'a pas commencé.
    pub fn is_refusal(&self) -> bool {
        self.tugs == 0
    }
}

/// La carcasse la plus proche où il reste de la chair.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Found {
    /// Numéro, jour, place, cap, côté, grammes.
    pub carcass: Carcass,
    /// Bord du corps couché, une direction tous les 30° (`FleshTable::lying_mm`).
    pub lying_mm: [u16; BEARINGS],
    /// Pas écoulés depuis la mort.
    pub age: u32,
}

/// Une prise en cours.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Held {
    /// `tug` et `pull_pm` se lisent dans `since`.
    grip: Grip,
    /// µs depuis le début de la prise.
    since: u32,
    /// Ce que la bouchée prendra, s'il en reste assez.
    grams: u64,
    feeder: Feeder,
}

impl Held {
    fn lasts(&self) -> u32 {
        u32::from(self.grip.tugs) * TUG
    }

    fn told(&self) -> Grip {
        let since = self.since.min(self.lasts() - 1);
        Grip {
            tug: (since / TUG) as u8,
            pull_pm: (since % TUG / (TUG / 1_000)) as u16,
            ..self.grip
        }
    }
}

impl Carcass {
    pub fn which(&self) -> Which {
        Which {
            id: self.id,
            day: self.day,
        }
    }
}

// ---------------------------------------------------------------- les corps

impl Hunt {
    /// Ce que cette espèce est pour la règle : comment elle mange, et ce qu'elle laisse à manger. À donner
    /// quand elle prend corps. Une carcasse déjà couchée reçoit la table ; celle qui en a une la garde. Faux
    /// si la table est fausse : elle est refusée, le reste est pris.
    #[must_use]
    pub fn set_species(
        &mut self,
        species: u32,
        feeder: Feeder,
        table: Option<Arc<FleshTable>>,
    ) -> bool {
        self.feeders.insert(species, feeder);
        let Some(table) = table else {
            return true;
        };
        if !table.is_sound() {
            return false;
        }
        for carcass in self.carcasses.iter().filter(|c| c.species == species) {
            if let Some(flesh) = self.flesh.get_mut(&carcass.id) {
                if flesh.learn(&table) {
                    flesh.count = self.numbers.changed();
                }
            }
        }
        self.tables.insert(species, table);
        true
    }

    /// Le corps de ce joueur. À redonner quand sa peau change.
    pub fn set_player(&mut self, id: u32, feeder: Feeder) {
        self.players.insert(id, feeder);
    }

    /// Ce corps, en mangeur. `species` ne sert que pour une bête. Rien tant que son corps n'est pas donné.
    pub fn eater(&self, shape: &Shape, species: u32) -> Option<Eater> {
        let feeder = if is_player(shape.id) {
            self.players.get(&shape.id)
        } else {
            self.feeders.get(&species)
        };
        feeder.map(|feeder| Eater {
            shape: *shape,
            feeder: *feeder,
        })
    }

    /// Bouge dès qu'une carcasse arrive, s'en va ou change de chair ; jamais pour une prise qui commence, un
    /// refus ou un à-coup. Tant qu'il n'a pas bougé, la liste des carcasses n'est pas à relire.
    pub fn flesh_count(&self) -> u32 {
        self.numbers.listed
    }

    /// Ses bouchées, sa maigreur, son âge, son compteur.
    pub fn flesh(&self, on: Which) -> Option<&Flesh> {
        self.lying(on).ok().map(|(_, flesh)| flesh)
    }

    /// La chair qui reste, de 1000 à 0 ; 0 seulement quand il n'y en a plus.
    pub fn left_pm(&self, on: Which) -> u16 {
        self.lying(on).map_or(0, |(carcass, flesh)| {
            let whole = u128::from(flesh.start_g().max(1));
            (u128::from(carcass.grams) * 1_000).div_ceil(whole) as u16
        })
    }

    /// La plus proche, à `within_mm` au plus, où il reste de la chair et que `fits` admet ; à égalité, le
    /// plus petit numéro. Sans table, elle n'existe pas encore pour une gueule.
    pub fn nearest_flesh(
        &self,
        from: Vec2,
        within_mm: i32,
        fits: impl Fn(&Carcass) -> bool,
    ) -> Option<Found> {
        let far = |at: Vec2| {
            let [x, y] = offset_mm(from, at);
            x * x + y * y
        };
        let all = self.carcasses.iter().filter(|c| c.grams > 0 && fits(c));
        let close = all.filter(|c| far(c.at) <= i64::from(within_mm.max(0)).pow(2));
        let found = close.filter_map(|c| {
            let flesh = self.flesh.get(&c.id)?;
            Some(Found {
                carcass: *c,
                lying_mm: flesh.table()?.lying_mm[flank(c.side)],
                age: flesh.age(),
            })
        });
        found.min_by_key(|found| (far(found.carcass.at), found.carcass.id))
    }

    /// De ce point au bord du corps couché, pattes et queue comprises, en mètres ; négatif : dessus.
    pub fn edge_gap(&self, from: Vec2, on: Which) -> Option<f32> {
        let (carcass, flesh) = self.lying(on).ok()?;
        Some(gap(offset(carcass.at, from), carcass, flesh.table()?))
    }

    fn lying(&self, on: Which) -> Result<(&Carcass, &Flesh), Why> {
        let carcass = self.carcasses.iter().find(|c| c.which() == on);
        let carcass = carcass.ok_or(Why::Gone)?;
        let flesh = self.flesh.get(&on.id).ok_or(Why::Gone)?;
        Ok((carcass, flesh))
    }

    // ------------------------------------------------------------ la prise

    /// La place corrigée où faire descendre la gueule, sans rien commencer. Vidée ou contre le sol, elle
    /// glisse vers la plus proche qui convient. Sur de la peau neuve, la tête y cède vers le long de l'os, de
    /// 40° au plus, pour que sa lanière tienne sur le corps.
    ///
    /// Une à deux millisecondes : **une fois par gueule qui descend**, pas à chaque image. Et toujours depuis la
    /// place que l'on vise, jamais depuis celle qu'elle a rendue : la tête céderait encore.
    pub fn aim(&self, eater: &Eater, on: Which, place: Place) -> Result<Place, Why> {
        let (_, flesh) = self.offered(eater, on)?;
        let mouth = &eater.feeder.mouth;
        let place = flesh.slide(place, mouth).ok_or(Why::Place)?;
        Ok(flesh.yielded(place, mouth))
    }

    /// La place la plus charnue de son côté, hors du sol, sans tirage : pour une bête sans corps posé, et pour
    /// le joueur dont la gueule renonce à portée. Le côté passe par des sinus en `f32` : deux machines
    /// pourraient ne pas choisir la même, c'est le serveur qui tranche. La tête y cède, et le calcul coûte, comme
    /// pour [`Hunt::aim`] : pour savoir seulement s'il y a une place, [`Hunt::has_place`].
    pub fn any_place(&self, eater: &Eater, on: Which) -> Result<Place, Why> {
        let (carcass, flesh) = self.offered(eater, on)?;
        let from = offset(carcass.at, eater.shape.at);
        let [ahead, left] = axes(carcass).map(|way| (dot(from, way) * 1_000.0) as i64);
        // Couchée sur le flanc gauche, son dos est à sa gauche d'animal debout ; sur le droit, à sa droite.
        let up = if carcass.side > 0 { -left } else { left };
        let most = |v: i64| v.clamp(-100_000, 100_000);
        let mouth = &eater.feeder.mouth;
        let found = flesh.fattest([0, most(up), most(ahead)], mouth);
        Ok(flesh.yielded(found.ok_or(Why::Place)?, mouth))
    }

    /// [`Hunt::any_place`] rendrait-il une place ? Sans la chercher : à demander autant que l'on veut.
    pub fn has_place(&self, eater: &Eater, on: Which) -> bool {
        self.offered(eater, on)
            .is_ok_and(|(_, flesh)| flesh.has_skin())
    }

    /// Cette chair est-elle pour lui ? Sans regarder d'où il vient.
    fn offered(&self, eater: &Eater, on: Which) -> Result<(&Carcass, &Flesh), Why> {
        let (carcass, flesh) = self.lying(on)?;
        if !eater.feeder.eats_flesh {
            return Err(Why::Diet);
        }
        if carcass.grams == 0 {
            return Err(Why::Emptied);
        }
        flesh.table().ok_or(Why::Unknown)?;
        Ok((carcass, flesh))
    }

    /// Il a fini d'avaler, et ne tient ni ne mord rien.
    pub fn can_grip(&self, eater: u32) -> bool {
        !self.grips.contains_key(&eater) && !self.rests.contains_key(&eater) && self.is_ready(eater)
    }

    /// Assez près, et tourné vers elle, pour prendre.
    pub fn is_in_reach(&self, eater: &Eater, on: Which) -> bool {
        self.lying(on)
            .is_ok_and(|(carcass, flesh)| reaches(eater, carcass, flesh, false))
    }

    /// Les dents touchent, à la place qu'a rendue [`Hunt::aim`] ou [`Hunt::any_place`] : gardée telle quelle, la
    /// tête ne cède plus. Rend le numéro de la prise. **Un refus est une prise qui a déjà lâché**, sans marque, sans
    /// repos et sans à-coup : il n'entre que dans la file de [`Hunt::take_ends`], sous ce numéro. S'il tient déjà,
    /// rien ne change : c'est le numéro de la prise en cours.
    pub fn grip(&mut self, eater: &Eater, on: Which, place: Place) -> u32 {
        let id = eater.shape.id;
        if let Some(held) = self.grips.get(&id) {
            return held.grip.grip_no;
        }
        let grip_no = self.numbers.next();
        let started = self.start(eater, on, place);
        let mut grip = Grip {
            grip_no,
            eater: id,
            on,
            place,
            tug: 0,
            tugs: 0,
            pull_pm: 0,
            layer: Layer::Skin,
            thick: false,
            wide_mm: 0,
            long_mm: 0,
            mouth: eater.feeder.mouth.shape,
        };
        if let Ok((_, flesh)) = self.lying(on) {
            (grip.layer, grip.thick) = flesh.cover(&place);
        }
        match started {
            Ok((place, tugs, grams, [wide_mm, long_mm])) => {
                let held = Held {
                    grip: Grip {
                        place,
                        tugs,
                        wide_mm,
                        long_mm,
                        ..grip
                    },
                    since: 0,
                    grams,
                    feeder: eater.feeder,
                };
                self.ends.remove(&id);
                self.grips.insert(id, held);
            }
            Err(why) => {
                self.tell(grip, Fate::LetGo { mark: None, why });
            }
        }
        grip.grip_no
    }

    /// La place, le nombre d'à-coups, les grammes, puis la largeur et la longueur de l'empreinte.
    fn start(
        &self,
        eater: &Eater,
        on: Which,
        place: Place,
    ) -> Result<(Place, u8, u64, [u16; 2]), Why> {
        let (carcass, flesh) = self.offered(eater, on)?;
        if !self.can_grip(eater.shape.id) {
            return Err(Why::Busy);
        }
        if !reaches(eater, carcass, flesh, false) {
            return Err(Why::Far);
        }
        let place = flesh.checked(place).ok_or(Why::Place)?;
        let Feeder {
            mouth,
            mass_g,
            base_g,
            ..
        } = eater.feeder;
        let print = flesh.print(&place, &mouth).ok_or(Why::Place)?;
        let factor = factor_pm(print.mm3(), mass_g);
        let grams = (u128::from(base_g) * u128::from(factor) / 1_000).max(1);
        let grams = u64::try_from(grams).unwrap_or(u64::MAX);
        let (layer, thick) = flesh.cover(&place);
        let tugs = flesh.tugs(layer, thick, grams);
        Ok((place, tugs, grams, [print.wide_mm, print.long_mm]))
    }

    /// La prise en cours de ce mangeur.
    pub fn grip_of(&self, eater: u32) -> Option<Grip> {
        self.grips.get(&eater).map(Held::told)
    }

    /// Toutes, par numéro de mangeur.
    pub fn grips(&self) -> impl Iterator<Item = Grip> + '_ {
        self.grips.values().map(Held::told)
    }

    /// Toutes les fins depuis le dernier appel, dans l'ordre, d'où qu'elles viennent : cédé, lâché, refusé,
    /// mordu, carcasse partie. À vider **une fois par image**, par un seul lecteur : c'est ici que l'on
    /// nourrit, et c'est ici que l'écran et le son apprennent une fin.
    pub fn take_ends(&mut self) -> Vec<End> {
        std::mem::take(&mut self.told)
    }

    /// Comment sa dernière vraie prise a fini ; rien pendant la suivante. **Jamais un refus** : il ne vit que dans
    /// la file de [`Hunt::take_ends`], et qui attendrait ici son numéro attendrait sans fin. Pour regarder, pas
    /// pour nourrir : elle se relit d'une image à l'autre.
    pub fn end_of(&self, eater: u32) -> Option<&End> {
        self.ends.get(&eater)
    }

    /// Il lâche : touche relâchée, fuite, menace, coup reçu, mort. Vrai s'il tenait.
    pub fn let_go(&mut self, eater: u32) -> bool {
        self.drop_grip(eater, Why::Released)
    }

    /// Le temps des prises. À appeler **une fois par image**, après [`Hunt::snap`], par celui qui mène les
    /// bêtes. `bodies` : les corps de l'image, joueurs compris. Un joueur qui n'y est pas lâche ; une bête, dont
    /// le groupe peut manquer une image, n'est pas vérifiée. Les prises finies vont à [`Hunt::take_ends`] dans
    /// l'ordre : l'instant exact, puis le plus petit numéro de mangeur.
    pub fn pull(&mut self, delta: f32, bodies: &[Shape]) {
        let step = micros(delta);
        self.rests.retain(|_, left| {
            *left = left.saturating_sub(step);
            *left > 0
        });
        let gone: Vec<u32> = (self.grips.values())
            .filter(|held| {
                let shape = bodies.iter().find(|shape| shape.id == held.grip.eater);
                match shape {
                    Some(shape) => !self.holds_on(held, shape),
                    None => is_player(held.grip.eater),
                }
            })
            .map(|held| held.grip.eater)
            .collect();
        for eater in gone {
            self.drop_grip(eater, Why::Far);
        }
        let mut done = Vec::new();
        for (eater, held) in &mut self.grips {
            let before = held.since;
            held.since = before.saturating_add(step);
            if held.since >= held.lasts() {
                done.push((held.lasts() - before, *eater));
            }
        }
        done.sort_unstable();
        for (at, eater) in done {
            // Un autre a pu prendre la dernière chair, dans cette image.
            if let Some(held) = self.grips.remove(&eater) {
                self.rests
                    .insert(eater, SWALLOW - (step - at).min(SWALLOW - 1));
                self.give(&held);
            }
        }
    }

    fn holds_on(&self, held: &Held, shape: &Shape) -> bool {
        let eater = Eater {
            shape: *shape,
            feeder: held.feeder,
        };
        self.lying(held.grip.on)
            .is_ok_and(|(carcass, flesh)| reaches(&eater, carcass, flesh, true))
    }

    /// La prise cède ; ceux à qui il ne reste rien lâchent après elle.
    fn give(&mut self, held: &Held) {
        let Grip {
            grip_no, on, place, ..
        } = held.grip;
        let carcass = self.carcasses.iter_mut().find(|c| c.which() == on);
        let taken = carcass
            .zip(self.flesh.get_mut(&on.id))
            .and_then(|(c, flesh)| {
                let taken = flesh.yield_to(&place, &held.feeder.mouth, held.grams, grip_no)?;
                c.grams -= taken.grams;
                flesh.count = self.numbers.changed();
                Some((taken, c.grams))
            });
        let Some((taken, left)) = taken else {
            let why = Why::Gone;
            self.tell(held.told(), Fate::LetGo { mark: None, why });
            return;
        };
        let meal = u128::from(held.feeder.base_g.max(1)) * u128::from(BITES);
        let meal_ppm = u128::from(taken.grams) * u128::from(MEAL_PPM) / meal;
        let fate = Fate::Gave {
            rank: taken.rank,
            torn_mm: taken.torn_mm,
            grams: taken.grams,
            meal_ppm: meal_ppm.min(u128::from(MEAL_PPM)) as u32,
        };
        self.tell(held.told(), fate);
        if left == 0 {
            self.drop_grips_on(on.id, Why::Emptied);
        }
    }

    /// Cette prise lâche. Faux s'il ne tenait rien.
    pub(super) fn drop_grip(&mut self, eater: u32, why: Why) -> bool {
        let Some(held) = self.grips.remove(&eater) else {
            return false;
        };
        self.rests.insert(eater, SWALLOW);
        let Grip {
            grip_no, on, place, ..
        } = held.grip;
        // Plus de chair ou plus de carcasse : rien à marquer.
        let mut mark = None;
        if !matches!(why, Why::Emptied | Why::Gone) {
            if let Some(flesh) = self.flesh.get_mut(&on.id) {
                mark = flesh.mark(&place, &held.feeder.mouth, grip_no);
                if mark.is_some() {
                    flesh.count = self.numbers.changed();
                }
            }
        }
        self.tell(held.told(), Fate::LetGo { mark, why });
        true
    }

    fn drop_grips_on(&mut self, carcass: u32, why: Why) {
        let on = |held: &&Held| held.grip.on.id == carcass;
        let eaters: Vec<u32> = (self.grips.values().filter(on))
            .map(|held| held.grip.eater)
            .collect();
        for eater in eaters {
            self.drop_grip(eater, why);
        }
    }

    /// Le seul endroit où une fin s'écrit. Un refus n'entre que dans la file.
    fn tell(&mut self, grip: Grip, fate: Fate) {
        let end = End {
            grip_no: grip.grip_no,
            eater: grip.eater,
            on: grip.on,
            place: grip.place,
            tug: grip.tug,
            tugs: grip.tugs,
            layer: grip.layer,
            thick: grip.thick,
            wide_mm: grip.wide_mm,
            long_mm: grip.long_mm,
            mouth: grip.mouth,
            fate,
        };
        self.told.push(end);
        if self.told.len() > MOST_TOLD {
            let refusal = self.told.iter().position(End::is_refusal);
            self.told.remove(refusal.unwrap_or(0));
        }
        if end.is_refusal() {
            return;
        }
        self.ends.insert(end.eater, end);
        if self.ends.len() > MOST_ENDS {
            let oldest = self.ends.values().min_by_key(|end| end.grip_no);
            if let Some(eater) = oldest.map(|end| end.eater) {
                self.ends.remove(&eater);
            }
        }
    }

    // ------------------------------------------------------------ les carcasses vont et viennent

    /// Une carcasse neuve : rien ne reste de celle qui portait ce numéro.
    pub(super) fn lay_flesh(&mut self, carcass: &Carcass) {
        self.drop_grips_on(carcass.id, Why::Gone);
        let table = self.tables.get(&carcass.species).cloned();
        let mut flesh = Flesh::new(carcass.side, carcass.grams, table);
        flesh.count = self.numbers.changed();
        self.flesh.insert(carcass.id, flesh);
    }

    /// Après le retrait de carcasses : leur chair s'oublie, et qui les mangeait lâche.
    pub(super) fn lose_flesh(&mut self) {
        let lies = |id: u32| self.carcasses.iter().any(|c| c.id == id);
        let lost: Vec<u32> = self.flesh.keys().copied().filter(|id| !lies(*id)).collect();
        for id in lost {
            self.drop_grips_on(id, Why::Gone);
            self.flesh.remove(&id);
            self.numbers.changed();
        }
    }

    /// `ticks` pas de plus pour toutes.
    pub(super) fn age_flesh(&mut self, ticks: u32) {
        for flesh in self.flesh.values_mut() {
            flesh.age = flesh.age.saturating_add(ticks);
        }
    }
}

// ---------------------------------------------------------------- la portée

/// Devant elle et à sa gauche d'animal debout, sur le plan du monde.
fn axes(carcass: &Carcass) -> [V2; 2] {
    let heading = carcass.heading_mrad as f32 / 1_000.0;
    [toward(heading), [heading.cos(), -heading.sin()]]
}

/// D'un point, lu depuis la place de la carcasse, au bord de son corps, vers elle.
fn gap(at: V2, carcass: &Carcass, table: &FleshTable) -> f32 {
    let [front, left] = axes(carcass);
    let bearing = dot(at, left).atan2(dot(at, front)) * 1_000.0;
    length(at) - f32::from(table.edge_mm(carcass.side, bearing as i32)) / 1_000.0
}

/// La gueule touche-t-elle le bord du corps couché ? Comme une morsure, dans un secteur devant le museau ;
/// pour garder, un peu plus loin et de tout côté. Le cou, du corps au museau, compte aussi.
fn reaches(eater: &Eater, carcass: &Carcass, flesh: &Flesh, keeps: bool) -> bool {
    let shape = &eater.shape;
    let Some(table) = flesh.table().filter(|_| is_sound(shape)) else {
        return false;
    };
    let from = offset(carcass.at, shape.at);
    let inside = |at: V2| gap(at, carcass, table) <= 0.0;
    // Du plus près au plus loin, bout compris.
    let along = |start: V2, way: V2, far: f32| {
        let count = (far / GRAIN).ceil().clamp(1.0, MOST_GRAINS);
        (0..=count as u32).any(|i| inside(add(start, way, far * i as f32 / count)))
    };
    let ahead = toward(shape.heading);
    let muzzle = shape.front.max(shape.girth).max(0.0);
    let held = shape.radius.clamp(0.0, muzzle);
    if along(add(from, ahead, held), ahead, muzzle - held) {
        return true;
    }
    let size = shape.front.max(0.0) + shape.back.max(0.0);
    let bite = REACH.max(size * LONG_REACH);
    let reach = bite + STRETCH * f32::from(eater.feeder.hip_mm) / 1_000.0;
    let (reach, spread, rays) = if keeps {
        (reach * SLACK, 180.0, 24)
    } else {
        (reach, SPREAD, 10)
    };
    (0..=rays).any(|i| {
        let turned = (spread * (2.0 * i as f32 / rays as f32 - 1.0)).to_radians();
        let way = toward(shape.heading + turned);
        along(add(from, ahead, muzzle), way, reach)
    })
}
