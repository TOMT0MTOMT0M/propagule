//! Ce que la bouche, les yeux et le régime du joueur changent sur la rive (spec 011).
//!
//! La rive s'en passe : sans [`Build`], tout reste comme avant, sauvegarde comprise. Un `Build` est
//! du décor, comme `ShoreConfig` et [`Cast`](super::Cast) : l'appelant le redonne à la reprise. Les
//! nids et la charogne entamés, eux, sont sauvegardés.
//!
//! La vue ne change que ce qui vient AVANT l'annonce : un chasseur est signalé dès qu'on le voit ou
//! qu'on l'entend ([`Notice`]). L'annonce reste due à tous les corps, avec la même durée.
//!
//! Toutes les valeurs sont provisoires, à régler en jouant.

use creature_core::cell::angle::{cos, UNIT};
use creature_core::{Diet, Senses as BodySenses};

use super::harm::{Source, TAINT_LIMIT};
use super::{
    within, Kind, Mood, Phase, Senses, Shore, ShoreEvent, BITES_PER_PLANT, BITE_TIME, DUSK, FINE,
    FULL, MEALS, NIGHT, REACH, SECOND, STRIDE,
};
use crate::Vec2;

/// Sortes de nourriture après celles des plantes, dans [`ShoreEvent::Ate`].
pub const EGGS: u8 = 3;
pub const CARRION: u8 = 4;
/// Faim et soif rendues par tiers de nid, et par tiers de part de charogne.
const EGG_MEAL: (i32, i32) = (1_300, 400);
const CARRION_MEAL: (i32, i32) = (1_300, 0);
/// Une carcasse nourrit comme tant de nids.
const CARRION_SHARES: u8 = 4;
/// Manger de la charogne tant de pas rend malade ; trois fois plus pour une lignée endurcie.
const ROT_LIMIT: u32 = 2 * TAINT_LIMIT;

/// De la place du corps (son centre, sur le sol) à l'épaule, d'où se mesure la portée de la
/// bouche. La rive ne connaît qu'un point : l'épaule vaut une distance fixe, dans toutes les
/// directions, choisie pour que le corps hérité ordinaire (351 mm) garde la portée d'avant.
const SHOULDER: i32 = REACH - 351;

/// Bouchée, en millièmes de la masse du corps, et vitesse à manger, en pour cent.
const BITE_PACE: [(i32, i32); 3] = [(6, 70), (24, 100), (72, 140)];
/// Recouvrement des deux yeux, en degrés, et portée de repérage, en pour cent.
const OVERLAP_SPOT: [(i32, i32); 3] = [(10, 75), (45, 100), (100, 140)];

/// D'où se voit chaque chasseur en plein jour : la Coureuse, l'Affût couché au fond, l'Aplomb.
const SIGHT: [i32; 3] = [50_000, 12_000, 70_000];
/// D'où il s'entend, hors du champ. L'Affût ne bouge pas : on ne l'entend jamais.
const EARSHOT: [i32; 3] = [18_000, 0, 12_000];
/// L'œil sous le haut de l'herbe ne voit pas plus loin.
const GRASS_SIGHT: i32 = 12_000;
/// Un chasseur perdu de vue reste signalé tant de pas.
const LINGER: u32 = 2 * SECOND;
/// Longueur des directions rendues.
const ARROW: i32 = 1_000;

/// Le corps composé, et ce que ce lieu offre à qui le digère.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Build {
    pub senses: BodySenses,
    /// Faim en plus, en pour cent (voir [`crate::trame::upkeep`]).
    pub upkeep: i32,
    pub nests: Vec<Vec2>,
    pub carrion: Vec<Vec2>,
}

/// Comment un chasseur est connu du joueur.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Notice {
    Seen = 1,
    Heard = 2,
    /// Ni vu ni entendu, mais il s'annonce ou frappe.
    Warned = 3,
}

impl Notice {
    fn from_code(code: i64) -> Option<Self> {
        Some(match code {
            1 => Self::Seen,
            2 => Self::Heard,
            3 => Self::Warned,
            _ => return None,
        })
    }
}

