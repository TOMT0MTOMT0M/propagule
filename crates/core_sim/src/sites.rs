//! Un seul nom par lieu : la clé de `godot/globe/sites.gd`, et son rang dans `monde.md`.
//!
//! Le rang (1 à 10) est celui qu'attend [`crate::SiteModifiers::for_site`] ; 0 veut dire « aucun ».

/// Les neuf sites du globe, dans l'ordre, puis le lieu caché.
pub const SITE_KEYS: [&str; 10] = [
    "low_streets",
    "meltwater_pool",
    "red_pit",
    "chimneys",
    "brine",
    "sunken_marsh",
    "white_lagoon",
    "iridescent_slick",
    "two_water_lake",
    "silent_ring",
];

/// Rang d'un site, de 1 à 10.
pub fn site_number(key: &str) -> Option<u8> {
    let index = SITE_KEYS.iter().position(|known| *known == key)?;
    u8::try_from(index + 1).ok()
}

/// Clé d'un site, d'après son rang.
pub fn site_key(number: u8) -> Option<&'static str> {
    SITE_KEYS.get(usize::from(number).checked_sub(1)?).copied()
}
