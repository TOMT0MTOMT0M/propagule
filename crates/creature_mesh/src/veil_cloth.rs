//! L'étoffe d'une aile, image par image : rayons souples, membrane tenue par des liens, plis.
//!
//! Portage de `solve` (`godot/locomotion/veil_cloth.gd`) : mêmes règles, même ordre, mêmes
//! constantes. Changer un réglage ici oblige à le changer là-bas tant que les deux existent.
//!
//! Un [`VeilCloth`] par aile, créé une fois ; [`VeilCloth::step`] à chaque image. Aucun hasard,
//! aucun état global : même suite d'entrées, même suite de sorties. En interne tout est relatif à
//! `origin`, un point qui suit le corps ; seuls l'épaule, les capsules et le sol entrent en
//! coordonnées du monde.

use fast_surface_nets::glam::{Quat, Vec3};
use std::f32::consts::{PI, TAU};
use std::fmt;

/// Points d'un rayon, et rangées d'un panneau.
pub const ROWS: usize = 10;
/// Points en travers d'un panneau, bords compris.
pub const COLS: usize = 5;
const PANEL: usize = ROWS * COLS;
const LAST_ROW: f32 = (ROWS - 1) as f32;
const LAST_COL: f32 = (COLS - 1) as f32;
const PLEATS: f32 = 6.0;
const SUBSTEPS: usize = 2;
/// Attache à longue portée : longueur permise depuis un ancrage, en parts du repos.
const REACH: f32 = 1.10;
/// Saut d'une attache en une image au-delà duquel la vitesse acquise est oubliée (mètres).
const JUMP: f32 = 0.12;
/// Déplacement du corps en une image au-delà duquel l'étoffe renaît sur ses cibles (mètres).
const TELEPORT: f32 = 1.5;
/// Mouvement des cibles en deçà duquel une aile fermée n'est résolue qu'une image sur deux.
const STILL: f32 = 0.004;
/// Écart gardé entre la membrane et la peau, en mètres pour une hanche à un mètre.
const SKIN: f32 = 0.026;
/// Relief de l'aile du dessous : mailles le long du dos et en travers, écart gardé au-dessus.
const RELIEF: [usize; 2] = [26, 14];
const LAYER: f32 = 0.034;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VeilError {
    /// Un tableau n'a pas la taille annoncée par la forme de l'aile (nom du tableau).
    Size(&'static str),
    /// Une valeur n'est ni finie ni attendue comme telle (nom du champ).
    NotFinite(&'static str),
}

impl fmt::Display for VeilError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Size(what) => write!(f, "veil cloth: wrong size for `{what}`"),
            Self::NotFinite(what) => write!(f, "veil cloth: `{what}` is not finite"),
        }
    }
}

impl std::error::Error for VeilError {}

/// Ce qui ne change pas d'une image à l'autre. Il y a autant de panneaux que de rayons : un entre
/// deux rayons voisins, puis celui du flanc.
#[derive(Clone, Debug, Default)]
pub struct VeilShape {
    /// +1 ou -1, comme `wing.side`.
    pub side: f32,
    /// Aile de devant (`wing.pair == 0`) : elle se couche par-dessus l'autre.
    pub fore: bool,
    /// Hauteur de hanche, en mètres.
    pub scale: f32,
    /// Longueur de chaque rayon.
    pub length: Vec<f32>,
    /// Points de l'épaule au poignet.
    pub spar: usize,
    /// Largeur au repos de chaque rangée : panneaux × `ROWS`.
    pub width: Vec<f32>,
    /// Fil au repos depuis la rangée d'avant (0 au rang 0) : panneaux × `ROWS` × `COLS`.
    pub long: Vec<f32>,
    /// Bord extérieur du flanc, `ROWS` couples : tronçon du bras (-1 : dernier rayon), fraction.
    pub rim: Vec<[f32; 2]>,
}

/// Ce que les capsules du corps ont de fixe, et celles qui comptent pour cette aile.
#[derive(Clone, Debug, Default)]
pub struct VeilBody {
    /// Carré de la longueur, rayon au départ, rayon à l'arrivée moins rayon au départ.
    pub square: Vec<f32>,
    pub thick: Vec<f32>,
    pub taper: Vec<f32>,
    /// Dos, queue et pattes de ce côté ; puis cou et tête.
    pub near: Vec<usize>,
    pub front: Vec<usize>,
}

/// Ce qui change à chaque image.
#[derive(Clone, Copy, Debug)]
pub struct VeilFrame<'a> {
    pub delta: f32,
    pub origin: Vec3,
    /// Déplacement de `origin` depuis l'image d'avant.
    pub jump: Vec3,
    /// Repère du dos : travers, haut, avant.
    pub axes: [Vec3; 3],
    /// Repli de l'éventail (0 ouvert, 1 fermé), ouverture, vitesse du geste.
    pub fan: f32,
    pub open: f32,
    pub rate: f32,
    /// Épaule, coudes, poignet, dans le monde.
    pub spar: &'a [Vec3],
    /// Cibles des rayons (rayons × `ROWS`) et pinces du flanc (`ROWS`), relatives à `origin`.
    pub aim: &'a [Vec3],
    pub pins: &'a [Vec3],
    /// Capsules du corps, dans le monde : départ et axe.
    pub from: &'a [Vec3],
    pub axis: &'a [Vec3],
    /// Hauteur du sol sous le pli puis sous le bout de chaque rayon ; -inf : pas de sol.
    pub floors: &'a [f32],
    /// Points de l'aile du dessous, déjà résolue ([`VeilCloth::points`]) ; vide : aucune.
    pub below: &'a [Vec3],
    /// Air relatif, poids du corps ressenti, humidité, charge, vitesse air.
    pub air: Vec3,
    pub push: Vec3,
    pub soak: f32,
    pub load: f32,
    pub speed: f32,
}

#[derive(Clone, Debug)]
pub struct VeilCloth {
    shape: VeilShape,
    body: VeilBody,
    /// Cumul du fil depuis le poignet, au repos.
    from_root: Vec<f32>,
    world: World,
    /// Longueur et hauteur du paquet fermé, et part fermée de chaque rang.
    reach: f32,
    deep: f32,
    stow: [f32; ROWS],
    closing: f32,
    clock: f64,
    owed: f32,
    born: bool,
    seen: Vec<Vec3>,
    pull: Vec<Vec3>,
    pace: Vec<Vec3>,
    ray: Vec<Vec3>,
    at: Vec<Vec3>,
    flow: Vec<Vec3>,
    sheet: Vec<[f32; 4]>,
}

