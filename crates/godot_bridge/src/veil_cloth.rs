//! La toile d'une aile (P22) pour Godot : `creature_mesh::veil_cloth`. Le pont ne fait que
//! convertir ; aucune règle ici. Mètres, Y vers le haut. Une entrée mal formée donne `false` ou un
//! tableau vide, et ne change rien à l'étoffe.
//!
//! **Passage des données.** `setup` et `set_body`, rares, prennent des dictionnaires. `step`, appelé
//! à chaque image pour chaque aile, n'en prend pas : un dictionnaire coûterait à chaque fois une
//! vingtaine de clés à créer côté GDScript et autant à relire ici. Il prend des arguments
//! positionnels et les tableaux `Packed*` que l'appelant tient déjà (passés sans copie) ; les sept
//! nombres vont dans un seul `PackedFloat32Array`, gdext ne prenant pas plus de 14 arguments.
//!
//! **Fil d'exécution : le fil principal seulement.** Sans la feature `experimental-threads` de gdext
//! (absente ici), tout appel au moteur depuis un autre fil panique avec les garde-fous et n'est pas
//! défini sans eux (`godot-ffi`, `BindingStorage::ensure_main_thread`). Ne pas appeler `VeilSolver`
//! depuis `WorkerThreadPool` : les ailes se résolvent l'une après l'autre.

use creature_mesh::glam::Vec3;
use creature_mesh::veil_cloth::{VeilBody, VeilCloth, VeilFrame, VeilShape};
use godot::builtin::{PackedVector2Array, PackedVector4Array, Vector4};
use godot::prelude::*;

/// `delta`, `fan`, `open`, `rate`, `soak`, `load`, `speed`.
const SCALARS: usize = 7;

/// La toile d'une aile. Une instance par aile, à créer une fois.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct VeilSolver {
    base: Base<RefCounted>,
    wing: Wing,
}

#[godot_api]
impl VeilSolver {
    /// Prépare l'aile. Toutes les clés sont obligatoires. Il y a autant de panneaux que de rayons :
    /// un entre deux rayons voisins, puis celui du flanc. Rangées : 10 ; points en travers : 5.
    ///
    /// `shape` : `side` (+1 ou -1), `fore` (bool : aile de devant, `wing.pair == 0`), `scale`
    /// (hauteur de hanche, m, plus de 0), `length` (PackedFloat32Array : un rayon chacun, m),
    /// `spar` (int : points de l'épaule au poignet, 2 ou plus), `width` (PackedFloat32Array,
    /// panneaux × 10, m), `long` (PackedFloat32Array, panneaux × 10 × 5 : fil au repos depuis la
    /// rangée d'avant, 0 au rang 0), `rim` (PackedVector2Array, 10 couples : tronçon du bras, -1
    /// pour le dernier rayon, et fraction de 0 à 1).
    ///
    /// `body` : voir `set_body`.
    ///
    /// Faux si une clé manque, a un autre type ou une taille fausse ; l'aile est alors vide jusqu'au
    /// prochain `setup` réussi.
    #[func]
    fn setup(&mut self, shape: VarDictionary, body: VarDictionary) -> bool {
        match (read_shape(&shape), read_body(&body)) {
            (Some(shape), Some(body)) => self.wing.setup(shape, body),
            _ => self.wing.clear(),
        }
    }

    /// Change les capsules du corps (squelette relu) ; l'étoffe renaît au `step` suivant. Clés, toutes
    /// obligatoires : `square` (PackedFloat32Array : carré de la longueur, m²), `thick` (rayon au
    /// départ, m), `taper` (rayon à l'arrivée moins rayon au départ, m), `near`
    /// (PackedInt32Array : indices des capsules du dos, de la queue et des pattes de ce côté),
    /// `front` (PackedInt32Array : cou et tête). Faux si refusé ou avant `setup` ; l'ancien corps
    /// reste.
    #[func]
    fn set_body(&mut self, body: VarDictionary) -> bool {
        read_body(&body).is_some_and(|body| self.wing.set_body(body))
    }

    /// Oublie le mouvement acquis (déplacement forcé) : au `step` suivant l'étoffe repart de ses
    /// cibles.
    #[func]
    fn reset(&mut self) {
        self.wing.reset();
    }

