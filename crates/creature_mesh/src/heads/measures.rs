//! Les mesures des têtes, famille par famille, en parts de la longueur de la tête.
//!
//! Avancée depuis la nuque, hauteur au-dessus de l'axe, écart au plan médian. Sources :
//! `docs/references/anatomie-mammiferes.md` § 5, photos de crânes et de têtes regardées sur Wikimedia
//! Commons (loup, puma, ours, cheval, tapir, varan, aigle, émeu).

/// Une boule du profil : avancée, hauteur, rayon.
pub(super) type Knob = [f32; 3];

pub(super) const NO_KNOB: Knob = [0.0; 3];

/// Un bec : une gaine de corne posée sur la face, qui s'arrête net.
#[derive(Clone, Copy)]
pub(super) struct Bill {
    /// Racine et bout de la mandibule du haut, leurs largeurs, puis l'arête du dessus.
    pub upper: [Knob; 2],
    pub width: [f32; 2],
    pub ridge: f32,
    /// Courbure du dessus, vers le haut.
    pub arch: f32,
    pub lower: [Knob; 2],
    pub lower_width: f32,
    /// La pointe qui retombe devant la mandibule du bas. Rayon nul : aucune.
    pub hook: Knob,
}

/// Ce qui finit le museau, au-delà de sa boule.
#[derive(Clone, Copy)]
pub(super) enum Tip {
    /// La boule seule, ou la truffe étroite d'un chasseur.
    Round,
    /// Les lèvres larges et carrées d'un brouteur d'herbe : un bourrelet en travers, et son écart au plan médian.
    Square(Knob, f32),
    /// La lèvre pointue d'un mangeur de feuilles, de sa racine à sa pointe.
    Point(Knob, Knob),
    /// Le bout plat d'un fouisseur : le disque, sa largeur, où il est coupé.
    Disc(Knob, f32, f32),
}

impl Tip {
    /// Le même, plus bas : il suit la chute du nez.
    pub fn fallen(mut self, fall: f32) -> Self {
        match &mut self {
            Self::Round => {}
            Self::Square(at, _) | Self::Disc(at, ..) => at[1] -= fall,
            Self::Point(root, end) => {
                root[1] -= fall;
                end[1] -= fall;
            }
        }
        self
    }
}

#[derive(Clone, Copy)]
pub(super) struct Spec {
    /// Rayon de la nuque pour lequel ces mesures sont écrites : une nuque plus forte grossit la tête.
    pub nape: f32,
    /// L'ampleur : ce qui grossit ou affine toute la tête par rapport à la nuque.
    pub bulk: f32,
    /// La longueur de la tête, en longueurs de son os : elle le couvre toujours.
    pub reach: f32,
    pub skull: Knob,
    pub skull_width: f32,
    /// Ce qui aplatit toute la tête : 1 pour un crâne ordinaire.
    pub flat: f32,
    /// Le haut du crâne, en arrière, qui surplombe l'encolure.
    pub poll: Knob,
    /// Racine et bout du museau, et leurs largeurs en part de leur hauteur.
    pub bridge: Knob,
    pub nose: Knob,
    pub muzzle_width: [f32; 2],
    /// Chanfrein bombé, ou creux s'il est négatif.
    pub hump: f32,
    /// Fond de la mâchoire et menton.
    pub jowl: Knob,
    pub chin: Knob,
    pub jaw_width: [f32; 2],
    /// L'angle de la mâchoire, sous l'oreille et en arrière de l'œil : avancée, hauteur, écart, rayon.
    pub angle: [f32; 4],
    /// Le muscle de la joue : avancée, hauteur, écart, rayon, puis son épaisseur. Plat chez un brouteur.
    pub cheek: [f32; 5],
    /// Pommette : l'articulation de la mâchoire où elle finit (avancée, hauteur), de combien elle s'écarte du
    /// crâne, rayon.
    pub zygoma: [f32; 4],
    /// Creux de la tempe, et creux de la joue devant le muscle.
    pub hollows: [f32; 2],
    /// La lèvre du haut, qui déborde : rayon à la commissure et au bout. Nul : pas de lèvre.
    pub lips: [f32; 2],
    pub tip: Tip,
    /// Truffe : avancée, hauteur, rayon, largeur. Rayon nul : aucune.
    pub pad: [f32; 4],
    pub bill: Option<Bill>,
    /// Œil : avancée, puis regard vers dehors, vers le haut, vers l'avant, et taille face à un mammifère
    /// de même masse.
    pub eye: [f32; 5],
    /// Ce que le type ajoute au regard écrit dans la recette, en radians : positif, l'œil descend.
    pub gaze: f32,
    /// Rayon du globe au plus petit, en part de la tête : une bête légère à grosse tête garde un regard.
    pub least_eye: f32,
    /// Épaisseur de l'arcade et ce qui en dépasse, en rayons de l'œil.
    pub brow: [f32; 2],
    /// L'orbite, en rayons de l'œil : sa profondeur, puis celle du larmier qui la prolonge vers l'avant et le bas.
    /// Un chasseur a l'œil plus enfoncé qu'une proie.
    pub socket: [f32; 2],
    /// Commissure et lèvre du bout : avancée, hauteur.
    pub mouth: [[f32; 2]; 2],
    /// Demi-hauteur de la fente à la lèvre.
    pub slit: f32,
    /// Naseau : avancée, hauteur, tour vers le côté en radians, rayon.
    pub nostril: [f32; 4],
}

