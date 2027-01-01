//! Quatre plans de corps qui ne doivent rien au coureur à longue queue de [`crate::samples`] :
//!
//! - l'éventail : corps en goutte, quatre pattes grêles, deux paires de voiles en éventail portées
//!   par des rayons, qui se referment le long du dos ;
//! - la dalle : bas, large, pattes écartées et palmées, queue en lame ; il nage ;
//! - les échasses : un tronc court très haut, le cou court plongeant ;
//! - le chapelet : tronc en perles, cinq paires de pattes.
//!
//! L'éventail a un cou et un crâne, aux proportions d'un bâti de la faune de même masse (spec 047) ;
//! les trois autres ont encore un avant sans museau ([`crate::fronts`]). Le reste du corps n'en dépend pas.
//!
//! Ce que chacun sait faire n'est écrit nulle part : [`creature_core::Capabilities`] le déduit.

use crate::fronts::{Front, STALK};
use crate::samples::{muscle, rebuilt, Build, Draft};
use creature_core::cell::{self, presets, CellRecipe, CellStats};
use creature_core::head::{main_eye, normal_eye_mm, HeadGene, HeadType};
use creature_core::part::PART_SIZE_RANGE;
use creature_core::tissue::{Foot, Joint, Organ, OrganKind, Veil, VeilKind};
use creature_core::{Recipe, RecipeError, SegmentKind};

const LIMB: SegmentKind = SegmentKind::Limb;

/// Un rayon d'éventail : direction, longueur.
type Ray = ([i32; 3], u16);
/// Un os de bras : direction, longueur, rayons, largeur de voile.
type Arm = ([i32; 3], u16, (u16, u16), u16);

impl Draft {
    /// Voile en éventail : un bras dédoublé, puis des rayons qui partent tous de son bout. Le
    /// premier rayon est le bord d'attaque ; il a deux phalanges, la seconde longue de `tip`.
    /// `flank` : écart au bout entre le dernier rayon et le flanc.
    pub(crate) fn fan(
        &mut self,
        on: (usize, u8),
        arm: &[Arm],
        rays: &[Ray],
        (tip, flank): (u16, u16),
        bulk: u8,
    ) {
        let mut at = on;
        for (k, (way, length, radii, chord)) in arm.iter().enumerate() {
            let i = self.add(LIMB, at, *way, *length, *radii);
            let s = &mut self.segments[i];
            s.mirrored = k == 0;
            s.tissue.joint = if k == 0 { Joint::Ball } else { Joint::Hinge };
            s.tissue.bone = 150;
            s.tissue.push = muscle(if k == 0 { bulk } else { 40 }, 60, 90, 60);
            s.tissue.pull = muscle(if k == 0 { bulk / 4 } else { 20 }, 60, 90, 60);
            s.tissue.veil = Some(membrane(*chord, *chord));
            at = (i, 255);
        }
        let wrist = at;
        // Vecteur de chaque rayon, en mm ; le premier compte sa seconde phalange.
        let reach = |k: usize| {
            let (way, length) = &rays[k];
            let norm = i64::from(way.iter().map(|c| c * c).sum::<i32>()).isqrt();
            let whole = i64::from(*length) + if k == 0 { i64::from(tip) } else { 0 };
            way.map(|c| i64::from(c) * whole / norm)
        };
        // Largeur du gène : celle qui donne l'aire du triangle tendu jusqu'au rayon suivant,
        // plus le galbe du bord libre. Le dernier rayon garde l'écart du flanc.
        let gap = |k: usize| {
            if k + 1 == rays.len() {
                return flank;
            }
            let (a, b) = (reach(k), reach(k + 1));
            let cross = [
                a[1] * b[2] - a[2] * b[1],
                a[2] * b[0] - a[0] * b[2],
                a[0] * b[1] - a[1] * b[0],
            ];
            let twice = cross.iter().map(|c| c * c).sum::<i64>().isqrt();
            let long = a.iter().map(|c| c * c).sum::<i64>().isqrt();
            (twice * 106 / (100 * long)) as u16
        };
        for (k, (way, length)) in rays.iter().enumerate() {
            let thick = if k == 0 { 9 } else { 6 };
            let wide = gap(k);
            if k > 0 || tip == 0 {
                self.ray(wrist, *way, *length, (thick, 4), (0, wide));
                continue;
            }
            // Triangle partagé entre les deux phalanges du bord d'attaque.
            let middle = (u32::from(wide) * u32::from(*length) / u32::from(*length + tip)) as u16;
            let i = self.ray(wrist, *way, *length, (thick, 5), (0, middle));
            let bent = [way[0], way[1], way[2] - 250];
            self.ray((i, 255), bent, tip, (5, 3), (middle, wide));
        }
    }

