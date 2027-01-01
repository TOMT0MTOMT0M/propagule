//! Les bâtis de la faune : des squelettes lus sur des animaux réels, de profil.
//!
//! Un bâti se décrit comme dans [`crate::mammals`], par la place de ses articulations. L'unité est
//! libre : le plus fort rayon du tronc sert de mesure ([`super::frame`]). Un membre se décrit à part,
//! en millièmes de la hauteur de sa hanche ou de son épaule : le même sert à plusieurs bâtis.
//! Devant, l'omoplate descend en avant, l'humérus revient en arrière, l'avant-bras est presque
//! vertical. Derrière, le fémur va vers l'avant, le tibia vers l'arrière.
//!
//! Aucun n'est la copie d'un animal : [`super::frame::Frame::vary`] écarte chaque espèce de son
//! bâti. Photos et proportions lues : `docs/systemes/creatures-faune.md`.

use super::niche::{
    Life, ASH, COLD, DESERT, DIGS_UP, DRY, FORAGES, FOREST, GRASS, GRAZES, HUNTS, ICE, JUNGLE,
    MAQUIS, MARSH, NIBBLES, NOWHERE, OPEN, SAVANNA, SHORE, TAIGA, TUNDRA, WATER, WET, WOODS,
};
use super::{HunterKind, Posture, Stature, Trunk};
use crate::fronts::Front;
use crate::species::Cover;
use creature_core::tissue::Foot;

/// Un point de l'axe du corps dans le plan médian : hauteur, avancée, rayon.
pub(crate) type Knot = (i32, i32, i32);
/// Une articulation : écart en dehors de la hanche, hauteur, avancée depuis l'attache ; puis rayons
/// de l'os qui y mène. En millièmes de la hauteur de la hanche.
pub(crate) type Joining = ([i32; 3], (i32, i32));
/// Hanche, genou, talon, doigts, bout du pied. Une patte d'arthropode : hanche, genou au-dessus du dos,
/// bas du tibia, pointe.
pub(crate) type Limb = [Joining];
/// Un renflement de chaque flanc : place sur l'axe en millièmes, portée, montée en millièmes, rayon à la
/// base et au bout ; en % du rayon du corps à cet endroit.
pub(crate) type Flank = (i32, i32, i32, i32, i32);

/// Ce qu'un corps ni mammifère ni oiseau porte en plus de ses pattes.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Kit {
    /// Les pièces buccales de la famille.
    Mouth,
    /// Deux antennes coudées.
    Antennae,
    /// Bras terminés par une pince ; longueur, en % du tronc.
    Pincers(i32),
    /// Des joues qui font une tête en pelle.
    Jowls,
    /// Bras ravisseurs : bras et avant-bras repliés l'un contre l'autre ; longueur,
    /// en % du tronc.
    Sickles(i32),
}

/// Une paire de pattes.
pub(crate) struct Stance {
    /// Avancée du point de la colonne d'où elle part.
    pub at: i32,
    /// Hauteur de la hanche ou de l'épaule, et son écart au plan médian.
    pub hip: i32,
    pub out: i32,
    /// Épaisseur des os, en % de celle du membre.
    pub thick: i32,
    pub limb: &'static Limb,
    /// Avancée gagnée par millier d'écart : des pattes en éventail.
    pub splay: i32,
}

const fn on(at: i32, (hip, out): (i32, i32), thick: i32, limb: &'static Limb) -> Stance {
    Stance {
        at,
        hip,
        out,
        thick,
        limb,
        splay: 0,
    }
}

/// Régimes, milieux attendus, milieux exclus, vitesses ordinaires, masses en grammes.
const fn life(
    fare: [u32; 3],
    (home, never): (u16, u16),
    pace: (u8, u8),
    mass_g: (u64, u64),
) -> Life {
    Life {
        fare,
        home,
        never,
        pace,
        mass_g,
    }
}

pub(crate) struct Breed {
    pub name: &'static str,
    /// Admis au tirage des espèces ([`super::niche::offered`]). Faux : seul
    /// [`crate::species::species_of`] le bâtit, ou [`hunting`] pour ceux de l'Affût.
    ///
    /// Le rouvrir se fait par ce mot, mais change presque toutes les bêtes du niveau −1 : il faut alors
    /// monter [`crate::species::SPECIES_VERSION`] et, dans `tests/species.rs`, refaire l'empreinte et
    /// retirer le nom de `CLOSED`.
    pub drawn: bool,
    pub stature: Stature,
    /// Régimes, milieux, allure et masses, lus sur ses animaux ([`super::niche`]).
    pub life: Life,
    /// De la croupe à la base du cou.
    pub spine: &'static [Knot],
    /// De la base du cou à la nuque. Vide : la tête tient au corps.
    pub neck: &'static [Knot],
    /// Rayon du crâne, et pente de la tête en millièmes.
    pub skull: i32,
    pub droop: i32,
    /// Bouts des vertèbres de la queue ; vide : aucune.
    pub tail: &'static [Knot],
    /// De l'arrière vers l'avant.
    pub legs: &'static [Stance],
    /// Petits bras qui ne portent pas, sur le poitrail.
    pub arms: bool,
    pub foot: Foot,
    pub posture: Posture,
    /// Largeur des flancs d'une dalle ou d'un joug, en % de l'ordinaire.
    pub wide: i32,
    /// Ce qui élargit un corps plat : remplace les flancs du tronc.
    pub flanks: &'static [Flank],
    pub kit: &'static [Kit],
    /// Longueur de la tête, en % de celle que l'avant demande.
    pub face: i32,
    /// Conformations du tronc qui vont à ce bâti.
    pub trunks: &'static [Trunk],
    /// Têtes d'un mangeur de plantes, d'un mangeur de chair, puis avants plus rares.
    pub plant: &'static [Front],
    pub flesh: &'static [Front],
    pub odd: &'static [Front],
    /// Matières que porte l'animal lu, la plus ordinaire d'abord. Le milieu choisit parmi elles.
    pub covers: &'static [Cover],
}

/// Poil : antilope, cerf, félin, canidé, ours, loutre, fouisseurs, sauteurs (`docs/references/plans-de-corps`
/// pour les animaux repères, `anatomie-mammiferes` § 7, `pieces-de-surface` § 4). Ras au chaud, dense au froid.
const HAIR: &[Cover] = &[Cover::Down];
/// Oiseaux : plume (`pieces-de-surface` § 4). Le duvet est la matière la plus proche que l'on sache peindre.
const FEATHER: &[Cover] = &[Cover::Down];
/// Poil clairsemé sur une peau épaisse : tapir, oryctérope. [E]
const THIN_HAIR: &[Cover] = &[Cover::Down, Cover::Leather];
/// Rhinocéros : peau nue, en poil au seul froid, comme le rhinocéros laineux (`anatomie-mammiferes` § 7).
const WOOLLY: &[Cover] = &[Cover::Leather, Cover::Down];
/// Hippopotame : peau nue partout (`robes-et-raccords`, photo de l'hippopotame).
const BARE_HIDE: &[Cover] = &[Cover::Leather];
/// Varan (`pieces-de-surface` § 5).
const SCALE: &[Cover] = &[Cover::Scales];
/// Bipède en balance : écailles ; duvet au froid et là où le milieu n'a pas d'écailles, comme une autruche
/// en savane. [E]
const SCALE_OR_DOWN: &[Cover] = &[Cover::Scales, Cover::Down];
/// Tatou et tortue, toujours cuirassés (`tatou-et-tortue`) ; arthropodes, cuticule (`robes-et-raccords` § 4).
const PLATE: &[Cover] = &[Cover::Plates];
/// Crocodile : écussons, ou écailles (`pieces-de-surface` § 5). Jamais de poil (spec 023, règle 16).
const SCUTE: &[Cover] = &[Cover::Plates, Cover::Scales];
/// Salamandre géante : peau nue et humide, partout (`pieces-de-surface` § 5, `anatomie-aquatique` § 6).
const MUCUS: &[Cover] = &[Cover::Slick];
/// Triton, crapaud : la même, lisse ou à verrues.
const MUCUS_OR_WARTS: &[Cover] = &[Cover::Slick, Cover::Warts];

