//! L'arrêt écouté : une peau que plus personne n'attend s'arrête, et ne rend rien.

use creature_mesh::Stop;
use creature_mesh::{
    build, build_until, dress, families, grow, grow_until, MeshError, Pattern, Quality,
};
use std::time::Duration;

/// Un motif qui ne finirait jamais seul.
const ENDLESS: Pattern = Pattern {
    feed: 0.037,
    kill: 0.0605,
    axis: 1.7,
    steps: usize::MAX,
    seed: 9,
};

#[test]
fn a_stopped_skin_gives_nothing() {
    let recipe = families::stilts().unwrap();
    let stop = Stop::default();
    let mesh = build_until(&recipe, Quality::Preview, &stop).unwrap();
    std::thread::scope(|scope| {
        scope.spawn(|| {
            std::thread::sleep(Duration::from_millis(30));
            stop.raise();
        });
        // Les fils du motif quittent tous au même tour : ce test finit, ou l'arrêt ne marche pas.
        assert!(grow_until(mesh, &ENDLESS, &stop).is_none());
    });
    let halted = build_until(&recipe, Quality::Preview, &stop);
    assert_eq!(halted.unwrap_err(), MeshError::Stopped);
    let short = Pattern {
        steps: 1,
        ..ENDLESS
    };
    let skin = dress(build(&recipe, Quality::Preview).unwrap(), &short);
    assert!(skin.levelled_until(&stop).is_none());
}

/// Un arrêt jamais levé ne change pas un bit : `Debug` écrit chaque flottant en entier.
#[test]
fn an_idle_stop_changes_nothing() {
    let recipe = families::stilts().unwrap();
    let stop = Stop::default();
    let pattern = Pattern {
        steps: 101,
        ..ENDLESS
    };
    let mesh = build(&recipe, Quality::Preview).unwrap();
    let heard = build_until(&recipe, Quality::Preview, &stop).unwrap();
    assert!(format!("{heard:?}") == format!("{mesh:?}"));
    let skin = grow(mesh, &pattern).wear(recipe.parts());
    let heard = grow_until(heard, &pattern, &stop).unwrap();
    let heard = heard.wear(recipe.parts());
    assert!(format!("{heard:?}") == format!("{skin:?}"));
    let (heard, skin) = (heard.levelled_until(&stop).unwrap(), skin.levelled());
    assert!(!skin.levels.is_empty());
    assert!(format!("{heard:?}") == format!("{skin:?}"));
}
