# Vol et nage : sensations et prototype

> **Obsolète (22/12/2026).** Le prototype `godot/flight/` est remplacé : le vol et la nage du jeu sont calculés en Rust (`crates/godot_bridge/src/aloft.rs`, `walker.rs`) et posés par `godot/locomotion/`. Le tableau des grandeurs « à ajouter » est dépassé. Les notes de sensation restent utiles. Voir [les créatures](../systemes/creatures.md) et la [spec 005](../specs/005-corps-et-capacites.md).

Formules et faits : `docs/references/biomecanique.md` §4 et §5, `capabilities.rs`. Cette fiche note
ce qui a été repris pour le prototype `godot/flight/` (scène `scenes/flight_proof.tscn`).
Observations tirées de ces fiches et de connaissances de manuel : **aucune photo ni vidéo n'a été
cherchée sur le web pour ce lot** (à faire avant la peau et l'animation finales).

## Ce qui fait la sensation
- Vol : hauteur et vitesse s'échangent (portance et traînée réelles) ; battement en onde, bras puis
  bout d'aile ; repli en piqué ; champ de vision qui s'ouvre ; vent sonore ; air ascendant à lire
  (aigrettes au-dessus des dalles sombres, falaise face au vent).
- Nage : longue glisse après le coup (traînée en v²), rythme de Strouhal (0,3) récompensé,
  flottabilité, air à surveiller, bond hors de l'eau avec de la vitesse.

## Grandeurs à brancher sur `Capabilities` (`body.gd` -> `capabilities.rs`)
| Prototype | Capabilities / Body |
|---|---|
| mass_kg | mass_g |
| wing_area_m2, span_m, aspect | wing_area_mm2, wing_span_mm, flight.aspect_pm |
| wing_loading, min_speed, cruise_speed | flight.wing_loading_mn_m2, min_mm_s, cruise_mm_s |
| glide_ratio, sink_speed | flight.glide_ratio_pm, sink_mm_s |
| sustained_power_w, peak_power_w | flight.sustained_power_mw, peak_power_mw |
| cruise_power_w, hover_power_w | flight.cruise_power_mw, hover_power_mw |
| breath_j | endurance.breath_mj |
| surface_speed, dive_speed, swim_mode | swim.* |
| density_kg_m3, breath_hold_s | Body::density_pm, swim.breath_hold_ms |
| run_speed, jump_speed | ground.sprint_mm_s, jump.speed_mm_s |
| base_drag | WING_DRAG_PM / PATAGIUM_DRAG_PM |

Absents de `Capabilities`, à ajouter : traînée du corps (ici 0,0055 · M^(2/3) m²), fréquence de
battement (Pennycuick).

## Écarts assumés (jeu)
- Vitesse dans l'eau × 1,25 ; flottabilité bornée (-1 à +1,6 m/s²).
- Poussée plafonnée à 0,6 × poids, 0,6 × la pointe sous 1 kg.
- Coût du battement jusqu'à × 2,6 à basse vitesse.
- Arrondi et virage aidés ; le décrochage ne part pas en vrille.
- Les valeurs des quatre corps sont choisies à la main, pas calculées depuis une recette.