/// Gazelle : un pied (tarse et métatarse) de 1,3 fémur, le jarret aux deux cinquièmes de la hanche. Un cerf a le pied
/// plus court, 1,13 à 1,20 fémur : tous nos sabots légers prennent celui de la gazelle, par choix.
/// Mesuré : métatarse seul de 0,78 à 1,14 fémur chez les cerfs et les antilopes, plus 0,2 pour le tarse
/// (spec 045, règle 1). Genou ouvert à 115° debout (décision 326), pour toutes les masses, par choix :
/// les fiches estiment 110° vers 1 kg, puis 125° (`anatomie-mammiferes` § 2) ou 135° (`plans-de-corps`) vers 50 kg. Le
/// jarret s'ouvre de 127 à 133°. La patte arrière y perd 5 % de longueur ;
/// la moyenne des quatre, celle que lit le jeu, moins de 3 %, et la bête un peu de vitesse.
const HOOF_HIND: &Limb = &[
    ([0, 1_000, 19], (125, 125)),
    ([8, 711, 146], (120, 74)),
    ([-18, 440, -91], (72, 31)),
    ([-22, 32, -50], (31, 29)),
    ([-20, 25, 37], (31, 22)),
];
/// Bison, buffle : cuisse longue, jarret plus bas, pied court et plus fort, de 0,85 fémur. Mesuré : 0,57 à
/// 0,81 sans le tarse.
const HEAVY_HOOF_HIND: &Limb = &[
    ([0, 1_000, 19], (125, 125)),
    ([8, 650, 209], (122, 78)),
    ([-18, 370, -91], (76, 37)),
    ([-22, 34, -50], (36, 34)),
    ([-20, 26, 40], (36, 26)),
];
/// La patte à sabot d'avant la spec 045, un pied de 1,65 fémur. La Coureuse de la rive seule la garde : ses
/// corps sont dans des parties et ne changent pas.
const SHORE_HOOF_HIND: &Limb = &[
    ([0, 1_000, 19], (125, 125)),
    ([8, 772, 194], (120, 74)),
    ([-18, 506, -88], (72, 31)),
    ([-22, 32, -50], (31, 29)),
    ([-20, 25, 37], (31, 22)),
];
/// Avant-bras de 1,1 humérus : 0,98 à 1,16 chez un daguet et un dik-dik (`docs/references/bornes-des-vertebres`).
const HOOF_FORE: &Limb = &[
    ([0, 1_000, 195], (124, 110)),
    ([8, 792, -12], (106, 64)),
    ([-14, 469, 0], (60, 34)),
    ([-18, 35, 8], (33, 31)),
    ([-16, 27, 101], (33, 23)),
];
/// Les deux pattes avant d'avant cette mesure, coude trop haut : les chasseurs de la rive les gardent.
const SHORE_HOOF_FORE: &Limb = &[
    ([0, 1_000, 157], (120, 104)),
    ([8, 853, 11], (92, 60)),
    ([-14, 469, 3], (58, 33)),
    ([-18, 35, 8], (33, 31)),
    ([-16, 27, 101], (33, 23)),
];
const SHORE_PAW_FORE: &Limb = &[
    ([0, 1_000, 150], (122, 106)),
    ([10, 780, 0], (108, 72)),
    ([-15, 235, 12], (70, 42)),
    ([-20, 52, 40], (45, 44)),
    ([-15, 38, 160], (50, 34)),
];
/// Chien, chat, hyène : sur les doigts, le talon au quart de la hauteur.
const PAW_HIND: &Limb = &[
    ([0, 1_000, 20], (130, 125)),
    ([10, 640, 200], (134, 86)),
    ([-15, 285, -120], (80, 38)),
    ([-20, 48, -62], (40, 40)),
    ([-15, 36, 70], (46, 32)),
];
/// Avant-bras de la longueur de l'humérus, comme chez le loup et les hyènes : le bras est pris dans l'épaule.
const PAW_FORE: &Limb = &[
    ([0, 1_000, 200], (126, 114)),
    ([10, 654, -25], (124, 76)),
    ([-15, 235, 0], (72, 42)),
    ([-20, 52, 36], (45, 44)),
    ([-15, 38, 156], (50, 34)),
];
/// Rhinocéros : cuisse large, pied court et rond.
const PILLAR_HIND: &Limb = &[
    ([0, 1_000, 64], (222, 214)),
    ([20, 581, 290], (208, 150)),
    ([-15, 305, 130], (150, 108)),
    ([-18, 110, 160], (106, 106)),
    ([-12, 94, 270], (108, 92)),
];
/// Tapir, sanglier : un sabot sous un pied court, de 0,51 fémur. Mesuré chez le tapir : 0,31 sans le tarse.
const SWINE_HIND: &Limb = &[
    ([0, 1_000, 64], (222, 214)),
    ([20, 590, 280], (204, 142)),
    ([-15, 330, 116], (142, 88)),
    ([-18, 98, 176], (86, 80)),
    ([-12, 84, 280], (84, 70)),
];
const PILLAR_FORE: &Limb = &[
    ([0, 1_000, 290], (250, 225)),
    ([8, 648, 51], (214, 156)),
    ([-24, 288, 74], (152, 122)),
    ([-27, 120, 74], (116, 116)),
    ([-22, 102, 200], (118, 102)),
];
/// Blaireau, ours : la plante posée, l'avant-bras fort.
const DIG_HIND: &Limb = &[
    ([0, 1_000, 40], (190, 185)),
    ([20, 560, 270], (196, 134)),
    ([-10, 160, 0], (132, 84)),
    ([0, 82, 160], (84, 80)),
    ([10, 62, 310], (80, 56)),
];
/// Avant-bras de 0,86 humérus : 0,76 à 0,93 chez l'ours, le blaireau et le wombat.
const DIG_FORE: &Limb = &[
    ([0, 1_000, 200], (198, 190)),
    ([20, 590, -50], (212, 150)),
    ([-15, 190, 40], (150, 108)),
    ([-5, 95, 110], (104, 96)),
    ([5, 72, 290], (98, 62)),
];
/// Lièvre, agouti : très plié, long métatarse, prêt à la détente.
const SPRING_HIND: &Limb = &[
    ([0, 1_000, 40], (190, 185)),
    ([15, 575, 400], (192, 112)),
    ([-5, 265, -170], (104, 46)),
    ([-5, 45, 40], (48, 42)),
    ([0, 34, 190], (44, 28)),
];
/// Oiseau coureur : le fémur presque couché, le genou contre le ventre, le talon très haut.
const BIRD: &Limb = &[
    ([0, 1_000, 0], (190, 180)),
    ([20, 830, 280], (142, 112)),
    ([-20, 450, -60], (106, 44)),
    ([-40, 38, 110], (46, 40)),
    ([-30, 28, 330], (42, 24)),
];
/// Dromæosaure : cuisse longue, jambe de 1,1 fémur, pied court. Mesuré chez Deinonychus et le vélociraptor.
const RAPTOR: &Limb = &[
    ([0, 1_000, 0], (190, 180)),
    ([20, 650, 330], (156, 116)),
    ([-20, 270, -31], (106, 48)),
    ([-40, 38, 31], (50, 42)),
    ([-30, 28, 250], (44, 24)),
];
/// Marcheur sur deux pattes, entre le pangolin (jambe de 0,85 fémur) et le kangourou à face courte (plus de
/// 1,2) : un compromis, pas une mesure. [E]
const STRIDE: &Limb = &[
    ([0, 1_000, 0], (190, 180)),
    ([20, 690, 330], (150, 114)),
    ([-20, 300, -80], (106, 52)),
    ([-40, 38, 54], (56, 48)),
    ([-30, 28, 270], (50, 28)),
];
/// Sauteur : cuisse courte, jambe longue, pied immense.
const HOP: &Limb = &[
    ([0, 1_000, 20], (240, 230)),
    ([20, 640, 420], (218, 132)),
    ([-10, 150, -260], (124, 58)),
    ([-10, 50, 150], (60, 52)),
    ([0, 36, 400], (52, 30)),
];
/// Varan : fémur et humérus presque à l'horizontale, jambe et avant-bras qui retombent.
const CRAWL_HIND: &Limb = &[
    ([0, 1_000, 0], (250, 240)),
    ([620, 960, 330], (250, 170)),
    ([640, 260, -60], (165, 108)),
    ([720, 92, 160], (100, 92)),
    ([880, 70, 460], (90, 46)),
];
const CRAWL_FORE: &Limb = &[
    ([0, 1_000, 40], (230, 215)),
    ([560, 960, -330], (215, 150)),
    ([640, 240, 20], (150, 102)),
    ([740, 90, 170], (96, 90)),
    ([920, 70, 420], (88, 46)),
];
/// Salamandre : la jambe de 0,6 fémur, la hanche basse dans le flanc. Mesuré chez la salamandre tachetée et
/// *Eryops*.
const NEWT_HIND: &Limb = &[
    ([0, 1_000, 0], (330, 316)),
    ([980, 960, 500], (330, 226)),
    ([1_010, 330, 330], (220, 146)),
    ([1_180, 110, 650], (136, 125)),
    ([1_400, 84, 1_050], (122, 63)),
];
const NEWT_FORE: &Limb = &[
    ([0, 1_000, 50], (314, 293)),
    ([780, 960, -440], (293, 204)),
    ([830, 330, -20], (204, 139)),
    ([1_000, 110, 190], (131, 122)),
    ([1_240, 84, 520], (120, 63)),
];
/// Scorpion : la patte monte, passe le genou au-dessus du dos et redescend loin du corps, sur une pointe
/// courte : la pose a besoin d'un pied, si petit soit-il.
const CLAMBER: &Limb = &[
    ([0, 1_000, 0], (160, 160)),
    ([760, 1_430, 0], (176, 140)),
    ([1_420, 130, 0], (136, 62)),
    ([1_660, 70, 0], (60, 40)),
];
/// Sa première patte, courte, derrière les pinces.
const CLAMBER_SHORT: &Limb = &[
    ([0, 1_000, 0], (150, 150)),
    ([560, 1_300, 0], (160, 126)),
    ([1_020, 130, 0], (120, 60)),
    ([1_220, 70, 0], (58, 40)),
];
/// Araignée : quatre fois plus large que haute, le genou bien au-dessus du dos.
const SPIDER: &Limb = &[
    ([0, 1_000, 0], (170, 170)),
    ([900, 1_900, 0], (176, 134)),
    ([2_060, 150, 0], (130, 66)),
    ([2_380, 80, 0], (62, 46)),
];
/// Sa troisième patte, la plus courte, sous le corps.
const SPIDER_SHORT: &Limb = &[
    ([0, 1_000, 0], (160, 160)),
    ([700, 1_640, 0], (168, 128)),
    ([1_380, 150, 0], (124, 64)),
    ([1_640, 80, 0], (60, 46)),
];
/// Coléoptère, fourmi : le fémur monte en oblique, le tibia retombe, le tarse s'allonge au sol.
const INSECT: &Limb = &[
    ([0, 1_000, 0], (134, 134)),
    ([700, 1_330, 0], (166, 120)),
    ([1_220, 130, 0], (116, 64)),
    ([1_560, 70, 0], (60, 40)),
];
/// Scarabée : courte et forte, la cuisse renflée.
const STOUT: &Limb = &[
    ([0, 1_000, 0], (150, 150)),
    ([640, 1_200, 0], (214, 156)),
    ([1_030, 130, 0], (150, 92)),
    ([1_260, 70, 0], (72, 46)),
];
/// Scolopendre, cloporte : courte, en arc, tout en dehors du corps.
const MANY: &Limb = &[
    ([0, 1_000, 0], (230, 220)),
    ([860, 1_220, 0], (220, 160)),
    ([1_560, 170, 0], (150, 90)),
    ([1_820, 110, 0], (86, 60)),
];
/// Tortue : une colonne courte, le coude et le genou dehors.
const STUMP_HIND: &Limb = &[
    ([0, 1_000, 0], (280, 270)),
    ([260, 640, 160], (280, 230)),
    ([300, 200, -40], (236, 200)),
    ([310, 120, 60], (190, 184)),
    ([320, 96, 260], (180, 120)),
];
const STUMP_FORE: &Limb = &[
    ([0, 1_000, 60], (280, 270)),
    ([330, 660, 60], (280, 230)),
    ([380, 200, 120], (236, 190)),
    ([380, 120, 200], (186, 180)),
    ([370, 96, 400], (180, 116)),
];