/// Un chasseur signalé.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Sighting {
    pub by: Kind,
    pub how: Notice,
    /// Vers lui, depuis le joueur ; longueur 1 000. Figé une fois qu'il est perdu de vue.
    pub toward: Vec2,
    /// Distance au sol, en mm.
    pub gap: i32,
    /// Pas depuis qu'il n'est plus ni vu ni entendu.
    pub lost: u32,
}

/// Ce que la rive retient du corps d'un pas à l'autre.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Wits {
    heading: Vec2,
    /// Le cap vient de l'appelant, et non du chemin parcouru.
    told: bool,
    /// Hauteur de l'herbe autour du corps, en mm.
    pub(super) grass: i32,
    /// Mange, d'une bouchée à l'autre. Non sauvegardé : redit à chaque pas.
    pub eating: bool,
    sights: [Option<Sighting>; 3],
    fresh: Vec<Sighting>,
    /// Bouchées prises sur chaque nid et chaque charogne.
    nests: Vec<u8>,
    carrion: Vec<u8>,
    /// Pas passés à manger de la charogne, vite oubliés.
    rot: u32,
}

impl Default for Wits {
    fn default() -> Self {
        Self {
            heading: Vec2 { x: 0, y: ARROW },
            told: false,
            grass: 0,
            eating: false,
            sights: [None; 3],
            fresh: Vec::new(),
            nests: Vec::new(),
            carrion: Vec::new(),
            rot: 0,
        }
    }
}

/// De quoi manger, à portée de bouche.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub(super) enum Meal {
    Plant(usize),
    Nest(usize),
    Carrion(usize),
}

/// Valeur lue sur une ligne brisée de points croissants ; plate au-delà des bouts.
fn along(curve: &[(i32, i32)], at: u64) -> i32 {
    let at = i32::try_from(at).unwrap_or(i32::MAX);
    let next = curve.iter().position(|(x, _)| at < *x);
    match next {
        Some(0) => curve[0].1,
        Some(i) => {
            let ((x0, y0), (x1, y1)) = (curve[i - 1], curve[i]);
            y0 + (at - x0) * (y1 - y0) / (x1 - x0)
        }
        None => curve[curve.len() - 1].1,
    }
}

impl Shore {
    /// Donne à la rive le corps composé. À appeler juste après `new` ou `load`.
    pub fn set_build(&mut self, build: Build) {
        self.wits.nests.resize(build.nests.len(), 0);
        self.wits.carrion.resize(build.carrion.len(), 0);
        self.build = Some(build);
    }

    pub fn build(&self) -> Option<&Build> {
        self.build.as_ref()
    }

    /// Le cap du corps (longueur sans importance) et la hauteur de l'herbe autour de lui, en mm.
    /// À dire avant chaque pas ; sans cela, le cap suit le chemin parcouru et l'herbe est rase.
    pub fn look(&mut self, heading: Vec2, grass: i32) {
        if heading != Vec2::default() {
            (self.wits.heading, self.wits.told) = (heading.with_length(ARROW), true);
        }
        self.wits.grass = grass;
    }

    fn body(&self) -> Option<&BodySenses> {
        self.build.as_ref().map(|b| &b.senses)
    }

    fn diet(&self) -> Option<Diet> {
        self.body()?.diet
    }

    /// Portée de la bouche autour du corps, en mm.
    pub fn mouth_reach(&self) -> i32 {
        self.body().map_or(REACH, |b| {
            SHOULDER
                + i32::try_from(b.mouth_reach_mm)
                    .unwrap_or(i32::MAX)
                    .min(5_000)
        })
    }

    /// Vitesse à vider une plante et à ouvrir un tubercule, en pour cent.
    pub fn bite_pace(&self) -> i32 {
        self.body().map_or(100, |b| along(&BITE_PACE, b.bite_pm))
    }

    /// Bouchées pour vider une plante : 2 pour une grande bouche, 4 pour une petite.
    pub fn bites_per_plant(&self) -> u8 {
        let pace = self.bite_pace();
        ((i32::from(BITES_PER_PLANT) * 100 + pace / 2) / pace) as u8
    }

