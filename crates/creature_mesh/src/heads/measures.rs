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

#[derive(Clone, Copy)]
pub(super) struct Spec {
    /// Rayon de la nuque pour lequel ces mesures sont écrites : une nuque plus forte grossit la tête.
    pub nape: f32,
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
    /// Truffe : avancée, hauteur, rayon, largeur. Rayon nul : aucune.
    pub pad: [f32; 4],
    pub bill: Option<Bill>,
    /// Œil : avancée, puis regard vers dehors, vers le haut, vers l'avant, et taille face à un mammifère
    /// de même masse.
    pub eye: [f32; 5],
    /// Rayon du globe au plus petit, en part de la tête : une bête légère à grosse tête garde un regard.
    pub least_eye: f32,
    /// Épaisseur de l'arcade et ce qui en dépasse, en rayons de l'œil.
    pub brow: [f32; 2],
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
    skull: [0.32, 0.075, 0.225],
    skull_width: 0.9,
    flat: 1.0,
    poll: [0.1, 0.09, 0.165],
    bridge: [0.66, 0.02, 0.158],
    nose: [0.89, -0.005, 0.112],
    muzzle_width: [0.95, 1.08],
    hump: 0.0,
    jowl: [0.36, -0.12, 0.13],
    chin: [0.85, -0.148, 0.072],
    jaw_width: [1.1, 1.1],
    angle: [0.27, -0.2, 0.12, 0.06],
    cheek: [0.36, -0.09, 0.145, 0.14, 0.75],
    zygoma: [0.18, -0.01, 0.028, 0.06],
    hollows: [0.009, 0.009],
    lips: [0.035, 0.05],
    pad: [0.965, 0.045, 0.043, 1.35],
    bill: None,
    eye: [0.53, 0.72, 0.55, 0.45, 1.0],
    least_eye: 0.04,
    brow: [0.9, 0.7],
    mouth: [[0.6, -0.1], [0.955, -0.1]],
    slit: 0.013,
    nostril: [1.0, 0.04, 0.95, 0.013],
};

/// Lapin, marmotte : crâne bombé, museau court et étroit, petit nez, œil sur le côté.
pub(super) const GNAW: Spec = Spec {
    nape: 0.205,
    skull: [0.33, 0.07, 0.225],
    skull_width: 0.9,
    flat: 1.0,
    poll: [0.1, 0.09, 0.165],
    bridge: [0.64, 0.03, 0.165],
    nose: [0.9, -0.01, 0.118],
    muzzle_width: [0.8, 0.76],
    hump: 0.012,
    jowl: [0.36, -0.12, 0.13],
    chin: [0.84, -0.13, 0.066],
    jaw_width: [0.95, 0.95],
    angle: [0.27, -0.19, 0.1, 0.07],
    cheek: [0.38, -0.08, 0.12, 0.14, 0.7],
    zygoma: [0.18, -0.01, 0.028, 0.06],
    hollows: [0.009, 0.009],
    lips: [0.03, 0.042],
    pad: [0.985, 0.025, 0.028, 1.25],
    bill: None,
    eye: [0.5, 0.92, 0.45, 0.12, 1.2],
    least_eye: 0.055,
    brow: [0.75, 0.5],
    mouth: [[0.68, -0.095], [0.955, -0.1]],
    slit: 0.013,
    nostril: [1.0, 0.025, 0.7, 0.01],
};

/// Loup : museau d'une demi-tête, moitié moins haut que le crâne.
pub(super) const LONG: Spec = Spec {
    nape: 0.205,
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
    zygoma: [0.14, -0.01, 0.028, 0.05],
    hollows: [0.009, 0.008],
    lips: [0.025, 0.033],
    pad: [0.985, 0.022, 0.037, 1.3],
    bill: None,
    eye: [0.46, 0.75, 0.55, 0.36, 1.0],
    least_eye: 0.036,
    brow: [0.85, 0.65],
    mouth: [[0.47, -0.065], [0.965, -0.075]],
    slit: 0.011,
    nostril: [1.0, 0.022, 0.9, 0.012],
};

/// Cheval, gazelle : ganache au tiers arrière, haute de la moitié de la tête ; bout coupé droit.
pub(super) const TALL: Spec = Spec {
    nape: 0.205,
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
    zygoma: [0.13, 0.01, 0.022, 0.046],
    hollows: [0.008, 0.007],
    lips: [0.035, 0.045],
    pad: [0.945, -0.03, 0.085, 1.0],
    bill: None,
    eye: [0.4, 0.9, 0.5, 0.08, 1.05],
    least_eye: 0.036,
    brow: [0.85, 0.65],
    mouth: [[0.72, -0.12], [0.985, -0.14]],
    slit: 0.013,
    nostril: [0.96, 0.0, 0.95, 0.025],
};

/// Fourmilier, tatou : pas de cassure du front, le crâne file dans le tube ; œil petit, au tiers.
pub(super) const TUBE: Spec = Spec {
    nape: 0.18,
    skull: [0.2, 0.0, 0.16],
    skull_width: 0.95,
    flat: 1.0,
    poll: [0.09, 0.07, 0.16],
    bridge: [0.46, -0.002, 0.115],
    nose: [0.95, -0.025, 0.05],
    muzzle_width: [0.92, 1.0],
    hump: 0.018,
    jowl: [0.28, -0.055, 0.1],
    chin: [0.94, -0.056, 0.03],
    jaw_width: [0.9, 1.0],
    angle: [0.17, -0.115, 0.07, 0.04],
    cheek: [0.26, -0.03, 0.08, 0.085, 0.6],
    zygoma: [0.1, -0.005, 0.02, 0.04],
    hollows: [0.006, 0.0],
    lips: [0.0, 0.014],
    pad: [1.0, -0.018, 0.042, 1.15],
    bill: None,
    eye: [0.37, 0.85, 0.5, 0.15, 0.75],
    least_eye: 0.03,
    brow: [0.75, 0.5],
    mouth: [[0.8, -0.05], [1.0, -0.052]],
    slit: 0.011,
    nostril: [1.0, -0.015, 0.6, 0.01],
};

