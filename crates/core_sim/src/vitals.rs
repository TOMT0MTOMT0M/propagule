//! Les besoins d'un corps, où qu'il vive : faim, soif, chaleur, souffle dans l'eau, blessure,
//! chute, coup de chaleur, maladie, mort. La rive (`shore`) et le monde ouvert les appellent : une
//! seule règle, jamais deux copies (spec 026).
//!
//! Rien ici ne sait où l'on est : l'appelant dit ce que le lieu fait au corps ([`Around`]) et relève
//! ce qui lui arrive ([`Event`]). L'ordre des appels d'un pas compte, et il est le même partout :
//! `sip`, `chew`, `swallow`, `tire`, l'horloge, `chill`, `hurt`, `bite`, `digest`.
//!
//! Toutes les valeurs sont provisoires, à régler en jouant.

use creature_core::{Diet, Senses as BodySenses};

use crate::TICK_HZ;

/// Une réserve pleine.
pub const FULL: i32 = 10_000;
pub(crate) const SECOND: u32 = TICK_HZ;

/// Horloge : crépuscule, nuit, aube.
pub const DUSK: u32 = 390 * SECOND;
pub const NIGHT: u32 = 450 * SECOND;
pub const DAWN: u32 = 600 * SECOND;
/// Sur la rive, le repos au gîte fait passer la nuit en vingt secondes environ. Dans le monde ouvert,
/// le corps qui dort vit tant de fois moins vite (`wild.rs`).
pub(crate) const REST_PACE: u32 = 8;
/// Une reprise ramène l'heure avant celle-ci.
pub(crate) const RETRY_CLOCK: u32 = DUSK - 90 * SECOND;
/// Aucune chasse tout de suite après une reprise.
pub(crate) const RESPITE: u32 = 30 * SECOND;

/// Les réserves sont comptées en centièmes, pour qu'un pas ne s'arrondisse pas à zéro.
pub(crate) const FINE: i32 = 100;
/// Faim et soif du premier matin.
pub(crate) const START: [i32; 2] = [6_000 * FINE, 5_000 * FINE];
/// Pleine à vide en 8 min (faim) et 6 min (soif).
const HUNGER_STEP: i32 = FULL * FINE / (480 * SECOND as i32);
const THIRST_STEP: i32 = FULL * FINE / (360 * SECOND as i32);
/// Faim d'une journée entière, à allure ordinaire, sans compter la réserve du départ.
pub(crate) const DAY_HUNGER: i32 = HUNGER_STEP * DAWN as i32 / FINE;
/// De chaude à morte de froid en 100 s, la nuit, au sec.
const COLD_STEP: i32 = FULL * FINE / (100 * SECOND as i32);
const WARM_STEP: i32 = COLD_STEP;
/// À bout de souffle dans l'eau, il reste tant de pas avant de se noyer ; provisoire.
pub const DROWN_LIMIT: u32 = 15 * SECOND;
/// Le souffle revenu, la marge se refait tant de fois plus vite qu'elle ne s'use.
const DROWN_RELIEF: u32 = 3;
const DRINK_STEP: i32 = 2_000 * FINE / SECOND as i32;
const STARVE_LIMIT: u32 = 90 * SECOND;
/// Plus d'eau que cela sous le corps, en mm, le mouille.
pub(crate) const WETTING: i32 = 150;
/// Mouillée pendant tant de pas après l'eau ou la pluie.
const SOAKED: u32 = 30 * SECOND;
pub const WOUND: u32 = 60 * SECOND;
/// Allure perdue tant qu'une plaie est ouverte, joueur ou bête, en pour cent.
pub(crate) const WOUND_TOLL: i32 = 20;
/// Après une mort rattrapée, le corps ne demande rien pendant tant de pas.
pub(crate) const HUSH: u32 = 5 * SECOND;

/// Une bouchée demande une seconde d'action.
const BITE_TIME: u32 = SECOND;
pub(crate) const BITES_PER_PLANT: u8 = 3;
/// Sorte de plante qui soigne : les pousses.
pub(crate) const BITTER: u8 = 1;
/// Sortes de nourriture après celles des plantes, dans [`Event::Ate`].
pub const EGGS: u8 = 3;
pub const CARRION: u8 = 4;
/// Chair d'une bête tuée : fraîche, elle ne rend pas malade.
pub const FLESH: u8 = 6;
/// Faim rendue par un repas entier de chair, un huitième de la masse du mangeur.
const FLESH_MEAL: i32 = FULL * 39 / 100;