impl VeilCloth {
    pub fn new(shape: VeilShape, body: VeilBody) -> Result<Self, VeilError> {
        let rays = shape.length.len();
        let sizes = [
            (rays > 0, "length"),
            (shape.spar >= 2, "spar"),
            (shape.width.len() == rays * ROWS, "width"),
            (shape.long.len() == rays * PANEL, "long"),
            (shape.rim.len() == ROWS, "rim"),
            (
                shape.rim.iter().all(|s| s[0] < (shape.spar - 1) as f32),
                "rim",
            ),
        ];
        if let Some((_, what)) = sizes.iter().find(|(fits, _)| !fits) {
            return Err(VeilError::Size(what));
        }
        let finite = |list: &[f32]| list.iter().all(|x| x.is_finite());
        let values = [
            (
                finite(&[shape.side, shape.scale]) && shape.scale > 0.0,
                "scale",
            ),
            (finite(&shape.length), "length"),
            (finite(&shape.width), "width"),
            (finite(&shape.long), "long"),
            (shape.rim.iter().all(|s| finite(s)), "rim"),
        ];
        if let Some((_, what)) = values.iter().find(|(fits, _)| !fits) {
            return Err(VeilError::NotFinite(what));
        }
        let mut from_root = shape.long.clone();
        for n in 0..from_root.len() {
            if n % PANEL >= COLS {
                from_root[n] += from_root[n - COLS];
            }
        }
        let last = shape.length[rays - 1];
        let mut cloth = Self {
            reach: last * if shape.fore { 1.25 } else { 0.95 },
            deep: shape.scale * if shape.fore { 0.22 } else { 0.09 },
            from_root,
            world: World::default(),
            stow: [0.0; ROWS],
            closing: 0.0,
            clock: 0.0,
            owed: 0.0,
            born: false,
            seen: Vec::new(),
            pull: vec![Vec3::ZERO; rays * ROWS],
            pace: vec![Vec3::ZERO; rays * ROWS],
            ray: vec![Vec3::ZERO; rays * ROWS],
            at: vec![Vec3::ZERO; rays * PANEL],
            flow: vec![Vec3::ZERO; rays * PANEL],
            sheet: vec![[0.0; 4]; rays * PANEL * 2],
            body: VeilBody::default(),
            shape,
        };
        cloth.set_body(body)?;
        Ok(cloth)
    }

    /// Change les capsules du corps (squelette relu) ; l'étoffe renaît au pas suivant.
    pub fn set_body(&mut self, body: VeilBody) -> Result<(), VeilError> {
        let count = body.square.len();
        if body.thick.len() != count || body.taper.len() != count {
            return Err(VeilError::Size("body"));
        }
        if body.near.iter().chain(&body.front).any(|i| *i >= count) {
            return Err(VeilError::Size("near"));
        }
        let sound = |list: &[f32]| list.iter().all(|x| x.is_finite());
        if !(sound(&body.square) && sound(&body.thick) && sound(&body.taper)) {
            return Err(VeilError::NotFinite("body"));
        }
        self.body = body;
        self.born = false;
        Ok(())
    }

    /// Oublie le mouvement acquis : au pas suivant l'étoffe repart de ses cibles.
    pub fn reset(&mut self) {
        self.born = false;
    }

    /// Faux avant le premier pas et après un saut : les points ne veulent encore rien dire.
    pub fn is_born(&self) -> bool {
        self.born
    }

    /// Points de la nappe, relatifs à `origin` : panneaux × `ROWS` × `COLS`.
    pub fn points(&self) -> &[Vec3] {
        &self.at
    }

    /// Points des rayons, relatifs à `origin` : rayons × `ROWS`.
    pub fn rays(&self) -> &[Vec3] {
        &self.ray
    }

    /// Ce que lit le shader : position et repli de chaque point, puis sens et ampleur du pli.
    pub fn sheet(&self) -> &[[f32; 4]] {
        &self.sheet
    }

    /// Avance d'une image et rend [`Self::sheet`]. Une entrée refusée ne change rien à l'étoffe.
    pub fn step(&mut self, frame: &VeilFrame) -> Result<&[[f32; 4]], VeilError> {
        self.check(frame)?;
        if frame.jump.length() > TELEPORT {
            self.born = false;
        }
        self.clock += f64::from(frame.delta);
        self.owed += frame.delta;
        if self.rests(frame) {
            return Ok(&self.sheet);
        }
        let dt = self.owed.clamp(0.002, 0.034);
        self.owed = 0.0;
        self.world.read(&self.shape, &self.body, frame);
        self.world.relief.read(&self.shape, frame);
        let closed = smoothstep(0.30, 0.97, frame.fan);
        if frame.rate < -0.15 {
            self.closing = (self.closing + dt * 8.0).min(1.0);
        } else if frame.rate > 0.15 {
            self.closing = (self.closing - dt * 8.0).max(0.0);
        }
        // À l'ouverture les rangs se libèrent franchement l'un après l'autre, de la base au bout.
        let stagger = lerp(1.6, 0.5, self.closing);
        for r in 0..ROWS {
            let s = r as f32 / LAST_ROW;
            let order = lerp(1.0 - s, s, self.closing);
            self.stow[r] = (closed * (1.0 + stagger) - stagger * order).clamp(0.0, 1.0);
        }
        self.bend_rays(frame, dt, closed);
        self.stretch(frame, dt);
        self.born = true;
        Ok(&self.sheet)
    }