/// Masse la plus forte d'un corps articulé, en grammes : *Arthropleura*, le plus gros arthropode terrestre
/// connu, fossile (`docs/references/plans-de-corps.md`, « Masse des arthropodes »).
pub(crate) const MOST_JOINTED_G: u64 = 50_000;

use Front::{
    Bare, Broad, Dome, Gnaw, Shield, Short, Siphon, Snout, Stalks, Star, Taper, Turret, Wedge,
};
use Posture::{Arched, Low, Pillar, Zigzag};
use Stature::{
    Armoured, Biped, Crown, Digger, Hexapod, Hopper, Hump, Long, Massive, Myriapod, Rump, Runner,
    Sprawled, Squat, Tall, Wader, Winged, Withers,
};
use Trunk::{Arch as Bent, Barrel, Drop, Keel, Slab, Yoke};

const SCUT: &[Knot] = &[(820, -480, 28), (755, -520, 22), (690, -535, 12)];

impl Breed {
    /// Une patte d'arthropode finit par deux crochets : ni sabot, ni doigts.
    pub(crate) fn is_pointed(&self) -> bool {
        matches!(self.stature, Crown | Hexapod | Myriapod)
    }

    /// Masses, en grammes, d'un corps articulé. Elles ne suivent pas le joueur : la mue, le souffle et la
    /// cuticule bornent un arthropode, quelle que soit la taille de ses voisins. `None` : tout autre bâti,
    /// dont la masse est aussi celle de son niveau.
    pub(crate) fn mass_g(&self) -> Option<(u64, u64)> {
        self.is_pointed().then_some(self.life.mass_g)
    }

    /// Cuirasse en plus, en millièmes du rayon du corps : le test du tatou, la carapace de la tortue, la
    /// cuticule d'un arthropode.
    pub(crate) fn shell_pm(&self) -> u32 {
        if self.stature == Myriapod {
            // Plus, et une scolopendre sur trois ne tient plus sur ses petites pattes.
            30
        } else if self.stature == Armoured || self.name == "tortoise" || self.is_pointed() {
            55
        } else {
            0
        }
    }
}