pub const REACH: i32 = 1_500;
/// De la place du corps (son centre, sur le sol) à l'épaule, d'où se mesure la portée de la
/// bouche. L'appelant ne connaît qu'un point : l'épaule vaut une distance fixe, dans toutes les
/// directions, choisie pour que le corps hérité ordinaire (351 mm) garde la portée d'avant.
const SHOULDER: i32 = REACH - 351;
/// Bouchée, en millièmes de la masse du corps, et vitesse à manger, en pour cent.
const BITE_PACE: [(i32, i32); 3] = [(6, 70), (24, 100), (72, 140)];

/// Une chute blesse au-delà de ce que le corps encaisse, et tue au-delà de tant de fois.
const FALL_DEADLY: i32 = 3;
/// Température ressentie, en dixièmes de degré, d'où le corps ne se refroidit plus.
const STIFLING: i32 = 340;
const SUN: i32 = 70;
const EFFORT: [i32; 4] = [0, 10, 30, 80];
const WET_RELIEF: i32 = 160;
/// À dix degrés de trop, on passe de frais à brûlant en tant de secondes.
const STEW_SECONDS: i32 = 90;
const COOL_STEP: i32 = COLD_STEP * 3;
/// Au-delà, le corps souffre : il ralentit et boit deux fois plus.
const SCORCHED: i32 = FULL * FINE * 7 / 10;
/// Brûlant, il reste tant de pas pour trouver l'ombre ou l'eau.
pub const STROKE_LIMIT: u32 = 25 * SECOND;
/// Boire tant de pas d'eau croupie rend malade ; trois fois plus pour une lignée endurcie.
const TAINT_LIMIT: u32 = 45;
/// Manger de la charogne tant de pas rend malade ; trois fois plus pour une lignée endurcie.
const ROT_LIMIT: u32 = 2 * TAINT_LIMIT;
/// Maladie sans soin.
pub const SICK_LIMIT: u32 = 240 * SECOND;
/// Bouchées de pousses amères qui guérissent.
pub(crate) const CURE: u8 = 2;
/// Le repos au gîte vaut un soin aussi long.
const REST_CURE: u32 = 12 * SECOND;

/// Ce que coûte chaque allure en faim et en soif, en pour cent, et d'où elle s'entend, en mm.
const TOLL: [i32; 4] = [70, 85, 110, 220];
const NOISE: [i32; 4] = [4_000, 8_000, 14_000, 25_000];
const CROUCHED: i32 = 2_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Cause {
    Hunter = 0,
    Hunger = 1,
    Thirst = 2,
    Cold = 3,
    Drowned = 4,
    Ambush = 5,
    Sky = 6,
    Fall = 7,
    Heat = 8,
    Sick = 9,
    /// Une bête du monde ouvert ; la rive nomme ses chasseurs.
    Beast = 10,
}

impl Cause {
    pub(crate) const ALL: [Self; 11] = [
        Self::Hunter,
        Self::Hunger,
        Self::Thirst,
        Self::Cold,
        Self::Drowned,
        Self::Ambush,
        Self::Sky,
        Self::Fall,
        Self::Heat,
        Self::Sick,
        Self::Beast,
    ];
}

/// D'où vient la maladie.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Source {
    Water = 0,
    Wound = 1,
    Carrion = 2,
}

/// Allure au sol. Chacune a son coût, son bruit et ce qu'elle rend de souffle.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub enum Gait {
    #[default]
    Still = 0,
    Walk = 1,
    Trot = 2,
    Run = 3,
}

impl Gait {
    /// L'allure à cette vitesse, pour un corps qui marche et trotte à celles-ci (mm/s ; nulle :
    /// inconnue). `running` : il court, quelle que soit sa vitesse.
    pub fn at(speed: i32, walk: i32, cruise: i32, running: bool) -> Self {
        if running || cruise > 0 && speed > cruise * 105 / 100 {
            Self::Run
        } else if speed <= 300 {
            Self::Still
        } else if walk > 0 && speed > walk * 130 / 100 {
            Self::Trot
        } else {
            Self::Walk
        }
    }

