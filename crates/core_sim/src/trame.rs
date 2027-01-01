//! La Trame (spec 011), côté règles : ce que la cellule offre, ce que coûte un corps, et le refus.
//!
//! Fonctions pures, en entiers. Les choix arrivent en pour cent ([`Choices`]), sans rien savoir de
//! `creature_mesh` ; le corps lui-même et ses sens se mesurent ailleurs.
//!
//! Tout est en pour cent d'étoffe, et provisoire.

use creature_core::cell::OrganelleKind;
use creature_core::{Diet, Senses};

use crate::rules::{food_matter, matter_of, tier_radius, PHASE_GOAL_TIER, PLAYER_START_TIER};
use crate::{PlayerId, SiteModifiers, World};

/// Étoffe de base, et la plus grande qu'une cellule puisse amasser.
pub const BASE_BUDGET: i32 = 100;
pub const MOST_BUDGET: i32 = 130;
/// Ce qu'ajoutent un palier de plus que le but, un surcroît, et des réserves pleines.
const TIER_CLOTH: i32 = 10;
const SURPLUS_CLOTH: i32 = 10;
const RESERVE_CLOTH: i32 = 10;

/// Le corps hérité, sans rien changer.
pub const INHERITED: i32 = 60;
/// Les plus grandes tailles du réglage, en % de l'hérité : celles de `creature_mesh::trame`, que cette crate ne voit
/// pas. Un essai du pont les tient égales.
pub const MOUTH_LARGEST: i32 = 160;
pub const EYES_LARGEST: i32 = 130;
/// Prix et faim d'une bouche ou d'yeux à leur plus grande taille, et cette taille.
///
/// Les prix se règlent ensemble : quatre choix forts (grande bouche, grands yeux, seconde paire,
/// régime contraire). Le budget de base en paie deux, un budget de 120 en paie trois, le plus
/// grand les paie tous.
const MOUTH: Growth = Growth {
    largest: MOUTH_LARGEST,
    cloth: 16,
    hunger: 3,
};
const EYES: Growth = Growth {
    largest: EYES_LARGEST,
    cloth: 18,
    hunger: 4,
};
const EXTRA_PAIR: i32 = 18;
const EXTRA_PAIR_HUNGER: i32 = 3;
const AGAINST_DIET: i32 = 16;
/// Prix et faim du squelette et de la chair, dans l'ordre de [`Frame::from_codes`] ; pour chacun,
/// le premier cran, celui du milieu, le dernier.
///
/// - Trois choix forts : grand corps, pattes longues, muscles forts. Même réglage que la bouche et
///   les yeux : le budget de base paie deux choix forts, 120 en paie trois, 130 en paie quatre.
/// - Course, saut, souffle, nage, creusement et bouchée se mesurent sur le corps : rien ici ne les
///   compte. La faim, elle, ne lit pas la masse : elle prend environ 1 % ici pour 12 % de dépense
///   au repos mesurée en plus ou en moins.
/// - La corpulence va à l'inverse : la graisse mange peu et fait des réserves, un corps sec n'en a
///   pas.
/// - Le cuir alourdit et ralentit déjà le corps mesuré, et la rive ne lui fait rien protéger : il
///   ne coûte rien tant que c'est vrai.
const FRAME: [Notches; 5] = [
    Notches::new([0, 0, 18], [-4, 0, 8]),
    Notches::new([0, 0, 16], [-1, 0, 2]),
    Notches::new([0, 0, 16], [-1, 0, 3]),
    Notches::new([0, 0, 6], [3, 0, -3]),
    Notches::new([0, 0, 0], [0, 0, 0]),
];
/// L'étoffe non dépensée devient des réserves de départ, en pour cent d'une réserve pleine : tant
/// au plus, atteint par le corps hérité au budget de base.
pub const MOST_SPARE: i32 = 15;
/// Un lieu sombre a déjà ouvert les yeux de la cellule : les agrandir y coûte moitié prix.
const DIM_LIGHT: i32 = 70;

/// À partir de cette part de proies dans la matière mangée, en pour cent, le mêle-tout est offert.
const PREY_SHARE: u64 = 25;
/// La Braise fait voir plus loin la nuit, en pour cent.
const EMBER_NIGHT: i32 = 115;
/// Tant de grains cherchés pèsent autant qu'une proie chargée ou un prédateur fui.
const GRAINS_PER_DEED: u32 = 20;

struct Growth {
    largest: i32,
    cloth: i32,
    hunger: i32,
}

