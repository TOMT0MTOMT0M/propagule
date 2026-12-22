//! Arbre phylogénétique : une fiche par espèce apparue, jamais effacée.

use crate::genome::Genome;

/// Identifiant stable d'une espèce ; aussi sa position dans [`crate::World::tree`].
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct SpeciesId(pub u32);

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SpeciesRecord {
    pub id: SpeciesId,
    /// `None` pour les espèces fondatrices.
    pub parent: Option<SpeciesId>,
    /// Génération d'apparition.
    pub born: u64,
    /// Génération d'extinction, `None` si l'espèce vit.
    pub extinct: Option<u64>,
    /// Génome de référence, celui du fondateur : la distance de spéciation se mesure contre lui.
    pub founder: Genome,
}