    /// D'où l'on entend un corps à cette allure, en mm, avant ce que le lieu et le jour y changent.
    /// On ne court pas tapi.
    pub fn noise(self, crouching: bool) -> i32 {
        if crouching && self < Self::Run {
            CROUCHED
        } else {
            NOISE[self as usize]
        }
    }
}

/// Ce que la morphologie du corps change à ses besoins. Du décor : non sauvegardé, l'appelant le
/// redonne à la reprise.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Body {
    /// Allures du corps, en mm/s : pas, puis la plus rapide qui n'entame pas le souffle. À 0, seul
    /// ce que l'appelant dit de sa course compte.
    pub walk: i32,
    pub cruise: i32,
    /// Chute que le corps encaisse, en mm.
    pub safe_fall: i32,
    /// Le parent a guéri d'une maladie : ses petits y résistent.
    pub hardy: bool,
    /// Bouche, yeux et régime ; sans eux, un corps ordinaire qui ne mange que des plantes.
    pub senses: Option<BodySenses>,
    /// Faim en plus, en pour cent (voir [`crate::trame::upkeep`]).
    pub upkeep: i32,
}

impl Body {
    pub fn gait(&self, speed: i32, running: bool) -> Gait {
        Gait::at(speed, self.walk, self.cruise, running)
    }

    pub fn diet(&self) -> Option<Diet> {
        self.senses.as_ref()?.diet
    }

    /// Ce régime prend-il cette sorte de nourriture ? Œufs, charogne et chair : l'omnivore seul.
    pub fn digests(&self, kind: u8) -> bool {
        !matches!(kind, EGGS | CARRION | FLESH) || self.diet() == Some(Diet::Omnivore)
    }

    /// Portée de la bouche autour du corps, en mm.
    pub fn mouth_reach(&self) -> i32 {
        self.senses.as_ref().map_or(REACH, |b| {
            SHOULDER
                + i32::try_from(b.mouth_reach_mm)
                    .unwrap_or(i32::MAX)
                    .min(5_000)
        })
    }

    /// Vitesse à vider une plante et à ouvrir un tubercule, en pour cent.
    pub fn bite_pace(&self) -> i32 {
        self.senses
            .as_ref()
            .map_or(100, |b| along(&BITE_PACE, b.bite_pm))
    }

    /// Bouchées pour vider une plante : 2 pour une grande bouche, 4 pour une petite.
    pub fn bites_per_plant(&self) -> u8 {
        let pace = self.bite_pace();
        ((i32::from(BITES_PER_PLANT) * 100 + pace / 2) / pace) as u8
    }

    /// Durée d'une bouchée, en pas.
    fn bite_time(&self) -> u32 {
        let whole = BITE_TIME * u32::from(BITES_PER_PLANT) * 100 / self.bite_pace() as u32;
        whole / u32::from(self.bites_per_plant())
    }

    /// Faim, en pour cent de celle d'un corps sans régime ni entretien.
    fn appetite(&self) -> i32 {
        let guts = if self.diet() == Some(Diet::Grazer) {
            90
        } else {
            100
        };
        guts * (100 + self.upkeep.clamp(0, 100)) / 100
    }

    /// Ce que ce régime tire d'une plante, en pour cent.
    fn plant_share(&self) -> i32 {
        match self.diet() {
            Some(Diet::Grazer) => 130,
            Some(Diet::Omnivore) => 80,
            None => 100,
        }
    }
}

