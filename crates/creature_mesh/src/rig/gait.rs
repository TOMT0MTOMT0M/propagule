//! Allure déduite du nombre de pattes et de la vitesse. Une seule loi pour tous les corps : une
//! vague qui remonte de l'arrière vers l'avant de chaque flanc, les deux flancs en opposition.
//! Le retard entre deux pattes voisines d'un même flanc passe de 1/(2n) à basse vitesse à 1/2 à
//! haute vitesse (n = nombre de paires). Portage de `godot/locomotion/gait.gd`.

use super::math::{clamp, ease, lerp, smoothstep, wrap, wrap_unit};
use std::f64::consts::PI;

#[cfg(test)]
pub(super) mod before;

pub const GRAVITY: f64 = 9.81;

/// Hauteur des hanches en marche, en part de la hauteur debout. Nos angles au repos sont ceux d'un
/// mi-appui en marche lente (`anatomie-mammiferes`, § 2) : une bête qui marche ne s'accroupit pas.
/// Le plus bas ne sert qu'à gagner de la portée, lancée. Les trois valeurs sont estimées.
const HIGHEST: f64 = 0.97;
const LOWEST: f64 = 0.86;
/// Plancher d'un quadrupède au pas et au trot : en pente, la foulée raccourcit (décision 325).
const WALKING: f64 = 0.927;
/// Il cède pour que la cadence reste sous cette part de celle du passage au galop : au-delà, la bête
/// trottinerait. Estimé.
const UNHURRIED: f64 = 0.85;
/// Nombre de Froude sous lequel un corps est à l'arrêt : aucune foulée à faire, rien à céder.
const STILL: f64 = 0.001;
/// Cadence au passage du trot au galop : 4,19 M^-0,15 par seconde (Heglund et Taylor 1988, dans
/// `science-du-vivant`). Au galop elle ne monte presque plus : c'est la foulée qui s'allonge.
const PASSAGE: [f64; 2] = [4.19, -0.15];
/// Appui le plus bref, en part du cycle : galop, puis course à deux pattes. Estimés.
const BRIEFEST: [f64; 2] = [0.17, 0.24];
/// Au grand trot, part de ce raccourcissement déjà permise.
const BRISK: f64 = 0.4;
/// Part du chemin de la loi qu'une patte en colonne garde au moins, au pas.
const COLUMN_PATH: f64 = 0.92;

/// Ce que balaie une paire de pattes dressées, en mètres.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Span {
    /// De la hanche à l'articulation des doigts, patte presque tendue.
    pub reach: f64,
    /// Hauteur de la hanche au-dessus de cette articulation, debout.
    pub height: f64,
    pub spread: f64,
    /// Avancée du pied devant la hanche, au repos.
    pub ahead: f64,
    /// Ce que l'omoplate glisse, dans chaque sens.
    pub slide: f64,
    /// Part de la patte en colonne : au pas, elle reste tendue et la foulée est courte.
    pub column: f64,
}

impl Span {
    /// Ce que le pied atteint à plat, à cette hauteur de marche, du côté où le sol descend de `grade`
    /// par mètre.
    fn half(self, low: f64, grade: f64) -> f64 {
        let square = self.reach.powi(2) - self.spread.powi(2);
        farthest(square, self.height * low, grade).max(0.1 * self.reach)
    }

    /// Chemin du corps au-dessus du pied posé, à cette hauteur.
    fn travel(self, low: f64, grade: f64, centred: f64) -> f64 {
        let half = self.half(low, grade) - self.ahead.abs() * (1.0 - centred) + self.slide;
        2.0 * half.max(0.1 * self.reach)
    }

    /// Hauteur la plus basse admise, en part de celle debout. Une colonne reste tendue, mais descend
    /// s'il le faut pour garder presque tout le chemin que veut la loi, `path`. `tall`, pour un corps
    /// redressé : la hauteur où une patte qui marche reste, et le chemin d'une cadence tranquille, pour
    /// lequel seul elle descend.
    fn floor(
        self,
        froude: f64,
        grade: f64,
        centred: f64,
        path: f64,
        tall: Option<(f64, f64)>,
    ) -> f64 {
        let slack = self.column * (1.0 - smoothstep(0.25, 0.9, froude));
        let slack = slack * (1.0 - smoothstep(0.0, 0.2, grade));
        let enough = self.low(COLUMN_PATH * path, grade, centred);
        let column = lerp(LOWEST, HIGHEST, slack).min(enough.max(LOWEST));
        tall.map_or(column, |(stand, calm)| {
            column.max(stand.min(self.low(calm, grade, centred)))
        })
    }

