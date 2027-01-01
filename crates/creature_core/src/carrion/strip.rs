//! La lanière d'une prise neuve (spec 054) : dans quel sens elle se tire, et jusqu'où la peau la porte.
//!
//! Une lanière est droite et le corps est rond : tirée en travers, elle passe vite dans le vide. La tête cède
//! donc vers le long de l'os, juste assez pour qu'elle tienne. La longueur rendue est la seule : la règle la
//! compte, l'image la dessine.
//!
//! En entiers, sur les seuls points de la table. Entre eux, la peau est la moyenne de leurs plans, chacun pesé
//! par sa distance (surfaces par moindres carrés mobiles, Alexa et al. 2001 ; aucun code repris).

use super::{flank, rounded, BoneFlesh, FleshTable, Spot, PLACES, SECTORS};

/// Longueur d'une direction.
const UNIT: i64 = 1_024;
/// Ce que la tête cède au plus : quatre pas de 10° [P].
const MOST_TURNS: usize = 4;
/// Cosinus et sinus d'un pas avant la gueule, puis de 0 à 50° : chaque sens se lit entre ses deux voisins.
const TURNS: [[i64; 2]; MOST_TURNS + 3] = [
    [1_008, -178],
    [1_024, 0],
    [1_008, 178],
    [962, 350],
    [887, 512],
    [784, 658],
    [658, 784],
];
/// La peau qui a tourné de plus de 60° depuis la prise ne porte plus la lanière.
const TURNED: i64 = UNIT / 2;
/// La peau se suit tous les 20 mm.
const STEP: i64 = 20;
/// La peau qui a tourné de plus de 120° est celle d'une autre face.
const OTHER: i64 = -UNIT / 2;
/// Une direction presque droite sur la peau ne dit plus rien, à plat.
const FLAT: i64 = UNIT / 4;
/// Un point plus près que 10 mm pèse comme à 10 mm.
const SOFT: i64 = 100;

type Way = [i64; 3];

/// Une prise neuve : sa place, sa gueule, et la lanière que la règle voudrait.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Grip {
    pub bone: usize,
    pub at_mm: [i16; 3],
    pub way: [i8; 3],
    pub long_mm: u16,
    pub tear_mm: u16,
}

/// Le sens où la tête tire, et la lanière qui part, au-delà de l'empreinte : jamais plus que voulu.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Strip {
    pub way: [i8; 3],
    pub tear_mm: u16,
}

/// Un point de la table, et vers où y regarde la peau.
struct Patch {
    at: Way,
    out: Way,
    /// Jusqu'où il répond de la peau, au carré.
    reach: i64,
    grounded: bool,
}

/// La peau au droit d'un point : vers où elle regarde, et de combien le point la dépasse.
struct Skin {
    out: Way,
    high: i64,
    held: bool,
}