impl Growth {
    /// Part de `most` due à cette taille, arrondie vers le haut. Rétrécir ne coûte ni ne rend rien.
    fn part(&self, size: u8, most: i32) -> i32 {
        let over = (i32::from(size) - 100).max(0);
        (over * most + self.largest - 101) / (self.largest - 100)
    }
}

struct Notches {
    cloth: [i32; 3],
    hunger: [i32; 3],
}

impl Notches {
    const fn new(cloth: [i32; 3], hunger: [i32; 3]) -> Self {
        Self { cloth, hunger }
    }
}

/// Ce que la cellule a vécu, réduit à ce que la Trame lit. [`World::cell_life`] la remplit.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct CellLife {
    /// Palier de la cellule au moment de l'Étiage, et surcroît.
    pub tier: u8,
    pub surplus: bool,
    /// Énergie en réserve, en pour cent de ce que le corps peut garder.
    pub reserves: u8,
    /// Matière mangée : grains, et proies vivantes.
    pub grain_matter: u64,
    pub prey_matter: u64,
    /// Une Cornue, une Braise gardée à une division.
    pub retort: bool,
    pub ember: bool,
    /// Tempérament joué : prédateurs fuis, nourriture cherchée, proies chargées.
    pub fled: u32,
    pub sought: u32,
    pub charged: u32,
}

/// Le sens que la cellule offre. Rien ne le lit encore dans la règle : ouïe et flair attendent leur
/// ligne de trame.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Gift {
    Hearing = 1,
    Smell = 2,
    ForwardEyes = 3,
}

/// Ce que la cellule rend gratuit. La charpente héritée l'est toujours : elle est dans
/// [`INHERITED`].
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Leanings {
    pub diet: Diet,
    /// Agrandir la bouche ne donne pas plus faim.
    pub easy_mouth: bool,
    /// Portée de vue la nuit, en pour cent de celle que le corps mesure.
    pub night: i32,
    pub gift: Option<Gift>,
}

impl Leanings {
    /// Les sens mesurés sur le corps, avec ce que la cellule leur ajoute. À passer à la rive.
    pub fn sharpen(&self, senses: Senses) -> Senses {
        Senses {
            night_pm: (senses.night_pm * self.night.max(0) as u64 / 100).min(1_000),
            ..senses
        }
    }
}

/// Les choix du joueur. Tailles en pour cent de l'héritée.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Choices {
    /// `None` : le joueur n'a rien dit, rien n'est dû.
    pub diet: Option<Diet>,
    /// Celle que le corps montre : au-delà de sa fente, rien n'est dû (décision 330). L'appelant la borne
    /// (`creature_mesh::trame::paid_mouth`), cette crate ne voit pas le crâne.
    pub mouth_size: u8,
    /// Déplacer est gratuit : gardé pour l'affichage du prix, geste par geste.
    pub mouth_moved: bool,
    pub eyes_size: u8,
    pub eyes_moved: bool,
    pub eye_pairs: u8,
}

impl Default for Choices {
    fn default() -> Self {
        Self {
            diet: None,
            mouth_size: 100,
            mouth_moved: false,
            eyes_size: 100,
            eyes_moved: false,
            eye_pairs: 1,
        }
    }
}

/// Les choix du squelette et de la chair. Par défaut : le corps hérité.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Frame([u8; 5]);

impl Frame {
    /// Codes du corps, des pattes, des muscles, de la corpulence et du cuir, dans l'ordre des octets
    /// sauvegardés : 0 hérité, puis 1 à 3 du plus modeste au plus fort. `None` : un code inconnu.
    pub fn from_codes(codes: [u8; 5]) -> Option<Self> {
        codes.iter().all(|c| *c <= 3).then_some(Self(codes))
    }

    fn sum(&self, of: impl Fn(&Notches) -> [i32; 3]) -> i32 {
        let chosen = FRAME.iter().zip(self.0).filter(|(_, code)| *code > 0);
        chosen.map(|(n, code)| of(n)[usize::from(code) - 1]).sum()
    }
}

/// Étoffe amassée par la cellule, de [`BASE_BUDGET`] à [`MOST_BUDGET`].
pub fn budget(life: &CellLife) -> i32 {
    let tiers = i32::from(life.tier.saturating_sub(PHASE_GOAL_TIER));
    let surplus = if life.surplus { SURPLUS_CLOTH } else { 0 };
    let reserves = i32::from(life.reserves.min(100)) * RESERVE_CLOTH / 100;
    (BASE_BUDGET + tiers * TIER_CLOTH + surplus + reserves).min(MOST_BUDGET)
}