/// Puma : la hauteur vaut 0,65 de la longueur, l'œil est au milieu, le menton est sous le nez.
pub(super) const SHORT: Spec = Spec {
    nape: 0.205,
    bulk: 1.05,
    reach: 1.0,
    skull: [0.32, 0.075, 0.225],
    skull_width: 0.9,
    flat: 1.0,
    poll: [0.1, 0.09, 0.165],
    bridge: [0.66, 0.02, 0.158],
    nose: [0.89, -0.005, 0.104],
    muzzle_width: [0.95, 1.08],
    hump: 0.0,
    jowl: [0.36, -0.12, 0.13],
    chin: [0.84, -0.138, 0.064],
    jaw_width: [1.1, 1.1],
    angle: [0.27, -0.2, 0.12, 0.06],
    cheek: [0.36, -0.09, 0.145, 0.14, 0.75],
    zygoma: [0.18, -0.01, 0.028, 0.06],
    hollows: [0.009, 0.009],
    lips: [0.035, 0.05],
    tip: Tip::Round,
    pad: [0.965, 0.045, 0.043, 1.35],
    bill: None,
    eye: [0.53, 0.72, 0.55, 0.45, 1.0],
    gaze: 0.0,
    least_eye: 0.05,
    brow: [0.9, 0.88],
    socket: [0.46, 0.14],
    mouth: [[0.54, -0.095], [0.955, -0.1]],
    slit: 0.013,
    nostril: [1.0, 0.04, 0.95, 0.013],
};

/// Lapin, marmotte : crâne bombé, museau court et étroit, petit nez, œil sur le côté.
pub(super) const GNAW: Spec = Spec {
    nape: 0.205,
    bulk: 1.2,
    reach: 1.0,
    skull: [0.36, 0.06, 0.225],
    skull_width: 0.9,
    flat: 1.0,
    poll: [0.1, 0.09, 0.165],
    bridge: [0.66, 0.035, 0.185],
    nose: [0.87, -0.005, 0.14],
    muzzle_width: [0.8, 0.76],
    hump: 0.03,
    jowl: [0.36, -0.12, 0.13],
    chin: [0.84, -0.13, 0.066],
    jaw_width: [0.95, 0.95],
    angle: [0.27, -0.19, 0.1, 0.07],
    cheek: [0.38, -0.08, 0.12, 0.14, 0.7],
    zygoma: [0.18, -0.01, 0.032, 0.06],
    hollows: [0.009, 0.009],
    lips: [0.03, 0.042],
    tip: Tip::Round,
    pad: [0.985, 0.025, 0.028, 1.25],
    bill: None,
    eye: [0.5, 0.92, 0.45, 0.12, 1.2],
    gaze: 0.0,
    least_eye: 0.07,
    brow: [0.75, 0.52],
    socket: [0.3, 0.1],
    mouth: [[0.66, -0.094], [0.955, -0.1]],
    slit: 0.013,
    nostril: [1.0, 0.025, 0.7, 0.01],
};

/// Loup : museau d'une demi-tête, moitié moins haut que le crâne.
pub(super) const LONG: Spec = Spec {
    nape: 0.205,
    bulk: 1.05,
    reach: 1.12,
    skull: [0.27, 0.07, 0.19],
    skull_width: 0.88,
    flat: 1.0,
    poll: [0.07, 0.1, 0.135],
    bridge: [0.56, 0.0, 0.11],
    nose: [0.92, -0.015, 0.076],
    muzzle_width: [0.88, 0.95],
    hump: -0.004,
    jowl: [0.34, -0.09, 0.105],
    chin: [0.9, -0.1, 0.045],
    jaw_width: [0.85, 0.95],
    angle: [0.22, -0.165, 0.095, 0.048],
    cheek: [0.32, -0.065, 0.11, 0.105, 0.7],
    zygoma: [0.14, -0.01, 0.037, 0.05],
    hollows: [0.009, 0.008],
    lips: [0.025, 0.033],
    tip: Tip::Round,
    pad: [0.985, 0.022, 0.037, 1.3],
    bill: None,
    eye: [0.46, 0.79, 0.45, 0.36, 1.0],
    gaze: 0.0,
    least_eye: 0.046,
    brow: [0.56, 0.62],
    socket: [0.46, 0.12],
    mouth: [[0.47, -0.065], [0.965, -0.075]],
    slit: 0.011,
    nostril: [1.0, 0.022, 0.9, 0.012],
};

/// Cheval, gazelle : ganache au tiers arrière, haute de la moitié de la tête ; bout coupé droit.
pub(super) const TALL: Spec = Spec {
    nape: 0.205,
    bulk: 1.2,
    reach: 1.25,
    skull: [0.24, 0.055, 0.192],
    skull_width: 0.82,
    flat: 1.0,
    poll: [0.06, 0.09, 0.135],
    bridge: [0.53, 0.01, 0.168],
    nose: [0.87, -0.045, 0.138],
    muzzle_width: [0.64, 0.8],
    hump: 0.012,
    jowl: [0.31, -0.135, 0.175],
    chin: [0.88, -0.165, 0.074],
    jaw_width: [0.55, 1.0],
    angle: [0.22, -0.2, 0.05, 0.075],
    cheek: [0.31, -0.115, 0.08, 0.175, 0.6],
    zygoma: [0.13, 0.0, 0.033, 0.056],
    hollows: [0.005, 0.006],
    lips: [0.035, 0.045],
    tip: Tip::Square([0.93, -0.085, 0.072], 0.055),
    pad: [0.945, -0.03, 0.085, 1.0],
    bill: None,
    eye: [0.4, 0.9, 0.5, 0.08, 1.05],
    gaze: 0.0,
    least_eye: 0.05,
    brow: [0.85, 0.69],
    socket: [0.32, 0.14],
    mouth: [[0.66, -0.116], [0.985, -0.14]],
    slit: 0.013,
    nostril: [0.96, 0.0, 0.95, 0.025],
};