    /// Hauteur, en part de celle debout, qui laisse faire ce chemin.
    fn low(self, travel: f64, grade: f64, centred: f64) -> f64 {
        let half = travel * 0.5 + self.ahead.abs() * (1.0 - centred) - self.slide;
        let half = half.max(0.0);
        let square = self.reach.powi(2) - self.spread.powi(2) - half.powi(2);
        (square.max(0.0).sqrt() - grade * half) / self.height
    }
}

/// Distance à plat où une patte de portée `square` (au carré) touche un sol qui descend de `grade`
/// par mètre, sa hanche à `height` au-dessus de lui. Négatif : il monte.
pub(super) fn farthest(square: f64, height: f64, grade: f64) -> f64 {
    let whole = 1.0 + grade * grade;
    ((square * whole - height * height).max(0.0).sqrt() - grade * height) / whole
}

/// Pattes dressées d'un corps à une ou deux paires, et sa masse en kilogrammes.
#[derive(Clone, Copy, Debug)]
struct Fit {
    mass: f64,
    /// Train arrière, puis train avant.
    spans: [Span; 2],
}

#[derive(Clone, Copy, Debug)]
pub struct Gait {
    pub pairs: usize,
    pub hip_height: f64,
    pub reach: f64,
    /// Écart latéral du pied à la hanche : il mange une part de la portée.
    pub spread: f64,
    /// Hauteur de marche, en part de la hauteur debout.
    pub low: f64,
    /// Vitesse à partir de laquelle ce corps galope ; infinie s'il ne galope pas.
    pub gallop_from: f64,
    /// Position dans le cycle, de 0 à 1.
    pub cycle: f64,
    /// Part du cycle pendant laquelle une patte est au sol.
    pub duty: f64,
    /// Cycles par seconde.
    pub frequency: f64,
    pub stride: f64,
    pub froude: f64,
    /// 0 au pas, 1 à la course.
    pub run: f64,
    /// 0 sauf chez les quadrupèdes lancés.
    pub gallop: f64,
    lag: f64,
    /// Retard du flanc droit, train arrière puis train avant.
    flank: [f32; 2],
    /// Pente du sol sous le corps, dans son sens de marche, sans signe : une des deux moitiés de
    /// l'appui est en contrebas.
    pub grade: f64,
    /// De 0 à 1 : l'appui se centre sous la hanche dès que le corps avance.
    pub centred: f64,
    /// Aucun : pattes étalées ou trois paires et plus, qui gardent leur loi.
    fit: Option<Fit>,
    /// Marche redressée demandée (décision 325). Faux : la loi d'avant, celle du joueur, au bit près. Ne se lit
    /// que par [`Self::is_upright`].
    pub(super) tall: bool,
}

impl Gait {
    pub fn new(pairs: usize, hip_height: f64, reach: f64, spread: f64, gallop_from: f64) -> Self {
        let room = (reach * 0.96).powi(2) - spread * spread - (0.55 * hip_height).powi(2);
        Self {
            pairs,
            hip_height,
            reach,
            spread,
            low: clamp(room.max(0.0).sqrt() / hip_height, 0.78, 0.89),
            gallop_from,
            cycle: 0.55,
            duty: 0.7,
            frequency: 0.0,
            stride: 0.0,
            froude: 0.0,
            run: 0.0,
            gallop: 0.0,
            lag: 0.5 / pairs as f64,
            flank: [0.5; 2],
            grade: 0.0,
            centred: 0.0,
            fit: None,
            tall: false,
        }
    }

    /// Pattes dressées sous le corps : la foulée, l'appui et la hauteur se règlent ensemble, sur la
    /// masse et sur ce que chaque paire atteint.
    pub(super) fn fitted(mut self, mass: f64, spans: Option<[Span; 2]>) -> Self {
        if self.pairs < 3 && !self.sprawled() {
            self.fit = spans.map(|spans| Fit { mass, spans });
        }
        if self.fit.is_some() {
            self.low = HIGHEST;
        }
        self
    }

    /// Marche redressée, pour de bon : quatre pattes dressées seulement. Un bipède, une patte étalée ou trois
    /// paires gardent la loi d'avant, à l'arrêt compris.
    pub(super) fn is_upright(&self) -> bool {
        self.tall && self.pairs == 2 && self.fit.is_some()
    }

    /// Part de ses règles qui vaut à cette allure : tout au pas et au trot, rien lancé (Froude 2).
    pub(super) fn upright(&self) -> f64 {
        if self.is_upright() {
            1.0 - smoothstep(1.0, 2.0, self.froude)
        } else {
            0.0
        }
    }

    pub(super) fn is_fitted(&self) -> bool {
        self.fit.is_some()
    }

    /// Portée d'une paire et place de reste devant la hanche à la pose, au-delà d'un appui centré.
    pub(super) fn room(&self, pair: usize) -> f64 {
        self.fit.map_or(f64::INFINITY, |fit| {
            let span = fit.spans[pair.min(1)];
            (span.travel(self.low, self.grade, self.centred) - self.stride * self.duty).max(0.0)
                * 0.5
        })
    }