/// Valeur lue sur une ligne brisée de points croissants ; plate au-delà des bouts.
pub(crate) fn along(curve: &[(i32, i32)], at: u64) -> i32 {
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

/// Chaleur perdue par pas à cette heure, avant l'eau et la posture ; rien en plein jour. Le froid
/// monte de `falls` à la nuit et tient jusqu'à l'aube ; `cold` : sa rigueur, en pour cent.
pub(crate) fn frost(clock: u32, falls: u32, cold: i32) -> Option<i32> {
    let dark = clock.min(NIGHT).saturating_sub(falls) as i32;
    (dark > 0).then(|| COLD_STEP * dark / (NIGHT - falls) as i32 * cold / 100)
}

/// Ce que le corps fait et ce que le lieu lui fait, à ce pas.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct Around {
    pub gait: Gait,
    pub flying: bool,
    pub swimming: bool,
    /// Plus de souffle.
    pub winded: bool,
    pub crouching: bool,
    /// Eau sous le corps, en mm.
    pub depth: i32,
    pub raining: bool,
    /// À l'ombre : sous un houppier, une dalle.
    pub cover: bool,
    /// Au gîte ; et il y dort.
    pub sheltered: bool,
    pub resting: bool,
    /// L'eau est à portée de bouche ; et elle est croupie.
    pub at_water: bool,
    pub foul: bool,
    /// Choc à l'arrivée au sol, en hauteur de chute équivalente (mm).
    pub fall: i32,
    /// Air, en dixièmes de degré, et part de soleil qui passe les nuages, en millièmes.
    pub warmth: i32,
    pub sun: i32,
    /// Ce que coûte la nage, en pour cent d'une allure ordinaire.
    pub swim_toll: i32,
    /// Soif, en pour cent de l'ordinaire : l'eau de mer la presse.
    pub thirst: i32,
}

/// Ce qui arrive au corps, dans l'ordre.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Event {
    Ate {
        kind: u8,
    },
    Drank,
    Died {
        cause: Cause,
    },
    /// La première mort de la partie, rattrapée.
    Spared {
        cause: Cause,
    },
    Fell,
    Scorched,
    /// Ce qu'on boit ou mange a mauvais goût.
    Foul,
    Sickened {
        from: Source,
    },
    Cured,
    Washed,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Vitals {
    pub(crate) body: Body,
    /// Dangers du jour : le soleil échauffe ; eau croupie et plaies négligées rendent malade.
    pub(crate) heats: bool,
    pub(crate) sickens: bool,
    pub(crate) hunger: i32,
    pub(crate) thirst: i32,
    pub(crate) heat: i32,
    pub(crate) starving: u32,
    pub(crate) soaked: u32,
    /// Pas passés à se noyer. Non sauvegardé : une reprise rend la marge entière.
    pub(crate) drowning: u32,
    pub(crate) wound: u32,
    /// Plaie pas encore lavée.
    pub(crate) dirty: bool,
    pub(crate) chewing: u32,
    /// Mange, d'une bouchée à l'autre, et boit. Non sauvegardés : redits à chaque pas.
    pub(crate) eating: bool,
    pub(crate) drinking: bool,
    /// Chaleur accumulée, de 0 à `FULL * FINE`.
    pub(crate) stew: i32,
    pub(crate) stroke: u32,
    pub(crate) taint: u32,
    /// Pas passés à manger de la charogne, vite oubliés.
    pub(crate) rot: u32,
    /// Pas de maladie, 0 en bonne santé.
    pub(crate) sick: u32,
    pub(crate) cure: u8,
    pub(crate) rested: u32,
    pub(crate) hush: u32,
    /// La première mort n'a pas encore servi.
    pub(crate) mercy: bool,
    /// `None` tant qu'on vit, `Some(None)` quand plus rien ne peut tuer (l'aube de la rive),
    /// `Some(Some(cause))` à la mort.
    pub(crate) over: Option<Option<Cause>>,
    events: Vec<Event>,
}

/// Ce que l'affichage lit.
impl Vitals {
    pub fn body(&self) -> &Body {
        &self.body
    }

    /// Faim, soif, chaleur, de 0 à [`FULL`].
    pub fn reserves(&self) -> [i32; 3] {
        [self.hunger / FINE, self.thirst / FINE, self.heat / FINE]
    }

    /// Part de la réserve de fraîcheur entamée, en pour mille.
    pub fn stew(&self) -> i32 {
        self.stew / (FULL * FINE / 1_000)
    }

    pub fn sick(&self) -> bool {
        self.sick > 0
    }

    /// Part de la maladie déjà courue, en pour mille.
    pub fn illness(&self) -> u32 {
        self.sick.min(SICK_LIMIT) * 1_000 / SICK_LIMIT
    }

    pub fn wounded(&self) -> bool {
        self.wound > 0
    }

    pub fn unwashed(&self) -> bool {
        self.wound > 0 && self.dirty
    }

    pub fn soaked(&self) -> bool {
        self.soaked > 0
    }

    /// Part de la marge de noyade entamée, en pour mille.
    pub fn drowning(&self) -> u32 {
        self.drowning.min(DROWN_LIMIT) * 1_000 / DROWN_LIMIT
    }