/// Fourmilier, tatou : pas de cassure du front, le crâne file dans le tube ; œil petit, au tiers.
pub(super) const TUBE: Spec = Spec {
    nape: 0.18,
    bulk: 1.0,
    reach: 1.6,
    skull: [0.2, 0.0, 0.16],
    skull_width: 0.95,
    flat: 1.0,
    poll: [0.09, 0.07, 0.16],
    bridge: [0.47, 0.01, 0.124],
    nose: [0.95, -0.025, 0.05],
    muzzle_width: [0.92, 1.0],
    hump: 0.04,
    jowl: [0.28, -0.058, 0.102],
    chin: [0.94, -0.056, 0.03],
    jaw_width: [0.9, 1.0],
    angle: [0.17, -0.115, 0.07, 0.04],
    cheek: [0.26, -0.03, 0.08, 0.085, 0.6],
    zygoma: [0.1, -0.005, 0.02, 0.04],
    hollows: [0.006, 0.0],
    lips: [0.0, 0.014],
    tip: Tip::Round,
    pad: [1.0, -0.018, 0.042, 1.15],
    bill: None,
    eye: [0.37, 0.95, 0.27, 0.15, 0.75],
    gaze: 0.1,
    least_eye: 0.04,
    brow: [0.4, 0.5],
    socket: [0.5, 0.06],
    mouth: [[0.8, -0.05], [1.0, -0.052]],
    slit: 0.011,
    nostril: [1.0, -0.015, 0.6, 0.01],
};

/// Émeu, échassier : crâne rond tenu par l'œil, bec bas et plat dès la moitié, narine à mi-bec.
pub(super) const BEAK: Spec = Spec {
    nape: 0.205,
    bulk: 0.88,
    reach: 1.0,
    skull: [0.3, 0.04, 0.19],
    skull_width: 0.88,
    flat: 1.0,
    poll: [0.12, 0.06, 0.165],
    bridge: [0.48, 0.0, 0.125],
    nose: [0.98, -0.034, 0.035],
    muzzle_width: [0.95, 1.4],
    hump: 0.0,
    jowl: [0.3, -0.04, 0.095],
    chin: [0.57, -0.05, 0.062],
    jaw_width: [0.95, 1.0],
    angle: [0.21, -0.085, 0.075, 0.04],
    cheek: [0.31, -0.035, 0.09, 0.07, 0.6],
    zygoma: [0.15, -0.01, 0.01, 0.04],
    hollows: [0.005, 0.0],
    lips: [0.0; 2],
    tip: Tip::Round,
    pad: [0.0; 4],
    bill: Some(Bill {
        upper: [[0.5, 0.0, 0.078], [0.98, -0.02, 0.026]],
        width: [0.95, 1.5],
        ridge: 0.18,
        arch: 0.006,
        lower: [[0.5, -0.06, 0.05], [0.95, -0.054, 0.033]],
        lower_width: 1.25,
        hook: NO_KNOB,
    }),
    eye: [0.4, 0.9, 0.4, 0.15, 1.6],
    gaze: 0.0,
    least_eye: 0.055,
    brow: [0.9, 0.4],
    socket: [0.3, 0.0],
    mouth: [[0.4, -0.05], [0.98, -0.043]],
    slit: 0.009,
    nostril: [0.73, 0.005, 1.2, 0.013],
};

/// Aigle, grand oiseau coureur carnassier : même crâne, bec haut, pointe qui retombe.
pub(super) const RAPTOR: Spec = Spec {
    nape: 0.205,
    bulk: 1.0,
    reach: 1.0,
    skull: [0.27, 0.05, 0.2],
    skull_width: 0.92,
    flat: 1.0,
    poll: [0.09, 0.05, 0.165],
    bridge: [0.45, 0.03, 0.155],
    nose: [0.9, -0.005, 0.095],
    muzzle_width: [0.95, 0.6],
    hump: 0.0,
    jowl: [0.28, -0.05, 0.105],
    chin: [0.46, -0.05, 0.07],
    jaw_width: [0.95, 1.0],
    angle: [0.18, -0.09, 0.085, 0.042],
    cheek: [0.29, -0.042, 0.1, 0.078, 0.65],
    zygoma: [0.13, -0.01, 0.012, 0.045],
    hollows: [0.006, 0.0],
    lips: [0.0; 2],
    tip: Tip::Round,
    pad: [0.0; 4],
    bill: Some(Bill {
        upper: [[0.48, 0.03, 0.125], [0.9, 0.0, 0.085]],
        width: [0.74, 0.5],
        ridge: 0.16,
        arch: 0.02,
        lower: [[0.48, -0.095, 0.08], [0.88, -0.108, 0.042]],
        lower_width: 1.0,
        hook: [1.0, -0.15, 0.022],
    }),
    eye: [0.38, 0.9, 0.4, 0.2, 1.5],
    gaze: 0.0,
    least_eye: 0.055,
    brow: [1.05, 0.63],
    socket: [0.38, 0.0],
    mouth: [[0.38, -0.075], [0.87, -0.085]],
    slit: 0.011,
    nostril: [0.73, 0.045, 1.2, 0.013],
};

