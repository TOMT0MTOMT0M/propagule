//! La ponte (spec 008, critère 8) : trois petits, chacun avec **une** différence de corps que l'on
//! voit et que l'on peut nommer. Le gain n'est écrit nulle part : [`Capabilities`] le lit sur le
//! corps du parent et sur celui du petit. Fonction pure : même parent, même graine, même vécu,
//! mêmes petits.
//!
//! Une nature pousse sa forme cran par cran ([`vary`]), le corps revient au poids voulu ([`fit`]),
//! puis la chair (jamais la forme) rattrape ce que le reste a perdu ([`mend`]). Le premier cran qui
//! gagne [`GAIN_PM`], qui se voit et qui ne coûte rien de sensible est le petit. S'il n'y en a pas,
//! le meilleur approchant. Les petits qui changent se distinguent de leur mère et entre eux ([`trio`]) ;
//! s'il en manque, un petit fidèle à sa mère prend la place ([`Trait::Faithful`]).
//!
//! Chaque partie reste dans les proportions d'un animal réel ([`MOST_PM`], [`LEAST_PM`]). Au
//! plafond, elle s'arrête, et une autre forme du même avantage prend le relais. Une lignée au bout
//! de ses formes ouvre la règle tour par tour ([`ROUNDS`]).
//!
//! Formes d'après `docs/references/anatomie-mammiferes.md` (§ 1 et 7) et `biomecanique.md` (§ 2).
//! Valeurs provisoires (spec 010).

use crate::mesher::Stop;
use crate::samples::{rebuilt, Build};
use crate::shape::{braced, Leg, Plan};
use creature_core::capabilities::Flight;
use creature_core::tissue::{Claws, Joint, OrganKind, Veil, VeilKind};
use creature_core::{
    Body, Capabilities, Part, Recipe, RecipeError, Segment, SegmentKind, SplitMix64,
};

/// Toujours trois, quel que soit le corps de la mère.
pub const LITTER: usize = 3;
/// Ce qu'un petit gagne sur ce qu'il annonce, en millièmes.
pub const GAIN_PM: i64 = 250;
/// Le moins qu'un petit gagne, sauf au dernier tour. Un joueur compare deux allures de mémoire, d'un
/// jour à l'autre : l'œil ne distingue deux vitesses vues à la suite qu'à partir de 5 % environ, et
/// dans de bonnes conditions. En dessous du double, un gain n'est qu'un chiffre à l'écran.
pub const LEAST_GAIN_PM: i64 = 100;
/// Au dernier tour, une lignée au bout de ses formes ne gagne plus que ceci : la limite de ce que
/// l'œil distingue.
pub const LATE_GAIN_PM: i64 = 50;
/// Ce qu'il peut perdre ailleurs sans que cela se sente : la moitié de ce que l'œil distingue.
pub const SPARE_PM: i64 = 25;
/// Le plus qu'un petit perde ailleurs, sauf à creuser, qui a son plancher ([`DIG_FLOOR`]).
pub const LOSS_PM: i64 = 150;
/// Poids d'un petit, en millièmes de celui de sa mère. En bas, de quoi manger un quart de moins (la
/// dépense suit la masse à la puissance 3/4 : 25 % de moins demandent 26 % de masse). En haut, un
/// poitrail plus profond, sans changer de gabarit.
pub const KIN_PM: (u64, u64) = (650, 1_150);
/// Les corps que la Trame donne, de 2,7 à 162 kg. Une borne ne condamne pas un corps déjà dehors :
/// elle lui interdit d'empirer.
pub const MASS_G: (u64, u64) = (2_500, 170_000);
/// Un trait se voit : écart, en millièmes du gabarit ([`side_mm`]), puis de la partie. Pour une bête
/// de 20 kg, 40 mm, soit quatre pixels à dix mètres en 1080p. La caméra recule avec les pattes : le
/// seuil suit donc le gabarit.
pub const SEEN_PM: (i32, i32) = (150, 200);
/// Et le produit des deux : une grande partie qui change peu, ou une petite qui change beaucoup, ne
/// se remarque que si l'autre écart suit. Une lame de queue 30 % plus large, 16 % du gabarit, ne se
/// voyait pas sur la planche du 27/12.
pub const SEEN_BOTH: i32 = 65_000;
/// Ce que pèse un petit, en millièmes de sa mère : un peu plus s'il est bâti sur sa force, un peu
/// moins s'il court, bondit ou plane. Il ne mange que 2 % de plus, sous ce qui se sent, et cela rend à
/// la lignée ce que les corps fins lui ôtent.
const STOUT_PM: u64 = 1_030;
const LIGHT_PM: u64 = 980;
/// Sauf le corps fin, qui en vit : un quart de dépense en moins demande un quart de masse en moins.
const SLIM_PM: u64 = 735;
/// Offert faute de mieux à un joueur qui ne le cherche pas, il maigrit moins.
const TRIM_PM: u64 = 880;
/// Le corps fin sort au tirage d'une portée sur tant : une lignée ne fond que si le joueur le veut.
const SLIM_ODDS: i32 = 4;
/// À cette part de sa borne, une partie s'arrête ; à celle-ci elle se détend chez les autres petits,
/// d'autant à chaque génération.
const STOP_PM: i32 = 980;
const EASE_PERCENT: i32 = 97;
const EASE_PM: u32 = 60;
/// Ce qu'elle garde au moins d'une génération à l'autre, même quand ce qui l'entoure grandit.
const HOLD_PM: i32 = 945;
/// Un fouisseur n'a pas de longues pattes (spec 023, règle 15) : pas de griffes au-delà de cette part
/// de la borne des pattes. Et des pattes qui s'allongent ramènent les griffes de devant à celles de
/// derrière, à cette part près.
const RIVAL_PERCENT: i32 = 85;
const DIGGER_PERCENT: u32 = 125;
/// Ce qu'un gène de chair atteint à force de générations : section du muscle et de l'os, bras de
/// levier, fibres rapides, part élastique. Une mère déjà au-delà garde le sien.
const BULK_MOST: u8 = 200;
const BONE_MOST: u8 = 200;
const LEVER_LEAST: u8 = 20;
const FAST_SPAN: (u8, u8) = (20, 235);
const TENDON_MOST: u8 = 230;
/// La part libre d'un petit tardif, plus longue ou plus courte.
const FREE_PM: (u32, u32) = (1_300, 740);

/// Un tour de tirage. Le suivant ne sert que si trois petits distincts manquent encore, ou si aucun ne
/// répond au vécu.
struct Round {
    /// Ce que les plafonds de course et de bond laissent, en millièmes de leur valeur.
    slack_pm: i64,
    /// Une part libre, la queue ou les pattes, change en plus : elle distingue les petits.
    free: bool,
    /// Dernier tour : le corps fin sort sans attendre son tirage, plus doux si cela se voit, et les
    /// gains de [`LATE_GAIN_PM`] comptent.
    late: bool,
}

const ROUNDS: [Round; 3] = [
    Round {
        slack_pm: 1_000,
        free: false,
        late: false,
    },
    Round {
        slack_pm: 1_200,
        free: true,
        late: false,
    },
    Round {
        slack_pm: 1_200,
        free: true,
        late: true,
    },
];
/// Une variation est poussée d'autant de crans qu'il faut, jamais plus.
const NOTCHES: i32 = 12;
/// Après tant de refus francs de suite, les crans suivants ne s'essaient pas.
const WALLS: u32 = 3;
/// Passes de chair, au plus, pour rattraper ce qu'une forme a coûté.
const REPAIRS: u32 = 8;
/// Une perte se répare avant de se sentir, en millièmes.
const MEND_PM: i64 = 15;
/// Au fil des générations, le corps reste jouable.
const FLOORS: [(Measure, i64); 4] = [
    (Measure::Sprint, 4_500),
    (Measure::Swim, 450),
    (Measure::Jump, 150),
    (Measure::Dig, DIG_FLOOR),
];
/// Une mère déjà dessous garde le sien. Les corps de départ creusent de 55 à 620.
pub const DIG_FLOOR: i64 = 40;
const SPRINT_CEILING: i64 = 17_000;
/// Le bondisseur vise jusqu'ici ; les autres natures ne vont pas au-delà de la limite.
const JUMP_CEILING: i64 = 2_000;
const JUMP_LIMIT: i64 = 2_400;
/// « Sans limite » vaut quatre minutes de sprint ou de vol battu, la plus grande durée : l'atteindre
/// est un gain, le perdre une perte.
const ENDLESS_MS: u64 = 240_000;
/// Au-delà d'une minute, en perdre ne se sent pas.
const LONG_MS: i64 = 60_000;

/// Ce qu'une ponte exige d'un petit. Par défaut, la règle du jeu.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Rules {
    pub gain_pm: i64,
    /// Perte ailleurs qui ne compte pas comme un prix.
    pub spare_pm: i64,
    /// Poids permis, bornes comprises, en millièmes de celui de la mère.
    pub kin_pm: (u64, u64),
    /// Poids permis dans tous les cas, en grammes.
    pub mass_g: (u64, u64),
}

impl Default for Rules {
    fn default() -> Self {
        Self {
            gain_pm: GAIN_PM,
            spare_pm: SPARE_PM,
            kin_pm: KIN_PM,
            mass_g: MASS_G,
        }
    }
}

/// Pourquoi une nature ne donne pas de petit.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    /// Rien à changer sur ce corps, ou recette impossible.
    Nothing,
    Fragile,
    /// Il volait, il ne vole plus.
    Grounded,
    /// Une patte ne touche plus le sol, ou le poids sort des appuis.
    Stance,
    Mass,
    /// Trop lent, à terre ou dans l'eau, ou bond trop court.
    Floor,
    /// Course ou bond déjà au plafond.
    Ceiling,
    /// Une partie sort des proportions d'un animal.
    Proportion,
    /// Il perd trop ailleurs.
    Loss,
    /// La forme ne se voit pas assez.
    Faint,
    /// Gain trop petit, même au dernier cran.
    Gain,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Trait {
    /// Pattes plus longues.
    Legs = 0,
    /// Palmures entre les doigts.
    Webs = 1,
    /// Cuisses fortes, bas de patte arrière plus long.
    Springs = 2,
    /// Poitrail plus profond : plus de souffle.
    Chest = 3,
    /// Voiles plus amples.
    Veils = 4,
    /// Vessie de gaz, ventre rond : un corps plus léger en vol.
    Bladder = 5,
    /// Queue en lame, plus longue et plus haute.
    Blade = 6,
    /// Mains de fouisseur : doigts, griffes et avant-bras.
    Claws = 7,
    /// Taille creusée : il mange moins.
    Slim = 8,
    /// La forme de sa mère, sans gain ni perte, dans une nuance voisine de sa robe. Jamais tiré : il
    /// prend la place qu'aucun petit différent ne peut prendre.
    Faithful = 9,
}

/// Celles qui se tirent.
pub const TRAITS: [Trait; 9] = [
    Trait::Legs,
    Trait::Webs,
    Trait::Springs,
    Trait::Chest,
    Trait::Veils,
    Trait::Bladder,
    Trait::Blade,
    Trait::Claws,
    Trait::Slim,
];

/// Ce qui se compare d'un corps à l'autre ; plus grand est toujours mieux.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Measure {
    /// mm/s.
    Sprint = 0,
    /// Durée du sprint, ms, quatre minutes au plus.
    Wind = 1,
    /// Hauteur du bond, mm.
    Jump = 2,
    /// Nage en surface, mm/s.
    Swim = 3,
    /// Vitesse sous l'eau, mm/s.
    Dive = 4,
    /// Durée du vol battu, ms, quatre minutes au plus.
    Flap = 5,
    /// Finesse, millièmes.
    Glide = 6,
    /// Terre remuée, mm/s.
    Dig = 7,
    /// Frugalité : l'inverse de la dépense au repos, en unités libres.
    Thrift = 8,
}

