//! Gènes de chair du format 2 : os, articulation, muscles, voile, griffes, cuirasse, organe.
//!
//! Aucun de ces gènes ne dit « sait voler » : [`crate::capabilities`] le déduit.

use crate::recipe::SegmentKind;

/// Amplitude maximale d'une articulation, en degrés.
pub const MAX_ANGLE: u8 = 180;
/// Largeur maximale d'une voile, en mm.
pub const MAX_VEIL_WIDTH: u16 = 4000;
/// Nombre maximal de griffes au bout d'un segment.
pub const MAX_CLAWS: u8 = 8;

/// Déclare une énumération de gènes et ses codes binaires, figés par le format. Pour ajouter une
/// valeur, prendre un code neuf ; ne jamais réutiliser un ancien code.
macro_rules! gene_enum {
    ($(#[$doc:meta])* $name:ident { $($(#[$vdoc:meta])* $variant:ident = $code:literal),+ $(,)? }) => {
        $(#[$doc])*
        #[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
        #[repr(u8)]
        pub enum $name { $($(#[$vdoc])* $variant = $code),+ }

        impl $name {
            pub const ALL: &'static [Self] = &[$(Self::$variant),+];

            pub fn code(self) -> u8 {
                self as u8
            }

            pub fn from_code(code: u8) -> Option<Self> {
                Self::ALL.iter().copied().find(|v| v.code() == code)
            }
        }
    };
}
pub(crate) use gene_enum;

gene_enum!(
    /// Articulation entre un segment et son parent.
    Joint {
        /// Rotule : hanche, épaule, vertèbre.
        Ball = 0,
        /// Charnière : coude, genou.
        Hinge = 1,
        /// Pivot : torsion seule.
        Pivot = 2,
        /// Soudée : ses muscles sont sans effet et ne comptent pas.
        Fused = 3,
    }
);

gene_enum!(
    /// Pose du pied, sur les segments d'extrémité.
    Foot {
        Plantigrade = 0,
        Digitigrade = 1,
        Unguligrade = 2,
    }
);

gene_enum!(
    VeilKind {
        /// Peau tendue : aile ou membrane de planeur.
        Membrane = 1,
        Plumage = 2,
        /// Palmure entre les doigts.
        Web = 3,
        /// Nageoire raide.
        Fin = 4,
    }
);

gene_enum!(
    /// Organes spéciaux. Ceux qui n'entrent encore dans aucune formule pèsent déjà.
    OrganKind {
        /// Sac à gaz : allège.
        GasSac = 1,
        /// Pelotes adhésives.
        Pads = 2,
        Gills = 3,
        /// Poche musculaire à réaction.
        JetPouch = 4,
        Lantern = 5,
        WindSail = 6,
        PlasticGut = 7,
        ElectricFlank = 8,
    }
);

/// Groupe musculaire d'une articulation. Il est logé dans le segment **parent**, comme le mollet
/// qui bouge le pied : le torse porte les muscles des épaules et des hanches.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Muscle {
    /// Section, en 255es de celle du segment qui le loge.
    pub bulk: u8,
    /// Bras de levier : 0 = 5 % de la longueur de l'os (vitesse), 255 = 30 % (force).
    pub lever: u8,
    /// Part de fibres rapides : puissance de pointe contre endurance.
    pub fast: u8,
    /// Part élastique : amplification du saut.
    pub tendon: u8,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Veil {
    pub kind: VeilKind,
    /// Largeur (corde) au début et au bout du segment, en mm.
    pub width_start: u16,
    pub width_end: u16,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Claws {
    pub count: u8,
    pub length_mm: u8,
    pub width_mm: u8,
    /// Courbure en degrés : 0 = droite (pelle), 120 et plus = crochet.
    pub curve: u8,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Organ {
    pub kind: OrganKind,
    /// Part du volume du segment, en 255es.
    pub size: u8,
}

/// Chair d'un segment. `joint`, `push` et `pull` décrivent la liaison avec le parent et sont
/// sans effet sur la racine.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Tissue {
    /// Rayon de l'os, en 255es du rayon du segment.
    pub bone: u8,
    pub joint: Joint,
    /// Amplitudes en degrés.
    pub flexion: u8,
    pub extension: u8,
    pub foot: Foot,
    /// Groupe qui pousse : appui, saut, battement vers le bas, coup de rame ou de griffe.
    pub push: Muscle,
    /// Groupe qui ramène et qui serre.
    pub pull: Muscle,
    pub veil: Option<Veil>,
    pub claws: Option<Claws>,
    /// Épaisseur de cuirasse en mm, posée par-dessus l'enveloppe.
    pub armor_mm: u8,
    pub organ: Option<Organ>,
}

impl Tissue {
    /// Chair moyenne : ce que reçoit une recette de format 1. Figée, sinon les anciennes
    /// créatures changeraient de capacités.
    pub const fn default_for(kind: SegmentKind) -> Self {
        const fn group(bulk: u8) -> Muscle {
            Muscle {
                bulk,
                lever: 51,
                fast: 128,
                tendon: 64,
            }
        }
        let (joint, flexion, push, pull) = match kind {
            SegmentKind::Axis => (Joint::Ball, 30, 15, 15),
            SegmentKind::Limb => (Joint::Hinge, 108, 26, 15),
        };
        Self {
            bone: 64,
            joint,
            flexion,
            extension: 20,
            foot: Foot::Plantigrade,
            push: group(push),
            pull: group(pull),
            veil: None,
            claws: None,
            armor_mm: 0,
            organ: None,
        }
    }

    pub(crate) fn is_valid(&self) -> bool {
        let veil = |v: Veil| v.width_start.max(v.width_end) <= MAX_VEIL_WIDTH;
        let claws = |c: Claws| {
            (1..=MAX_CLAWS).contains(&c.count)
                && c.length_mm > 0
                && c.width_mm > 0
                && c.curve <= MAX_ANGLE
        };
        self.flexion <= MAX_ANGLE
            && self.extension <= MAX_ANGLE
            && self.veil.is_none_or(veil)
            && self.claws.is_none_or(claws)
    }
}