    /// Vrai tant que la première mort de la partie reste offerte.
    pub fn mercy(&self) -> bool {
        self.mercy
    }

    /// Vitesse permise, en pour cent : blessure et privation ralentissent.
    pub fn pace(&self) -> i32 {
        let mut pace = 100;
        if self.wound > 0 {
            pace -= WOUND_TOLL;
        }
        if self.starving > 0 {
            pace -= 20;
        }
        if self.sick > 0 {
            pace -= 15;
        }
        if self.stew >= SCORCHED {
            pace -= 15;
        }
        pace.max(50)
    }

    /// Dangers du corps qui pressent en ce moment : froid, chaleur, noyade.
    pub fn pressing(&self) -> u32 {
        u32::from(self.heat < 3_000 * FINE)
            + u32::from(self.stew >= SCORCHED)
            + u32::from(self.drowning > 0)
    }
}

/// Un pas, par morceaux : le lieu s'intercale entre eux.
impl Vitals {
    pub(crate) fn new(body: Body, mercy: bool) -> Self {
        Self {
            body,
            heats: false,
            sickens: false,
            hunger: START[0],
            thirst: START[1],
            heat: FULL * FINE,
            starving: 0,
            soaked: 0,
            drowning: 0,
            wound: 0,
            dirty: false,
            chewing: 0,
            eating: false,
            drinking: false,
            stew: 0,
            stroke: 0,
            taint: 0,
            rot: 0,
            sick: 0,
            cure: 0,
            rested: 0,
            hush: 0,
            mercy,
            over: None,
            events: Vec::new(),
        }
    }

    pub(crate) fn drain(&mut self) -> Vec<Event> {
        std::mem::take(&mut self.events)
    }

    /// Une gorgée, si l'on boit à ce pas.
    pub(crate) fn sip(&mut self, drinks: bool) {
        if drinks {
            self.thirst = (self.thirst + DRINK_STEP).min(FULL * FINE);
            if !self.drinking {
                self.events.push(Event::Drank);
            }
        }
        self.drinking = drinks;
    }

    /// Mâche, si l'on mange à ce pas. Vrai quand la bouchée est prise : l'appelant dit laquelle à
    /// [`Vitals::swallow`].
    pub(crate) fn chew(&mut self, eats: bool) -> bool {
        self.eating = eats;
        self.chewing = if eats { self.chewing + 1 } else { 0 };
        let full = eats && self.chewing >= self.body.bite_time();
        if full {
            self.chewing = 0;
        }
        full
    }

    /// Tient de la chair, sans qu'elle compte : seule la prise qui cède nourrit ([`Vitals::savour`]).
    pub(crate) fn gnaw(&mut self) {
        (self.eating, self.chewing) = (true, 0);
    }

    /// Une bouchée de carcasse, en millionièmes de repas : la faim rendue suit les grammes.
    pub(crate) fn savour(&mut self, meal_ppm: u32) {
        let fed = i64::from(FLESH_MEAL * FINE) * i64::from(meal_ppm.min(1_000_000)) / 1_000_000;
        self.hunger = (self.hunger + fed as i32).min(FULL * FINE);
        self.events.push(Event::Ate { kind: FLESH });
    }

    /// Faim et soif rendues, entières.
    pub(crate) fn feed(&mut self, (food, water): (i32, i32)) {
        self.hunger = (self.hunger + food * FINE).min(FULL * FINE);
        self.thirst = (self.thirst + water * FINE).min(FULL * FINE);
    }

    /// Une bouchée : la même nourriture en tout, quel que soit le nombre de bouchées. Faim et soif
    /// rendues par tiers de plante ; `harvest` : ce que le jour ajoute aux plantes, en pour cent.
    pub(crate) fn swallow(&mut self, kind: u8, (food, water): (i32, i32), harvest: i32) {
        let flesh = matches!(kind, EGGS | CARRION | FLESH);
        let share = if flesh {
            100
        } else {
            self.body.plant_share() * harvest / 100
        };
        let bites = i32::from(self.body.bites_per_plant());
        let part = |value: i32| value * FINE * i32::from(BITES_PER_PLANT) / bites;
        self.hunger = (self.hunger + part(food) / 100 * share).min(FULL * FINE);
        self.thirst = (self.thirst + part(water)).min(FULL * FINE);
        match kind {
            CARRION => self.risk_rot(),
            BITTER if self.sick > 0 => self.cure += 1,
            _ => {}
        }
        self.events.push(Event::Ate { kind });
    }