    fn check(&self, frame: &VeilFrame) -> Result<(), VeilError> {
        let rays = self.shape.length.len();
        let count = self.body.square.len();
        let sizes = [
            (frame.spar.len() == self.shape.spar, "spar"),
            (frame.aim.len() == rays * ROWS, "aim"),
            (frame.pins.len() == ROWS, "pins"),
            (frame.from.len() == count, "from"),
            (frame.axis.len() == count, "axis"),
            (frame.floors.len() == rays * 2, "floors"),
            (frame.below.len().is_multiple_of(PANEL), "below"),
        ];
        if let Some((_, what)) = sizes.iter().find(|(fits, _)| !fits) {
            return Err(VeilError::Size(what));
        }
        let finite = |list: &[Vec3]| list.iter().all(|v| v.is_finite());
        let numbers = [
            frame.delta,
            frame.fan,
            frame.open,
            frame.rate,
            frame.soak,
            frame.load,
            frame.speed,
        ];
        let values = [
            (numbers.iter().all(|x| x.is_finite()), "numbers"),
            (
                finite(&[frame.origin, frame.jump, frame.air, frame.push]),
                "vectors",
            ),
            (finite(&frame.axes), "axes"),
            (finite(frame.spar), "spar"),
            (finite(frame.aim), "aim"),
            (finite(frame.pins), "pins"),
            (finite(frame.from) && finite(frame.axis), "capsules"),
            (finite(frame.below), "below"),
        ];
        match values.iter().find(|(fits, _)| !fits) {
            Some((_, what)) => Err(VeilError::NotFinite(what)),
            None => Ok(()),
        }
    }

    /// Fermée et immobile, l'aile saute une image sur deux : rien ne bouge autour d'elle.
    fn rests(&mut self, frame: &VeilFrame) -> bool {
        let still = self.born && frame.fan > 0.97 && frame.rate.abs() < 0.05 && self.owed < 0.02;
        if !still {
            self.seen.clear();
            self.seen.extend_from_slice(frame.aim);
            self.seen.extend_from_slice(frame.pins);
            return false;
        }
        let now = frame.aim.iter().chain(frame.pins);
        now.zip(&self.seen)
            .all(|(a, b)| a.distance_squared(*b) <= STILL * STILL)
    }

    // --- Rayons ---

    fn bend_rays(&mut self, frame: &VeilFrame, dt: f32, closed: f32) {
        let scale = self.shape.scale;
        let shut = frame.fan;
        let aim = frame.aim;
        let margin = SKIN * scale * 0.8;
        let stiff = lerp(1.0, 1.7, shut) / (scale / 0.37).sqrt();
        self.world.gather(aim, 0.2 * scale);
        let world = &self.world;
        for (k, length) in self.shape.length.iter().enumerate() {
            let step = length / LAST_ROW;
            let mut before = aim[0];
            for i in 0..ROWS {
                let n = k * ROWS + i;
                let goal = aim[n];
                if !self.born {
                    self.pull[n] = goal;
                    self.pace[n] = Vec3::ZERO;
                }
                let drive = (goal - self.pull[n]) / dt;
                self.pull[n] = goal;
                if i == 0 || !self.born {
                    self.ray[n] = goal;
                    self.pace[n] = drive;
                    before = goal;
                    continue;
                }
                let s = i as f32 / LAST_ROW;
                // Raide à la racine, souple au bout ; l'air freine ce que le poignet emporte.
                let w = (lerp(62.0, 23.0, s.sqrt()) * stiff).min(0.9 / dt);
                let mut pace = self.pace[n];
                pace += (w * w * (goal - self.ray[n]) + 1.1 * w * (drive * 0.72 - pace)) * dt;
                pace += (frame.push - Vec3::new(0.0, 2.5 * frame.soak, 0.0)) * (dt * s);
                let most = lerp(0.17, 0.035, shut) * s * length;
                let mut place = within(self.ray[n] + pace * dt, goal, most);
                place = before + (place - before).normalize_or_zero() * step;
                if shut > 0.2 || i < 4 {
                    place = world.outside(place, margin, shut);
                }
                if shut > 0.2 {
                    place = world.relief.over(place);
                }
                place.y = place.y.max(world.low(k, s));
                self.pace[n] = (place - self.ray[n]) / dt;
                self.ray[n] = place;
                before = place;
            }
        }
        self.keep_order(aim);
        // Fermée, l'aile ne bat plus au hasard : chaque rayon rejoint sa place dans le paquet, puis
        // rien ne reste sous la peau, ouverte ou non.
        for k in 0..self.shape.length.len() {
            for i in 1..ROWS {
                // À l'ouverture un rayon quitte le paquet d'un bloc ; la toile, elle, se libère de
                // la base au bout.
                let block = (closed * 2.2 - 1.2).clamp(0.0, 1.0);
                let held = lerp(block, self.stow[i], self.closing);
                if held > 0.0 {
                    let n = k * ROWS + i;
                    let seat = self.packed(k, i as f32 / LAST_ROW, margin);
                    self.ray[n] = self.ray[n].lerp(seat, held);
                    self.pace[n] *= 1.0 - held;
                }
            }
        }
        self.keep_order(aim);
        self.world.gather(&self.ray, 0.08 * scale);
        let world = &self.world;
        // Jamais plus long qu'au repos ; le sol, puis le dessous, puis la peau ont le dernier mot.
        for (k, length) in self.shape.length.iter().enumerate() {
            let step = length / LAST_ROW;
            for i in 1..ROWS {
                let n = k * ROWS + i;
                let root = self.ray[n - 1];
                let low = world.low(k, i as f32 / LAST_ROW);
                let mut place = within(self.ray[n], root, step * 1.02);
                place.y = place.y.max(low);
                if shut > 0.2 {
                    place = world.relief.over(place);
                }
                place = world.clean(place, margin);
                place = world.clean(within(place, root, step * 1.04), margin);
                place = world.clean(within(place, root, step * 1.07), margin);
                place.y = place.y.max(low);
                self.ray[n] = place;
            }
        }
        // Contre le poignet, les rayons voisins ne s'écartent pas plus que la toile, même après la
        // peau.
        for k in 1..self.shape.length.len() {
            for i in 1..3 {
                let n = k * ROWS + i;
                let most = self.shape.width[(k - 1) * ROWS + i].max(0.02) * 1.15;
                self.ray[n] = within(self.ray[n], self.ray[n - ROWS], most);
            }
        }
    }

