//! Ami robot d'une partie entre amis, sans affichage, en UDP : entre, donne son corps, marche en
//! rond, réapparaît une fois au loin à mi-parcours, puis part.
//!
//! `friend <adresse:port> [--body=<fichier de recette>] [--cell=<fichier>] [--around=<x>,<y>[,<h>]]
//! [--radius=<mm>] [--far=<mm>] [--seconds=<n>] [--species=<version>]`
//!
//! Tout est en millimètres du monde. Sans `--around`, il tourne autour de l'hôte, à la hauteur de
//! ses appuis ; il ne connaît pas le relief. `--far` : saut vers le sud, 0 pour ne pas réapparaître.
//! `--species` : par défaut `SPECIES_VERSION` de `creature_mesh` ; à donner pour imiter un autre jeu.
//!
//! Sortie standard : `JOINED`, `MET` (le corps d'un autre), `REAPPEARED`, puis une ligne de fin.
//! `LEFT slots=` : combien de places il a pu envoyer, une par image et par 50 ms au plus.
//! Codes de sortie : 0 `LEFT`, 2 mauvais argument, 3 `ENDED`, 4 `BODY REFUSED`.

use std::f64::consts::TAU;
use std::net::SocketAddr;
use std::process::ExitCode;
use std::time::{Duration, Instant};

use core_sim::planet::DEPTH_MM;
use protocol::party::{BodyPlace, PartyBody, HOST_PLAYER};
use server::party::{world_stamp, PartyEvent, PartyGuest, Profile};
use server::Pacer;
use transport::udp::UdpTransport;

/// Allure de marche, en mm/s.
const PACE: f64 = 1_500.0;
const FRAMES: u32 = 60;

struct Options {
    address: SocketAddr,
    body: PartyBody,
    around: Option<[i32; 3]>,
    radius: f64,
    far: i32,
    life: Duration,
    species: u32,
}

fn options() -> Result<Options, String> {
    let mut args = std::env::args().skip(1);
    let address = args.next().ok_or("no address")?;
    let recipe = creature_core::random_recipe(2, creature_core::Profile::Plausible);
    let mut options = Options {
        address: address.parse().map_err(|_| "bad address")?,
        body: PartyBody {
            recipe: creature_core::encode(&recipe),
            ..PartyBody::default()
        },
        around: None,
        radius: 6_000.0,
        far: 300_000,
        life: Duration::from_secs(60),
        species: creature_mesh::species::SPECIES_VERSION,
    };
    for arg in args {
        let bad = || format!("bad argument {arg}");
        let (key, value) = arg.split_once('=').ok_or_else(bad)?;
        let number = || value.parse::<u32>().map_err(|_| bad());
        let file = || std::fs::read(value).map_err(|e| format!("{value}: {e}"));
        match key {
            "--body" => options.body.recipe = file()?,
            "--cell" => options.body.cell = file()?,
            "--around" => {
                let parts: Result<Vec<i32>, _> = value.split(',').map(str::parse).collect();
                options.around = Some(match parts.map_err(|_| bad())?[..] {
                    [x, y] => [x, y, 0],
                    [x, y, height] => [x, y, height],
                    _ => return Err(bad()),
                });
            }
            "--radius" => options.radius = f64::from(number()?.max(100)),
            "--far" => options.far = i32::try_from(number()?).map_err(|_| bad())?,
            "--seconds" => options.life = Duration::from_secs(number()?.into()),
            "--species" => options.species = number()?,
            _ => return Err(bad()),
        }
    }
    Ok(options)
}

/// Sa place au bout de `time` de marche autour de `center`.
fn walking(center: [i32; 3], radius: f64, time: Duration) -> BodyPlace {
    let rate = PACE / radius;
    let angle = rate * time.as_secs_f64();
    let [x, y, height] = center;
    BodyPlace {
        x: x.wrapping_add((radius * angle.cos()) as i32),
        y: y.saturating_add((radius * angle.sin()) as i32),
        height,
        // Le cap 0 regarde le sud et croît vers l'est ; l'angle part de l'est et va vers le sud.
        heading: ((-angle).rem_euclid(TAU) / TAU * 65_536.0) as i64 as u16,
        speed: PACE as i32,
        turn: (-rate * 1_000.0) as i32,
        ..BodyPlace::default()
    }
}

fn main() -> ExitCode {
    let options = match options() {
        Ok(options) => options,
        Err(error) => {
            eprintln!("{error}\nusage: friend <address:port> [--body=<file>] [--cell=<file>] [--around=<x>,<y>[,<h>]] [--radius=<mm>] [--far=<mm>] [--seconds=<n>] [--species=<version>]");
            return ExitCode::from(2);
        }
    };
    let transport = match UdpTransport::client(options.address, None) {
        Ok(transport) => transport,
        Err(error) => {
            eprintln!("cannot open a socket: {error}");
            return ExitCode::from(2);
        }
    };
    let me = Profile {
        name: "Robot".into(),
        identity: u64::from(std::process::id()),
    };
    let mut guest = PartyGuest::new(transport, me, world_stamp(options.species));
    if let Err(error) = guest.set_body(&options.body) {
        eprintln!("bad body: {error}");
        return ExitCode::from(2);
    }
    let mut center = options.around;
    let mut leapt = options.far == 0;
    let mut entered = None;
    let (mut slots, mut next_slot) = (0u32, Duration::ZERO);
    let start = Instant::now();
    let mut pacer = Pacer::new(FRAMES);
    loop {
        let now = start.elapsed();
        if let Some(since) = entered.map(|at| now.saturating_sub(at)) {
            if since >= options.life {
                guest.leave();
                println!("LEFT slots={slots}");
                return ExitCode::SUCCESS;
            }
            if let Some(center) = &mut center {
                if now >= next_slot {
                    slots += 1;
                    next_slot = now + Duration::from_millis(50);
                }
                let reappears = !leapt && since >= options.life / 2;
                if reappears {
                    leapt = true;
                    let south = center[1].saturating_add(options.far) < DEPTH_MM;
                    center[1] += if south { options.far } else { -options.far };
                    println!("REAPPEARED at={},{}", center[0], center[1]);
                    guest.reappear(walking(*center, options.radius, since));
                } else {
                    guest.set_place(walking(*center, options.radius, since));
                }
            }
        }
        guest.update(now);
        for event in guest.take_events() {
            match event {
                PartyEvent::Entered {
                    player, host_place, ..
                } => {
                    println!("JOINED player={player}");
                    entered = Some(now);
                    center = center.or(host_place.map(|at| [at.x, at.y, at.height]));
                }
                // Un hôte qui n'avait pas encore de place à notre entrée.
                PartyEvent::Place {
                    player: HOST_PLAYER,
                    report,
                } => {
                    let at = report.place;
                    center = center.or(Some([at.x, at.y, at.height]));
                }
                PartyEvent::Body { player, body } => {
                    println!("MET player={player} bytes={}", body.recipe.len());
                }
                PartyEvent::BodyRefused => {
                    guest.leave();
                    println!("BODY REFUSED");
                    return ExitCode::from(4);
                }
                PartyEvent::Ended(reason) => {
                    println!("ENDED reason={reason:?}");
                    return ExitCode::from(3);
                }
                _ => {}
            }
        }
        pacer.wait();
    }
}