    /// Où en est le va-et-vient de l'omoplate : 1 à la pose, -1 au lever.
    pub(super) fn sway(&self, pair: usize, side: f64) -> f64 {
        let phase = self.phase(pair, side);
        if self.fit.is_none() {
            return (2.0 * PI * phase).cos();
        }
        let part = if phase < self.duty {
            phase / self.duty
        } else {
            1.0 + (phase - self.duty) / (1.0 - self.duty)
        };
        (PI * part).cos()
    }

    /// Cadence d'un animal de cette masse au passage du trot au galop, en foulées par seconde.
    pub fn passage(mass: f64) -> f64 {
        PASSAGE[0] * mass.max(0.001).powf(PASSAGE[1])
    }

    /// Pattes écartées sur le côté, genoux plus hauts que le corps.
    pub fn sprawled(&self) -> bool {
        self.spread > 0.5 * self.hip_height
    }

    /// Vitesse qui donne un nombre de Froude, donc la même allure à toutes les tailles.
    pub fn speed_at(&self, froude: f64) -> f64 {
        (froude * GRAVITY * self.hip_height).sqrt()
    }

    pub fn advance(&mut self, speed: f64, delta: f64) {
        let pairs = self.pairs as f64;
        let froude = speed * speed / (GRAVITY * self.hip_height);
        self.froude = froude;
        let quick = smoothstep(0.12, 0.62, froude);
        let mut duty;
        if self.pairs >= 3 {
            duty = lerp(1.0 - 0.8 / pairs, 0.54, smoothstep(0.02, 0.6, froude));
            // Lancé, chaque appui se raccourcit : sans cela les pattes s'affolent.
            duty = lerp(duty, 0.38, smoothstep(0.6, 3.0, froude));
        } else {
            let trot = if self.pairs == 1 { 0.60 } else { 0.56 };
            duty = lerp(0.70, trot, smoothstep(0.03, 0.4, froude));
            duty = lerp(duty, 0.42, smoothstep(0.4, 1.0, froude));
            duty = lerp(duty, 0.32, smoothstep(1.0, 3.2, froude));
        }
        // Galop : les postérieurs presque ensemble, puis les antérieurs, et deux temps de vol.
        duty = lerp(duty, 0.21, self.gallop);
        let blend = ease(5.0, delta);
        // Longueur de foulée selon le nombre de Froude (Alexander).
        let law = 2.3 * self.hip_height * froude.max(0.01).powf(0.3);
        let wish = self
            .fit
            .map_or(law, |fit| law.max(speed / Self::passage(fit.mass)));
        self.centred = lerp(self.centred, smoothstep(0.005, 0.08, froude), blend);
        let (grade, centred, path) = (self.grade, self.centred, law * duty);
        // Lancé (Froude 2), rien ne change : `stand` vaut `LOWEST` tout juste, sous tout autre plancher.
        let tall = self.fit.filter(|_| self.is_upright()).map(|fit| {
            let stand = lerp(LOWEST, WALKING, 1.0 - smoothstep(1.0, 2.0, froude));
            let calm = speed * duty / (UNHURRIED * Self::passage(fit.mass));
            (stand, calm)
        });
        let floor = |span: Span| span.floor(froude, grade, centred, path, tall);
        let most = self.fit.map(|fit| {
            let [rear, front] = fit
                .spans
                .map(|span| span.travel(floor(span), grade, centred));
            rear.min(front)
        });
        if let Some(most) = most {
            // Une foulée plus longue que ce que la patte balaie : l'appui raccourcit, le corps vole.
            let (least, fast) = if self.pairs == 1 {
                (BRIEFEST[1], smoothstep(1.0, 3.2, froude))
            } else {
                (BRIEFEST[0], self.gallop.max(BRISK * self.run))
            };
            duty = clamp(most / wish, lerp(duty, least.min(duty), fast), duty);
        }
        self.duty = lerp(self.duty, duty, blend);
        let run = if self.pairs < 3 {
            smoothstep(0.4, 1.0, froude)
        } else {
            0.0
        };
        self.run = lerp(self.run, run, blend);
        let bound = if self.pairs == 2 && self.gallop_from < f64::INFINITY {
            smoothstep(0.82 * self.gallop_from, 1.05 * self.gallop_from, speed)
        } else {
            0.0
        };
        self.gallop = lerp(self.gallop, bound, blend * 0.6);
        // Au-delà de trois paires, l'onde reste lisible à toute vitesse.
        let tight = if self.pairs <= 3 { 0.5 } else { 0.32 };
        let lag = lerp(lerp(0.5 / pairs, tight, quick), 0.45, self.gallop);
        self.lag = lerp(self.lag, lag, blend);
        self.flank = [0.09, 0.17].map(|side| lerp(0.5, side, self.gallop) as f32);
        // Bornée par ce que la patte atteint.
        if let (Some(most), Some(fit)) = (most, self.fit) {
            self.stride = wish.min(most / self.duty);
            let mut travel = self.stride * self.duty;
            if self.is_upright() {
                travel *= smoothstep(0.0, STILL, froude);
            }
            let low = fit
                .spans
                .map(|span| span.low(travel, self.grade, self.centred));
            let floor = floor(fit.spans[0]).min(floor(fit.spans[1]));
            let low = clamp(low[0].min(low[1]), floor, HIGHEST);
            self.low = lerp(self.low, low, blend);
            self.frequency = speed / self.stride.max(0.0001);
            self.cycle = wrap_unit(self.cycle + self.frequency * delta);
            return;
        }
        let room = (self.reach * 0.96).powi(2)
            - (self.hip_height * self.low).powi(2)
            - self.spread * self.spread;
        let travel = 1.65 * room.max(0.01 * self.reach * self.reach).sqrt();
        self.stride = law.min(travel.min(1.25 * self.reach) / self.duty);
        self.frequency = speed / self.stride.max(0.0001);
        self.cycle = wrap_unit(self.cycle + self.frequency * delta);
    }