    /// Un rayon ne s'écarte pas de son voisin plus que la toile ne le permet, et ne le dépasse pas.
    fn keep_order(&mut self, aim: &[Vec3]) {
        for k in 1..self.shape.length.len() {
            for i in 1..ROWS {
                let n = k * ROWS + i;
                let near = self.ray[n - ROWS];
                let mut gap = self.ray[n] - near;
                let goal = aim[n] - aim[n - ROWS];
                if self.stow[i] < 0.3 && goal.length_squared() > 0.000_001 {
                    let way = goal.normalize_or_zero();
                    let lack = goal.length() * 0.45 - gap.dot(way);
                    if lack > 0.0 {
                        gap += way * lack;
                    }
                }
                let most = self.shape.width[(k - 1) * ROWS + i].max(0.02) * 1.05;
                self.ray[n] = near + limit(gap, most);
            }
        }
    }

    /// Place d'un rayon dans l'aile fermée : une lame en goutte contre le haut du flanc. Le bord
    /// d'attaque file droit en haut, les autres rayons descendent puis le rejoignent vers la pointe.
    fn packed(&self, k: usize, s: f32, margin: f32) -> Vec3 {
        let world = &self.world;
        let scale = self.shape.scale;
        let rank = k as f32 / (self.shape.length.len() - 1).max(1) as f32;
        let mut place = world.wrist - world.back * (self.reach * (1.0 - 0.03 * rank) * s);
        place += world.up * (scale * 0.07 * (PI * (s * 1.3).min(1.0)).sin());
        let rise = scale * 0.10 * (1.0 - rank) * (PI * s).sin();
        let sag = self.deep * rank * (PI * (0.12 + 0.86 * s)).sin();
        place += world.up * (rise - sag);
        let lateral = (world.wrist - world.shoulder).dot(world.across);
        let mut wanted = lerp(lateral, 0.06 * scale, smoothstep(0.1, 1.0, s));
        // L'aile avant se couche par-dessus l'aile arrière : elle reste plus loin de la peau.
        let (shift, room) = if self.shape.fore {
            (0.06, margin + 0.07 * scale)
        } else {
            (0.0, margin)
        };
        wanted += scale * (shift + 0.008 * k as f32);
        place += world.across * (wanted - (place - world.shoulder).dot(world.across));
        // Le corps pousse vers le dehors seulement : la silhouette du paquet reste nette.
        for _ in 0..8 {
            let clear = pushed(pushed(place, room, &world.near), room, &world.ahead);
            let gap = clear.distance(place);
            if gap < 0.002 {
                break;
            }
            place += world.across * gap;
        }
        place
    }

    // --- Membrane ---