    /// Durée d'une bouchée, en pas.
    pub(super) fn bite_time(&self) -> u32 {
        let whole = BITE_TIME * u32::from(BITES_PER_PLANT) * 100 / self.bite_pace() as u32;
        whole / u32::from(self.bites_per_plant())
    }

    /// Faim, en pour cent de celle d'un corps sans régime ni entretien.
    pub(super) fn appetite(&self) -> i32 {
        let Some(build) = &self.build else {
            return 100;
        };
        let guts = if build.senses.diet == Some(Diet::Grazer) {
            90
        } else {
            100
        };
        guts * (100 + build.upkeep.clamp(0, 100)) / 100
    }

    /// Distance d'où se repèrent nourriture et gîte, en pour cent de celle de l'affichage.
    pub fn spotting(&self) -> i32 {
        self.body()
            .map_or(100, |b| along(&OVERLAP_SPOT, b.overlap_deg))
    }

    /// Champ de vision en ce moment, en degrés, centré sur le cap : réduit de moitié pendant qu'on
    /// mange ou boit tête baissée. 360 sans corps composé.
    pub fn field(&self) -> i32 {
        self.body().map_or(360, |b| {
            let field = b.field_deg.min(360) as i32;
            if self.head_is_down() {
                field / 2
            } else {
                field
            }
        })
    }

    fn head_is_down(&self) -> bool {
        self.body().is_some_and(|b| b.head_down) && (self.wits.eating || self.drinking)
    }

    /// D'où ce chasseur se voit à cette heure, en mm : de jour, puis selon les yeux la nuit.
    pub fn sight(&self, by: Kind) -> i32 {
        let day = i64::from(SIGHT[by as usize]);
        let night = self.body().map_or(1_000, |b| b.night_pm.min(1_000) as i64);
        let night = self.night_sight(night);
        let dark = i64::from(self.clock.clamp(DUSK, NIGHT) - DUSK);
        let lost = (1_000 - night) * dark / i64::from(NIGHT - DUSK);
        ((day * (1_000 - lost) / 1_000) as i32).min(self.haze(by))
    }

    /// Chasseurs signalés en ce moment : la Coureuse, l'Affût, l'Aplomb. Toujours vide sans corps
    /// composé.
    pub fn sightings(&self) -> &[Option<Sighting>; 3] {
        &self.wits.sights
    }

    /// Chasseurs aperçus, entendus ou annoncés depuis le dernier appel, une fois par rencontre.
    pub fn drain_sightings(&mut self) -> Vec<Sighting> {
        std::mem::take(&mut self.wits.fresh)
    }

    /// Bouchées prises sur chaque nid, puis sur chaque charogne.
    pub fn picked(&self) -> [&[u8]; 2] {
        [&self.wits.nests, &self.wits.carrion]
    }

    fn holds(&self, meal: Meal) -> u8 {
        match meal {
            Meal::Plant(_) | Meal::Nest(_) => self.bites_per_plant(),
            Meal::Carrion(_) => self.bites_per_plant() * CARRION_SHARES,
        }
    }

    /// Ni vide, ni trop loin : ce nid ou cette charogne, le plus proche.
    fn flesh_near(&self, at: Vec2) -> Option<(i64, Meal)> {
        let build = self.build.as_ref()?;
        let nests = build.nests.iter().zip(&self.wits.nests).enumerate();
        let nests = nests.map(|(i, (place, bites))| (*place, *bites, Meal::Nest(i)));
        let carrion = build.carrion.iter().zip(&self.wits.carrion).enumerate();
        let carrion = carrion.map(|(i, (place, bites))| (*place, *bites, Meal::Carrion(i)));
        nests
            .chain(carrion)
            .filter(|(place, bites, meal)| {
                *bites < self.holds(*meal) && within(at, *place, self.mouth_reach())
            })
            .map(|(place, _, meal)| (at.dist_sq(place), meal))
            .min()
    }

    /// Ce que cette bouche prendrait ici, au plus près.
    pub(super) fn meal_near(&self, at: Vec2) -> Option<Meal> {
        let plant = self.plant_near(at).map(|(gap, i)| (gap, Meal::Plant(i)));
        let flesh = self.flesh_near(at);
        let flesh = flesh.filter(|_| self.diet() == Some(Diet::Omnivore));
        plant.into_iter().chain(flesh).min().map(|(_, meal)| meal)
    }

