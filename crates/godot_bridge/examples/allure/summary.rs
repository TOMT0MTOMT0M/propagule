//! Le résumé du relevé, en Markdown : les six questions de `resume.md`, dans l'ordre. Aucune durée ici :
//! deux passages rendent les mêmes octets.

use crate::measure::{Broken, RATIOS};
use crate::{Found, Row};
use core_sim::fauna::{Diet, PROVINCES};
use creature_mesh::fauna::{breed_as_read, breeds_within, LEAST_BREEDS};
use creature_mesh::species::{band, Reference, TRIES};
use std::collections::BTreeMap;
use std::fmt::{Error, Write};

/// Le groupe où une bête se compte.
type Group = fn(&Found) -> String;

/// Les plans de carnassier, d'après l'audit du 31/12/2026 (note 5, § 2), plus les deux oiseaux de chair.
const CARNIVORE_PLANS: [&str; 9] = [
    "hound", "stalker", "prowler", "weasel", "otter", "monitor", "strider", "soarer", "pelican",
];
/// Ce que cet audit avait calculé, par niveau, à parts égales entre les bâtis.
const AUDIT: [[f64; 3]; 2] = [[11.0, 26.0, 29.0], [25.0, 21.0, 14.0]];
/// Bêtes montrées à chaque bout d'un rapport, puis au classement général.
const EXTREMES: usize = 3;
const WORST: usize = 30;

type Alive<'a> = (&'a Row, &'a Found);

pub fn write(rows: &[Row], player: &str, own: &Reference) -> Result<String, Error> {
    let alive: Vec<Alive> = rows
        .iter()
        .filter_map(|r| Some((r, r.found.as_ref()?)))
        .collect();
    let mut out = String::new();
    let worlds = rows
        .iter()
        .map(|r| r.world)
        .collect::<std::collections::BTreeSet<_>>();
    writeln!(
        out,
        "# Relevé de l'allure des bêtes\n\n{} mondes, {} espèces, dont {} sans corps. Joueur de référence : \
         `{player}`, {:.1} kg. Outil : `crates/godot_bridge/examples/allure/`.",
        worlds.len(),
        rows.len(),
        rows.len() - alive.len(),
        own.mass_g as f64 / 1_000.0,
    )?;
    offered(&mut out, own)?;
    niche(&mut out, &alive)?;
    spreads(&mut out, &alive)?;
    worst(&mut out, &alive)?;
    twins(&mut out, rows)?;
    skipped(&mut out, rows, &alive)?;
    Ok(out)
}

/// Combien de bâtis chaque niveau offre à ce joueur, avant le milieu et le régime.
fn offered(out: &mut String, own: &Reference) -> Result<(), Error> {
    writeln!(
        out,
        "\n| Niveau | masses | bâtis de cette masse |\n|---|---|---|"
    )?;
    for level in -1..=1 {
        let (low, high) = band(own, level);
        let count = breeds_within((low, high));
        let short = if count < LEAST_BREEDS {
            format!(", complétés à {LEAST_BREEDS}")
        } else {
            String::new()
        };
        let [low, high] = [low, high].map(|g| g as f64 / 1_000.0);
        writeln!(
            out,
            "| {level} | {low:.1} à {high:.1} kg | {count}{short} |"
        )?;
    }
    Ok(())
}

fn part(count: usize, of: usize) -> String {
    if of == 0 {
        return "–".into();
    }
    format!("{:.1} % ({count}/{of})", 100.0 * count as f64 / of as f64)
}