/// Tortue : tête presque aussi haute que longue, bec court et tranchant, œil en avant.
pub(super) const STUB: Spec = Spec {
    nape: 0.37,
    bulk: 1.0,
    reach: 1.0,
    skull: [0.34, 0.04, 0.31],
    skull_width: 0.95,
    flat: 1.0,
    poll: [0.1, 0.02, 0.32],
    bridge: [0.52, 0.05, 0.225],
    nose: [0.88, -0.01, 0.14],
    muzzle_width: [0.95, 0.75],
    hump: 0.0,
    jowl: [0.36, -0.14, 0.2],
    chin: [0.54, -0.15, 0.145],
    jaw_width: [1.05, 0.95],
    angle: [0.25, -0.24, 0.17, 0.08],
    cheek: [0.38, -0.09, 0.2, 0.16, 0.65],
    zygoma: [0.17, 0.0, 0.028, 0.075],
    hollows: [0.008, 0.0],
    lips: [0.0; 2],
    tip: Tip::Round,
    pad: [0.0; 4],
    bill: Some(Bill {
        upper: [[0.64, 0.035, 0.165], [0.88, 0.0, 0.125]],
        width: [0.86, 0.6],
        ridge: 0.14,
        arch: 0.02,
        lower: [[0.62, -0.14, 0.1], [0.87, -0.18, 0.055]],
        lower_width: 1.05,
        hook: [1.03, -0.18, 0.026],
    }),
    eye: [0.5, 0.85, 0.45, 0.25, 0.95],
    gaze: 0.0,
    least_eye: 0.04,
    brow: [0.8, 0.5],
    socket: [0.3, 0.0],
    mouth: [[0.48, -0.125], [0.87, -0.14]],
    slit: 0.016,
    nostril: [0.85, 0.055, 1.2, 0.013],
};

/// Tapir : le crâne seul ; sa lèvre se prolonge dans les deux maillons.
pub(super) const TRUNK: Spec = Spec {
    nape: 0.37,
    bulk: 1.0,
    reach: 1.0,
    skull: [0.33, 0.1, 0.3],
    skull_width: 0.88,
    flat: 1.0,
    poll: [0.08, 0.11, 0.25],
    // Le bout suit le premier maillon : voir `Head::snout`.
    bridge: [0.7, 0.07, 0.225],
    nose: [1.0, 0.0, 0.19],
    muzzle_width: [0.78, 0.95],
    hump: 0.0,
    jowl: [0.4, -0.2, 0.2],
    chin: [1.02, -0.2, 0.09],
    jaw_width: [0.75, 0.9],
    angle: [0.27, -0.26, 0.1, 0.13],
    cheek: [0.38, -0.13, 0.15, 0.2, 0.55],
    zygoma: [0.16, 0.02, 0.028, 0.085],
    hollows: [0.009, 0.007],
    lips: [0.0, 0.0],
    tip: Tip::Round,
    pad: [0.0; 4],
    bill: None,
    eye: [0.44, 0.9, 0.45, 0.15, 1.0],
    gaze: 0.0,
    least_eye: 0.045,
    brow: [1.05, 0.55],
    socket: [0.32, 0.12],
    mouth: [[0.68, -0.14], [0.98, -0.155]],
    slit: 0.018,
    nostril: [1.0, 0.0, 0.5, 0.02],
};

/// Condylure : un cône de taupe, puis un disque charnu d'où sortent les rayons.
pub(super) const STAR: Spec = Spec {
    nape: 0.36,
    bulk: 1.0,
    reach: 1.0,
    skull: [0.3, 0.05, 0.32],
    skull_width: 0.92,
    flat: 1.0,
    poll: [0.08, 0.06, 0.28],
    bridge: [0.66, -0.01, 0.19],
    nose: [0.9, -0.03, 0.15],
    muzzle_width: [0.95, 1.05],
    hump: -0.01,
    jowl: [0.38, -0.12, 0.19],
    chin: [0.84, -0.12, 0.09],
    jaw_width: [0.95, 1.0],
    angle: [0.24, -0.23, 0.14, 0.07],
    cheek: [0.36, -0.09, 0.18, 0.16, 0.6],
    zygoma: [0.17, 0.0, 0.025, 0.065],
    hollows: [0.008, 0.0],
    lips: [0.0; 2],
    tip: Tip::Round,
    pad: [0.0; 4],
    bill: None,
    eye: [0.42, 0.85, 0.5, 0.2, 0.75],
    gaze: 0.0,
    least_eye: 0.03,
    brow: [0.7, 0.4],
    socket: [0.3, 0.0],
    mouth: [[0.9, -0.03], [1.0, -0.03]],
    slit: 0.0,
    nostril: [1.0, 0.0, 0.5, 0.0],
};

/// Salamandre géante : une pelle deux fois plus large que haute, sans cou ni joue ; la bouche, fermée, fait
/// tout le tour.
pub(super) const GAPE: Spec = Spec {
    nape: 0.55,
    bulk: 1.0,
    reach: 1.0,
    skull: [0.42, 0.0, 0.44],
    skull_width: 1.35,
    flat: 0.55,
    poll: NO_KNOB,
    bridge: [0.75, -0.03, 0.35],
    nose: [0.95, -0.06, 0.24],
    muzzle_width: [1.55, 1.9],
    hump: 0.0,
    jowl: [0.38, -0.08, 0.38],
    chin: [0.95, -0.13, 0.2],
    jaw_width: [1.45, 2.0],
    angle: [0.0; 4],
    cheek: [0.4, -0.05, 0.36, 0.15, 0.62],
    zygoma: [0.0; 4],
    hollows: [0.0; 2],
    lips: [0.0; 2],
    tip: Tip::Round,
    pad: [0.0; 4],
    bill: None,
    eye: [0.66, 0.6, 0.85, 0.2, 0.7],
    gaze: 0.0,
    least_eye: 0.03,
    brow: [0.0; 2],
    socket: [0.3, 0.0],
    mouth: [[0.6, -0.12], [1.15, -0.12]],
    slit: 0.03,
    nostril: [0.98, 0.02, 0.3, 0.02],
};

