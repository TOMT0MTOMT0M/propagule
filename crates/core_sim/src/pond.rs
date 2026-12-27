//! La mare d'une partie (spec 021) : ses cellules sauvages et ses lignées rivales, tirées de la
//! graine et du lieu. Tout est en entiers : même graine, même lieu, même joueur, même mare.
//!
//! [`Pond::draw`] tire, [`Pond::furnish`] pose le résultat dans un [`WorldConfig`]. Les bornes
//! sont provisoires, à régler en jouant : on corrige le tirage, pas les règles de la phase.

pub(crate) mod names;

use creature_core::cell::{
    encode, planned_cell, resized, rim_distance, varied_cell, BodyPlan, CellRecipe, CellStats,
    OrganelleKind,
};

use crate::deal::{seed_for, Domain};
use crate::motion::{cruise, turns_around};
use crate::rules::{
    digestion_rate, energy_capacity, energy_from, matter_of, size_refusal, swim_cost, tier_radius,
    upkeep, MAX_TIER, PHASE_GOAL_TIER, PLAYER_START_TIER,
};
use crate::world::{SpeciesConfig, WorldConfig};
use crate::{Grouping, Manner, Rng, SiteModifiers, Temperament};

/// À incrémenter dès qu'un tirage ou une borne change : une partie en cours garde sa version.
pub const POND_VERSION: u32 = 4;

/// Matières de cellule, numérotées à partir de 1 ; la première est en billes vertes.
pub const MATTERS: u8 = 5;
pub const GREEN_BEADS: u8 = 1;
/// Matière brun olive, du ton des miettes et des débris.
pub const BROWN: u8 = 4;
const BLUE_GREEN: u8 = 2;
const PINK_VIOLET: u8 = 3;
/// Matières de la mare fixe (`WorldConfig::default`), dans l'ordre de ses espèces.
pub const FIXED_MATTERS: [u8; 4] = [3, 1, 2, 4];
/// Écart entre deux contours d'une même mare, au moins ([`rim_distance`]).
pub const LEAST_APART: u32 = 80;
/// Écart d'une rivale au joueur, au plus : vitesse, digestion et réserve, en pour cent.
pub const RIVAL_GAP_PC: i32 = 15;
/// Teintes permises, en degrés : du bleu-vert au magenta. Hors de là, l'ambre, le jaune, le
/// rouge, l'orangé et le vert de la nourriture ont déjà un sens.
pub const HUES: (i32, i32) = (165, 325);
/// Écart voulu entre la teinte d'une rivale et celle d'une espèce de la mare, en degrés.
const HUE_GAP: i32 = 25;
const HUE_TRIES: u32 = 200;

const SWARM_TIER: u8 = 1;
const GIANT_TIER: u8 = MAX_TIER;
/// Effectif ordinaire par palier de naissance, tiré à 20 % près.
const HEADCOUNT: [i32; MAX_TIER as usize + 1] = [0, 360, 60, 40, 20, 28, 6, 4];
const SPREAD_PC: i32 = 20;
/// Essaim étoffé : moins de cellules, toutes au palier gagné, pour la même matière. Chances de
/// l'avoir quand aucune autre espèce ne naît à ce palier.
const STOUT_HEADCOUNT: i32 = 220;
const STOUT_PC: u32 = 60;
/// Les petites espèces, celles qui ont un groupement : paliers de naissance jusqu'à celui-ci.
pub const SMALL_TIER: u8 = 3;
/// Aînées d'une espèce, au palier gagné dès le départ, en pour cent de son effectif. Sans elles,
/// un palier que nulle espèce n'a à la naissance reste sans concurrente (règle 2) : il faut deux
/// à dix minutes à une cellule sauvage pour grandir, puis toutes finissent par le faire.
const ELDERS_PC: u32 = 25;
/// Chances d'avoir cinq espèces plutôt que quatre, en pour cent. À quatre, seuls les paliers 3
/// et 5 tiennent les rôles : cinq varie plus.
const FIVE_PC: u32 = 70;
/// Vigilance, portée de chasse et allure, en pour cent de l'ordinaire.
const SETTING_PC: (i32, i32) = (85, 115);
/// Part de l'allure du joueur, en pour cent : en fuite, en chasse, et à pleine poussée au moins.
const FLIGHT_PC: i32 = 75;
const HUNT_PC: i32 = 90;
const LEAST_PC: i32 = 45;
/// Lieu très lumineux, très sombre, pauvre (règle 7).
const BRIGHT: i32 = 130;
const DARK: i32 = 60;
const POOR: i32 = 60;
/// Corps essayés avant de garder le moins mauvais. Seul un joueur hors normes mène jusque-là.
const BODY_TRIES: u32 = 300;
/// Défaut d'un corps qui ne sait pas se retourner ou se nourrir : pire que tout écart.
const UNFIT: i32 = 1_000_000;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WildSpecies {
    pub recipe: CellRecipe,
    /// Palier à la naissance.
    pub tier: u8,
    pub count: u32,
    /// Combien portent le palier gagné, dès le départ et au plus ; `None` pour la géante.
    pub elders: Option<u32>,
    pub plan: BodyPlan,
    /// De 1 à [`MATTERS`].
    pub matter: u8,
    /// Place dans les bornes de la matière, de 0 à 1000.
    pub shade: u16,
    pub manner: Manner,
}