    fn stretch(&mut self, frame: &VeilFrame, dt: f32) {
        let shape = &self.shape;
        let scale = shape.scale;
        let shut = frame.fan;
        let panels = shape.length.len();
        let margin = SKIN * scale;
        let h = dt / SUBSTEPS as f32;
        let heavy = frame.soak.max(shut);
        let damp = (-lerp(4.5, 9.0, heavy) * h).exp();
        let slack = lerp(1.035, 1.06, shut) - 0.02 * frame.soak;
        let weight = Vec3::new(0.0, -lerp(2.0, 7.0, heavy), 0.0) + frame.push * 0.8;
        let lift = 14.0 * frame.load.clamp(0.0, 2.4) * frame.open;
        let drum =
            (frame.speed * frame.speed * 0.22).min(38.0) * frame.open + frame.air.length() * 0.6;
        let camber = 0.17 * scale * frame.load.clamp(0.4, 2.2) * frame.open;
        let beat = self.clock * (17.0 + 1.1 * f64::from(frame.speed));
        let beat = beat.rem_euclid(f64::from(TAU)) as f32;
        let out = (self.world.across + self.world.up * 0.35).normalize_or_zero();
        for p in 0..panels {
            let flank = p == panels - 1;
            let first = p * PANEL;
            let mut to_a = [Vec3::ZERO; ROWS];
            let mut to_b = [Vec3::ZERO; ROWS];
            let mut from_a = [Vec3::ZERO; ROWS];
            let mut from_b = [Vec3::ZERO; ROWS];
            let mut gaps = [0.0; ROWS];
            // Bords : les rayons, ou le bras et le flanc.
            for r in 0..ROWS {
                let (mut a, mut b) = if flank {
                    let rim = rim_point(shape.rim[r], &self.world.spar, &self.ray);
                    (rim, frame.pins[r])
                } else {
                    (self.ray[p * ROWS + r], self.ray[(p + 1) * ROWS + r])
                };
                if flank && self.stow[r] > 0.0 {
                    // Fermée, la peau du flanc disparaît sous le dernier rayon : aucun lobe ne pend.
                    let last = self.ray[(panels - 1) * ROWS + r];
                    a = a.lerp(last, self.stow[r]);
                    b = b.lerp(last - self.world.up * (0.02 * scale), self.stow[r]);
                }
                let line = first + r * COLS;
                to_a[r] = a;
                to_b[r] = b;
                from_a[r] = if self.born { self.at[line] } else { a };
                from_b[r] = if self.born {
                    self.at[line + COLS - 1]
                } else {
                    b
                };
                gaps[r] = a.distance(b).min(shape.width[p * ROWS + r] * 1.04);
                // Une attache qui saute emporte sa toile avec elle, sans la lancer.
                let jump_a = a - from_a[r];
                let jump_b = b - from_b[r];
                if jump_a.length_squared().max(jump_b.length_squared()) > JUMP * JUMP {
                    for c in 1..COLS - 1 {
                        self.at[line + c] += jump_a.lerp(jump_b, c as f32 / LAST_COL);
                        self.flow[line + c] = Vec3::ZERO;
                    }
                    from_a[r] = a;
                    from_b[r] = b;
                }
            }
            let mut normals = [out; ROWS];
            for r in 0..ROWS {
                let above = r.saturating_sub(1);
                let below = (r + 1).min(ROWS - 1);
                let along = to_a[below] - to_a[above] + to_b[below] - to_b[above];
                let face = (to_b[r] - to_a[r]).cross(along) * -shape.side;
                if face.length_squared() > 1e-10 {
                    normals[r] = face.normalize_or_zero();
                }
            }
            let mut held = [Vec3::ZERO; PANEL + 2 * ROWS];
            held[..PANEL].copy_from_slice(&self.at[first..first + PANEL]);
            held[PANEL..PANEL + ROWS].copy_from_slice(&to_a);
            held[PANEL + ROWS..].copy_from_slice(&to_b);
            self.world.gather(&held, 0.08 * scale);
            let panel = Panel {
                flank,
                rays: [p, (p + 1).min(panels - 1)],
                width: &shape.width[p * ROWS..(p + 1) * ROWS],
                long: &shape.long[first..first + PANEL],
                from_root: &self.from_root[first..first + PANEL],
                stow: &self.stow,
                scale,
                margin,
                layered: shut > 0.2 || flank,
                world: &self.world,
            };
            let mut fresh = [Vec3::ZERO; PANEL];
            let mut wanted = [Vec3::ZERO; PANEL];
            for turn in 0..SUBSTEPS {
                let part = (turn + 1) as f32 / SUBSTEPS as f32;
                // Air, poids, élan.
                for r in 0..ROWS {
                    let line = r * COLS;
                    let a = from_a[r].lerp(to_a[r], part);
                    let b = from_b[r].lerp(to_b[r], part);
                    fresh[line] = a;
                    fresh[line + COLS - 1] = b;
                    let back = r.saturating_sub(1);
                    let rear_a = from_a[back].lerp(to_a[back], part);
                    let rear_b = from_b[back].lerp(to_b[back], part);
                    let up = normals[r];
                    let s = r as f32 / LAST_ROW;
                    let arch = (PI * s.min(0.85)).sin();
                    for c in 1..COLS - 1 {
                        let n = line + c;
                        let t = c as f32 / LAST_COL;
                        let bow = 4.0 * t * (1.0 - t);
                        let mut goal = a.lerp(b, t);
                        if !flank {
                            // Le bord libre avance en pétale entre deux rayons, et la toile
                            // porteuse bombe vers le haut.
                            goal += (goal - rear_a.lerp(rear_b, t)) * (0.09 * r as f32 * bow);
                            goal += up * (camber * bow * arch);
                        }
                        wanted[n] = goal;
                        if !self.born || r == 0 {
                            fresh[n] = goal;
                            self.at[first + n] = goal;
                            self.flow[first + n] = Vec3::ZERO;
                            continue;
                        }
                        let mut pace = self.flow[first + n];
                        // La toile prend l'air : pression sur sa face, ondes qui courent vers le
                        // bord.
                        let wind = (frame.air - pace).dot(up);
                        let wave = (beat - r as f32 * 1.15 + p as f32 * 1.7 + c as f32 * 0.6).sin();
                        let press = (wind * wind.abs() * 0.9).clamp(-60.0, 60.0);
                        pace += ((goal - self.at[first + n]) * 55.0
                            + up * (lift + press + wave * drum * s * s)
                            + weight)
                            * h;
                        pace *= damp;
                        self.flow[first + n] = pace;
                        fresh[n] = self.at[first + n] + pace * h;
                    }
                }
                panel.tie(&mut fresh, &gaps, slack);
                // Garde-fou, corps, sol : après les liens, à chaque pas.
                for (r, gap) in gaps.iter().enumerate().skip(1) {
                    let low = panel.low(r);
                    let most = gap * 0.30 + 0.004;
                    for c in 1..COLS - 1 {
                        let n = r * COLS + c;
                        let mut place = within(fresh[n], wanted[n], most);
                        if panel.layered || r < 3 {
                            place = self.world.outside(place, margin, shut);
                        }
                        place.y = place.y.max(low);
                        fresh[n] = place;
                    }
                }
                if turn == SUBSTEPS - 1 {
                    panel.settle(&mut fresh);
                }
                for r in 1..ROWS {
                    for c in 1..COLS - 1 {
                        let n = r * COLS + c;
                        if self.born {
                            let pace = (fresh[n] - self.at[first + n]) / h;
                            self.flow[first + n] = limit(pace, 10.0) * (1.0 - self.stow[r]);
                        }
                        self.at[first + n] = fresh[n];
                    }
                }
                for r in 0..ROWS {
                    for c in [0, COLS - 1] {
                        self.at[first + r * COLS + c] = fresh[r * COLS + c];
                    }
                }
            }
            // Points et plis. L'étoffe en trop sur une rangée se range en accordéon.
            let half = panels * PANEL;
            let most = 0.030 * scale / 0.37;
            for r in 0..ROWS {
                let line = first + r * COLS;
                let span = span(&self.at[line..line + COLS]);
                // Repliée, la peau se contracte aussi d'elle-même.
                let rest = panel.width[r] * lerp(0.985, 0.52, shut);
                let spare = (rest * rest - span * span).max(0.0).sqrt() * 0.5 / PLEATS;
                let way = if normals[r].dot(out) > -0.95 {
                    slerp(normals[r], out, shut)
                } else {
                    out
                };
                let stow = self.stow[r];
                let high = spare.min(most) * (1.0 - stow) + 0.009 * scale * stow;
                for n in line..line + COLS {
                    let at = self.at[n];
                    self.sheet[n] = [at.x, at.y, at.z, shut];
                    self.sheet[half + n] = [way.x, way.y, way.z, high];
                }
            }
        }
    }
}

// --- Un panneau ---

type Fresh = [Vec3; PANEL];

/// Ce qui borne un panneau pendant une image.
struct Panel<'a> {
    flank: bool,
    /// Rayons des deux bords, pour le sol.
    rays: [usize; 2],
    width: &'a [f32],
    long: &'a [f32],
    from_root: &'a [f32],
    stow: &'a [f32; ROWS],
    scale: f32,
    margin: f32,
    layered: bool,
    world: &'a World,
}