/// Têtes hautes. Le type va tout d'une pièce : des réglages tirés un à un se moyennent, et six bêtes ont la
/// même tête. Le premier est le cheval de trait, long, droit, à ganache profonde.
pub(super) const TALLS: [Spec; 6] = [
    TALL,
    // Cheval arabe : museau affiné en coin, chanfrein à peine creux, œil haut.
    Spec {
        tip: Tip::Square([0.955, -0.062, 0.042], 0.045),
        brow: [0.55, 0.58],
        bulk: 1.05,
        reach: 1.3,
        lips: [0.025, 0.03],
        nostril: [0.97, -0.02, 0.95, 0.02],
        skull: [0.26, 0.05, 0.19],
        bridge: [0.56, -0.01, 0.13],
        nose: [0.9, -0.01, 0.128],
        hump: 0.0,
        jowl: [0.31, -0.106, 0.16],
        chin: [0.85, -0.135, 0.072],
        cheek: [0.31, -0.1, 0.085, 0.165, 0.6],
        gaze: -0.12,
        pad: [0.975, -0.035, 0.05, 1.0],
        mouth: [[0.62, -0.096], [0.965, -0.1]],
        ..TALL
    },
    // Bélier : gros chanfrein busqué d'un seul arc, front effacé, bout tombant.
    Spec {
        hollows: [0.0, 0.004],
        tip: Tip::Square([0.93, -0.12, 0.07], 0.05),
        bulk: 1.28,
        reach: 1.0,
        skull: [0.25, 0.045, 0.195],
        bridge: [0.52, 0.06, 0.19],
        nose: [0.88, -0.065, 0.15],
        hump: 0.045,
        jowl: [0.31, -0.13, 0.145],
        chin: [0.84, -0.198, 0.07],
        jaw_width: [0.6, 0.95],
        angle: [0.2, -0.19, 0.055, 0.065],
        cheek: [0.3, -0.1, 0.085, 0.15, 0.6],
        pad: [0.93, -0.075, 0.08, 1.0],
        eye: [0.38, 0.9, 0.5, 0.05, 1.0],
        gaze: -0.12,
        mouth: [[0.65, -0.161], [0.975, -0.18]],
        nostril: [0.95, -0.05, 0.95, 0.022],
        ..TALL
    },
    // Élan : museau deux fois plus long que le crâne, haut et carré au bout, œil loin en arrière.
    Spec {
        least_eye: 0.06,
        tip: Tip::Point([0.92, -0.045, 0.12], [1.03, -0.108, 0.042]),
        lips: [0.028, 0.034],
        bulk: 1.1,
        reach: 1.4,
        skull: [0.21, 0.03, 0.182],
        poll: [0.05, 0.06, 0.13],
        bridge: [0.48, -0.01, 0.135],
        nose: [0.86, -0.015, 0.165],
        muzzle_width: [0.68, 0.72],
        hump: 0.012,
        jowl: [0.27, -0.1, 0.13],
        chin: [0.85, -0.172, 0.07],
        angle: [0.17, -0.165, 0.05, 0.065],
        cheek: [0.26, -0.085, 0.08, 0.14, 0.6],
        pad: [0.93, -0.02, 0.125, 0.95],
        eye: [0.32, 0.9, 0.5, 0.05, 1.2],
        mouth: [[0.61, -0.124], [0.975, -0.15]],
        nostril: [0.96, 0.0, 0.95, 0.03],
        ..TALL
    },
    // Gazelle : museau court et fin, grand œil, crâne rond, mâchoire légère.
    Spec {
        tip: Tip::Point([0.93, -0.045, 0.06], [1.02, -0.07, 0.026]),
        bulk: 0.98,
        reach: 1.0,
        skull: [0.3, 0.08, 0.21],
        bridge: [0.6, -0.01, 0.115],
        brow: [0.5, 0.42],
        nose: [0.93, -0.05, 0.072],
        muzzle_width: [0.7, 0.85],
        hump: 0.0,
        jowl: [0.34, -0.08, 0.125],
        chin: [0.9, -0.12, 0.045],
        jaw_width: [0.65, 1.0],
        angle: [0.25, -0.16, 0.06, 0.06],
        cheek: [0.34, -0.075, 0.09, 0.145, 0.62],
        zygoma: [0.15, 0.0, 0.035, 0.046],
        lips: [0.025, 0.032],
        pad: [0.97, -0.045, 0.055, 1.05],
        eye: [0.42, 0.9, 0.5, 0.1, 1.2],
        mouth: [[0.67, -0.081], [0.985, -0.095]],
        nostril: [0.97, -0.03, 0.95, 0.016],
        ..TALL
    },
    // Bœuf : front large et plat, museau court, haut et carré, œil à mi-hauteur.
    Spec {
        hollows: [0.003, 0.004],
        tip: Tip::Square([0.935, -0.06, 0.09], 0.095),
        bulk: 1.45,
        reach: 1.0,
        zygoma: [0.16, -0.05, 0.05, 0.06],
        skull: [0.27, 0.05, 0.205],
        skull_width: 0.92,
        poll: [0.09, 0.1, 0.15],
        bridge: [0.55, 0.045, 0.19],
        nose: [0.85, 0.0, 0.17],
        muzzle_width: [0.85, 1.0],
        hump: 0.0,
        jowl: [0.33, -0.12, 0.165],
        chin: [0.85, -0.165, 0.09],
        jaw_width: [0.7, 1.1],
        angle: [0.23, -0.195, 0.075, 0.07],
        cheek: [0.33, -0.1, 0.11, 0.165, 0.6],
        pad: [0.94, 0.005, 0.105, 1.15],
        eye: [0.43, 0.95, 0.3, 0.12, 0.95],
        gaze: 0.2,
        mouth: [[0.67, -0.124], [0.985, -0.135]],
        nostril: [0.96, 0.03, 0.85, 0.026],
        ..TALL
    },
];