    fn ray(
        &mut self,
        at: (usize, u8),
        way: [i32; 3],
        length: u16,
        radii: (u16, u16),
        chord: (u16, u16),
    ) -> usize {
        let i = self.add(LIMB, at, way, length, radii);
        let tissue = &mut self.segments[i].tissue;
        tissue.bone = 200;
        tissue.push = muscle(4, 60, 90, 60);
        tissue.pull = muscle(4, 60, 90, 60);
        tissue.veil = Some(membrane(chord.0, chord.1));
        i
    }

    /// Pose une voile et des griffes sur les derniers segments ajoutés, qui forment un pied.
    fn web(&mut self, width: u16) {
        let foot = self.segments.len() - 1;
        self.segments[foot].tissue.veil = Some(Veil {
            kind: VeilKind::Web,
            width_start: width / 3,
            width_end: width,
        });
    }
}

const fn membrane(width_start: u16, width_end: u16) -> Veil {
    Veil {
        kind: VeilKind::Membrane,
        width_start,
        width_end,
    }
}

/// L'éventail. Léger, tout en voiles : il décolle et tient l'air.
pub fn fan_wing() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(70, 45, 150, 170), muscle(24, 60, 128, 60), 96);
    let rump = d.axis((0, 0), 60, 170, (36, 56));
    let back = d.axis((rump, 255), 90, 170, (56, 70));
    let chest = d.axis((back, 255), 160, 210, (70, 60));
    // Un cou mince et dressé, puis une tête plus grosse que lui : ronde derrière l'œil, comme une roussette.
    let neck = d.axis((chest, 255), 1_400, 84, (44, 27));
    let nape = d.axis((neck, 255), 2_600, 74, (27, 21));
    let head = d.axis((nape, 255), -300, 150, (40, 22));
    d.tail(rump, 4, 120, (30, 6), 60);
    // Une vessie de gaz allège le milieu du corps ; la poitrine garde ses muscles.
    d.segments[back].tissue.organ = Some(Organ {
        kind: OrganKind::GasSac,
        size: 130,
    });
    let blade = d.segments.len() - 1;
    d.segments[blade].tissue.veil = Some(Veil {
        kind: VeilKind::Fin,
        width_start: 30,
        width_end: 170,
    });
    for (on, way) in [((rump, 120), -260), ((back, 200), 260)] {
        d.limb(
            on,
            &[
                ([1_000, -500, way / 2], 60, (38, 32)),
                ([420, -1_000, way + 260], 180, (30, 17)),
                ([60, -1_000, way - 460], 200, (17, 11)),
                ([60, -260, 1_000], 60, (12, 8)),
            ],
            Foot::Digitigrade,
        );
    }
    d.fan(
        (chest, 40),
        &[
            ([1_000, 560, -80], 230, (30, 18), 330),
            ([1_000, 160, 330], 300, (18, 11), 480),
        ],
        &[
            ([1_000, 20, 160], 800),
            ([1_000, 0, -330], 1_120),
            ([1_000, -20, -900], 1_010),
            ([560, -30, -1_000], 860),
            ([130, -40, -1_000], 700),
        ],
        (640, 420),
        255,
    );
    d.fan(
        (rump, 60),
        &[([1_000, 420, -260], 130, (18, 10), 170)],
        &[
            ([1_000, 60, -420], 420),
            ([820, 20, -1_000], 400),
            ([300, 0, -1_000], 340),
        ],
        (0, 150),
        60,
    );
    // L'œil est dans l'orbite, [`eyed`] lui donne sa taille. La bouche garde la bouchée du corps d'avant le crâne :
    // elle règle la vitesse à manger.
    let parts = vec![d.jaws(head, 205, 55), d.eye((head, 113), 40, 100, true)];
    let head = HeadGene {
        kind: HeadType::Fox,
        nuance: 0,
    };
    eyed(
        Recipe::with_parts(d.segments, parts, None)?.with_head(Some(head)),
        0,
    )
}

/// L'œil hérité de chaque plan, en % de l'œil normal de son crâne : une roussette a de grands yeux, et ils rendent
/// une part de la vue de nuit perdue avec les pédoncules. Sans effet sur un corps sans type de tête.
const HEIR_EYES_PC: [u32; 4] = [130, 100, 100, 100];

