//! La règle de marche (décision 117) : on marche jusqu'à 30°, on peine de 30 à 40°, on ne monte
//! plus au-delà et on glisse. Même règle pour notre créature et pour la faune.
//!
//! Module pur, en trois morceaux : [`pace`] tient l'élan selon la pente du trajet, [`Footing`]
//! corrige le déplacement selon la raideur du terrain, [`path`] trouve un chemin (en entiers).

pub mod pace;
pub mod path;

/// Tous les réglages, provisoires. Le reste en découle : l'angle de frottement EST la limite de
/// montée, la glissade part donc de zéro à cette limite.
pub struct Tuning {
    /// Marche libre jusque-là, en degrés.
    pub free: f32,
    /// Limite de montée, en degrés.
    pub limit: f32,
    /// Part de l'allure gardée en longeant une pente à la limite ou au-delà.
    pub traverse: f32,
    /// Vitesse horizontale de glissade la plus haute, en m/s.
    pub slide_max: f32,
    /// La pente se mesure sur cette part de la patte : un bord plus bas que
    /// `reach × tan(limit)` pattes se franchit.
    pub reach: f32,
    /// Sur un versant trop raide, seul un vrai replat retient le corps : un carré de deux portées de
    /// côté, sous ses pattes. Il porte tout à fait jusqu'à `free`, plus du tout à cet angle.
    pub perch: f32,
    /// Le versant se lit à cette distance du corps, en écarts du relevé (trois pattes) : un ressaut
    /// plus petit ne le cache pas.
    pub broad: f32,
    /// Largeur de la mesure quand on contrôle un chemin sans corps ([`path::first_block`]), en mètres :
    /// celle d'une patte de 1 m.
    pub survey: f32,
    /// Hauteur gagnée au plus en sautant sur un sol trop raide, en pattes, puis en mètres.
    pub hop: f32,
    pub hop_max: f32,
    /// Contre une paroi, en dessous de cette part gardée, l'élan se perd, à ce rythme par seconde.
    pub stall: f32,
    pub stall_rate: f32,
    /// Chute qu'une fin de glissade progressive absorbe, en m/s².
    pub soften: f32,

    /// Montée : la vitesse tenue vaut (1 − pente / limite) à cette puissance.
    pub climb: f32,
    /// Surcoût d'une montée à la limite, en parts du coût de course.
    pub effort: f32,
    /// Descente : ce que la gravité ajoute à la vitesse maximale, et la pente où elle donne tout.
    pub boost: f32,
    pub boost_at: f32,
    /// Prise au sol, en m/s² : plafond de l'accélération et freinage voulu.
    pub grip: f32,
    /// Ralentissement d'un corps lâché, en m/s² : à grande allure, ce qui s'y ajoute au pas, et
    /// l'allure qui sépare les deux.
    pub coast: f32,
    pub coast_slow: f32,
    pub coast_speed: f32,
    /// Part de ce ralentissement, puis du freinage, que mange une descente à la limite.
    pub coast_loss: f32,
    pub brake_loss: f32,
    /// Part de la prise selon la masse : très léger, très lourd, et la masse du milieu en kg.
    pub light: f32,
    pub heavy: f32,
    pub middling: f32,
    /// Vitesse sûre en descente, en parts de la pointe : à plat, puis perdue par degré.
    pub safe: f32,
    pub safe_loss: f32,
    /// L'instabilité monte de l'excès de vitesse × ce rythme, et retombe tant de fois plus vite.
    pub wobble: f32,
    pub recover: f32,
    /// En trébuchant : part de l'élan gardée, part changée en choc.
    pub fall_keep: f32,
    pub fall_shock: f32,
}

pub const TUNING: Tuning = Tuning {
    free: 30.0,
    limit: 40.0,
    traverse: 0.5,
    slide_max: 8.0,
    reach: 0.75,
    perch: 35.0,
    broad: 4.0,
    survey: 1.5,
    hop: 0.5,
    hop_max: 0.75,
    stall: 0.25,
    stall_rate: 6.0,
    soften: 10.0,
    climb: 0.66,
    effort: 4.0,
    boost: 0.3,
    boost_at: 25.0,
    grip: 0.7 * GRAVITY,
    coast: 3.0,
    coast_slow: 3.0,
    coast_speed: 3.0,
    coast_loss: 0.65,
    brake_loss: 0.5,
    light: 1.3,
    heavy: 0.5,
    middling: 100.0,
    safe: 3.0,
    safe_loss: 0.06,
    wobble: 1.0,
    recover: 2.0,
    fall_keep: 0.35,
    fall_shock: 0.5,
};

