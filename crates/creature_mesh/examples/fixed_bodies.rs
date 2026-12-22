//! Écrit les recettes des trois chasseuses fixes (Coureuse, Affût, Aplomb) dans un script de
//! données GDScript, pour que Godot les charge sans attendre une nouvelle DLL (passer ensuite
//! `gdformat` sur le fichier) :
//! `cargo run -p creature_mesh --example fixed_bodies -- godot/creature/scripts/fixed_bodies.gd`.

use creature_core::encode;
use creature_mesh::families;
use std::error::Error;
use std::fmt::Write;

fn main() -> Result<(), Box<dyn Error>> {
    let path = std::env::args().nth(1).ok_or("fixed_bodies <fichier.gd>")?;
    let bodies = [
        ("hunter", families::hunter()?),
        ("ambusher", families::ambusher()?),
        ("plunger", families::plunger()?),
    ];
    let mut out = String::from(
        "extends RefCounted\n\
         ## Recettes des chasseuses fixes (Coureuse, Affût, Aplomb), en données. Fichier ÉCRIT par\n\
         ## `cargo run -p creature_mesh --example fixed_bodies -- godot/creature/scripts/fixed_bodies.gd` :\n\
         ## ne pas le modifier à la main. Source : `crates/creature_mesh/src/families.rs`. Il sert\n\
         ## tant que la DLL posée ne connaît pas ces plans ; une fois la DLL refaite, les deux\n\
         ## donnent les mêmes octets.\n\n\
         const RECIPES := {\n",
    );
    for (name, recipe) in bodies {
        let hex = encode(&recipe).iter().fold(String::new(), |mut s, b| {
            let _ = write!(s, "{b:02x}");
            s
        });
        writeln!(out, "\t\"{name}\": [")?;
        for chunk in hex.as_bytes().chunks(80) {
            writeln!(out, "\t\t\"{}\",", std::str::from_utf8(chunk)?)?;
        }
        writeln!(out, "\t],")?;
    }
    out.push_str(
        "}\n\n\n\
         ## La recette du corps fixe `maker` (`hunter`, `ambusher`, `plunger`) ; à défaut, celle du pont.\n\
         static func recipe(maker: String) -> PackedByteArray:\n\
         \tif RECIPES.has(maker):\n\
         \t\treturn \"\".join(RECIPES[maker]).hex_decode()\n\
         \treturn ClassDB.class_call_static(\"CreatureBody\", maker)\n",
    );
    std::fs::write(&path, out)?;
    println!("{path}");
    Ok(())
}