/// Le corps de ce plan avec l'œil de son crâne. Un corps sans type de tête n'y change rien.
fn eyed(body: Recipe, family: usize) -> Result<Recipe, RecipeError> {
    let (Some(main), Some(size)) = (main_eye(&body), normal_eye_mm(&body)) else {
        return Ok(body);
    };
    let mut parts = body.parts().to_vec();
    let size = (u32::from(size) * HEIR_EYES_PC[family] + 50) / 100;
    parts[main].size = (size as u16).max(PART_SIZE_RANGE.0);
    body.remade(body.segments().to_vec(), parts)
}

/// D'où se tirent les nuances du visage : la cellule seule, que La Trame ne change pas. Jamais 0.
fn nuance_of(cell: &CellRecipe) -> u8 {
    let mark = (cell::encode(cell).iter()).fold(0x811C_9DC5_u32, |mark, byte| {
        (mark ^ u32::from(*byte)).wrapping_mul(0x0100_0193)
    });
    ((mark ^ (mark >> 16)) % 255 + 1) as u8
}

/// Le plan de l'Aplomb : une faux. Une seule paire de voiles, longues et pointues, un bréchet
/// profond, et une longue queue en fouet à la place des voiles arrière de l'éventail.
fn sickle() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(70, 45, 150, 170), muscle(24, 60, 128, 60), 96);
    let rump = d.axis((0, 0), 60, 170, (36, 56));
    let back = d.axis((rump, 255), 90, 170, (56, 70));
    let chest = d.axis((back, 255), 160, 210, (82, 64));
    let nape = d.axis((chest, 255), 120, 52, (64, 59));
    let head = d.axis((nape, 255), 0, 52, (59, 55));
    d.tail(rump, 7, 150, (30, 5), 40);
    // Une vessie de gaz allège le milieu du corps ; la poitrine garde ses muscles.
    d.segments[back].tissue.organ = Some(Organ {
        kind: OrganKind::GasSac,
        size: 130,
    });
    let blade = d.segments.len() - 1;
    d.segments[blade].tissue.veil = Some(Veil {
        kind: VeilKind::Fin,
        width_start: 30,
        width_end: 170,
    });
    for (on, way) in [((rump, 120), -260), ((back, 200), 260)] {
        d.limb(
            on,
            &[
                ([1_000, -500, way / 2], 60, (38, 32)),
                ([420, -1_000, way + 260], 180, (30, 17)),
                ([60, -1_000, way - 460], 200, (17, 11)),
                ([60, -260, 1_000], 60, (12, 8)),
            ],
            Foot::Digitigrade,
        );
    }
    d.fan(
        (chest, 40),
        &[
            ([1_000, 560, -80], 230, (30, 18), 330),
            ([1_000, 160, 330], 300, (18, 11), 480),
        ],
        &[
            ([1_000, 20, 120], 840),
            ([1_000, 0, -300], 1_080),
            ([1_000, -20, -820], 900),
            ([560, -30, -1_000], 760),
            ([130, -40, -1_000], 620),
        ],
        (660, 440),
        255,
    );
    // Deux yeux au bout de pédoncules, un petit au milieu ; pas de tête marquée.
    let stalk = (32, 235);
    d.grow_front(Front::Stalks, head, 0, stalk, 0);
    let parts = vec![
        d.mouth(head, 130, 118),
        d.eye((head, STALK / 2), stalk.0, 68, true),
        d.eye((head, 90), 0, 34, false),
    ];
    Recipe::with_parts(d.segments, parts, None)
}

