//! Le passage de la carte du monde (`planet`, spec 017) à la faune : ses 32 provinces, et celle où
//! tombe chaque lieu de naissance. Le reste de la faune ne connaît rien de la carte.

use super::{Province, COLUMNS, PROVINCES, ROWS};
use crate::planet::{self, WorldMap, DEPTH_MM, WIDTH_MM};
use crate::Vec2;

impl From<&planet::Province> for Province {
    fn from(from: &planet::Province) -> Self {
        // Sans `..` : un champ ajouté à la carte ne passe pas inaperçu.
        let planet::Province {
            land,
            biome,
            temperature,
            water,
            light,
            altitude,
            by_land: _,
        } = *from;
        Self {
            land,
            temperature,
            water,
            light,
            altitude,
            biome: biome as u8,
            // `planet::Province` ne le dit pas encore : on passe partout en attendant.
            by_land: [true; 2],
        }
    }
}

/// Les 32 provinces de la carte, dans le même ordre.
pub fn provinces(map: &WorldMap) -> [Province; PROVINCES] {
    map.provinces().each_ref().map(Province::from)
}

/// Les dix lieux de naissance : clé et province.
pub fn births(map: &WorldMap) -> [(&'static str, usize); 10] {
    map.birthplaces().map(|(key, at)| (key, province_at(at)))
}

/// Province d'un point du monde ; l'est rejoint l'ouest, le nord et le sud sont bornés.
fn province_at(at: Vec2) -> usize {
    let column = at.x.rem_euclid(WIDTH_MM) / (WIDTH_MM / COLUMNS as i32);
    let row = at.y.clamp(0, DEPTH_MM - 1) / (DEPTH_MM / ROWS as i32);
    row as usize * COLUMNS + column as usize
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::planet::Biome;

    #[test]
    fn a_province_crosses_field_by_field() {
        for (rank, biome) in (0..).zip(Biome::ALL) {
            let from = planet::Province {
                land: 1,
                biome,
                temperature: 2,
                water: 3,
                light: 4,
                altitude: 5,
                by_land: [true, false],
            };
            let expected = Province {
                land: 1,
                temperature: 2,
                water: 3,
                light: 4,
                altitude: 5,
                biome: rank,
                by_land: [true; 2],
            };
            assert_eq!(Province::from(&from), expected);
        }
    }

    #[test]
    fn a_point_falls_in_its_province() {
        let (wide, deep) = (WIDTH_MM / COLUMNS as i32, DEPTH_MM / ROWS as i32);
        let at = |x, y| province_at(Vec2 { x, y });
        assert_eq!(at(0, 0), 0);
        assert_eq!(at(wide - 1, deep), COLUMNS);
        assert_eq!(at(wide, deep - 1), 1);
        assert_eq!(at(-1, DEPTH_MM), PROVINCES - 1);
        assert_eq!(at(WIDTH_MM, -1), 0);
    }
}
