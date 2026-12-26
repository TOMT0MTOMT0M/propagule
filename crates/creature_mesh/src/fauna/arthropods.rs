//! Ce que la famille d'un bâti à pattes articulées décide à la place du tirage : ni cou, ni crâne, ni
//! regard de vertébré, une cuirasse partout. Nombres et places relevés sur le vivant ; la page
//! `docs/systemes/creatures-faune.md` donne les sources.

use super::breeds::Breed;
use super::{Host, Look};
use creature_core::SplitMix64;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Kin {
    Spider,
    Scorpion,
    Beetle,
    Ant,
    Mantis,
    Centipede,
    Isopod,
}

/// Une pièce buccale et sa jumelle, soudées à la tête, article après article.
pub(super) struct Piece {
    /// D'où elle part le long du crâne : le centre du bout arrondi à 255.
    pub on: u8,
    /// Direction (dehors, haut, avant), longueur et rayons aux deux bouts, en % du rayon de la nuque.
    pub links: &'static [([i32; 3], i32, (i32, i32))],
}

impl Kin {
    /// `None` : le bâti a des os, une nuque et deux yeux.
    pub fn of(breed: &Breed) -> Option<Self> {
        Some(match breed.name {
            "spider" => Self::Spider,
            "scorpion" => Self::Scorpion,
            "scarab" => Self::Beetle,
            "ant" => Self::Ant,
            "mantis" => Self::Mantis,
            "scolopendra" => Self::Centipede,
            "trundler" => Self::Isopod,
            _ => return None,
        })
    }

    /// Nuque et bout de la tête, en % du rayon du crâne. Un visage étroit entre deux gros yeux fait le
    /// triangle de la mante ; les autres ont la tête d'un bloc.
    pub fn head(self) -> (i32, i32) {
        match self {
            Self::Mantis => (54, 30),
            Self::Beetle | Self::Ant => (100, 84),
            _ => (100, 92),
        }
    }

    /// D'où partent les antennes, le long de la tête : entre les yeux, ou au bord de devant.
    pub fn brow(self) -> u8 {
        match self {
            Self::Mantis => 90,
            Self::Beetle | Self::Ant => 150,
            _ => 200,
        }
    }

