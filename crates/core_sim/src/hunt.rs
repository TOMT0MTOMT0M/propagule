//! Mordre, blesser, tuer, manger (spec 026, règles 19 à 22, 28 à 31, 38 et 39) : la règle seule.
//!
//! [`Hunt`] ne sait pas qui mord : le joueur, un bot et une bête passent par les mêmes appels, avec
//! leur numéro. Le contact se lit sur les corps de l'image, en flottants ; ce qui dure (plaies,
//! bêtes tuées, carcasses, grammes) est en entiers. Aucun tirage. L'appelant dit qui a le droit de
//! mordre (règle 20), fait réagir les bêtes et choisit la place d'une carcasse.
//!
//! Les plaies du joueur n'y sont pas : elles vivent dans [`crate::wild::Wild`], par `Wild::strike`.
//!
//! Manger est dans [`grip`] : la prise, son horloge et ses deux fins. Ce qu'une bouchée change au corps, sa
//! place, son creux et la maigreur des os, est dans [`flesh`] (spec 054 et son annexe).
//!
//! Les valeurs du geste sont provisoires, à régler en jouant.

pub mod flesh;
pub mod grip;

pub use flesh::{Flesh, Layer, Mouthful, Place};
pub use grip::{Eater, End, Fate, Feeder, Found, Grip, Which, Why};

use crate::herds::way::{add, dot, length, toward, turn, V2};
use crate::herds::{apart, blow_caps, closest, is_player, LONGEST};
use crate::slope::TUNING;
use crate::vitals::{WOUND, WOUND_TOLL};
use crate::wild::STAGGER;
use crate::Vec2;
use creature_core::carrion::FleshTable;
use std::collections::BTreeMap;
use std::sync::Arc;

/// Après l'appui, la gueule est ouverte de ce moment à celui-ci, puis de nouveau prête, en µs.
const OPENS: u32 = 100_000;
const SHUTS: u32 = 300_000;
const READY: u32 = 900_000;
/// Entre deux images, on cherche le contact tous les tant de µs.
const SLICE: u32 = 10_000;
/// Plus vite que cela (m/s), un corps n'a pas couru : on l'a posé ailleurs.
const FASTEST: f32 = 60.0;

/// Portée devant la gueule, en mètres, ou en part de la longueur du corps s'il est très grand.
const REACH: f32 = 0.3;
const LONG_REACH: f32 = 0.1;
/// Écart de hauteur toléré d'un corps à l'autre, en mètres.
const STEP: f32 = 0.3;
/// Demi-ouverture de la gueule autour du cap.
const SPREAD: f32 = 50.0;

/// À cet écart avec celui qui mord, ou plus, la morsure glisse.
const TOUGH: i32 = 2;

/// Une bouchée ordinaire prend la masse du mangeur divisée par tant de fois ses bouchées par repas.
const MEALS_PER_MASS: u64 = 8;
/// Une bête tuée revient à l'aube du jour qui vient tant de jours après, comme une plante
/// (`REGROWTH` dans `wild.rs`, à partager quand ce fichier sera libre).
const RETURNS: u32 = 2;
const MOST_CARCASSES: usize = 16;