    /// 0 quand un pied porte, jusqu'à 1 au milieu d'un temps de vol du galop.
    pub fn flight(&self) -> f64 {
        let [rear, front] = self.flank.map(f64::from);
        let gathered = self.lag + front + self.duty;
        let stretched = rear + self.duty;
        let tucked = self.bump((gathered + 1.0) * 0.5, (1.0 - gathered).max(0.02) * 0.75);
        let long = self.bump(
            (stretched + self.lag) * 0.5,
            (self.lag - stretched).max(0.02),
        );
        self.gallop * tucked.max(0.4 * long)
    }

    fn bump(&self, center: f64, half: f64) -> f64 {
        let away = wrap(self.cycle - center, -0.5, 0.5).abs();
        (PI * 0.5 * (away / half).min(1.0)).cos().powi(2)
    }

    /// Phase d'une patte : 0 à la pose, `duty` au lever. `side` positif : flanc gauche.
    pub fn phase(&self, pair: usize, side: f64) -> f64 {
        let across = if side > 0.0 {
            0.0
        } else {
            f64::from(self.flank[pair.min(1)])
        };
        wrap_unit(self.cycle - pair as f64 * self.lag - across)
    }

    pub fn swing_time(&self) -> f64 {
        let scale = self.hip_height.sqrt();
        let time = (1.0 - self.duty) / self.frequency.max(0.05);
        // Une foulée longue laisse la patte plus longtemps en l'air.
        let most = if self.fit.is_some() { 0.90 } else { 0.55 };
        clamp(time, 0.16 * scale, most * scale)
    }

    pub fn stance_time(&self) -> f64 {
        self.duty / self.frequency.max(0.05)
    }

    /// Nom de l'allure, pour les bancs.
    pub fn name(&self) -> &'static str {
        match self.pairs {
            1 if self.run > 0.5 => "course",
            1 => "marche",
            2 if self.gallop > 0.5 => "galop",
            2 if self.lag > 0.42 => "trot",
            2 => "pas",
            _ if self.lag > 0.45 => "tripode",
            _ if self.lag < 0.25 => "vague",
            _ => "intermédiaire",
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at_speed(pairs: usize, speed: f64) -> Gait {
        let mut gait = Gait::new(pairs, 0.8, 0.95, 0.05, 6.0);
        for _ in 0..600 {
            gait.advance(speed, 1.0 / 60.0);
        }
        gait
    }

    #[test]
    fn four_legs_walk_then_trot_then_gallop() {
        let names = [0.6, 2.4, 8.0].map(|speed| at_speed(2, speed).name());
        assert_eq!(names, ["pas", "trot", "galop"]);
        assert_eq!(at_speed(1, 5.0).name(), "course");
        assert_eq!(at_speed(3, 3.0).name(), "tripode");
    }

    #[test]
    fn a_walk_never_leaves_the_ground() {
        let mut gait = at_speed(2, 0.6);
        for _ in 0..200 {
            gait.advance(0.6, 1.0 / 60.0);
            let down = |(pair, side)| gait.phase(pair, side) < gait.duty;
            let legs = [(0, 1.0), (0, -1.0), (1, 1.0), (1, -1.0)];
            assert!(legs.into_iter().filter(|leg| down(*leg)).count() >= 2);
            assert!(gait.flight() < 1e-6);
        }
    }
}