impl Panel<'_> {
    fn low(&self, r: usize) -> f32 {
        let s = r as f32 / LAST_ROW;
        let [a, b] = self.rays.map(|k| self.world.low(k, s));
        a.max(b)
    }

    /// Liens : ils tirent, ils ne poussent pas. Puis l'attache à longue portée.
    fn tie(&self, fresh: &mut Fresh, gaps: &[f32; ROWS], slack: f32) {
        for (r, gap) in gaps.iter().enumerate().skip(1) {
            let line = r * COLS;
            let tie = gap * slack / LAST_COL;
            for c in 0..COLS - 1 {
                let way = excess(fresh[line + c + 1] - fresh[line + c], tie);
                if c == 0 {
                    fresh[line + 1] -= way;
                } else if c == COLS - 2 {
                    fresh[line + c] += way;
                } else {
                    fresh[line + c] += way * 0.5;
                    fresh[line + c + 1] -= way * 0.5;
                }
            }
            for n in line + 1..line + COLS - 1 {
                let way = excess(fresh[n] - fresh[n - COLS], self.long[n] * 1.05);
                if r == 1 {
                    fresh[n] -= way;
                } else {
                    fresh[n] -= way * 0.5;
                    fresh[n - COLS] += way * 0.5;
                }
            }
        }
        self.tether(fresh, REACH);
    }

    /// Un point ne s'éloigne ni des deux bords ni du poignet au-delà de `give` fois le repos.
    fn tether(&self, fresh: &mut Fresh, give: f32) {
        for r in 1..ROWS {
            let line = r * COLS;
            let a = fresh[line];
            let b = fresh[line + COLS - 1];
            let rest = self.width[r].max(a.distance(b)).max(0.02) * give;
            for c in 1..COLS - 1 {
                let t = c as f32 / LAST_COL;
                let mut place = within(fresh[line + c], a, rest * t);
                place = within(place, b, rest * (1.0 - t));
                if !self.flank {
                    let far = self.from_root[line + c].max(0.02) * give;
                    place = within(place, fresh[c], far);
                }
                fresh[line + c] = place;
            }
        }
    }

    /// Fin de l'image : paquet fermé, aile du dessous, longueurs, et la peau a le dernier mot.
    fn settle(&self, fresh: &mut Fresh) {
        let world = self.world;
        // Le rang d'attache du flanc sort du corps : on n'y touche pas.
        let start = if self.flank { 2 } else { 1 };
        if self.layered {
            for r in 1..ROWS {
                for c in 1..COLS - 1 {
                    fresh[r * COLS + c] = world.relief.over(fresh[r * COLS + c]);
                }
            }
        }
        // Rangés : un seul pli rond entre deux rayons, posé par-dessus.
        for r in 1..ROWS {
            if self.stow[r] <= 0.0 || self.flank {
                continue;
            }
            let line = r * COLS;
            let a = fresh[line];
            let b = fresh[line + COLS - 1];
            let crest = 0.028 * self.scale * (PI * r as f32 / ROWS as f32).sin();
            for c in 1..COLS - 1 {
                let t = c as f32 / LAST_COL;
                let ridge = world.across * (crest * (PI * t).sin());
                fresh[line + c] = fresh[line + c].lerp(a.lerp(b, t) + ridge, self.stow[r]);
            }
        }
        for r in start..ROWS {
            for c in 1..COLS - 1 {
                fresh[r * COLS + c] = world.clean(fresh[r * COLS + c], self.margin);
            }
        }
        self.clear_between(fresh);
        // Trois tours : ramener une longueur peut renvoyer sous la peau, et inversement.
        for _ in 0..3 {
            for r in start..ROWS {
                self.shorten(fresh, r, 1.07, true);
                let line = r * COLS;
                for place in &mut fresh[line + 1..line + COLS - 1] {
                    if self.layered {
                        *place = world.relief.over(*place);
                    }
                    *place = world.clean(*place, self.margin);
                }
            }
        }
        // Plafond de longueur, quitte à effleurer la peau près de l'attache.
        for _ in 0..2 {
            for r in (if self.flank { 3 } else { 1 })..ROWS {
                self.shorten(fresh, r, 1.09, false);
            }
        }
        self.tether(fresh, REACH);
        for r in start..ROWS {
            let low = self.low(r);
            for c in 1..COLS - 1 {
                let n = r * COLS + c;
                fresh[n] = world.clean(fresh[n], self.margin);
                fresh[n].y = fresh[n].y.max(low);
            }
        }
        self.clear_between(fresh);
        // Borne dure, lâche : rare, elle empêche qu'une peau contournée étire la toile sans fin.
        self.tether(fresh, 1.25);
    }

    /// Ramène une rangée à `give` fois son repos : son fil d'abord, puis sa largeur vers sa corde.
    /// `eager` : la largeur se mesure pendant que le fil se raccourcit, chaque point contre son
    /// voisin d'avant correction (réglage du GDScript), au lieu d'après.
    fn shorten(&self, fresh: &mut Fresh, r: usize, give: f32, eager: bool) {
        let line = r * COLS;
        let mut length = 0.0;
        for c in 0..COLS - 1 {
            let n = line + c;
            if c > 0 && !self.flank {
                let rest = self.long[n].max(0.02);
                fresh[n] = within(fresh[n], fresh[n - COLS], rest * give);
            }
            length += fresh[n].distance(fresh[n + 1]);
        }
        if !eager {
            length = span(&fresh[line..line + COLS]);
        }
        let a = fresh[line];
        let b = fresh[line + COLS - 1];
        let chord = a.distance(b);
        let mut most = self.width[r].max(0.02);
        if self.flank {
            // Élastique entre bras et corps : il compte depuis son écart réel.
            most = most.max(chord);
        }
        most *= give;
        if length > most {
            let back = ((length - most) / (length - chord).max(0.001)).clamp(0.0, 1.0);
            for c in 1..COLS - 1 {
                let straight = a.lerp(b, c as f32 / LAST_COL);
                fresh[line + c] = fresh[line + c].lerp(straight, back);
            }
        }
    }

    /// Une maille peut enjamber un os sans qu'aucun de ses points n'y soit : on écarte son milieu.
    /// Les bords (rayons, attache) restent en place, les points intérieurs font tout le chemin.
    fn clear_between(&self, fresh: &mut Fresh) {
        if self.world.rear.is_empty() && self.world.front.is_empty() {
            return;
        }
        for _ in 0..3 {
            let mut moved = false;
            for r in 1..ROWS {
                for c in 0..COLS - 1 {
                    let n = r * COLS + c;
                    moved |= self.part(fresh, [n, n + 1], [c > 0, c + 1 < COLS - 1]);
                    // Le premier rang tient à l'épaule : seul le point du dessous s'écarte.
                    if c > 0 {
                        moved |= self.part(fresh, [n, n - COLS], [true, r > 1]);
                    }
                }
            }
            if !moved {
                return;
            }
        }
    }

    fn part(&self, fresh: &mut Fresh, ends: [usize; 2], free: [bool; 2]) -> bool {
        let middle = (fresh[ends[0]] + fresh[ends[1]]) * 0.5;
        let clear = self.world.clean(middle, self.margin) - middle;
        if clear.length_squared() < 0.000_001 {
            return false;
        }
        // Un bout fixé qui est lui-même sous la peau ne se dégage jamais : sans borne, le point
        // libre fuirait à chaque tour, et la toile s'allongerait de plusieurs fois.
        let share = if free[0] && free[1] { 1.0 } else { 1.4 };
        let clear = limit(clear, 0.04 * self.scale) * share;
        for (end, free) in ends.into_iter().zip(free) {
            if free {
                fresh[end] += clear;
            }
        }
        true
    }
}