/// La dalle. Des lobes soudés élargissent le tronc ; une couronne de rayons charnus entoure
/// la bouche, et cinq yeux affleurent sur le dos.
pub fn slab() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(120, 70, 100, 60), muscle(60, 60, 110, 60), 120);
    let rear = d.axis((0, 0), 40, 260, (120, 168));
    let middle = d.axis((rear, 255), 20, 300, (168, 178));
    let front = d.axis((middle, 255), 0, 260, (178, 150));
    let head = d.axis((front, 255), -60, 150, (150, 124));
    d.tail(rear, 5, 190, (112, 26), 40);
    let count = d.segments.len();
    for segment in &mut d.segments {
        let tissue = &mut segment.tissue;
        (tissue.push.bulk, tissue.pull.bulk) = (55, 55);
    }
    for (k, start, end) in [(3, 40, 150), (2, 150, 300), (1, 300, 330)] {
        d.segments[count - k].tissue.veil = Some(Veil {
            kind: VeilKind::Fin,
            width_start: start,
            width_end: end,
        });
    }
    // Lobes du flanc : de la chair portée par la colonne, sans articulation.
    for (on, reach, radii) in [
        ((rear, 150), 190, (118, 62)),
        ((middle, 128), 250, (142, 70)),
        ((front, 110), 200, (128, 60)),
    ] {
        let i = d.add(LIMB, on, [1_000, -60, 0], reach, radii);
        d.segments[i].mirrored = true;
        d.segments[i].tissue.joint = Joint::Fused;
    }
    for (on, way) in [((rear, 90), -520), ((front, 170), 420)] {
        d.limb(
            on,
            &[
                ([1_000, -260, way / 3], 270, (92, 78)),
                ([1_000, 160, way], 270, (82, 56)),
                ([360, -1_000, way / 3], 330, (56, 34)),
                ([420, -60, 1_000 + way / 2], 150, (42, 26)),
            ],
            Foot::Plantigrade,
        );
        d.web(300);
    }
    d.grow_front(Front::Star, head, -60, (0, 0), 5);
    let parts = vec![
        d.mouth(head, 255, 118),
        d.eye((front, 225), 34, 27, true),
        d.eye((front, 170), 0, 34, false),
        d.eye((front, 100), 26, 22, true),
    ];
    Recipe::with_parts(d.segments, parts, None)
}

/// Les échasses. Le corps passe au-dessus des herbes ; un mât y porte trois yeux. Pas de tête : le
/// tronc se referme entre les pattes de devant, la bouche au bout, tournée vers le sol.
pub fn stilts() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(80, 40, 170, 70), muscle(60, 60, 128, 60), 170);
    let rump = d.axis((0, 0), 520, 240, (150, 205));
    let dome = d.axis((rump, 255), 60, 250, (205, 200));
    let brow = d.axis((dome, 255), -520, 220, (200, 128));
    let nape = d.axis((brow, 255), -1_100, 100, (106, 84));
    let head = d.axis((nape, 255), -1_500, 84, (84, 70));
    d.tail(rump, 2, 110, (90, 24), -420);
    for (on, way) in [((rump, 90), -420), ((brow, 40), 380)] {
        d.limb(
            on,
            &[
                ([1_000, 60, way / 3], 150, (128, 108)),
                ([420, -1_000, way + 340], 620, (110, 52)),
                ([60, -1_000, way - 420], 700, (52, 34)),
                ([-60, -1_000, 60], 330, (34, 28)),
                ([40, -120, 1_000], 120, (36, 24)),
            ],
            Foot::Unguligrade,
        );
    }
    let mast = d.mast((dome, 40), 150, 78);
    // De la chair qui porte des yeux, pas un moteur.
    let tissue = &mut d.segments[mast].tissue;
    (tissue.push.bulk, tissue.pull.bulk) = (0, 0);
    let parts = vec![
        d.mouth(head, 255, 165),
        d.eye((mast, 180), 62, 92, true),
        d.eye((mast, 180), 0, 98, false),
    ];
    Recipe::with_parts(d.segments, parts, None)
}

/// Le chapelet : des perles de chair pincées aux jointures, une paire de pattes par perle, et un
/// bouclier en croissant devant.
pub fn beads() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(130, 60, 120, 100), muscle(60, 60, 110, 60), 120);
    let sizes = [96, 128, 146, 140, 118];
    let mut at = (0, 0);
    let mut pearls = Vec::new();
    for (k, size) in sizes.into_iter().enumerate() {
        // Le dos monte puis redescend : l'arche tient le ventre loin du sol.
        let rise = 220 - 110 * k as i32;
        let swell = d.axis(at, rise, 105, (size * 5 / 10, size));
        let pinch = d.axis((swell, 255), rise, 105, (size, size * 5 / 10));
        pearls.push(swell);
        at = (pinch, 255);
    }
    let head = d.axis(at, -160, 92, (60, 84));
    d.tail(0, 2, 120, (46, 10), 420);
    for (k, on) in pearls.into_iter().enumerate() {
        let way = 230 * (k as i32 - 2);
        d.limb(
            (on, 240),
            &[
                ([1_000, -120, way / 2], 110, (64, 52)),
                ([1_000, 620, way], 260, (52, 32)),
                ([460, -1_000, way / 2], 560 - 10 * k as u16, (34, 17)),
                ([600, -80, 520 + way], 80, (21, 14)),
            ],
            Foot::Plantigrade,
        );
    }
    // Cinq yeux en arc sur le croissant, la bouche dessous.
    d.grow_front(Front::Shield, head, -160, (0, 0), 0);
    let parts = vec![
        d.mouth(head, 130, 145),
        d.eye((head, 70), 44, 56, true),
        d.eye((head, 120), 0, 60, false),
        d.eye((head, 100), 24, 40, true),
    ];
    Recipe::with_parts(d.segments, parts, None)
}