/// Têtes courtes d'un carné. La première est le puma.
pub(super) const SHORTS: [Spec; 4] = [
    // Puma : face courte, crâne rond, œil aux deux tiers.
    Spec {
        skull: [0.42, 0.06, 0.24],
        poll: [0.14, 0.08, 0.18],
        bridge: [0.74, 0.02, 0.175],
        nose: [0.9, -0.01, 0.13],
        jowl: [0.46, -0.12, 0.14],
        chin: [0.86, -0.14, 0.08],
        angle: [0.33, -0.2, 0.12, 0.065],
        cheek: [0.46, -0.08, 0.14, 0.14, 0.75],
        zygoma: [0.24, -0.01, 0.036, 0.06],
        eye: [0.62, 0.72, 0.55, 0.45, 1.1],
        mouth: [[0.66, -0.1], [0.965, -0.1]],
        bulk: 1.1,
        ..SHORT
    },
    // Ours : crâne large, cassure du front, museau long et droit, petit œil.
    Spec {
        bulk: 1.3,
        reach: 1.3,
        skull: [0.31, 0.085, 0.225],
        skull_width: 1.0,
        bridge: [0.6, -0.02, 0.128],
        nose: [0.91, -0.03, 0.095],
        muzzle_width: [0.95, 0.95],
        jowl: [0.35, -0.11, 0.14],
        chin: [0.86, -0.13, 0.053],
        eye: [0.48, 0.72, 0.55, 0.45, 0.8],
        mouth: [[0.49, -0.088], [0.965, -0.1]],
        nostril: [1.0, 0.01, 0.95, 0.019],
        pad: [0.975, 0.01, 0.042, 1.35],
        ..SHORT
    },
    // Hyène : crête haute en arrière, mâchoire profonde, museau épais et tronqué.
    Spec {
        bulk: 1.42,
        reach: 1.0,
        hollows: [0.004, 0.0],
        skull: [0.3, 0.085, 0.215],
        poll: [0.11, 0.125, 0.18],
        bridge: [0.65, 0.01, 0.17],
        nose: [0.88, -0.01, 0.135],
        muzzle_width: [1.05, 1.1],
        jowl: [0.4, -0.13, 0.15],
        chin: [0.85, -0.16, 0.085],
        angle: [0.27, -0.215, 0.11, 0.07],
        cheek: [0.36, -0.09, 0.135, 0.15, 0.75],
        mouth: [[0.54, -0.108], [0.955, -0.11]],
        ..SHORT
    },
    // Blaireau : crâne plat et large, museau court, bout plat de fouisseur, œil en avant.
    Spec {
        socket: [0.58, 0.14],
        brow: [0.5, 0.58],
        pad: [0.0; 4],
        tip: Tip::Disc([0.985, 0.01, 0.085], 1.2, 1.03),
        lips: [0.022, 0.028],
        bulk: 1.0,
        reach: 1.0,
        skull: [0.33, 0.025, 0.19],
        skull_width: 1.18,
        poll: [0.1, 0.045, 0.165],
        bridge: [0.66, 0.016, 0.16],
        nose: [0.89, -0.008, 0.112],
        muzzle_width: [1.15, 1.2],
        jowl: [0.36, -0.08, 0.115],
        chin: [0.83, -0.09, 0.05],
        angle: [0.27, -0.145, 0.13, 0.055],
        cheek: [0.36, -0.05, 0.16, 0.11, 0.8],
        eye: [0.56, 0.78, 0.45, 0.45, 0.85],
        mouth: [[0.57, -0.073], [0.955, -0.08]],
        nostril: [1.0, 0.012, 0.4, 0.029],
        ..SHORT
    },
];

/// Têtes courtes d'un brouteur. La première est le lapin.
pub(super) const GNAWS: [Spec; 3] = [
    GNAW,
    // Castor, marmotte : museau haut et émoussé, joues pleines, petit œil.
    Spec {
        bulk: 1.45,
        reach: 1.0,
        hollows: [0.004, 0.0],
        skull: [0.32, 0.055, 0.21],
        skull_width: 1.0,
        bridge: [0.62, 0.035, 0.18],
        nose: [0.87, 0.0, 0.142],
        muzzle_width: [0.92, 0.9],
        hump: 0.0,
        jowl: [0.37, -0.115, 0.14],
        chin: [0.83, -0.155, 0.085],
        cheek: [0.37, -0.09, 0.145, 0.16, 0.75],
        pad: [0.975, 0.045, 0.032, 1.3],
        eye: [0.5, 0.92, 0.45, 0.12, 0.9],
        least_eye: 0.045,
        mouth: [[0.66, -0.104], [0.955, -0.11]],
        nostril: [1.0, 0.045, 0.7, 0.01],
        ..GNAW
    },
    // Gerbille : crâne rond, museau pointu et tombant, grand œil.
    Spec {
        poll: [0.15, 0.09, 0.18],
        cheek: [0.46, -0.07, 0.12, 0.13, 0.7],
        zygoma: [0.25, -0.01, 0.034, 0.06],
        bulk: 1.0,
        reach: 1.15,
        skull: [0.44, 0.075, 0.235],
        bridge: [0.72, -0.01, 0.145],
        nose: [0.94, -0.045, 0.07],
        muzzle_width: [0.88, 0.9],
        hump: 0.0,
        jowl: [0.44, -0.1, 0.125],
        chin: [0.87, -0.115, 0.045],
        angle: [0.33, -0.165, 0.1, 0.06],
        lips: [0.024, 0.03],
        pad: [0.995, -0.03, 0.026, 1.2],
        eye: [0.61, 0.92, 0.45, 0.15, 1.5],
        least_eye: 0.065,
        mouth: [[0.75, -0.089], [0.965, -0.095]],
        nostril: [1.0, -0.025, 0.7, 0.01],
        ..GNAW
    },
];