pub const MEASURES: [Measure; 9] = [
    Measure::Sprint,
    Measure::Wind,
    Measure::Jump,
    Measure::Swim,
    Measure::Dive,
    Measure::Flap,
    Measure::Glide,
    Measure::Dig,
    Measure::Thrift,
];

impl Measure {
    /// 0 : ce corps n'en est pas capable.
    pub fn of(self, c: &Capabilities) -> i64 {
        let lasts = |able: bool, ms: Option<u64>| match ms {
            _ if !able => 0,
            Some(ms) => ms.min(ENDLESS_MS),
            None => ENDLESS_MS,
        };
        let value = match self {
            Self::Sprint => c.ground.sprint_mm_s,
            Self::Wind => lasts(c.ground.sprint_mm_s > 0, c.ground.sprint_ms),
            Self::Jump => c.jump.height_mm,
            Self::Swim => c.swim.surface_mm_s,
            Self::Dive => c.swim.dive_mm_s,
            Self::Flap => lasts(c.flight.mode >= Flight::Burst, c.wings.flap_ms),
            Self::Glide => c.wings.soar_ratio_pm,
            Self::Dig => c.dig.speed_mm_s[0],
            Self::Thrift => 1_000_000_000 / c.endurance.rest_mw.max(1),
        };
        value as i64
    }
}

/// Ce que la vie du parent a le plus demandé au corps, dans n'importe quelle unité commune.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Habits {
    pub run: u32,
    pub swim: u32,
    pub jump: u32,
    pub fly: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Change {
    pub measure: Measure,
    pub before: i64,
    pub after: i64,
}

impl Change {
    /// Écart en millièmes de l'ancienne valeur ; une capacité neuve compte double.
    pub fn share_pm(&self) -> i64 {
        if self.before == 0 {
            return if self.after > 0 { 1_000 } else { 0 };
        }
        (self.after - self.before) * 1_000 / self.before
    }

    /// Le même écart tel qu'on le sent : une durée qui baisse au-delà d'une minute ne compte pas.
    pub fn felt(self) -> Self {
        let lasts = matches!(self.measure, Measure::Wind | Measure::Flap);
        if !lasts || self.after >= self.before {
            return self;
        }
        Self {
            before: self.before.min(LONG_MS),
            after: self.after.min(LONG_MS),
            ..self
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Hatchling {
    pub nature: Trait,
    /// Crans poussés pour y arriver, sur douze.
    pub notch: u32,
    pub recipe: Recipe,
    /// `None` : fidèle à sa mère.
    pub gain: Option<Change>,
    /// La pire perte ailleurs, telle qu'on la sent ; creuser seulement si rien d'autre ne perd plus de
    /// [`SPARE_PM`]. `None` si rien n'a perdu.
    pub cost: Option<Change>,
    /// Ce qui se voit d'abord sur lui, comparé à sa mère : le plus grand écart en tête.
    pub shown: Vec<Sight>,
    /// Graine de la nuance de robe d'un petit fidèle. La recette ne tient pas la robe : l'écran la
    /// pose.
    pub shade: Option<u64>,
}

impl Hatchling {
    fn faithful(mother: &Recipe, shade: u64) -> Self {
        Self {
            nature: Trait::Faithful,
            notch: 0,
            recipe: mother.clone(),
            gain: None,
            cost: None,
            shown: Vec::new(),
            shade: Some(shade),
        }
    }
}

/// Une partie du corps qui saute aux yeux.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Sight {
    pub feature: Feature,
    pub before_mm: i32,
    pub after_mm: i32,
}

/// Trois petits, toujours. Ceux qui changent sont de natures différentes, chacun la sienne et sa
/// capacité, et le premier répond à ce que le parent a le plus fait. Un petit fidèle prend la place
/// qui reste, deux au plus ; trois seulement pour un corps sans tronc ou sans pattes.
///
/// Fonction pure, sans état partagé : elle s'appelle depuis n'importe quel fil.
pub fn litter(parent: &Recipe, habits: Habits, seed: u64) -> Vec<Hatchling> {
    let rules = Rules::default();
    // Jamais levé : la portée va au bout.
    litter_until(parent, habits, seed, &rules, &Stop::default()).unwrap_or_default()
}

/// [`litter`] pour un fil que l'on peut abandonner : rien si `stop` est levé, au cran suivant.
pub fn litter_until(
    mother: &Recipe,
    habits: Habits,
    seed: u64,
    rules: &Rules,
    stop: &Stop,
) -> Option<Vec<Hatchling>> {
    let mut rng = SplitMix64::new(seed ^ 0xB200_D5ED);
    let mut order = TRAITS;
    for i in (1..order.len()).rev() {
        order.swap(i, rng.range(0, i as i32) as usize);
    }
    let slim = rng.range(0, SLIM_ODDS - 1) == 0;
    let mut young = Parent::of(mother).map_or_else(Vec::new, |mut parent| {
        parent.stop = stop.clone();
        changed(&mut parent, habits, order, slim, rules)
    });
    if stop.raised() {
        return None;
    }
    while young.len() < LITTER {
        young.push(Hatchling::faithful(mother, rng.next_u64()));
    }
    Some(young)
}

/// Les petits qui changent, trois au plus.
fn changed(
    parent: &mut Parent,
    habits: Habits,
    order: [Trait; TRAITS.len()],
    slim: bool,
    rules: &Rules,
) -> Vec<Hatchling> {
    let asked = favourites(habits).next();
    let mut drawn: Vec<Draw> = Vec::new();
    // Rien à changer sur ce corps : aucun tour n'y fera rien.
    let mut barred: Vec<Trait> = Vec::new();
    let mut kept = Vec::new();
    for (turn, round) in ROUNDS.iter().enumerate() {
        parent.slack_pm = round.slack_pm;
        for (place, nature) in order.into_iter().enumerate() {
            let thin = nature == Trait::Slim;
            let known = |d: &Draw| d.young.nature == nature && d.rank <= LAST_RANK;
            // Le dernier tour ne change que le corps fin : les autres ont déjà donné leur mieux.
            let idle = if round.late { !thin } else { thin && !slim };
            if idle || barred.contains(&nature) || drawn.iter().any(known) {
                continue;
            }
            let free = match (round.free, place % 2) {
                (false, _) => Free::Kept,
                (true, 0) => Free::Short,
                (true, _) => Free::Long,
            };
            let mut tried = draw(parent, nature, rules, round, free);
            if round.late && !matches!(&tried, Ok(d) if d.rank <= LATE_RANK) {
                // Un corps à peine plus fin ne se voit pas sur toutes les bêtes.
                tried = draw(parent, nature, rules, &ROUNDS[1], free);
            }
            match tried {
                Ok(mut fresh) => {
                    fresh.turn = turn;
                    let old = drawn.iter().position(|d| d.young.nature == nature);
                    match old {
                        Some(i) if order_of(&fresh) < order_of(&drawn[i]) => drawn[i] = fresh,
                        Some(_) => {}
                        None => drawn.push(fresh),
                    }
                }
                Err(Refusal::Nothing) => barred.push(nature),
                Err(_) => {}
            }
        }
        let open = if round.late { LATE_RANK } else { LAST_RANK };
        // Tri stable : entre deux petits également bons, le tirage décide.
        drawn.sort_by_key(|d| {
            let unasked = d.young.nature == Trait::Slim && !slim;
            let turn = if d.rank > LAST_RANK {
                ROUNDS.len()
            } else {
                d.turn
            };
            let note = if d.rank == 0 { 0 } else { -d.note };
            (d.rank > open, unasked, turn, d.rank, note)
        });
        let ready = &drawn[..drawn.iter().take_while(|d| d.rank <= open).count()];
        let thin = ready.iter().position(|d| d.young.nature == Trait::Slim);
        kept = trio(
            ready,
            favourite(habits, ready),
            thin.filter(|_| slim),
            parent.side,
        );
        let answers = |n: &Trait| ready.iter().any(|d| d.young.nature == *n);
        let answered = asked.is_none_or(|natures| {
            natures.iter().any(answers) || natures.iter().all(|n| barred.contains(n))
        });
        if kept.len() == LITTER && answered {
            break;
        }
    }
    // Rien ne gagne assez : le meilleur candidat quand même, plutôt que trois fois la mère.
    if kept.is_empty() && !drawn.is_empty() {
        kept.push(0);
    }
    let mut young: Vec<Option<Hatchling>> = drawn.into_iter().map(|d| Some(d.young)).collect();
    kept.into_iter().filter_map(|i| young[i].take()).collect()
}

/// Les places des trois premiers petits qui se distinguent tous à l'œil : celui du vécu en tête, le
/// corps fin quand son tour est tiré. Un au moins se lit hors du corps, aux pattes, à la queue ou aux
/// ailes : une aile repliée cache le reste. Un au moins pèse autant que sa mère.
///
/// À défaut, deux petits distincts, ou un seul. Le vécu passe avant le nombre : le troisième sera
/// fidèle.
fn trio(drawn: &[Draw], first: Option<usize>, slim: Option<usize>, side: i32) -> Vec<usize> {
    let apart = |a: usize, b: usize| !seen(&drawn[a].looks, &drawn[b].looks, side).is_empty();
    let outer = |i: usize| {
        let far = |s: &Sight| matches!(s.feature, Feature::Legs | Feature::Tail | Feature::Wing);
        drawn[i].young.shown.iter().any(far)
    };
    let heavy = |i: usize| !light(drawn[i].young.nature);
    let count = drawn.len();
    let three = |must: &[usize]| {
        for far in [true, false] {
            for k in 0..count {
                for j in 0..k {
                    for i in 0..j {
                        let mut three = vec![i, j, k];
                        let holds = must.iter().all(|m| three.contains(m));
                        let reads = !far || three.iter().any(|i| outer(*i));
                        let differ = apart(i, j) && apart(i, k) && apart(j, k);
                        if holds && reads && differ && three.iter().any(|i| heavy(*i)) {
                            three.sort_by_key(|i| Some(*i) != first);
                            return Some(three);
                        }
                    }
                }
            }
        }
        None
    };
    let two = |must: Option<usize>| {
        let pairs = (0..count).flat_map(|j| (0..j).map(move |i| [i, j]));
        let mut pairs = pairs.filter(|p| must.is_none_or(|m| p.contains(&m)));
        let mut pair = pairs.find(|[i, j]| apart(*i, *j))?;
        pair.sort_by_key(|i| Some(*i) != first);
        Some(pair.to_vec())
    };
    let own: Vec<usize> = first.into_iter().collect();
    let both: Vec<usize> = first.into_iter().chain(slim).collect();
    let asked = three(&both).or_else(|| three(&own));
    let asked = asked.or_else(|| first.and_then(|_| two(first)));
    let any = asked.or_else(|| three(&[])).or_else(|| two(None));
    any.unwrap_or_else(|| first.or((count > 0).then_some(0)).into_iter().collect())
}

/// Le vécu ne donne qu'un petit : les deux autres ouvrent d'autres voies.
fn favourite(habits: Habits, drawn: &[Draw]) -> Option<usize> {
    let best = favourites(habits).find_map(|natures| {
        let place = |d: &Draw| natures.iter().position(|n| *n == d.young.nature);
        let own = drawn.iter().enumerate();
        own.filter_map(|(i, d)| Some((d.rank, place(d)?, i))).min()
    });
    best.map(|(.., i)| i)
}

/// Les natures qui répondent à chaque usage, du plus demandé au moins demandé.
fn favourites(h: Habits) -> impl Iterator<Item = &'static [Trait]> {
    let mut uses: [(u32, u32, &'static [Trait]); 4] = [
        (h.run, 3, &[Trait::Legs, Trait::Chest]),
        (h.swim, 2, &[Trait::Webs, Trait::Blade]),
        (h.jump, 1, &[Trait::Springs]),
        (h.fly, 0, &[Trait::Veils, Trait::Bladder]),
    ];
    uses.sort_by(|a, b| b.cmp(a));
    (uses.into_iter())
        .filter(|(asked, ..)| *asked > 0)
        .map(|(_, _, natures)| natures)
}

/// La capacité qu'une nature annonce : neuf natures, neuf capacités. Rien pour un petit fidèle.
pub fn promise(nature: Trait) -> Option<Measure> {
    Some(match nature {
        Trait::Legs => Measure::Sprint,
        Trait::Webs => Measure::Swim,
        Trait::Springs => Measure::Jump,
        Trait::Chest => Measure::Wind,
        Trait::Veils => Measure::Glide,
        Trait::Bladder => Measure::Flap,
        Trait::Blade => Measure::Dive,
        Trait::Claws => Measure::Dig,
        Trait::Slim => Measure::Thrift,
        Trait::Faithful => return None,
    })
}

/// Un trait de la silhouette, en mm sur la recette.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Feature {
    /// Pattes d'appui, sans le pied.
    Legs = 0,
    Neck = 1,
    Tail = 2,
    /// Largeur de la lame de queue.
    Blade = 3,
    /// Tronc, sans le cou.
    Trunk = 4,
    /// Épaisseur du tronc aux épaules, flancs compris.
    Chest = 5,
    /// Et ailleurs.
    Belly = 6,
    /// Le plus étroit du tronc entre deux os.
    Waist = 7,
    Thigh = 8,
    Shoulder = 9,
    /// Pied ou main de la paire de devant, palmure et griffes comprises.
    Hand = 10,
    Foot = 11,
    /// Bas de la patte arrière, du genou au pied.
    Shank = 12,
    Wing = 13,
    Head = 14,
}

const FEATURES: usize = 15;
pub type Silhouette = [i32; FEATURES];

impl Feature {
    pub const ALL: [Self; FEATURES] = [
        Self::Legs,
        Self::Neck,
        Self::Tail,
        Self::Blade,
        Self::Trunk,
        Self::Chest,
        Self::Belly,
        Self::Waist,
        Self::Thigh,
        Self::Shoulder,
        Self::Hand,
        Self::Foot,
        Self::Shank,
        Self::Wing,
        Self::Head,
    ];
}

/// Proportions admises, dans l'ordre de [`Feature`], en millièmes de la longueur du tronc, sans les
/// flancs. Sauf la taille, en millièmes du plus épais du tronc ; la main et le pied, en millièmes du
/// membre entier ; le bas de patte, en millièmes de la patte sans son pied.
///
/// Des estimations, pas des mesures : `plans-de-corps.md` les donne à 15 % près (ligne 6), et les
/// bornes prennent cette marge. Un corps déjà dehors a le droit d'y rester, pas d'empirer, et ses
/// petits y reviennent peu à peu. L'aile dépend du poids : [`bounds`].
#[rustfmt::skip]
pub const MOST_PM: Silhouette = [
    1_915,     // pattes : girafe, dos à 200 et 165 % moins le quart de l'épaisseur du tronc (plans-de-corps.md, l. 13)
    1_610,     // cou : girafe, 140 % (plans-de-corps.md, l. 13)
    1_840,     // queue : varan, 160 % (plans-de-corps.md, l. 22)
    720,       // lame : cétacé, 38 % du corps entier (anatomie-aquatique.md, l. 56) ; supposé : le tronc en fait 60 %
    1_000_000, // tronc : c'est l'unité
    860,       // poitrail : éléphant et bison, 75 % (plans-de-corps.md, l. 14 et 18)
    860,       // ventre : de même
    1_000,     // taille : jamais plus large que le tronc
    400,       // cuisse : sauteuse et bipède, 35 % (plans-de-corps.md, l. 39 et 40)
    345,       // épaule : piliers, 30 % (plans-de-corps.md, l. 34)
    400,       // main : plantigrade, 25 à 35 % de la hauteur (anatomie-mammiferes.md, l. 159) ; supposé : le membre déplié la vaut
    400,       // pied : de même
    840,       // bas de patte : sauteuse, 73 % (plans-de-corps.md, l. 40)
    0,         // aile : voir WING_PM
    1_000,     // tête : sans borne, elle suit le poids (Parent::crowned)
];
#[rustfmt::skip]
pub const LEAST_PM: Silhouette = [
    300, // pattes : supposé, d'après la loutre (plans-de-corps.md, l. 21)
    0, 0, 0, 0,
    190, // poitrail : corps fuselé, 4,5 fois plus long que large (biomecanique.md, l. 213)
    100, // ventre : supposé, au creux du flanc
    470, // taille : le ventre remonte de 25 à 45 % (anatomie-mammiferes.md, l. 110)
    128, // cuisse : longue et basse, 15 % (plans-de-corps.md, l. 41)
    68,  // épaule : bras de la sauteuse, 8 % (plans-de-corps.md, l. 40)
    0, 0,
    380, // bas de patte : piliers, 45 % (plans-de-corps.md, l. 34)
    0,
    0,
];
/// L'aile la plus longue, déployée, en millièmes du tronc, par poids en grammes : la roussette, 1,7 m
/// à 1,4 kg (robes-et-raccords.md, l. 73), soit 1,36 fois la loi des oiseaux, 1,1 M^0,39 m d'envergure
/// (l. 63), sur un tronc de 0,279 M^0,24 m (anatomie-mammiferes.md, l. 28), plus la marge de 15 %.
const WING_PM: [(u64, i32); 5] = [
    (1_000, 3_080),
    (4_000, 3_790),
    (16_000, 4_670),
    (64_000, 5_750),
    (256_000, 7_080),
];

/// Le plancher et le plafond de chaque proportion pour une bête de ce poids.
pub fn bounds(mass_g: u64) -> (Silhouette, Silhouette) {
    let mut most = MOST_PM;
    let steps = WING_PM.windows(2).find(|w| mass_g <= w[1].0);
    let [(low, a), (high, b)] = steps.map_or([WING_PM[3], WING_PM[4]], |w| [w[0], w[1]]);
    let along = (mass_g.clamp(low, high) - low) * 1_000 / (high - low);
    most[Feature::Wing as usize] = a + (b - a) * along as i32 / 1_000;
    (LEAST_PM, most)
}
/// Les griffes de devant, au plus tant de fois celles de derrière (anatomie-mammiferes.md, l. 161).
const FORE_CLAW: u16 = 3;

/// Les natures d'un corps plus léger que celui de sa mère.
fn light(nature: Trait) -> bool {
    matches!(
        nature,
        Trait::Legs | Trait::Springs | Trait::Veils | Trait::Slim
    )
}

/// La partie que le nom d'une nature annonce : elle se voit, ou le petit n'a pas ce nom.
pub fn named(nature: Trait) -> &'static [Feature] {
    use Feature::*;
    match nature {
        Trait::Legs => &[Legs],
        Trait::Webs => &[Foot, Hand],
        Trait::Springs => &[Shank, Foot, Thigh],
        Trait::Chest => &[Chest, Belly],
        Trait::Veils => &[Wing],
        Trait::Bladder => &[Belly, Chest],
        Trait::Blade => &[Blade, Tail],
        Trait::Claws => &[Hand],
        Trait::Slim => &[Waist, Belly],
        Trait::Faithful => &[],
    }
}

