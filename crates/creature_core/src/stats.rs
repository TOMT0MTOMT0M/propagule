//! Statistiques dérivées de la morphologie. Entiers seulement : même recette, mêmes chiffres
//! partout. Rien ne dépend d'une liste de pièces, seulement des volumes, sections et longueurs.
//!
//! # Formules
//!
//! - **Volume** : somme des troncs de cône `π/3 · L · (a² + ab + b²)`, plus une demi-sphère
//!   `2π/3 · r³` à chaque extrémité libre. La partie d'un membre noyée dans le tronc est comptée
//!   deux fois : l'erreur est faible et le calcul reste monotone (agrandir alourdit toujours).
//! - **Masse** : volume × 1,05 g/cm³ (tissus animaux).
//! - **Appuis** : extrémités de membres qui descendent et arrivent au niveau du point le plus bas
//!   du corps, à un huitième de la hauteur près. Une antenne ou un bras levé n'en est pas un, et
//!   un ventre qui traîne plus bas que les pattes les rend inutiles.
//! - **Longueur des pattes** : moyenne, sur les appuis, du trajet le long des os entre
//!   l'extrémité et le tronc.
//! - **Vitesse** : `√(g · patte)`, l'allure où un pendule de cette longueur quitte le sol (nombre
//!   de Froude 1), multipliée par `S / (S + P)` : `P` est le poids et `S` ce que portent les
//!   pattes, 0,3 N par mm² de section la plus fine. Des pattes grêles sous un corps lourd ralentissent
//!   donc fortement. Un seul appui : moitié. Aucun appui : reptation, `√(g · rayon moyen du corps) / 4`.
//! - **Coût métabolique** : loi de Kleiber `3,4 · m^0,75` W (m en kg), plus 5 W par m² de peau.
//!   À masse égale, un corps étiré ou très ramifié coûte plus cher qu'un corps ramassé.

use crate::layout::{Layout, PlacedSegment};
use crate::recipe::{Recipe, SegmentKind};

/// π ≈ 355/113, exact à 1e-7 près.
pub(crate) const PI_NUM: u64 = 355;
pub(crate) const PI_DEN: u64 = 113;
/// Gravité en mm/s².
pub(crate) const GRAVITY: u64 = 9_810;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Stats {
    pub volume_mm3: u64,
    pub mass_g: u64,
    /// Aire latérale de peau, en mm².
    pub skin_mm2: u64,
    /// Nombre d'extrémités qui portent le corps.
    pub support_count: u32,
    pub leg_length_mm: u32,
    pub speed_mm_s: u32,
    pub metabolic_mw: u64,
}

impl Stats {
    pub fn of(recipe: &Recipe) -> Self {
        Self::from_layout(&Layout::of(recipe))
    }

    pub fn from_layout(layout: &Layout) -> Self {
        let segments = layout.segments();
        let is_leaf = leaves(segments);

        // Volume × 6/π et aire × 1/π, pour ne diviser qu'une fois.
        let mut volume_acc = 0u64;
        let mut skin_acc = 0u64;
        for (s, leaf) in segments.iter().zip(&is_leaf) {
            volume_acc += raw_volume(s, *leaf);
            skin_acc += raw_skin(s);
        }
        let volume_mm3 = volume_acc * PI_NUM / (6 * PI_DEN);
        let skin_mm2 = skin_acc * PI_NUM / PI_DEN;
        let mass_g = volume_mm3 * 105 / 100_000;

        let supports = supports(layout, &is_leaf);
        let support_count = supports.len() as u32;
        let leg_length = match supports.len() as u64 {
            0 => 0,
            n => supports.iter().map(|s| s.length).sum::<u64>() / n,
        };
        let speed = if supports.is_empty() {
            (GRAVITY * mean_axis_radius(segments)).isqrt() / 4
        } else {
            // En mN : section × 0,3 N/mm² contre masse × g.
            let section: u64 = supports.iter().map(|s| s.thinnest * s.thinnest).sum();
            let strength = section * PI_NUM / PI_DEN * 300;
            let load = mass_g * GRAVITY / 1_000;
            let full = (GRAVITY * leg_length).isqrt() * strength / (strength + load);
            if supports.len() == 1 {
                full / 2
            } else {
                full
            }
        };

        Self {
            volume_mm3,
            mass_g,
            skin_mm2,
            support_count,
            leg_length_mm: leg_length as u32,
            speed_mm_s: speed as u32,
            metabolic_mw: kleiber_mw(mass_g) + skin_mm2 / 200,
        }
    }
}