/// Un corps vu par la règle. Mètres, radians ; `at` en millimètres du monde.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Shape {
    pub id: u32,
    /// Milieu du corps, dans n'importe quel tour du monde.
    pub at: Vec2,
    /// 0 vers le sud, π/2 vers l'est, comme `Beast::heading`.
    pub heading: f32,
    /// Du milieu au museau, du milieu à la croupe, et demi-largeur du tronc.
    pub front: f32,
    pub back: f32,
    pub girth: f32,
    /// Demi-longueur que connaît la conduite (`Body::radius`) : entre le joueur et une bête, un long
    /// museau entre dans l'autre corps jusque-là.
    pub radius: f32,
    /// Altitude des pieds, leur hauteur au-dessus du sol (nulle si le corps pose), et celle du dos
    /// au-dessus d'eux.
    pub feet: f32,
    pub lift: f32,
    pub tall: f32,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Quarry {
    pub shape: Shape,
    /// Écart avec le joueur, de -2 à 2 (`fauna::gap_at`). Entre deux bêtes, c'est la différence de
    /// leurs écarts qui compte.
    pub gap: i32,
    /// Avec le numéro, dit de qui l'on parle : un carré peut changer d'espèce.
    pub species: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Outcome {
    Missed = 0,
    /// Trop forte pour qui mord : la morsure glissera toujours.
    Slipped = 1,
    Wounded = 2,
    Killed = 3,
    /// Elle se débat encore du coup d'avant : aucun effet, mais la prise suivante peut tenir.
    Struggled = 4,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Bite {
    pub by: u32,
    pub on: Option<u32>,
    pub outcome: Outcome,
}

/// Une bête morte. Place, cap, côté et graine suffisent à la recoucher telle quelle.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Carcass {
    pub id: u32,
    pub species: u32,
    pub seed: u64,
    pub at: Vec2,
    pub heading_mrad: i32,
    /// Flanc posé au sol : -1 le gauche, 1 le droit. Un coup venu de sa gauche la couche sur le
    /// droit, donc 1.
    pub side: i8,
    /// Chair qui reste ; à 0, elle est vidée.
    pub grams: u64,
    /// Jour de partie de sa mort.
    pub day: u32,
    pub by: u32,
}

/// Ce que le joueur a en vue : à `reach_mm` au plus de lui (`Load::sleep_mm`).
#[derive(Clone, Copy, Debug)]
pub struct Sight<'a> {
    pub players: &'a [Vec2],
    pub reach_mm: i32,
}

impl Sight<'_> {
    /// Carré de la distance au joueur le plus proche, en mm².
    fn far(&self, at: Vec2) -> i128 {
        let far = self.players.iter().map(|from| {
            let [x, y] = offset_mm(*from, at).map(i128::from);
            x * x + y * y
        });
        far.min().unwrap_or(i128::MAX)
    }

    fn sees(&self, at: Vec2) -> bool {
        self.far(at) <= i128::from(self.reach_mm).pow(2)
    }
}

/// Chair d'une bouchée, en grammes, en Vive ([`crate::herds::Herds::mouthful_g`]).
pub(crate) fn mouthful_g(eater_g: u64, bites_per_meal: u8) -> u64 {
    (eater_g / (MEALS_PER_MASS * u64::from(bites_per_meal.max(1)))).max(1)
}

/// Une gueule, depuis l'appui.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
struct Jaws {
    since: u32,
    /// Elle s'est refermée, sur un corps ou sur rien.
    shut: bool,
}

/// Une bête tuée : son espèce, et le jour de sa mort.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Loss {
    species: u32,
    day: u32,
}

/// Une plaie ouverte.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Wound {
    species: u32,
    /// Pas qui restent.
    left: u32,
    /// Elle a déjà eu la charge que cette plaie lui vaut (règle 23).
    charged: bool,
}

/// Les gueules, les plaies et les morts.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Hunt {
    deadly: bool,
    jaws: BTreeMap<u32, Jaws>,
    /// Les corps de l'image d'avant : entre deux images, ils ont glissé d'une place à l'autre.
    before: BTreeMap<u32, Shape>,
    wounds: BTreeMap<u32, Wound>,
    gone: BTreeMap<u32, Loss>,
    /// De la plus ancienne à la dernière.
    carcasses: Vec<Carcass>,
    /// À côté de chaque carcasse, sous le même numéro : ses bouchées, son âge.
    flesh: BTreeMap<u32, Flesh>,
    /// Par espèce : ce qu'elle laisse à manger, et comment elle mange ; puis les joueurs, par numéro.
    tables: BTreeMap<u32, Arc<FleshTable>>,
    feeders: BTreeMap<u32, Feeder>,
    players: BTreeMap<u32, Feeder>,
    /// Par mangeur : sa prise, les µs avant qu'il puisse en refaire une, et comment la dernière a fini, refus
    /// exclus.
    grips: BTreeMap<u32, grip::Held>,
    rests: BTreeMap<u32, u32>,
    ends: BTreeMap<u32, End>,
    /// Les fins que [`Hunt::take_ends`] n'a pas encore rendues.
    told: Vec<End>,
    /// Numéro des prises et des changements de liste. Ne repart jamais.
    numbers: grip::Numbers,
}

impl Hunt {
    /// Personne n'y meurt : voir [`Hunt::set_deadly`].
    pub fn new() -> Self {
        Self::default()
    }

