//! Ce qu'on mesure sur un corps fini, et les bornes de la note 2 (`2-vertebres-terrestres-oiseaux.md`).
//! En flottants : rien d'ici ne retourne au tirage.

use creature_core::tissue::Foot;
use creature_core::{Body, Layout, PlacedSegment, SegmentKind};
use creature_mesh::fauna::{breed_as_read, Front, Quirk, Stature};
use creature_mesh::rig::BodyPlan;
use creature_mesh::species::{Habitat, Species};
use creature_mesh::Skeleton;

/// Les rapports relevés, dans l'ordre des colonnes.
pub const RATIOS: [&str; 21] = [
    "patte_J",
    "metatarse_femur",
    "tete_tronc_long",
    "tete_tronc_haut",
    "tronc_long_epais",
    "cou_tronc",
    "cou_patte",
    "tibia_epais_long",
    "femur_os_epais_long",
    "charge_cou",
    "garde_tronc",
    "etire_patte",
    "etire_tronc",
    "etire_cuisse",
    "etire_patte_tronc",
    "envergure_rapport",
    "envergure_attendue",
    "charge_alaire",
    "allongement",
    "avant_bras_humerus",
    "etire_avant",
];

#[derive(Clone, Debug)]
pub struct Measures {
    pub foot: Foot,
    pub legs: u32,
    /// Pied de l'animal lu, avant ce que le sol mou en fait.
    pub hoofed_plan: bool,
    pub head: String,
    pub mass_kg: f64,
    /// Dans l'ordre de [`RATIOS`] ; `None` : sans objet pour cette bête.
    pub ratios: [Option<f64>; RATIOS.len()],
}

impl Measures {
    pub fn get(&self, name: &str) -> Option<f64> {
        let at = RATIOS.iter().position(|r| *r == name);
        self.ratios[at.expect("a known ratio")]
    }

    /// Pied et nombre de pattes : une patte d'oiseau ne se juge pas comme une patte de chien.
    pub fn group(&self) -> String {
        let foot = match self.foot {
            Foot::Unguligrade => "sabot",
            Foot::Digitigrade => "doigts",
            Foot::Plantigrade => "plante",
        };
        format!("{foot}, {} pattes", self.legs)
    }