/// Ce qui change forcément avec elle.
fn along(nature: Trait) -> &'static [Feature] {
    use Feature::*;
    match nature {
        Trait::Legs => &[Thigh, Neck, Shank, Shoulder],
        Trait::Webs => &[Tail, Trunk],
        Trait::Bladder => &[Waist],
        Trait::Claws => &[Shoulder],
        Trait::Slim => &[Chest, Tail, Thigh],
        Trait::Springs | Trait::Chest | Trait::Veils | Trait::Blade | Trait::Faithful => &[],
    }
}

/// La silhouette d'un corps, lue sur sa recette ; tout à zéro pour un corps sans tronc.
pub fn silhouette(body: &Recipe) -> Silhouette {
    Frame::of(body).map_or([0; FEATURES], |b| b.looks(body.segments(), true))
}

/// Les proportions d'un corps, dans les unités de [`MOST_PM`] ; tout à zéro pour un corps sans tronc.
pub fn proportions(body: &Recipe) -> Silhouette {
    Frame::of(body).map_or([0; FEATURES], |b| b.proportions(body.segments()))
}

/// Les traits qui se distinguent d'un corps à l'autre, pour des bêtes de ce gabarit
/// ([`side_mm`] du parent).
pub fn seen(a: &Silhouette, b: &Silhouette, side: i32) -> Vec<Feature> {
    let clear = |f: &Feature| {
        let (a, b) = (a[*f as usize], b[*f as usize]);
        let gap = (a - b).abs();
        let (share, pm) = (gap * 1_000 / side.max(1), gap * 1_000 / a.min(b).max(1));
        share >= SEEN_PM.0 && pm >= SEEN_PM.1 && share * pm.min(1_000) >= SEEN_BOTH
    };
    Feature::ALL.into_iter().filter(clear).collect()
}

/// Les membres et le tronc d'un corps, triés pour la ponte.
struct Frame {
    plan: Plan,
    /// Bras d'un bipède : ils ne portent rien.
    arms: Vec<Leg>,
    wing: Vec<bool>,
    neck: Vec<usize>,
    /// De la racine aux épaules, sans le cou.
    trunk: Vec<usize>,
    /// Place dans `trunk` de l'os des épaules, ou des ailes.
    keel: usize,
}

impl Frame {
    /// `None` : pas de tronc, ou pas de patte d'appui.
    fn of(body: &Recipe) -> Option<Self> {
        let segments = body.segments();
        let mut plan = Plan::of(body);
        let arms = plan.part_arms(body);
        let limbs = |i: usize| {
            let held = |s: &Segment| s.parent.map(usize::from) == Some(i);
            (segments.iter()).any(|s| s.kind == SegmentKind::Limb && held(s))
        };
        let (_, axis) = plan.spine.split_last()?;
        let shoulders = axis.iter().rposition(|i| limbs(*i))?;
        let (trunk, neck) = axis.split_at(shoulders + 1);
        let (trunk, neck) = (trunk.to_vec(), neck.to_vec());
        let front = plan.legs.iter().chain(&arms).max_by_key(|l| l.along)?;
        plan.legs.first()?;
        let bears = plan.chests.last().copied().or(front.root);
        let keel = trunk.iter().position(|i| Some(*i) == bears);
        Some(Self {
            keel: keel.unwrap_or(trunk.len() - 1),
            wing: Parts::of(segments).wing,
            plan,
            arms,
            neck,
            trunk,
        })
    }

    fn limbs(&self) -> impl Iterator<Item = &Leg> {
        self.plan.legs.iter().chain(&self.arms)
    }

    /// Place des membres les plus en avant, bras compris.
    fn front(&self) -> i32 {
        self.limbs().map(|l| l.along).max().unwrap_or(0)
    }

    fn back(&self) -> Option<&Leg> {
        self.plan.legs.iter().min_by_key(|l| l.along)
    }

