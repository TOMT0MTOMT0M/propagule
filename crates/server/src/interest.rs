use core_sim::{PlayerId, Vec2, World, MAX_ENERGY};
use protocol::{EntityKind, EntityState, View};

/// Ce que voit un joueur : les entités à `radius` unités ou moins de sa
/// créature, les plus proches d'abord s'il y en a plus de `max`.
///
/// Balayage linéaire : suffisant pour quelques milliers d'entités, à remplacer
/// par une grille quand la mesure le demandera.
pub fn observe(world: &World, player: PlayerId, radius: i32, max: usize) -> View {
    let Some(center) = world.player(player).map(|p| p.last_pos) else {
        return View::default();
    };
    let limit = i64::from(radius) * i64::from(radius);
    let near = |pos: Vec2| pos.dist_sq(center) <= limit;

    let creatures = world.creatures().iter().filter(|c| near(c.pos));
    let mut entities: Vec<EntityState> = creatures
        .map(|c| EntityState {
            id: c.id,
            kind: EntityKind::Creature,
            owner: c.owner.unwrap_or(0),
            x: c.pos.x,
            y: c.pos.y,
            vx: c.vel.x,
            vy: c.vel.y,
            energy: (c.energy.clamp(0, MAX_ENERGY) / (MAX_ENERGY / 15)) as u8,
        })
        .collect();
    let food = world.food().iter().filter(|f| near(f.pos));
    entities.extend(food.map(|f| EntityState {
        id: f.id,
        kind: EntityKind::Food,
        owner: 0,
        x: f.pos.x,
        y: f.pos.y,
        vx: 0,
        vy: 0,
        energy: 0,
    }));
    if entities.len() > max {
        entities.sort_unstable_by_key(|e| (Vec2 { x: e.x, y: e.y }.dist_sq(center), e.id));
        entities.truncate(max);
    }
    entities.sort_unstable_by_key(|e| e.id);
    View {
        tick: world.tick(),
        entities,
    }
}