pub(super) const BREEDS: &[Breed] = &[
    // Coureurs : lévrier, guépard, antilope.
    Breed {
        name: "courser",
        drawn: true,
        stature: Runner,
        // Dorcas 15 à 20 kg, springbok 27 à 42, impala 40 à 65.
        life: life(
            GRAZES,
            (OPEN | DESERT | TUNDRA, ICE | JUNGLE | WATER),
            (34, 63),
            (7_500, 130_000),
        ),
        spine: &[
            // Une gazelle : dos droit, ventre rentré, encolure fine et haute.
            (850, -420, 78),
            (858, -250, 106),
            (850, -20, 110),
            (818, 200, 146),
            (848, 372, 108),
        ],
        neck: &[(958, 462, 76), (1_105, 542, 53), (1_230, 602, 47)],
        skull: 55,
        droop: -420,
        tail: SCUT,
        legs: &[
            on(-360, (800, 98), 100, HOOF_HIND),
            on(300, (750, 92), 100, HOOF_FORE),
        ],
        arms: false,
        foot: Foot::Unguligrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Keel, Barrel],
        plant: &[Wedge],
        flesh: &[Snout, Wedge],
        odd: &[Siphon, Shield],
        covers: HAIR,
    },
    Breed {
        name: "hound",
        drawn: true,
        stature: Runner,
        // Renard 3 à 10 kg, lévrier 27 à 40, loup 30 à 60.
        life: life(
            HUNTS,
            (OPEN | COLD | FOREST | MAQUIS, WATER),
            (30, 63),
            (2_000, 120_000),
        ),
        spine: &[
            // Un lévrier : coffre profond, taille très rentrée, reins voûtés, tête portée en avant.
            (840, -430, 74),
            (905, -260, 98),
            (890, 0, 100),
            (800, 230, 162),
            (842, 400, 114),
        ],
        neck: &[(930, 520, 80), (1_015, 635, 62)],
        skull: 70,
        droop: -180,
        tail: &[
            (800, -520, 30),
            (640, -620, 24),
            (480, -720, 18),
            (380, -830, 10),
        ],
        legs: &[
            on(-380, (800, 92), 100, PAW_HIND),
            on(300, (760, 96), 100, PAW_FORE),
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Keel, Drop, Bent],
        plant: &[Wedge, Snout],
        flesh: &[Snout, Short, Snout],
        odd: &[Shield],
        covers: HAIR,
    },
    Breed {
        name: "stalker",
        drawn: true,
        stature: Runner,
        // Chat sauvage 3 à 6 kg, lynx 18 à 30, guépard 35 à 65, panthère jusqu'à 90 ; Smilodon populator,
        // fossile : 220 à 360, les plus grands plus de 400 (Christiansen et Harris 2005). Doublé (décision 309).
        life: life(
            HUNTS,
            (WOODS | SAVANNA | MAQUIS, WATER),
            (30, 63),
            (2_000, 800_000),
        ),
        spine: &[
            (820, -560, 92),
            (840, -340, 116),
            (815, -40, 128),
            (800, 260, 146),
            (835, 460, 118),
        ],
        neck: &[(905, 580, 98), (960, 670, 86)],
        skull: 92,
        droop: -160,
        tail: &[
            (790, -660, 38),
            (630, -780, 34),
            (460, -880, 30),
            (380, -1_020, 26),
            (420, -1_160, 18),
        ],
        legs: &[
            on(-500, (750, 96), 112, PAW_HIND),
            on(340, (730, 100), 112, PAW_FORE),
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Keel, Yoke],
        plant: &[Gnaw, Wedge],
        flesh: &[Short, Snout, Short],
        odd: &[Siphon],
        covers: HAIR,
    },
    // Hautes : guanaco, élan, okapi. La patte fait la hauteur autant que le cou.
    Breed {
        name: "camelid",
        drawn: true,
        stature: Tall,
        // Vigogne 35 à 55 kg, guanaco 90 à 140, chameau 400 à 600.
        life: life(
            GRAZES,
            (GRASS | DESERT | MAQUIS | TUNDRA, JUNGLE | MARSH | WATER),
            (15, 48),
            (18_000, 1_000_000),
        ),
        spine: &[
            (880, -390, 104),
            (895, -210, 146),
            (872, 20, 162),
            (858, 230, 164),
            (890, 380, 122),
        ],
        neck: &[
            (1_030, 465, 84),
            (1_200, 520, 64),
            (1_370, 565, 56),
            (1_500, 610, 53),
        ],
        skull: 58,
        droop: -260,
        tail: &[(840, -460, 40), (760, -510, 34), (690, -520, 18)],
        legs: &[
            on(-315, (810, 104), 104, HOOF_HIND),
            on(270, (775, 98), 106, HOOF_FORE),
        ],
        arms: false,
        foot: Foot::Unguligrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Barrel, Bent],
        plant: &[Wedge],
        flesh: &[Wedge, Snout],
        odd: &[Siphon],
        covers: HAIR,
    },
    Breed {
        name: "browser",
        drawn: true,
        stature: Tall,
        // Chevreuil 15 à 30 kg, cerf 100 à 240, élan 270 à 600.
        life: life(
            GRAZES,
            (TAIGA | FOREST | TUNDRA | MARSH, DESERT | WATER),
            (15, 48),
            (8_000, 1_000_000),
        ),
        spine: &[
            (820, -420, 108),
            (850, -230, 146),
            (862, 0, 160),
            (880, 220, 172),
            (905, 390, 130),
        ],
        neck: &[(960, 510, 102), (1_010, 630, 84)],
        skull: 82,
        droop: -420,
        tail: SCUT,
        legs: &[
            on(-350, (795, 104), 112, HOOF_HIND),
            on(280, (785, 104), 116, HOOF_FORE),
        ],
        arms: false,
        foot: Foot::Unguligrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Yoke, Drop, Keel],
        plant: &[Wedge, Broad],
        flesh: &[Snout, Wedge],
        odd: &[Siphon, Shield],
        covers: HAIR,
    },
    Breed {
        name: "sloper",
        drawn: true,
        stature: Tall,
        // Gérénuk 28 à 52 kg, okapi 200 à 350, girafe 800 à 1 200.
        life: life(
            GRAZES,
            (SAVANNA | JUNGLE | FOREST | MAQUIS, ICE | WATER),
            (12, 45),
            (15_000, 2_400_000),
        ),
        spine: &[
            (770, -370, 108),
            (815, -200, 138),
            (862, 10, 152),
            (915, 210, 160),
            (970, 350, 122),
        ],
        // Girafe, gérénuk : un cou aussi long que le tronc.
        neck: &[(1_200, 420, 78), (1_480, 492, 52), (1_750, 550, 42)],
        skull: 49,
        droop: -380,
        tail: &[
            (720, -440, 30),
            (560, -480, 22),
            (420, -480, 18),
            (300, -480, 22),
        ],
        legs: &[
            on(-300, (735, 100), 104, HOOF_HIND),
            on(260, (845, 98), 100, HOOF_FORE),
        ],
        arms: false,
        foot: Foot::Unguligrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Keel, Barrel],
        plant: &[Wedge, Taper],
        flesh: &[Wedge, Snout],
        odd: &[Shield, Siphon],
        covers: HAIR,
    },
    // Massives : rhinocéros, hippopotame, tapir.
    Breed {
        name: "bulwark",
        drawn: true,
        stature: Massive,
        // Rhinocéros : de Sumatra 500 à 800 kg, blanc jusqu'à 2 300.
        life: life(
            GRAZES,
            (OPEN | JUNGLE | TUNDRA | ASH, WATER),
            (10, 40),
            (250_000, 4_600_000),
        ),
        spine: &[
            (755, -510, 150),
            (718, -340, 218),
            (695, -40, 250),
            (708, 280, 262),
            (752, 500, 208),
        ],
        neck: &[(790, 670, 165), (780, 790, 140)],
        skull: 138,
        droop: -560,
        tail: &[(700, -640, 34), (570, -680, 26), (430, -690, 16)],
        legs: &[
            on(-470, (705, 190), 100, PILLAR_HIND),
            on(330, (625, 200), 100, PILLAR_FORE),
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Pillar,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Barrel],
        plant: &[Wedge, Broad],
        flesh: &[Broad, Snout],
        odd: &[Shield],
        covers: WOOLLY,
    },
    Breed {
        name: "wallower",
        drawn: true,
        stature: Massive,
        // Hippopotame nain 160 à 275 kg, commun 1 300 à 3 000.
        life: life(
            GRAZES,
            (MARSH | WATER | JUNGLE | SAVANNA, COLD | DESERT),
            (8, 34),
            (80_000, 6_000_000),
        ),
        spine: &[
            (650, -540, 190),
            (640, -320, 262),
            (625, 0, 285),
            (640, 310, 275),
            (680, 510, 222),
        ],
        neck: &[(720, 650, 186)],
        skull: 158,
        droop: -140,
        tail: &[(560, -680, 40), (460, -720, 28), (380, -730, 14)],
        legs: &[
            on(-450, (570, 180), 100, PILLAR_HIND),
            on(320, (560, 190), 106, PILLAR_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Pillar,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Barrel, Slab, Drop],
        plant: &[Broad, Wedge],
        flesh: &[Broad, Snout],
        odd: &[Siphon],
        covers: BARE_HIDE,
    },
    Breed {
        name: "rooter",
        drawn: true,
        stature: Massive,
        // Pécari 15 à 30 kg, sanglier 50 à 100, tapir 150 à 300.
        life: life(
            [70, 100, 4],
            (WOODS | MARSH | SAVANNA, ICE | DESERT),
            (12, 42),
            (8_000, 600_000),
        ),
        spine: &[
            (770, -480, 126),
            (790, -270, 182),
            (775, 0, 205),
            (775, 260, 215),
            (800, 440, 180),
        ],
        neck: &[(800, 570, 146), (780, 680, 122)],
        skull: 100,
        droop: -360,
        tail: &[(700, -570, 26), (600, -600, 20), (500, -600, 12)],
        legs: &[
            on(-390, (700, 130), 72, SWINE_HIND),
            on(310, (660, 140), 74, PILLAR_FORE),
        ],
        arms: false,
        foot: Foot::Unguligrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Bent, Drop, Yoke],
        plant: &[Taper, Wedge, Broad],
        flesh: &[Broad, Taper],
        odd: &[Siphon],
        covers: THIN_HAIR,
    },
    // Bipèdes : le tronc penché que la queue équilibre, l'autruche, le tronc droit sur bassin court.
    Breed {
        name: "strider",
        drawn: true,
        stature: Biped,
        // Vélociraptor environ 15 kg, Deinonychus 60 à 100, Utahraptor 300 à 500 : fossiles, masses
        // estimées. Au-delà de 400 kg, ses os demandent des cuisses qui ne sont plus les siennes.
        life: life(
            HUNTS,
            (OPEN | DRY | JUNGLE | ASH, NOWHERE),
            (28, 63),
            (7_500, 400_000),
        ),
        spine: &[
            (800, -220, 132),
            (830, -20, 164),
            (880, 170, 158),
            (945, 330, 120),
        ],
        neck: &[(1_060, 430, 84), (1_170, 505, 72)],
        skull: 88,
        droop: -220,
        tail: &[
            (780, -380, 96),
            (750, -570, 70),
            (720, -780, 50),
            (700, -1_000, 32),
            (700, -1_200, 16),
        ],
        legs: &[on(-60, (840, 104), 104, RAPTOR)],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Keel, Bent],
        plant: &[Wedge, Gnaw],
        flesh: &[Snout, Short],
        odd: &[Shield],
        covers: SCALE_OR_DOWN,
    },
    Breed {
        name: "ratite",
        drawn: true,
        stature: Biped,
        // Nandou 20 à 40 kg, casoar 30 à 60, autruche 90 à 150.
        life: life(
            [70, 100, 15],
            (OPEN | DRY | JUNGLE, WATER | ICE),
            (34, 63),
            (10_000, 160_000),
        ),
        spine: &[
            (818, -330, 96),
            (826, -180, 150),
            (842, 20, 134),
            (872, 210, 132),
        ],
        neck: &[
            (975, 330, 74),
            (1_120, 395, 52),
            (1_285, 420, 40),
            (1_440, 455, 34),
        ],
        skull: 54,
        droop: -140,
        tail: &[(800, -430, 74), (740, -520, 40)],
        legs: &[on(-20, (850, 96), 92, BIRD)],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Bent],
        plant: &[Taper, Wedge, Snout],
        flesh: &[Taper, Snout],
        odd: &[Siphon],
        covers: FEATHER,
    },
    Breed {
        name: "loper",
        drawn: true,
        stature: Biped,
        // Pangolin géant 30 kg, kangourou marcheur à face courte (fossile) jusqu'à 230.
        life: life(
            FORAGES,
            (OPEN | DRY | FOREST | JUNGLE, WATER | ICE),
            (10, 42),
            (12_000, 160_000),
        ),
        spine: &[
            (700, -200, 118),
            (780, -80, 150),
            (870, 60, 146),
            (950, 190, 106),
        ],
        neck: &[(1_050, 270, 78), (1_140, 330, 68)],
        skull: 82,
        droop: -120,
        tail: &[
            (590, -350, 90),
            (480, -530, 64),
            (400, -730, 42),
            (360, -930, 18),
        ],
        legs: &[on(-70, (840, 92), 84, STRIDE)],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Bent],
        plant: &[Gnaw, Broad],
        flesh: &[Short, Taper],
        odd: &[Siphon],
        covers: THIN_HAIR,
    },
    // Échassiers : héron, avocette.
    Breed {
        name: "wader",
        drawn: true,
        stature: Wader,
        // Héron 1 à 2 kg, jabiru 5 à 9, grue 4 à 12.
        life: life(
            [8, 60, 100],
            (WET | OPEN, ICE | DESERT),
            (15, 46),
            (600, 20_000),
        ),
        spine: &[
            (850, -250, 56),
            (852, -120, 98),
            (872, 30, 104),
            (905, 150, 76),
        ],
        neck: &[
            (990, 205, 46),
            (1_120, 200, 34),
            (1_270, 205, 30),
            (1_370, 260, 30),
        ],
        skull: 38,
        droop: -120,
        tail: &[(830, -360, 40), (800, -460, 14)],
        legs: &[on(-20, (850, 62), 58, BIRD)],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Bent],
        plant: &[Taper, Snout],
        flesh: &[Taper],
        odd: &[Siphon],
        covers: FEATHER,
    },
    Breed {
        name: "stilt",
        drawn: true,
        stature: Wader,
        // Échasse 0,2 kg, ibis 1 à 2, flamant 2 à 4.
        life: life(
            [60, 100, 40],
            (WET | JUNGLE | SAVANNA, ICE | DESERT),
            (15, 46),
            (400, 8_000),
        ),
        spine: &[
            (870, -230, 60),
            (862, -100, 106),
            (862, 50, 112),
            (880, 170, 82),
        ],
        neck: &[(960, 250, 52), (1_070, 310, 40), (1_170, 360, 36)],
        skull: 46,
        droop: -260,
        tail: &[(880, -350, 44), (880, -470, 16)],
        legs: &[on(-10, (860, 66), 62, BIRD)],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Barrel, Keel],
        plant: &[Taper, Gnaw],
        flesh: &[Taper, Snout],
        odd: &[Siphon],
        covers: FEATHER,
    },
    // Garrot haut : hyène, gnou.
    Breed {
        name: "prowler",
        drawn: true,
        stature: Withers,
        // Protèle 8 à 12 kg, hyène rayée 25 à 45, tachetée 45 à 80 ; Dinocrocuta, fossile de la même forme : 200 à
        // 380 selon les auteurs [E]. Le double du plus bas (décision 309).
        life: life(
            HUNTS,
            (OPEN | DRY | TUNDRA, WATER),
            (20, 55),
            (5_000, 400_000),
        ),
        spine: &[
            (730, -420, 88),
            (775, -240, 122),
            (815, 0, 142),
            (845, 220, 162),
            (890, 380, 142),
        ],
        neck: &[(980, 490, 118), (1_060, 600, 102)],
        skull: 106,
        droop: -240,
        tail: &[(690, -500, 34), (560, -550, 28), (430, -570, 15)],
        legs: &[
            on(-370, (670, 98), 116, PAW_HIND),
            on(290, (780, 106), 112, PAW_FORE),
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Keel, Drop, Yoke],
        plant: &[Wedge, Broad],
        flesh: &[Snout, Short, Broad],
        odd: &[Shield],
        covers: HAIR,
    },
    Breed {
        name: "grazer",
        drawn: true,
        stature: Withers,
        // Tahr 35 à 100 kg, bubale 100 à 200, gnou 120 à 270.
        life: life(
            GRAZES,
            (OPEN | TUNDRA | MAQUIS, WATER),
            (20, 55),
            (18_000, 540_000),
        ),
        spine: &[
            (790, -430, 94),
            (815, -250, 134),
            (832, 0, 150),
            (855, 220, 170),
            (890, 390, 144),
        ],
        neck: &[(920, 510, 114), (930, 620, 92)],
        skull: 88,
        droop: -900,
        tail: &[
            (740, -510, 26),
            (580, -540, 20),
            (420, -540, 18),
            (300, -540, 22),
        ],
        legs: &[
            on(-360, (750, 102), 104, HOOF_HIND),
            on(300, (775, 102), 108, HOOF_FORE),
        ],
        arms: false,
        foot: Foot::Unguligrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Barrel, Yoke],
        plant: &[Wedge, Broad],
        flesh: &[Wedge, Snout],
        odd: &[Shield, Siphon],
        covers: HAIR,
    },
    // Croupe haute : agouti, céphalophe.
    Breed {
        name: "springer",
        drawn: true,
        stature: Rump,
        // Agouti 2 à 4 kg, mara 8 à 16, capybara 35 à 65.
        life: life(
            NIBBLES,
            (JUNGLE | GRASS | MARSH | FOREST, ICE),
            (24, 56),
            (1_000, 130_000),
        ),
        spine: &[
            (640, -400, 150),
            (715, -230, 182),
            (715, 20, 172),
            (660, 230, 144),
            (640, 380, 112),
        ],
        neck: &[(710, 480, 88), (780, 560, 80)],
        skull: 86,
        droop: -180,
        tail: &[(640, -560, 46), (660, -620, 26)],
        legs: &[
            on(-290, (640, 116), 92, SPRING_HIND),
            on(270, (570, 96), 92, PAW_FORE),
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Bent, Barrel],
        plant: &[Gnaw, Wedge],
        flesh: &[Taper, Gnaw],
        odd: &[Siphon],
        covers: HAIR,
    },
    Breed {
        name: "duiker",
        drawn: true,
        stature: Rump,
        // Dik-dik 3 à 6 kg, céphalophe bleu 4, à dos jaune 45 à 80.
        life: life(
            GRAZES,
            (WOODS | SAVANNA | MAQUIS, ICE | WATER),
            (24, 58),
            (1_500, 160_000),
        ),
        spine: &[
            (820, -390, 112),
            (860, -210, 142),
            (835, 20, 146),
            (775, 230, 144),
            (775, 370, 108),
        ],
        neck: &[(850, 460, 80), (940, 540, 66)],
        skull: 68,
        droop: -320,
        tail: SCUT,
        legs: &[
            on(-310, (775, 98), 104, HOOF_HIND),
            on(270, (690, 92), 98, HOOF_FORE),
        ],
        arms: false,
        foot: Foot::Unguligrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Bent, Drop, Keel],
        plant: &[Wedge, Gnaw],
        flesh: &[Snout, Wedge],
        odd: &[Shield, Siphon],
        covers: HAIR,
    },
    // Bosse : bison, ours.
    Breed {
        name: "hulk",
        drawn: true,
        stature: Hump,
        // Anoa 150 à 300 kg, bœuf musqué 180 à 400, bison 300 à 1 000.
        life: life(
            GRAZES,
            (GRASS | TUNDRA | TAIGA | FOREST | ICE, DESERT | WATER),
            (10, 42),
            (75_000, 2_000_000),
        ),
        spine: &[
            (700, -440, 96),
            (735, -250, 136),
            (765, 0, 168),
            (815, 230, 208),
            (775, 430, 182),
        ],
        neck: &[(700, 570, 152), (650, 670, 126)],
        skull: 116,
        droop: -820,
        tail: &[(640, -520, 26), (500, -545, 20), (380, -550, 24)],
        legs: &[
            on(-370, (670, 100), 128, HEAVY_HOOF_HIND),
            on(280, (640, 122), 136, HOOF_FORE),
        ],
        arms: false,
        foot: Foot::Unguligrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Yoke, Keel],
        plant: &[Wedge, Broad],
        flesh: &[Broad, Wedge],
        odd: &[Shield],
        covers: HAIR,
    },
    Breed {
        name: "bruin",
        drawn: true,
        stature: Hump,
        // Ours malais 25 à 65 kg, brun 100 à 600, blanc 350 à 600. L'ours de Gobi vit au désert.
        life: life(
            [25, 100, 80],
            (COLD | WOODS | SHORE, NOWHERE),
            (12, 48),
            (13_000, 1_200_000),
        ),
        spine: &[
            (760, -450, 142),
            (755, -260, 184),
            (735, 0, 200),
            (780, 240, 212),
            (790, 420, 178),
        ],
        neck: &[(790, 550, 140), (820, 660, 120)],
        skull: 100,
        droop: -260,
        tail: &[(700, -590, 50), (650, -640, 26)],
        legs: &[
            on(-360, (660, 126), 100, DIG_HIND),
            on(290, (670, 140), 104, DIG_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Barrel, Yoke],
        plant: &[Broad, Wedge],
        flesh: &[Snout, Broad],
        odd: &[Siphon],
        covers: HAIR,
    },
    // Longues : loutre, belette.
    Breed {
        name: "otter",
        drawn: true,
        stature: Long,
        // Loutre d'Europe 5 à 12 kg, géante 22 à 32, de mer 14 à 45.
        life: life(HUNTS, (WET | FOREST, DESERT), (20, 52), (2_500, 90_000)),
        spine: &[
            (330, -800, 118),
            (380, -580, 150),
            (400, -260, 156),
            (370, 60, 152),
            (365, 340, 150),
            (400, 530, 126),
        ],
        neck: &[(460, 680, 114), (510, 800, 106)],
        skull: 108,
        droop: -120,
        tail: &[
            (300, -980, 80),
            (250, -1_200, 64),
            (220, -1_430, 46),
            (210, -1_650, 22),
        ],
        legs: &[
            on(-660, (310, 96), 100, DIG_HIND),
            on(360, (310, 98), 100, DIG_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Pillar,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Bent, Slab],
        plant: &[Gnaw, Broad],
        flesh: &[Snout, Broad, Short],
        odd: &[Siphon],
        covers: HAIR,
    },
    Breed {
        name: "weasel",
        drawn: true,
        stature: Long,
        // Martre 1 à 2 kg, fossa 6 à 9, glouton 10 à 25.
        life: life(
            HUNTS,
            (COLD | WOODS | GRASS | MAQUIS, WATER),
            (28, 60),
            (500, 50_000),
        ),
        spine: &[
            (430, -700, 92),
            (490, -500, 118),
            (500, -200, 114),
            (440, 100, 112),
            (440, 340, 118),
            (490, 500, 98),
        ],
        neck: &[(570, 620, 88), (650, 730, 80)],
        skull: 82,
        droop: -140,
        tail: &[
            (400, -860, 46),
            (330, -1_060, 40),
            (300, -1_270, 34),
            (300, -1_470, 16),
        ],
        legs: &[
            on(-580, (420, 78), 124, PAW_HIND),
            on(300, (400, 82), 124, PAW_FORE),
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Pillar,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Bent, Drop, Keel],
        plant: &[Gnaw, Taper],
        flesh: &[Short, Snout, Taper],
        odd: &[Siphon],
        covers: HAIR,
    },
    // Fouisseurs : blaireau, wombat, oryctérope.
    Breed {
        name: "badger",
        drawn: true,
        stature: Digger,
        // Ratel 6 à 14 kg, blaireau 8 à 18.
        life: life(
            DIGS_UP,
            (FOREST | TAIGA | GRASS | SAVANNA | MAQUIS, WATER),
            (10, 40),
            (3_000, 36_000),
        ),
        spine: &[
            (540, -580, 140),
            (575, -370, 200),
            (570, -40, 220),
            (550, 270, 212),
            (540, 470, 170),
        ],
        neck: &[(550, 620, 136), (560, 730, 120)],
        skull: 112,
        droop: -260,
        tail: &[(480, -730, 62), (420, -830, 28)],
        legs: &[
            on(-440, (450, 140), 100, DIG_HIND),
            on(320, (440, 146), 110, DIG_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Pillar,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Slab, Yoke],
        plant: &[Gnaw, Broad],
        flesh: &[Taper, Snout],
        odd: &[Star, Siphon],
        covers: HAIR,
    },
    Breed {
        name: "burrower",
        drawn: true,
        stature: Digger,
        // Marmotte 3 à 7 kg, wombat 20 à 35.
        life: life(
            NIBBLES,
            (TUNDRA | TAIGA | GRASS | MAQUIS | DESERT, MARSH | WATER),
            (8, 36),
            (1_500, 70_000),
        ),
        spine: &[
            (560, -430, 190),
            (610, -230, 262),
            (610, 20, 275),
            (580, 260, 246),
            (570, 420, 196),
        ],
        neck: &[(600, 560, 160)],
        skull: 142,
        droop: -180,
        tail: &[],
        legs: &[
            on(-310, (480, 160), 100, DIG_HIND),
            on(280, (460, 160), 104, DIG_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Pillar,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Barrel],
        plant: &[Gnaw, Broad],
        flesh: &[Short, Broad],
        odd: &[Star],
        covers: HAIR,
    },
    Breed {
        name: "delver",
        drawn: true,
        stature: Digger,
        // Pangolin 2 à 12 kg, oryctérope 40 à 80 : le plus gros fouisseur vivant, d'où le plafond.
        life: life(
            DIGS_UP,
            (DRY | GRASS | JUNGLE, ICE | WATER),
            (8, 38),
            (2_000, 80_000),
        ),
        spine: &[
            (580, -470, 176),
            (680, -270, 216),
            (720, 0, 212),
            (680, 250, 192),
            (640, 420, 148),
        ],
        neck: &[(660, 550, 108), (670, 670, 90)],
        skull: 86,
        droop: -420,
        tail: &[
            (500, -640, 116),
            (390, -830, 84),
            (300, -1_030, 54),
            (240, -1_240, 22),
        ],
        legs: &[
            on(-320, (580, 130), 88, DIG_HIND),
            on(290, (570, 128), 88, DIG_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Bent, Drop, Barrel],
        plant: &[Taper, Gnaw],
        flesh: &[Taper],
        odd: &[Siphon, Star],
        covers: THIN_HAIR,
    },
    // Sauteurs : wallaby, gerboise.
    Breed {
        name: "bounder",
        drawn: true,
        stature: Hopper,
        // Pademelon 4 à 9 kg, wallaby 11 à 24, kangourou roux 20 à 90.
        life: life(
            NIBBLES,
            (OPEN | DRY | FOREST, ICE | WATER),
            (30, 63),
            (2_500, 160_000),
        ),
        spine: &[
            (530, -190, 162),
            (640, -40, 186),
            (770, 100, 152),
            (890, 220, 116),
        ],
        neck: &[(990, 300, 80), (1_090, 360, 70)],
        skull: 76,
        droop: -200,
        tail: &[
            (430, -350, 104),
            (330, -540, 84),
            (260, -760, 64),
            (220, -990, 46),
            (210, -1_220, 24),
        ],
        legs: &[on(-90, (520, 128), 100, HOP)],
        arms: true,
        foot: Foot::Plantigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Bent],
        plant: &[Wedge, Gnaw],
        flesh: &[Snout, Taper],
        odd: &[Siphon],
        covers: HAIR,
    },
    Breed {
        name: "jerboa",
        drawn: true,
        stature: Hopper,
        // Lièvre sauteur 2 à 4 kg, bettongie 1 à 3 ; la gerboise, bien plus légère, donne la forme.
        life: life(
            NIBBLES,
            (DRY | GRASS | TUNDRA, WATER | ICE),
            (30, 63),
            (500, 8_000),
        ),
        spine: &[
            (560, -200, 150),
            (610, -50, 200),
            (690, 110, 186),
            (770, 230, 142),
        ],
        neck: &[(840, 320, 116)],
        skull: 100,
        droop: -120,
        tail: &[
            (490, -350, 52),
            (430, -540, 36),
            (420, -760, 28),
            (470, -970, 24),
            (560, -1_140, 34),
        ],
        legs: &[on(-60, (560, 116), 78, HOP)],
        arms: true,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Barrel],
        plant: &[Gnaw, Taper],
        flesh: &[Short, Taper],
        odd: &[Siphon],
        covers: HAIR,
    },
    // Cuirassées : tatou, tortue.
    Breed {
        name: "tatou",
        drawn: true,
        stature: Armoured,
        // Tatou à neuf bandes 3 à 6 kg, géant 19 à 54.
        life: life(
            FORAGES,
            (OPEN | DRY | JUNGLE | ASH | SHORE, ICE),
            (8, 38),
            (1_500, 100_000),
        ),
        spine: &[
            (430, -580, 150),
            (510, -360, 236),
            (540, -40, 270),
            (510, 270, 244),
            (450, 480, 168),
        ],
        neck: &[(430, 610, 112), (440, 710, 96)],
        skull: 92,
        droop: -300,
        tail: &[
            (360, -760, 90),
            (270, -960, 66),
            (200, -1_170, 44),
            (160, -1_370, 18),
        ],
        legs: &[
            on(-380, (380, 156), 118, DIG_HIND),
            on(300, (370, 160), 118, DIG_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Pillar,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Bent, Drop, Slab],
        plant: &[Gnaw, Wedge],
        flesh: &[Taper, Snout],
        odd: &[Siphon],
        covers: PLATE,
    },
    // Huit pattes, le corps en deux parties : araignée, scorpion.
    Breed {
        name: "spider",
        drawn: false,
        stature: Crown,
        // Décision 200.
        life: life(HUNTS, (DRY | JUNGLE, ICE), (20, 60), (1_000, 12_000)),
        spine: &[
            (235, -420, 56),
            (262, -320, 132),
            (255, -190, 130),
            (232, -85, 42),
            (232, -30, 76),
            (232, 70, 88),
            (226, 140, 70),
        ],
        neck: &[],
        skull: 56,
        droop: -160,
        tail: &[],
        legs: &[
            Stance {
                splay: -880,
                ..on(-35, (228, 58), 74, SPIDER)
            },
            Stance {
                splay: -330,
                ..on(5, (230, 66), 74, SPIDER_SHORT)
            },
            Stance {
                splay: 180,
                ..on(50, (230, 66), 74, SPIDER)
            },
            Stance {
                splay: 700,
                ..on(95, (228, 58), 74, SPIDER)
            },
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Arched,
        wide: 100,
        flanks: &[],
        kit: &[Kit::Mouth],
        face: 30,
        trunks: &[Drop, Barrel],
        plant: &[Bare],
        flesh: &[Bare],
        odd: &[Dome],
        covers: PLATE,
    },
    Breed {
        name: "scorpion",
        drawn: false,
        stature: Crown,
        // Décision 200 ; Pulmonoscorpius, fossile.
        life: life(HUNTS, (DRY | JUNGLE, ICE), (10, 45), (1_000, 15_000)),
        spine: &[
            (200, -250, 58),
            (208, -110, 84),
            (208, 40, 84),
            (204, 170, 66),
        ],
        neck: &[],
        skull: 58,
        droop: -40,
        tail: &[
            (230, -350, 46),
            (320, -450, 44),
            (440, -490, 42),
            (550, -450, 38),
            (604, -376, 22),
            // La vésicule du venin, puis l'aiguillon.
            (628, -306, 74),
            (600, -232, 20),
            (530, -188, 6),
        ],
        // Les huit pattes tiennent à l'avant du corps, comme chez tout arachnide.
        legs: &[
            Stance {
                splay: -1_000,
                ..on(-10, (200, 86), 100, CLAMBER)
            },
            Stance {
                splay: -560,
                ..on(35, (200, 96), 100, CLAMBER)
            },
            Stance {
                splay: -130,
                ..on(80, (200, 96), 100, CLAMBER)
            },
            Stance {
                splay: 290,
                ..on(125, (200, 86), 100, CLAMBER_SHORT)
            },
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Arched,
        wide: 100,
        flanks: &[
            (180, 92, -60, 82, 54),
            (500, 104, -60, 82, 54),
            (820, 92, -60, 82, 54),
        ],
        kit: &[Kit::Mouth, Kit::Pincers(100)],
        face: 26,
        trunks: &[Drop, Barrel],
        plant: &[Bare],
        flesh: &[Bare],
        odd: &[Bare],
        covers: PLATE,
    },
    // Six pattes, le corps en trois parties : coléoptère, fourmi, mante.
    Breed {
        name: "scarab",
        drawn: false,
        stature: Hexapod,
        // Décision 200.
        life: life(FORAGES, (WOODS | SAVANNA, ICE), (8, 40), (2_000, 20_000)),
        spine: &[
            // Des élytres larges d'un bout à l'autre, une croupe ronde, un pronotum presque aussi large.
            (202, -285, 94),
            (212, -200, 118),
            (218, -85, 124),
            (212, 35, 110),
            (198, 84, 80),
            (200, 132, 98),
            (190, 205, 76),
        ],
        neck: &[],
        skull: 56,
        droop: -260,
        tail: &[],
        legs: &[
            Stance {
                splay: -620,
                ..on(-30, (200, 92), 100, STOUT)
            },
            Stance {
                splay: -60,
                ..on(60, (200, 92), 100, STOUT)
            },
            Stance {
                splay: 560,
                ..on(170, (200, 80), 100, STOUT)
            },
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Arched,
        wide: 100,
        flanks: &[
            (170, 92, -40, 88, 60),
            (430, 88, -40, 86, 60),
            (800, 80, -40, 86, 58),
        ],
        kit: &[Kit::Antennae, Kit::Mouth],
        face: 44,
        trunks: &[Drop, Barrel],
        plant: &[Bare],
        flesh: &[Dome],
        odd: &[Dome],
        covers: PLATE,
    },
    Breed {
        name: "ant",
        drawn: false,
        stature: Hexapod,
        // Décision 200.
        life: life(
            DIGS_UP,
            (OPEN | JUNGLE | DESERT, ICE),
            (20, 60),
            (1_000, 8_000),
        ),
        spine: &[
            (240, -440, 36),
            (262, -350, 112),
            (258, -220, 108),
            (232, -120, 30),
            (246, -60, 58),
            (262, 40, 72),
            (262, 120, 56),
        ],
        neck: &[(268, 160, 34)],
        skull: 82,
        droop: -420,
        tail: &[],
        legs: &[
            Stance {
                splay: -700,
                ..on(-50, (236, 40), 64, INSECT)
            },
            Stance {
                splay: -100,
                ..on(20, (240, 44), 64, INSECT)
            },
            Stance {
                splay: 560,
                ..on(85, (240, 40), 64, INSECT)
            },
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Arched,
        wide: 100,
        flanks: &[],
        kit: &[Kit::Antennae, Kit::Mouth],
        face: 84,
        trunks: &[Drop, Barrel],
        plant: &[Bare],
        flesh: &[Dome],
        odd: &[Bare],
        covers: PLATE,
    },
    Breed {
        name: "mantis",
        drawn: false,
        stature: Hexapod,
        // Décision 200. Plus légère, sa tête tombe à la taille du plus petit os, 20 mm, et prend un crâne de
        // vertébré.
        life: life(
            HUNTS,
            (JUNGLE | GRASS | MAQUIS, ICE),
            (20, 60),
            (1_500, 10_000),
        ),
        spine: &[
            (286, -560, 26),
            (290, -430, 68),
            (300, -250, 76),
            (312, -90, 56),
            (326, 20, 44),
        ],
        // Un long prothorax, qui porte les bras ravisseurs près de la tête : pas un cou.
        neck: &[(430, 95, 24), (540, 160, 19), (630, 205, 17)],
        skull: 52,
        // Plus penchée, la tête change de repère et les yeux passent derrière.
        droop: -800,
        tail: &[],
        legs: &[
            Stance {
                splay: -620,
                ..on(-90, (290, 40), 56, INSECT)
            },
            Stance {
                splay: 420,
                ..on(0, (296, 40), 56, INSECT)
            },
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Arched,
        wide: 100,
        flanks: &[],
        kit: &[Kit::Antennae, Kit::Mouth, Kit::Sickles(100)],
        face: 48,
        trunks: &[Drop, Barrel],
        plant: &[Bare],
        flesh: &[Bare],
        odd: &[Bare],
        covers: PLATE,
    },
    // Un anneau par paire de pattes, et un pour la tête : scolopendre, cloporte. Sept paires : une
    // recette ne porte pas plus de 80 os.
    Breed {
        name: "scolopendra",
        drawn: false,
        stature: Myriapod,
        // Décision 200.
        life: life(HUNTS, (JUNGLE | DRY, ICE), (20, 60), (3_000, 30_000)),
        spine: &[
            (104, -512, 56),
            (104, -256, 68),
            (104, 0, 72),
            (104, 256, 70),
            (104, 512, 62),
        ],
        neck: &[],
        skull: 66,
        droop: -120,
        tail: &[(94, -620, 20)],
        legs: &[
            Stance {
                splay: -420,
                ..on(-448, (98, 62), 100, MANY)
            },
            Stance {
                splay: -304,
                ..on(-320, (98, 62), 100, MANY)
            },
            Stance {
                splay: -187,
                ..on(-192, (98, 62), 100, MANY)
            },
            Stance {
                splay: -70,
                ..on(-64, (98, 62), 100, MANY)
            },
            Stance {
                splay: 46,
                ..on(64, (98, 62), 100, MANY)
            },
            Stance {
                splay: 163,
                ..on(192, (98, 62), 100, MANY)
            },
            Stance {
                splay: 280,
                ..on(320, (98, 62), 100, MANY)
            },
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Low,
        wide: 100,
        flanks: &[],
        kit: &[Kit::Antennae, Kit::Mouth],
        face: 44,
        trunks: &[Drop],
        plant: &[Bare],
        flesh: &[Bare],
        odd: &[Bare],
        covers: PLATE,
    },
    Breed {
        name: "trundler",
        drawn: false,
        stature: Myriapod,
        // Décision 200 ; Arthropleura, fossile d'environ 50 kg.
        life: life(
            NIBBLES,
            (WOODS | MARSH, ICE | DESERT),
            (4, 30),
            (3_000, MOST_JOINTED_G),
        ),
        spine: &[
            (118, -336, 66),
            (126, -168, 100),
            (130, 0, 108),
            (126, 168, 100),
            (118, 336, 72),
        ],
        neck: &[],
        skull: 56,
        droop: -160,
        tail: &[],
        legs: &[
            Stance {
                splay: -420,
                ..on(-294, (104, 84), 100, MANY)
            },
            Stance {
                splay: -304,
                ..on(-210, (104, 84), 100, MANY)
            },
            Stance {
                splay: -187,
                ..on(-126, (104, 84), 100, MANY)
            },
            Stance {
                splay: -70,
                ..on(-42, (104, 84), 100, MANY)
            },
            Stance {
                splay: 46,
                ..on(42, (104, 84), 100, MANY)
            },
            Stance {
                splay: 163,
                ..on(126, (104, 84), 100, MANY)
            },
            Stance {
                splay: 280,
                ..on(210, (104, 84), 100, MANY)
            },
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Low,
        wide: 100,
        flanks: &[
            (150, 14, -160, 80, 42),
            (390, 23, -160, 80, 42),
            (630, 23, -160, 80, 42),
            (870, 17, -160, 86, 50),
        ],
        kit: &[Kit::Antennae],
        face: 24,
        trunks: &[Drop],
        plant: &[Dome],
        flesh: &[Dome],
        odd: &[Dome],
        covers: PLATE,
    },
    // Basses et larges, au ras du sol : salamandre géante, tortue.
    Breed {
        name: "hellbender",
        drawn: true,
        stature: Squat,
        // Ménopome 1,5 à 2,5 kg, salamandre géante jusqu'à 50. Au-delà de 12, ses os à terre demanderaient
        // des cuisses hors de son bâti : les plus grandes ne quittent guère l'eau.
        life: life(
            HUNTS,
            (WET | JUNGLE | FOREST, ICE | TUNDRA | DRY | ASH),
            (0, 34),
            (750, 12_000),
        ),
        spine: &[
            (128, -430, 72),
            (140, -250, 96),
            (142, 0, 106),
            (140, 240, 98),
            (140, 330, 92),
        ],
        neck: &[(140, 390, 92)],
        skull: 92,
        droop: -20,
        tail: &[
            (124, -600, 70),
            (118, -780, 62),
            (112, -960, 46),
            (108, -1_100, 16),
        ],
        legs: &[
            on(-330, (130, 84), 96, CRAWL_HIND),
            on(220, (130, 88), 96, CRAWL_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Low,
        wide: 100,
        flanks: &[
            (160, 66, -100, 78, 44),
            (400, 76, -100, 78, 44),
            (640, 76, -100, 78, 44),
            (900, 70, -60, 78, 48),
        ],
        kit: &[Kit::Jowls],
        face: 112,
        trunks: &[Drop, Barrel],
        plant: &[Bare],
        flesh: &[Bare],
        odd: &[Bare],
        covers: MUCUS,
    },
    Breed {
        name: "tortoise",
        drawn: true,
        stature: Squat,
        // Tortue grecque 1 à 3 kg, sillonnée 40 à 100, géante 150 à 250.
        life: life(
            NIBBLES,
            (DRY | SHORE | ASH | JUNGLE, COLD),
            (0, 24),
            (500, 500_000),
        ),
        spine: &[
            (250, -400, 100),
            (320, -280, 196),
            (350, -20, 236),
            (318, 230, 200),
            (262, 370, 104),
        ],
        neck: &[(236, 480, 58), (268, 590, 52)],
        skull: 68,
        droop: -120,
        tail: &[(170, -470, 30), (130, -540, 12)],
        legs: &[
            on(-270, (200, 176), 104, STUMP_HIND),
            on(230, (200, 176), 104, STUMP_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Pillar,
        wide: 100,
        flanks: &[
            (120, 112, -460, 50, 30),
            (310, 126, -430, 50, 30),
            (500, 130, -420, 50, 30),
            (690, 126, -430, 50, 30),
            (880, 112, -460, 50, 30),
        ],
        kit: &[],
        face: 62,
        trunks: &[Drop, Barrel],
        plant: &[Short],
        flesh: &[Short],
        odd: &[Short],
        covers: PLATE,
    },
    // Écartées : varan, salamandre.
    Breed {
        name: "monitor",
        drawn: true,
        stature: Sprawled,
        // Varan malais 5 à 25 kg, dragon de Komodo 70 à 90.
        life: life(
            HUNTS,
            (DRY | JUNGLE | SHORE | ASH | MARSH, COLD),
            (20, 55),
            (2_500, 100_000),
        ),
        spine: &[
            (270, -560, 96),
            (285, -320, 132),
            (285, 0, 146),
            (290, 310, 130),
            (315, 480, 100),
        ],
        neck: &[(370, 630, 86), (410, 760, 80)],
        skull: 84,
        droop: -120,
        tail: &[
            (240, -780, 78),
            (200, -1_020, 62),
            (165, -1_280, 46),
            (145, -1_540, 32),
            (135, -1_790, 15),
        ],
        legs: &[
            on(-450, (265, 96), 100, CRAWL_HIND),
            on(360, (265, 100), 100, CRAWL_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Low,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Slab, Barrel],
        plant: &[Wedge, Short],
        flesh: &[Snout, Taper],
        odd: &[Shield, Turret],
        covers: SCALE,
    },
    Breed {
        name: "newt",
        drawn: true,
        stature: Sprawled,
        // Forme de salamandre ; masse d'Eryops, amphibien fossile d'environ 90 kg, et de ses parents plus petits. [E]
        life: life(
            HUNTS,
            (WET | JUNGLE | FOREST, ICE | TUNDRA | DRY | ASH),
            (8, 42),
            (1_000, 100_000),
        ),
        spine: &[
            (230, -480, 96),
            (240, -260, 128),
            (240, 20, 138),
            (245, 280, 134),
            (255, 430, 116),
        ],
        neck: &[(270, 540, 112)],
        skull: 122,
        droop: -40,
        tail: &[
            (215, -680, 82),
            (195, -900, 68),
            (180, -1_130, 48),
            (175, -1_340, 18),
        ],
        legs: &[
            on(-390, (165, 96), 104, NEWT_HIND),
            on(310, (165, 104), 104, NEWT_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Low,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Slab, Drop, Barrel],
        plant: &[Broad, Short],
        flesh: &[Broad, Short],
        odd: &[Stalks],
        covers: MUCUS_OR_WARTS,
    },
    // Ailées : planeur à quatre pattes, coureur ailé, long bec.
    Breed {
        name: "glider",
        // Six membres : aucun vertébré n'en a (décision 301).
        drawn: false,
        stature: Winged,
        // Colugo 1 à 2 kg ; aucun animal n'a quatre pattes et des ailes. Plafond : le plus lourd oiseau volant. [E]
        life: life(
            FORAGES,
            (WOODS | MAQUIS | ASH, NOWHERE),
            (24, 60),
            (600, 20_000),
        ),
        spine: &[
            (760, -420, 80),
            (775, -240, 108),
            (775, 0, 122),
            (790, 220, 134),
            (830, 360, 108),
        ],
        neck: &[(920, 470, 86), (1_000, 560, 76)],
        skull: 82,
        droop: -180,
        tail: &[
            (720, -580, 40),
            (670, -780, 32),
            (640, -980, 26),
            (640, -1_170, 12),
        ],
        legs: &[
            on(-360, (700, 86), 96, PAW_HIND),
            on(270, (720, 90), 92, PAW_FORE),
        ],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Keel],
        plant: &[Gnaw, Wedge],
        flesh: &[Short, Snout],
        odd: &[Shield],
        covers: HAIR,
    },
    Breed {
        name: "soarer",
        drawn: true,
        stature: Winged,
        // Aigle royal 3 à 6 kg, condor 8 à 15, outarde 5 à 18.
        life: life(
            [2, 60, 100],
            (OPEN | DRY | COLD | ASH, NOWHERE),
            (28, 63),
            (1_500, 20_000),
        ),
        spine: &[
            (770, -300, 76),
            (800, -130, 118),
            (840, 60, 132),
            (890, 220, 106),
        ],
        neck: &[(980, 320, 74), (1_080, 400, 60)],
        skull: 70,
        droop: -160,
        tail: &[(750, -440, 54), (735, -590, 34), (730, -720, 14)],
        legs: &[on(-40, (800, 80), 96, BIRD)],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Keel],
        plant: &[Wedge, Taper],
        flesh: &[Snout, Taper],
        odd: &[Siphon],
        covers: FEATHER,
    },
    Breed {
        name: "pelican",
        drawn: true,
        stature: Winged,
        // Pélicans 4 à 13 kg.
        life: life([2, 60, 100], (WET, DESERT), (15, 50), (2_000, 20_000)),
        spine: &[
            (700, -300, 90),
            (770, -120, 134),
            (850, 60, 140),
            (930, 200, 104),
        ],
        neck: &[(1_050, 280, 70), (1_180, 330, 58), (1_290, 390, 52)],
        skull: 62,
        droop: -320,
        tail: &[(650, -420, 60), (610, -540, 20)],
        // Des pattes écartées : un pélican se dandine.
        legs: &[on(-60, (760, 100), 92, BIRD)],
        arms: false,
        foot: Foot::Digitigrade,
        posture: Zigzag,
        wide: 100,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Drop, Barrel],
        plant: &[Taper, Broad],
        flesh: &[Taper],
        odd: &[Siphon],
        covers: FEATHER,
    },
];

/// Bâtis qui marchent redressés (décision 325) : le seul endroit qui le dise. Les autres gardent la loi d'avant.
/// C'est un choix d'allure, à juger sur image, pas une loi de la nature : un tatou, lui, marche plutôt droit.
/// Gardés comme avant : le félin `stalker`, les longs `otter` et `weasel`, les fouisseurs `badger`, `burrower`, `delver`
/// et `tatou` ; les colonnes `bulwark`, `wallower` et `tortoise`, qui ont leur loi ; ceux qui presseraient le pas de plus
/// de 10 % à plat : `hulk`, `prowler`, `hound` et `springer` (chiffres dans la page des allures) ; et, par choix, `rooter`.
const UPRIGHT: [&str; 7] = [
    "courser", "camelid", "browser", "sloper", "grazer", "duiker", "bruin",
];

/// Marche-t-il redressé ? Faux pour un nom inconnu.
pub(super) fn stands_tall(name: &str) -> bool {
    UPRIGHT.contains(&name)
}

/// Le bâti de ce nom, admis au tirage ou non.
pub(super) fn named(name: &str) -> Option<&'static Breed> {
    BREEDS.iter().find(|b| b.name == name)
}

/// Bas et larges : crocodile, crapaud, monstre de Gila. L'Affût seul les porte : trop bas pour une
/// espèce du monde de sa masse.
const LURKERS: &[Breed] = &[
    Breed {
        name: "lurker",
        drawn: false,
        stature: Sprawled,
        // Crocodiles 20 à 500 kg.
        life: life(
            HUNTS,
            (WET | JUNGLE, COLD | DESERT),
            (20, 55),
            (10_000, 1_000_000),
        ),
        spine: &[
            (255, -560, 104),
            (270, -330, 140),
            (270, 0, 150),
            (265, 300, 142),
            (262, 470, 120),
        ],
        neck: &[(262, 590, 108)],
        skull: 112,
        droop: -60,
        tail: &[
            (225, -780, 86),
            (190, -1_010, 68),
            (160, -1_250, 48),
            (140, -1_480, 18),
        ],
        legs: &[
            on(-440, (250, 130), 128, CRAWL_HIND),
            on(350, (250, 134), 120, CRAWL_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Low,
        wide: 135,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Slab, Slab, Drop],
        plant: &[],
        flesh: &[Snout, Taper, Broad],
        odd: &[],
        covers: SCUTE,
    },
    Breed {
        name: "gulper",
        drawn: false,
        stature: Sprawled,
        // Crapaud 0,5 à 2 kg ; Beelzebufo, fossile d'environ 4.
        life: life(
            HUNTS,
            (MARSH | JUNGLE, COLD | DESERT),
            (10, 45),
            (500, 8_000),
        ),
        spine: &[
            (215, -330, 96),
            (250, -170, 142),
            (270, 40, 164),
            (275, 230, 160),
        ],
        neck: &[(270, 330, 150)],
        skull: 152,
        droop: 20,
        tail: &[(190, -430, 50), (170, -520, 20)],
        legs: &[
            on(-230, (240, 130), 140, CRAWL_HIND),
            on(150, (250, 150), 122, CRAWL_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Low,
        wide: 150,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Slab],
        plant: &[],
        flesh: &[Broad, Short],
        odd: &[],
        covers: MUCUS_OR_WARTS,
    },
    Breed {
        name: "creeper",
        drawn: false,
        stature: Sprawled,
        // Monstre de Gila 0,5 à 2 kg.
        life: life(HUNTS, (DRY, COLD), (8, 40), (500, 5_000)),
        spine: &[
            (245, -450, 108),
            (255, -250, 136),
            (255, 20, 142),
            (258, 270, 136),
            (262, 420, 116),
        ],
        neck: &[(266, 520, 104)],
        skull: 116,
        droop: -90,
        tail: &[
            (220, -620, 100),
            (195, -800, 92),
            (180, -960, 62),
            (175, -1_080, 22),
        ],
        legs: &[
            on(-350, (245, 118), 122, CRAWL_HIND),
            on(290, (245, 122), 118, CRAWL_FORE),
        ],
        arms: false,
        foot: Foot::Plantigrade,
        posture: Low,
        wide: 120,
        flanks: &[],
        kit: &[],
        face: 100,
        trunks: &[Slab, Drop, Barrel],
        plant: &[],
        flesh: &[Short, Broad],
        odd: &[],
        covers: SCALE,
    },
];

/// La bête à sabots de la Coureuse, telle qu'avant la spec 045.
const SHORE_COURSER: &Breed = &Breed {
    spine: &[
        (850, -420, 82),
        (856, -250, 116),
        (848, -20, 122),
        (824, 200, 141),
        (848, 372, 114),
    ],
    neck: &[(948, 474, 86), (1_082, 556, 62), (1_200, 612, 54)],
    skull: 60,
    legs: &[
        on(-360, (800, 98), 100, SHORE_HOOF_HIND),
        on(300, (750, 92), 100, SHORE_HOOF_FORE),
    ],
    ..BREEDS[0]
};

/// Le chien de la Coureuse, tel qu'avant la spec 045, pour la même raison.
const SHORE_HOUND: &Breed = &Breed {
    spine: &[
        (880, -430, 78),
        (885, -250, 104),
        (862, 0, 118),
        (815, 230, 152),
        (845, 400, 118),
    ],
    neck: &[(950, 510, 88), (1_050, 600, 74)],
    skull: 80,
    tail: &[
        (850, -520, 34),
        (720, -610, 30),
        (560, -660, 24),
        (420, -700, 13),
    ],
    legs: &[
        on(-380, (800, 92), 100, PAW_HIND),
        on(300, (760, 96), 100, SHORE_PAW_FORE),
    ],
    ..BREEDS[1]
};

/// Le félin, la hyène et le planeur des chasseurs, avec leur ancienne patte avant.
const SHORE_STALKER: &Breed = &Breed {
    legs: &[
        on(-500, (750, 96), 112, PAW_HIND),
        on(340, (730, 100), 112, SHORE_PAW_FORE),
    ],
    ..BREEDS[2]
};
const SHORE_PROWLER: &Breed = &Breed {
    legs: &[
        on(-370, (670, 98), 116, PAW_HIND),
        on(290, (780, 106), 112, SHORE_PAW_FORE),
    ],
    ..BREEDS[14]
};
const SHORE_GLIDER: &Breed = &Breed {
    legs: &[
        on(-360, (700, 86), 96, PAW_HIND),
        on(270, (720, 90), 92, SHORE_PAW_FORE),
    ],
    ..BREEDS[BREEDS.len() - 3]
};

/// Le pélican du chasseur volant, tel qu'avant la spec 045 : pattes moins écartées.
const SHORE_PELICAN: &Breed = &Breed {
    legs: &[on(-60, (760, 84), 92, BIRD)],
    ..BREEDS[BREEDS.len() - 1]
};

/// Les bâtis d'un chasseur de la rive : ceux du monde qui vont à son genre.
pub(super) fn hunting(kind: HunterKind) -> Vec<&'static Breed> {
    match kind {
        HunterKind::Runner => vec![SHORE_COURSER, SHORE_HOUND, SHORE_STALKER, SHORE_PROWLER],
        HunterKind::Ambush => LURKERS.iter().collect(),
        HunterKind::Sky => vec![SHORE_GLIDER, &BREEDS[BREEDS.len() - 2], SHORE_PELICAN],
    }
}

#[cfg(test)]
mod tests {
    use super::super::breed_as_read;
    use super::*;

    /// Les pattes mesurées (`docs/references/bornes-des-vertebres`) : jambe et pied sur la cuisse, avant-bras sur
    /// l'humérus, et les chasseurs de la rive nommés comme leur bâti.
    #[test]
    fn measured_legs_stay_measured() {
        for (breed, shank, foot) in [("strider", 1_090, 500), ("loper", 1_250, 650)] {
            let [femur, tibia, sole] = breed_as_read(breed).unwrap().hind;
            assert!((tibia * 1_000 / femur - shank).abs() < 40, "{breed}");
            assert!((sole * 1_000 / femur - foot).abs() < 40, "{breed}");
        }
        let [femur, tibia, _] = breed_as_read("newt").unwrap().hind;
        assert!((560..=640).contains(&(tibia * 1_000 / femur)));
        for (breed, wanted) in [("hound", 1_000), ("courser", 1_100), ("bruin", 840)] {
            let [humerus, radius] = breed_as_read(breed).unwrap().fore;
            assert!((radius * 1_000 / humerus - wanted).abs() < 40, "{breed}");
        }
        let names = |kind| hunting(kind).iter().map(|b| b.name).collect::<Vec<_>>();
        assert_eq!(
            names(HunterKind::Runner),
            ["courser", "hound", "stalker", "prowler"]
        );
        assert_eq!(names(HunterKind::Sky), ["glider", "soarer", "pelican"]);
    }

    /// Décision 325 : tout bâti du tirage à quatre pattes est d'un côté ou de l'autre, et on l'a choisi.
    #[test]
    fn every_four_legged_breed_has_its_walk() {
        let bent = [
            "stalker", "otter", "weasel", "badger", "burrower", "delver", "tatou", "bulwark",
            "wallower", "tortoise", "hulk", "prowler", "hound", "springer", "rooter",
        ];
        // Pattes étalées ou presque : la marche redressée ne les atteint pas.
        let low = ["hellbender", "monitor", "newt"];
        for breed in BREEDS.iter().filter(|b| b.drawn && b.legs.len() == 2) {
            let crouched = bent.contains(&breed.name) || low.contains(&breed.name);
            assert!(stands_tall(breed.name) != crouched, "{}", breed.name);
        }
        assert!(UPRIGHT.iter().all(|name| named(name).is_some()));
    }

    /// Décision 326 : debout, le genou d'un sabot léger est ouvert comme celui d'une antilope, ni plié ni raide.
    #[test]
    fn a_light_hoofed_beast_stands_on_an_open_knee() {
        let at = |k: usize| HOOF_HIND[k].0.map(f64::from);
        let way = |from: usize, to: usize| [0, 1, 2].map(|axis| at(to)[axis] - at(from)[axis]);
        let dot = |a: [f64; 3], b: [f64; 3]| a.iter().zip(b).map(|(x, y)| x * y).sum::<f64>();
        let (thigh, shank) = (way(1, 0), way(1, 2));
        let cosine = dot(thigh, shank) / (dot(thigh, thigh) * dot(shank, shank)).sqrt();
        let knee = cosine.acos().to_degrees();
        assert!((113.0..=117.0).contains(&knee), "{knee:.1}");
    }

    /// Spec 045, règle 1 : le pied sur le fémur, tarse compris, d'un sabot léger, puis lourd, puis d'un tapir.
    #[test]
    fn a_hoofed_foot_has_a_real_length() {
        let slender = [
            "courser", "camelid", "browser", "sloper", "grazer", "duiker",
        ];
        let light = slender.map(|b| (b, 1_100..=1_350)).into_iter();
        for (breed, wanted) in light.chain([("hulk", 750..=1_000), ("rooter", 470..=550)]) {
            let [femur, _, foot] = breed_as_read(breed).unwrap().hind;
            let share = foot * 1_000 / femur;
            assert!(wanted.contains(&share), "{breed}: {share}");
        }
    }
}