impl WildSpecies {
    /// Teinte vue, en degrés, des matières qui tombent dans celles des rivales. Suit `HUES` de
    /// `cell_proof.gd`, d'un bout à l'autre de la nuance.
    pub fn hue(&self) -> Option<i32> {
        let [from, middle, to] = match self.matter {
            BLUE_GREEN => [146, 171, 210],
            PINK_VIOLET => [320, 295, 256],
            _ => return None,
        };
        let shade = i32::from(self.shade);
        Some(if shade < 500 {
            from + (middle - from) * shade / 500
        } else {
            middle + (to - middle) * (shade - 500) / 500
        })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Rival {
    pub recipe: CellRecipe,
    /// Teinte en degrés, dans [`HUES`], et profondeur de 0 à 1000.
    pub hue: u16,
    pub depth: u16,
    pub name: String,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Pond {
    pub version: u32,
    pub seed: u64,
    /// Par palier croissant : l'essaim d'abord, la géante en dernier.
    pub species: Vec<WildSpecies>,
    /// Dans l'ordre où elles entrent en jeu.
    pub rivals: Vec<Rival>,
}

/// Ce qui se tire, chacun avec sa suite.
#[derive(Clone, Copy)]
enum Topic {
    Roles = 1,
    Matters = 2,
    Manners = 3,
    Bodies = 4,
    RivalBodies = 5,
    Hues = 6,
    Names = 7,
    Plans = 8,
    Groupings = 9,
}

fn dice(seed: u64, topic: Topic, number: usize) -> Rng {
    let key = ((topic as u32) << 16) | number as u32;
    Rng::new(seed_for(seed, Domain::Pond, key))
}

impl Pond {
    /// `player` : le corps du joueur au départ, repère des allures et des rivales.
    pub fn draw(seed: u64, site: SiteModifiers, player: &CellRecipe, rivals: u8) -> Self {
        let measures = Measures::of(player);
        let herds = herds(&mut dice(seed, Topic::Roles, 0));
        let mut rng = dice(seed, Topic::Matters, 0);
        let matters = matters(&mut rng);
        let mut manners = manners(&mut dice(seed, Topic::Manners, 0), site, herds.len());
        group(
            &mut dice(seed, Topic::Groupings, 0),
            site,
            &herds,
            &mut manners,
        );
        let mut plans = BodyPlan::ALL.to_vec();
        shuffle(&mut dice(seed, Topic::Plans, 0), &mut plans);
        let mut species: Vec<WildSpecies> = Vec::new();
        for (number, herd) in herds.into_iter().enumerate() {
            let Herd {
                tier,
                count,
                elders,
            } = herd;
            let plan = plans[number];
            let mut bodies = dice(seed, Topic::Bodies, number);
            let manner = manners[number];
            let recipe = least_bad(|| {
                let recipe = planned_cell(plan, bodies.next_u64());
                let fault = wild_fault(&recipe, tier, &manner, measures.speed)
                    + crowding(&recipe, &species);
                (fault, recipe)
            });
            species.push(WildSpecies {
                recipe,
                tier,
                count,
                elders,
                plan,
                matter: matters[number],
                shade: rng.range(0, 1_000) as u16,
                manner,
            });
        }

        let count = usize::from(rivals);
        let mut rng = dice(seed, Topic::Hues, 0);
        let taken: Vec<i32> = species.iter().filter_map(WildSpecies::hue).collect();
        let hues = hues(&mut rng, count, &taken);
        let names = names::draw(&mut dice(seed, Topic::Names, 0), count);
        let rivals = hues.into_iter().zip(names).enumerate();
        let rivals = rivals.map(|(number, (hue, name))| Rival {
            recipe: rival_body(&mut dice(seed, Topic::RivalBodies, number), &measures),
            hue,
            depth: rng.range(0, 1_000) as u16,
            name,
        });
        Self {
            version: POND_VERSION,
            seed,
            species,
            rivals: rivals.collect(),
        }
    }

    /// Remplace la mare fixe d'une configuration.
    pub fn furnish(&self, config: &mut WorldConfig) {
        let wild = self.species.iter().map(|s| SpeciesConfig {
            recipe: s.recipe.clone(),
            tier: s.tier,
            count: s.count,
        });
        config.wild = wild.collect();
        config.manners = self.species.iter().map(|s| s.manner).collect();
        config.elders = self.species.iter().map(|s| s.elders).collect();
        config.rivals = self.rivals.iter().map(|r| r.recipe.clone()).collect();
    }

    pub fn fingerprint(&self) -> u64 {
        let mut print = Rng::new(self.seed ^ u64::from(self.version)).next_u64();
        let mut add = |value: u64| print = Rng::new(print ^ value).next_u64();
        for s in &self.species {
            encode(&s.recipe).iter().for_each(|b| add(u64::from(*b)));
            let m = s.manner;
            add(u64::from(s.count));
            add(s.elders.map_or(u64::MAX, u64::from));
            for v in [s.tier, s.matter, m.temperament as u8, m.grouping as u8] {
                add(u64::from(v));
            }
            for v in [i32::from(s.shade), m.vigilance, m.reach, m.pace] {
                add(v as u64);
            }
        }
        for r in &self.rivals {
            encode(&r.recipe).iter().for_each(|b| add(u64::from(*b)));
            r.name.bytes().for_each(|b| add(u64::from(b)));
            add(u64::from(r.hue));
            add(u64::from(r.depth));
        }
        print
    }
}

/// Vrai si, à chaque palier du joueur, une espèce peut être avalée, une autre peut l'avaler, et
/// une troisième est de son palier, à la naissance ou un palier gagné (règle 2).
pub fn holds_roles(tiers: &[u8]) -> bool {
    let takes =
        |eater: u8, prey: u8| size_refusal(true, tier_radius(eater), tier_radius(prey)).is_none();
    (PLAYER_START_TIER..=PHASE_GOAL_TIER).all(|me| {
        tiers.iter().any(|t| takes(me, *t))
            && tiers.iter().any(|t| takes(*t, me))
            && tiers.iter().any(|t| *t == me || *t + 1 == me)
    })
}

/// Une espèce avant son corps : palier de naissance, effectif, aînées.
#[derive(Clone, Copy)]
struct Herd {
    tier: u8,
    count: u32,
    elders: Option<u32>,
}

/// Aînées d'une espèce autre que l'essaim. La géante ne grandit plus.
fn elders(tier: u8, count: u32) -> Option<u32> {
    (tier < GIANT_TIER).then_some(count * ELDERS_PC / 100)
}

/// Matière des aînées, en plus de ce qu'elles pesaient à la naissance.
fn matter_grown(herds: &[Herd]) -> i64 {
    let grown = herds.iter().filter_map(|h| Some((h.tier, h.elders?)));
    let (born, now) = (grown.clone(), grown.map(|(tier, count)| (tier + 1, count)));
    matter_total(now) - matter_total(born)
}

/// Matière de cellules sauvages à la naissance (palier, effectif).
fn matter_total(herds: impl Iterator<Item = (u8, u32)>) -> i64 {
    herds
        .map(|(tier, count)| i64::from(matter_of(tier_radius(tier))) * i64::from(count))
        .sum()
}

/// Paliers croissants et effectifs. La matière totale reste à 20 % près celle de la mare fixe,
/// aînées comptées ou non.
fn herds(rng: &mut Rng) -> Vec<Herd> {
    let fixed = WorldConfig::default().wild;
    let usual = matter_total(fixed.iter().map(|s| (s.tier, s.count)));
    let middle = 2 + usize::from(rng.below(100) < FIVE_PC);
    // Des paliers du milieu tous différents : une taille, une espèce.
    let tiers = loop {
        let mut pool: Vec<u8> = (SWARM_TIER + 1..GIANT_TIER).collect();
        while pool.len() > middle {
            pool.remove(rng.below(pool.len() as u32) as usize);
        }
        let tiers = [&[SWARM_TIER][..], &pool, &[GIANT_TIER]].concat();
        if holds_roles(&tiers) {
            break tiers;
        }
    };
    let stout = !tiers.contains(&(SWARM_TIER + 1)) && rng.below(100) < STOUT_PC;
    loop {
        let herds = tiers.iter().map(|&tier| {
            let usual = match (tier, stout) {
                (SWARM_TIER, true) => STOUT_HEADCOUNT,
                _ => HEADCOUNT[usize::from(tier)],
            };
            let spread = usual * SPREAD_PC / 100;
            let count = rng.range(usual - spread, usual + spread) as u32;
            let elders = match (tier, stout) {
                (SWARM_TIER, true) => Some(count),
                (SWARM_TIER, false) => Some(0),
                _ => elders(tier, count),
            };
            Herd {
                tier,
                count,
                elders,
            }
        });
        let herds: Vec<_> = herds.collect();
        let total = matter_total(herds.iter().map(|h| (h.tier, h.count)));
        let near = |total: i64| (total - usual).abs() * 100 <= usual * i64::from(SPREAD_PC);
        if near(total) && near(total + matter_grown(&herds)) {
            return herds;
        }
    }
}

/// Une matière par espèce, sans répétition ; l'essaim, en tête, n'est jamais de la couleur de ce qui
/// flotte autour de lui : billes vertes (nourriture), brun (miettes).
fn matters(rng: &mut Rng) -> Vec<u8> {
    let mut left: Vec<u8> = (1..=MATTERS).collect();
    let mut drawn = Vec::new();
    while !left.is_empty() {
        let pick = rng.below(left.len() as u32) as usize;
        if !(drawn.is_empty() && [GREEN_BEADS, BROWN].contains(&left[pick])) {
            drawn.push(left.remove(pick));
        }
    }
    drawn
}

/// Caractères que le lieu autorise (règle 7).
fn allowed(site: SiteModifiers) -> Vec<Temperament> {
    use Temperament::{Ambusher, Gregarious, Opportunist, Shy};
    let mut allowed = vec![Shy, Opportunist];
    if site.light < BRIGHT {
        allowed.push(Ambusher);
    }
    if site.light > DARK && site.richness > POOR {
        allowed.push(Gregarious);
    }
    allowed
}

/// Une conduite par espèce, deux caractères différents au moins.
fn manners(rng: &mut Rng, site: SiteModifiers, count: usize) -> Vec<Manner> {
    let allowed = allowed(site);
    loop {
        let mut setting = || rng.range(SETTING_PC.0, SETTING_PC.1);
        let mut manners: Vec<Manner> = (0..count)
            .map(|_| Manner {
                vigilance: setting(),
                reach: setting(),
                pace: setting(),
                ..Manner::default()
            })
            .collect();
        for m in &mut manners {
            m.temperament = allowed[rng.below(allowed.len() as u32) as usize];
        }
        if manners
            .iter()
            .any(|m| m.temperament != manners[0].temperament)
        {
            return manners;
        }
    }
}

/// Un groupement par petite espèce, sans répétition (règle 6 bis). Pas de paquet là où les
/// grégaires ne vivent pas ; une grégaire n'est jamais dispersée.
fn group(rng: &mut Rng, site: SiteModifiers, herds: &[Herd], manners: &mut [Manner]) {
    let gregarious = Temperament::Gregarious;
    let mut left = vec![Grouping::Loose, Grouping::Pairs, Grouping::Files];
    if allowed(site).contains(&gregarious) {
        left.push(Grouping::Packs);
    }
    let small = herds
        .iter()
        .zip(manners)
        .filter(|(h, _)| h.tier <= SMALL_TIER);
    for (_, manner) in small {
        shuffle(rng, &mut left);
        let fits = |g: &Grouping| manner.temperament != gregarious || *g != Grouping::Loose;
        if let Some(at) = left.iter().position(fits) {
            manner.grouping = left.remove(at);
        }
    }
}

fn shuffle<T>(rng: &mut Rng, items: &mut [T]) {
    for last in (1..items.len()).rev() {
        items.swap(last, rng.below(last as u32 + 1) as usize);
    }
}

/// Premier corps sans défaut, ou le moins mauvais de [`BODY_TRIES`].
fn least_bad(mut draw: impl FnMut() -> (i32, CellRecipe)) -> CellRecipe {
    let mut best = draw();
    for _ in 1..BODY_TRIES {
        if best.0 == 0 {
            break;
        }
        let other = draw();
        if other.0 < best.0 {
            best = other;
        }
    }
    best.1
}

/// Ressemblance de contour avec les espèces déjà tirées.
fn crowding(recipe: &CellRecipe, others: &[WildSpecies]) -> i32 {
    let short = |s: &WildSpecies| LEAST_APART.saturating_sub(rim_distance(recipe, &s.recipe));
    others.iter().map(short).sum::<u32>() as i32
}

/// Ce qu'un corps coûte à nager sans arrêt est couvert par sa digestion, un tiers seulement
/// pour un joueur.
fn feeds_itself(stats: &CellStats, radius: i32, player: bool) -> bool {
    let effort = stats.beaters.iter().map(|b| i64::from(b.strength)).sum();
    energy_from(digestion_rate(stats, radius), player)
        > upkeep(stats, radius) + swim_cost(stats, radius, effort)
}

/// 0 pour un corps qui convient : il vit, se retourne, se laisse rattraper en fuite et
/// distancer en chasse par un joueur de cette allure (règles 4 et 6). Sinon, l'écart.
fn wild_fault(recipe: &CellRecipe, tier: u8, manner: &Manner, player_speed: i32) -> i32 {
    let stats = CellStats::of(recipe);
    // La plus grande taille qu'elle atteint : la plus rapide, et la plus lente à tourner.
    let radius = tier_radius(tier + 1);
    if !turns_around(&stats, radius) || !feeds_itself(&stats, radius, false) {
        return UNFIT;
    }
    let share = |wish| cruise(&stats, radius, wish) * 100 / player_speed.max(1);
    let (flight, hunt) = manner.flight_and_hunt();
    (share(flight) - FLIGHT_PC).max(0)
        + (share(hunt) - HUNT_PC).max(0)
        + (LEAST_PC - share(127)).max(0)
}

/// Ce qu'une rivale partage avec le joueur, à taille égale.
struct Measures {
    speed: i32,
    digestion: i32,
    reserve: i32,
}

/// Taille où l'on compare le joueur et ses rivales.
fn start_radius() -> i32 {
    tier_radius(PLAYER_START_TIER)
}

impl Measures {
    fn of(recipe: &CellRecipe) -> Self {
        let (stats, radius) = (CellStats::of(recipe), start_radius());
        Self {
            speed: cruise(&stats, radius, 127),
            digestion: digestion_rate(&stats, radius),
            reserve: energy_capacity(&stats, radius),
        }
    }

    fn list(&self) -> [i32; 3] {
        [self.speed, self.digestion, self.reserve]
    }

    /// En pour cent de celles du joueur.
    fn share_of(&self, player: &Self) -> [i32; 3] {
        let (own, player) = (self.list(), player.list());
        std::array::from_fn(|i| own[i] * 100 / player[i].max(1))
    }
}

/// Vitesse, digestion et réserve d'une recette, au palier de départ, en pour cent de celles
/// d'une autre (règle 8).
pub fn compared(recipe: &CellRecipe, player: &CellRecipe) -> [i32; 3] {
    Measures::of(recipe).share_of(&Measures::of(player))
}

/// Un corps tiré, puis ses organites ajustés pour valoir à peu près celui du joueur.
fn rival_body(rng: &mut Rng, player: &Measures) -> CellRecipe {
    let near = RIVAL_GAP_PC - 3;
    // Chaque rivale a ses points forts et ses points faibles, les mêmes pour tous ses essais.
    let goals = player
        .list()
        .map(|v| (v * rng.range(100 - near, 100 + near) / 100).max(1));
    least_bad(|| {
        let recipe = varied_cell(rng.next_u64());
        let recipe = fitted(&recipe, goals).unwrap_or(recipe);
        let share = Measures::of(&recipe).share_of(player);
        let gaps = share.map(|pc| ((pc - 100).abs() - RIVAL_GAP_PC).max(0));
        let mut fault = gaps.iter().sum();
        let stats = CellStats::of(&recipe);
        if !turns_around(&stats, start_radius()) || !feeds_itself(&stats, start_radius(), true) {
            fault = UNFIT;
        }
        (fault, recipe)
    })
}

/// Met cornues, greniers puis battants à l'échelle des buts : vitesse, digestion, réserve.
fn fitted(recipe: &CellRecipe, [speed, digestion, reserve]: [i32; 3]) -> Option<CellRecipe> {
    let radius = start_radius();
    // Une mesure vaut une part fixe (le corps) plus une part en carré des tailles.
    let scale = |bare: i32, now: i32, goal: i32| {
        let wanted = i64::from((goal - bare).max(0)) * 1_000_000;
        (wanted / i64::from((now - bare).max(1))).isqrt().min(3_000) as i32
    };
    let mut recipe = recipe.clone();
    let stats = CellStats::of(&recipe);
    let mut bare = stats.clone();
    (bare.digestion, bare.reserve) = (0, 0);
    let retorts = scale(
        digestion_rate(&bare, radius),
        digestion_rate(&stats, radius),
        digestion,
    );
    recipe = resized(&recipe, OrganelleKind::Retort, retorts)?;
    if stats.reserve > 0 {
        let garners = scale(
            energy_capacity(&bare, radius),
            energy_capacity(&stats, radius),
            reserve,
        );
        recipe = resized(&recipe, OrganelleKind::Garner, garners)?;
    }
    for _ in 0..3 {
        let now = cruise(&CellStats::of(&recipe), radius, 127);
        recipe = resized(&recipe, OrganelleKind::Beater, speed * 1_000 / now.max(1))?;
    }
    Some(recipe)
}

/// Teintes écartées entre elles, et de celles des espèces de la mare (`taken`) : le premier tirage
/// à [`HUE_GAP`] au moins, ou le mieux écarté.
fn hues(rng: &mut Rng, count: usize, taken: &[i32]) -> Vec<u16> {
    let clear = |hues: &[u16]| {
        let gaps = hues
            .iter()
            .flat_map(|h| taken.iter().map(|t| (i32::from(*h) - t).abs()));
        gaps.min().unwrap_or(i32::MAX)
    };
    let mut best = spread_hues(rng, count);
    for _ in 1..HUE_TRIES {
        if clear(&best) >= HUE_GAP {
            break;
        }
        let other = spread_hues(rng, count);
        if clear(&other) > clear(&best) {
            best = other;
        }
    }
    best
}

/// Des teintes écartées autant que leur nombre le permet, dans un ordre tiré.
fn spread_hues(rng: &mut Rng, count: usize) -> Vec<u16> {
    let many = count.max(1) as i32;
    let room = HUES.1 - HUES.0;
    let apart = room * 3 / (4 * many);
    let slack = room - apart * (many - 1);
    let mut offsets: Vec<i32> = (0..many).map(|_| rng.range(0, slack)).collect();
    offsets.sort_unstable();
    let mut hues: Vec<u16> = (0..many)
        .zip(offsets)
        .map(|(rank, offset)| (HUES.0 + rank * apart + offset) as u16)
        .collect();
    shuffle(rng, &mut hues);
    hues.truncate(count);
    hues
}