fn niche(out: &mut String, alive: &[Alive]) -> Result<(), Error> {
    writeln!(out, "\n## 1. Bâti contre régime\n")?;
    writeln!(
        out,
        "| Niveau | chasseurs et charognards sur un plan à sabots | audit | mangeurs de chair au sens du \
         code (chair ≥ 24) sur sabots | brouteurs sur un plan de carnassier | audit |\n|---|---|---|---|---|---|"
    )?;
    let eats_flesh = |r: &Row| matches!(r.diet, Diet::Hunter | Diet::Scavenger);
    let grazes = |r: &Row| r.diet == Diet::Grazer;
    let share = |level: Option<i32>, eats: &dyn Fn(&Row) -> bool, on: &dyn Fn(&Found) -> bool| {
        let own: Vec<&Alive> = (alive.iter())
            .filter(|(r, f)| level.is_none_or(|l| f.made.level == l) && eats(r))
            .collect();
        part(own.iter().filter(|(_, f)| on(f)).count(), own.len())
    };
    let hoofed = |f: &Found| f.m.hoofed_plan;
    let hunts = |f: &Found| CARNIVORE_PLANS.contains(&f.made.breed);
    for level in [Some(-1), Some(0), Some(1), None] {
        let audit = |k: usize| {
            level.map_or("–".into(), |l| {
                format!("{:.0} %", AUDIT[k][(l + 1) as usize])
            })
        };
        writeln!(
            out,
            "| {} | {} | {} | {} | {} | {} |",
            level.map_or("tous".into(), |l| l.to_string()),
            share(level, &eats_flesh, &hoofed),
            audit(0),
            share(level, &|r| r.order.traits.flesh >= 24, &hoofed),
            share(level, &grazes, &hunts),
            audit(1),
        )?;
    }
    writeln!(
        out,
        "\nBâtis tirés, tous régimes, puis chez les chasseurs :\n"
    )?;
    writeln!(
        out,
        "| Bâti | pied lu | métatarse / fémur lu | espèces | chasseurs | brouteurs |\n|---|---|---|---|---|---|"
    )?;
    let mut breeds: BTreeMap<&str, [usize; 4]> = BTreeMap::new();
    for (r, f) in alive {
        let counts = breeds.entry(f.made.breed).or_default();
        counts[0] += 1;
        counts[1] += usize::from(r.diet == Diet::Hunter);
        counts[2] += usize::from(grazes(r));
        counts[3] = usize::from(f.m.hoofed_plan);
    }
    for (breed, [all, hunters, grazers, hoof]) in breeds {
        let foot = if hoof == 1 { "sabot" } else { "" };
        let [femur, _, canon] = breed_as_read(breed).map_or([1; 3], |b| b.hind);
        let canon = f64::from(canon) / f64::from(femur);
        writeln!(
            out,
            "| {breed} | {foot} | {canon:.2} | {all} | {hunters} | {grazers} |"
        )?;
    }
    Ok(())
}

/// Le centile de rang le plus proche.
fn centile(sorted: &[f64], percent: usize) -> f64 {
    let rank = (sorted.len() * percent).div_ceil(100).max(1);
    sorted[rank - 1]
}

/// La borne de la note 2 qui juge ce rapport.
fn rule_of(ratio: &str) -> Option<Broken> {
    Some(match ratio {
        "patte_J" => Broken::Leg,
        "metatarse_femur" => Broken::Canon,
        "femur_os_epais_long" => Broken::Bone,
        "avant_bras_humerus" => Broken::Forearm,
        "cou_patte" => Broken::Neck,
        "charge_cou" => Broken::Head,
        "envergure_attendue" => Broken::Span,
        "charge_alaire" => Broken::Load,
        "allongement" => Broken::Aspect,
        "garde_tronc" => Broken::Sprawl,
        _ => return None,
    })
}