const GRAVITY: f32 = 9.81;
/// Portée de mesure la plus courte, en mètres.
const REACH_MIN: f32 = 0.1;
/// Le pas tient dans une maille du relevé, avec cette marge.
const ROOM: f32 = 1.25;
/// Points par côté du relevé.
pub const SIDE: usize = 7;
/// Le corps est au milieu du relevé.
const MIDDLE: f32 = (SIDE / 2) as f32;

type V2 = [f32; 2];

fn dot(a: V2, b: V2) -> f32 {
    a[0] * b[0] + a[1] * b[1]
}

fn along(a: V2, b: V2, k: f32) -> V2 {
    [a[0] + b[0] * k, a[1] + b[1] * k]
}

fn free() -> f32 {
    TUNING.free.to_radians().tan()
}

/// Tangente de la limite de montée, et coefficient de frottement.
fn friction() -> f32 {
    TUNING.limit.to_radians().tan()
}

/// Ce qu'il reste d'un replat de cette pente : 0 il porte, 1 il ne compte plus.
fn unfit(tan: f32) -> f32 {
    ((tan - free()) / (TUNING.perch.to_radians().tan() - free())).clamp(0.0, 1.0)
}

/// 0 jusqu'à la marche libre, 1 à la limite et au-delà.
fn hardship(tan: f32) -> f32 {
    ((tan.atan().to_degrees() - TUNING.free) / (TUNING.limit - TUNING.free)).clamp(0.0, 1.0)
}

/// Part permise de ce qui monte. Elle ne mord que près de la limite : [`pace`] ralentit déjà.
fn passable(tan: f32) -> f32 {
    1.0 - hardship(tan).powi(3)
}

fn reach(leg: f32) -> f32 {
    (TUNING.reach * leg).max(REACH_MIN)
}

/// Relevé de hauteurs centré sur le corps : `SIDE` × `SIDE` points, rangée par rangée (z
/// croissant, puis x croissant).
#[derive(Clone, Copy, Debug)]
pub struct Relief {
    pub spacing: f32,
    pub heights: [f32; SIDE * SIDE],
    /// Pente du versant qui porte le corps, lue de loin : la plus douce des deux côtés, sur chaque axe.
    broad: V2,
}

impl Relief {
    /// `ground` donne la hauteur du sol à un écart (x, z) du corps.
    pub fn sample(spacing: f32, mut ground: impl FnMut(f32, f32) -> f32) -> Self {
        let mut heights = [0.0; SIDE * SIDE];
        for (i, h) in heights.iter_mut().enumerate() {
            let [x, z] = [i % SIDE, i / SIDE].map(|n| (n as f32 - MIDDLE) * spacing);
            *h = ground(x, z);
        }
        let far = TUNING.broad * spacing;
        let ring: [f32; 9] = std::array::from_fn(|i| {
            if i == 4 {
                heights[SIDE * SIDE / 2]
            } else {
                ground((i % 3) as f32 * far - far, (i / 3) as f32 * far - far)
            }
        });
        let broad = [[1, 3], [3, 1]].map(|[step, row]| {
            let line = |n: usize| (0..3).map(|k| ring[n * step + k * row]).sum::<f32>();
            let [a, b, c] = [line(0), line(1), line(2)];
            gentler(b - a, c - b) / (3.0 * far)
        });
        Self {
            spacing,
            heights,
            broad,
        }
    }

    /// Le sol sous le corps.
    pub fn center(&self) -> f32 {
        self.heights[SIDE * SIDE / 2]
    }

    /// Pente dans le sens du cap (vecteur unité), en tangente : positive en montée, nulle à flanc.
    pub fn grade(&self, heading: [f32; 2], leg: f32) -> f32 {
        let [x, z] = self.sides([0.0; 2], reach(leg)).map(|[a, b]| 0.5 * (a + b));
        dot([x, z], heading)
    }

    /// Les quatre coins de la maille qui contient `p`, et la place de `p` dedans.
    fn cell(&self, p: V2) -> ([f32; 4], V2) {
        let last = (SIDE - 1) as f32;
        let at = p.map(|v| (v / self.spacing + MIDDLE).clamp(0.0, last));
        let [x, z] = at.map(|v| (v as usize).min(SIDE - 2));
        let i = z * SIDE + x;
        let h = &self.heights;
        let corners = [h[i], h[i + 1], h[i + SIDE], h[i + SIDE + 1]];
        (corners, [at[0] - x as f32, at[1] - z as f32])
    }