/// Dans l'ordre des touches 4 à 7 de `locomotion_proof`.
pub fn all() -> Result<[Recipe; 4], RecipeError> {
    Ok([fan_wing()?, slab()?, stilts()?, beads()?])
}

/// Taille de chaque plan pour une héritière d'une vingtaine de kilos, en millièmes, dans l'ordre de [`all`].
/// Écrite ici seulement : Godot la lit par `CreatureBody.heir_size` (spec 047, règle 8).
pub const HEIR_SIZES: [i32; 4] = [1_000, 440, 420, 620];
/// Écart au modèle, en millièmes, à partir duquel un trait de la cellule change le plan de corps.
const TURN: i32 = 250;
const HUNTER_SIZE: u32 = 520;

/// Le plan de corps que la cellule laisse à la créature, et ce corps. Le trait le plus marqué
/// décide : de grosses réserves donnent la dalle, un métabolisme vif les échasses, une cellule
/// étirée le chapelet ; une cellule ordinaire ou poussée par ses flagelles, l'éventail qui vole.
/// Fonction pure : même cellule, même corps. C'est [`crate::compose`] sans aucun choix.
pub fn heir(cell: &CellRecipe) -> Result<(usize, Recipe), RecipeError> {
    let (own, model) = (CellStats::of(cell), CellStats::of(&presets::player()));
    let lean = |own: i32, model: i32| {
        let ratio = i64::from(own) * 1_000 / i64::from(model.max(1));
        (ratio.min(4_000) as i32 - 1_000).max(-1_000)
    };
    let thrust = |s: &CellStats| s.beaters.iter().map(|b| b.strength).sum::<i32>();
    let slim = |s: &CellStats| s.drag_side * 1_000 / s.drag_forward.max(1);
    let traits = [
        lean(thrust(&own), thrust(&model)),
        lean(own.reserve, model.reserve),
        lean(own.ember, model.ember),
        lean(slim(&own), slim(&model)),
    ];
    let mut family = 0;
    for (i, strength) in traits.iter().enumerate() {
        if *strength >= TURN && (*strength > traits[family] || traits[family] < TURN) {
            family = i;
        }
    }
    let size = |pm: i32| (HEIR_SIZES[family] * (1_000 + pm) / 1_000) as u32;
    let bend = |value: i32, reach: i32| value.clamp(-1_000, 1_000) * reach / 1_000;
    let model = &all()?[family];
    let body = rebuilt(
        model,
        &Build {
            trunk: size(bend(traits[3], 40)),
            girth: size(bend(traits[1], 40)),
            legs: size(bend(traits[0], 40)),
            drive: (1_000 + bend(traits[0], 60)) as u32,
            fast: (1_000 + bend(traits[2], 80)) as u32,
        },
    )?;
    let head = body.head().map(|own| HeadGene {
        nuance: nuance_of(cell),
        ..own
    });
    Ok((family, eyed(body.with_head(head), family)?))
}

/// Le plan de la Coureuse : un trait horizontal. Bassin étroit, taille pincée, poitrail profond
/// porté en avant, longue queue raide en balancier ; le mât se dresse au-dessus des épaules.
/// Rien du dôme des échasses : on la reconnaît de loin à sa ligne couchée.
fn dart() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(80, 40, 170, 70), muscle(60, 60, 128, 60), 170);
    let rump = d.axis((0, 0), 140, 300, (92, 142));
    let loin = d.axis((rump, 255), 40, 320, (142, 118));
    let chest = d.axis((loin, 255), -60, 330, (118, 190));
    let brow = d.axis((chest, 255), -460, 200, (190, 116));
    let head = d.axis((brow, 255), -1_200, 90, (100, 70));
    d.tail(rump, 5, 250, (104, 20), 90);
    for (on, way) in [((rump, 110), -420), ((chest, 170), 380)] {
        d.limb(
            on,
            &[
                ([1_000, 60, way / 3], 150, (128, 108)),
                ([420, -1_000, way + 340], 620, (110, 52)),
                ([60, -1_000, way - 420], 700, (52, 34)),
                ([-60, -1_000, 60], 330, (34, 28)),
                ([40, -120, 1_000], 120, (36, 24)),
            ],
            Foot::Unguligrade,
        );
    }
    let mast = d.mast((chest, 200), 190, 150);
    let tissue = &mut d.segments[mast].tissue;
    (tissue.push.bulk, tissue.pull.bulk) = (0, 0);
    let parts = vec![
        d.mouth(head, 255, 165),
        d.eye((mast, 180), 62, 92, true),
        d.eye((mast, 180), 0, 98, false),
    ];
    Recipe::with_parts(d.segments, parts, None)
}