/// Longs museaux. Le premier est le loup.
pub(super) const LONGS: [Spec; 4] = [
    LONG,
    // Lévrier : tout en longueur, plat, étroit, sans cassure du front.
    Spec {
        mouth: [[0.465, -0.062], [0.965, -0.068]],
        zygoma: [0.14, -0.01, 0.037, 0.038],
        gaze: 0.15,
        brow: [0.6, 0.66],
        bulk: 0.95,
        reach: 1.45,
        skull: [0.25, 0.035, 0.165],
        poll: [0.07, 0.075, 0.125],
        bridge: [0.55, 0.02, 0.11],
        nose: [0.93, -0.015, 0.075],
        hump: 0.012,
        jowl: [0.25, -0.06, 0.089],
        chin: [0.9, -0.074, 0.034],
        angle: [0.21, -0.108, 0.085, 0.04],
        cheek: [0.3, -0.045, 0.1, 0.085, 0.7],
        lips: [0.008, 0.01],
        eye: [0.43, 0.8, 0.55, 0.3, 1.0],
        ..LONG
    },
    // Renard : front haut, cassure franche, museau fin et court.
    Spec {
        bulk: 1.5,
        reach: 1.0,
        skull: [0.29, 0.09, 0.19],
        bridge: [0.54, -0.008, 0.106],
        nose: [0.93, -0.03, 0.062],
        hump: 0.0,
        lips: [0.022, 0.029],
        chin: [0.89, -0.095, 0.046],
        pad: [0.99, -0.005, 0.03, 1.25],
        eye: [0.5, 0.75, 0.55, 0.36, 1.2],
        mouth: [[0.5, -0.069], [0.965, -0.078]],
        nostril: [1.0, -0.003, 0.9, 0.01],
        ..LONG
    },
    // Varan : crâne bas et large, museau épais jusqu'au bout, œil haut.
    Spec {
        lips: [0.018, 0.022],
        bulk: 1.75,
        reach: 1.15,
        hollows: [0.015, 0.004],
        skull: [0.28, 0.03, 0.168],
        skull_width: 0.86,
        poll: [0.09, 0.055, 0.145],
        bridge: [0.58, 0.02, 0.135],
        nose: [0.9, -0.004, 0.084],
        muzzle_width: [1.05, 0.92],
        jowl: [0.34, -0.085, 0.115],
        chin: [0.85, -0.103, 0.044],
        angle: [0.22, -0.155, 0.11, 0.05],
        eye: [0.5, 0.8, 0.6, 0.25, 0.9],
        gaze: -0.1,
        pad: [0.99, 0.0, 0.03, 1.0],
        mouth: [[0.47, -0.075], [0.965, -0.085]],
        nostril: [0.97, 0.03, 1.15, 0.012],
        ..LONG
    },
];

/// Roussette : le renard des corps de départ. Crâne rond sans dôme, front et chanfrein d'un seul trait, grand œil
/// tourné vers l'avant, museau qui se resserre devant lui, joue sous l'œil et pas plus large que le crâne.
/// Proportions lues sur des photos de *Pteropus poliocephalus* vivants (Wikimedia Commons, IMG0525 à IMG0528).
/// Hors de [`LONGS`] : la faune tire son renard dans la famille, celui-ci ne vient que d'une recette.
pub(super) const FLYING_FOX: Spec = Spec {
    bulk: 1.12,
    reach: 1.0,
    skull: [0.34, 0.045, 0.178],
    skull_width: 1.3,
    poll: [0.15, 0.04, 0.155],
    bridge: [0.6, 0.0, 0.105],
    nose: [0.93, -0.014, 0.062],
    muzzle_width: [1.05, 1.3],
    hump: 0.0,
    jowl: [0.38, -0.06, 0.09],
    chin: [0.82, -0.075, 0.03],
    jaw_width: [0.95, 1.2],
    angle: [0.27, -0.1, 0.075, 0.042],
    cheek: [0.42, -0.055, 0.075, 0.085, 0.7],
    zygoma: [0.2, -0.01, 0.004, 0.038],
    hollows: [0.0, 0.004],
    lips: [0.024, 0.022],
    pad: [0.985, 0.012, 0.036, 1.5],
    eye: [0.5, 0.68, 0.36, 0.95, 1.2],
    // Aucune arcade : l'œil affleure, et rien ne gonfle quand il grandit.
    brow: [0.0, 0.0],
    socket: [0.0, 0.0],
    // Le coin est devant l'œil sur ces photos ; un renard l'a dessous.
    mouth: [[0.6, -0.044], [0.965, -0.068]],
    nostril: [1.0, 0.012, 0.6, 0.008],
    ..LONG
};

