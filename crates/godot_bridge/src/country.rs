//! Le pays d'une partie pour Godot (spec 018, règle 81) : son horloge et ses plantes mangées. L'écran
//! l'ouvre, le donne à `HerdSim.open` et à `WildSim.open`, puis l'écrit ; bêtes et vies le lisent de
//! Rust à Rust. Il n'avance que par `WildSim.tick`. Page : `docs/systemes/vivre-dans-le-monde.md`.

use core_sim::country::Country;
use core_sim::vitals::{DAWN, DUSK, NIGHT};
use core_sim::wild::{self, Senses, Wild};
use godot::prelude::*;

/// Le pays et ce que les bêtes doivent savoir de la vie qui s'y joue.
pub struct Land {
    pub country: Country,
    life_day: Option<u32>,
}

impl Land {
    pub fn new(country: Country) -> Self {
        Self {
            country,
            life_day: None,
        }
    }

    /// Un pas du pays et de cette vie, seule à y être.
    pub fn tick(&mut self, wild: &mut Wild, s: &Senses) {
        wild::tick(&mut self.country, &mut [(&mut *wild, s)]);
        self.life_day = Some(wild.day());
    }

    /// Le jour que les bêtes regardent : celui de la vie (`Wild::day`) ; sans vie, pour les preuves, celui
    /// du pays.
    pub fn seen_day(&self) -> u32 {
        let country = self.country.clock().day();
        self.life_day.unwrap_or(country)
    }

    /// Une vie s'ouvre ici, seule : celle qu'on a relue, ou une neuve, qui naît à l'aube.
    pub fn settle(&mut self, old: Option<Wild>, fresh: impl FnOnce() -> Wild) -> Wild {
        let wild = old.unwrap_or_else(|| {
            self.country.dawn_for_newborn(1);
            fresh()
        });
        self.life_day = Some(wild.day());
        wild
    }
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct CountrySim {
    base: Base<RefCounted>,
    pub land: Option<Land>,
}

#[godot_api]
impl CountrySim {
    /// Ouvre le pays de la planète `seed`. `saved` : octets de `save()`, ou vide. `moved` : ils viennent
    /// d'une autre version de la planète, les plantes sont entières. Faux si ces octets sont abîmés,
    /// d'une autre version ou d'une autre graine : un pays neuf commence alors à l'aube de `day`, le
    /// jour où en était la partie, et c'est à l'appelant de garder les anciens à part.
    #[func]
    fn open(&mut self, seed: i64, saved: PackedByteArray, day: i64, moved: bool) -> bool {
        let seed = seed as u64;
        let old = Country::load(seed, saved.as_slice());
        let sound = saved.is_empty() || old.is_some();
        let fresh = || Country::from_day(seed, u32::try_from(day).unwrap_or(1));
        let mut country = old.unwrap_or_else(fresh);
        if moved {
            country.resettle();
        }
        self.land = Some(Land::new(country));
        sound
    }

    /// Jour du pays, à partir de 1.
    #[func]
    fn day(&self) -> i64 {
        (self.land.as_ref()).map_or(1, |land| land.country.clock().day().into())
    }

    /// Heure du pays : 0 à l'aube, 1 au crépuscule, 2 à la nuit, jusqu'à 3.
    #[func]
    fn hour(&self) -> f32 {
        (self.land.as_ref()).map_or(0.0, |land| hour_of(land.country.clock().time()))
    }

    /// Ce qui est au monde et à aucune vie, pour la sauvegarde. Vide sans pays.
    #[func]
    fn save(&self) -> PackedByteArray {
        let bytes = self.land.as_ref().map(|land| land.country.save());
        PackedByteArray::from(bytes.unwrap_or_default().as_slice())
    }
}

const MARKS: [u32; 4] = [0, DUSK, NIGHT, DAWN];

/// L'heure affichée, de 0 à 3, d'une horloge en pas ; et l'inverse.
pub fn hour_of(clock: u32) -> f32 {
    let mark = (0..3).rev().find(|k| clock >= MARKS[*k]).unwrap_or(0);
    let (from, to) = (MARKS[mark], MARKS[mark + 1]);
    mark as f32 + (clock - from) as f32 / (to - from) as f32
}

pub fn clock_at(hour: f64) -> u32 {
    let hour = hour.clamp(0.0, 2.999);
    let (from, to) = (MARKS[hour as usize], MARKS[hour as usize + 1]);
    from + (f64::from(to - from) * hour.fract()) as u32
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_hour_reads_as_on_the_shore_and_back() {
        for (clock, hour) in [(0, 0.0), (DUSK, 1.0), (NIGHT, 2.0)] {
            assert_eq!(hour_of(clock), hour);
            assert_eq!(clock_at(f64::from(hour)), clock);
        }
        assert!(hour_of(DAWN - 1) > 2.99);
        assert!(clock_at(9.0) < DAWN);
    }
}
