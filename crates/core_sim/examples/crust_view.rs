//! Croûte des planètes de quelques graines : `crust_view -- <dossier> <graine>…`. Écrit pour chacune
//! `croute-<graine>.bin` : altitudes (i16), plaques (u8) puis marges (u8), une valeur par case.

use core_sim::planet::WorldMap;

fn main() -> std::io::Result<()> {
    let mut args = std::env::args().skip(1);
    let folder = args.next().unwrap_or_else(|| ".".into());
    for seed in args.filter_map(|text| text.parse::<u64>().ok()) {
        let clock = std::time::Instant::now();
        let crust = WorldMap::generate(seed).crust();
        let mut bytes = Vec::new();
        for &metres in &crust.real {
            bytes.extend((metres.clamp(-32_000, 32_000) as i16).to_le_bytes());
        }
        bytes.extend(&crust.plate);
        bytes.extend(crust.margin.iter().map(|&m| m as u8));
        std::fs::write(format!("{folder}/croute-{seed}.bin"), bytes)?;
        println!(
            "{seed}: {:.2} s, {} volcanoes",
            clock.elapsed().as_secs_f32(),
            crust.volcanoes.len()
        );
    }
    Ok(())
}