    /// Avance d'une image et rend la nappe que lit le shader (`sheet` de `veil_cloth.gd`) :
    /// panneaux × 10 × 5 positions (xyz relatif à `origin`, m ; w : repli de 0 à 1), puis autant de
    /// plis (xyz : sens ; w : ampleur, m). Vide si l'entrée est refusée ou avant `setup`.
    ///
    /// - `scalars` : `[delta (s), fan (0 ouvert, 1 fermé), open (0 à 1), rate (vitesse du geste),
    ///   soak (0 à 1), load (charge), speed (vitesse air, m/s)]`, 7 valeurs.
    /// - `origin` : point qui suit le corps, monde ; `jump` : son déplacement depuis l'image d'avant
    ///   (plus de 1,5 m : l'étoffe renaît).
    /// - `axes` : repère du dos (`fold.frame`) : x travers, y haut, z avant.
    /// - `air`, `push` : air relatif et poids du corps ressenti.
    /// - `spar` : épaule, coudes, poignet, **dans le monde** (`shape.spar` points).
    /// - `aim` : cibles des rayons (rayons × 10) ; `pins` : pinces du flanc (10) ; les deux
    ///   **relatifs à `origin`**.
    /// - `from`, `axis` : départ (monde) et axe de chaque capsule du corps (`flesh.from`,
    ///   `flesh.axis`), autant que `square`.
    /// - `floors` : hauteur du sol (monde) sous le pli puis sous le bout de chaque rayon (rayons × 2) ;
    ///   `-INF` : pas de sol.
    /// - `below` : `points()` de l'aile du dessous, déjà avancée dans cette image et de même
    ///   `origin` ; vide : aucune.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn step(
        &mut self,
        scalars: PackedFloat32Array,
        origin: Vector3,
        jump: Vector3,
        axes: Basis,
        air: Vector3,
        push: Vector3,
        spar: PackedVector3Array,
        aim: PackedVector3Array,
        pins: PackedVector3Array,
        from: PackedVector3Array,
        axis: PackedVector3Array,
        floors: PackedFloat32Array,
        below: PackedVector3Array,
    ) -> PackedVector4Array {
        let sheet = self.wing.step(&Input {
            scalars: scalars.as_slice(),
            origin,
            jump,
            axes: [axes.col_a(), axes.col_b(), axes.col_c()],
            air,
            push,
            spar: spar.as_slice(),
            aim: aim.as_slice(),
            pins: pins.as_slice(),
            from: from.as_slice(),
            axis: axis.as_slice(),
            floors: floors.as_slice(),
            below: below.as_slice(),
        });
        let mut out = PackedVector4Array::new();
        out.resize(sheet.len());
        for (to, [x, y, z, w]) in out.as_mut_slice().iter_mut().zip(sheet) {
            *to = Vector4::new(*x, *y, *z, *w);
        }
        out
    }

    /// Points de la nappe, relatifs à `origin` : panneaux × 10 × 5. Vide avant le premier `step` et
    /// après `reset` ou `set_body` : se passe tel quel en `below` à l'aile du dessus.
    #[func]
    fn points(&self) -> PackedVector3Array {
        packed(self.wing.points())
    }

    /// Points des rayons, relatifs à `origin` : rayons × 10. Vide dans les mêmes cas que `points`.
    #[func]
    fn rays(&self) -> PackedVector3Array {
        packed(self.wing.rays())
    }
}

fn packed(points: &[Vec3]) -> PackedVector3Array {
    points.iter().map(|p| Vector3::new(p.x, p.y, p.z)).collect()
}

fn read<T: FromGodot>(data: &VarDictionary, key: &str) -> Option<T> {
    data.get(key)?.try_to::<T>().ok()
}

/// Un nombre, `float` ou `int`.
fn number(data: &VarDictionary, key: &str) -> Option<f32> {
    let value = data.get(key)?;
    match value.try_to::<f64>() {
        Ok(x) => Some(x as f32),
        Err(_) => value.try_to::<i64>().ok().map(|x| x as f32),
    }
}

fn floats(data: &VarDictionary, key: &str) -> Option<Vec<f32>> {
    Some(read::<PackedFloat32Array>(data, key)?.to_vec())
}

/// Indices de capsules ; un négatif refuse le tableau.
fn indices(data: &VarDictionary, key: &str) -> Option<Vec<usize>> {
    as_indices(read::<PackedInt32Array>(data, key)?.as_slice())
}