pub fn leanings(life: &CellLife) -> Leanings {
    let eaten = life.grain_matter.saturating_add(life.prey_matter);
    let hunted = eaten > 0
        && u128::from(life.prey_matter) * 100 >= u128::from(eaten) * u128::from(PREY_SHARE);
    // À égalité, le premier de la liste.
    let mut gift = (0, None);
    for (count, sense) in [
        (life.fled, Gift::Hearing),
        (life.sought, Gift::Smell),
        (life.charged, Gift::ForwardEyes),
    ] {
        if count > gift.0 {
            gift = (count, Some(sense));
        }
    }
    Leanings {
        diet: if hunted { Diet::Omnivore } else { Diet::Grazer },
        easy_mouth: life.retort,
        night: if life.ember { EMBER_NIGHT } else { 100 },
        gift: gift.1,
    }
}

/// Étoffe que demande ce corps. `site` : rang du lieu de naissance (voir [`crate::sites`]).
pub fn price(leanings: &Leanings, site: u8, choices: &Choices) -> i32 {
    let mut eyes = EYES.part(choices.eyes_size, EYES.cloth);
    if SiteModifiers::for_site(site).light <= DIM_LIGHT {
        eyes = (eyes + 1) / 2;
    }
    let against = choices.diet.is_some_and(|diet| diet != leanings.diet);
    INHERITED
        + MOUTH.part(choices.mouth_size, MOUTH.cloth)
        + eyes
        + extra_pairs(choices) * EXTRA_PAIR
        + if against { AGAINST_DIET } else { 0 }
}

/// Faim en plus, en pour cent. À passer à la rive.
pub fn upkeep(leanings: &Leanings, choices: &Choices) -> i32 {
    let mouth = if leanings.easy_mouth {
        0
    } else {
        MOUTH.part(choices.mouth_size, MOUTH.hunger)
    };
    mouth + EYES.part(choices.eyes_size, EYES.hunger) + extra_pairs(choices) * EXTRA_PAIR_HUNGER
}

/// [`price`], squelette et chair compris. Un cran modeste ne coûte ni ne rend d'étoffe.
pub fn framed_price(leanings: &Leanings, site: u8, choices: &Choices, frame: &Frame) -> i32 {
    price(leanings, site, choices) + frame.sum(|n| n.cloth)
}

/// [`upkeep`], squelette et chair compris. Un corps modeste allège la faim des autres choix, jamais
/// celle du corps hérité : le total ne descend pas sous 0.
pub fn framed_upkeep(leanings: &Leanings, choices: &Choices, frame: &Frame) -> i32 {
    (upkeep(leanings, choices) + frame.sum(|n| n.hunger)).max(0)
}

fn extra_pairs(choices: &Choices) -> i32 {
    i32::from(choices.eye_pairs.saturating_sub(1))
}

/// Faux : ce corps est trop cher, le serveur le refuse.
pub fn accept(budget: i32, price: i32) -> bool {
    price <= budget
}

/// Réserves de départ en plus, en pour cent d'une réserve pleine, de 0 à [`MOST_SPARE`]. À passer
/// à [`Shore::stock`](crate::shore::Shore::stock).
pub fn spare(budget: i32, price: i32) -> i32 {
    let whole = BASE_BUDGET - INHERITED;
    let left = budget.saturating_sub(price).clamp(0, whole);
    left * MOST_SPARE / whole
}