impl FleshTable {
    /// La lanière d'une prise neuve, corps couché sur le flanc `side`. Un creux remordu garde le sens de sa
    /// première prise : rien ne se demande ici.
    pub fn strip(&self, grip: Grip, side: i8) -> Strip {
        let none = Strip {
            way: grip.way,
            tear_mm: 0,
        };
        let at = grip.at_mm.map(i64::from);
        let long = i64::from(grip.long_mm) / 2;
        // Jusqu'où va la lanière, et de quoi la peser : les points sont au plus à 200 mm les uns des autres.
        let far = long + i64::from(grip.tear_mm) + 300;
        let patches = self.patches(at, far, flank(side));
        // La peau de la prise : celle de son os d'abord, l'autre face du corps n'a rien à y dire.
        let Some(out) = self.out_at(grip.bone, at) else {
            return none;
        };
        let Some(out) = read(&patches, at, out).map(|skin| skin.out) else {
            return none;
        };
        let flat = |way: Way| {
            let over = dot(way, out);
            let flat = std::array::from_fn(|k| way[k] - rounded(out[k] * over, UNIT * UNIT));
            (dot(flat, flat) > FLAT * FLAT).then(|| unit(flat))
        };
        let bone = self.bones.get(grip.bone).and_then(run).and_then(flat);
        let mouth = flat(unit(grip.way.map(i64::from)));
        let Some(ahead) = mouth.or(bone) else {
            return none;
        };
        let across = cross(out, ahead);
        // Vers l'os, par le plus court : il n'a ni avant ni arrière. Sans os lisible, la tête ne cède pas.
        let along = bone.map_or(ahead, |b| if dot(ahead, b) < 0 { b.map(|v| -v) } else { b });
        let toward = if dot(across, along) < 0 { -1 } else { 1 };
        let ways = TURNS.map(|[cos, sin]| {
            unit(std::array::from_fn(|k| {
                ahead[k] * cos + across[k] * sin * toward
            }))
        });
        // La table est grossière : une lanière ne vaut que ce que valent aussi ses deux voisines, à 10° de part et
        // d'autre. Elle sort plus souvent trop courte que trop longue.
        let held = ways.map(|way| held(&patches, (at, out, way), grip));
        let mut best = none;
        for turn in 0..=MOST_TURNS {
            let way = ways[turn + 1];
            if turn > 0 && dot(cross(out, way), along) * toward <= 0 {
                // Plus loin que l'os lui-même.
                break;
            }
            let tear_mm = held[turn].min(held[turn + 1]).min(held[turn + 2]);
            if turn == 0 || tear_mm > best.tear_mm {
                let kept = turn == 0 && mouth.is_some();
                best = Strip {
                    way: if kept { grip.way } else { written(way) },
                    tear_mm,
                };
            }
            if best.tear_mm == grip.tear_mm {
                break;
            }
        }
        best
    }

    fn patches(&self, at: Way, far: i64, flank: usize) -> Vec<Patch> {
        let mut all = Vec::new();
        for bone in &self.bones {
            for (p, s) in spots(bone) {
                let here = bone.spots[p][s].at_mm.map(i64::from);
                let off = minus(here, at);
                if dot(off, off) > far * far {
                    continue;
                }
                all.push(Patch {
                    at: here,
                    out: unit(bone.spots[p][s].way.map(i64::from)),
                    reach: reach(bone, p, s),
                    grounded: bone.spots[p][s].grounded[flank],
                });
            }
        }
        all
    }

    /// Vers où regarde la peau au point de cet os le plus proche.
    fn out_at(&self, bone: usize, at: Way) -> Option<Way> {
        let bone = self.bones.get(bone)?;
        let far = |&(p, s): &(usize, usize)| {
            let off = minus(bone.spots[p][s].at_mm.map(i64::from), at);
            dot(off, off)
        };
        let (p, s) = spots(bone).min_by_key(far)?;
        Some(unit(bone.spots[p][s].way.map(i64::from)))
    }
}

/// Les points de cet os qui portent de la peau : place, secteur.
fn spots(bone: &BoneFlesh) -> impl Iterator<Item = (usize, usize)> + '_ {
    let all = (0..PLACES).flat_map(|p| (0..SECTORS).map(move |s| (p, s)));
    all.filter(|(p, s)| bone.spots[*p][*s].has_skin)
}

/// Le milieu d'un tour de peau.
fn middle(row: &[Spot; SECTORS]) -> Option<Way> {
    let held = row.iter().filter(|s| s.has_skin);
    let (sum, count) = held.fold(([0; 3], 0), |(sum, count), spot| {
        let at = spot.at_mm.map(i64::from);
        (std::array::from_fn(|k| sum[k] + at[k]), count + 1)
    });
    (count > 0).then(|| sum.map(|v: i64| rounded(v, count)))
}

/// Le long de l'os : du premier tour de peau au dernier.
fn run(bone: &BoneFlesh) -> Option<Way> {
    let first = bone.spots.iter().find_map(middle)?;
    let last = bone.spots.iter().rev().find_map(middle)?;
    (first != last).then(|| unit(minus(last, first)))
}