/// Le plan de l'Affût : un rocher. Dos en bosse haute, moignon de queue en lame, pattes courtes
/// palmées sous le corps, et une couronne de sept rayons devant. Rien de la dalle plate et longue.
fn boulder() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(120, 70, 100, 60), muscle(60, 60, 110, 60), 120);
    let rear = d.axis((0, 0), 520, 230, (124, 236));
    let hump = d.axis((rear, 255), 60, 250, (236, 262));
    let front = d.axis((hump, 255), -380, 250, (262, 172));
    let head = d.axis((front, 255), 160, 140, (172, 128));
    d.tail(rear, 3, 150, (108, 24), -160);
    let count = d.segments.len();
    for segment in &mut d.segments {
        let tissue = &mut segment.tissue;
        (tissue.push.bulk, tissue.pull.bulk) = (55, 55);
    }
    for (k, start, end) in [(2, 60, 260), (1, 260, 300)] {
        d.segments[count - k].tissue.veil = Some(Veil {
            kind: VeilKind::Fin,
            width_start: start,
            width_end: end,
        });
    }
    for (on, way) in [((rear, 110), -520), ((front, 150), 420)] {
        d.limb(
            on,
            &[
                ([1_000, -260, way / 3], 250, (96, 80)),
                ([1_000, 160, way], 230, (84, 58)),
                ([360, -1_000, way / 3], 330, (58, 36)),
                ([420, -60, 1_000 + way / 2], 150, (44, 28)),
            ],
            Foot::Plantigrade,
        );
        d.web(300);
    }
    d.grow_front(Front::Star, head, 160, (0, 0), 7);
    let parts = vec![
        d.mouth(head, 255, 118),
        d.eye((hump, 225), 34, 30, true),
        d.eye((hump, 150), 0, 36, false),
        d.eye((front, 120), 26, 24, true),
    ];
    Recipe::with_parts(d.segments, parts, None)
}

/// La chasseuse (la Coureuse) : son plan à elle, à la taille d'une bête qui court après une
/// vingtaine de kilos.
pub fn hunter() -> Result<Recipe, RecipeError> {
    // Tout en endurance : elle court un peu plus vite qu'une héritière, pas deux fois.
    rebuilt(
        &dart()?,
        &Build {
            drive: 450,
            fast: 0,
            ..Build::uniform(HUNTER_SIZE)
        },
    )
}

/// L'Affût : son plan à lui, une cinquantaine de kilos. Rapide dans l'eau, lent à terre.
pub fn ambusher() -> Result<Recipe, RecipeError> {
    rebuilt(&boulder()?, &Build::uniform(600))
}

/// L'Aplomb : son plan à lui, assez grand pour emporter une proie de vingt kilos.
pub fn plunger() -> Result<Recipe, RecipeError> {
    rebuilt(&sickle()?, &Build::uniform(1_350))
}

#[cfg(test)]
mod tests {
    use super::*;
    use creature_core::Layout;

    /// Antennes et leurre suivent la longueur de la tête (`organs_heritage.gd`). Un crâne est trois fois plus
    /// long que les avants d'avant : ramenés par `ORGAN_SPAN`, ils gardent leur taille.
    #[test]
    fn a_skull_does_not_stretch_the_organs() {
        let organs = include_str!("../../../godot/creature/scripts/organs_heritage.gd");
        let told = organs.split("const ORGAN_SPAN := ").nth(1).unwrap();
        let span: f64 = told.lines().next().unwrap().trim().parse().unwrap();
        for (body, size) in all().unwrap().iter().zip(HEIR_SIZES) {
            if body.head().is_none() {
                continue;
            }
            let layout = Layout::of(body);
            let skull = layout.segments()[layout.head()].length;
            let long = f64::from(skull) * f64::from(size) * 0.001 * span;
            // 52 mm sur le premier éventail.
            assert!((45.0..=70.0).contains(&long), "{skull} mm: {long}");
        }
    }
}