impl World {
    /// Le vécu de la cellule de ce joueur, tel que la Trame le lit. À demander avant de fermer la
    /// partie de la cellule.
    ///
    /// Le bilan ne garde ni la matière des proies (comptées ici à la taille du palier de départ),
    /// ni les affûts, ni la recherche (déduite du nombre de grains).
    pub fn cell_life(&self, id: PlayerId) -> Option<CellLife> {
        let (player, report) = (self.player(id)?, self.report(id)?);
        let cell = self.cell(player.cell);
        let reserves = cell.map_or(0, |c| {
            let full = i64::from(self.energy_capacity(c).max(1));
            (i64::from(c.energy) * 100 / full).clamp(0, 100) as u8
        });
        let grains = (0u8..).zip(report.eaten_food);
        let prey = matter_of(tier_radius(PLAYER_START_TIER)) as u64;
        Some(CellLife {
            tier: cell.map_or(player.lineage_tier, |c| c.tier),
            surplus: self.surplus(id),
            reserves,
            grain_matter: grains
                .map(|(kind, count)| food_matter(kind) as u64 * u64::from(count))
                .sum(),
            prey_matter: prey * u64::from(report.eaten_prey),
            retort: report.organelles.contains(&OrganelleKind::Retort),
            ember: report.organelles.contains(&OrganelleKind::Ember),
            fled: report.grazed.saturating_add(report.touched),
            sought: report.eaten_food.iter().sum::<u32>() / GRAINS_PER_DEED,
            charged: report.eaten_prey,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn placing_is_free_and_growing_adding_or_contradicting_is_paid() {
        let life = CellLife {
            grain_matter: 76,
            prey_matter: 24,
            ..CellLife::default()
        };
        let cell = leanings(&life);
        assert_eq!(cell.diet, Diet::Grazer);
        let cost = |choices: Choices| price(&cell, 1, &choices);
        let kept = Choices::default();
        assert_eq!(cost(kept), 60);
        let moved = Choices {
            diet: Some(Diet::Grazer),
            mouth_moved: true,
            eyes_moved: true,
            ..kept
        };
        assert_eq!(cost(moved), 60);
        let against = Choices {
            diet: Some(Diet::Omnivore),
            ..kept
        };
        assert_eq!(cost(against), 76);
        let four_eyes = Choices {
            eye_pairs: 2,
            ..kept
        };
        assert_eq!((cost(four_eyes), upkeep(&cell, &four_eyes)), (78, 3));
        let big = Choices {
            mouth_size: 160,
            eyes_size: 130,
            ..kept
        };
        assert_eq!((cost(big), upkeep(&cell, &big)), (94, 7));
        assert_eq!(price(&cell, 5, &big), 85);
        let small = Choices {
            mouth_size: 60,
            eyes_size: 80,
            ..kept
        };
        assert_eq!((cost(small), upkeep(&cell, &small)), (60, 0));
        // Un cran d'yeux, de 10 %, coûte le tiers du plus grand.
        let notch = Choices {
            eyes_size: 110,
            ..kept
        };
        assert_eq!((cost(notch), upkeep(&cell, &notch)), (66, 2));
        assert!(accept(100, 100) && !accept(100, 101));
    }

    #[test]
    fn a_plain_cell_pays_two_strong_choices_a_rich_one_more() {
        let life = |surplus, reserves| CellLife {
            tier: PHASE_GOAL_TIER,
            surplus,
            reserves,
            ..CellLife::default()
        };
        let (plain, good) = (budget(&life(false, 0)), budget(&life(true, 100)));
        let rich = budget(&CellLife {
            tier: PHASE_GOAL_TIER + 1,
            ..life(true, 100)
        });
        let cell = leanings(&life(false, 0));
        // Chaque bit est un choix fort, sur un site clair (1) ou sombre (5).
        for (site, mask) in [1, 5]
            .into_iter()
            .flat_map(|s| (0..16).map(move |m| (s, m)))
        {
            let has = |bit: u32| mask & (1 << bit) != 0;
            let choices = Choices {
                mouth_size: if has(0) { 160 } else { 100 },
                eyes_size: if has(1) { 130 } else { 100 },
                eye_pairs: if has(2) { 2 } else { 1 },
                diet: has(3).then_some(Diet::Omnivore),
                ..Choices::default()
            };
            let asked = price(&cell, site, &choices);
            let count = u32::count_ones(mask);
            let told = format!("site {site}, choices {mask:04b}: {asked}");
            assert_eq!(accept(plain, asked), count <= 2, "{told}");
            assert_eq!(accept(good, asked), count <= 3 || site == 5, "{told}");
            assert!(accept(rich, asked), "{told}");
        }
    }

    fn every_frame() -> impl Iterator<Item = [u8; 5]> {
        (0..1_024u32).map(|n| std::array::from_fn(|i| (n >> (2 * i) & 3) as u8))
    }

    #[test]
    fn an_inherited_frame_changes_nothing_and_no_frame_is_cheaper() {
        let kept = Choices::default();
        let big = Choices {
            eyes_size: 130,
            eye_pairs: 2,
            ..kept
        };
        let cell = leanings(&CellLife::default());
        // 2 : le cran du milieu, le même corps que l'hérité.
        for codes in [[0; 5], [2; 5]] {
            let frame = Frame::from_codes(codes).unwrap();
            for (site, choices) in (0..=10).flat_map(|s| [(s, kept), (s, big)]) {
                let asked = framed_price(&cell, site, &choices, &frame);
                assert_eq!(asked, price(&cell, site, &choices));
                let hunger = framed_upkeep(&cell, &choices, &frame);
                assert_eq!(hunger, upkeep(&cell, &choices));
            }
        }
        for codes in every_frame() {
            let frame = Frame::from_codes(codes).unwrap();
            let asked = framed_price(&cell, 1, &kept, &frame);
            assert!((INHERITED..=INHERITED + 56).contains(&asked), "{codes:?}");
            let hunger = framed_upkeep(&cell, &kept, &frame);
            assert!((0..=16).contains(&hunger), "{codes:?}");
        }
        for at in 0..5 {
            let mut codes = [0; 5];
            codes[at] = 4;
            assert_eq!(Frame::from_codes(codes), None);
        }
    }

    #[test]
    fn a_stronger_notch_never_costs_less() {
        let cell = leanings(&CellLife::default());
        let eyes = Choices {
            eyes_size: 130,
            ..Choices::default()
        };
        for codes in every_frame() {
            for at in (0..5).filter(|at| (1..3).contains(&codes[*at])) {
                let mut more = codes;
                more[at] += 1;
                let [low, high] = [codes, more].map(|c| Frame::from_codes(c).unwrap());
                let told = format!("{codes:?} {more:?}");
                let cost = |f| framed_price(&cell, 1, &eyes, &f);
                assert!(cost(low) <= cost(high), "{told}");
                let hunger = |f| framed_upkeep(&cell, &eyes, &f);
                // La corpulence seule va à l'inverse : des réserves.
                let (less, plus) = if at == 3 { (high, low) } else { (low, high) };
                assert!(hunger(less) <= hunger(plus), "{told}");
            }
        }
    }

    /// Le réglage commun aux sept choix forts, sur tous les sites et pour les deux penchants.
    #[test]
    fn a_plain_cell_pays_two_strong_choices_frame_included() {
        for (site, prey_matter) in (0..=10).flat_map(|s| [(s, 0), (s, 1)]) {
            let cell = leanings(&CellLife {
                prey_matter,
                ..CellLife::default()
            });
            let against = match cell.diet {
                Diet::Grazer => Diet::Omnivore,
                Diet::Omnivore => Diet::Grazer,
            };
            let dim = SiteModifiers::for_site(site).light <= DIM_LIGHT;
            for mask in 0u32..128 {
                let has = |bit: u32| mask & (1 << bit) != 0;
                let notch = |bit| if has(bit) { 3 } else { 0 };
                let choices = Choices {
                    mouth_size: if has(0) { 160 } else { 100 },
                    eyes_size: if has(1) { 130 } else { 100 },
                    eye_pairs: if has(2) { 2 } else { 1 },
                    diet: has(3).then_some(against),
                    ..Choices::default()
                };
                let frame = Frame::from_codes([notch(4), notch(5), notch(6), 0, 0]).unwrap();
                let asked = framed_price(&cell, site, &choices, &frame);
                let count = mask.count_ones();
                let told = format!("site {site}, choices {mask:07b}: {asked}");
                assert_eq!(accept(BASE_BUDGET, asked), count <= 2, "{told}");
                // Des yeux à moitié prix, sur un site sombre, laissent passer un choix de plus.
                let eased = dim && has(1);
                assert!(accept(120, asked) == (count <= 3) || eased, "{told}");
                assert_eq!(accept(MOST_BUDGET, asked), count <= 4, "{told}");
            }
        }
    }

    #[test]
    fn cloth_left_over_becomes_reserves() {
        assert_eq!(spare(BASE_BUDGET, INHERITED), 15);
        assert_eq!(spare(MOST_BUDGET, INHERITED), 15);
        assert_eq!(
            (spare(100, 80), spare(100, 100), spare(100, 101)),
            (7, 0, 0)
        );
        assert_eq!(spare(i32::MAX, i32::MIN), 15);
    }

    #[test]
    fn the_cell_sets_the_budget_and_what_is_offered() {
        let plain = CellLife {
            tier: PHASE_GOAL_TIER,
            ..CellLife::default()
        };
        assert_eq!(budget(&plain), 100);
        let rich = CellLife {
            tier: u8::MAX,
            surplus: true,
            reserves: 100,
            grain_matter: 75,
            prey_matter: 25,
            retort: true,
            ember: true,
            charged: 4,
            sought: 2,
            ..plain
        };
        assert_eq!(budget(&rich), 130);
        let offered = leanings(&rich);
        assert_eq!(offered.diet, Diet::Omnivore);
        assert_eq!(offered.gift, Some(Gift::ForwardEyes));
        let big = Choices {
            mouth_size: 160,
            ..Choices::default()
        };
        assert_eq!(upkeep(&offered, &big), 0);
        let senses = Senses {
            night_pm: 500,
            ..Senses::default()
        };
        assert_eq!(offered.sharpen(senses).night_pm, 575);
    }
}
