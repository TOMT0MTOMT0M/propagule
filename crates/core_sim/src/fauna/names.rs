//! Le nom d'une espèce (`docs/systemes/especes-du-monde.md`, « Le nom d'une espèce ») : les syllabes
//! des rivales de la mare, des finales à elle.

use super::{topic_seed, Topic, MOST_SPECIES};
use crate::pond::names::{is_fit, one};
use crate::Rng;
use std::sync::LazyLock;

/// Toutes en « e », pour dire « une ». Aucune n'est la fin d'une finale de rivale, ni l'inverse : une
/// espèce ne porte donc jamais le nom d'une rivale.
const ENDINGS: [&str; 12] = [
    "ande", "inde", "onde", "ilde", "olde", "erne", "urne", "arne", "orne", "ombe", "inthe", "ave",
];

/// Suites écartées en plus de celles des rivales : gênantes, dures à dire, ou qui font entendre un
/// mot courant, un peuple, une marque ou une œuvre.
const AVOID: [&str; 68] = [
    "amazon", "arab", "band", "bave", "bidon", "bomb", "bond", "born", "bous", "burn", "danon",
    "debil", "dik", "dildo", "dind", "dolf", "evoli", "falo", "ganon", "gaz", "god", "ilidan",
    "iran", "jedi", "jiz", "jud", "kevi", "kinder", "kirin", "kon", "koran", "ku", "lenin",
    "lminth", "momb", "mond", "mulan", "muzol", "naz", "nud", "nul", "obama", "pandor", "pedo",
    "peni", "pin", "puma", "rar", "rer", "roman", "rond", "sal", "sith", "sodom", "thinth",
    "thomb", "tinder", "tit", "uber", "urin", "vader", "vador", "vav", "vom", "zeld", "zidan",
    "zomb", "zoro",
];

/// Mots, prénoms et lieux que ces syllabes savent faire entendre, dans leur orthographe : la
/// comparaison se fait à l'oreille ([`heard`]).
const WORDS: [&str; 113] = [
    "abonde", "adelinde", "adorne", "alemande", "almande", "amande", "aminthe", "armande",
    "arminde", "arverne", "athande", "attende", "averne", "azande", "baderne", "banande", "batave",
    "bathilde", "belinde", "benilde", "brunilde", "cadave", "caserne", "casilde", "caverne",
    "colombe", "commande", "corinthe", "coturne", "delave", "demande", "detende", "dethande",
    "dorinde", "durande", "etende", "ethande", "falerne", "filinthe", "flamande", "florinde",
    "galande", "galerne", "gaverne", "golande", "gonave", "governe", "gunilde", "hiberne",
    "hiverne", "hollande", "humilde", "inonde", "isilde", "isolde", "jiberne", "jolande",
    "jurande", "kedave", "kobolde", "ladrave", "lalande", "lalinde", "lalonde", "lamande",
    "lamarne", "lavande", "laverne", "limande", "litorne", "livorne", "luzerne", "madrilde",
    "malorne", "marmande", "materne", "mathilde", "melinde", "mirande", "mirinde", "mirmande",
    "modave", "moderne", "moldave", "normande", "olave", "olinde", "olinthe", "olivande",
    "palombe", "paterne", "perinthe", "polande", "poterne", "redonde", "relave", "rolande",
    "romilde", "rotilde", "rotonde", "saturne", "saverne", "sedrolde", "serinde", "serinthe",
    "tadorne", "taverne", "tirande", "tirinthe", "verande", "viverne", "zalande", "zelande",
];

static HEARD: LazyLock<Vec<String>> = LazyLock::new(|| WORDS.map(heard).to_vec());

/// Lettres du début qui distinguent deux espèces d'un monde.
const HEAD: usize = 3;