/// Jusqu'où ce point répond de la peau, au carré : l'écart à ses voisins.
fn reach(bone: &BoneFlesh, p: usize, s: usize) -> i64 {
    let here = bone.spots[p][s].at_mm.map(i64::from);
    let beside = |p: usize, s: usize| {
        let spot = bone.spots[p][s % SECTORS];
        spot.has_skin.then(|| spot.at_mm.map(i64::from))
    };
    let span = |a: Option<Way>, b: Option<Way>| {
        let count = i64::from(a.is_some()) + i64::from(b.is_some());
        let way = minus(a.unwrap_or(here), b.unwrap_or(here));
        dot(way, way) / (count * count).max(1)
    };
    let after = (p + 1 < PLACES).then(|| beside(p + 1, s)).flatten();
    let before = p.checked_sub(1).and_then(|p| beside(p, s));
    span(beside(p, s + 1), beside(p, s + SECTORS - 1)) + span(after, before) + SOFT
}

/// La peau au droit de `at`, parmi les points qui ne sont pas de l'autre face que `toward`.
fn read(patches: &[Patch], at: Way, toward: Way) -> Option<Skin> {
    let near = patches.iter().filter(|p| dot(p.out, toward) > OTHER * UNIT);
    let near = near.map(|p| (p, dot(minus(at, p.at), minus(at, p.at))));
    let (closest, least) = near.clone().min_by_key(|(_, far)| *far)?;
    let (mut out, mut high, mut total) = ([0; 3], 0, 0);
    for (patch, far) in near {
        let weight = UNIT * (least + SOFT) / (far + SOFT);
        let weight = weight * weight * weight;
        for (sum, value) in out.iter_mut().zip(patch.out) {
            *sum += weight * value;
        }
        high += weight * rounded(dot(minus(at, patch.at), patch.out), UNIT);
        total += weight;
    }
    Some(Skin {
        out: unit(out),
        high: rounded(high, total),
        held: least <= closest.reach && !closest.grounded,
    })
}

/// Ce que la peau porte de la lanière voulue, tirée à l'opposé de `ahead`, sur sa ligne du milieu, comme la suit
/// l'image. Les longueurs se lisent à plat, comme dans un creux.
fn held(patches: &[Patch], (at, out, ahead): (Way, Way, Way), grip: Grip) -> u16 {
    let half = i64::from(grip.long_mm) / 2;
    let whole = half + i64::from(grip.tear_mm);
    // La hauteur de la peau sur le plan de la prise.
    let (mut high, mut kept, mut y) = (0, 0, 0);
    while y < whole {
        y = (y + STEP).min(whole);
        let over = |high: i64| -> Way {
            std::array::from_fn(|k| at[k] + rounded(out[k] * high - ahead[k] * y, UNIT))
        };
        let skin = read(patches, over(high), out).and_then(|skin| {
            // Redescendre sur la peau, à l'aplomb du plan.
            let steep = rounded(dot(skin.out, out), UNIT).max(TURNED / 2);
            high -= rounded(skin.high * UNIT, steep);
            read(patches, over(high), out)
        });
        let holds = skin.is_some_and(|s| s.held && dot(s.out, out) >= TURNED * UNIT);
        // L'empreinte, elle, est bornée par la règle.
        if y > half && !holds {
            return (kept - half).max(0) as u16;
        }
        kept = y;
    }
    grip.tear_mm
}

fn dot(a: Way, b: Way) -> i64 {
    a.iter().zip(b).map(|(a, b)| a * b).sum()
}

fn minus(a: Way, b: Way) -> Way {
    std::array::from_fn(|k| a[k] - b[k])
}

/// Entre deux directions, ou deux écarts en mm : une direction.
fn cross(a: Way, b: Way) -> Way {
    unit([
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ])
}

/// À la longueur [`UNIT`] ; nulle, elle le reste.
fn unit(way: Way) -> Way {
    scaled(way, UNIT)
}

