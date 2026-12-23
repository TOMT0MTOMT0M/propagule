//! Noms des lignées rivales : des syllabes, jamais une liste (règle 10).

use crate::Rng;

/// Longueur d'un nom, en lettres. La règle permet quatre, mais les plus courts retombent souvent
/// sur un prénom ou un mot courant.
const LETTERS: std::ops::RangeInclusive<usize> = 5..=8;

/// Attaques de syllabe, choisies pour se lire d'une seule façon en français.
const FIRST: [&str; 20] = [
    "b", "br", "d", "dr", "f", "fl", "g", "gl", "j", "k", "l", "m", "n", "p", "pl", "r", "s", "t",
    "v", "z",
];
const INNER: [&str; 16] = [
    "b", "d", "dr", "l", "lm", "ld", "m", "n", "nd", "r", "rv", "rm", "v", "vr", "z", "th",
];
const VOWELS: [&str; 5] = ["a", "e", "i", "o", "u"];
/// Voyelles après un « g », pour qu'il reste dur.
const OPEN: [&str; 3] = ["a", "o", "u"];
const ENDINGS: [&str; 12] = [
    "a", "o", "ia", "ys", "or", "une", "ane", "ule", "ume", "io", "elle", "ore",
];

/// Suites de lettres qu'aucun nom ne contient : grossières, gênantes, dures à dire, ou trop proches
/// d'un mot courant ou d'une marque.
const BANNED: [&str; 46] = [
    "lamel", "vizi", "gold", "imun", "nerv", "sol", "ror", "mum", "nun", "lul", "rur", "mund",
    "anal", "anus", "bais", "bit", "bord", "caca", "con", "cul", "drog", "fesse", "fion", "fuk",
    "gay", "gland", "kaka", "merd", "mong", "mor", "nazi", "neg", "nib", "nik", "pede", "pip",
    "pis", "por", "put", "sado", "sex", "sida", "tare", "tet", "viol", "zob",
];

/// Des noms d'initiales toutes différentes.
pub fn draw(rng: &mut Rng, count: usize) -> Vec<String> {
    let mut names: Vec<String> = Vec::new();
    while names.len() < count {
        let name = one(rng);
        let taken = names.iter().any(|n| n.as_bytes()[0] == name.as_bytes()[0]);
        if LETTERS.contains(&name.len()) && !taken && !BANNED.iter().any(|b| name.contains(b)) {
            names.push(name);
        }
    }
    for name in &mut names {
        name[..1].make_ascii_uppercase();
    }
    names
}

fn pick(rng: &mut Rng, from: &[&'static str]) -> &'static str {
    from[rng.below(from.len() as u32) as usize]
}

/// Une attaque ou une voyelle, une ou deux syllabes, une finale.
fn one(rng: &mut Rng) -> String {
    let mut name = String::new();
    if rng.below(4) > 0 {
        name += pick(rng, &FIRST);
    }
    let hard = name.starts_with('g');
    name += pick(rng, if hard { &OPEN } else { &VOWELS });
    if rng.below(3) == 0 {
        name += pick(rng, &INNER);
        name += pick(rng, &VOWELS);
    }
    name += pick(rng, &INNER);
    name += pick(rng, &ENDINGS);
    name
}
