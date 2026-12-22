//! Lieux de départ : des données pures, en entiers, qui décrivent une eau.
//!
//! Noms et ambiances viennent de `docs/propositions/monde.md` (section 4). Les valeurs sont des
//! réglages inspirés des sources citées là-bas, pas des mesures.
//!
//! Échelles, `0..=100` sauf mention contraire :
//! - température : °C = 0,8 × valeur − 20 ;
//! - sel : 0 eau douce, 40 saumâtre, 60 mer, 80 lagune très salée, 100 saumure ;
//! - acidité : 50 = pH 7, sept points par unité de pH (82 = pH 2,5 ; 29 = pH 10).

use std::fmt::Write as _;

/// Version du format texte et du sens des champs.
pub const SITE_VERSION: u32 = 1;

/// Déclare la structure, son contrôle de bornes, son format texte et sa suite canonique d'entiers
/// à partir d'une seule liste de champs.
macro_rules! site {
    (
        gradients { $($(#[$gdoc:meta])* $gradient:ident,)* }
        scalars { $($(#[$sdoc:meta])* $scalar:ident: $low:literal..=$high:literal,)* }
    ) => {
        /// Un lieu de départ. Aucune règle ici : le modèle ne connaît que ces nombres, jamais
        /// le nom du site.
        #[derive(Clone, Debug, PartialEq, Eq)]
        pub struct Site {
            /// Clé du lieu, en ASCII : la même que dans `godot/globe/sites.gd` et `core_sim::sites`.
            pub id: String,
            /// Nom de travail affichable.
            pub name: String,
            $($(#[$gdoc])* pub $gradient: [i32; 2],)*
            $($(#[$sdoc])* pub $scalar: i32,)*
        }

        impl Site {
            pub fn is_valid(&self) -> bool {
                let line = |text: &str| !text.is_empty() && !text.contains(['\n', '\r']);
                line(&self.id) && line(&self.name)
                    $(&& self.$gradient.iter().all(|v| (0..=100).contains(v)))*
                    $(&& ($low..=$high).contains(&self.$scalar))*
            }

            /// Format texte versionné : une ligne `champ = valeur` par propriété.
            pub fn to_text(&self) -> String {
                let mut text = format!(
                    "version = {SITE_VERSION}\nid = {}\nname = {}\n", self.id, self.name
                );
                $(let _ = writeln!(
                    text, "{} = {} {}",
                    stringify!($gradient), self.$gradient[0], self.$gradient[1]
                );)*
                $(let _ = writeln!(text, "{} = {}", stringify!($scalar), self.$scalar);)*
                text
            }

            /// Lit [`Site::to_text`]. Un champ absent garde la valeur du site de référence ; un
            /// champ inconnu, une autre version ou une valeur hors bornes est une erreur.
            pub fn from_text(text: &str) -> Result<Site, String> {
                let mut site = Site::reference();
                let mut version = None;
                for line in text.lines().filter(|line| !line.trim().is_empty()) {
                    let (key, value) = line
                        .split_once('=')
                        .map(|(key, value)| (key.trim(), value.trim()))
                        .ok_or_else(|| format!("not a field: {line}"))?;
                    let numbers = || -> Result<Vec<i32>, String> {
                        value
                            .split_whitespace()
                            .map(|n| n.parse().map_err(|_| format!("bad number: {line}")))
                            .collect()
                    };
                    match key {
                        "version" => version = value.parse().ok(),
                        "id" => site.id = value.to_string(),
                        "name" => site.name = value.to_string(),
                        $(stringify!($gradient) => {
                            site.$gradient = numbers()?
                                .try_into()
                                .map_err(|_| format!("two numbers expected: {line}"))?;
                        })*
                        $(stringify!($scalar) => {
                            [site.$scalar] = numbers()?
                                .try_into()
                                .map_err(|_| format!("one number expected: {line}"))?;
                        })*
                        _ => return Err(format!("unknown field: {key}")),
                    }
                }
                if version != Some(SITE_VERSION) {
                    return Err(format!("unsupported site version: {version:?}"));
                }
                if site.is_valid() { Ok(site) } else { Err("value out of range".into()) }
            }

            /// Toutes les valeurs, dans un ordre figé : pour l'empreinte.
            pub(crate) fn values(&self) -> Vec<i32> {
                let mut all = Vec::new();
                $(all.extend(self.$gradient);)*
                $(all.push(self.$scalar);)*
                all
            }
        }
    };
}

site! {
    gradients {
        /// D'ouest en est, à la surface.
        temperature,
        // Les suivants vont de la surface au fond.
        salinity,
        acidity,
        oxygen,
        /// Polluants : métaux, solvants, plastiques fins. Dose, pas composition.
        toxicity,
        /// Rayonnement au sommet du pouls.
        radiation,
        /// Hydrogène, sulfure, fer dissous : de l'énergie, pas de la matière comptée.
        chemical_supply,
        /// Teneur en nutriments de l'eau qui entre, en centièmes de la capacité.
        nutrient_supply,
        /// Matière organique dissoute apportée du dehors, même unité.
        organic_supply,
    }
    scalars {
        surface_light: 0..=100,
        /// Part de la lumière perdue par la seule profondeur : 100 pour un fond noir.
        depth_shade: 0..=100,
        turbidity: 0..=100,
        /// Écart de température du fond.
        bottom_warming: -50..=50,
        /// Courant et renouvellement de l'eau.
        flushing: 0..=100,
        /// Amplitude des saisons, en points de température et en pour cent de lumière.
        season_temperature: 0..=30,
        season_light: 0..=100,
        /// Durée d'un cycle de rayonnement, en générations ; 0 : constant.
        pulse_period: 0..=100_000,
    }
}

impl Site {
    /// Une eau douce, claire et sans contrainte : le milieu d'origine du modèle.
    pub fn reference() -> Site {
        Site {
            id: "reference".into(),
            name: "Eau de référence".into(),
            temperature: [25, 75],
            salinity: [0, 0],
            acidity: [50, 50],
            oxygen: [100, 100],
            toxicity: [0, 0],
            radiation: [0, 0],
            chemical_supply: [0, 0],
            nutrient_supply: [12, 50],
            organic_supply: [0, 0],
            surface_light: 90,
            depth_shade: 100,
            turbidity: 0,
            bottom_warming: -12,
            flushing: 0,
            season_temperature: 7,
            season_light: 25,
            pulse_period: 0,
        }
    }

    /// Les dix sites de `monde.md`, dans son ordre ; l'Anneau Muet, caché, est le dernier.
    pub fn presets() -> Vec<Site> {
        let site = |id: &str, name: &str| Site {
            id: id.into(),
            name: name.into(),
            ..Site::reference()
        };
        vec![
            // Ville basse noyée sous une eau saumâtre et trouble, vase chargée de plastique.
            Site {
                temperature: [40, 55],
                salinity: [36, 44],
                acidity: [54, 54],
                oxygen: [75, 45],
                toxicity: [15, 35],
                nutrient_supply: [30, 50],
                organic_supply: [15, 25],
                surface_light: 75,
                depth_shade: 70,
                turbidity: 45,
                bottom_warming: -4,
                flushing: 25,
                ..site("low_streets", "Les Rues-Basses")
            },
            // Trou d'eau de fonte : douce, limpide, glacée, presque sans nutriments.
            Site {
                temperature: [23, 29],
                acidity: [43, 43],
                oxygen: [100, 100],
                toxicity: [10, 15],
                radiation: [8, 8],
                nutrient_supply: [8, 14],
                organic_supply: [1, 2],
                surface_light: 100,
                depth_shade: 20,
                bottom_warming: 0,
                flushing: 15,
                season_temperature: 6,
                season_light: 40,
                ..site("meltwater_pool", "La Mare de Fonte")
            },
            // Mine noyée : pH 2,5, fer et métaux dissous.
            Site {
                temperature: [40, 52],
                salinity: [35, 40],
                acidity: [82, 78],
                oxygen: [60, 15],
                toxicity: [60, 80],
                chemical_supply: [40, 60],
                nutrient_supply: [15, 25],
                surface_light: 75,
                turbidity: 40,
                bottom_warming: -4,
                ..site("red_pit", "La Fosse Rouge")
            },
            // Bouches alcalines par 60 m de fond, sans jour.
            Site {
                temperature: [31, 90],
                salinity: [60, 50],
                acidity: [43, 32],
                oxygen: [50, 25],
                chemical_supply: [35, 100],
                nutrient_supply: [20, 40],
                surface_light: 0,
                turbidity: 20,
                bottom_warming: 10,
                flushing: 60,
                season_temperature: 1,
                season_light: 0,
                ..site("chimneys", "Les Cheminées")
            },
            // Saumure sous vingt mètres de glace : ni lumière, ni oxygène.
            Site {
                temperature: [11, 15],
                salinity: [92, 100],
                acidity: [56, 56],
                oxygen: [0, 0],
                chemical_supply: [30, 45],
                nutrient_supply: [30, 40],
                organic_supply: [10, 15],
                surface_light: 0,
                turbidity: 20,
                bottom_warming: 0,
                season_temperature: 0,
                season_light: 0,
                ..site("brine", "La Saumure")
            },
            // Delta coulé : eau noire, tiède, bourrée de débris, sans air au fond.
            Site {
                temperature: [50, 65],
                salinity: [15, 25],
                acidity: [51, 53],
                oxygen: [40, 3],
                toxicity: [30, 40],
                chemical_supply: [0, 25],
                nutrient_supply: [50, 80],
                organic_supply: [50, 80],
                surface_light: 60,
                turbidity: 95,
                bottom_warming: -3,
                flushing: 20,
                season_temperature: 9,
                season_light: 35,
                ..site("sunken_marsh", "Le Marais Affaissé")
            },
            // Lagune chaude et très salée, en plein soleil.
            Site {
                temperature: [62, 82],
                salinity: [75, 88],
                acidity: [41, 43],
                oxygen: [65, 40],
                toxicity: [10, 10],
                nutrient_supply: [6, 12],
                surface_light: 100,
                depth_shade: 30,
                turbidity: 10,
                bottom_warming: -3,
                flushing: 35,
                season_temperature: 6,
                season_light: 15,
                ..site("white_lagoon", "Le Lagon Blanc")
            },
            // Suintements d'huile : du carbone à manger, une eau toxique, peu d'air.
            Site {
                temperature: [36, 50],
                salinity: [38, 42],
                acidity: [44, 44],
                oxygen: [40, 25],
                toxicity: [60, 55],
                nutrient_supply: [12, 20],
                organic_supply: [60, 35],
                surface_light: 30,
                turbidity: 60,
                bottom_warming: -3,
                flushing: 15,
                season_temperature: 10,
                season_light: 40,
                ..site("iridescent_slick", "La Nappe Irisée")
            },
            // Eau claire et pauvre posée sur une eau dense, riche et sans oxygène.
            Site {
                temperature: [52, 58],
                salinity: [10, 35],
                acidity: [43, 54],
                oxygen: [95, 0],
                chemical_supply: [0, 70],
                nutrient_supply: [5, 90],
                surface_light: 90,
                turbidity: 10,
                bottom_warming: 2,
                season_temperature: 2,
                season_light: 8,
                ..site("two_water_lake", "Le Lac à Deux Eaux")
            },
            // Cratère rond : eau claire presque vide, dépôt fissile actif par à-coups.
            Site {
                temperature: [32, 38],
                oxygen: [65, 50],
                toxicity: [15, 25],
                radiation: [50, 90],
                nutrient_supply: [9, 14],
                surface_light: 25,
                bottom_warming: 4,
                flushing: 5,
                season_temperature: 9,
                season_light: 40,
                pulse_period: 72,
                ..site("silent_ring", "L'Anneau Muet")
            },
        ]
    }
}
