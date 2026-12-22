use core_sim::rules::tier_radius;
use core_sim::{PlayerId, Vec2, World, UNITS_PER_UM};
use protocol::{EntityKind, EntityState, Identity, View, HEADING_STEPS, WIRE_UNITS_PER_UM};

/// Part fixe de la zone d'intérêt, pour qu'une toute petite cellule voie venir.
const INTEREST_BASE: i32 = 40 * UNITS_PER_UM;
/// Unités de simulation par unité du protocole.
const SHRINK: i32 = UNITS_PER_UM / WIRE_UNITS_PER_UM;

/// Rayon de la zone d'intérêt d'un joueur, en unités : il suit son palier, donc grandir
/// agrandit le monde visible.
pub fn interest_radius(world: &World, player: PlayerId, radii: i32) -> i32 {
    let tier = world.player(player).map_or(0, |p| p.tier);
    INTEREST_BASE + tier_radius(tier) * radii
}

/// Ce que voit un joueur : les entités à `radius` unités ou moins de sa
/// cellule, les plus proches d'abord s'il y en a plus de `max`.
///
/// Balayage linéaire : suffisant pour quelques milliers d'entités, à remplacer
/// par une grille quand la mesure le demandera.
pub fn observe(world: &World, player: PlayerId, radius: i32, max: usize) -> View {
    let Some(center) = world.player(player).map(|p| p.last_pos) else {
        return View::default();
    };
    let limit = i64::from(radius) * i64::from(radius);
    let mut seen: Vec<(i64, EntityState)> = Vec::new();
    let mut look = |pos: Vec2, state: &dyn Fn() -> EntityState| {
        let dist = pos.dist_sq(center);
        if dist <= limit {
            let state = EntityState {
                x: pos.x.div_euclid(SHRINK),
                y: pos.y.div_euclid(SHRINK),
                ..state()
            };
            seen.push((dist, state));
        }
    };
    for c in world.cells() {
        look(c.body.pos, &|| {
            let identity = Identity {
                kind: EntityKind::Cell,
                owner: c.owner.unwrap_or(0),
                species: c.species,
            };
            // La vitesse sert à prédire : l'arrondi au plus proche est le meilleur choix.
            let speed = |v: i32| (v + SHRINK / 2).div_euclid(SHRINK);
            EntityState {
                vx: speed(c.body.vel.x),
                vy: speed(c.body.vel.y),
                heading: ((u32::from(c.body.angle()) * u32::from(HEADING_STEPS)) >> 16) as u16,
                tier: c.tier,
                radius: (c.body.radius / SHRINK) as u16,
                ..EntityState::blank(c.id, identity)
            }
        });
    }
    for f in world.food() {
        look(f.pos, &|| EntityState::blank(f.id, Identity::food(f.kind)));
    }
    if seen.len() > max {
        seen.sort_unstable_by_key(|(dist, e)| (*dist, e.id));
        seen.truncate(max);
    }
    let mut entities: Vec<_> = seen.into_iter().map(|(_, e)| e).collect();
    entities.sort_unstable_by_key(|e| e.id);
    View {
        tick: world.tick(),
        entities,
    }
}
