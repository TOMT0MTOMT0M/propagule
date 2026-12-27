//! Une vie seule dans son pays, comme le jeu en solo la tient : les essais lui parlent d'un bloc.
#![allow(dead_code)]

use core_sim::country::Country;
use core_sim::herds;
use core_sim::shore::Target;
use core_sim::wild::{tick, Senses, Wild, WildConfig};
use core_sim::Vec2;
use std::ops::{Deref, DerefMut};

pub const SEED: u64 = 1;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Solo {
    pub country: Country,
    pub life: Wild,
}

impl Solo {
    pub fn new(config: WildConfig) -> Self {
        Self {
            country: Country::new(SEED),
            life: Wild::new(config),
        }
    }

    /// Le pays, puis la vie.
    pub fn save(&self) -> [Vec<u8>; 2] {
        [self.country.save(), self.life.save()]
    }

    pub fn load(config: WildConfig, [country, life]: &[Vec<u8>; 2]) -> Option<Self> {
        let country = Country::load(SEED, country)?;
        let life = Wild::load(config, life)?;
        Some(Self { country, life })
    }

    pub fn step(&mut self, s: &Senses) {
        tick(&mut self.country, &mut [(&mut self.life, s)]);
    }

    pub fn clock(&self) -> u32 {
        self.country.clock().time()
    }

    pub fn day(&self) -> u32 {
        self.country.clock().day()
    }

    pub fn force_clock(&mut self, time: u32) {
        self.country.force_time(time);
    }

    pub fn bites_left(&self, plant: u32) -> u8 {
        self.life.bites_left(&self.country, plant)
    }

    pub fn target(&self, s: &Senses) -> Target {
        self.life.target(s, &self.country)
    }

    pub fn prey(&self, s: &Senses, radius_mm: i32) -> herds::Player {
        self.life.prey(s, &self.country, radius_mm)
    }

    pub fn retry(&mut self) -> Option<Vec2> {
        let den = self.life.retry()?;
        self.country.turn_back(1);
        Some(den)
    }

    pub fn resettle(&mut self) {
        self.country.resettle();
        self.life.resettle();
    }
}

impl Deref for Solo {
    type Target = Wild;

    fn deref(&self) -> &Wild {
        &self.life
    }
}

impl DerefMut for Solo {
    fn deref_mut(&mut self) -> &mut Wild {
        &mut self.life
    }
}