    fn height(&self, p: V2) -> f32 {
        let ([a, b, c, d], [u, v]) = self.cell(p);
        let (near, far) = (a + (b - a) * u, c + (d - c) * u);
        near + (far - near) * v
    }

    /// Pente derrière et devant `p`, sur chaque axe.
    fn sides(&self, p: V2, reach: f32) -> [[f32; 2]; 2] {
        let here = self.height(p);
        [[reach, 0.0], [0.0, reach]].map(|e| {
            let back = (here - self.height(along(p, e, -1.0))) / reach;
            [back, (self.height(along(p, e, 1.0)) - here) / reach]
        })
    }

    /// La pente que rencontre un corps en `p` qui va vers `way` : celle de devant compte, pas
    /// l'aplomb qu'on laisse derrière soi.
    fn ahead(&self, p: V2, way: V2, reach: f32) -> Grade {
        let length = way[0].hypot(way[1]).max(1e-9);
        let sides = self.sides(p, reach);
        Grade::of([0, 1].map(|i| {
            let [back, front] = sides[i];
            let lean = (4.0 * way[i] / length).clamp(-1.0, 1.0);
            0.5 * (back + front) + 0.5 * lean * (front - back)
        }))
    }

    /// Pente moyenne d'un carré de deux portées de côté, centré en `p`.
    fn patch(&self, p: V2, reach: f32) -> V2 {
        let mut sum = [0.0; 2];
        for k in [-reach, 0.0, reach] {
            sum[0] += self.height([p[0] + reach, p[1] + k]) - self.height([p[0] - reach, p[1] + k]);
            sum[1] += self.height([p[0] + k, p[1] + reach]) - self.height([p[0] + k, p[1] - reach]);
        }
        sum.map(|v| v / (6.0 * reach))
    }

    /// Le replat le plus doux qui touche `p`. Au pied d'une paroi, au bord d'un aplomb, au fond d'un
    /// sillon ou sur un rebord assez large, il est plat.
    fn perch(&self, p: V2, reach: f32) -> V2 {
        let mut best = self.patch(p, reach);
        if dot(best, best) <= free() * free() {
            return best;
        }
        for i in (0..9).filter(|&i| i != 4) {
            let shift = [i % 3, i / 3].map(|n| (n as f32 - 1.0) * reach);
            let near = self.patch(along(p, shift, 1.0), reach);
            if dot(near, near) < dot(best, best) {
                best = near;
            }
        }
        best
    }

    /// La pente qui porte un corps en `p` : celle du replat s'il est praticable ; sinon, la plus
    /// raide du replat et du versant. Le passage de l'une à l'autre est continu.
    fn support(&self, p: V2, reach: f32) -> Grade {
        let perch = self.perch(p, reach);
        let steeper = if dot(self.broad, self.broad) > dot(perch, perch) {
            self.broad
        } else {
            perch
        };
        let share = unfit(perch[0].hypot(perch[1]));
        Grade::of([0, 1].map(|i| perch[i] + (steeper[i] - perch[i]) * share))
    }

    /// Plus haut que `p`, retrouve-t-on un appui ? Vrai sous un rebord ou une crête, faux au milieu
    /// d'un versant raide, même bosselé.
    fn ledge(&self, p: V2, up: V2, reach: f32) -> bool {
        let edge = MIDDLE * self.spacing - reach;
        let far = [0, 1].into_iter().fold(f32::MAX, |far, i| {
            if up[i].abs() > 1e-4 {
                far.min((edge * up[i].signum() - p[i]) / up[i])
            } else {
                far
            }
        });
        let limit = if dot(self.broad, self.broad) > friction() * friction() {
            free()
        } else {
            friction()
        };
        dot(self.patch(along(p, up, far.max(0.0)), reach), up) < limit
    }
}

/// La plus douce de deux pentes ; nulle si elles s'opposent.
fn gentler(back: f32, front: f32) -> f32 {
    if back * front <= 0.0 {
        0.0
    } else if back.abs() < front.abs() {
        back
    } else {
        front
    }
}

/// Raideur (tangente) et direction de la montée.
#[derive(Clone, Copy)]
struct Grade {
    tan: f32,
    up: V2,
}

impl Grade {
    fn of(gradient: V2) -> Self {
        let tan = gradient[0].hypot(gradient[1]);
        let up = gradient.map(|g| if tan > 0.0 { g / tan } else { 0.0 });
        Self { tan, up }
    }
}