    /// La charogne a mauvais goût dès la première bouchée, et rend malade si l'on insiste.
    fn risk_rot(&mut self) {
        let before = self.rot;
        if before == 0 {
            self.events.push(Event::Foul);
        }
        self.rot += self.body.bite_time();
        let limit = ROT_LIMIT * self.toughness();
        if before < limit && self.rot >= limit && self.sickens {
            self.fall_ill(Source::Carrion);
        }
    }

    fn toughness(&self) -> u32 {
        if self.body.hardy {
            3
        } else {
            1
        }
    }

    pub(crate) fn tire(&mut self, a: &Around) {
        self.hush = self.hush.saturating_sub(1);
        let effort = if a.resting || self.hush > 0 {
            // Le repos allonge le temps, pas la faim.
            0
        } else if a.swimming {
            a.swim_toll
        } else if a.flying {
            200
        } else {
            TOLL[a.gait as usize]
        };
        let ill = if self.sick > 0 { 150 } else { 100 };
        let parched = if self.stew >= SCORCHED { 200 } else { 100 };
        self.hunger =
            (self.hunger - HUNGER_STEP * effort * ill / 100 * self.body.appetite() / 10_000).max(0);
        let dried = THIRST_STEP * effort / 100 * ill / 100 * parched / 100 * a.thirst / 100;
        self.thirst = (self.thirst - dried).max(0);
        self.wound = self.wound.saturating_sub(1);
        let (hungry, thirsty) = (self.hunger == 0, self.thirst == 0);
        if hungry || thirsty {
            self.starving += 1;
            if self.starving > STARVE_LIMIT {
                self.die(if thirsty {
                    Cause::Thirst
                } else {
                    Cause::Hunger
                });
            }
        } else {
            self.starving = 0;
        }
    }

    /// Mouillé, souffle dans l'eau, froid. `frost` : voir la fonction [`frost`].
    pub(crate) fn chill(&mut self, a: &Around, frost: Option<i32>) {
        self.soaked = if a.depth > WETTING || a.raining && !a.sheltered {
            SOAKED
        } else {
            self.soaked.saturating_sub(1)
        };
        if a.swimming && a.winded {
            self.drowning += 1;
            if self.drowning >= DROWN_LIMIT {
                self.die(Cause::Drowned);
                return;
            }
        } else {
            self.drowning = self.drowning.saturating_sub(DROWN_RELIEF);
        }
        let Some(mut loss) = frost.filter(|_| !a.sheltered) else {
            self.heat = (self.heat + WARM_STEP).min(FULL * FINE);
            return;
        };
        if self.soaked > 0 {
            loss *= 2;
        }
        if a.crouching {
            loss /= 2;
        }
        self.heat -= loss;
        if self.heat <= 0 {
            self.die(Cause::Cold);
        }
    }

    /// Chute, chaleur, maladie : trois dangers du lieu et du corps, chacun avec son signe et sa
    /// parade (spec 010).
    pub(crate) fn hurt(&mut self, a: &Around) {
        self.land_hard(a.fall);
        self.stew_in_the_sun(a);
        self.sicken(a);
    }

    fn land_hard(&mut self, fall: i32) {
        let safe = self.body.safe_fall;
        if safe <= 0 || fall <= safe {
            return;
        }
        if fall > safe.saturating_mul(FALL_DEADLY) {
            self.die(Cause::Fall);
            return;
        }
        // Une entorse n'est pas une morsure : elle ralentit, elle ne s'infecte pas.
        self.wound = self.wound.max(WOUND);
        self.events.push(Event::Fell);
    }