fn spreads(out: &mut String, alive: &[Alive]) -> Result<(), Error> {
    writeln!(
        out,
        "\n## 2. Rapports sur le corps final\n\nCentiles au rang le plus proche. « Hors note » : hors de la borne \
         de la note 2 telle qu'écrite. « Hors ajusté » : les bornes là où elles valent (`Bounds::Fitted`, \
         dans `measure.rs`). Les étirements valent 1 quand le corps garde les proportions du bâti lu, en rayons du tronc ; ils \
         comptent donc aussi la variation voulue de l'espèce (`Frame::vary`) et le ventre rond."
    )?;
    let groups: [(&str, Group); 3] = [
        ("toutes", |_| "toutes".into()),
        ("pied et pattes", |f| f.m.group()),
        ("stature", |f| f.made.stature.name().into()),
    ];
    for (k, ratio) in RATIOS.iter().enumerate() {
        writeln!(
            out,
            "\n### {ratio}\n\n| Groupe | n | 1 | 5 | 50 | 95 | 99 | hors note | hors ajusté |\n|---|---|---|---|---|---|---|---|---|"
        )?;
        for (_, group) in &groups {
            let mut split: BTreeMap<String, Vec<&Found>> = BTreeMap::new();
            for (_, f) in alive.iter().filter(|(_, f)| f.m.ratios[k].is_some()) {
                split.entry(group(f)).or_default().push(f);
            }
            for (name, own) in split {
                let mut values: Vec<f64> = own.iter().filter_map(|f| f.m.ratios[k]).collect();
                values.sort_by(f64::total_cmp);
                write!(out, "| {name} | {} |", own.len())?;
                for percent in [1, 5, 50, 95, 99] {
                    write!(out, " {:.2} |", centile(&values, percent))?;
                }
                for list in 0..2 {
                    let off = |rule| {
                        own.iter()
                            .filter(|f| f.broken[list].contains(&rule))
                            .count()
                    };
                    let told = rule_of(ratio).map_or("–".into(), |rule| {
                        format!("{:.1} %", 100.0 * off(rule) as f64 / own.len() as f64)
                    });
                    write!(out, " {told} |")?;
                }
                writeln!(out)?;
            }
        }
    }
    writeln!(
        out,
        "\n### Bornes franchies\n\n| Borne | note 2 | ajustée |\n|---|---|---|"
    )?;
    let count = |test: &dyn Fn(&Found) -> bool| {
        part(alive.iter().filter(|(_, f)| test(f)).count(), alive.len())
    };
    for rule in Broken::ALL {
        let [note, fitted] = [0, 1].map(|list: usize| count(&|f| f.broken[list].contains(&rule)));
        writeln!(out, "| {} | {note} | {fitted} |", rule.name())?;
    }
    let [note, fitted] = [0, 1].map(|list: usize| count(&|f| !f.broken[list].is_empty()));
    writeln!(out, "| **au moins une** | {note} | {fitted} |")?;
    writeln!(
        out,
        "\n| Masse, par niveau (kg) | n | 1 | 5 | 50 | 95 | 99 |\n|---|---|---|---|---|---|---|"
    )?;
    for level in -1..=1 {
        let own = alive.iter().filter(|(_, f)| f.made.level == level);
        let mut values: Vec<f64> = own.map(|(_, f)| f.m.mass_kg).collect();
        values.sort_by(f64::total_cmp);
        if values.is_empty() {
            continue;
        }
        write!(out, "| {level} | {} |", values.len())?;
        for percent in [1, 5, 50, 95, 99] {
            write!(out, " {:.1} |", centile(&values, percent))?;
        }
        writeln!(out)?;
    }
    Ok(())
}

/// Ce qu'il faut pour retrouver une bête.
fn told((r, f): &Alive) -> String {
    let s = &f.made;
    format!(
        "monde {}, {}, n° {} | {} | {:?} | {} | {} | {:.1} kg | {}",
        r.world,
        r.site,
        r.number,
        s.breed,
        r.diet,
        s.level,
        s.climate.habitat.name(),
        f.m.mass_kg,
        s.seed,
    )
}

/// Combien ce corps s'écarte du bâti lu, dans un sens ou dans l'autre.
fn strain(f: &Found) -> f64 {
    ["etire_patte", "etire_tronc", "etire_cuisse"]
        .iter()
        .filter_map(|name| f.m.get(name))
        .map(|v| v.ln().abs())
        .sum()
}