/// Le nom de l'espèce `number` du monde dont le premier corps a la graine `bodies`. Chaque espèce a
/// ses propres dés et passe après celles qui la précèdent.
pub(super) fn draw(bodies: u64, number: u32) -> String {
    debug_assert!((number as usize) < MOST_SPECIES);
    let mut names: Vec<String> = Vec::new();
    for number in 0..=number {
        let mut rng = Rng::new(topic_seed(bodies, Topic::Names, number));
        let name = loop {
            let name = one(&mut rng, &ENDINGS);
            let is_taken = names.iter().any(|n| n[..HEAD] == name[..HEAD]);
            if !is_taken && is_good(&name) {
                break name;
            }
        };
        names.push(name);
    }
    let mut name = names.pop().unwrap_or_default();
    name[..1].make_ascii_uppercase();
    name
}

fn is_good(name: &str) -> bool {
    is_fit(name)
        && !is_heavy(name)
        && !AVOID.iter().any(|a| name.contains(a))
        && !HEARD.contains(&heard(name))
}

/// Un mot à peu près comme on l'entend : « k » vaut « c », « z » vaut « s », le « h » se tait, une
/// lettre double en vaut une. « Kazerne » et « caserne » deviennent le même mot.
fn heard(word: &str) -> String {
    let mut heard = String::new();
    for letter in word.chars().filter(|letter| *letter != 'h') {
        let letter = match letter {
            'k' => 'c',
            'z' => 's',
            other => other,
        };
        if !heard.ends_with(letter) {
            heard.push(letter);
        }
    }
    heard
}

/// Une paire de lettres redite aussitôt, trop de « r », ou deux groupes qui se répondent.
fn is_heavy(name: &str) -> bool {
    let stutters = name.as_bytes().windows(4).any(|w| w[..2] == w[2..]);
    let clusters = name.matches("nd").count() + name.matches("ld").count();
    stutters || clusters > 1 || name.matches('r').count() > 2
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::pond::names::ENDINGS as RIVALS;
    use std::collections::BTreeSet;

    #[test]
    fn no_species_can_bear_the_name_of_a_rival() {
        for ours in ENDINGS {
            assert!(ours.ends_with('e'));
            for theirs in RIVALS {
                assert!(!ours.ends_with(theirs) && !theirs.ends_with(ours));
            }
        }
    }

    #[test]
    fn known_and_awkward_words_are_refused() {
        for name in [
            "dildorne",
            "korande",
            "vadorne",
            "viverne",
            "vothombe",
            "lamande",
            "salerne",
            "ave",
            "drularverne",
        ] {
            assert!(!is_good(name), "{name}");
        }
        // Lourds : une paire redite, trois « r », deux groupes qui se répondent.
        for name in ["zizilde", "brervarne", "fandolde"] {
            assert!(is_heavy(name) && !is_good(name), "{name}");
        }
        // À l'oreille, un mot courant.
        for name in [
            "kazerne", "kaverne", "komande", "iverne", "sathurne", "izolde", "olande",
        ] {
            assert!(!is_good(name), "{name}");
        }
        for name in ["olorne", "kinolde", "jobinthe", "vobinthe", "drulombe"] {
            assert!(is_good(name), "{name}");
        }
        assert_eq!(heard("hollande"), heard("olande"));
        assert_eq!(heard("rotonde"), heard("rothonde"));
    }

    #[test]
    fn a_world_never_repeats_a_name() {
        let worlds = [0, 1, u64::MAX].into_iter().chain((2..19).map(|s| s << 40));
        for bodies in worlds {
            let names: Vec<_> = (0..MOST_SPECIES as u32).map(|n| draw(bodies, n)).collect();
            let heads: BTreeSet<_> = names.iter().map(|n| n[..HEAD].to_lowercase()).collect();
            assert_eq!(heads.len(), MOST_SPECIES);
            for name in &names {
                let lower = name.to_lowercase();
                assert!((5..=8).contains(&name.len()), "{name}");
                assert!(lower.bytes().all(|b| b.is_ascii_lowercase()), "{name}");
                assert!(name.starts_with(|c: char| c.is_ascii_uppercase()));
                assert!(!is_heavy(&lower) && is_good(&lower), "{name}");
            }
        }
    }
}