    /// Une patte d'appui derrière les membres de devant, ou d'une bête qui n'a que ces pattes-là.
    fn hind(&self, leg: &Leg) -> bool {
        let front = self.front();
        let lone = || self.plan.legs.iter().all(|l| l.along == front);
        let stands = self.plan.legs.iter().any(|l| std::ptr::eq(l, leg));
        stands && (leg.along != front || (lone() && self.arms.is_empty()))
    }

    /// Le haut et le bout de cette patte.
    fn ends(&self, leg: &Leg) -> (Feature, Feature) {
        if self.hind(leg) {
            (Feature::Thigh, Feature::Foot)
        } else {
            (Feature::Shoulder, Feature::Hand)
        }
    }

    /// Le plus grand de ces écarts, sur les pattes de derrière puis sur les membres de devant.
    fn both(&self, of: impl Fn(&Leg) -> i32) -> [i32; 2] {
        let front = self.front();
        let hind = self.plan.legs.iter().filter(|l| self.hind(l)).map(&of);
        let fore = self.limbs().filter(|l| l.along == front).map(&of);
        [hind.max().unwrap_or(0), fore.max().unwrap_or(0)]
    }

    /// `lobes` : avec la chair des flancs.
    fn looks(&self, g: &[Segment], lobes: bool) -> Silhouette {
        let sum = |bones: &[usize]| bones.iter().map(|i| i32::from(g[*i].length)).sum::<i32>();
        let blade = |i: usize| {
            g[i].tissue
                .veil
                .map_or(0, |v| v.width_start.max(v.width_end))
        };
        let foot = |l: &Leg| {
            let i = l.bones[l.bones.len() - 1];
            let claws = g[i].tissue.claws.map_or(0, |c| i32::from(c.length_mm));
            i32::from(g[i].length) + i32::from(blade(i)) + claws
        };
        let thick = |i: usize| {
            let flank = |k: &&usize| lobes && g[**k].parent.map(usize::from) == Some(i);
            let flank = self.plan.lobes.iter().filter(flank).map(|k| g[*k].length);
            let bone = g[i].radius_start.max(g[i].radius_end);
            2 * (i32::from(bone) + i32::from(flank.max().unwrap_or(0)))
        };
        let wing = |i: usize| {
            let up = |i: &usize| g[*i].parent.map(usize::from);
            let limb = |i: &usize| g[*i].kind == SegmentKind::Limb;
            let chain = std::iter::successors(Some(i), |i| up(i).filter(limb));
            chain.map(|i| i32::from(g[i].length)).sum::<i32>()
        };
        let legs = &self.plan.legs;
        let stand = legs.iter().map(|l| sum(&l.bones[..l.bones.len() - 1]));
        let trunk = self.trunk.iter().enumerate();
        let belly = trunk.filter(|(k, _)| *k != self.keel);
        let waist = (self.trunk.windows(2))
            .map(|w| i32::from(g[w[0]].radius_end) + i32::from(g[w[1]].radius_start));
        let [thigh, shoulder] = self.both(|l| 2 * i32::from(g[l.bones[0]].radius_start));
        let [hind, hand] = self.both(foot);
        let head = self.plan.spine[self.plan.spine.len() - 1];
        let mut out = [0; FEATURES];
        let mut set = |f: Feature, v: i32| out[f as usize] = v;
        set(Feature::Legs, stand.sum::<i32>() / legs.len().max(1) as i32);
        set(Feature::Neck, sum(&self.neck));
        set(Feature::Tail, sum(&self.plan.tail));
        let blades = self.plan.tail.iter().map(|i| i32::from(blade(*i)));
        set(Feature::Blade, blades.max().unwrap_or(0));
        set(Feature::Trunk, sum(&self.trunk));
        set(Feature::Chest, thick(self.trunk[self.keel]));
        set(
            Feature::Belly,
            belly.map(|(_, i)| thick(*i)).max().unwrap_or(0),
        );
        set(Feature::Waist, waist.min().unwrap_or(0));
        set(Feature::Thigh, thigh);
        set(Feature::Shoulder, shoulder);
        set(Feature::Hand, hand);
        set(Feature::Foot, hind);
        set(Feature::Shank, self.both(|l| sum(shank(l)))[0]);
        set(Feature::Head, i32::from(g[head].length));
        let wings = (0..g.len()).filter(|i| self.wing[*i]).map(wing);
        set(Feature::Wing, wings.max().unwrap_or(0));
        out
    }

    /// Les mêmes traits, sans les flancs, dans les unités de [`MOST_PM`].
    fn proportions(&self, g: &[Segment]) -> Silhouette {
        let looks = self.looks(g, false);
        let at = |f: Feature| looks[f as usize];
        let trunk = at(Feature::Trunk).max(1);
        let [foot, hand] = self.both(|l| {
            let end = &g[toe(l)];
            let web = (end.tissue.veil).map_or(0, |v| v.width_start.max(v.width_end));
            i32::from(end.length.max(web)) * 1_000 / span(g, &l.bones).max(1)
        });
        let [shin, _] = self.both(|l| {
            let stand = span(g, &l.bones[..l.bones.len() - 1]);
            span(g, shank(l)) * 1_000 / stand.max(1)
        });
        let mut out = looks.map(|mm| mm * 1_000 / trunk);
        let round = at(Feature::Chest).max(at(Feature::Belly)).max(1);
        out[Feature::Waist as usize] = at(Feature::Waist) * 1_000 / round;
        out[Feature::Hand as usize] = hand;
        out[Feature::Foot as usize] = foot;
        out[Feature::Shank as usize] = shin;
        out
    }

    /// Écart de hauteur entre les pieds d'appui, en mm.
    fn uneven(&self) -> i32 {
        let soles = self.plan.legs.iter().map(|l| l.sole);
        let (low, high) = (soles.clone().min(), soles.max());
        high.unwrap_or(0) - low.unwrap_or(0)
    }
}

/// Le pied d'une patte.
fn toe(leg: &Leg) -> usize {
    leg.bones[leg.bones.len() - 1]
}

/// Longueur de ces os mis bout à bout, en mm.
fn span(g: &[Segment], bones: &[usize]) -> i32 {
    bones.iter().map(|i| i32::from(g[*i].length)).sum()
}

/// Les os articulés entre la cuisse et le pied.
fn shank(leg: &Leg) -> &[usize] {
    leg.bones.get(1..leg.bones.len() - 1).unwrap_or(&[])
}

/// Le gabarit d'une bête : le côté, en mm, du cube d'eau qui pèse autant.
pub fn side_mm(mass_g: u64) -> i32 {
    cube_root(mass_g * 1_000) as i32
}

/// Arrondie en dessous.
fn cube_root(v: u64) -> u64 {
    let mut root = 0u64;
    for bit in (0..21).rev() {
        let tried = root | (1 << bit);
        if tried * tried * tried <= v {
            root = tried;
        }
    }
    root
}

struct Parent<'a> {
    recipe: &'a Recipe,
    frame: Frame,
    body: Body,
    able: Capabilities,
    looks: Silhouette,
    proportions: Silhouette,
    least: Silhouette,
    most: Silhouette,
    side: i32,
    /// La tête et ce qu'elle porte.
    skull: Vec<bool>,
    /// Ce que les plafonds laissent, en millièmes de leur valeur.
    slack_pm: i64,
    stop: Stop,
}

impl<'a> Parent<'a> {
    fn of(recipe: &'a Recipe) -> Option<Self> {
        let frame = Frame::of(recipe)?;
        let body = Body::without_senses(recipe);
        let able = Capabilities::from_body(&body);
        let (least, most) = bounds(body.mass_g);
        let mut skull = vec![false; recipe.segments().len()];
        skull[*frame.plan.spine.last()?] = true;
        // Un parent précède toujours ses enfants.
        for (i, s) in recipe.segments().iter().enumerate() {
            skull[i] |= s.parent.is_some_and(|p| skull[usize::from(p)]);
        }
        Some(Self {
            least,
            most,
            skull,
            looks: frame.looks(recipe.segments(), true),
            proportions: frame.proportions(recipe.segments()),
            side: side_mm(body.mass_g),
            slack_pm: 1_000,
            stop: Stop::default(),
            recipe,
            frame,
            body,
            able,
        })
    }

    /// Le bond qu'un petit ne dépasse pas. Le bondisseur s'arrête avant : un bond gagné par hasard
    /// ne doit pas bloquer les autres natures.
    fn jump_ceiling(&self, nature: Trait) -> i64 {
        let ceiling = if nature == Trait::Springs {
            JUMP_CEILING
        } else {
            JUMP_LIMIT
        };
        (ceiling * self.slack_pm / 1_000).max(self.able.jump.height_mm as i64)
    }

    /// De combien le poids sort des appuis, en mm, vers l'avant si c'est positif. Zéro pour un
    /// parent qui en sortait déjà.
    fn tilt(&self, body: &Body) -> i32 {
        let out = |b: &Body| {
            let (z, (rear, front)) = (b.center_of_mass_mm[2], b.stance_z_mm);
            z - z.clamp(rear, front)
        };
        if out(&self.body) == 0 {
            out(body)
        } else {
            0
        }
    }

    /// La tête et ce qu'elle porte ne suivent que le poids : d'une génération à l'autre, un corps qui
    /// s'alourdit ailleurs la rapetisserait jusqu'au tiers.
    fn crowned(&self, body: &Recipe, pm: u32, head: &Recipe) -> Result<Recipe, RecipeError> {
        let sized = rebuilt(body, &Build::uniform(pm))?;
        let mut segments = sized.segments().to_vec();
        for (i, s) in segments.iter_mut().enumerate() {
            if self.skull[i] {
                let own = &head.segments()[i];
                (s.length, s.radius_start) = (own.length, own.radius_start);
                (s.radius_end, s.tissue.veil) = (own.radius_end, own.tissue.veil);
                s.tissue.claws = own.tissue.claws;
            }
        }
        let on_head = |p: &&Part| self.skull[usize::from(p.place.segment)];
        let own = head.parts().iter().filter(on_head);
        let rest = sized.parts().iter().filter(|p| !on_head(p));
        Recipe::with_parts(segments, own.chain(rest).copied().collect(), sized.diet())
    }

    /// Les gènes de chair restent dans leurs bornes, ou dans ceux de la mère.
    fn temper(&self, segments: &mut [Segment]) {
        for (s, own) in segments.iter_mut().zip(self.recipe.segments()) {
            let (new, old) = (&mut s.tissue, &own.tissue);
            new.bone = new.bone.min(BONE_MOST.max(old.bone));
            for (new, old) in [(&mut new.push, &old.push), (&mut new.pull, &old.pull)] {
                new.bulk = new.bulk.min(BULK_MOST.max(old.bulk));
                new.lever = new.lever.max(LEVER_LEAST.min(old.lever));
                new.tendon = new.tendon.min(TENDON_MOST.max(old.tendon));
                let (least, most) = FAST_SPAN;
                new.fast = new.fast.clamp(least.min(old.fast), most.max(old.fast));
            }
        }
    }

    /// Les os d'appui suivent la charge, dans les bornes de [`Parent::temper`].
    fn braced(&self, body: Recipe) -> Result<Recipe, RecipeError> {
        let body = braced(body)?;
        let pairs = body.segments().iter().zip(self.recipe.segments());
        let mut over = pairs.map(|(s, own)| s.tissue.bone > BONE_MOST.max(own.tissue.bone));
        if !over.any(|o| o) {
            return Ok(body);
        }
        let mut segments = body.segments().to_vec();
        self.temper(&mut segments);
        Recipe::with_parts(segments, body.parts().to_vec(), body.diet())
    }