    /// Nourriture à portée que ce régime refuse : [`EGGS`] ou [`CARRION`].
    pub fn refused(&self, s: &Senses) -> Option<u8> {
        if self.diet() == Some(Diet::Omnivore) {
            return None;
        }
        self.flesh_near(s.player).map(|(_, meal)| match meal {
            Meal::Carrion(_) => CARRION,
            _ => EGGS,
        })
    }

    /// Une bouchée : la même nourriture en tout, quel que soit le nombre de bouchées.
    pub(super) fn swallow(&mut self, meal: Meal) {
        let (kind, (food, water), share) = match meal {
            Meal::Plant(i) => {
                let kind = self.config.plants[i].1.min(2);
                self.eaten[i] += 1;
                let share = match self.diet() {
                    Some(Diet::Grazer) => 130,
                    Some(Diet::Omnivore) => 80,
                    None => 100,
                };
                let share = share * self.harvest(self.diet()) / 100;
                (kind, MEALS[usize::from(kind)], share)
            }
            Meal::Nest(i) => {
                self.wits.nests[i] += 1;
                (EGGS, EGG_MEAL, 100)
            }
            Meal::Carrion(i) => {
                self.wits.carrion[i] += 1;
                (CARRION, CARRION_MEAL, 100)
            }
        };
        let bites = i32::from(self.bites_per_plant());
        let part = |value: i32| value * FINE * i32::from(BITES_PER_PLANT) / bites;
        self.hunger = (self.hunger + part(food) / 100 * share).min(FULL * FINE);
        self.thirst = (self.thirst + part(water)).min(FULL * FINE);
        self.tally.bites += 1;
        match kind {
            CARRION => self.risk_rot(),
            EGGS => {}
            _ => self.taste(kind),
        }
        self.events.push(ShoreEvent::Ate { kind });
    }

    /// La charogne a mauvais goût dès la première bouchée, et rend malade si l'on insiste.
    fn risk_rot(&mut self) {
        let before = self.wits.rot;
        if before == 0 {
            self.events.push(ShoreEvent::Foul);
        }
        self.wits.rot += self.bite_time();
        let limit = ROT_LIMIT * if self.config.hardy { 3 } else { 1 };
        if before < limit && self.wits.rot >= limit && self.pressure.sickness {
            self.fall_ill(Source::Carrion);
        }
    }

    /// Qui est vu, entendu ou annoncé, une fois tous les corps en place.
    pub(super) fn watch(&mut self, s: &Senses) {
        if self.build.is_none() || self.over.is_some() {
            return;
        }
        if !self.wits.eating {
            self.wits.rot = self.wits.rot.saturating_sub(1);
        }
        if !self.wits.told {
            let gone = self.trail[STRIDE as usize - 1].to(s.player);
            if gone.length() >= 50 {
                self.wits.heading = gone.with_length(ARROW);
            }
        }
        let [ambush, sky] = self.beasts;
        let there = |phase| matches!(phase, Phase::Lurk | Phase::Warn | Phase::Strike);
        let charging = matches!(self.mood, Mood::Warn | Mood::Charge);
        for (by, at, present, pressing) in [
            (Kind::Runner, s.hunter, true, charging),
            (
                Kind::Ambush,
                ambush.at,
                there(ambush.phase),
                ambush.pressing(),
            ),
            (Kind::Sky, sky.at, there(sky.phase), sky.pressing()),
        ] {
            let to = s.player.to(at);
            let gap = to.length();
            let how = if present && self.sees(s, by, to, gap) {
                Some(Notice::Seen)
            } else if present && gap < EARSHOT[by as usize] * self.hearing() / 100 {
                Some(Notice::Heard)
            } else {
                pressing.then_some(Notice::Warned)
            };
            let slot = &mut self.wits.sights[by as usize];
            match (how, &mut *slot) {
                (Some(how), _) => {
                    let sighting = Sighting {
                        by,
                        how,
                        toward: to.with_length(ARROW),
                        gap,
                        lost: 0,
                    };
                    if slot.replace(sighting).is_none() {
                        self.wits.fresh.push(sighting);
                    }
                }
                (None, Some(old)) => {
                    old.lost += 1;
                    if old.lost > LINGER {
                        *slot = None;
                    }
                }
                (None, None) => {}
            }
        }
    }