    /// Ce qui entoure la bouche. Le premier article est surtout enfoui : il porte les autres au bord.
    pub fn mouth(self) -> &'static [Piece] {
        match self {
            // Deux chélicères verticaux côte à côte, le crochet replié dessous ; une paire de palpes.
            Self::Spider => &[
                Piece {
                    on: 255,
                    links: &[
                        ([430, -260, 760], 88, (36, 42)),
                        ([60, -1_000, 90], 92, (43, 32)),
                        ([-430, -880, 200], 84, (19, 4)),
                    ],
                },
                Piece {
                    on: 160,
                    links: &[
                        ([900, -420, 800], 165, (20, 17)),
                        ([-60, -900, 620], 110, (17, 9)),
                    ],
                },
            ],
            // Deux chélicères courts au bord de devant, entre les pinces.
            Self::Scorpion => &[Piece {
                on: 255,
                links: &[
                    ([340, -160, 920], 118, (22, 21)),
                    ([-200, -520, 820], 58, (18, 4)),
                ],
            }],
            // Deux mandibules qui s'ouvrent de côté, et des palpes courts dessous.
            Self::Beetle => &[
                Piece {
                    on: 235,
                    links: &[
                        ([760, -480, 620], 104, (30, 32)),
                        ([180, -520, 860], 62, (32, 24)),
                        ([-900, -420, 520], 78, (23, 6)),
                    ],
                },
                Piece {
                    on: 215,
                    links: &[
                        ([260, -900, 420], 112, (11, 10)),
                        ([120, -640, 780], 40, (10, 6)),
                    ],
                },
            ],
            // Les mêmes, bien plus longues : la fourmi porte et combat avec.
            Self::Ant => &[
                Piece {
                    on: 235,
                    links: &[
                        ([800, -420, 520], 100, (28, 28)),
                        ([260, -640, 820], 96, (29, 23)),
                        ([-860, -480, 520], 104, (22, 5)),
                    ],
                },
                Piece {
                    on: 215,
                    links: &[
                        ([220, -920, 320], 112, (10, 9)),
                        ([80, -700, 720], 36, (9, 6)),
                    ],
                },
            ],
            // Au bas du triangle, de petites mandibules et des palpes.
            Self::Mantis => &[
                Piece {
                    on: 240,
                    links: &[
                        ([560, -800, 420], 62, (24, 24)),
                        ([-640, -760, 260], 48, (20, 6)),
                    ],
                },
                Piece {
                    on: 200,
                    links: &[
                        ([420, -960, -60], 96, (10, 9)),
                        ([80, -900, 420], 44, (9, 6)),
                    ],
                },
            ],
            // Les forcipules : la première paire de pattes, devenue deux crochets à venin sous la tête.
            Self::Centipede => &[Piece {
                on: 20,
                links: &[
                    ([880, -420, 520], 108, (40, 42)),
                    ([220, -120, 1_000], 104, (42, 30)),
                    ([-820, -60, 640], 92, (27, 5)),
                ],
            }],
            // Cachées sous la tête : rien ne dépasse.
            Self::Isopod => &[],
        }
    }

    /// Les yeux de la famille. Un au moins fait un cinquième de la largeur de la tête, plus grand que
    /// nature chez le scorpion, la scolopendre et le cloporte : au-dessous, on ne trouve plus le visage.
    pub fn eyes(self, rng: &mut SplitMix64) -> Vec<Look> {
        let one = |along, angle, big, paired| Look {
            on: Host::Head(along),
            angle,
            big,
            paired,
        };
        let pair = |along, angle, big| one(along, angle, big, true);
        match self {
            // Une araignée-loup : deux grands yeux de face, deux plus haut en arrière, quatre petits en
            // rang au-dessus de la bouche.
            Self::Spider => vec![
                pair(236, 17, rng.range(42, 50)),
                pair(130, 27, rng.range(30, 36)),
                pair(276, 14, rng.range(18, 23)),
                pair(268, 40, rng.range(16, 21)),
            ],
            // Deux yeux serrés au milieu de la carapace, puis deux ou trois paires aux coins de devant.
            Self::Scorpion => {
                let mut looks = vec![pair(80, 14, 40)];
                looks.extend(
                    (0..rng.range(2, 3)).map(|k| pair(225 - 12 * k, 48 + 14 * k as u8, 16)),
                );
                looks
            }
            // Un œil composé de chaque côté.
            Self::Beetle | Self::Ant => vec![pair(rng.range(80, 110), 56, rng.range(42, 54))],
            // Deux yeux composés aux coins hauts du triangle, trois ocelles entre eux.
            Self::Mantis => vec![
                pair(45, 58, rng.range(138, 154)),
                one(100, 0, 18, false),
                pair(60, 16, 18),
            ],
            // Quatre ocelles de chaque côté, au coin de devant.
            Self::Centipede => vec![
                pair(165, 48, 40),
                pair(120, 36, 20),
                pair(130, 52, 20),
                pair(205, 42, 20),
            ],
            // Un petit amas d'ommatidies de chaque côté.
            Self::Isopod => vec![pair(70, 58, 40)],
        }
    }
}

/// Les yeux d'un ancien corps à trois paires de pattes ou plus : un œil composé de chaque côté.
pub(super) fn plain_eyes() -> Vec<Look> {
    vec![Look {
        on: Host::Head(90),
        angle: 54,
        big: 50,
        paired: true,
    }]
}

#[cfg(test)]
mod tests {
    use super::super::breeds::BREEDS;
    use super::*;

    /// Un bâti à pattes articulées sans famille prendrait une tête de vertébré.
    #[test]
    fn every_jointed_breed_has_a_family() {
        for breed in BREEDS {
            let kin = Kin::of(breed);
            assert_eq!(kin.is_some(), breed.is_pointed(), "{}", breed.name);
            // Sans masse à lui, il prendrait une part de celle du joueur.
            let own_mass = breed.mass_g().is_some();
            assert_eq!(own_mass, breed.is_pointed(), "{}", breed.name);
            // Seules la fourmi (une taille fine) et la mante (un long prothorax) tiennent la tête à
            // distance du corps.
            let apart = matches!(breed.name, "ant" | "mantis");
            assert!(
                kin.is_none() || breed.neck.is_empty() != apart,
                "{}",
                breed.name
            );
        }
    }
}