    /// Faux tant que la mort ne se montre pas : un second coup rouvre alors la plaie (règle 39). **Jamais vrai
    /// en jeu tant que ces quatre choses ne sont pas entrées** : [`Hunt::pull`] à chaque image, les prises dans
    /// le pont, le repas du joueur ([`crate::wild::Wild::feed_flesh`]), et la table de chair de chaque espèce
    /// ([`Hunt::set_species`]). Sans elles, une carcasse ne nourrit personne.
    pub fn set_deadly(&mut self, on: bool) {
        self.deadly = on;
    }

    /// Sa gueule est prête : [`Hunt::open_jaws`] l'ouvrirait.
    pub fn is_ready(&self, by: u32) -> bool {
        !self.jaws.contains_key(&by)
    }

    /// L'intention. Faux si la gueule n'est pas prête. Une bête morte mord dans le vide. Qui tenait une
    /// carcasse la lâche.
    #[must_use]
    pub fn open_jaws(&mut self, by: u32) -> bool {
        if !self.is_ready(by) {
            return false;
        }
        self.let_go(by);
        self.jaws.insert(by, Jaws::default());
        true
    }

    /// À chaque image, même sans gueule ouverte : fait passer celles qui le sont, rend celles qui se
    /// ferment. `day` : jour de partie, celui d'une bête tuée. `jaws` : ceux qui peuvent mordre ; qui
    /// n'y est pas mord dans le vide. `near` : les bêtes debout ; celle qui mord y est aussi, pour son
    /// écart. Le joueur n'y compte pas : il se blesse par `Wild::strike`. L'ordre des deux est libre.
    #[must_use]
    pub fn snap(&mut self, delta: f32, day: u32, jaws: &[Shape], near: &[Quarry]) -> Vec<Bite> {
        self.snap_where(delta, day, jaws, near, |_, _| true)
    }

    /// [`Hunt::snap`], où la gueule `by` ne se referme que sur les bêtes que `may` lui laisse.
    #[must_use]
    pub fn snap_where(
        &mut self,
        delta: f32,
        day: u32,
        jaws: &[Shape],
        near: &[Quarry],
        may: impl Fn(u32, &Quarry) -> bool,
    ) -> Vec<Bite> {
        let step = micros(delta);
        let (gone, before) = (&self.gone, &self.before);
        let mut shut: Vec<(u32, u32, Option<u32>)> = Vec::new();
        for (by, state) in &mut self.jaws {
            let start = state.since;
            state.since += step;
            if state.shut || state.since < OPENS {
                continue;
            }
            let mouth = jaws.iter().find(|shape| shape.id == *by);
            let mouth = mouth.filter(|_| !is_dead(gone, near, *by));
            let hit = mouth.and_then(|mouth| {
                // Comptées depuis l'appui : à toute cadence d'images, les mêmes instants.
                let first = start.max(OPENS - 1) / SLICE + 1;
                (first..=state.since.min(SHUTS) / SLICE).find_map(|slice| {
                    let at = slice * SLICE - start;
                    let part = at as f32 / step as f32;
                    let there = |now: &Shape| match before.get(&now.id) {
                        Some(old) => between(old, now, part, step),
                        None => *now,
                    };
                    let alive = near.iter().filter(|q| {
                        let id = q.shape.id;
                        !is_player(id) && !is_missing(gone, id, q.species) && may(*by, q)
                    });
                    let on = nearest(&there(mouth), alive.map(|q| there(&q.shape)))?;
                    Some((at, on))
                })
            });
            if let Some((at, on)) = hit {
                shut.push((at, *by, Some(on)));
            } else if state.since >= SHUTS {
                shut.push((SHUTS - start, *by, None));
            } else {
                continue;
            }
            state.shut = true;
        }
        self.jaws.retain(|_, state| state.since < READY);
        self.before.clear();
        let bodies = jaws.iter().chain(near.iter().map(|quarry| &quarry.shape));
        self.before.extend(bodies.map(|shape| (shape.id, *shape)));

        // Dans la même image, le premier contact passe d'abord.
        shut.sort_unstable();
        let known = |id: u32| near.iter().find(|q| q.shape.id == id);
        shut.into_iter()
            .map(|(_, by, on)| {
                // L'un des deux vient de mourir, dans cette image.
                let dead = |id: u32| is_dead(&self.gone, near, id);
                let on = on.filter(|on| !dead(*on) && !dead(by)).and_then(known);
                let outcome = on.map_or(Outcome::Missed, |on| {
                    let own = known(by).map_or(0, |q| q.gap);
                    self.hurt(on, on.gap.saturating_sub(own), day)
                });
                let on = on.map(|on| on.shape.id);
                Bite { by, on, outcome }
            })
            .collect()
    }

