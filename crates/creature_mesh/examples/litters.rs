//! Portées de chaque plan de corps : `cargo run -p creature_mesh --example litters`.

use creature_mesh::brood::{litter, Habits};
use creature_mesh::families;
use creature_mesh::samples::{rebuilt, Build};

fn main() {
    let sizes = [1_000, 440, 420, 620];
    for (plan, size) in families::all().unwrap().iter().zip(sizes) {
        let mut body = rebuilt(plan, &Build::uniform(size)).unwrap();
        for birth in 0..7 {
            println!("size {size}, birth {birth}");
            let young = litter(&body, Habits::default(), birth);
            for h in &young {
                println!("  {:?}: {:?} / {:?}", h.nature, h.gain, h.cost);
            }
            body = young[birth as usize % young.len()].recipe.clone();
        }
    }
}