/// Ce qui porte le corps pendant le pas.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Medium {
    Ground,
    /// En saut ou en chute. `feet` : hauteur des pieds, la plus basse du début et de la fin du pas.
    Air {
        feet: f32,
    },
    /// Par l'eau ou par les ailes : la pente ne compte pas.
    Carried,
    /// À la nage, `feet` étant la hauteur des pieds : le fond ne compte pas, la berge oui.
    Afloat {
        feet: f32,
    },
}

/// Ce que le corps veut faire. Longueurs en mètres, `speed` horizontale en m/s.
#[derive(Clone, Copy, Debug)]
pub struct Step {
    pub by: [f32; 2],
    pub speed: f32,
    pub leg: f32,
    pub medium: Medium,
    pub delta: f32,
}

/// Ce que la pente en laisse.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Stride {
    /// Déplacement à appliquer, glissade comprise.
    pub by: [f32; 2],
    /// L'élan à garder. Égal à celui reçu, sauf contre une paroi où il se perd.
    pub speed: f32,
    /// Part du déplacement voulu qui est faite, de 0 à 1. La vitesse vraie des pattes est
    /// `speed × kept` ; ne pas en multiplier l'élan, il fondrait à chaque pas.
    pub kept: f32,
    pub sliding: bool,
    /// Vitesse verticale perdue d'un coup au bas d'une glissade, en m/s ; 0 le reste du temps.
    pub shock: f32,
}

/// L'état d'un corps face à la pente.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Footing {
    /// Vitesse horizontale de glissade.
    pub slide: [f32; 2],
    /// Hauteur du dernier appui ferme.
    pub firm: Option<f32>,
    /// Vitesse de chute prise en glissant.
    sink: f32,
    /// Le sol sous le corps est trop raide.
    steep: bool,
}

impl Footing {
    /// L'écart à donner au relevé : une portée de patte, ou de quoi contenir le pas.
    pub fn spacing(&self, leg: f32, speed: f32, delta: f32) -> f32 {
        let slide = self.slide[0].hypot(self.slide[1]);
        reach(leg).max(ROOM * speed.max(slide) * delta)
    }

    /// Pas d'impulsion depuis un sol trop raide.
    pub fn can_jump(&self) -> bool {
        !self.steep
    }

    pub fn tread(&mut self, relief: &Relief, step: &Step) -> Stride {
        let mut stride = Stride {
            by: step.by,
            speed: step.speed,
            kept: 1.0,
            sliding: false,
            shock: 0.0,
        };
        let here = relief.center();
        let span = reach(step.leg);
        match step.medium {
            Medium::Carried | Medium::Afloat { .. } => {
                *self = Self {
                    firm: Some(here),
                    ..Self::default()
                };
                if let Medium::Afloat { feet } = step.medium {
                    stride.by = leap(relief, step.by, span, feet, f32::MAX);
                    stride.kept = share_kept(step.by, stride.by);
                }
                return stride;
            }
            Medium::Air { feet } => {
                let hop = (TUNING.hop * step.leg).min(TUNING.hop_max);
                let ceiling = self.firm.unwrap_or(here) + hop;
                stride.by = leap(relief, step.by, span, feet, ceiling);
                stride.kept = share_kept(step.by, stride.by);
                self.carry(step.delta, |by| leap(relief, by, span, feet, ceiling));
                (self.sink, self.steep) = (0.0, false);
            }
            Medium::Ground => {
                stride.by = confine(relief, step.by, span, true);
                stride.kept = share_kept(step.by, stride.by);
                let stall = (1.0 - stride.kept / TUNING.stall).max(0.0);
                if stall > 0.0 {
                    stride.speed *= (-TUNING.stall_rate * stall * step.delta).exp();
                }
                stride.shock = self.slip(relief, span, step.delta);
            }
        }
        if self.slide != [0.0; 2] {
            stride.by = along(stride.by, self.slide, step.delta);
            stride.sliding = self.slide[0].hypot(self.slide[1]) > 0.05;
        }
        stride
    }

    /// La glissade avance sous les mêmes limites que la marche ; ce qui la bloque l'arrête.
    fn carry(&mut self, delta: f32, limit: impl Fn(V2) -> V2) {
        if self.slide != [0.0; 2] {
            let by = self.slide.map(|v| v * delta);
            let kept = limit(by);
            if kept != by {
                self.slide = kept.map(|v| v / delta);
            }
        }
    }

