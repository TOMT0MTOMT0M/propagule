//! Les noms : ceux des rivales de la mare (spec 021, règle 10) et ceux des espèces du monde
//! (`docs/systemes/especes-du-monde.md`).

use core_sim::fauna::name_of;
use core_sim::pond::Pond;
use core_sim::SiteModifiers;
use creature_core::cell::presets;

/// Relevés avant que les espèces du monde partagent le module.
#[test]
fn rivals_kept_their_names() {
    for (seed, expected) in [
        (1, ["Devrune", "Kitha", "Glodenor"]),
        (2, ["Ivalmia", "Rudaldor", "Plovana"]),
        (77, ["Glutho", "Donorule", "Babore"]),
    ] {
        let pond = Pond::draw(seed, SiteModifiers::for_site(1), &presets::player(), 3);
        let names: Vec<_> = pond.rivals.iter().map(|r| r.name.as_str()).collect();
        assert_eq!(names, expected);
    }
}

/// Un nom n'est pas sauvegardé : si cette liste change, les espèces des parties en cours changent de
/// nom.
#[test]
fn species_keep_their_names() {
    let bodies = 1_000;
    let names: Vec<_> = (0..8).map(|n| name_of(bodies + n, n as u32)).collect();
    assert_eq!(
        names,
        [
            "Bulande", "Ivolde", "Urmande", "Sivorne", "Jobinthe", "Garvarne", "Juthande",
            "Torilde"
        ]
    );
    assert_eq!(name_of(bodies + 55, 55), "Vobinthe");
}