    /// Un contact : la première morsure blesse, la seconde tue.
    fn hurt(&mut self, quarry: &Quarry, gap: i32, day: u32) -> Outcome {
        if gap >= TOUGH {
            return Outcome::Slipped;
        }
        let (on, species) = (quarry.shape.id, quarry.species);
        let open = self.wound(on, species).copied();
        if open.is_some_and(|wound| wound.left > WOUND - STAGGER) {
            return Outcome::Struggled;
        }
        self.drop_grip(on, Why::Hurt);
        if open.is_some() && self.deadly {
            self.wounds.remove(&on);
            self.gone.insert(on, Loss { species, day });
            return Outcome::Killed;
        }
        let wound = Wound {
            species,
            left: WOUND,
            // Rouvrir la plaie ne rend pas de charge.
            charged: open.is_some_and(|wound| wound.charged),
        };
        self.wounds.insert(on, wound);
        Outcome::Wounded
    }

    /// Avec l'espèce, comme une mort : un carré peut en changer pendant la minute.
    fn wound(&self, id: u32, species: u32) -> Option<&Wound> {
        self.wounds
            .get(&id)
            .filter(|wound| wound.species == species)
    }

    /// Les plaies et l'âge des carcasses, en pas de `TICK_HZ`. À l'appelant de garder d'une image à l'autre le reste du temps
    /// qui ne fait pas un pas, comme `WildSim::backlog` : sinon une plaie dure plus à 144 images/s.
    pub fn advance(&mut self, ticks: u32) {
        self.wounds.retain(|_, wound| {
            wound.left = wound.left.saturating_sub(ticks);
            wound.left > 0
        });
        self.age_flesh(ticks);
    }

    pub fn is_wounded(&self, id: u32, species: u32) -> bool {
        self.wound(id, species).is_some()
    }

    /// Cette bête blessée a déjà chargé : la plaie s'en souvient, même si son groupe s'endort.
    pub fn has_charged(&self, id: u32, species: u32) -> bool {
        self.wound(id, species).is_some_and(|wound| wound.charged)
    }

    /// Elle vient de charger. Sans effet si elle n'a pas de plaie.
    pub fn note_charge(&mut self, id: u32, species: u32) {
        let wound = self.wounds.get_mut(&id);
        if let Some(wound) = wound.filter(|wound| wound.species == species) {
            wound.charged = true;
        }
    }

    /// Allure permise à cette bête, en pour cent.
    pub fn pace(&self, id: u32, species: u32) -> i32 {
        if self.is_wounded(id, species) {
            100 - WOUND_TOLL
        } else {
            100
        }
    }

    /// Cette bête de cette espèce est tuée, et pas encore revenue. Un groupe éveillé garde son nombre :
    /// à l'appelant de ne la rendre qu'au réveil suivant (règle 31).
    pub fn is_missing(&self, id: u32, species: u32) -> bool {
        is_missing(&self.gone, id, species)
    }

    /// Couche une bête, tuée par une morsure ou autrement. À la dix-septième, la plus ancienne hors de
    /// vue disparaît ; si toutes sont en vue, la plus lointaine du joueur (règle 29).
    pub fn lay_down(&mut self, carcass: Carcass, sight: Sight) {
        self.wounds.remove(&carcass.id);
        self.drop_grip(carcass.id, Why::Hurt);
        let Carcass { species, day, .. } = carcass;
        self.gone.insert(carcass.id, Loss { species, day });
        self.carcasses.retain(|old| old.id != carcass.id);
        if self.carcasses.len() >= MOST_CARCASSES {
            let hidden = self.carcasses.iter().position(|old| !sight.sees(old.at));
            let farthest = || {
                let all = self.carcasses.iter().enumerate();
                let last = all.max_by_key(|(i, old)| (sight.far(old.at), usize::MAX - i));
                last.map(|(i, _)| i)
            };
            if let Some(i) = hidden.or_else(farthest) {
                self.carcasses.remove(i);
            }
        }
        self.carcasses.push(carcass);
        self.lay_flesh(&carcass);
        self.lose_flesh();
    }