    /// Pesanteur contre frottement. Rend le choc du bas de la glissade.
    fn slip(&mut self, relief: &Relief, span: f32, delta: f32) -> f32 {
        let here = relief.center();
        let ground = relief.support([0.0; 2], span);
        self.steep = ground.tan > friction();
        self.firm = Some(match self.firm {
            Some(firm) if self.steep => firm.min(here),
            _ => here,
        });
        if self.steep || self.slide != [0.0; 2] {
            // Accélérations projetées à l'horizontale : g·sin·cos, et µ·g·cos².
            let pull = GRAVITY * delta / (1.0 + ground.tan * ground.tan);
            let slide = along(self.slide, ground.up, -ground.tan * pull);
            let speed = slide[0].hypot(slide[1]);
            let left = (speed - friction() * pull).clamp(0.0, TUNING.slide_max);
            self.slide = slide.map(|v| if left > 0.0 { v * left / speed } else { 0.0 });
            self.carry(delta, |by| confine(relief, by, span, false));
        }
        self.sink = (self.sink - TUNING.soften * delta).max(0.0);
        if self.steep {
            self.sink = self.sink.max(-ground.tan * dot(self.slide, ground.up));
        } else if ground.tan < free() {
            return std::mem::take(&mut self.sink);
        }
        0.0
    }
}

fn share_kept(wanted: V2, done: V2) -> f32 {
    if wanted == done {
        return 1.0;
    }
    (dot(wanted, done) / dot(wanted, wanted).max(1e-12)).clamp(0.0, 1.0)
}

/// Retire ce qui monte trop raide, au départ comme à l'arrivée. La limite porte sur la composante
/// qui monte la pente du TERRAIN, non sur la raideur du trajet : zigzaguer ne fait rien gagner.
fn confine(relief: &Relief, by: V2, span: f32, slowed: bool) -> V2 {
    let [here, there] =
        [[0.0; 2], by].map(|p| [relief.ahead(p, by, span), relief.support(p, span)]);
    let grades = [here[0], there[0], here[1], there[1]];
    let worst = grades
        .into_iter()
        .fold(here[0], |a, b| if b.tan > a.tan { b } else { a });
    if worst.tan <= free() {
        return by;
    }
    let mut out = by;
    if slowed {
        let up = dot(by, worst.up);
        let pace = 1.0 - (1.0 - TUNING.traverse) * hardship(worst.tan);
        let level = along(by, worst.up, -up);
        out = along(level.map(|v| v * pace), worst.up, up);
    }
    // Deux parois qui se rejoignent se corrigent l'une l'autre : quelques tours suffisent.
    for _ in 0..4 {
        for g in &grades {
            let allowed = passable(g.tan) * dot(by, g.up).max(0.0);
            let excess = dot(out, g.up) - allowed;
            if g.tan > free() && excess > 0.0 {
                out = along(out, g.up, -excess);
            }
        }
    }
    out
}

/// En l'air : le sol ne porte plus le corps vers le haut, et on ne se pose pas sur un versant trop
/// raide au-dessus de `ceiling`, sauf si un rebord suit.
fn leap(relief: &Relief, by: V2, span: f32, feet: f32, ceiling: f32) -> V2 {
    let excess = |out: V2| {
        let front = relief.ahead(out, by, span);
        let hold = relief.support(out, span);
        // Un ressaut trop petit pour porter le corps compte comme le versant autour.
        let g = if hold.tan > front.tan { hold } else { front };
        let climb = dot(out, g.up);
        if g.tan <= free() || climb <= 1e-6 {
            return None;
        }
        let steep = g.tan > friction();
        let ground = relief.height(out);
        // Une paroi peut se dresser n'importe où dans sa maille : on compte la maille entière.
        let top = if steep {
            relief.cell(out).0.into_iter().fold(ground, f32::max)
        } else {
            ground
        };
        let allowed = if steep && ground > ceiling && !relief.ledge(out, g.up, span) {
            0.0
        } else if top > feet {
            passable(g.tan) * dot(by, g.up).max(0.0)
        } else {
            return None;
        };
        (climb > allowed + 1e-6).then_some((g.up, climb - allowed))
    };
    let mut out = by;
    for _ in 0..4 {
        let Some((up, over)) = excess(out) else {
            return out;
        };
        out = along(out, up, -over);
    }
    if excess(out).is_some() {
        [0.0; 2]
    } else {
        out
    }
}