fn scaled(way: Way, to: i64) -> Way {
    let square: i128 = way.iter().map(|v| i128::from(*v).pow(2)).sum();
    let long = square.isqrt().max(1);
    way.map(|v| {
        let twice = 2 * i128::from(v) * i128::from(to) + long;
        twice.div_euclid(2 * long) as i64
    })
}

/// Telle qu'une bouchée l'écrit.
fn written(way: Way) -> [i8; 3] {
    scaled(way, 127).map(|v| v.clamp(-127, 127) as i8)
}

#[cfg(test)]
mod tests {
    use super::super::three_bones;
    use super::*;

    /// Une prise sur le flanc droit du tronc, qui est en l'air quand le corps est couché à gauche.
    fn flank_grip(way: [i8; 3], tear_mm: u16) -> Grip {
        Grip {
            bone: 0,
            at_mm: [-200, 700, 0],
            way,
            long_mm: 100,
            tear_mm,
        }
    }

    #[test]
    fn a_strip_along_the_bone_keeps_its_way_and_its_length() {
        let table = three_bones();
        for way in [[0, 0, 127], [0, 0, -127]] {
            let strip = table.strip(flank_grip(way, 250), -1);
            assert_eq!((strip.way, strip.tear_mm), (way, 250));
        }
        // Au bout du corps, elle s'arrête avec lui : 400 mm de tronc, moins l'empreinte, et de quoi
        // répondre du dernier point.
        let strip = table.strip(flank_grip([0, 0, 127], 900), -1);
        assert!((280..=500).contains(&strip.tear_mm), "{strip:?}");
    }

    #[test]
    fn a_strip_across_a_round_body_yields_toward_the_bone() {
        let table = three_bones();
        // Courte, elle tient en travers : 110 mm à plat, sur un rayon de 200.
        let short = flank_grip([0, 127, 0], 60);
        let strip = table.strip(short, -1);
        assert_eq!((strip.way, strip.tear_mm), (short.way, 60));
        // Longue, la tête cède de 40° et pas plus.
        for way in [[0, 127, 0], [0, -127, 0]] {
            let strip = table.strip(flank_grip(way, 300), -1);
            let turned = f64::from(strip.way[1]) / f64::from(way[1]);
            assert!((0.74..0.80).contains(&turned), "{strip:?}");
            // 60° de tour : 173 mm en travers, donc 226 de biais, moins 50 d'empreinte.
            assert!((110..=180).contains(&strip.tear_mm), "{strip:?}");
        }
        // Presque le long de l'os : elle s'y couche, sans le dépasser.
        let strip = table.strip(flank_grip([0, 80, 98], 320), -1);
        assert!(
            (0..70).contains(&strip.way[1]) && strip.tear_mm == 320,
            "{strip:?}"
        );
    }

    #[test]
    fn a_strip_never_goes_under_the_body() {
        let table = three_bones();
        // Au dos, tirée vers le flanc posé : elle s'arrête avant lui.
        let back = Grip {
            at_mm: [0, 900, 0],
            way: [-127, 0, 0],
            ..flank_grip([0; 3], 300)
        };
        let down = table.strip(back, -1);
        let free = table.strip(
            Grip {
                way: [127, 0, 0],
                ..back
            },
            -1,
        );
        assert!(down.tear_mm <= free.tear_mm, "{down:?} {free:?}");
        // Sur la cuisse, 80 mm de rayon : 69 en travers.
        let thigh = Grip {
            bone: 2,
            at_mm: [160, 450, -220],
            way: [127, 0, 0],
            long_mm: 60,
            tear_mm: 200,
        };
        let strip = table.strip(thigh, 1);
        assert!(strip.tear_mm <= 90, "{strip:?}");
        // Sans peau ni sens : rien ne part, et rien ne casse.
        for bone in [1, 7] {
            assert_eq!(table.strip(Grip { bone, ..thigh }, 1).tear_mm, 0);
        }
        let lost = Grip {
            at_mm: [i16::MAX; 3],
            way: [0; 3],
            long_mm: 3_000,
            tear_mm: u16::MAX,
            ..thigh
        };
        table.strip(lost, 1);
    }
}