fn as_indices(list: &[i32]) -> Option<Vec<usize>> {
    list.iter().map(|i| usize::try_from(*i).ok()).collect()
}

fn read_shape(data: &VarDictionary) -> Option<VeilShape> {
    let rim = read::<PackedVector2Array>(data, "rim")?;
    Some(VeilShape {
        side: number(data, "side")?,
        fore: read(data, "fore")?,
        scale: number(data, "scale")?,
        length: floats(data, "length")?,
        spar: usize::try_from(read::<i64>(data, "spar")?).ok()?,
        width: floats(data, "width")?,
        long: floats(data, "long")?,
        rim: rim.as_slice().iter().map(|s| [s.x, s.y]).collect(),
    })
}

fn read_body(data: &VarDictionary) -> Option<VeilBody> {
    Some(VeilBody {
        square: floats(data, "square")?,
        thick: floats(data, "thick")?,
        taper: floats(data, "taper")?,
        near: indices(data, "near")?,
        front: indices(data, "front")?,
    })
}

/// Les arguments de `step`, tableaux empruntés à Godot.
struct Input<'a> {
    scalars: &'a [f32],
    origin: Vector3,
    jump: Vector3,
    axes: [Vector3; 3],
    air: Vector3,
    push: Vector3,
    spar: &'a [Vector3],
    aim: &'a [Vector3],
    pins: &'a [Vector3],
    from: &'a [Vector3],
    axis: &'a [Vector3],
    floors: &'a [f32],
    below: &'a [Vector3],
}

/// Ce que fait `VeilSolver`, sans types du moteur.
#[derive(Default)]
struct Wing {
    cloth: Option<VeilCloth>,
    /// Tampons de conversion, gardés d'une image à l'autre : `spar`, `aim`, `pins`, `from`,
    /// `axis`, `below`.
    scratch: [Vec<Vec3>; 6],
}

fn vec3(v: Vector3) -> Vec3 {
    Vec3::new(v.x, v.y, v.z)
}

impl Wing {
    /// Toujours faux, pour les refus.
    fn clear(&mut self) -> bool {
        self.cloth = None;
        false
    }

    fn setup(&mut self, shape: VeilShape, body: VeilBody) -> bool {
        self.cloth = VeilCloth::new(shape, body).ok();
        self.cloth.is_some()
    }

    fn set_body(&mut self, body: VeilBody) -> bool {
        self.cloth
            .as_mut()
            .is_some_and(|cloth| cloth.set_body(body).is_ok())
    }

    fn reset(&mut self) {
        if let Some(cloth) = &mut self.cloth {
            cloth.reset();
        }
    }

    fn step(&mut self, input: &Input) -> &[[f32; 4]] {
        let Some(cloth) = &mut self.cloth else {
            return &[];
        };
        let Ok([delta, fan, open, rate, soak, load, speed]) =
            <[f32; SCALARS]>::try_from(input.scalars)
        else {
            return &[];
        };
        let lists = [
            input.spar,
            input.aim,
            input.pins,
            input.from,
            input.axis,
            input.below,
        ];
        for (to, list) in self.scratch.iter_mut().zip(lists) {
            to.clear();
            to.extend(list.iter().copied().map(vec3));
        }
        let [spar, aim, pins, from, axis, below] = &self.scratch;
        let frame = VeilFrame {
            delta,
            origin: vec3(input.origin),
            jump: vec3(input.jump),
            axes: input.axes.map(vec3),
            fan,
            open,
            rate,
            spar,
            aim,
            pins,
            from,
            axis,
            floors: input.floors,
            below,
            air: vec3(input.air),
            push: vec3(input.push),
            soak,
            load,
            speed,
        };
        cloth.step(&frame).unwrap_or(&[])
    }

    /// L'étoffe, si ses points veulent dire quelque chose.
    fn born(&self) -> Option<&VeilCloth> {
        self.cloth.as_ref().filter(|cloth| cloth.is_born())
    }

    fn points(&self) -> &[Vec3] {
        self.born().map_or(&[], VeilCloth::points)
    }