    /// De la plus ancienne à la dernière, vidées comprises.
    pub fn carcasses(&self) -> impl Iterator<Item = &Carcass> {
        self.carcasses.iter()
    }

    /// Une aube. À rappeler dans la journée, à chaque image si l'on veut : une carcasse des jours
    /// d'avant, restée en vue à l'aube, disparaît dès que le joueur s'en éloigne. Si le jour recule (une
    /// sauvegarde relue), ce qui vient d'un jour à venir s'oublie.
    pub fn dawn(&mut self, day: u32, sight: Sight) {
        (self.carcasses).retain(|c| c.day == day || (c.day < day && sight.sees(c.at)));
        let carcasses = &self.carcasses;
        self.gone.retain(|id, lost| {
            let back = day >= lost.day.saturating_add(RETURNS);
            lost.day <= day && (!back || carcasses.iter().any(|c| c.id == *id))
        });
        self.lose_flesh();
    }
}

fn is_missing(gone: &BTreeMap<u32, Loss>, id: u32, species: u32) -> bool {
    gone.get(&id).is_some_and(|lost| lost.species == species)
}

/// Morte, qu'on la dise encore debout ou non ; vivante si c'est une autre espèce qui porte ce numéro.
fn is_dead(gone: &BTreeMap<u32, Loss>, near: &[Quarry], id: u32) -> bool {
    gone.get(&id).is_some_and(|lost| {
        let known = near.iter().find(|q| q.shape.id == id);
        known.is_none_or(|q| q.species == lost.species)
    })
}

fn micros(delta: f32) -> u32 {
    // Ce qui n'est pas un nombre le reste, et `as` en fait 0.
    (delta.clamp(0.0, LONGEST) * 1e6).round() as u32
}

/// Où était ce corps, à cette part du pas. Sa taille est celle de maintenant.
fn between(old: &Shape, now: &Shape, part: f32, step: u32) -> Shape {
    let by = offset(old.at, now.at);
    if length(by) > FASTEST * step as f32 / 1e6 || !is_sound(old) || !is_sound(now) {
        return *now;
    }
    let back = by.map(|v| (v * (1.0 - part) * 1_000.0).round() as i32);
    let turned = turn(old.heading, now.heading);
    Shape {
        at: Vec2 {
            x: now.at.x.saturating_sub(back[0]),
            y: now.at.y.saturating_sub(back[1]),
        },
        heading: now.heading - turned * (1.0 - part),
        feet: now.feet - (now.feet - old.feet) * (1.0 - part),
        lift: now.lift - (now.lift - old.lift) * (1.0 - part),
        ..*now
    }
}

/// Aucun des deux n'est trop haut pour l'autre : une gueule y mord, une charge y porte.
pub(crate) fn is_level(a: &Shape, b: &Shape) -> bool {
    rise(a, b, length(offset(a.at, b.at))) <= STEP
}

/// Le plus proche du museau de ceux que la gueule touche ; à égalité, le plus petit numéro.
fn nearest(jaws: &Shape, near: impl Iterator<Item = Shape>) -> Option<u32> {
    near.filter(|body| body.id != jaws.id)
        .filter_map(|body| Some((touch(jaws, &body)?, body.id)))
        .min_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(&b.1)))
        .map(|(_, id)| id)
}

/// Du museau à la peau de ce corps, en mètres (négatif : dedans), si la gueule le touche. Elle
/// couvre un secteur devant le museau ; le corps est la capsule que lisent les collisions.
fn touch(jaws: &Shape, body: &Shape) -> Option<f32> {
    if !is_sound(jaws) || !is_sound(body) {
        return None;
    }
    let from = offset(jaws.at, body.at);
    if !is_level(jaws, body) {
        return None;
    }
    let ahead = toward(jaws.heading);
    let girth = body.girth.max(0.0);
    let end = |far: f32| (far - girth).max(0.0);
    let along = toward(body.heading);
    let spine = [
        add(from, along, end(body.front)),
        add(from, along, -end(body.back)),
    ];
    let muzzle = jaws.front.max(jaws.girth).max(0.0);
    let reach = REACH.max((jaws.front.max(0.0) + jaws.back.max(0.0)) * LONG_REACH);
    // Entre un joueur et une bête, un long museau traverse l'autre : on mord aussi depuis l'endroit où
    // la collision l'arrête, et tout ce que le cou croise de là au museau.
    let held = if is_player(jaws.id) != is_player(body.id) {
        let far = |shape: &Shape| shape.front.max(shape.back).max(shape.girth).max(0.0);
        blow_caps([far(jaws), far(body)], [jaws.radius, body.radius])[0].clamp(0.0, muzzle)
    } else {
        muzzle
    };
    let past = if held < muzzle {
        let neck = [held, muzzle].map(|far| ahead.map(|v| v * far));
        let far = length(closest(spine, neck));
        let there = snaps(ahead, held, reach, spine, girth);
        [there, (far <= girth).then_some(far - girth)]
    } else {
        [None; 2]
    };
    let here = snaps(ahead, muzzle, reach, spine, girth);
    past.into_iter()
        .chain([here])
        .flatten()
        .min_by(f32::total_cmp)
}