    /// `Err` si le corps n'a pas le squelette que `framed_trunk`, `framed_head` et `framed_leg` écrivent.
    pub fn of(s: &Species) -> Result<Self, String> {
        let told = |what: &str| format!("{} {} : {what}", s.breed, s.seed);
        let read = breed_as_read(s.breed).ok_or_else(|| told("bâti inconnu"))?;
        let (layout, skeleton) = (Layout::of(&s.recipe), Skeleton::of(&s.recipe));
        let all = layout.segments();
        let body = Body::of(&s.recipe);

        // De la croupe au bout du museau.
        let is_axis = |i: &usize| all[*i].kind == SegmentKind::Axis;
        let tip = (0..all.len())
            .filter(is_axis)
            .max_by_key(|i| all[*i].end[2]);
        let tip = tip.ok_or_else(|| told("aucun axe"))?;
        let mut spine: Vec<usize> = std::iter::successors(Some(tip), |i| all[*i].parent).collect();
        spine.reverse();
        // Chaque anneau coupe un os du tronc en deux ; une trompe ajoute deux maillons.
        let trunk_bones = read.bones.0 * if s.quirk == Quirk::Rings { 2 } else { 1 };
        let nose = if s.front == Front::Siphon { 2 } else { 0 };
        if spine.len() != trunk_bones + read.bones.1 + 1 + nose {
            return Err(told(&format!("{} os d'axe", spine.len())));
        }
        let (trunk, rest) = spine.split_at(trunk_bones);
        let (neck, head) = rest.split_at(read.bones.1);
        let long = |bones: &[usize]| bones.iter().map(|i| f64::from(all[*i].length)).sum::<f64>();
        let girth = |bones: &[usize]| {
            let wide = |i: &usize| all[*i].radius_start.max(all[*i].radius_end);
            2.0 * f64::from(bones.iter().map(wide).max().unwrap_or(0))
        };
        let (trunk_long, trunk_deep) = (long(trunk), girth(trunk));

        // La première patte du plan de l'animation est la plus en arrière.
        let plan = BodyPlan::read(&s.recipe, &skeleton).map_err(|e| told(&format!("{e:?}")))?;
        let hind = &plan.legs[0];
        let metapod = hind.metapod.ok_or_else(|| told("patte sans métatarse"))?;
        let [femur, tibia, foot] = [hind.upper, hind.lower, metapod].map(|i| &all[i]);
        let leg = f64::from(femur.length + tibia.length + foot.length);
        let thick = |b: &PlacedSegment| f64::from(b.radius_start + b.radius_end);
        // La part d'os d'un segment, comme `Body` la compte.
        let bone = f64::from(s.recipe.segments()[femur.source].tissue.bone) / 255.0;

        // Tête et cou en part de la chair, à volume égal : la charge que la nuque porte (note 2, § 6).
        let volume = |b: &PlacedSegment| {
            let (a, z) = (f64::from(b.radius_start), f64::from(b.radius_end));
            f64::from(b.length) * (a * a + a * z + z * z)
        };
        let whole: f64 = all.iter().map(volume).sum();
        let share =
            |bones: &[usize]| 100.0 * bones.iter().map(|i| volume(&all[*i])).sum::<f64>() / whole;
        let reach = long(neck) / trunk_long;
        let load = share(head) * reach + share(neck) * reach / 2.0;

        let floor = f64::from(layout.bounds().0[1]);
        let belly = trunk.iter().flat_map(|i| {
            let b = &all[*i];
            [b.start[1] - b.radius_start, b.end[1] - b.radius_end]
        });
        let belly = f64::from(belly.min().unwrap_or(0)) - floor;

        let mass_kg = s.mass_g as f64 / 1_000.0;
        let winged = s.veils > 0;
        let span = body.wing_span_mm as f64 / 1_000.0;
        let area = body.wing_area_mm2 as f64 / 1e6;
        let wing = |v: f64| (winged && area > 0.0).then_some(v);
        // En rayons du tronc, l'unité où le bâti est écrit.
        let own = |v: f64, read: i32| v / (trunk_deep / 2.0) * 1_000.0 / f64::from(read);
        let (leg_by, trunk_by) = (
            own(leg, read.hind.iter().sum()),
            own(trunk_long, read.trunk),
        );
        // La patte avant d'une bête à quatre pattes : la dernière du plan.
        let forearm = (s.legs == 4 && read.fore[0] > 0).then(|| {
            let fore = plan.legs.last().expect("four legs");
            f64::from(all[fore.lower].length) / f64::from(all[fore.upper].length)
        });
        let lofty = mass_kg.powf(0.35);
        let ratios = [
            Some(leg / 10.0 / mass_kg.cbrt()),
            Some(f64::from(foot.length) / f64::from(femur.length)),
            Some(long(head) / trunk_long),
            Some(girth(head) / trunk_deep),
            Some(trunk_long / trunk_deep),
            Some(reach),
            Some(long(neck) / leg),
            Some(thick(tibia) / f64::from(tibia.length)),
            Some(thick(femur) * bone / f64::from(femur.length)),
            Some(load),
            Some(belly / trunk_deep),
            Some(leg_by),
            Some(trunk_by),
            Some(own(thick(femur) / 2.0, read.thigh)),
            Some(leg_by / trunk_by),
            wing(span / lofty),
            wing(span / lofty / 1.12),
            wing(mass_kg * 9.81 / area),
            wing(span * span / area),
            forearm,
            forearm.map(|v| v * f64::from(read.fore[0]) / f64::from(read.fore[1])),
        ];
        Ok(Self {
            foot: s.recipe.segments()[all[hind.paw].source].tissue.foot,
            legs: s.legs,
            hoofed_plan: read.foot == Foot::Unguligrade,
            head: skeleton.head.map_or_else(
                || "aucune".into(),
                |face| format!("{:?}/{:?}", face.kind, face.form),
            ),
            mass_kg,
            ratios,
        })
    }
}

/// Une borne de la note 2 qu'un corps ne tient pas.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Broken {
    /// J hors de 8 à 22 ; au plus 13 au-delà d'une tonne.
    Leg,
    /// Métatarse / fémur au-delà de 0,5 sans sabot (note), de 0,7 ou de 1,42 avec sabot (ajusté).
    Canon,
    /// Os du fémur plus fin que 0,07 fois sa longueur.
    Bone,
    /// Avant-bras hors de 0,55 à 1,35 humérus.
    Forearm,
    /// Cou de plus d'une fois et demie la patte, à terre.
    Neck,
    /// Tête trop lourde pour le cou.
    Head,
    /// Envergure à plus de deux écarts types de 1,12·M^0,35.
    Span,
    /// Charge alaire au-delà de 245 N/m².
    Load,
    /// Allongement hors de 3 à 15.
    Aspect,
    /// Oiseau volant de plus de 20 kg.
    Flyer,
    /// Fouisseur de plus de 80 kg.
    Digger,
    /// Pattes écartées : au-delà de 100 kg, ou ventre à plus d'une demi-profondeur du sol.
    Sprawl,
}