fn rim_point(seat: [f32; 2], spar: &[Vec3], ray: &[Vec3]) -> Vec3 {
    if seat[0] >= 0.0 {
        let k = seat[0] as usize;
        return spar[k].lerp(spar[k + 1], seat[1]);
    }
    let u = seat[1] * LAST_ROW;
    let k = (u as usize).min(ROWS - 2);
    let last = &ray[ray.len() - ROWS..];
    last[k].lerp(last[k + 1], u - k as f32)
}

// --- Ce que l'étoffe touche ---

/// Capsule à deux rayons, relative à `origin`, et sa boîte élargie de l'écart à la peau.
#[derive(Clone, Copy, Debug)]
struct Capsule {
    from: Vec3,
    axis: Vec3,
    square: f32,
    thick: f32,
    taper: f32,
    low: Vec3,
    high: Vec3,
}

/// Corps, sol et aile du dessous pendant une image, relatifs à `origin`.
#[derive(Clone, Debug, Default)]
struct World {
    /// Toutes les capsules utiles, puis celles à portée de ce qu'on est en train de poser.
    near: Vec<Capsule>,
    ahead: Vec<Capsule>,
    rear: Vec<Capsule>,
    front: Vec<Capsule>,
    relief: Relief,
    floors: Vec<f32>,
    spar: Vec<Vec3>,
    shoulder: Vec3,
    wrist: Vec3,
    /// Vers le dehors, vers le haut, vers l'avant.
    across: Vec3,
    up: Vec3,
    back: Vec3,
}

impl World {
    fn read(&mut self, shape: &VeilShape, body: &VeilBody, frame: &VeilFrame) {
        self.across = frame.axes[0] * shape.side;
        self.up = frame.axes[1];
        self.back = frame.axes[2];
        self.spar.clear();
        self.spar
            .extend(frame.spar.iter().map(|p| *p - frame.origin));
        self.shoulder = self.spar[0];
        self.wrist = self.spar[self.spar.len() - 1];
        self.floors.clear();
        self.floors.extend(frame.floors.iter().map(|y| {
            if y.is_finite() {
                y - frame.origin.y + 0.02
            } else {
                f32::NEG_INFINITY
            }
        }));
        let capsule = |i: &usize| {
            let from = frame.from[*i] - frame.origin;
            let axis = frame.axis[*i];
            let wide = Vec3::splat(body.thick[*i] + body.taper[*i].max(0.0) + SKIN * shape.scale);
            Capsule {
                from,
                axis,
                square: body.square[*i].max(0.000_001),
                thick: body.thick[*i],
                taper: body.taper[*i],
                low: from.min(from + axis) - wide,
                high: from.max(from + axis) + wide,
            }
        };
        self.near.clear();
        self.near.extend(body.near.iter().map(capsule));
        self.ahead.clear();
        self.ahead.extend(body.front.iter().map(capsule));
    }

    /// Ne garde que les capsules qui peuvent toucher ces points.
    fn gather(&mut self, points: &[Vec3], room: f32) {
        let first = points[0];
        let (low, high) = points
            .iter()
            .fold((first, first), |(l, h), p| (l.min(*p), h.max(*p)));
        let low = low - Vec3::splat(room);
        let high = high + Vec3::splat(room);
        let touches = |c: &&Capsule| low.cmplt(c.high).all() && c.low.cmplt(high).all();
        self.rear.clear();
        self.rear.extend(self.near.iter().filter(touches));
        self.front.clear();
        self.front.extend(self.ahead.iter().filter(touches));
    }

    /// Hauteur du sol sous un rayon, à la fraction `s` de sa longueur.
    fn low(&self, k: usize, s: f32) -> f32 {
        let a = self.floors[k * 2];
        let b = self.floors[k * 2 + 1];
        if a.is_finite() && b.is_finite() {
            lerp(a, b, s)
        } else {
            f32::NEG_INFINITY
        }
    }

    /// Hors du corps, et de son côté de l'échine.
    fn outside(&self, place: Vec3, margin: f32, shut: f32) -> Vec3 {
        let mut spot = pushed(place, margin, &self.rear);
        if shut > 0.2 {
            spot = pushed(spot, margin, &self.front);
        }
        self.beside(spot, margin)
    }

    fn beside(&self, place: Vec3, margin: f32) -> Vec3 {
        let off = (place - self.shoulder).dot(self.across);
        if off < margin * 0.5 {
            place + self.across * (margin * 0.5 - off)
        } else {
            place
        }
    }

    /// Hors de toute chair.
    fn clean(&self, mut place: Vec3, margin: f32) -> Vec3 {
        for _ in 0..5 {
            let spot = pushed(place, margin * 0.5, &self.rear);
            let spot = pushed(spot, margin * 0.5, &self.front);
            if (spot - place).abs().max_element() < 0.000_01 {
                break;
            }
            place = spot;
        }
        self.beside(place, margin)
    }
}

/// `point` sorti de ces capsules, l'une après l'autre, à `margin` de la peau.
#[inline]
fn pushed(mut point: Vec3, margin: f32, among: &[Capsule]) -> Vec3 {
    for bone in among {
        let off = point - bone.from;
        let t = (off.dot(bone.axis) / bone.square).clamp(0.0, 1.0);
        let away = off - bone.axis * t;
        let radius = bone.thick + bone.taper * t + margin;
        let gap = away.length_squared();
        if gap < radius * radius {
            point += away * (radius / gap.max(0.000_000_01).sqrt() - 1.0);
        }
    }
    point
}