/// Émeu, échassier : crâne rond tenu par l'œil, bec bas et plat dès la moitié, narine à mi-bec.
pub(super) const BEAK: Spec = Spec {
    nape: 0.205,
    skull: [0.27, 0.05, 0.2],
    skull_width: 0.88,
    flat: 1.0,
    poll: [0.09, 0.05, 0.165],
    bridge: [0.45, 0.005, 0.135],
    nose: [0.98, -0.034, 0.035],
    muzzle_width: [0.95, 1.4],
    hump: 0.0,
    jowl: [0.27, -0.08, 0.115],
    chin: [0.46, -0.075, 0.075],
    jaw_width: [0.95, 1.0],
    angle: [0.2, -0.115, 0.075, 0.06],
    cheek: [0.28, -0.05, 0.09, 0.09, 0.6],
    zygoma: [0.13, -0.01, 0.012, 0.06],
    hollows: [0.005, 0.0],
    lips: [0.0; 2],
    pad: [0.0; 4],
    bill: Some(Bill {
        upper: [[0.47, 0.01, 0.092], [0.98, -0.02, 0.03]],
        width: [0.95, 1.5],
        ridge: 0.18,
        arch: 0.006,
        lower: [[0.47, -0.065, 0.065], [0.95, -0.054, 0.033]],
        lower_width: 1.25,
        hook: NO_KNOB,
    }),
    eye: [0.37, 0.9, 0.4, 0.15, 1.5],
    least_eye: 0.045,
    brow: [0.9, 0.4],
    mouth: [[0.38, -0.05], [0.98, -0.043]],
    slit: 0.009,
    nostril: [0.72, 0.015, 1.2, 0.008],
};

/// Aigle, grand oiseau coureur carnassier : même crâne, bec haut, pointe qui retombe.
pub(super) const RAPTOR: Spec = Spec {
    nape: 0.205,
    skull: [0.27, 0.05, 0.2],
    skull_width: 0.92,
    flat: 1.0,
    poll: [0.09, 0.05, 0.165],
    bridge: [0.45, 0.03, 0.155],
    nose: [0.9, -0.005, 0.095],
    muzzle_width: [0.95, 0.6],
    hump: 0.0,
    jowl: [0.28, -0.085, 0.125],
    chin: [0.46, -0.09, 0.085],
    jaw_width: [0.95, 1.0],
    angle: [0.2, -0.125, 0.085, 0.065],
    cheek: [0.29, -0.05, 0.1, 0.1, 0.65],
    zygoma: [0.13, -0.01, 0.014, 0.065],
    hollows: [0.006, 0.0],
    lips: [0.0; 2],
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
    least_eye: 0.045,
    brow: [1.05, 0.6],
    mouth: [[0.38, -0.075], [0.87, -0.085]],
    slit: 0.011,
    nostril: [0.73, 0.045, 1.2, 0.008],
};

/// Tortue : tête presque aussi haute que longue, bec court et tranchant, œil en avant.
pub(super) const STUB: Spec = Spec {
    nape: 0.37,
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
    least_eye: 0.04,
    brow: [0.8, 0.5],
    mouth: [[0.48, -0.125], [0.87, -0.14]],
    slit: 0.016,
    nostril: [0.85, 0.055, 1.2, 0.009],
};

/// Tapir : le crâne seul ; sa lèvre se prolonge dans les deux maillons.
pub(super) const TRUNK: Spec = Spec {
    nape: 0.37,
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
    pad: [0.0; 4],
    bill: None,
    eye: [0.44, 0.9, 0.45, 0.15, 1.0],
    least_eye: 0.036,
    brow: [1.05, 0.55],
    mouth: [[0.68, -0.14], [0.98, -0.155]],
    slit: 0.018,
    nostril: [1.0, 0.0, 0.5, 0.02],
};

/// Condylure : un cône de taupe, puis un disque charnu d'où sortent les rayons.
pub(super) const STAR: Spec = Spec {
    nape: 0.36,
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
    pad: [0.0; 4],
    bill: None,
    eye: [0.42, 0.85, 0.5, 0.2, 0.75],
    least_eye: 0.03,
    brow: [0.7, 0.4],
    mouth: [[0.9, -0.03], [1.0, -0.03]],
    slit: 0.0,
    nostril: [1.0, 0.0, 0.5, 0.0],
};

/// Salamandre géante : une pelle deux fois plus large que haute, sans cou ni joue ; la bouche, fermée, fait
/// tout le tour.
pub(super) const GAPE: Spec = Spec {
    nape: 0.55,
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
    pad: [0.0; 4],
    bill: None,
    eye: [0.66, 0.6, 0.85, 0.2, 0.7],
    least_eye: 0.03,
    brow: [0.0; 2],
    mouth: [[0.6, -0.12], [1.15, -0.12]],
    slit: 0.03,
    nostril: [0.98, 0.02, 0.3, 0.02],
};