impl Broken {
    pub const ALL: [Self; 12] = [
        Self::Leg,
        Self::Canon,
        Self::Bone,
        Self::Forearm,
        Self::Neck,
        Self::Head,
        Self::Span,
        Self::Load,
        Self::Aspect,
        Self::Flyer,
        Self::Digger,
        Self::Sprawl,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Self::Leg => "patte_J",
            Self::Canon => "canon",
            Self::Bone => "os_fin",
            Self::Forearm => "avant_bras",
            Self::Neck => "cou_long",
            Self::Head => "tete_lourde",
            Self::Span => "envergure",
            Self::Load => "charge_alaire",
            Self::Aspect => "allongement",
            Self::Flyer => "volant_lourd",
            Self::Digger => "fouisseur_lourd",
            Self::Sprawl => "ecartee",
        }
    }
}

/// Deux écarts types de la droite de la note 2, § 3.1 : ×/÷ 1,22 chacun.
const SPAN_SLACK: f64 = 1.22 * 1.22;

/// Quelles bornes appliquer.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Bounds {
    /// Celles de la note 2, telles qu'écrites.
    Note,
    /// Les mêmes, là où elles valent : J sur les seules bêtes à quatre pattes dressées (la note l'a mesuré
    /// sur 49 mammifères à quatre pattes), dès 7 chez un fouisseur ou un cuirassé, comme la note l'écrit
    /// elle-même (§ 1.3). Notre métatarse va du talon à l'articulation des doigts, tarse compris : le chat y
    /// fait 0,64 fémur et le guépard 0,61 (Day et Jayne 2007, `anatomie-mammiferes.md` § 1.1), d'où 0,70
    /// sans sabot ; avec un sabot, 1,42, la girafe, l'extrême de la note.
    Fitted,
    /// Les précédentes sans le métatarse : il vient du gabarit de patte du bâti, qu'aucune graine ne change.
    /// Le refuser écarterait des bâtis entiers ; c'est la table qu'il faut corriger.
    Redrawn,
}

pub fn broken(s: &Species, m: &Measures, bounds: Bounds) -> Vec<Broken> {
    let get = |name: &str| m.get(name);
    let over = |name: &str, most: f64| get(name).is_some_and(|v| v > most);
    let under = |name: &str, least: f64| get(name).is_some_and(|v| v < least);
    let swims = s.climate.habitat == Habitat::Amphibious;
    let walker = m.legs == 4 && s.posture.is_upright();
    let note = bounds == Bounds::Note;
    let digs = matches!(s.stature, Stature::Digger | Stature::Armoured);
    // Les quatre bâtis plus bas sur pattes que tout mammifère mesuré, comme au tirage (`fauna/anatomy.rs`).
    let least = match s.breed {
        "otter" | "tatou" | "wallower" if bounds == Bounds::Redrawn => 5.0,
        "tortoise" if bounds == Bounds::Redrawn => 0.0,
        _ if digs && !note => 7.0,
        _ => 8.0,
    };
    let hoofed = m.foot == Foot::Unguligrade;
    let sprawled = !s.posture.is_upright();
    let hit = |rule: &Broken| match rule {
        Broken::Leg => {
            // La girafe, seul géant haut sur pattes.
            let lofty = s.breed == "sloper" && bounds == Bounds::Redrawn;
            let most = if m.mass_kg > 1_000.0 && !lofty {
                13.0
            } else {
                22.0
            };
            (note || walker) && (under("patte_J", least) || over("patte_J", most))
        }
        Broken::Canon => match bounds {
            Bounds::Note => !hoofed && over("metatarse_femur", 0.5),
            Bounds::Fitted => walker && over("metatarse_femur", if hoofed { 1.42 } else { 0.7 }),
            Bounds::Redrawn => false,
        },
        Broken::Bone => under("femur_os_epais_long", 0.07),
        Broken::Forearm => under("avant_bras_humerus", 0.55) || over("avant_bras_humerus", 1.35),
        Broken::Neck => !swims && over("cou_patte", 1.5),
        Broken::Head => over("charge_cou", 8.0),
        Broken::Span => {
            over("envergure_attendue", SPAN_SLACK) || under("envergure_attendue", 1.0 / SPAN_SLACK)
        }
        Broken::Load => over("charge_alaire", 245.0),
        Broken::Aspect => under("allongement", 3.0) || over("allongement", 15.0),
        Broken::Flyer => s.veils > 0 && m.mass_kg > 20.0,
        Broken::Digger => s.stature == Stature::Digger && m.mass_kg > 80.0,
        Broken::Sprawl => sprawled && (m.mass_kg > 100.0 || over("garde_tronc", 0.5)),
    };
    Broken::ALL.into_iter().filter(hit).collect()
}