    /// Ces proportions restent dans les bornes. Une mère déjà dehors : pas pire qu'elle, à l'arrondi
    /// près.
    fn sound(&self, new: &Silhouette, features: &[Feature]) -> bool {
        features.iter().all(|f| {
            let i = *f as usize;
            let (old, least, most) = (self.proportions[i], self.least[i], self.most[i]);
            let most = if old > most { old + old / 200 } else { most };
            let least = if old < least { old - old / 200 } else { least };
            (least..=most).contains(&new[i])
        })
    }

    /// Un corps qui vole ne donne que des corps qui volent.
    fn grounds(&self, able: &Capabilities) -> bool {
        able.flight.mode < self.able.flight.mode.min(Flight::Burst)
    }

    /// Ce qui se voit sur un petit de cette silhouette, le plus grand écart d'abord.
    fn shown(&self, looks: &Silhouette) -> Vec<Sight> {
        let sight = |feature: Feature| Sight {
            feature,
            before_mm: self.looks[feature as usize],
            after_mm: looks[feature as usize],
        };
        let changed = seen(&self.looks, looks, self.side);
        let mut shown: Vec<Sight> = changed.into_iter().map(sight).collect();
        shown.sort_by_key(|s| -(s.after_mm - s.before_mm).abs());
        shown
    }

    fn change(&self, measure: Measure, able: &Capabilities) -> Change {
        Change {
            measure,
            before: measure.of(&self.able),
            after: measure.of(able),
        }
    }

    /// Ce que cette capacité a perdu ou gagné, tel qu'on le sent.
    fn felt(&self, measure: Measure, able: &Capabilities) -> i64 {
        self.change(measure, able).felt().share_pm()
    }

    /// La pire perte hors de la capacité annoncée, celle que le plafond arrête.
    ///
    /// Creuser n'y compte pas : la vitesse suit la largeur du tunnel à la puissance quatre, et un
    /// tronc un quart plus épais en perd la moitié. Aucun poitrail, aucun ventre rond n'y survivrait.
    /// La carte l'annonce quand même ([`Parent::price`]).
    fn worst(&self, nature: Trait, able: &Capabilities) -> i64 {
        let own = self.losses(nature, able);
        own.filter(|(_, m)| *m != Measure::Dig)
            .map(|(pm, _)| pm)
            .min()
            .unwrap_or(0)
    }

    /// La perte à annoncer : la pire hors creuser si elle se sent ; sinon la pire de toutes, le plus
    /// souvent creuser. Rien si tout tient.
    fn price(&self, nature: Trait, able: &Capabilities, spare_pm: i64) -> Option<Change> {
        let felt = |(pm, m): &(i64, Measure)| *m != Measure::Dig && *pm < -spare_pm;
        let own = self.losses(nature, able).filter(felt).min();
        let (pm, measure) = own.or_else(|| self.losses(nature, able).min())?;
        (pm < 0).then(|| self.change(measure, able).felt())
    }

    fn losses<'b>(
        &'b self,
        nature: Trait,
        able: &'b Capabilities,
    ) -> impl Iterator<Item = (i64, Measure)> + 'b {
        let own = MEASURES.into_iter();
        let own = own.filter(move |m| Some(*m) != promise(nature) && m.of(&self.able) != 0);
        own.map(|m| (self.felt(m, able), m))
    }
}

/// Dernier choix avant le dernier tour : trop de parties changent à la fois.
const LAST_RANK: u8 = 3;
/// Un gain de [`LATE_GAIN_PM`], pour le dernier tour.
const LATE_RANK: u8 = 4;
/// Moins encore : seulement si rien d'autre ne sort.
const SCRAP_RANK: u8 = 5;

struct Draw {
    /// 0 : tout ce qui est visé. Puis de moins en moins.
    rank: u8,
    /// À rang égal, le plus haut passe devant.
    note: i64,
    /// Le tour qui l'a donné.
    turn: usize,
    looks: Silhouette,
    young: Hatchling,
}

/// Le plus petit passe devant.
fn order_of(d: &Draw) -> (u8, i64) {
    (d.rank, -d.note)
}

/// Ce que devient la part libre d'un petit tardif.
#[derive(Clone, Copy, PartialEq, Eq)]
enum Free {
    Kept,
    Short,
    Long,
}

/// Le petit de cette nature, au plus petit cran qui tient la règle ; sinon le meilleur approchant,
/// ou ce qui l'empêche.
pub fn hatch(parent: &Recipe, nature: Trait, rules: &Rules) -> Result<Hatchling, Refusal> {
    let parent = Parent::of(parent).ok_or(Refusal::Nothing)?;
    let draw = draw(&parent, nature, rules, &ROUNDS[0], Free::Kept)?;
    if draw.rank > LAST_RANK {
        return Err(Refusal::Gain);
    }
    Ok(draw.young)
}

fn draw(
    parent: &Parent,
    nature: Trait,
    rules: &Rules,
    round: &Round,
    free: Free,
) -> Result<Draw, Refusal> {
    let legs = Feature::Legs as usize;
    if nature == Trait::Claws && parent.proportions[legs] * 100 > parent.most[legs] * RIVAL_PERCENT
    {
        return Err(Refusal::Proportion);
    }
    let mut best: Option<Draw> = None;
    let mut wall = Refusal::Nothing;
    let mut walls = 0;
    for notch in 1..=NOTCHES {
        // Un cran de plus pousse la même forme plus loin : ce qui l'arrête l'arrêtera encore.
        if walls == WALLS || parent.stop.raised() {
            break;
        }
        let shaped = vary(parent, nature, notch, free);
        let pushed = shaped.ok_or(Refusal::Nothing);
        match pushed.and_then(|s| push(parent, nature, s, notch, rules, round)) {
            Ok(draw) if draw.rank == 0 => return Ok(draw),
            Ok(draw) => {
                walls = 0;
                if best.as_ref().is_none_or(|b| order_of(&draw) < order_of(b)) {
                    best = Some(draw);
                }
            }
            // Trop peu poussé n'est un obstacle que si rien d'autre n'arrête.
            Err(Refusal::Faint) if wall != Refusal::Nothing => {}
            Err(Refusal::Gain) if !matches!(wall, Refusal::Nothing | Refusal::Faint) => {}
            Err(why @ (Refusal::Gain | Refusal::Faint)) => wall = why,
            Err(why) => {
                wall = why;
                walls += 1;
            }
        }
    }
    best.ok_or(wall)
}

fn push(
    parent: &Parent,
    nature: Trait,
    shaped: Recipe,
    notch: i32,
    rules: &Rules,
    round: &Round,
) -> Result<Draw, Refusal> {
    let kept = match nature {
        Trait::Slim if round.late => TRIM_PM,
        Trait::Slim => SLIM_PM,
        _ if light(nature) => LIGHT_PM,
        _ => STOUT_PM,
    };
    // Au plancher de poids, plus rien ne rapetisse ; au plafond, plus rien ne grossit : le corps vise
    // un peu dessous, l'arrondi des os le pousse toujours vers le haut.
    let own = parent.body.mass_g;
    let (least, most) = (
        own.min(rules.mass_g.0),
        own.max(rules.mass_g.1) * 990 / 1_000,
    );
    let goal = (own * kept / 1_000).clamp(least, most);
    let Grown { recipe, able, loss } = grown(parent, nature, shaped, goal, rules)?;
    let body = Body::without_senses(&recipe);
    let frame = Frame::of(&recipe).ok_or(Refusal::Nothing)?;
    playable(parent, nature, &frame, &body, &able, rules)?;
    if loss < -LOSS_PM {
        return Err(Refusal::Loss);
    }
    let proportions = frame.proportions(recipe.segments());
    if !parent.sound(&proportions, &Feature::ALL) {
        return Err(Refusal::Proportion);
    }
    let looks = frame.looks(recipe.segments(), true);
    let (lead, along) = (named(nature), along(nature));
    let changed = seen(&parent.looks, &looks, parent.side);
    if !changed.iter().any(|f| lead.contains(f)) {
        return Err(Refusal::Faint);
    }
    let others = (changed.iter()).filter(|f| !lead.contains(f) && !along.contains(f));
    // Une chose franche, au plus une autre : il reste l'enfant de son parent.
    let clear = others.count() <= 1;
    let gain = parent.change(promise(nature).ok_or(Refusal::Nothing)?, &able);
    let share = gain.share_pm();
    if share <= 0 {
        return Err(Refusal::Gain);
    }
    let rank = if share < rules.gain_pm.min(LATE_GAIN_PM) {
        SCRAP_RANK
    } else if share < rules.gain_pm.min(LEAST_GAIN_PM) {
        LATE_RANK
    } else if !clear {
        LAST_RANK
    } else if loss < -rules.spare_pm {
        2
    } else {
        u8::from(share < rules.gain_pm)
    };
    Ok(Draw {
        rank,
        note: share.min(rules.gain_pm) + 2 * loss.min(0),
        turn: 0,
        looks,
        young: Hatchling {
            shown: parent.shown(&looks),
            nature,
            notch: notch as u32,
            gain: Some(gain),
            cost: parent.price(nature, &able, rules.spare_pm),
            shade: None,
            recipe,
        },
    })
}

/// Les proportions que [`mend`] ne touche pas.
const SETTLED: [Feature; 6] = [
    Feature::Legs,
    Feature::Thigh,
    Feature::Shoulder,
    Feature::Hand,
    Feature::Foot,
    Feature::Shank,
];

/// Un corps poussé, et ce qu'il perd de pire.
struct Grown {
    recipe: Recipe,
    able: Capabilities,
    loss: i64,
}

/// Le corps poussé, ramené au poids voulu, chair réparée.
fn grown(
    parent: &Parent,
    nature: Trait,
    shaped: Recipe,
    goal: u64,
    rules: &Rules,
) -> Result<Grown, Refusal> {
    let mut tried =
        (fit(parent, shaped, goal).and_then(|b| parent.braced(b))).or(Err(Refusal::Nothing))?;
    // La chair ne change ni ce qui ne se voit pas, ni une patte hors de ses bornes : autant le savoir
    // avant de la réparer.
    let frame = Frame::of(&tried).ok_or(Refusal::Nothing)?;
    let looks = frame.looks(tried.segments(), true);
    let changed = seen(&parent.looks, &looks, parent.side);
    if !changed.iter().any(|f| named(nature).contains(f)) {
        return Err(Refusal::Faint);
    }
    if !parent.sound(&frame.proportions(tried.segments()), &SETTLED) {
        return Err(Refusal::Proportion);
    }
    let jump = parent.jump_ceiling(nature);
    let mut best: Option<Grown> = None;
    let mut best_order = (false, false, false, i64::MIN);
    let mut stale = 0;
    for pass in 0..=REPAIRS {
        let body = Body::without_senses(&tried);
        let able = Capabilities::from_body(&body);
        let tilt = parent.tilt(&body);
        let (flies, stands) = (!parent.grounds(&able), tilt == 0);
        let loss = parent.worst(nature, &able);
        let low = able.jump.height_mm as i64 <= jump;
        let order = (flies, stands, low, loss.min(-rules.spare_pm));
        let done = flies && stands && low && loss >= -rules.spare_pm;
        let next = if done || pass == REPAIRS {
            None
        } else {
            let mended = mend(parent, nature, &tried, &able, tilt);
            let mended = mended.and_then(|m| fit(parent, m, goal));
            // Plus rien ne bouge : la chair est à bout.
            (mended.and_then(|b| parent.braced(b)).ok()).filter(|m| *m != tried)
        };
        if best.is_none() || order > best_order {
            best_order = order;
            stale = 0;
            best = Some(Grown {
                recipe: tried,
                able,
                loss,
            });
        } else {
            stale += 1;
        }
        // Deux passes sans rien gagner : la suivante ne ferait pas mieux.
        let Some(next) = next.filter(|_| stale < 2) else {
            break;
        };
        tried = next;
    }
    best.ok_or(Refusal::Nothing)
}