    fn stew_in_the_sun(&mut self, a: &Around) {
        let shade = a.cover || a.sheltered;
        let mut felt = a.warmth + EFFORT[a.gait as usize];
        if !shade {
            felt += SUN * a.sun.clamp(0, 1_000) / 1_000;
        }
        if a.depth > WETTING {
            felt -= 2 * WET_RELIEF;
        } else if self.soaked > 0 {
            felt -= WET_RELIEF;
        }
        let before = self.stew;
        let excess = felt - STIFLING;
        if excess > 0 && !shade && self.heats {
            let step = FULL * FINE / (STEW_SECONDS * SECOND as i32);
            self.stew = (before + step * excess.min(250) / 100).min(FULL * FINE);
        } else {
            self.stew = (before - COOL_STEP).max(0);
        }
        if before < SCORCHED && self.stew >= SCORCHED {
            self.events.push(Event::Scorched);
        }
        if self.stew < FULL * FINE {
            self.stroke = 0;
            return;
        }
        self.stroke += 1;
        if self.stroke > STROKE_LIMIT {
            self.die(Cause::Heat);
        }
    }

    fn sicken(&mut self, a: &Around) {
        if self.drinking && a.foul {
            if self.taint == 0 {
                self.events.push(Event::Foul);
            }
            self.taint += 1;
            if self.taint == TAINT_LIMIT * self.toughness() && self.sickens {
                self.fall_ill(Source::Water);
            }
        } else if !a.at_water {
            self.taint = 0;
        }
        // L'eau vive lave une plaie, qu'on y marche ou qu'on y boive.
        if self.dirty && !a.foul && (a.depth > WETTING || self.drinking) {
            self.dirty = false;
            self.events.push(Event::Washed);
        }
        if self.dirty && self.wound == 0 {
            self.dirty = false;
            if self.sickens && !self.body.hardy {
                self.fall_ill(Source::Wound);
            }
        }
        if self.sick == 0 {
            return;
        }
        self.sick += 1;
        if a.resting {
            self.rested += 1;
        }
        if self.cure >= CURE || self.rested > REST_CURE {
            (self.sick, self.cure, self.rested) = (0, 0, 0);
            self.events.push(Event::Cured);
        } else if self.sick > SICK_LIMIT {
            self.die(Cause::Sick);
        }
    }

    fn fall_ill(&mut self, from: Source) {
        if self.sick == 0 {
            (self.sick, self.cure, self.rested) = (1, 0, 0);
            self.events.push(Event::Sickened { from });
        }
    }

    /// Une première morsure blesse, et rend vrai ; une seconde, avant que la plaie se ferme, tue.
    pub(crate) fn bite(&mut self, cause: Cause) -> bool {
        if self.wound > 0 {
            self.die(cause);
            return false;
        }
        (self.wound, self.dirty) = (WOUND, true);
        true
    }

    /// Fin du pas d'un corps qui vit encore : la charogne s'oublie dès qu'on cesse d'en manger.
    pub(crate) fn digest(&mut self) {
        if !self.eating {
            self.rot = self.rot.saturating_sub(1);
        }
    }

    fn die(&mut self, cause: Cause) {
        if self.over.is_some() {
            return;
        }
        if self.mercy {
            // La première mort de la partie est rattrapée, une fois : le corps repart sur place.
            self.mercy = false;
            self.recover();
            self.hush = HUSH;
            self.events.push(Event::Spared { cause });
            return;
        }
        self.over = Some(Some(cause));
        self.events.push(Event::Died { cause });
    }

    /// Reprise après une mort : à l'appelant de dire où, et à quelle heure.
    pub(crate) fn revive(&mut self) {
        self.over = None;
        self.recover();
        self.drinking = false;
    }

    /// Le lieu a changé sous le corps : ni froid, ni soleil, ni eau de l'ancien.
    pub(crate) fn dry_off(&mut self) {
        self.heat = FULL * FINE;
        (self.soaked, self.drowning, self.stew, self.stroke) = (0, 0, 0, 0);
    }

    /// Un corps comme au mieux : aucune plaie, aucun mal, réserves pleines.
    pub(crate) fn refill(&mut self) {
        self.recover();
        (self.hunger, self.thirst) = (FULL * FINE, FULL * FINE);
    }

    /// Un corps remis d'aplomb, la moitié de ses réserves au moins.
    fn recover(&mut self) {
        let half = FULL * FINE / 2;
        self.hunger = self.hunger.max(half);
        self.thirst = self.thirst.max(half);
        self.heat = FULL * FINE;
        (self.starving, self.soaked, self.wound, self.chewing) = (0, 0, 0, 0);
        (self.drowning, self.stew, self.stroke) = (0, 0, 0);
        (self.taint, self.rot, self.dirty) = (0, 0, false);
        (self.sick, self.cure, self.rested) = (0, 0, 0);
    }
}