/// Relief de l'aile du dessous, vu du dehors : la hauteur la plus haute par maille.
#[derive(Clone, Debug, Default)]
struct Relief {
    /// Le long du dos, en travers, vers le dehors.
    axes: [Vec3; 3],
    low: [f32; 2],
    cell: [f32; 2],
    layer: f32,
    /// Vide : pas d'aile dessous.
    heights: Vec<f32>,
    sharp: Vec<f32>,
    spots: Vec<Vec3>,
}

impl Relief {
    fn read(&mut self, shape: &VeilShape, frame: &VeilFrame) {
        self.heights.clear();
        if frame.below.is_empty() {
            return;
        }
        let [x, up, ahead] = frame.axes;
        let leant = (x * shape.side + up * 0.6).normalize_or_zero();
        let high = slerp(up, leant, frame.fan);
        let along = (ahead - high * high.dot(ahead)).normalize_or_zero();
        let axes = [along, high.cross(along), high];
        self.axes = axes;
        self.layer = LAYER * shape.scale;
        self.spots.clear();
        for (n, at) in frame.below.iter().enumerate() {
            self.spots.push(seen_from(&axes, *at));
            if n % PANEL >= COLS {
                let middle = (*at + frame.below[n - COLS]) * 0.5;
                self.spots.push(seen_from(&axes, middle));
            }
        }
        let first = self.spots[0];
        let (low, high) = self
            .spots
            .iter()
            .fold((first, first), |(l, h), p| (l.min(*p), h.max(*p)));
        // Un tronçon enjambe ce qui dépasse entre ses deux bouts : le relief déborde d'autant.
        let reach = [shape.length[0] / LAST_ROW, 0.05 * shape.scale];
        self.low = [low.x - reach[0], low.y - reach[1]];
        let top = [high.x + reach[0], high.y + reach[1]];
        for d in 0..2 {
            self.cell[d] = ((top[d] - self.low[d]) / (RELIEF[d] - 1) as f32).max(0.001);
        }
        let [wide, tall] = RELIEF;
        self.sharp.clear();
        self.sharp.resize(wide * tall, f32::NEG_INFINITY);
        for spot in &self.spots {
            let i = (((spot.x - self.low[0]) / self.cell[0]) as usize).min(wide - 2);
            let j = (((spot.y - self.low[1]) / self.cell[1]) as usize).min(tall - 2);
            let n = j * wide + i;
            for corner in [n, n + 1, n + wide, n + wide + 1] {
                self.sharp[corner] = self.sharp[corner].max(spot.z);
            }
        }
        let cells = (reach[0] * 0.75 / self.cell[0]).ceil() as usize;
        for row in self.sharp.chunks_exact(wide) {
            for i in 0..wide {
                let around = &row[i.saturating_sub(cells)..=(i + cells).min(wide - 1)];
                let most = around.iter().copied().fold(f32::NEG_INFINITY, f32::max);
                self.heights.push(most);
            }
        }
    }

    /// Par-dessus l'aile du dessous.
    fn over(&self, place: Vec3) -> Vec3 {
        if self.heights.is_empty() {
            return place;
        }
        let [wide, tall] = RELIEF;
        let spot = seen_from(&self.axes, place);
        let u = (spot.x - self.low[0]) / self.cell[0];
        let v = (spot.y - self.low[1]) / self.cell[1];
        if u < 0.0 || v < 0.0 || u > (wide - 1) as f32 || v > (tall - 1) as f32 {
            return place;
        }
        let i = (u as usize).min(wide - 2);
        let j = (v as usize).min(tall - 2);
        let (fu, fv) = (u - i as f32, v - j as f32);
        let mut sum = 0.0;
        let mut whole = 0.0;
        for (k, share) in [
            (1.0 - fu) * (1.0 - fv),
            fu * (1.0 - fv),
            (1.0 - fu) * fv,
            fu * fv,
        ]
        .into_iter()
        .enumerate()
        {
            let height = self.heights[(j + k / 2) * wide + i + k % 2];
            if height > f32::NEG_INFINITY {
                sum += height * (share + 0.0001);
                whole += share + 0.0001;
            }
        }
        if whole <= 0.0 {
            return place;
        }
        let lack = sum / whole + self.layer - spot.z;
        if lack > 0.0 {
            place + self.axes[2] * lack
        } else {
            place
        }
    }
}

fn seen_from(axes: &[Vec3; 3], p: Vec3) -> Vec3 {
    Vec3::new(axes[0].dot(p), axes[1].dot(p), axes[2].dot(p))
}

// --- Petits calculs, mêmes définitions que Godot ---

fn lerp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

fn smoothstep(from: f32, to: f32, x: f32) -> f32 {
    let s = ((x - from) / (to - from)).clamp(0.0, 1.0);
    s * s * (3.0 - 2.0 * s)
}

#[inline]
fn limit(way: Vec3, most: f32) -> Vec3 {
    let long = way.length_squared();
    if long > most * most && long > 0.0 {
        way * (most / long.sqrt())
    } else {
        way
    }
}

#[inline]
fn within(place: Vec3, from: Vec3, most: f32) -> Vec3 {
    from + limit(place - from, most)
}

/// Part de `way` au-delà de `most`, nulle en deçà.
#[inline]
fn excess(way: Vec3, most: f32) -> Vec3 {
    let span = way.length();
    if span > most && span > 0.0001 {
        way * ((span - most) / span)
    } else {
        Vec3::ZERO
    }
}

fn span(row: &[Vec3]) -> f32 {
    row.windows(2).map(|w| w[0].distance(w[1])).sum()
}

fn slerp(a: Vec3, b: Vec3, t: f32) -> Vec3 {
    let axis = a.cross(b);
    let (from, to) = (a.length(), b.length());
    if from == 0.0 || to == 0.0 || axis.length_squared() == 0.0 {
        return a.lerp(b, t);
    }
    let angle = axis.length().atan2(a.dot(b));
    let turn = Quat::from_axis_angle(axis.normalize_or_zero(), angle * t);
    turn * a * (lerp(from, to, t) / from)
}