/// Le corps entier, agrandi ou réduit, au plus près de cette masse sans passer dessous. La tête suit
/// le poids ([`Parent::crowned`]).
fn fit(parent: &Parent, body: Recipe, mass_g: u64) -> Result<Recipe, RecipeError> {
    // En millièmes de longueur.
    // `u128` : un corps absurde pèse des milliers de tonnes.
    let scale = |unit: u64, mass_g: u64, own: u64| {
        let share = u128::from(mass_g) * u128::from(unit) / u128::from(own.max(1));
        cube_root(share.min(1 << 60) as u64) as u32
    };
    let needs = |own: u64| scale(1_000_000_000, mass_g, own);
    let crown = |mass_g: u64| {
        let twice = scale(8_000_000_000, mass_g, parent.body.mass_g);
        rebuilt(parent.recipe, &Build::uniform(twice.div_ceil(2)))
    };
    let head = crown(mass_g)?;
    let mut pm = 1_000;
    let mut turn = 0;
    loop {
        let sized = parent.crowned(&body, pm, &head)?;
        let own = Body::without_senses(&sized).mass_g;
        let step = needs(own);
        // Les os s'arrondissent au millimètre : à force, le premier corps assez lourd suffit.
        let near = own >= mass_g && (step >= 999 || turn >= 4);
        if near || turn == 12 {
            // Un peu plus lourd que demandé : la tête suit le vrai poids, sinon elle rapetisse à
            // chaque génération.
            return parent.crowned(&body, pm, &crown(own)?);
        }
        let next = (u64::from(pm) * u64::from(step)).div_ceil(1_000);
        let next = next.min(2_000) as u32;
        let next = if own < mass_g {
            next.max(pm + 1)
        } else {
            next.min(pm - 1)
        };
        pm = next.clamp(500, 2_000);
        turn += 1;
    }
}

/// Une passe de réparation : ce qui a perdu reçoit un peu de chair, la forme ne bouge guère : les
/// ailes prennent un peu d'envergure quand le vol manque, la queue et le cou ramènent le poids entre
/// les pieds.
fn mend(
    parent: &Parent,
    nature: Trait,
    body: &Recipe,
    able: &Capabilities,
    tilt: i32,
) -> Result<Recipe, RecipeError> {
    let Some(frame) = Frame::of(body) else {
        return Ok(body.clone());
    };
    let low = |m: Measure| {
        Some(m) != promise(nature) && m.of(&parent.able) != 0 && parent.felt(m, able) < -MEND_PM
    };
    let water = low(Measure::Swim) || low(Measure::Dive);
    let wind = low(Measure::Wind);
    let grounded = parent.grounds(able);
    let sinks = low(Measure::Glide) || low(Measure::Flap);
    let wing = Feature::Wing as usize;
    let room = frame.proportions(body.segments())[wing] < parent.most[wing] * 96 / 100;
    let too_high = able.jump.height_mm as i64 > parent.jump_ceiling(nature);
    let up = |v: &mut u8, by: u8| *v = v.saturating_add(by);
    let down = |v: &mut u8, pm: u32| *v = (u32::from(*v) * pm / 1_000) as u8;
    let mut segments = body.segments().to_vec();
    for i in frame.plan.legs.iter().flat_map(|l| &l.bones) {
        let push = &mut segments[*i].tissue.push;
        if low(Measure::Sprint) {
            down(&mut push.lever, 850);
            up(&mut push.bulk, 8);
        }
        if low(Measure::Jump) {
            up(&mut push.tendon, 12);
            up(&mut push.bulk, 8);
        }
        if too_high {
            down(&mut push.tendon, 700);
            down(&mut push.bulk, 970);
        }
        if wind {
            up(&mut push.fast, 8);
        }
        if water {
            up(&mut push.bulk, 6);
        }
    }
    if tilt != 0 {
        let (tail, neck) = if tilt > 0 { (1_060, 960) } else { (950, 1_040) };
        for i in &frame.plan.tail {
            segments[*i].length = grow(segments[*i].length, tail, 20);
        }
        for i in &frame.neck {
            segments[*i].length = grow(segments[*i].length, neck, 20);
        }
    }
    let axis: Vec<bool> = (segments.iter())
        .map(|s| s.kind == SegmentKind::Axis)
        .collect();
    let chests = &frame.plan.chests;
    for (i, s) in segments.iter_mut().enumerate() {
        let host = s.parent.map(usize::from);
        if axis[i] && (water || wind) && !host.is_some_and(|h| chests.contains(&h)) {
            for muscle in [&mut s.tissue.push, &mut s.tissue.pull] {
                up(&mut muscle.bulk, 10);
                // Des fibres lentes tiennent dans l'eau, des rapides soufflent moins longtemps.
                match (water, wind) {
                    (true, false) => down(&mut muscle.fast, 900),
                    (false, true) => up(&mut muscle.fast, 12),
                    _ => {}
                }
            }
        }
        if frame.wing[i] {
            if grounded && host.is_some_and(|h| axis[h]) {
                up(&mut s.tissue.push.bulk, 14);
                up(&mut s.tissue.push.fast, 10);
            }
            if room && (sinks || grounded) {
                s.length = grow(s.length, if sinks { 1_025 } else { 1_020 }, 20);
            }
        }
        if grounded && chests.contains(&i) {
            thicken(s, 1_025, 1_025);
        }
    }
    settle(&frame, &mut segments, parent);
    parent.temper(&mut segments);
    Recipe::with_parts(segments, body.parts().to_vec(), body.diet())
}

/// Chaque partie rentre sous sa borne, au plus sous celle de la mère si elle en sortait déjà.
fn settle(frame: &Frame, g: &mut [Segment], parent: &Parent) {
    let mother = &parent.proportions;
    let trunk = span(g, &frame.trunk);
    let top = |f: Feature| (parent.most[f as usize] * STOP_PM / 1_000).max(mother[f as usize]);
    for (bones, f) in [
        (&frame.neck, Feature::Neck),
        (&frame.plan.tail, Feature::Tail),
    ] {
        let (own, most) = (span(g, bones), top(f) * trunk / 1_000);
        if own > most {
            for i in bones {
                g[*i].length = (i32::from(g[*i].length) * most / own).max(20) as u16;
            }
        }
    }
    for leg in frame.limbs() {
        let upper = &mut g[leg.bones[0]];
        let thigh = frame.ends(leg).0 as usize;
        let most = (top(frame.ends(leg).0) * trunk / 2_000).clamp(3, 4_000) as u16;
        upper.radius_start = upper.radius_start.min(most);
        // Un tronc qui s'allonge ne laisse pas des cuisses de héron.
        let least = parent.least[thigh].min(mother[thigh]);
        let least = ((least * trunk + 1_999) / 2_000).clamp(3, 4_000) as u16;
        upper.radius_start = upper.radius_start.max(least);
    }
    let round = |i: &usize| g[*i].radius_start.max(g[*i].radius_end);
    let most = frame.trunk.iter().map(round).max().unwrap_or(0);
    let waist = Feature::Waist as usize;
    let least = (parent.least[waist] * 102 / 100).min(mother[waist].max(1) + 10);
    let least = least * i32::from(most) / 1_000 + 1;
    for pair in frame.trunk.windows(2) {
        let (rear, front) = (g[pair[0]].radius_end, g[pair[1]].radius_start);
        let miss = 2 * least - i32::from(rear) - i32::from(front);
        if miss > 0 {
            let half = ((miss + 1) / 2) as u16;
            g[pair[0]].radius_end = (rear + half).min(most);
            g[pair[1]].radius_start = (front + half).min(most);
        }
    }
    let wide = (top(Feature::Blade) * trunk / 1_000).clamp(1, 4_000) as u16;
    for i in &frame.plan.tail {
        if let Some(veil) = &mut g[*i].tissue.veil {
            veil.width_start = veil.width_start.min(wide);
            veil.width_end = veil.width_end.min(wide);
        }
    }
}

/// La première raison qui rend ce corps injouable.
fn playable(
    parent: &Parent,
    nature: Trait,
    frame: &Frame,
    body: &Body,
    able: &Capabilities,
    rules: &Rules,
) -> Result<(), Refusal> {
    // Tous les pieds au même sol, et le poids entre eux : la démarche reste celle du parent.
    let steady = able.ground.legs == parent.able.ground.legs
        && frame.uneven() <= parent.frame.uneven() + parent.side / 20
        && parent.tilt(body) == 0;
    let (old, new) = (parent.body.mass_g, body.mass_g);
    let kin = (rules.kin_pm.0 * old..=rules.kin_pm.1 * old).contains(&(new * 1_000));
    let span = rules.mass_g.0.min(old)..=rules.mass_g.1.max(old);
    let holds = |(m, floor): (Measure, i64)| m.of(able) >= floor.min(m.of(&parent.able));
    let sprint = SPRINT_CEILING * parent.slack_pm / 1_000;
    let sprint = sprint.max(Measure::Sprint.of(&parent.able));
    let bounded =
        Measure::Sprint.of(able) <= sprint && Measure::Jump.of(able) <= parent.jump_ceiling(nature);
    let checks = [
        (!able.ground.fragile, Refusal::Fragile),
        (!parent.grounds(able), Refusal::Grounded),
        (steady, Refusal::Stance),
        (kin && span.contains(&new), Refusal::Mass),
        (FLOORS.into_iter().all(holds), Refusal::Floor),
        (bounded, Refusal::Ceiling),
    ];
    let broken = checks.into_iter().find(|(fine, _)| !fine);
    broken.map_or(Ok(()), |(_, why)| Err(why))
}

/// Rôle de chaque segment dans la marche et le vol, lu sur l'arbre.
pub struct Parts {
    /// Fait partie d'un membre à voile (aile), bras compris.
    pub wing: Vec<bool>,
    /// Bout de membre porteur.
    pub foot: Vec<bool>,
}

impl Parts {
    pub fn of(segments: &[Segment]) -> Self {
        let sail = |s: &Segment| {
            let kind = s.tissue.veil.map(|v| v.kind);
            s.kind == SegmentKind::Limb
                && matches!(kind, Some(VeilKind::Membrane | VeilKind::Plumage))
        };
        let limb = |i: usize| segments[i].kind == SegmentKind::Limb;
        let parent = |i: usize| segments[i].parent.map(usize::from);
        let mut wing: Vec<bool> = segments.iter().map(sail).collect();
        let mut leaf = vec![true; segments.len()];
        // Un parent précède toujours ses enfants.
        for i in (0..segments.len()).rev() {
            if let Some(p) = parent(i) {
                leaf[p] = false;
                wing[p] |= wing[i] && limb(p);
            }
        }
        for i in 0..segments.len() {
            wing[i] |= parent(i).is_some_and(|p| wing[p] && limb(p));
        }
        let lobe = |i: usize| segments[i].tissue.joint == Joint::Fused;
        let foot = (0..segments.len())
            .map(|i| leaf[i] && limb(i) && !wing[i] && !lobe(i))
            .collect();
        Self { wing, foot }
    }
}

fn grow(v: u16, pm: u32, low: u16) -> u16 {
    ((u32::from(v) * pm + 500) / 1_000).clamp(low.into(), 4_000) as u16
}

fn thicken(s: &mut Segment, start: u32, end: u32) {
    s.radius_start = grow(s.radius_start, start, 3);
    s.radius_end = grow(s.radius_end, end, 3);
}

fn widen(s: &mut Segment, pm: u32) {
    if let Some(veil) = &mut s.tissue.veil {
        veil.width_start = grow(veil.width_start, pm, 0);
        veil.width_end = grow(veil.width_end, pm, 0);
    }
}