    fn sees(&self, s: &Senses, by: Kind, to: Vec2, gap: i32) -> bool {
        let Some(body) = self.body() else {
            return false;
        };
        let screened = match by {
            Kind::Runner => s.under,
            Kind::Ambush => false,
            Kind::Sky => s.under || s.cover,
        };
        let mut sight = self.sight(by);
        let eye = i32::try_from(body.eye_height_mm).unwrap_or(i32::MAX);
        if by == Kind::Runner && eye.saturating_add(s.altitude) < self.wits.grass {
            sight = sight.min(GRASS_SIGHT);
        }
        if screened || gap > sight || body.field_deg == 0 {
            return false;
        }
        // Sans angle mort derrière, on voit derrière, même si le champ a un trou ailleurs.
        let field = self.field();
        if field >= 360 || gap == 0 || body.blind_rear == 0 && !self.head_is_down() {
            return true;
        }
        let ahead = self.wits.heading;
        let facing = i64::from(ahead.x) * i64::from(to.x) + i64::from(ahead.y) * i64::from(to.y);
        let edge = cos((field * 65_536 / 720) as u16);
        let whole = i64::from(ahead.length()) * i64::from(gap);
        facing * i64::from(UNIT) >= i64::from(edge) * whole
    }

    /// Un corps remis d'aplomb ne sait plus rien de ce qui le guettait.
    pub(super) fn forget(&mut self) {
        self.wits.sights = [None; 3];
        self.wits.rot = 0;
    }

    /// Ce qui suit les plantes dans une sauvegarde, quand le corps est composé.
    pub(super) fn save_wits(&self) -> Vec<i64> {
        let w = &self.wits;
        let mut values = vec![w.nests.len() as i64, w.carrion.len() as i64];
        values.extend(w.nests.iter().chain(&w.carrion).map(|b| i64::from(*b)));
        values.extend([w.heading.x, w.heading.y].map(i64::from));
        values.push(w.rot.into());
        for sight in &w.sights {
            values.extend(sight.map_or([0; 5], |s| {
                [
                    s.how as i64,
                    s.toward.x.into(),
                    s.toward.y.into(),
                    s.gap.into(),
                    s.lost.into(),
                ]
            }));
        }
        values
    }

    pub(super) fn load_wits(&mut self, values: &[i64]) -> Option<()> {
        let ([nests, carrion], rest) = values.split_first_chunk()?;
        let (nests, rest) = rest.split_at_checked(usize::try_from(*nests).ok()?)?;
        let (carrion, rest) = rest.split_at_checked(usize::try_from(*carrion).ok()?)?;
        let ([x, y, rot], sights) = rest.split_first_chunk()?;
        let bites = |list: &[i64]| -> Option<Vec<u8>> {
            list.iter().map(|b| u8::try_from(*b).ok()).collect()
        };
        let place = |x: i64, y: i64| {
            Some(Vec2 {
                x: i32::try_from(x).ok()?,
                y: i32::try_from(y).ok()?,
            })
        };
        let (sights, extra) = sights.as_chunks::<5>();
        if sights.len() != 3 || !extra.is_empty() {
            return None;
        }
        self.wits = Wits {
            heading: place(*x, *y)?,
            nests: bites(nests)?,
            carrion: bites(carrion)?,
            rot: u32::try_from(*rot).ok()?,
            ..Wits::default()
        };
        for (by, [how, x, y, gap, lost]) in [Kind::Runner, Kind::Ambush, Kind::Sky]
            .into_iter()
            .zip(sights)
        {
            if *how != 0 {
                self.wits.sights[by as usize] = Some(Sighting {
                    by,
                    how: Notice::from_code(*how)?,
                    toward: place(*x, *y)?,
                    gap: i32::try_from(*gap).ok()?,
                    lost: u32::try_from(*lost).ok()?,
                });
            }
        }
        Some(())
    }
}