fn worst(out: &mut String, alive: &[Alive]) -> Result<(), Error> {
    writeln!(
        out,
        "\n## 3. Les pires\n\nLa graine du corps, avec les traits et le climat de `especes.csv`, refait la bête par \
         `FaunaSim.species`.\n\n### Le plus de bornes ajustées franchies, puis le plus étirées\n\n| Où | bâti | régime | \
         niveau | milieu | masse | graine du corps | hors | étirement patte / tronc / cuisse |\n|---|---|---|---|---|---|---|---|---|"
    )?;
    let mut ranked: Vec<&Alive> = alive.iter().collect();
    ranked.sort_by(|(_, a), (_, b)| {
        let count = b.broken[1].len().cmp(&a.broken[1].len());
        count.then(strain(b).total_cmp(&strain(a)))
    });
    for one in ranked.iter().take(WORST) {
        let f = one.1;
        let names: Vec<&str> = f.broken[1].iter().map(|b| b.name()).collect();
        let by = |name: &str| f.m.get(name).unwrap_or(0.0);
        writeln!(
            out,
            "| {} | {} | {:.2} / {:.2} / {:.2} |",
            told(one),
            names.join(" "),
            by("etire_patte"),
            by("etire_tronc"),
            by("etire_cuisse"),
        )?;
    }
    writeln!(
        out,
        "\n### Les deux bouts de chaque rapport\n\n| Rapport | valeur | Où | bâti | régime | niveau | milieu | masse | \
         graine du corps |\n|---|---|---|---|---|---|---|---|---|"
    )?;
    for (k, ratio) in RATIOS.iter().enumerate() {
        let mut own: Vec<(f64, &Alive)> = alive
            .iter()
            .filter_map(|one| Some((one.1.m.ratios[k]?, one)))
            .collect();
        own.sort_by(|a, b| a.0.total_cmp(&b.0));
        let high = own
            .len()
            .saturating_sub(EXTREMES)
            .max(EXTREMES.min(own.len()));
        let ends = own.iter().take(EXTREMES).chain(own.iter().skip(high));
        for (value, one) in ends {
            writeln!(out, "| {ratio} | {value:.2} | {} |", told(one))?;
        }
    }
    Ok(())
}

/// Chance, en pour cent, que `size` espèces prises au hasard dans ces effectifs comptent un doublon :
/// un moins la part des tirages où chaque bâti ne vient qu'une fois.
fn twin_chance(counts: &[usize], size: usize) -> f64 {
    // ways[k] : façons d'en prendre k, toutes de bâtis différents.
    let mut ways = vec![0.0_f64; size + 1];
    ways[0] = 1.0;
    for count in counts {
        for k in (1..=size).rev() {
            ways[k] += ways[k - 1] * *count as f64;
        }
    }
    let whole: usize = counts.iter().sum();
    let all = (0..size).fold(1.0, |all, k| all * (whole - k) as f64 / (k + 1) as f64);
    100.0 * (1.0 - ways[size] / all)
}