    fn rays(&self) -> &[Vec3] {
        self.born().map_or(&[], VeilCloth::rays)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use creature_mesh::veil_cloth::{COLS, ROWS};

    const RAYS: usize = 3;

    fn shape() -> VeilShape {
        VeilShape {
            side: 1.0,
            fore: true,
            scale: 0.4,
            length: vec![0.5; RAYS],
            spar: 3,
            width: vec![0.15; RAYS * ROWS],
            long: vec![0.055; RAYS * ROWS * COLS],
            rim: (0..ROWS).map(|r| [-1.0, r as f32 / 9.0]).collect(),
        }
    }

    fn body() -> VeilBody {
        VeilBody {
            square: vec![0.25],
            thick: vec![0.08],
            taper: vec![-0.02],
            near: vec![0],
            front: vec![],
        }
    }

    /// Une image d'une aile ouverte ; `scalars` et `aim` se remplacent d'un essai à l'autre.
    fn run(wing: &mut Wing, scalars: &[f32], aim: &[Vector3]) -> Vec<[f32; 4]> {
        let spar = [0.0, 0.15, 0.3].map(|x| Vector3::new(0.1 + x, 1.0, 0.0));
        let pins: Vec<_> = (0..ROWS)
            .map(|r| Vector3::new(0.1, 1.0, -0.05 * r as f32))
            .collect();
        wing.step(&Input {
            scalars,
            origin: Vector3::new(0.0, 1.0, 0.0),
            jump: Vector3::ZERO,
            axes: [Vector3::RIGHT, Vector3::UP, Vector3::BACK],
            air: Vector3::new(0.0, 0.0, -3.0),
            push: Vector3::ZERO,
            spar: &spar,
            aim,
            pins: &pins,
            from: &[Vector3::new(0.0, 1.0, -0.25)],
            axis: &[Vector3::new(0.0, 0.0, 0.5)],
            floors: &[f32::NEG_INFINITY; RAYS * 2],
            below: &[],
        })
        .to_vec()
    }

    fn aim() -> Vec<Vector3> {
        (0..RAYS * ROWS)
            .map(|n| {
                let (k, i) = ((n / ROWS) as f32, (n % ROWS) as f32);
                Vector3::new(0.4 + 0.05 * i, 0.0, -0.02 * i * k)
            })
            .collect()
    }

    const OPEN: [f32; SCALARS] = [0.016, 0.0, 1.0, 0.0, 0.0, 1.0, 5.0];

    fn ready() -> Wing {
        let mut wing = Wing::default();
        assert!(wing.setup(shape(), body()));
        wing
    }

    #[test]
    fn a_step_gives_every_point_of_the_shape() {
        let mut wing = ready();
        assert!(wing.points().is_empty() && wing.rays().is_empty());
        let sheet = run(&mut wing, &OPEN, &aim());
        assert_eq!(sheet.len(), RAYS * ROWS * COLS * 2);
        assert!(sheet.iter().flatten().all(|x| x.is_finite()));
        assert_eq!(wing.points().len(), RAYS * ROWS * COLS);
        assert_eq!(wing.rays().len(), RAYS * ROWS);
        wing.reset();
        assert!(wing.points().is_empty());
    }

    #[test]
    fn bad_input_gives_nothing_and_changes_nothing() {
        let mut empty = Wing::default();
        assert!(run(&mut empty, &OPEN, &aim()).is_empty());
        assert!(!empty.set_body(body()));
        let short = VeilShape {
            width: vec![0.15; 3],
            ..shape()
        };
        assert!(!empty.setup(short, body()));
        assert!(!empty.setup(
            shape(),
            VeilBody {
                near: vec![4],
                ..body()
            }
        ));
        assert_eq!(as_indices(&[0, -1]), None);

        let (mut wing, mut twin) = (ready(), ready());
        let good = aim();
        run(&mut wing, &OPEN, &good);
        run(&mut twin, &OPEN, &good);
        assert!(run(&mut wing, &OPEN[..6], &good).is_empty());
        assert!(run(&mut wing, &OPEN, &good[1..]).is_empty());
        let mut broken = good.clone();
        broken[4].x = f32::NAN;
        assert!(run(&mut wing, &OPEN, &broken).is_empty());
        assert!(!wing.set_body(VeilBody {
            thick: vec![],
            ..body()
        }));
        assert_eq!(run(&mut wing, &OPEN, &good), run(&mut twin, &OPEN, &good));
    }

    #[test]
    fn twin_solvers_give_the_same_sheet() {
        let (mut wing, mut twin) = (ready(), ready());
        let good = aim();
        for _ in 0..20 {
            assert_eq!(run(&mut wing, &OPEN, &good), run(&mut twin, &OPEN, &good));
        }
    }
}