/// Museaux en tube. Le premier est le tamanoir.
pub(super) const TUBES: [Spec; 3] = [
    TUBE,
    // Tatou : crâne court et rond, cassure du front, tube droit.
    Spec {
        bulk: 1.95,
        reach: 1.0,
        skull: [0.22, 0.035, 0.175],
        poll: [0.09, 0.08, 0.155],
        bridge: [0.47, -0.035, 0.095],
        nose: [0.95, -0.025, 0.052],
        hump: 0.0,
        eye: [0.4, 0.85, 0.5, 0.15, 0.85],
        ..TUBE
    },
    // Échidné, oryctérope : museau épais et busqué, qui plonge.
    Spec {
        bulk: 1.95,
        reach: 1.35,
        skull: [0.2, 0.01, 0.16],
        bridge: [0.46, 0.015, 0.128],
        nose: [0.94, -0.035, 0.068],
        hump: 0.045,
        chin: [0.93, -0.075, 0.035],
        mouth: [[0.8, -0.068], [1.0, -0.07]],
        nostril: [1.0, -0.025, 0.6, 0.012],
        ..TUBE
    },
];

/// Becs d'oiseaux paisibles. Le premier est l'émeu.
pub(super) const BEAKS: [Spec; 3] = [
    BEAK,
    // Marabout : crâne bas, bec énorme à la base, en coin, une fois et demie plus long.
    Spec {
        gaze: 0.25,
        brow: [0.55, 0.3],
        eye: [0.35, 0.9, 0.4, 0.15, 1.3],
        bridge: [0.44, 0.02, 0.15],
        jowl: [0.27, -0.04, 0.095],
        chin: [0.46, -0.03, 0.06],
        cheek: [0.28, -0.035, 0.09, 0.07, 0.6],
        angle: [0.18, -0.085, 0.075, 0.04],
        zygoma: [0.13, -0.01, 0.01, 0.04],
        nostril: [0.68, 0.03, 1.2, 0.013],
        bulk: 1.65,
        reach: 1.5,
        skull: [0.25, 0.035, 0.175],
        poll: [0.09, 0.03, 0.155],
        bill: Some(Bill {
            upper: [[0.46, 0.02, 0.15], [0.98, -0.022, 0.032]],
            width: [0.75, 1.0],
            ridge: 0.2,
            arch: 0.0,
            lower: [[0.46, -0.075, 0.09], [0.95, -0.06, 0.03]],
            lower_width: 0.95,
            hook: NO_KNOB,
        }),
        mouth: [[0.38, -0.055], [0.98, -0.045]],
        ..BEAK
    },
    // Oie : crâne rond et haut, très en avant ; bec court, large et plat.
    Spec {
        jowl: [0.49, -0.045, 0.1],
        chin: [0.7, -0.05, 0.066],
        cheek: [0.5, -0.035, 0.095, 0.072, 0.6],
        angle: [0.38, -0.09, 0.08, 0.042],
        zygoma: [0.3, -0.01, 0.01, 0.04],
        mouth: [[0.63, -0.055], [0.98, -0.05]],
        nostril: [0.84, 0.01, 1.2, 0.013],
        bulk: 1.25,
        reach: 1.0,
        skull: [0.5, 0.06, 0.22],
        poll: [0.18, 0.07, 0.18],
        bridge: [0.68, 0.02, 0.155],
        bill: Some(Bill {
            upper: [[0.7, 0.0, 0.1], [0.96, -0.02, 0.064]],
            width: [1.0, 1.9],
            ridge: 0.1,
            arch: -0.012,
            lower: [[0.7, -0.07, 0.062], [0.93, -0.075, 0.042]],
            lower_width: 1.6,
            hook: NO_KNOB,
        }),
        eye: [0.6, 0.9, 0.4, 0.15, 1.3],
        ..BEAK
    },
];

/// Becs crochus. Le premier est l'aigle.
pub(super) const RAPTORS: [Spec; 3] = [
    RAPTOR,
    // Vautour : crâne bas et long, bec long et mince avant son crochet.
    Spec {
        socket: [0.5, 0.0],
        least_eye: 0.065,
        gaze: 0.3,
        bulk: 1.05,
        reach: 1.35,
        skull: [0.26, 0.03, 0.178],
        poll: [0.08, 0.03, 0.15],
        bridge: [0.44, 0.015, 0.135],
        bill: Some(Bill {
            upper: [[0.46, 0.015, 0.105], [0.91, 0.0, 0.08]],
            width: [0.8, 0.6],
            ridge: 0.14,
            arch: -0.012,
            lower: [[0.46, -0.085, 0.07], [0.88, -0.095, 0.036]],
            lower_width: 1.0,
            hook: [1.0, -0.13, 0.022],
        }),
        jowl: [0.28, -0.038, 0.095],
        cheek: [0.29, -0.035, 0.095, 0.07, 0.65],
        angle: [0.18, -0.085, 0.08, 0.04],
        brow: [0.9, 0.64],
        mouth: [[0.36, -0.07], [0.87, -0.078]],
        nostril: [0.72, 0.01, 1.2, 0.013],
        ..RAPTOR
    },
    // Oiseau-terreur : bec énorme, haut et bombé, crâne petit derrière lui.
    Spec {
        bulk: 1.5,
        reach: 1.15,
        skull: [0.25, 0.045, 0.185],
        bridge: [0.44, 0.045, 0.165],
        bill: Some(Bill {
            upper: [[0.47, 0.05, 0.158], [0.89, 0.005, 0.11]],
            width: [0.78, 0.62],
            ridge: 0.16,
            arch: 0.035,
            lower: [[0.47, -0.115, 0.09], [0.87, -0.13, 0.048]],
            lower_width: 0.9,
            hook: [1.0, -0.185, 0.024],
        }),
        mouth: [[0.36, -0.09], [0.87, -0.105]],
        nostril: [0.72, 0.07, 1.2, 0.013],
        ..RAPTOR
    },
];