fn twins(out: &mut String, rows: &[Row]) -> Result<(), Error> {
    writeln!(out, "\n## 4. Doublons de bâti\n")?;
    let mut worlds: BTreeMap<u64, Vec<(&Row, &str)>> = BTreeMap::new();
    for r in rows {
        if let Some(f) = &r.found {
            worlds.entry(r.world).or_default().push((r, f.made.breed));
        }
    }
    let tally = |breeds: &[&str]| -> Vec<usize> {
        let mut counts: BTreeMap<&str, usize> = BTreeMap::new();
        breeds
            .iter()
            .for_each(|b| *counts.entry(b).or_default() += 1);
        counts.into_values().collect()
    };
    // Par nombre d'espèces d'une province : provinces, dont avec doublon.
    let mut provinces: BTreeMap<usize, (usize, usize)> = BTreeMap::new();
    let (mut eights, mut kinds, mut top) = (Vec::new(), Vec::new(), Vec::new());
    for own in worlds.values() {
        let all: Vec<&str> = own.iter().map(|(_, b)| *b).collect();
        let counts = tally(&all);
        if all.len() >= 8 {
            eights.push(twin_chance(&counts, 8));
        }
        kinds.push(counts.len() as f64);
        top.push(counts.iter().copied().max().unwrap_or(0) as f64);
        for p in 0..PROVINCES {
            let here: Vec<&str> = (own.iter())
                .filter(|(r, _)| (r.range >> p) & 1 == 1)
                .map(|(_, b)| *b)
                .collect();
            if here.len() >= 2 {
                let count = provinces.entry(here.len()).or_default();
                count.0 += 1;
                count.1 += usize::from(tally(&here).len() < here.len());
            }
        }
    }
    let mean = |v: &[f64]| v.iter().sum::<f64>() / v.len().max(1) as f64;
    writeln!(
        out,
        "- Bâtis différents par monde : {:.1} en moyenne ; le plus fréquent y revient {:.1} fois.\n\
         - Huit espèces d'un même monde prises au hasard : un doublon {:.0} fois sur 100 (calcul exact sur chaque \
         faune ; audit : 63).",
        mean(&kinds),
        mean(&top),
        mean(&eights),
    )?;
    let (all, bad) = (provinces.values()).fold((0, 0), |(a, b), (n, d)| (a + n, b + d));
    writeln!(
        out,
        "- Provinces de deux espèces ou plus, avec un doublon : {}.\n",
        part(bad, all)
    )?;
    writeln!(
        out,
        "| Espèces dans la province | avec un doublon |\n|---|---|"
    )?;
    for (size, (all, bad)) in provinces {
        writeln!(out, "| {size} | {} |", part(bad, all))?;
    }
    Ok(())
}

fn skipped(out: &mut String, rows: &[Row], alive: &[Alive]) -> Result<(), Error> {
    writeln!(out, "\n## 5. Graines sautées\n")?;
    let count = alive.len().max(1) as f64;
    let mean = |of: &dyn Fn(&Found) -> u32| {
        alive.iter().map(|(_, f)| f64::from(of(f))).sum::<f64>() / count
    };
    let worst = alive.iter().max_by_key(|(_, f)| f.skipped);
    writeln!(
        out,
        "- Aujourd'hui : {:.2} graine sautée en moyenne ; du premier coup : {} ; pire : {} ({}).\n\
         - Sans corps au bout de {TRIES} graines : {}.",
        mean(&|f| f.skipped),
        part(
            alive.iter().filter(|(_, f)| f.skipped == 0).count(),
            alive.len()
        ),
        worst.map_or(0, |(_, f)| f.skipped),
        worst.map_or("–".into(), |one| told(one).replace(" | ", ", ")),
        rows.len() - alive.len(),
    )?;
    writeln!(
        out,
        "\nSi l'on refusait un corps hors des bornes, en reprenant à la graine suivante (simulé, le générateur ne \
         change pas) :\n\n| Bornes | refusés | graines de plus, en moyenne | parmi les refusés | pire | perdus (plus \
         de graine sur {TRIES}) |\n|---|---|---|---|---|---|"
    )?;
    let names = [
        "note 2 telle qu'écrite",
        "ajustées",
        "ajustées, sans le métatarse",
    ];
    for (k, name) in names.iter().enumerate() {
        let refused: Vec<&Found> = (alive.iter().map(|(_, f)| *f))
            .filter(|f| !f.broken[k].is_empty())
            .collect();
        let saved: Vec<u32> = refused.iter().filter_map(|f| f.more[k]).collect();
        let sum: f64 = saved.iter().map(|v| f64::from(*v)).sum();
        writeln!(
            out,
            "| {name} | {} | {:.2} | {:.1} | {} | {} |",
            part(refused.len(), alive.len()),
            sum / count,
            sum / saved.len().max(1) as f64,
            saved.iter().max().unwrap_or(&0),
            refused.len() - saved.len(),
        )?;
    }
    Ok(())
}