/// Hauteur que descend une patte, en mm.
fn fall(segments: &[Segment], leg: &Leg) -> i32 {
    let down = |i: &usize| {
        let s = &segments[*i];
        let way = s.direction.components().map(i32::from);
        let norm = (way.iter().map(|c| c * c).sum::<i32>() * 10_000).isqrt();
        -(way[1] * i32::from(s.length) * 100 / norm.max(1))
    };
    leg.bones.iter().map(down).sum()
}

/// Le premier os d'une patte rattrape ce que les autres ont changé à sa hauteur : son pied reste au
/// sol des autres. Faux, et rien ne bouge, si l'os est presque couché ou devrait changer de moitié.
fn level(segments: &mut [Segment], leg: &Leg, wanted: i32) -> bool {
    let miss = wanted - fall(segments, leg);
    if miss.abs() <= 2 {
        return true;
    }
    let upper = &mut segments[leg.bones[0]];
    let way = upper.direction.components().map(i64::from);
    let norm = (way.iter().map(|c| c * c).sum::<i64>() * 1_000_000).isqrt();
    // En millièmes de la longueur de l'os.
    let down = (-way[1] * 1_000_000 / norm.max(1)) as i32;
    if down.abs() < 300 {
        return false;
    }
    let old = i32::from(upper.length);
    let length = old + miss * 1_000 / down;
    if length < 20 || length * 1_000 < old * 550 || length * 1_000 > old * 1_900 {
        return false;
    }
    upper.length = length.min(4_000) as u16;
    true
}

/// La forme que cette nature pousse, à ce cran. Le petit garde la bouche, les yeux et le régime de
/// son parent.
fn vary(parent: &Parent, nature: Trait, notch: i32, free: Free) -> Option<Recipe> {
    let frame = &parent.frame;
    let plan = &frame.plan;
    let mut g = parent.recipe.segments().to_vec();
    // Part du plein effet : un écart en millièmes, un ajout, une part retirée.
    let pct = |pm: i32| (1_000 + pm * notch / NOTCHES) as u32;
    let more = |v: &mut u8, by: i32| *v = (i32::from(*v) + by * notch / NOTCHES).min(255) as u8;
    let less = |v: &mut u8, pm: i32| {
        *v = (i32::from(*v) * (1_000 - pm * notch / NOTCHES) / 1_000) as u8;
    };

    // Ce que la lignée a poussé à bout se détend, sauf ce que ce petit pousse à son tour. Hors du
    // vivant, tout y revient.
    let (lead, along) = (named(nature), along(nature));
    let own = |f: Feature| parent.proportions[f as usize].max(1);
    let most = |f: Feature| parent.most[f as usize];
    let least = |f: Feature| parent.least[f as usize];
    let ease = |f: Feature| {
        let own = parent.proportions[f as usize];
        let pushed = lead.contains(&f) || along.contains(&f);
        if own > most(f) || (!pushed && own * 100 > most(f) * EASE_PERCENT) {
            // Le tronc qui s'allonge suffit à la faire reculer.
            if nature == Trait::Webs {
                return 1_000;
            }
            1_000 - EASE_PM
        } else if own < least(f) || (!pushed && own * 100 < least(f) * (200 - EASE_PERCENT)) {
            1_000 + EASE_PM
        } else {
            1_000
        }
    };
    // Une partie au plafond, ou au plancher, s'arrête là.
    let cap = |f: Feature, pm: u32| {
        if pm > 1_000 {
            pm.min((most(f) * STOP_PM / own(f)) as u32).max(1_000)
        } else {
            pm.max((least(f) * (2_000 - STOP_PM) / own(f)) as u32)
                .min(1_000)
        }
    };
    // De même le pied, dont la longueur et la palmure ont la même borne.
    let step = |g: &[Segment], leg: &Leg, f: Feature, pm: u32| {
        let limit = most(f) * STOP_PM / 1_000 * span(g, &leg.bones);
        let foot = i32::from(g[toe(leg)].length).max(1);
        pm.min((limit / foot) as u32).max(1_000)
    };
    let mut legs = ease(Feature::Legs);
    if nature == Trait::Legs {
        legs = cap(Feature::Legs, pct(700));
    }
    plan.stretch(&mut g, legs);
    // La part libre : la queue si elle est assez longue pour que son écart se voie, sinon les pattes.
    // Jamais une partie à bout : la lignée l'a gagnée.
    let tail = parent.looks[Feature::Tail as usize];
    let spare = if tail * 1_000 >= parent.side * 800 {
        Feature::Tail
    } else {
        Feature::Legs
    };
    let spent = own(spare) * 100 > most(spare) * EASE_PERCENT;
    let mut freed = 1_000;
    if free != Free::Kept && !lead.contains(&spare) && !spent {
        let (long, short) = (cap(spare, FREE_PM.0), cap(spare, FREE_PM.1));
        // Sans place d'un côté, elle va de l'autre.
        let grows = (free == Free::Long && long >= 1_200) || short > 800;
        freed = if grows { long } else { short };
    }
    if spare == Feature::Legs {
        plan.stretch(&mut g, freed);
    }
    let falls: Vec<i32> = frame.limbs().map(|l| fall(&g, l)).collect();
    for i in &frame.neck {
        g[*i].length = grow(g[*i].length, ease(Feature::Neck), 20);
    }
    for i in &plan.tail {
        if spare == Feature::Tail {
            g[*i].length = grow(g[*i].length, freed, 20);
        }
        g[*i].length = grow(g[*i].length, ease(Feature::Tail), 20);
        widen(&mut g[*i], ease(Feature::Blade));
    }
    let (deep, wide) = (ease(Feature::Chest), ease(Feature::Belly));
    for (k, i) in frame.trunk.iter().enumerate() {
        g[*i].length = grow(g[*i].length, ease(Feature::Trunk), 20);
        // Un tronc trop mince s'épaissit d'un bout à l'autre.
        let round = if deep.max(wide) > 1_000 {
            deep.max(wide)
        } else if k == frame.keel {
            deep
        } else {
            wide
        };
        thicken(&mut g[*i], round, round);
    }
    // Une taille trop pincée se rouvre.
    if parent.proportions[Feature::Waist as usize] < least(Feature::Waist) {
        let round = |i: &usize| i32::from(g[*i].radius_start.max(g[*i].radius_end));
        let round = frame.trunk.iter().map(round).max().unwrap_or(0);
        let low = round * least(Feature::Waist) / 1_000;
        let open = ease(Feature::Waist);
        for pair in frame.trunk.windows(2) {
            if i32::from(g[pair[0]].radius_end) < low {
                g[pair[0]].radius_end = grow(g[pair[0]].radius_end, open, 3);
            }
            if i32::from(g[pair[1]].radius_start) < low {
                g[pair[1]].radius_start = grow(g[pair[1]].radius_start, open, 3);
            }
        }
    }
    for leg in frame.limbs() {
        let (thigh, foot) = frame.ends(leg);
        thicken(&mut g[leg.bones[0]], ease(thigh), ease(thigh));
        g[toe(leg)].length = grow(g[toe(leg)].length, ease(foot), 20);
        widen(&mut g[toe(leg)], ease(foot));
    }
    let wings = (0..g.len()).filter(|i| frame.wing[*i]);
    for i in wings.clone() {
        g[i].length = grow(g[i].length, ease(Feature::Wing), 20);
    }

    let bearing = || plan.legs.iter().flat_map(|l| &l.bones);
    match nature {
        // Coureur : pattes et cou longs, muscle court sur l'os (levier petit), foulée ample.
        Trait::Legs => {
            for i in &frame.neck {
                g[*i].length = grow(g[*i].length, cap(Feature::Neck, pct(700)), 20);
            }
            // Pattes au plafond : la cuisse et l'épaule du sprinteur.
            let rest = pct(700) - legs;
            if rest > 0 {
                for leg in frame.limbs() {
                    let f = frame.ends(leg).0;
                    let (start, end) = (cap(f, 1_000 + rest), cap(f, 1_000 + rest / 2));
                    thicken(&mut g[leg.bones[0]], start, end);
                }
            }
            // Un coureur n'a pas de griffes de fouisseur (spec 023, règle 15).
            let front = frame.front();
            let hind = frame.back().and_then(|l| g[toe(l)].tissue.claws);
            for leg in frame.limbs().filter(|l| l.along == front) {
                if let (Some(hind), Some(claws)) = (hind, &mut g[toe(leg)].tissue.claws) {
                    let most = u32::from(hind.length_mm) * DIGGER_PERCENT / 100;
                    claws.length_mm = claws.length_mm.min(most.min(255) as u8);
                }
            }
            for i in bearing() {
                less(&mut g[*i].tissue.push.lever, 700);
                more(&mut g[*i].tissue.push.bulk, 60);
            }
        }
        // Loutre, castor : corps allongé, grands pieds palmés, coup de rame lent et fort.
        Trait::Webs => {
            for i in &frame.trunk {
                g[*i].length = grow(g[*i].length, pct(80), 20);
            }
            for i in bearing() {
                more(&mut g[*i].tissue.push.bulk, 120);
                less(&mut g[*i].tissue.push.fast, 950);
            }
            for leg in &plan.legs {
                let f = frame.ends(leg).1;
                let i = toe(leg);
                g[i].length = grow(g[i].length, step(&g, leg, f, pct(700)), 20);
                let old = g[i].tissue.veil.map_or(0, |v| v.width_end);
                let old = old.max(g[i].length / 2);
                let limit = span(&g, &leg.bones) * (most(f) * STOP_PM / 1_000) / 1_000;
                let limit = old.max(limit.clamp(0, 4_000) as u16);
                let wide = grow(old, pct(800), 0).min(limit);
                g[i].tissue.veil = Some(Veil {
                    kind: VeilKind::Web,
                    width_start: wide / 3,
                    width_end: wide,
                });
            }
            // Pieds au plafond : la queue de la loutre.
            let rest = pct(700) - cap(Feature::Foot, pct(700));
            if rest > 0 {
                for i in &plan.tail {
                    let long = cap(Feature::Tail, 1_000 + rest);
                    g[*i].length = grow(g[*i].length, long, 20);
                    thicken(&mut g[*i], 1_000 + rest / 2, 1_000 + rest / 2);
                }
            }
        }
        // Kangourou, lièvre : cuisse courte et forte, jambe, canon et pied longs, à l'arrière seul.
        Trait::Springs => {
            for i in bearing() {
                more(&mut g[*i].tissue.push.tendon, 190);
                more(&mut g[*i].tissue.push.bulk, 60);
            }
            let places = plan.legs.iter().map(|l| l.along);
            let middle = (places.clone().min()? + places.max()?) / 2;
            for (leg, wanted) in frame.limbs().zip(&falls).take(plan.legs.len()) {
                if leg.along > middle {
                    continue;
                }
                if let Some(hip) = leg.hip {
                    thicken(&mut g[hip], pct(600), pct(700));
                }
                let thigh = |pm: i32| cap(Feature::Thigh, pct(pm));
                thicken(&mut g[leg.bones[0]], thigh(1_000), thigh(600));
                let low = shank(leg);
                if let Some(first) = low.first() {
                    g[*first].radius_start = grow(g[*first].radius_start, pct(500), 3);
                }
                let long = step(&g, leg, Feature::Foot, pct(1_500));
                g[toe(leg)].length = grow(g[toe(leg)].length, long, 20);
                let shin = (most(Feature::Shank) * 985 / 1_000).max(own(Feature::Shank));
                let kept: Vec<u16> = low.iter().map(|i| g[*i].length).collect();
                let upper = g[leg.bones[0]].length;
                // Le bas s'allonge tant que la cuisse peut le rattraper ; chaque essai repart d'elle.
                for part in (0..=4).rev() {
                    g[leg.bones[0]].length = upper;
                    for (k, i) in low.iter().enumerate() {
                        let last = k > 0 && k + 1 == low.len();
                        let full = pct(if last { 900 } else { 300 });
                        let full = cap(Feature::Shank, full) - 1_000;
                        g[*i].length = grow(kept[k], 1_000 + full * part / 4, 20);
                    }
                    let held = level(&mut g, leg, *wanted);
                    let stand = span(&g, &leg.bones[..leg.bones.len() - 1]);
                    if held && span(&g, low) * 1_000 <= shin * stand {
                        break;
                    }
                }
            }
        }
        // Lévrier, cheval : le poitrail descend entre les épaules, le reste du tronc s'affine.
        Trait::Chest => {
            let keel = frame.keel;
            let deep = cap(Feature::Chest, pct(700));
            let rest = pct(700) - deep;
            // Poitrail au plafond : une cage en tonneau.
            let side = if rest > 150 {
                cap(Feature::Belly, 1_000 + rest)
            } else {
                pct(-120)
            };
            for (k, i) in frame.trunk.iter().enumerate() {
                let near = |own: bool| if own { deep } else { side };
                let start = near(k == keel || k == keel + 1);
                thicken(&mut g[*i], start, near(k == keel || k + 1 == keel));
            }
            let own = |i: Option<usize>| i == Some(frame.trunk[keel]);
            for i in &plan.lobes {
                if own(g[*i].parent.map(usize::from)) {
                    g[*i].length = grow(g[*i].length, pct(400), 20);
                }
            }
            for leg in frame.limbs().filter(|l| own(l.root)) {
                if let Some(hip) = leg.hip {
                    g[hip].length = grow(g[hip].length, pct(500), 20);
                }
            }
            for i in torso(frame, &g) {
                more(&mut g[i].tissue.push.bulk, 60);
                more(&mut g[i].tissue.pull.bulk, 60);
            }
        }
        // Albatros : l'aile s'allonge et s'étroitit.
        Trait::Veils => {
            wings.clone().next()?;
            for i in wings {
                g[i].length = grow(g[i].length, cap(Feature::Wing, pct(500)), 20);
                widen(&mut g[i], pct(-280));
            }
        }
        // Le ventre et les flancs s'arrondissent autour de la poche, les deux bouts restent fins.
        Trait::Bladder => {
            let mut held = false;
            for (k, i) in frame.trunk.iter().enumerate() {
                if let Some(organ) = &mut g[*i].tissue.organ {
                    if organ.kind == OrganKind::GasSac {
                        more(&mut organ.size, 100);
                        held = true;
                    }
                }
                if k == frame.keel {
                    let deep = cap(Feature::Chest, pct(500));
                    g[*i].radius_start = grow(g[*i].radius_start, deep, 3);
                } else {
                    let round = cap(Feature::Belly, pct(900));
                    let start = if k == 0 { pct(300).min(round) } else { round };
                    thicken(&mut g[*i], start, round);
                }
            }
            if !held {
                return None;
            }
            for i in &plan.lobes {
                g[*i].length = grow(g[*i].length, pct(300), 20);
            }
        }
        // Crocodile, triton : la queue s'allonge et sa lame se dresse, le dos ondule lentement.
        Trait::Blade => {
            for i in &plan.tail {
                g[*i].length = grow(g[*i].length, cap(Feature::Tail, pct(600)), 20);
                thicken(&mut g[*i], pct(500), pct(300));
                widen(&mut g[*i], cap(Feature::Blade, pct(700)));
            }
            let bare = plan.tail.iter().all(|i| g[*i].tissue.veil.is_none());
            let girth = |i: &usize| g[*i].radius_start.max(g[*i].radius_end);
            let girth = frame.trunk.iter().chain(&frame.neck).map(girth).max()?;
            if let (true, Some(last)) = (bare, plan.tail.last()) {
                let limit = span(&g, &frame.trunk) * most(Feature::Blade) / 1_000 * STOP_PM / 1_000;
                let wide = 2 * i32::from(girth) * notch / NOTCHES;
                let wide = wide.min(limit).min(4_000) as u16;
                g[*last].tissue.veil = Some(Veil {
                    kind: VeilKind::Fin,
                    width_start: wide / 3,
                    width_end: wide,
                });
            }
            let hosted = |s: &Segment| {
                let host = s.parent.map(usize::from);
                host.is_some_and(|h| plan.chests.contains(&h))
            };
            for s in &mut g {
                if s.kind == SegmentKind::Axis && !hosted(s) {
                    for muscle in [&mut s.tissue.push, &mut s.tissue.pull] {
                        more(&mut muscle.bulk, 80);
                        less(&mut muscle.fast, 950);
                    }
                }
            }
        }
        // Taupe, blaireau : avant-bras épais, doigts et griffes de devant deux à trois fois l'arrière.
        Trait::Claws => {
            let front = frame.front();
            for leg in frame.limbs() {
                let first = leg.along == front;
                for i in &leg.bones {
                    more(&mut g[*i].tissue.push.bulk, 60);
                }
                let (long, wide) = if first { (1_200, 400) } else { (500, 200) };
                let old = g[toe(leg)].tissue.claws.unwrap_or(Claws {
                    count: 3,
                    length_mm: 12,
                    width_mm: 4,
                    curve: 40,
                });
                let claw = |v: u8, pm: u32, most: u16| v.max(grow(v.into(), pm, 3).min(most) as u8);
                let hind = frame.back().filter(|b| first && !std::ptr::eq(*b, leg));
                let hind = hind.map(|b| g[toe(b)].tissue.claws.map_or(30, |c| c.length_mm));
                let most = hind.map_or(90, |h| (FORE_CLAW * u16::from(h)).min(90));
                g[toe(leg)].tissue.claws = Some(Claws {
                    length_mm: claw(old.length_mm, pct(long), most),
                    width_mm: claw(old.width_mm, pct(wide), 40),
                    ..old
                });
                if !first {
                    continue;
                }
                if let Some(hip) = leg.hip {
                    thicken(&mut g[hip], pct(700), pct(700));
                }
                for (k, i) in leg.bones.iter().enumerate() {
                    let start = if k > 0 {
                        pct(1_000)
                    } else {
                        cap(Feature::Shoulder, pct(700))
                    };
                    let end = pct(if k + 1 < leg.bones.len() { 900 } else { 700 });
                    thicken(&mut g[*i], start, end);
                }
                let long = step(&g, leg, Feature::Hand, pct(1_500));
                g[toe(leg)].length = grow(g[toe(leg)].length, long, 20);
            }
        }
        // Lévrier : la taille se creuse dès le premier cran, les deux bouts du tronc moins.
        Trait::Slim => {
            let thin = own(Feature::Chest).max(own(Feature::Belly));
            let floor = (least(Feature::Chest) * (2_000 - STOP_PM) / thin).min(1_000) as u32;
            let edge = pct(-300).max(floor);
            // Le tronc ne peut plus maigrir : la queue raccourcit, les cuisses s'affinent.
            let spent = edge == floor;
            let hollow = least(Feature::Waist) * 102 / 100 * edge as i32 / own(Feature::Waist);
            let waist = (pct(-400) - 250).max(hollow.min(1_000) as u32);
            let last = frame.trunk.len() - 1;
            for (k, i) in frame.trunk.iter().enumerate() {
                let start = if k == 0 { edge } else { waist };
                thicken(&mut g[*i], start, if k == last { edge } else { waist });
            }
            for i in &plan.tail {
                thicken(&mut g[*i], pct(-250), pct(-250));
                if spent {
                    g[*i].length = grow(g[*i].length, pct(-300), 20);
                }
            }
            for leg in frame.limbs() {
                let upper = cap(frame.ends(leg).0, pct(if spent { -400 } else { -250 }));
                for (k, i) in leg.bones.iter().enumerate() {
                    let thin = if k == 0 { upper } else { pct(-250) };
                    thicken(&mut g[*i], thin, thin);
                }
            }
            for i in &plan.lobes {
                g[*i].length = grow(g[*i].length, pct(-450), 20);
                thicken(&mut g[*i], pct(-450), pct(-450));
            }
        }
        Trait::Faithful => return None,
    }
    hold(parent, &mut g, nature);
    settle(frame, &mut g, parent);
    for (leg, wanted) in frame.limbs().zip(&falls) {
        level(&mut g, leg, *wanted);
    }
    parent.temper(&mut g);
    let parts = parent.recipe.parts().to_vec();
    Recipe::with_parts(g, parts, parent.recipe.diet()).ok()
}