/// La même, pour une gueule à `muzzle` mètres de son corps, vers `ahead`. `spine` : l'axe de l'autre
/// corps, depuis le milieu du premier.
fn snaps(ahead: V2, muzzle: f32, reach: f32, spine: [V2; 2], girth: f32) -> Option<f32> {
    // Tout se lit depuis le museau.
    let spine = spine.map(|at| add(at, ahead, -muzzle));
    let nearest = closest(spine, [[0.0; 2]; 2]);
    let far = length(nearest);
    let spread = SPREAD.to_radians();
    let edge = |turned: f32| {
        let (sin, cos) = turned.sin_cos();
        let side = [
            ahead[0] * cos + ahead[1] * sin,
            ahead[1] * cos - ahead[0] * sin,
        ]
        .map(|v| v * reach);
        length(closest([[0.0; 2], side], spine))
    };
    let mut gap = edge(-spread).min(edge(spread));
    if dot(nearest, ahead) >= far * spread.cos() {
        gap = gap.min((far - reach).max(0.0));
    }
    (gap <= girth).then_some(far - girth)
}

/// Le vide entre les deux corps, en hauteur (négatif : ils se recouvrent). Se compare au-dessus du sol,
/// comme `level` dans `herds::bodies` : une pente ne sépare personne. Seul ce que le sol monte de plus
/// que la pente où l'on marche encore compte : une marche, une corniche. Et en altitude : bondir vers
/// l'amont n'éloigne pas de qui s'y tient. Le plus petit des deux ; en l'air tous les deux, l'altitude
/// seule. `apart` : de milieu à milieu, en mètres.
fn rise(a: &Shape, b: &Shape, apart: f32) -> f32 {
    let space =
        |one: f32, two: f32| one.max(two) - (one + a.tall.max(0.0)).min(two + b.tall.max(0.0));
    let high = space(a.feet, b.feet);
    if a.lift > 0.0 && b.lift > 0.0 {
        return high;
    }
    let up = (b.feet - b.lift) - (a.feet - a.lift);
    let walked = apart * TUNING.limit.to_radians().tan();
    let ledge = up.signum() * (up.abs() - walked).max(0.0);
    high.min(space(a.lift, b.lift + ledge))
}

fn is_sound(shape: &Shape) -> bool {
    let Shape {
        heading,
        front,
        back,
        girth,
        radius,
        feet,
        lift,
        tall,
        ..
    } = *shape;
    [heading, front, back, girth, radius, feet, lift, tall]
        .iter()
        .all(|v| v.is_finite())
}

/// De `a` à `b` au plus court, en millimètres, puis en mètres.
fn offset_mm(a: Vec2, b: Vec2) -> [i64; 2] {
    let level = |at: Vec2| Vec2 { x: at.x, y: 0 };
    let x = apart(level(a), level(b)).x;
    [i64::from(x), i64::from(b.y) - i64::from(a.y)]
}

fn offset(a: Vec2, b: Vec2) -> V2 {
    offset_mm(a, b).map(|v| v as f32 / 1_000.0)
}

#[cfg(test)]
mod tests {
    use super::mouthful_g;

    /// Une bête de 60 kg, trois bouchées par repas : un huitième de sa masse par repas.
    #[test]
    fn a_mouthful_follows_the_eater() {
        assert_eq!(mouthful_g(60_000, 3), 2_500);
        assert_eq!((mouthful_g(5, 4), mouthful_g(0, 0)), (1, 1));
        assert_eq!(mouthful_g(u64::MAX, 0), u64::MAX / 8);
    }
}