pub(crate) fn leaves(segments: &[PlacedSegment]) -> Vec<bool> {
    let mut is_leaf = vec![true; segments.len()];
    for p in segments.iter().filter_map(|s| s.parent) {
        is_leaf[p] = false;
    }
    is_leaf
}

/// Volume de l'enveloppe, × 6/π.
pub(crate) fn raw_volume(s: &PlacedSegment, leaf: bool) -> u64 {
    let (a, b, l) = (s.radius_start as u64, s.radius_end as u64, s.length as u64);
    let mut volume = 2 * l * (a * a + a * b + b * b);
    if leaf {
        volume += 4 * b * b * b;
    }
    if s.parent.is_none() {
        volume += 4 * a * a * a;
    }
    volume
}

/// Aire latérale, × 1/π.
pub(crate) fn raw_skin(s: &PlacedSegment) -> u64 {
    (s.radius_start + s.radius_end) as u64 * s.length as u64
}

pub(crate) struct Support {
    /// Segment du bout, dans [`Layout::segments`].
    pub tip: usize,
    pub length: u64,
    pub thinnest: u64,
    /// Hauteur entre l'attache au tronc et le bout, en mm.
    pub drop: u64,
}

pub(crate) fn supports(layout: &Layout, is_leaf: &[bool]) -> Vec<Support> {
    let segments = layout.segments();
    let (lo, hi) = layout.bounds();
    let ground = lo[1] + (hi[1] - lo[1]) / 8;
    let mut found = Vec::new();
    for (i, tip) in segments.iter().enumerate() {
        if tip.kind != SegmentKind::Limb || !is_leaf[i] || tip.end[1] - tip.radius_end > ground {
            continue;
        }
        // On remonte du bout du membre jusqu'au tronc.
        let mut s = tip;
        let mut length = s.length as u64;
        let mut thinnest = s.radius_start.min(s.radius_end);
        while let Some(p) = s.parent.map(|p| &segments[p]) {
            if p.kind == SegmentKind::Axis {
                break;
            }
            length += (p.length * s.attach / 255) as u64;
            thinnest = thinnest.min(p.radius_start).min(p.radius_end);
            s = p;
        }
        if s.start[1] > tip.end[1] {
            found.push(Support {
                tip: i,
                drop: (s.start[1] - tip.end[1]) as u64,
                length,
                thinnest: thinnest as u64,
            });
        }
    }
    found
}

fn mean_axis_radius(segments: &[PlacedSegment]) -> u64 {
    let axis = segments.iter().filter(|s| s.kind == SegmentKind::Axis);
    let (sum, count) = axis.fold((0, 0), |(sum, count), s| {
        (sum + (s.radius_start + s.radius_end) as u64, count + 2)
    });
    sum / u64::max(count, 1)
}

/// `3400 · (g / 1000)^0,75` mW. `g^0,75 = √√(g³)`, calculé avec 8 bits de fraction ;
/// `3400 / 1000^0,75 = 19,119`.
pub(crate) fn kleiber_mw(mass_g: u64) -> u64 {
    let root = ((u128::from(mass_g).pow(3)) << 32).isqrt().isqrt();
    (root * 19_119 / (1_000 << 8)) as u64
}