/// Les membres poussés à bout ne reculent pas de plus de [`HOLD_PM`] : des pattes qui s'allongent
/// emmènent leurs pieds et leurs cuisses.
fn hold(parent: &Parent, g: &mut [Segment], nature: Trait) {
    let (frame, own) = (&parent.frame, parent.recipe.segments());
    let spent = |f: Feature| {
        let i = f as usize;
        parent.proportions[i] * 100 >= parent.most[i] * EASE_PERCENT
    };
    let trunks = (span(g, &frame.trunk), span(own, &frame.trunk).max(1));
    for leg in frame.limbs() {
        let (upper, end) = frame.ends(leg);
        let i = leg.bones[0];
        // Le corps fin affine tout : c'est ce qu'il promet.
        if spent(upper) && nature != Trait::Slim {
            let least = i32::from(own[i].radius_start) * trunks.0 / trunks.1 * HOLD_PM / 1_000;
            g[i].radius_start = g[i].radius_start.max(least.clamp(3, 4_000) as u16);
        }
        if !spent(end) {
            continue;
        }
        let i = toe(leg);
        let size = |s: &Segment| {
            let web = (s.tissue.veil).map_or(0, |v| v.width_start.max(v.width_end));
            i32::from(s.length.max(web)).max(1)
        };
        // Le pied compte dans la longueur du membre : quelques tours suffisent.
        for _ in 0..4 {
            let least = size(&own[i]) * span(g, &leg.bones) / span(own, &leg.bones).max(1);
            let least = least * HOLD_PM / 1_000;
            let now = size(&g[i]);
            if now >= least {
                break;
            }
            let pm = (least * 1_000 / now + 1) as u32;
            g[i].length = grow(g[i].length, pm, 20);
            widen(&mut g[i], pm);
        }
    }
}

/// Les os d'axe dont le muscle n'est pas logé avec celui des ailes : il n'en prend pas la place.
fn torso(frame: &Frame, g: &[Segment]) -> Vec<usize> {
    let axis = |i: &usize| {
        let host = g[*i].parent.map(usize::from);
        !host.is_some_and(|h| frame.plan.chests.contains(&h))
    };
    let plan = &frame.plan;
    let spine = plan.spine[..plan.spine.len() - 1].iter();
    spine.chain(&plan.tail).copied().filter(axis).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::families;

    #[test]
    fn the_first_hatchling_answers_the_life_of_its_parent() {
        let body = families::slab().unwrap();
        let body = crate::samples::rebuilt(&body, &crate::samples::Build::uniform(440)).unwrap();
        let first = |habits| litter(&body, habits, 7)[0].nature;
        let swimmer = Habits {
            swim: 9,
            run: 2,
            ..Habits::default()
        };
        let runner = Habits {
            run: 9,
            swim: 2,
            ..Habits::default()
        };
        assert!([Trait::Webs, Trait::Blade].contains(&first(swimmer)));
        assert!([Trait::Legs, Trait::Chest].contains(&first(runner)));
    }
}
